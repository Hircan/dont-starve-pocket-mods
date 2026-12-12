local Screen = require "widgets/screen"
local Widget = require "widgets/widget"
local Image = require "widgets/image"
local Text = require "widgets/text"
local ImageButton = require "widgets/imagebutton"
local ModConfigurationScreen = require "screens/modconfigurationscreen"

local ROWS = 5

local function Label(parent, size, text, x, y, width, height)
    local label = parent:AddChild(Text(BODYTEXTFONT, size, text))
    label:SetPosition(x, y, 0)
    label:SetRegionSize(width, height)
    label:EnableWordWrap(true)
    return label
end

local function Button(parent, text, x, y, width, height, callback)
    local button = parent:AddChild(ImageButton())
    button:SetFont(BODYTEXTFONT)
    button.text:SetColour(0, 0, 0, 1)
    button.image:SetSize(width, height)
    button:SetText(text)
    button:SetTextSize(28)
    button:SetPosition(x, y, 0)
    button:SetOnClick(callback)
    for _, method in ipairs({"Enable", "Disable", "OnGainFocus", "OnLoseFocus"}) do
        local original = button[method]
        button[method] = function(self, ...)
            original(self, ...)
            self.image:SetSize(width, height)
        end
    end
    return button
end

local function MobileAPI(method, ...)
    local backend = package.loaded["mobilemods"]
    if type(backend) == "table" and type(backend[method]) == "function" then
        local ok, value = pcall(backend[method], ...)
        if ok then return value end
    end
end

local function ShortText(value, limit)
    local text = tostring(value or "")
    -- Limit by UTF-8 characters, never cutting Korean text mid-character.
    local count = 0
    for pos in string.gmatch(text, "()[%z\1-\127\194-\244][\128-\191]*") do
        count = count + 1
        if count > limit then return string.sub(text, 1, pos - 1) .. "..." end
    end
    return text
end

local function BackendBusy()
    return MobileAPI("IsBusy") == true
end

-- Match the shipped ModIndex:Save serialization. The engine's frontend save
-- wrapper discards write status; its callback alone cannot authorize a reset.
local function IndexSaveText()
    local data = {known_mods={}, known_api_version=MOD_API_VERSION}
    for name, entry in pairs(KnownModIndex.savedata.known_mods) do
        data.known_mods[name] = {
            enabled=entry.enabled, disabled_bad=entry.disabled_bad,
            disabled_old=entry.disabled_old,
            disabled_incompatible_with_mode=entry.disabled_incompatible_with_mode,
            seen_api_version=MOD_API_VERSION, modinfo=entry.modinfo,
        }
    end
    return DataDumper(data, nil, false)
end

