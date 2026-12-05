-- Forever's sound and display controls.
local channels = {
    { label = "主音量", volume = "Sound_MasterVolume", enabled = "Sound_EnableAllSound" },
    { label = "音效", volume = "Sound_SFXVolume", enabled = "Sound_EnableSFX" },
    { label = "音乐", volume = "Sound_MusicVolume", enabled = "Sound_EnableMusic" },
    { label = "环境音", volume = "Sound_AmbienceVolume", enabled = "Sound_EnableAmbience" },
    { label = "对话", volume = "Sound_DialogVolume", enabled = "Sound_EnableDialog" },
}
local backgroundSound = "Sound_EnableSoundWhenGameIsInBG"
local displayMode, displayMonitor = "gxMaximize", "gxMonitor"
local monitorButtonHeight, monitorRowStep, visibleMonitorRows, monitorInset = 24, 28, 3, 4
local popupBaseHeight = 329
local panel, embeddedPanel, minimapAnchor, refreshing, changingDevice, changingWindow
local views = {}
local Refresh, RefreshDevices, RefreshVideo

local function Readable(value)
    return not (issecretvalue and issecretvalue(value))
end

local function Number(value)
    if not Readable(value) then return nil end
    if type(value) ~= "string" and type(value) ~= "number" then return nil end
    local number = tonumber(value)
    if number and number == number and number ~= math.huge and number ~= -math.huge then return number end
end

local function Read(key)
    local getter = C_CVar and C_CVar.GetCVar or GetCVar
    if not getter then return nil end
    local ok, value = pcall(getter, key)
    if ok then return Number(value) end
end

local function Write(key, value)
    local setter = C_CVar and C_CVar.SetCVar or SetCVar
    if not setter then return false end
    local ok, result = pcall(setter, key, tostring(value))
    if not ok or not Readable(result) or result == false then return false end
    local actual = Read(key)
    return actual ~= nil and math.abs(actual - value) < 0.000001
end

local function Status(message)
    for _, view in ipairs(views) do view.status:SetText(message or "") end
end

local function CreateToggle(parent, key)
    local toggle = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    toggle:SetSize(24, 24)
    toggle:SetScript("OnClick", function(self)
        local enabled = Read(key)
        if enabled ~= 0 and enabled ~= 1 then Refresh(); return end
        local ok = Write(key, self:GetChecked() and 1 or 0)
        Refresh()
        Status(ok and "" or "声音开关设置失败，请重试。")
    end)
    return toggle
end

local function RefreshToggle(toggle, enabled)
    toggle:SetEnabled(enabled == 0 or enabled == 1)
    toggle:SetChecked(enabled == 1)
end

