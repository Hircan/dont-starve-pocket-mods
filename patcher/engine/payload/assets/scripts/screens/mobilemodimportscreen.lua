local Screen = require "widgets/screen"
local Widget = require "widgets/widget"
local Image = require "widgets/image"
local Text = require "widgets/text"
local TextEdit = require "widgets/textedit"
local ImageButton = require "widgets/imagebutton"

local LIMIT = 2097152
local session_counter = 0
local PHONE_TIMEOUT = 120
local function NewSession()
    session_counter = session_counter + 1
    local get_millis = rawget(_G, "GetTimems")
    local millis = get_millis and get_millis() or GetTime() * 1000
    return string.format("%.0f_%.0f_%d", os.time(), math.floor(millis), session_counter)
end

local function Adler32(text)
    local a, b = 1, 0
    for i = 1, #text do
        a = (a + string.byte(text, i)) % 65521
        b = (b + a) % 65521
    end
    return b * 65536 + a
end

local function Label(parent, size, text, x, y, width, height)
    local label = parent:AddChild(Text(BODYTEXTFONT, size, text))
    label:SetPosition(x, y, 0)
    label:SetRegionSize(width, height)
    label:EnableWordWrap(true)
    return label
end

local function Button(parent, text, x, y, callback)
    local button = parent:AddChild(ImageButton())
    button:SetFont(BODYTEXTFONT)
    button.image:SetSize(280, 64)
    button:SetText(text)
    button:SetTextSize(28)
    button:SetPosition(x, y, 0)
    button:SetOnClick(callback)
    for _, method in ipairs({"Enable", "Disable", "OnGainFocus", "OnLoseFocus"}) do
        local original = button[method]
        button[method] = function(self, ...)
            original(self, ...)
            self.image:SetSize(280, 64)
        end
    end
    return button
end

local MobileModImportScreen = Class(Screen, function(self)
    Screen._ctor(self, "MobileModImportScreen")
    self.session = NewSession()
    self.saving = false
    self.closed = false
    self.last_length = -1
    self.update_delay = 0
    self.input_text = ""

    self.bg = self:AddChild(Image("images/ui.xml", "bg_plain.tex"))
    self.bg:SetTint(0.18, 0.13, 0.12, 1)
    self.bg:SetVRegPoint(ANCHOR_MIDDLE)
    self.bg:SetHRegPoint(ANCHOR_MIDDLE)
    self.bg:SetVAnchor(ANCHOR_MIDDLE)
    self.bg:SetHAnchor(ANCHOR_MIDDLE)
    self.bg:SetScaleMode(SCALEMODE_FILLSCREEN)
    self.root = self:AddChild(Widget("mobilemodimport_root"))
    self.root:SetVAnchor(ANCHOR_MIDDLE)
    self.root:SetHAnchor(ANCHOR_MIDDLE)
    self.root:SetScaleMode(SCALEMODE_PROPORTIONAL)

    Label(self.root, 40, "모드 가져오기", 0, 285, 940, 65)
    Label(self.root, 23, "휴대폰 파일을 선택하거나 PC 도구에서 전송하세요.", 0, 237, 940, 42)
    Label(self.root, 21, "모드 가져오기 코드", 0, 205, 900, 32)
    self.edit_bg = self.root:AddChild(Image("images/ui.xml", "textbox_long.tex"))
    self.edit_bg:SetPosition(0, 157, 0)
    self.edit_bg:SetSize(900, 68)
    self.editor = self.root:AddChild(TextEdit(BODYTEXTFONT, 24, ""))
    self.editor:SetPosition(0, 157, 0)
    self.editor:SetRegionSize(850, 52)
    self.editor:SetHAlign(ANCHOR_LEFT)
    self.editor:EnableWordWrap(false)
    self.editor:SetTextLengthLimit(123)
    self.editor:SetAllowClipboardPaste(false)
    -- The native editor is only a bounded preview. Keep the authoritative token
    -- in Lua because the shipped native line editor truncates around 999 bytes.
    self.editor.OnTextInput = function(editor, text)
        self:AppendText(text)
    end
    self.editor.OnTextEntered = function() self:Apply() end
    self.count = Label(self.root, 20, "0 / " .. tostring(LIMIT) .. "자", 0, 102, 900, 34)
    self.apply = Button(self.root, "가져오기", -170, 47, function() self:Apply() end)
    self.cancel = Button(self.root, "취소", 170, 47, function() self:Cancel() end)
    self.status = Label(self.root, 23, "같은 이름은 새것으로 바꾸고 나머지 모드는 유지합니다. 완료 후 재시작합니다.", 0, -30, 900, 90)
    self.phone = Button(self.root, "휴대폰에서 선택", 0, -125, function() self:PickPhoneFile() end)
    self.default_focus = self.editor
end)

