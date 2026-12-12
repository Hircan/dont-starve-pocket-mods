-- Android API6 mods: bundled sources plus explicit PC/USB imports.
local M = {}
if PLATFORM ~= "Android" then return M end
local native_load = kleiloadlua
local json = require("json")
local STORE = "mobile_mod_bundle_v1"
local MAX_BYTES = 1024 * 1024
local MAX_TOKEN = 2097152
local bundled, imported, names = {}, {}, {}
local imported_assets = {}
local imported_id = ""
local committed_text = '{"format":1,"bundle_id":"","mods":[]}'
local recovery_pending, recovering = nil, false
local ready, waiters, last_error, importing = false, {}, nil, false
local function valid_name(name)
    return type(name) == "string" and #name >= 1 and #name <= 64
        and string.match(name, "^[%w_%-]+$") ~= nil
end
local function valid_path(name)
    if type(name) ~= "string" or #name < 5 or #name > 200
        or not string.match(name, "^[%w_./%-]+%.lua$")
        or string.sub(name, 1, 1) == "/" then return false end
    for segment in string.gmatch(name, "[^/]+") do
        if segment == "." or segment == ".." then return false end
    end
    return not string.find(name, "//", 1, true)
end
local function dense_count(list, maximum)
    assert(type(list) == "table", "expected list")
    local count = #list
    assert(count <= maximum, "too many entries")
    for key in pairs(list) do
        assert(type(key) == "number" and key >= 1 and key <= count and key == math.floor(key), "sparse list")
    end
    return count
end
local function asset_path(path)
    if type(path) ~= "string" or #path > 200 or string.sub(path, 1, 1) == "/"
        or not string.match(path, "^[A-Za-z0-9_./%-]+$") or string.find(path, "//", 1, true) then return false end
    for part in string.gmatch(path, "[^/]+") do if part == "." or part == ".." then return false end end
    local suffix = string.match(path, "%.([A-Za-z]+)$")
    local ext = suffix and string.lower(suffix)
    return ext == "tex" or ext == "xml" or ext == "zip"
end
local function asset_root(root, name)
    if type(root) ~= "string" then return false end
    local relative = string.match(root, "^/data/user/%d+/com%.kleientertainment%.doNotStarvePocket/files/mobile_mod_assets/(.+)$")
        or string.match(root, "^/data/data/com%.kleientertainment%.doNotStarvePocket/files/mobile_mod_assets/(.+)$")
    if not relative then return false end
    local suffix = relative
    local hash, mod = string.match(suffix, "^([a-f0-9]+)/([A-Za-z0-9_%-]+)$")
    return hash ~= nil and #hash == 64 and mod == name
end
local manifest = assert(native_load("mods/modmanifest.lua"), "bundled mod manifest missing")()
dense_count(manifest, 32)
for _, name in ipairs(manifest) do
    assert(valid_name(name) and not bundled[name], "invalid bundled mod name")
    bundled[name] = true