local function OutputDevices()
    if type(Sound_GameSystem_GetNumOutputDrivers) ~= "function"
        or type(Sound_GameSystem_GetOutputDriverNameByIndex) ~= "function" then return nil end
    local ok, count = pcall(Sound_GameSystem_GetNumOutputDrivers)
    count = ok and Number(count) or nil
    if not count or count < 0 or count > 256 or count ~= math.floor(count) then return nil end
    local devices = {}
    for index = 0, count - 1 do
        local read, name = pcall(Sound_GameSystem_GetOutputDriverNameByIndex, index)
        if read and Readable(name) and type(name) == "string" and name ~= "" then
            devices[#devices + 1] = { index = index, name = name }
        end
    end
    return devices
end

local function RestartSound()
    if type(Sound_GameSystem_RestartSoundSystem) ~= "function" then return false end
    local ok, result = pcall(Sound_GameSystem_RestartSoundSystem)
    return ok and Readable(result) and result ~= false
end

local function SelectDevice(index, expectedName)
    if changingDevice then return end
    -- Re-enumerate before writing because hotplug can reuse a driver's index.
    local found = false
    for _, device in ipairs(OutputDevices() or {}) do
        if device.index == index and device.name == expectedName then found = true; break end
    end
    local previous = Read("Sound_OutputDriverIndex")
    if not found or previous == nil then
        Status("设备列表已变化，请重新选择。")
        RefreshDevices()
        return
    end
    if previous == index then Status(); return end
    if type(Sound_GameSystem_RestartSoundSystem) ~= "function" then
        Status("客户端的声音设备切换接口不可用。")
        return
    end
    changingDevice = true
    local switched = Write("Sound_OutputDriverIndex", index) and RestartSound()
        and Read("Sound_OutputDriverIndex") == index
    local restored = true
    if not switched then
        restored = Write("Sound_OutputDriverIndex", previous) and RestartSound()
            and Read("Sound_OutputDriverIndex") == previous
    end
    changingDevice = false
    Refresh()
    RefreshDevices()
    if switched then Status("声音输出设备已切换。")
    elseif restored then Status("切换失败，已恢复原输出设备。")
    else Status("切换失败，请检查游戏声音设置中的输出设备。") end
end

local function MonitorOptions()
    if type(GetMonitorCount) ~= "function" or type(GetMonitorName) ~= "function" then return nil end
    local ok, count = pcall(GetMonitorCount)
    count = ok and Number(count) or nil
    if not count or count < 1 or count ~= math.floor(count) then return nil end

    -- Match the native graphics menu: 0 follows the primary monitor, and later
    -- entries use a CVar value one less than the index passed to GetMonitorName.
    local primary = VIDEO_OPTIONS_MONITOR_PRIMARY or "主显示器"
    local options = { { value = 0, label = primary } }
    for index = 2, count do
        local read, name, isPrimary = pcall(GetMonitorName, index)
        if not read then return nil end
        local label = Readable(name) and type(name) == "string" and name ~= "" and name or ("显示器 " .. index)
        if Readable(isPrimary) and isPrimary == true then label = label .. " [" .. primary .. "]" end
        options[index] = { value = index - 1, label = label }
    end
    return options
end

local function UpdateGameWindow()
    local ok, result = pcall(UpdateWindow)
    return ok and Readable(result) and result ~= false
end

local function SelectVideoSetting(key, value)
    if changingWindow then return end
    local previous = Read(key)
    if previous == nil or type(UpdateWindow) ~= "function" then
        Status("客户端的显示设置接口不可用。")
        return
    end
    if value == previous then Status(); return end

    changingWindow = true
    local written = Write(key, value)
    local applied = written and UpdateGameWindow() and Read(key) == value
    local restored = true
    if not applied and Read(key) ~= previous then
        restored = Write(key, previous) and (not written or UpdateGameWindow())
    end
    changingWindow = false
    RefreshVideo()
    if applied then Status("显示设置已应用。")
    elseif restored then Status("显示设置切换失败，当前设置已保留。")
    else Status("切换失败，请检查游戏的图形设置。") end
end

local function CreateModeButton(parent, label, value)
    local button = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    button:SetText(label)
    button:SetScript("OnClick", function() SelectVideoSetting(displayMode, value) end)
    return button
end

local function RefreshVideoButton(button, available, selected)
    button:SetEnabled(available)
    button:SetNormalFontObject(selected and GameFontHighlightOutline or GameFontNormalOutline)
    if selected then button:LockHighlight() else button:UnlockHighlight() end
end

local function MonitorRowsHeight(count)
    return (math.max(1, count) - 1) * monitorRowStep + monitorButtonHeight
end

local function SetupMonitorGroup(group)
    group:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Buttons\\WHITE8X8",
        edgeSize = 1,
        insets = { left = 1, right = 1, top = 1, bottom = 1 },
    })
    group:SetBackdropColor(0.07, 0.07, 0.08, 1)
    group:SetBackdropBorderColor(0.48, 0.51, 0.56, 1)

    local scroll = CreateFrame("ScrollFrame", nil, group, "ScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", group, "TOPLEFT", monitorInset, -monitorInset)
    scroll:SetPoint("BOTTOMRIGHT", group, "BOTTOMRIGHT", -monitorInset, monitorInset)
    scroll.ScrollBar:ClearAllPoints()
    scroll.ScrollBar:SetPoint("TOPRIGHT", group, "TOPRIGHT", -5, -5)
    scroll.ScrollBar:SetPoint("BOTTOMRIGHT", group, "BOTTOMRIGHT", -5, 5)
    scroll.ScrollBar:SetHideIfUnscrollable(true)
    scroll:SetPanExtent(monitorRowStep)

    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(1, monitorButtonHeight)
    scroll:SetScrollChild(content)
    scroll:HookScript("OnSizeChanged", function(_, width) content:SetWidth(math.max(1, width)) end)

    local empty = group:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    empty:SetPoint("CENTER")
    empty:SetText("显示器列表不可用")
    group.scroll, group.content, group.empty, group.buttons = scroll, content, empty, {}