local MobileModsScreen = Class(Screen, function(self)
    Screen._ctor(self, "MobileModsScreen")
    self.saving = false
    self.page = 0
    self.selected = 1
    self.message = ""

    KnownModIndex:UpdateModInfo()
    KnownModIndex:CacheSaveData()
    self.modnames = KnownModIndex:GetModNames()
    table.sort(self.modnames, function(a, b)
        local an = tostring(KnownModIndex:GetModFancyName(a) or a)
        local bn = tostring(KnownModIndex:GetModFancyName(b) or b)
        if string.lower(an) == string.lower(bn) then return a < b end
        return string.lower(an) < string.lower(bn)
    end)

    self.bg = self:AddChild(Image("images/ui.xml", "bg_plain.tex"))
    self.bg:SetTint(0.18, 0.13, 0.12, 1)
    self.bg:SetVRegPoint(ANCHOR_MIDDLE)
    self.bg:SetHRegPoint(ANCHOR_MIDDLE)
    self.bg:SetVAnchor(ANCHOR_MIDDLE)
    self.bg:SetHAnchor(ANCHOR_MIDDLE)
    self.bg:SetScaleMode(SCALEMODE_FILLSCREEN)

    self.root = self:AddChild(Widget("mobilemods_root"))
    self.root:SetVAnchor(ANCHOR_MIDDLE)
    self.root:SetHAnchor(ANCHOR_MIDDLE)
    self.root:SetScaleMode(SCALEMODE_PROPORTIONAL)

    Label(self.root, 44, "모드 관리", 0, 292, 900, 60)
    Label(self.root, 23, "모드를 선택하고 변경한 뒤 저장 및 재시작하세요.", 0, 245, 940, 42)

    self.rows = {}
    for i = 1, ROWS do
        local rowindex = i
        local row = Button(self.root, "", -265, 165 - (i - 1) * 80, 430, 72,
            function() self:SelectRow(rowindex) end)
        row.text:SetPosition(0, 12, 0)
        row.status = Label(row, 19, "", 0, -17, 400, 28)
        row.status:SetColour(0.15, 0.12, 0.10, 1)
        self.rows[i] = row
    end

    self.previous = Button(self.root, "이전", -415, -222, 125, 52,
        function() self:ChangePage(-1) end)
    self.page_label = Label(self.root, 24, "", -265, -222, 150, 40)
    self.next = Button(self.root, "다음", -115, -222, 125, 52,
        function() self:ChangePage(1) end)

    self.name_label = Label(self.root, 32, "", 235, 177, 440, 90)
    self.meta_label = Label(self.root, 21, "", 235, 105, 440, 65)
    self.description = Label(self.root, 23, "", 235, -2, 440, 145)
    self.status_label = Label(self.root, 22, "", 235, -110, 440, 70)

    self.toggle = Button(self.root, "활성화", 235, -174, 300, 58,
        function() self:ToggleSelected() end)
    self.configure = Button(self.root, "모드 설정", 125, -241, 190, 52,
        function() self:ConfigureSelected() end)
    self.remove = Button(self.root, "삭제", 345, -241, 190, 52,
        function() self:RemoveSelected() end)

    self.cancel = Button(self.root, "변경 취소", -390, -302, 200, 58,
        function() self:Cancel() end)
    self.import = Button(self.root, "모드 가져오기", -140, -302, 240, 58,
        function() self:ImportFromPC() end)
    self.import_notice = Label(self.root, 17, "", -265, -263, 480, 30)
    self.apply = Button(self.root, "저장 및 재시작", 235, -302, 330, 58,
        function() self:Apply() end)
    self.notice = Label(self.root, 18, "모드 설정은 설정 화면에서 별도로 저장됩니다.", 0, 215, 980, 24)
    self.default_focus = self.cancel
    self:Refresh()
    print("[DS_MODUI] OPEN count=" .. tostring(#self.modnames))
end)

function MobileModsScreen:GetSelectedName()
    return self.modnames[self.selected]
end

function MobileModsScreen:GetBlockReason(name)
    local info = KnownModIndex:GetModInfo(name) or {}
    if info.failed then
        return "오류가 기록된 모드: 활성화할 수 없습니다."
    end
    if info.old then return "지원하지 않는 모드 API: 활성화할 수 없습니다." end
end

function MobileModsScreen:GetStatus(name)
    local info = KnownModIndex:GetModInfo(name) or {}
    local state = KnownModIndex:IsModEnabled(name) and "활성화" or "비활성화"
    local source = MobileAPI("GetSource", name)
    if source == "external" then state = state .. " / 외부 모드"
    elseif source == "bundled" then state = state .. " / 기본 포함" end
    if info.failed then state = state .. " / 로드 오류"
    elseif info.old then state = state .. " / API 미지원"
    elseif KnownModIndex.IsModKnownBad and KnownModIndex:IsModKnownBad(name) then
        state = state .. " / 이전 실행 오류"
    end
    return state
end

function MobileModsScreen:Refresh()
    self.apply:SetText("저장 및 재시작")
    local backend = package.loaded["mobilemods"]
    local can_import = type(backend) == "table" and type(backend.ImportFromText) == "function"
    self.import_notice:SetString(can_import and "모드 ZIP을 가져오면 기존 모드에 추가됩니다."
        or "현재 버전은 PC 가져오기를 지원하지 않습니다.")
    local busy = self.saving or BackendBusy()
    self.recovery_pending = MobileAPI("NeedsRecovery") == true
    if busy then
        self.cancel:Disable()
        self.apply:Disable()
        self.import:Disable()
    else
        self.cancel:Enable()
        self.apply:Enable()
        if can_import then self.import:Enable() else self.import:Disable() end
    end
    local count = #self.modnames
    local pages = math.max(1, math.ceil(count / ROWS))
    self.page = math.max(0, math.min(self.page, pages - 1))
    self.page_label:SetString(tostring(self.page + 1) .. " / " .. tostring(pages))
    for i, row in ipairs(self.rows) do
        local index = self.page * ROWS + i
        local name = self.modnames[index]
        if name then
            row:Show()
            if busy then row:Disable() else row:Enable() end
            local prefix = index == self.selected and "> " or ""
            row:SetText(prefix .. ShortText(KnownModIndex:GetModFancyName(name) or name, 22))
            row:SetTextSize(27)
            row.text:SetPosition(0, 12, 0)
            row.status:SetString(self:GetStatus(name))
        else
            row:Hide()
        end
    end
    if not busy and self.page > 0 then self.previous:Enable() else self.previous:Disable() end
    if not busy and self.page + 1 < pages then self.next:Enable() else self.next:Disable() end

    self.remove:Disable()
    if self.removal_retry then self.apply:SetText("재시작 다시 시도"); self.apply:Enable() end
    if self.recovery_pending and not self.recovery_inflight then
        self.apply:SetText("저장소 복구 재시도"); self.apply:Enable()
    end

    local name = self:GetSelectedName()
    if not name then
        self.name_label:SetString("설치된 모드가 없습니다")
        self.meta_label:SetString("")
        local root = MobileAPI("GetExternalRoot")
        self.description:SetString(root and ("외부 모드 폴더:\n" .. tostring(root)) or "사용 가능한 모드가 없습니다.")
        self.status_label:SetString(self.message ~= "" and self.message
            or tostring(MobileAPI("GetLastScanError") or ""))
        self.toggle:Disable()
        self.configure:Disable()
        return
    end

    local info = KnownModIndex:GetModInfo(name) or {}
    if not busy and MobileAPI("GetSource", name) == "external"
        and type(backend.RemoveImportedMod) == "function" then self.remove:Enable() end
    self.name_label:SetString(ShortText(info.name or name, 48))
    local compatibility
    if IsDLCEnabled(REIGN_OF_GIANTS) then
        compatibility = info.reign_of_giants_compatible
    else
        compatibility = info.dont_starve_compatible
    end
    local mode = compatibility == false and "현재 게임 모드와 호환되지 않음"
        or (compatibility == true and "현재 게임 모드 호환" or "현재 게임 모드 호환 여부 미지정")
    self.meta_label:SetString("버전 " .. ShortText(info.version or "?", 20)
        .. " / API " .. tostring(info.api_version or "?") .. "\n" .. ShortText(info.author or name, 32)
        .. "\n" .. mode)
    self.description:SetString(ShortText(info.description or "설명이 없습니다.", 180))
    self.status_label:SetString(self.message ~= "" and self.message
        or (self:GetBlockReason(name) or self:GetStatus(name)))
    if KnownModIndex:IsModEnabled(name) then
        self.toggle:SetText("비활성화")
        self.toggle:Enable()
    else
        self.toggle:SetText("활성화")
        if self:GetBlockReason(name) then self.toggle:Disable() else self.toggle:Enable() end
    end
    if KnownModIndex:HasModConfigurationOptions(name) then self.configure:Enable()
    else self.configure:Disable() end
    if busy then
        self.toggle:Disable()
        self.configure:Disable()
        self.apply:Disable()
        self.cancel:Disable()
        if self.removal_retry then self.apply:Enable() end
        if self.recovery_pending and not self.recovery_inflight then self.apply:Enable() end
    end
end

function MobileModsScreen:SelectRow(rowindex)
    if self.saving or BackendBusy() then return end
    local index = self.page * ROWS + rowindex
    if self.modnames[index] then
        self.selected = index
        self.message = ""
        self:Refresh()
    end
end

function MobileModsScreen:ChangePage(delta)
    if self.saving or BackendBusy() then return end
    local page = self.page + delta
    if page < 0 or page * ROWS >= #self.modnames then return end
    self.page = page
    self.selected = page * ROWS + 1
    self.message = ""
    self:Refresh()
end

function MobileModsScreen:ToggleSelected()
    if self.saving or BackendBusy() then return end
    local name = self:GetSelectedName()
    if not name then return end
    if KnownModIndex:IsModEnabled(name) then
        KnownModIndex:Disable(name)
    else
        local reason = self:GetBlockReason(name)
        if reason then self.message = reason self:Refresh() return end
        KnownModIndex:Enable(name)
    end
    self.message = "저장 및 재시작 후 적용됩니다."
    print("[DS_MODUI] TOGGLE name=" .. name .. " enabled=" .. tostring(KnownModIndex:IsModEnabled(name)))
    self:Refresh()
end

function MobileModsScreen:ConfigureSelected()
    if self.saving or BackendBusy() then return end
    local name = self:GetSelectedName()
    if not name or not KnownModIndex:HasModConfigurationOptions(name) then return end
    print("[DS_MODUI] CONFIG name=" .. name)
    TheFrontEnd:PushScreen(ModConfigurationScreen(name))
end

function MobileModsScreen:Cancel()
    if self.saving or BackendBusy() then return end
    KnownModIndex:RestoreCachedSaveData()
    TheFrontEnd:PopScreen()
end

function MobileModsScreen:Apply()
    if self.recovery_pending then
        if self.recovery_inflight then return end
        self.recovery_inflight, self.saving = true, true
        self:Refresh()
        local completed = false
        local function complete(ok, message)
            if completed then return end
            completed = true
            self.recovery_inflight, self.saving = false, not ok
            self.message = message or "저장소 복구를 확인하지 못했습니다. 다시 시도하세요."
            self:Refresh()
        end
        local backend = package.loaded["mobilemods"]
        local ok = pcall(backend.RecoverPending, complete)
        if not ok then complete(false) end
        return
    end
    if self.removal_retry then self:FinishRemoval(self.removed_name); return end
    if self.saving or BackendBusy() then return end
    self.saving = true
    self.message = "저장 중..."
    self:Refresh()
    print("[DS_MODUI] SAVE")
    KnownModIndex:Save(function() SimReset() end)
end

function MobileModsScreen:ImportFromPC()
    if self.saving or BackendBusy() then return end
    local backend = package.loaded["mobilemods"]
    if type(backend) ~= "table" or type(backend.ImportFromText) ~= "function" then
        self.message = "현재 버전은 PC 가져오기를 지원하지 않습니다."
        self:Refresh()
        return
    end

    TheFrontEnd:PushScreen(require("screens/mobilemodimportscreen")())
end

-- The source bundle is already committed here. Never expose Cancel/restore after
-- this point: only finishing the index save and restarting can reconcile runtime.
function MobileModsScreen:FinishRemoval(name)
    self.removed_name, self.removal_retry = name, false
    self.saving = true
    local finished = false
    local function failed()
        if finished then return end
        finished = true
        self.removal_retry = true
        self.message = "삭제는 저장되었습니다. 재시작을 다시 시도하세요."
        self:Refresh()
    end
    local ok = pcall(function()
        KnownModIndex:Disable(name)
        KnownModIndex:UpdateModInfo()
        KnownModIndex:CacheSaveData()
        self.modnames = KnownModIndex:GetModNames()
        table.sort(self.modnames)
        self.selected = math.max(1, math.min(self.selected, #self.modnames))
        self.message = "삭제했습니다. 저장 후 다시 시작합니다."
        self:Refresh()
        local expected, reading = IndexSaveText(), false
        KnownModIndex:Save(function()
            if finished or reading then return end
            reading = true
            local read_ok = pcall(function()
                TheSim:GetPersistentString(KnownModIndex:GetModIndexName(), function(saved, actual)
                    if finished then return end
                    if not saved or actual ~= expected then failed(); return end
                    finished = true
                    SimReset()
                end)
            end)
            if not read_ok then failed() end
        end)
    end)
    if not ok then failed() end
end

function MobileModsScreen:RemoveSelected()
    if self.saving or BackendBusy() then return end
    local backend, name = package.loaded["mobilemods"], self:GetSelectedName()
    if not name or MobileAPI("GetSource", name) ~= "external"
        or type(backend) ~= "table" or type(backend.RemoveImportedMod) ~= "function" then return end
    self.saving = true
    self:Refresh()
    local answered = false
    local function cancel()
        if answered then return end
        answered = true
        TheFrontEnd:PopScreen()
        self.saving = false
        self:Refresh()
    end
    local function confirm()
        if answered then return end
        answered = true
        TheFrontEnd:PopScreen()
        self.message = "삭제 내용을 저장 중..."
        self:Refresh()
        local completed = false
        local function complete(ok, message, state)
            if completed then return end
            completed = true
            if ok then self:FinishRemoval(name)
            else
                self.saving = state == "recovery"
                self.message = message or "삭제하지 못했습니다. 다시 시도하세요."
                self:Refresh()
            end
        end
        local ok = pcall(backend.RemoveImportedMod, name, complete)
        if not ok then complete(false) end
    end
    local popup = require("screens/popupdialog")("외부 모드 삭제",
        tostring(KnownModIndex:GetModFancyName(name) or name) .. "\n" .. name .. "\n이 모드를 삭제하고 다시 시작할까요?",
        {{text="삭제 및 재시작", cb=confirm}, {text="취소", cb=cancel}})
    popup.text:SetSize(24)
    popup.default_focus = popup.menu.items[2]
    TheFrontEnd:PushScreen(popup)
end

function MobileModsScreen:OnBecomeActive()
    MobileModsScreen._base.OnBecomeActive(self)
    if self.rows then self:Refresh() end
end

function MobileModsScreen:OnControl(control, down)
    if self.saving or BackendBusy() then
        -- FrontEnd converts touch PRIMARY into ACCEPT. Let only the enabled
        -- retry button process its native press/release pair while all other
        -- controls (including Cancel) remain consumed by this screen.
        if (self.removal_retry or self.recovery_pending) and control == CONTROL_ACCEPT then
            self.apply:OnControl(control, down)
        end
        return true
    end
    if MobileModsScreen._base.OnControl(self, control, down) then return true end
    if control == CONTROL_CANCEL and not down then
        self:Cancel()
        return true
    end
end

return MobileModsScreen