function MobileModImportScreen:RestoreInput(message)
    if self.closed then return end
    self.saving = false
    self.status:SetString(tostring(message or "가져오지 못했습니다. 코드를 확인하고 다시 시도하세요."))
    self.editor:Enable()
    self.apply:Enable()
    self.cancel:Enable()
    self.phone:Enable()
    self.editor:SetEditing(true)
end

function MobileModImportScreen:StopPhoneImport()
    local session = self.phone_session
    self.phone_pending = false
    self.phone_session = nil
    self.phone_reading = false
    -- Invalidate callbacks first; releasing a native picker may finish its
    -- asynchronous work immediately. Only the matching session is cancelled.
    if session then pcall(VisitURL, "dsmods://cancel/" .. session) end
end

function MobileModImportScreen:PickPhoneFile()
    if self.saving or self.closed or self.phone_pending then return end
    local backend = package.loaded["mobilemods"]
    if type(backend) ~= "table" or type(backend.GetPhoneImportResult) ~= "function" then
        self:RestoreInput("현재 버전은 휴대폰 파일 선택을 지원하지 않습니다.")
        return
    end
    self.phone_session = NewSession()
    self.phone_pending, self.phone_reading, self.phone_elapsed = true, false, 0
    self.editor:SetEditing(false)
    self.editor:Disable()
    self.apply:Disable()
    self.phone:Disable()
    self.status:SetString("휴대폰에서 모드 파일을 선택하세요. 취소하면 돌아갑니다.")
    local ok = pcall(VisitURL, "dsmods://pick/" .. self.phone_session)
    if not ok then
        self:StopPhoneImport()
        self:RestoreInput("파일 선택기를 열지 못했습니다. 다시 시도하세요.")
    end
end