end

local function SelectMonitor(button)
    -- A monitor can be disconnected or renamed before the click arrives.
    local option = button.option
    local latest = MonitorOptions()
    local current = latest and latest[option.value + 1]
    if not current or current.label ~= option.label then
        RefreshVideo()
        Status("显示器列表已变化，请重新选择。")
        return
    end
    SelectVideoSetting(displayMonitor, option.value)
end

local function CreateMonitorButton(content, index)
    local button = CreateFrame("Button", nil, content, "UIPanelButtonTemplate")
    local y = -(index - 1) * monitorRowStep
    button:SetPoint("TOPLEFT", content, "TOPLEFT", 0, y)
    button:SetPoint("TOPRIGHT", content, "TOPRIGHT", 0, y)
    button:SetHeight(monitorButtonHeight)
    button:SetScript("OnClick", SelectMonitor)
    local label = button:GetFontString()
    label:ClearAllPoints()
    label:SetPoint("LEFT", button, "LEFT", 8, 0)
    label:SetPoint("RIGHT", button, "RIGHT", -8, 0)
    label:SetWordWrap(false)
    button:HookScript("OnEnter", function(self)
        if not label:IsTruncated() then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(self.option.label)
        GameTooltip:Show()
    end)
    button:HookScript("OnLeave", function(self)
        if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
    end)
    return button
end

local function RefreshMonitorButtons(group, options, current, available)
    local count = #options
    local scroll, content, buttons = group.scroll, group.content, group.buttons
    local height = MonitorRowsHeight(math.min(count, visibleMonitorRows)) + 2 * monitorInset
    local resized = group:GetHeight() ~= height
    if resized then group:SetHeight(height) end
    local rightInset = count > visibleMonitorRows and 26 or monitorInset
    scroll:SetPoint("BOTTOMRIGHT", group, "BOTTOMRIGHT", -rightInset, monitorInset)
    content:SetSize(math.max(1, scroll:GetWidth()), MonitorRowsHeight(count))
    group.empty:SetShown(count == 0)

    local activeIndex
    for index, option in ipairs(options) do
        local button = buttons[index]
        if not button then
            button = CreateMonitorButton(content, index)
            buttons[index] = button
        end
        local selected = current == option.value
        if selected then activeIndex = index end
        button.option = option
        button:SetText(option.label)
        RefreshVideoButton(button, available, selected)
        button:Show()
    end
    for index = count + 1, #buttons do buttons[index]:Hide() end

    scroll:UpdateScrollChildRect()
    local offset, range = scroll:GetVerticalScroll(), scroll:GetVerticalScrollRange()
    local nextOffset = math.min(offset, range)
    if activeIndex and activeIndex ~= group.activeIndex then
        local y = (activeIndex - 1) * monitorRowStep
        if y < nextOffset or y + monitorButtonHeight > nextOffset + scroll:GetHeight() then
            nextOffset = math.min(y, range)
        end
    end
    if nextOffset ~= offset then scroll:SetVerticalScroll(nextOffset) end
    group.activeIndex = activeIndex
    return resized
end

local function AudioSettingsCategory()
    local id = Settings.AUDIO_CATEGORY_ID
    return id and Settings.GetCategory(id)
end

local function VideoSettingsCategory()
    -- The native graphics page has no exported category ID on these clients.
    for _, category in ipairs(SettingsPanel:GetAllCategories()) do
        if category:GetCategorySet() == Settings.CategorySet.Game and category:GetName() == GRAPHICS_LABEL then
            return category
        end
    end
end

local function OpenGameSettings(category)
    if SettingsPanel:IsShown() then
        -- Reopening the Blizzard panel clears its pending changes.
        SettingsPanel:SelectCategory(category)
    else
        Settings.OpenToCategory(category:GetID())
    end
end

Refresh = function()
    refreshing = true
    local masterEnabled = Read("Sound_EnableAllSound")
    for _, view in ipairs(views) do
        for index, channel in ipairs(channels) do
            local row = view.rows[index]
            local volume, enabled = Read(channel.volume), Read(channel.enabled)
            local available = volume ~= nil and volume >= 0 and volume <= 1
            row.slider:SetEnabled(available)
            row.slider:SetValue(available and math.floor(volume * 100 + 0.5) or 0)
            row.value:SetText(available and (math.floor(volume * 100 + 0.5) .. "%") or "—")
            RefreshToggle(row.toggle, enabled)
            row.label:SetTextColor(1, 1, 1, enabled == 1 and masterEnabled == 1 and 1 or 0.5)
        end
        RefreshToggle(view.backgroundToggle, Read(backgroundSound))
    end
    refreshing = false