end
local function validate(text)
    assert(type(text) == "string" and #text <= MAX_BYTES, "bundle exceeds 1 MiB")
    local data = json.decode(text)
    assert(type(data) == "table" and data.format == 1, "unsupported bundle format")
    dense_count(data.mods, 32)
    local result, seen, resources = {}, {}, {}
    for _, mod in ipairs(data.mods) do
        assert(type(mod) == "table" and valid_name(mod.name), "invalid mod name")
        local key = string.lower(mod.name)
        assert(not seen[key], "duplicate mod name")
        for name in pairs(bundled) do assert(string.lower(name) ~= key, "bundled name collision") end
        seen[key] = true
        if mod.asset_root ~= nil or mod.asset_files ~= nil then
            assert(asset_root(mod.asset_root, mod.name), "invalid resource root")
            dense_count(mod.asset_files, 256)
            local files, folded = {}, {}
            for _, path in ipairs(mod.asset_files) do
                assert(asset_path(path) and not folded[string.lower(path)], "invalid resource path")
                files[path], folded[string.lower(path)] = true, true
            end
            resources[mod.name] = {root=mod.asset_root, files=files}
        end
        assert(type(mod.files) == "table", "missing mod files")
        local count, files = 0, {}
        for filename, source in pairs(mod.files) do
            count = count + 1
            assert(count <= 256 and valid_path(filename), "invalid Lua path/file count")
            assert(type(source) == "string" and #source <= MAX_BYTES
                and not string.find(source, "\0", 1, true) and string.byte(source, 1) ~= 27,
                "plain Lua source required")
            files[filename] = source
            local compile_source = source
            if string.sub(compile_source, 1, 3) == "\239\187\191" then compile_source = string.sub(compile_source, 4) end
            local fn, compile_error = loadstring(compile_source, "@mobile-import/" .. mod.name .. "/" .. filename)
            assert(fn, compile_error)
        end
        assert(files["modinfo.lua"] and files["modmain.lua"], "runtime mod entrypoints missing")
        assert(not files["modworldgenmain.lua"], "imported world generation is not supported")
        result[mod.name] = files
    end
    return result, tostring(data.bundle_id or ""), resources
end
local function rebuild_names()
    names = {}
    for name in pairs(bundled) do names[#names + 1] = name end
    for name in pairs(imported) do names[#names + 1] = name end
    table.sort(names)
end
local function mark_ready()
    ready = true
    rebuild_names()
    local callbacks = waiters
    waiters = {}
    for _, fn in ipairs(callbacks) do fn() end
end
function M.WhenReady(callback)
    if ready then callback() else waiters[#waiters + 1] = callback end
end
function M.GetModDirectoryNames()
    local result = {}
    for i, name in ipairs(names) do result[i] = name end
    return result
end
function M.GetSource(name) return imported[name] and "external" or "bundled" end
function M.IsBusy() return not ready or importing end
function M.NeedsRecovery() return recovery_pending ~= nil end
function M.GetLastScanError() return last_error end
function M.GetExternalRoot() return nil end
function M.GetAssetPath(name, path)
    local assets = imported_assets[name]
    if not assets or not asset_path(path) or not assets.files[path] then return nil end
    return assets.root .. "/" .. path
end
-- Android native resource loading cannot use the private Java import directory.
-- These explicitly bundled UI assets use the normal APK loader without native changes.
function M.GetBundledAssetPath(name, path)
    if not valid_name(name) or not asset_path(path) then return nil end
    local catalog = require('mobileportassets')
    return catalog[name] and catalog[name][path] or nil
end

-- This inbox is separate from the active bundle. Receiving a picker result
-- never writes persistent data; ImportFromText remains the only commit path.
local PHONE_INBOX = "mobile_mod_phone_inbox_v1"
local function valid_session(session)
    return type(session) == "string" and #session >= 1 and #session <= 80
        and string.match(session, "^[A-Za-z0-9_%-]+$") ~= nil
end
function M.GetPhoneImportResult(session, callback)
    if not valid_session(session) then callback(nil); return end
    local completed = false
    local function complete(result)
        if completed then return end
        completed = true
        callback(result)
    end
    local ok = pcall(function()
        TheSim:GetPersistentString(PHONE_INBOX, function(success, text)
            if completed then return end
            local result = nil
            if success and type(text) == "string" and #text <= 2098176 then
                local decoded, envelope, nextpos = pcall(json.decode, text)
                if decoded and type(envelope) == "table" and envelope.session == session
                    and valid_session(envelope.session)
                    and (not nextpos or string.match(string.sub(text, nextpos), "^%s*$"))
                    and (envelope.message == nil or (type(envelope.message) == "string" and #envelope.message <= 512)) then
                    local status = envelope.status
                    if status == "cancel" or status == "error" then
                        result = {session=session, status=status, message=envelope.message}
                    elseif status == "ok" and type(envelope.token) == "string"
                        and #envelope.token <= MAX_TOKEN
                        and string.match(envelope.token, "^DSMOD1_[A-Za-z0-9_%-]+$") then
                        result = {session=session, status=status, token=envelope.token}
                    end
                end
            end
            complete(result)
        end)
    end)
    if not ok then complete(nil) end
end

-- Imported code uses the original caller's mod environment. No native path
-- guard, license check, or integrity routine is modified.
kleiloadlua = function(filename)
    if type(filename) == "string" then
        local normalized = string.gsub(filename, "\\", "/")
        if string.sub(normalized, 1, 8) == "../mods/" then
            local relative = string.sub(normalized, 9)
            local name, file = string.match(relative, "^([^/]+)/(.+)$")
            if name and imported[name] then
                if not valid_path(file) then return "Invalid imported Lua path" end
                local source = imported[name][file]
                if not source then return nil end
                if string.sub(source, 1, 3) == "\239\187\191" then source = string.sub(source, 4) end
                local fn, err = loadstring(source, "@mobile-import/" .. name .. "/" .. file)
                if not fn then return err end
                print("[DS_EXTERNAL] LOAD " .. name .. "/" .. file)
                return fn
            end
            for segment in string.gmatch(relative, "[^/]+") do
                assert(segment ~= "." and segment ~= "..", "Android mod path traversal rejected")
            end
            return native_load("mods/" .. relative)
        end
    end
    return native_load(filename)
end

local load_ok, load_error = pcall(function()
    TheSim:GetPersistentString(STORE, function(success, text)
        if ready then return end
        if success and type(text) == "string" and #text > 0 then
            local ok, data, id, resources = pcall(validate, text)
            if ok then
                imported = data
                imported_assets = resources
                imported_id = id
                committed_text = text
                print("[DS_EXTERNAL] READ_OK bundle=" .. id)
            else
                last_error = "가져온 모드 정보를 읽지 못했습니다. 다시 가져오세요."
                print("[DS_EXTERNAL] STORE_INVALID " .. tostring(data))
            end
        else
            print("[DS_EXTERNAL] STORE_EMPTY")
        end
        mark_ready()
    end)
end)
if not load_ok and not ready then
    last_error = "모드 저장소를 읽지 못했습니다."
    print("[DS_EXTERNAL] STORE_UNAVAILABLE " .. tostring(load_error))
    mark_ready()
end

local function decode_token(token)
    assert(type(token) == "string" and #token <= MAX_TOKEN and string.sub(token, 1, 7) == "DSMOD1_", "invalid import token")
    local body = string.sub(token, 8)
    assert(#body > 0 and #body % 4 ~= 1, "invalid base64url length")
    local alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_"
    local values = {}
    for i = 1, #alphabet do values[string.byte(alphabet, i)] = i - 1 end
    local out, accumulator, bits = {}, 0, 0
    for i = 1, #body do
        local value = values[string.byte(body, i)]
        assert(value ~= nil, "invalid base64url character")
        accumulator, bits = accumulator * 64 + value, bits + 6
        if bits >= 8 then
            bits = bits - 8
            local divisor = 2 ^ bits
            out[#out + 1] = string.char(math.floor(accumulator / divisor))
            accumulator = accumulator % divisor
            assert(#out <= MAX_BYTES, "bundle exceeds 1 MiB")
        end
    end
    assert(accumulator == 0, "non-canonical base64url tail")
    return table.concat(out)
end

-- One write/read attempt. Never assume that a failed callback means the bytes
-- were not written. Guards ignore duplicated callbacks from previous attempts.
local function write_verified(text, callback)
    local finished, reading = false, false
    local function finish(ok)
        if finished then return end
        finished = true
        callback(ok)
    end
    local ok = pcall(function()
        TheSim:SetPersistentString(STORE, text, false, function(saved)
            if finished or reading then return end
            if saved == false then finish(false); return end
            reading = true
            local read_ok = pcall(function()
                TheSim:GetPersistentString(STORE, function(success, actual)
                    if finished then return end
                    finish(success and actual == text)
                end)
            end)
            if not read_ok then finish(false) end
        end)
    end)
    if not ok then finish(false) end
end

function M.RecoverPending(callback)
    if not recovery_pending or recovering then
        callback(false, "저장소 복구가 필요하거나 진행 중입니다.", recovery_pending and "recovery" or nil)
        return
    end
    recovering = true
    write_verified(recovery_pending, function(ok)
        recovering = false
        if ok then recovery_pending, importing = nil, false end
        local state = not ok and "recovery" or nil
        callback(ok, ok and "기존 모드 저장소를 복구했습니다. 변경하지 않았습니다."
            or "기존 저장소 복구를 확인하지 못했습니다. 복구를 다시 시도하세요.", state)
    end)
end

local function store_bundle(text, data, id, resources, callback, message, operation)
    importing = true
    local previous = committed_text
    write_verified(text, function(ok)
        if ok then
            imported, imported_assets, imported_id, committed_text = data, resources, id, text
            rebuild_names()
            last_error = nil
            importing = false
            print("[DS_EXTERNAL] " .. operation .. "_STORED bundle=" .. id)
            callback(true, message)
        else
            recovery_pending = previous
            -- Exactly one automatic rollback; unresolved storage requires an
            -- explicit retry and keeps import/delete locked in the meantime.
            M.RecoverPending(function(restored, recovery_message)
                local state = not restored and "recovery" or nil
                callback(false, restored and "저장하지 못해 기존 모드로 복구했습니다. 다시 시도하세요."
                    or recovery_message, state)
            end)
        end
    end)
end

-- Serialize kept imported mods plus optional new raw JSON entries, then
-- revalidate. Shipped JSON4Lua leaves CR bytes unescaped: Windows Lua sources
-- must round-trip without changing their line endings.
local function serialize(keep, extra, id)
    local mods = {}
    for _, other in ipairs(names) do
        if imported[other] and keep(other) then
            local entry = {name=other, files=imported[other]}
            local assets = imported_assets[other]
            if assets then
                entry.asset_root, entry.asset_files = assets.root, {}
                for path in pairs(assets.files) do entry.asset_files[#entry.asset_files + 1] = path end
                table.sort(entry.asset_files)
            end
            mods[#mods + 1] = string.gsub(json.encode(entry), "\r", "\\r")
        end
    end
    for _, entry in ipairs(extra or {}) do
        mods[#mods + 1] = string.gsub(json.encode(entry), "\r", "\\r")
    end
    -- Explicit brackets preserve an empty JSON list with the shipped codec.
    local serialized = '{"format":1,"bundle_id":' .. string.gsub(json.encode(id), "\r", "\\r")
        .. ',"mods":[' .. table.concat(mods, ',') .. ']}'
    local sources, bundle_id, catalog = validate(serialized)
    return serialized, sources, bundle_id, catalog
end

function M.ImportFromText(token, callback)
    if M.IsBusy() then callback(false, "모드 저장소가 준비 중이거나 변경 중입니다."); return end
    local valid, result = pcall(decode_token, token)
    if not valid then
        print("[DS_EXTERNAL] INPUT_INVALID " .. tostring(result))
        callback(false, "전송된 내용을 확인하지 못했습니다. PC 도구에서 다시 보내세요.")
        return
    end
    local accepted, data, id, resources = pcall(validate, result)
    if not accepted then
        print("[DS_EXTERNAL] IMPORT_INVALID " .. tostring(data))
        callback(false, "지원하지 않거나 문법 오류가 있는 모드입니다. PC 파일을 확인하세요.")
        return
    end
    -- Additive: imported names replace mods of the same name (any case) and
-- every other earlier import, with its resource root, is kept.
    local merged, text, sources, bundle_id, catalog = pcall(function()
        local incoming = {}
        for name in pairs(data) do incoming[string.lower(name)] = true end
        return serialize(function(other) return not incoming[string.lower(other)] end, json.decode(result).mods, id)
    end)
    if not merged then
        print("[DS_EXTERNAL] MERGE_INVALID " .. tostring(text))
        callback(false, "기존 모드와 합치지 못했습니다. 모드 수(최대 32개)나 크기(1MB)를 확인하세요.")
        return
    end
    store_bundle(text, sources, bundle_id, catalog, callback, "가져왔습니다. 다시 시작합니다.", "IMPORT")
end

function M.RemoveImportedMod(name, callback)
    if M.IsBusy() then callback(false, "모드 저장소가 준비 중이거나 변경 중입니다."); return end
    if not valid_name(name) or bundled[name] or not imported[name] then
        callback(false, "선택한 외부 모드만 삭제할 수 있습니다.")
        return
    end
    local ok, text, data, id, resources = pcall(serialize, function(other) return other ~= name end, nil, imported_id)
    if not ok then callback(false, "삭제할 모드 정보를 준비하지 못했습니다."); return end
    -- Source/catalog removal only: Java private files and APK assets are retained.
    -- The caller must save the updated mod index and restart; no live unpatching.
    store_bundle(text, data, id, resources, callback, "삭제했습니다. 다시 시작합니다.", "REMOVE")
end
print("[DS_STAGE4] BRIDGE_READY packaged_mods=" .. tostring(#manifest))
return M