function MobileModImportScreen:PollPhoneImport()
    if not self.phone_pending or self.phone_reading or self.closed then return end
    local session = self.phone_session
    self.phone_reading = true
    local function receive(result)
        if self.closed or not self.phone_pending or self.phone_session ~= session then return end
        self.phone_reading = false
        if type(result) ~= "table" or result.session ~= session then return end
        if result.status == "ok" and type(result.token) == "string" and #result.token <= LIMIT
            and string.match(result.token, "^DSMOD1_[A-Za-z0-9_%-]+$") then
            self:StopPhoneImport()
            self.input_text = result.token
            self:UpdatePreview()
            self.count:SetString(tostring(#self.input_text) .. " / " .. tostring(LIMIT) .. "자")
            self:RestoreInput("파일을 받았습니다. 가져오기를 누르면 이 파일의 모드를 추가합니다.")
        elseif result.status == "cancel" or result.status == "error" then
            self:StopPhoneImport()
            -- Native messages are diagnostic; keep the UI bounded and localized.
            self:RestoreInput(result.status == "cancel" and "파일 선택을 취소했습니다. 다시 선택할 수 있습니다."
                or "모드 파일을 읽지 못했습니다. 지원 형식과 파일 내용을 확인하세요.")
        end
    end
    local ok = pcall(package.loaded["mobilemods"].GetPhoneImportResult, session, receive)
    if not ok and self.phone_session == session then self.phone_reading = false end
end

function MobileModImportScreen:Apply()
    if self.saving or self.closed or self.phone_pending then return end
    local token = self.input_text
    if #token > LIMIT then
        self:RestoreInput("코드가 너무 큽니다. PC 도구에서 모드 수를 줄이세요.")
        return
    end
    if not string.match(token, "^DSMOD1_[A-Za-z0-9_%-]+$") then
        self:RestoreInput("PC 도구에서 만든 가져오기 코드를 입력하세요.")
        return
    end
    local backend = package.loaded["mobilemods"]
    if type(backend) ~= "table" or type(backend.ImportFromText) ~= "function" then
        self:RestoreInput("현재 버전은 PC 가져오기를 지원하지 않습니다.")
        return
    end

    self.saving = true
    self.editor:SetEditing(false)
    self.editor:Disable()
    self.apply:Disable()
    self.cancel:Disable()
    self.phone:Disable()
    self.status:SetString("가져온 모드를 저장하는 중...")
    print("[DS_MODUI] IMPORT_BEGIN")
    local completed = false
    local function Complete(ok, message)
        if completed or self.closed then return end
        completed = true
        if not ok then
            print("[DS_MODUI] IMPORT_FAIL")
            self:RestoreInput(message)
            return
        end
        print("[DS_MODUI] IMPORT_OK")
        self.status:SetString("가져왔습니다. 저장 후 재시작합니다.")
        KnownModIndex:Save(function()
            if not self.closed then SimReset() end
        end)
    end
    local ok, err = pcall(backend.ImportFromText, token, Complete)
    if not ok then
        print("[DS_MODUI] IMPORT_ERROR " .. tostring(err))
        Complete(false, "가져오기를 시작하지 못했습니다. 다시 시도하세요.")
    end
end

function MobileModImportScreen:Cancel()
    if self.saving or self.closed then return end
    self:StopPhoneImport()
    self.closed = true
    self.editor:SetEditing(false)
    print("[DS_MODUI] INPUT_CLOSED session=" .. self.session)
    TheFrontEnd:PopScreen()
end

function MobileModImportScreen:OnBecomeActive()
    MobileModImportScreen._base.OnBecomeActive(self)
    if not self.saving and not self.phone_pending and not self.closed then
        self.editor:SetFocus()
        self.editor:SetEditing(true)
        print("[DS_MODUI] INPUT_READY session=" .. self.session)
    end
end

function MobileModImportScreen:OnUpdate(dt)
    if self.closed then return true end
    if self.phone_pending then
        self.phone_elapsed = self.phone_elapsed + dt
        if self.phone_elapsed >= PHONE_TIMEOUT then
            self:StopPhoneImport()
            self:RestoreInput("파일 선택 시간이 초과되었습니다. 다시 선택하세요.")
        end
    end
    self.update_delay = self.update_delay + dt
    if self.update_delay < 0.25 then return true end
    self.update_delay = 0
    self:PollPhoneImport()
    local text = self.input_text
    local length = #text
    if length ~= self.last_length then
        self.last_length = length
        self.count:SetString(tostring(length) .. " / " .. tostring(LIMIT) .. "자")
        print("[DS_MODUI] INPUT_LENGTH session=" .. self.session .. " length=" .. tostring(length)
            .. " checksum=" .. string.format("%.0f", Adler32(text)))
    end
    return true
end

function MobileModImportScreen:UpdatePreview()
    local length = #self.input_text
    local preview = length > 120 and ("..." .. string.sub(self.input_text, -120)) or self.input_text
    self.editor:SetString(preview)
end

function MobileModImportScreen:AppendText(text)
    if self.saving or self.closed or self.phone_pending then return end
    -- Raw keys handle control characters separately; never append them twice.
    if text == "\8" or text == "\127" or text == "\r" or text == "\n" then return end
    if type(text) ~= "string" or string.find(text, "[^A-Za-z0-9_%-]") then
        self.status:SetString("PC 도구의 가져오기 코드만 입력하세요.")
        return
    end
    if #self.input_text + #text > LIMIT then
        self.status:SetString("코드가 너무 큽니다. PC 도구에서 모드 수를 줄이세요.")
        return
    end
    self.input_text = self.input_text .. text
    self:UpdatePreview()
end

-- FrontEnd clears child focus on every touch release, including the touch that
-- opened this screen. Text arrives at the active screen independently of focus;
-- route it explicitly so the native editor remains usable after those releases.
function MobileModImportScreen:OnTextInput(text)
    if self.saving or self.closed or self.phone_pending then return true end
    self.editor:SetEditing(true)
    self:AppendText(text)
    return true
end

function MobileModImportScreen:OnRawKey(key, down)
    if self.saving or self.closed or self.phone_pending then return true end
    if down then
        if key == KEY_ENTER then
            self:Apply()
        elseif key == KEY_BACKSPACE or key == KEY_DELETE then
            self.input_text = string.sub(self.input_text, 1, math.max(0, #self.input_text - 1))
            self:UpdatePreview()
        end
    end
    return true
end

function MobileModImportScreen:OnControl(control, down)
    if self.saving then return true end
    if MobileModImportScreen._base.OnControl(self, control, down) then return true end
    if not down and control == CONTROL_CANCEL then self:Cancel() return true end
end

function MobileModImportScreen:OnDestroy()
    self:StopPhoneImport()
    if not self.closed then
        self.closed = true
        self.editor:SetEditing(false)
        print("[DS_MODUI] INPUT_CLOSED session=" .. self.session)
    end
    MobileModImportScreen._base.OnDestroy(self)
end

return MobileModImportScreen