end

RefreshDevices = function()
    if changingDevice then return end
    for _, view in ipairs(views) do
        if view:IsShown() then view.deviceDropdown:GenerateMenu() end
    end
end

RefreshVideo = function()
    local mode, monitor = Read(displayMode), Read(displayMonitor)
    local options = MonitorOptions() or {}
    local canUpdate = type(UpdateWindow) == "function"
    for _, view in ipairs(views) do
        if view:IsVisible() then
            for value, button in pairs(view.modeButtons) do
                RefreshVideoButton(button, canUpdate and (mode == 0 or mode == 1), mode == value)
            end
            if RefreshMonitorButtons(view.monitorGroup, options, monitor, canUpdate and monitor ~= nil) then
                if view.LayoutControls then
                    view.LayoutControls()
                else
                    view:SetHeight(popupBaseHeight + view.monitorGroup:GetHeight())
                end
            end
        end
    end
end

local function PositionPanel()
    local x, y = minimapAnchor:GetCenter()
    local centerX, centerY = UIParent:GetCenter()
    local buttonScale, parentScale = minimapAnchor:GetEffectiveScale(), UIParent:GetEffectiveScale()
    local right = x * buttonScale >= centerX * parentScale
    local above = y * buttonScale >= centerY * parentScale
    local point = (above and "TOP" or "BOTTOM") .. (right and "RIGHT" or "LEFT")
    local relativePoint = (above and "BOTTOM" or "TOP") .. (right and "LEFT" or "RIGHT")
    panel:ClearAllPoints()
    panel:SetPoint(point, minimapAnchor, relativePoint, right and -4 or 4, above and -4 or 4)
end

local function CreatePanel(parent)
    local panel = CreateFrame("Frame", parent and "wowToolsSoundSettingsPanel" or "wowToolsSoundControlPanel", parent or UIParent,
        not parent and "BasicFrameTemplateWithInset" or nil)
    panel:SetSize(344, popupBaseHeight + MonitorRowsHeight(1) + 2 * monitorInset)
    panel:SetFrameStrata("DIALOG")
    panel:SetClampedToScreen(true)
    panel:SetMovable(true)
    panel:EnableMouse(true)
    panel:RegisterForDrag("LeftButton")
    panel:SetScript("OnDragStart", panel.StartMoving)
    panel:SetScript("OnDragStop", panel.StopMovingOrSizing)
    if parent then
        panel:SetMovable(false)
        panel:SetClampedToScreen(false)
        panel:SetScript("OnDragStart", nil)
        panel:SetScript("OnDragStop", nil)
        local title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        title:SetPoint("TOPLEFT", 12, -12)
        title:SetText("音视频控制")
    else
        panel.TitleText:SetText("音视频控制")
        -- The minimap popup manages its own visibility.
        panel.CloseButton:SetScript("OnClick", function(button) button:GetParent():Hide() end)
        UISpecialFrames[#UISpecialFrames + 1] = "wowToolsSoundControlPanel"
    end
    panel:Hide()
    local rows = {}
    panel.rows = rows

    for index, channel in ipairs(channels) do
        local y = -46 - (index - 1) * 26
        local row = {}
        row.label = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.label:SetPoint("LEFT", panel, "TOPLEFT", 12, y)
        row.label:SetText(channel.label)
        row.slider = CreateFrame("Slider", nil, panel)
        row.slider:SetSize(150, 16)
        row.slider:SetPoint("LEFT", panel, "TOPLEFT", 68, y)
        row.slider:SetOrientation("HORIZONTAL")
        row.slider:SetMinMaxValues(0, 100)
        row.slider:SetValueStep(1)
        row.slider:SetObeyStepOnDrag(true)
        local track = row.slider:CreateTexture(nil, "BACKGROUND")
        track:SetHeight(6)
        track:SetPoint("LEFT")
        track:SetPoint("RIGHT")
        track:SetColorTexture(0.25, 0.28, 0.32, 1)
        row.slider:SetThumbTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")
        row.slider:GetThumbTexture():SetSize(20, 20)
        row.value = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.value:SetPoint("LEFT", row.slider, "RIGHT", 6, 0)
        row.value:SetWidth(40)
        row.value:SetJustifyH("RIGHT")
        row.toggle = CreateToggle(panel, channel.enabled)
        row.toggle:SetPoint("CENTER", panel, "TOPLEFT", 303, y)
        row.slider:SetScript("OnValueChanged", function(_, value)
            if refreshing then return end
            value = Number(value)
            if not value then return end
            local percent = math.max(0, math.min(100, math.floor(value + 0.5)))
            local current = Read(channel.volume)
            if current == nil or current < 0 or current > 1 then Refresh(); return end
            local ok = math.abs(current - percent / 100) < 0.000001 or Write(channel.volume, percent / 100)
            Refresh()
            Status(ok and "" or "音量设置失败，请重试。")
        end)
        row.slider:EnableMouseWheel(true)
        row.slider:SetScript("OnMouseWheel", function(self, delta)
            if self:IsEnabled() then self:SetValue(self:GetValue() + delta) end
        end)
        rows[index] = row
    end

    panel.backgroundToggle = CreateToggle(panel, backgroundSound)
    panel.backgroundToggle:SetPoint("LEFT", panel, "TOPLEFT", 12, -176)
    panel.backgroundToggle.Text:SetText("背景声音")

    local controlRows = {}
    local function AddControl(label, y, frameType, template)
        local title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        title:SetPoint("LEFT", panel, "TOPLEFT", 12, y)
        title:SetText(label)
        local control = CreateFrame(frameType, nil, panel, template)
        control:SetSize(256, 25)
        control:SetPoint("TOPLEFT", 76, y + 12)
        controlRows[#controlRows + 1] = { title = title, control = control }
        return control
    end
    panel.deviceDropdown = AddControl("输出设备", -218, "DropdownButton", "WowStyle1DropdownTemplate")
    panel.deviceDropdown:SetupMenu(function(dropdown, root)
        -- The native dropdown also calls this on every open, refreshing hotplugged devices.
        local devices = OutputDevices()
        local current = Read("Sound_OutputDriverIndex")
        local available = devices ~= nil and #devices > 0
        dropdown:SetEnabled(available and current ~= nil and type(Sound_GameSystem_RestartSoundSystem) == "function")
        dropdown:SetDefaultText(not devices and "设备列表不可用" or not available and "未找到输出设备" or "请选择输出设备")
        root:SetScrollMode(200)
        for _, device in ipairs(devices or {}) do
            root:CreateRadio(device.name,
                function(data) return Read("Sound_OutputDriverIndex") == data.index end,
                function(data) SelectDevice(data.index, data.name) end, device)
        end
    end)
    local modeRow = AddControl("显示模式", -246, "Frame")
    local windowed = CreateModeButton(modeRow, "窗口化", 0)
    windowed:SetPoint("TOPLEFT", modeRow)
    windowed:SetPoint("BOTTOMRIGHT", modeRow, "BOTTOM", -4, 0)
    local fullscreen = CreateModeButton(modeRow, "全屏", 1)
    fullscreen:SetPoint("TOPLEFT", modeRow, "TOP", 4, 0)
    fullscreen:SetPoint("BOTTOMRIGHT", modeRow)
    panel.modeButtons = { [0] = windowed, [1] = fullscreen }

    panel.monitorGroup = AddControl("显示器", -274, "Frame", "BackdropTemplate")
    SetupMonitorGroup(panel.monitorGroup)

    local function AddSettingsButton(label, getCategory)
        local button = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
        button:SetSize(112, 24)
        button:SetText(label)
        button:SetScript("OnClick", function()
            local category = getCategory()
            if not category or not pcall(OpenGameSettings, category) then
                Status(label .. "暂不可用。")
                return
            end
            if not parent then panel:Hide() end
            WoWTools.settings.window:Hide()
        end)
        return button
    end
    local audioSettings = AddSettingsButton("音频设置", AudioSettingsCategory)
    audioSettings:SetPoint("TOPLEFT", panel.monitorGroup, "BOTTOMLEFT", 0, -8)
    local videoSettings = AddSettingsButton("视频设置", VideoSettingsCategory)
    videoSettings:SetPoint("LEFT", audioSettings, "RIGHT", 8, 0)

    panel.status = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    panel.status:SetPoint("BOTTOMLEFT", 12, 10)
    panel.status:SetWidth(320)
    panel.status:SetJustifyH("LEFT")
    panel:SetScript("OnShow", function(self)
        if not parent then PositionPanel() end
        self.monitorGroup.activeIndex = nil
        Status()
        Refresh()
        RefreshDevices()
        RefreshVideo()
        self:RegisterEvent("CVAR_UPDATE")
        self:RegisterEvent("SOUND_DEVICE_UPDATE")
        self:RegisterEvent("DISPLAY_SIZE_CHANGED")
        self:RegisterEvent("ADAPTER_LIST_CHANGED")
    end)
    panel:SetScript("OnHide", function(self)
        self:UnregisterEvent("CVAR_UPDATE")
        self:UnregisterEvent("SOUND_DEVICE_UPDATE")
        self:UnregisterEvent("DISPLAY_SIZE_CHANGED")
        self:UnregisterEvent("ADAPTER_LIST_CHANGED")
        self.deviceDropdown:CloseMenu()
        GameTooltip:Hide()
    end)
    panel:SetScript("OnEvent", function(_, event, key)
        if refreshing or changingDevice or changingWindow then return end
        if event == "SOUND_DEVICE_UPDATE" then RefreshDevices()
        elseif event == "DISPLAY_SIZE_CHANGED" or event == "ADAPTER_LIST_CHANGED" then RefreshVideo()
        elseif type(key) == "string" and Readable(key) then
            local name = key:lower()
            if name == "sound_outputdriverindex" then RefreshDevices()
            elseif name:match("^sound_") then Refresh()
            elseif name == "gxmaximize" or name == "gxmonitor" then RefreshVideo() end
        end
    end)
    if parent then
        panel:ClearAllPoints()
        panel:SetAllPoints(parent)
        local function Layout()
            local width, height = math.max(360, panel:GetWidth()), math.max(420, panel:GetHeight())
            local rowCount = #rows + #controlRows
            local step = math.min(64, math.max(32, (height - 160) / (rowCount + 1)))
            -- Leave space below the monitor group for the shortcuts and status.
            step = math.min(step, (height - 128 - panel.monitorGroup:GetHeight()) / rowCount)
            for index, row in ipairs(rows) do
                local y = -76 - (index - 1) * step
                row.label:ClearAllPoints()
                row.label:SetPoint("LEFT", panel, "TOPLEFT", 16, y)
                row.slider:ClearAllPoints()
                row.slider:SetPoint("LEFT", panel, "TOPLEFT", 100, y)
                row.slider:SetWidth(width - 270)
                row.toggle:ClearAllPoints()
                row.toggle:SetPoint("RIGHT", panel, "TOPRIGHT", -16, y)
            end
            local backgroundY = -76 - #rows * step
            panel.backgroundToggle:ClearAllPoints()
            panel.backgroundToggle:SetPoint("LEFT", panel, "TOPLEFT", 16, backgroundY)
            for index, row in ipairs(controlRows) do
                local y = backgroundY - index * step
                row.title:ClearAllPoints()
                row.title:SetPoint("LEFT", panel, "TOPLEFT", 16, y)
                row.control:ClearAllPoints()
                row.control:SetPoint("TOPLEFT", 100, y + 12)
                row.control:SetWidth(width - 116)
            end
            panel.status:SetWidth(width - 32)
        end
        panel.LayoutControls = Layout
        panel:SetScript("OnSizeChanged", Layout)
        Layout()
    end
    views[#views + 1] = panel
    return panel
end

local function Toggle()
    if not minimapAnchor then return end
    if not panel then panel = CreatePanel() end
    panel:SetShown(not panel:IsShown())
end

WoWTools.modules.sound_control = {
    Toggle = Toggle,
    UpdateMinimapAnchor = function(anchor)
        minimapAnchor = anchor
        if panel and panel:IsShown() then PositionPanel() end
    end,
    IsShown = function()
        return panel and panel:IsShown() or false
    end,
    BuildSettings = function(parent)
        if not embeddedPanel then embeddedPanel = CreatePanel(parent) end
        embeddedPanel:Show()
        return embeddedPanel
    end,
}
SLASH_WOWTOOLSSOUND1 = "/wowsound"
SlashCmdList.WOWTOOLSSOUND = Toggle
