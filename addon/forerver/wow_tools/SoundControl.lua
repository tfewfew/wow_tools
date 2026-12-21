-- Forever's sound and display controls.
local channels = {
    { label = "主音量", volume = "Sound_MasterVolume", enabled = "Sound_EnableAllSound" },
    { label = "音效", volume = "Sound_SFXVolume", enabled = "Sound_EnableSFX" },
    { label = "音乐", volume = "Sound_MusicVolume", enabled = "Sound_EnableMusic" },
    { label = "环境音", volume = "Sound_AmbienceVolume", enabled = "Sound_EnableAmbience" },
    { label = "对话", volume = "Sound_DialogVolume", enabled = "Sound_EnableDialog" },
}
local backgroundSound = "Sound_EnableSoundWhenGameIsInBG"
local outputDevice, outputName = "Sound_OutputDriverIndex", "Sound_OutputDriverName"
local displayMode, displayMonitor = "gxMaximize", "gxMonitor"
local optionButtonHeight, optionRowStep, maxVisibleOptionRows, optionInset = 24, 28, 3, 4
local controlHeight, popupBaseHeight = 25, 304
local panel, embeddedPanel, minimapAnchor, refreshing, changingDevice, changingWindow
local views = {}
local Refresh, RefreshVideo

local function Readable(value)
    return not (issecretvalue and issecretvalue(value))
end

local function Number(value)
    if not Readable(value) then return nil end
    if type(value) ~= "string" and type(value) ~= "number" then return nil end
    local number = tonumber(value)
    if number and number == number and number ~= math.huge and number ~= -math.huge then return number end
end

local function ReadCVar(key)
    local getter = C_CVar and C_CVar.GetCVar or GetCVar
    if not getter then return nil end
    local ok, value = pcall(getter, key)
    if ok and Readable(value) then return value end
end

local function Read(key)
    return Number(ReadCVar(key))
end

local function Set(key, value)
    local setter = C_CVar and C_CVar.SetCVar or SetCVar
    if not setter then return false end
    local ok, result = pcall(setter, key, tostring(value))
    return ok and Readable(result) and result ~= false
end

local function Write(key, value)
    if not Set(key, value) then return false end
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

-- Driver zero follows Windows even when the client localizes its display label.
local defaultDriver = "System Default"

local function ReadOutput()
    if type(Sound_GameSystem_GetNumOutputDrivers) ~= "function"
        or type(Sound_GameSystem_GetOutputDriverNameByIndex) ~= "function" then return nil end
    local ok, count = pcall(Sound_GameSystem_GetNumOutputDrivers)
    count = ok and Number(count) or nil
    if not count or count < 0 or count > 256 or count ~= math.floor(count) then return nil end
    local devices = {}
    for index = 0, count - 1 do
        local read, name = pcall(Sound_GameSystem_GetOutputDriverNameByIndex, index)
        if not read or not Readable(name) or type(name) ~= "string" or name == "" then return nil end
        devices[index + 1] = { value = index, label = name, driver = index == 0 and defaultDriver or name }
    end
    local index, name = Read(outputDevice), ReadCVar(outputName)
    if not index or index < 0 or index ~= math.floor(index) or type(name) ~= "string" or name == "" then return nil end
    if devices[1] and (name == devices[1].label or name == "Primary Sound Driver") then name = defaultDriver end
    return { devices = devices, index = index, name = name }
end

local function FindDriver(state, name)
    if not state then return nil end
    local match
    for _, device in ipairs(state.devices) do
        if device.driver == name then
            if match then return nil end -- Identical names cannot identify a physical device.
            match = device
        end
    end
    return match
end

local function OutputState()
    -- The client exposes separate getters. Reject a partial or changing enumeration.
    local first, state = ReadOutput(), ReadOutput()
    if not first or not state or first.index ~= state.index or first.name ~= state.name
        or #first.devices ~= #state.devices then return nil end
    for i, device in ipairs(state.devices) do
        if device.label ~= first.devices[i].label then return nil end
    end
    local current = FindDriver(state, state.name)
    if current and current.value == state.index then state.current = current end
    -- Keep button positions stable when Windows swaps two driver indices.
    table.sort(state.devices, function(a, b)
        if a.value == 0 or b.value == 0 then return b.value ~= 0 end
        return a.label < b.label
    end)
    return state
end

local function ApplyDriver(state, name)
    local target = FindDriver(state, name)
    if not target then return false end
    -- Re-resolve on every attempt, including rollback. Never replay a saved index.
    if not Set(outputDevice, target.value) then return false end
    local pending = OutputState()
    local mapped = FindDriver(pending, name)
    if not mapped or mapped.value ~= pending.index then return false end
    if pending.name ~= name then
        if not Set(outputName, name) then return false end
        pending = OutputState()
    end
    if not pending or not pending.current or pending.current.driver ~= name then return false end
    local ok, result = pcall(Sound_GameSystem_RestartSoundSystem)
    return ok and Readable(result) and result ~= false
end

local pendingSelection

local function SelectDevice(option)
    if changingDevice then return end
    pendingSelection = nil
    local name = option.driver
    local before = OutputState()
    local target = FindDriver(before, name)
    if not target then
        Refresh()
        Status("输出设备已变化或名称重复，请重新选择。")
        return
    end
    if type(Sound_GameSystem_RestartSoundSystem) ~= "function" then
        Refresh()
        Status("客户端的声音设备切换接口不可用。")
        return
    end

    local function Apply(state, driver)
        changingDevice = true
        local applied = ApplyDriver(state, driver)
        changingDevice = false
        return applied, Refresh()
    end

    local function Failed(state)
        local previous = before.current
        if previous and previous.driver ~= name and FindDriver(state, previous.driver) then
            local restored, final = Apply(state, previous.driver)
            if restored and final and final.current and final.current.driver == previous.driver then
                Status("切换失败，已恢复原输出设备。")
                return
            end
        end
        Status("无法确认输出设备，请检查游戏声音设置。")
    end

    local function NeedsRemap(state)
        local mapped = FindDriver(state, name)
        return mapped and mapped.value ~= target.value and state.index == target.value
    end

    local applied, after = Apply(before, name)
    local remap = NeedsRemap(after)
    if remap then applied, after = Apply(after, name) end
    if not applied then Failed(after); return end

    -- A restart may rebuild the driver table after returning. A newer click or
    -- closing both views cancels this check. Never overwrite a new selection.
    pendingSelection = target
    Status("正在确认输出设备…")
    C_Timer.After(0.5, function()
        if pendingSelection ~= target then return end
        pendingSelection = nil
        local state = Refresh()
        if not remap and NeedsRemap(state) then
            local corrected, final = Apply(state, name)
            if not corrected then Failed(final); return end
            state = final
        end
        if state and state.current and state.current.driver == name then
            Status("声音输出设备已切换。")
        else
            Status("无法确认输出设备，请检查游戏声音设置。")
        end
    end)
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

local function RefreshOptionButton(button, available, selected)
    button:SetEnabled(available)
    button:SetNormalFontObject(selected and GameFontHighlightOutline or GameFontNormalOutline)
    if selected then button:LockHighlight() else button:UnlockHighlight() end
end

local function OptionRowsHeight(count)
    return (math.max(1, count) - 1) * optionRowStep + optionButtonHeight
end

local function SetupOptionGroup(group, selectOption)
    group:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Buttons\\WHITE8X8",
        edgeSize = 1,
        insets = { left = 1, right = 1, top = 1, bottom = 1 },
    })
    group:SetBackdropColor(0.07, 0.07, 0.08, 1)
    group:SetBackdropBorderColor(0.48, 0.51, 0.56, 1)

    local scroll = CreateFrame("ScrollFrame", nil, group, "ScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", group, "TOPLEFT", optionInset, -optionInset)
    scroll:SetPoint("BOTTOMRIGHT", group, "BOTTOMRIGHT", -optionInset, optionInset)
    scroll.ScrollBar:ClearAllPoints()
    scroll.ScrollBar:SetPoint("TOPRIGHT", group, "TOPRIGHT", -5, -5)
    scroll.ScrollBar:SetPoint("BOTTOMRIGHT", group, "BOTTOMRIGHT", -5, 5)
    scroll.ScrollBar:SetHideIfUnscrollable(true)
    scroll:SetPanExtent(optionRowStep)

    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(1, optionButtonHeight)
    scroll:SetScrollChild(content)
    scroll:HookScript("OnSizeChanged", function(_, width) content:SetWidth(math.max(1, width)) end)

    local empty = group:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    empty:SetPoint("CENTER")
    group.scroll, group.content, group.empty, group.buttons = scroll, content, empty, {}
    group.selectOption, group.optionCount = selectOption, 0
end

local function SelectMonitor(option)
    -- A monitor can be disconnected or renamed before the click arrives.
    local latest = MonitorOptions()
    local current = latest and latest[option.value + 1]
    if not current or current.label ~= option.label then
        RefreshVideo()
        Status("显示器列表已变化，请重新选择。")
        return
    end
    SelectVideoSetting(displayMonitor, option.value)
end

local function CreateOptionButton(group, index)
    local content = group.content
    local button = CreateFrame("Button", nil, content, "UIPanelButtonTemplate")
    local y = -(index - 1) * optionRowStep
    button:SetPoint("TOPLEFT", content, "TOPLEFT", 0, y)
    button:SetPoint("TOPRIGHT", content, "TOPRIGHT", 0, y)
    button:SetHeight(optionButtonHeight)
    -- A refresh can rebind this button between mouse down and mouse up.
    if group.selectOption == SelectDevice then
        button:HookScript("OnMouseDown", function(self, mouseButton)
            if mouseButton == "LeftButton" then self.pressedOption = self.option end
        end)
    end
    button:SetScript("OnClick", function(self)
        local option = self.pressedOption or self.option
        self.pressedOption = nil
        group.selectOption(option)
    end)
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

local function RefreshOptionButtons(group, options, current, available, emptyMessage)
    local count = #options
    local buttons = group.buttons
    group.empty:SetText(emptyMessage)
    group.empty:SetShown(count == 0)

    local selectedIndex
    for index, option in ipairs(options) do
        local button = buttons[index]
        if not button then
            button = CreateOptionButton(group, index)
            buttons[index] = button
        end
        local selected = current == option.value
        if selected then selectedIndex = index end
        button.option = option
        button:SetText(option.label)
        RefreshOptionButton(button, available, selected)
        button:Show()
    end
    for index = count + 1, #buttons do buttons[index]:Hide() end
    group.optionCount, group.selectedIndex = count, selectedIndex
end

local function LayoutOptionGroup(group, visibleRows)
    local scroll, content = group.scroll, group.content
    local count, selectedIndex = group.optionCount, group.selectedIndex
    local height = OptionRowsHeight(visibleRows) + 2 * optionInset
    local resized = group:GetHeight() ~= height
    if resized then group:SetHeight(height) end
    local rightInset = count > visibleRows and 26 or optionInset
    scroll:SetPoint("BOTTOMRIGHT", group, "BOTTOMRIGHT", -rightInset, optionInset)
    content:SetSize(math.max(1, scroll:GetWidth()), OptionRowsHeight(count))
    scroll:UpdateScrollChildRect()
    local offset, range = scroll:GetVerticalScroll(), scroll:GetVerticalScrollRange()
    local nextOffset = math.min(offset, range)
    if selectedIndex and (resized or selectedIndex ~= group.activeIndex) then
        local y = (selectedIndex - 1) * optionRowStep
        if y < nextOffset or y + optionButtonHeight > nextOffset + scroll:GetHeight() then
            nextOffset = math.min(y, range)
        end
    end
    if nextOffset ~= offset then scroll:SetVerticalScroll(nextOffset) end
    group.activeIndex = selectedIndex
    return height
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
    if refreshing or changingDevice then return end
    refreshing = true
    local state = OutputState()
    local current = state and state.current and state.current.value
    local canSwitch = state ~= nil and type(Sound_GameSystem_RestartSoundSystem) == "function"
    local emptyMessage = state and "未找到输出设备" or "输出设备状态不可用"
    local background = Read(backgroundSound)
    local levels = {}
    for i, channel in ipairs(channels) do
        levels[i] = { volume = Read(channel.volume), enabled = Read(channel.enabled) }
    end
    for _, view in ipairs(views) do
        if view:IsVisible() then
            for index, level in ipairs(levels) do
                local row = view.rows[index]
                local volume, enabled = level.volume, level.enabled
                local available = volume ~= nil and volume >= 0 and volume <= 1
                local percent = available and math.floor(volume * 100 + 0.5)
                row.slider:SetEnabled(available)
                row.slider:SetValue(percent or 0)
                row.value:SetText(available and (percent .. "%") or "—")
                RefreshToggle(row.toggle, enabled)
                row.label:SetTextColor(1, 1, 1, enabled == 1 and levels[1].enabled == 1 and 1 or 0.5)
            end
            RefreshToggle(view.backgroundToggle, background)
            local group = view.outputGroup
            local count, selected = group.optionCount, group.selectedIndex
            RefreshOptionButtons(group, state and state.devices or {}, current, canSwitch, emptyMessage)
            if count ~= group.optionCount or selected ~= group.selectedIndex then view.LayoutControls() end
        end
    end
    refreshing = false
    return state
end

-- Some device changes arrive before the audio backend has finished restarting.
local audioTicker
local function UpdateAudioTicker()
    for _, view in ipairs(views) do
        if view:IsVisible() then
            if not audioTicker then audioTicker = C_Timer.NewTicker(1, Refresh) end
            return
        end
    end
    pendingSelection = nil
    if audioTicker then audioTicker:Cancel(); audioTicker = nil end
end

RefreshVideo = function()
    local mode, monitor = Read(displayMode), Read(displayMonitor)
    local options = MonitorOptions() or {}
    local canUpdate = type(UpdateWindow) == "function"
    for _, view in ipairs(views) do
        if view:IsVisible() then
            for value, button in pairs(view.modeButtons) do
                RefreshOptionButton(button, canUpdate and (mode == 0 or mode == 1), mode == value)
            end
            RefreshOptionButtons(view.monitorGroup, options, monitor, canUpdate and monitor ~= nil, "显示器列表不可用")
            view.LayoutControls()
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
    panel:SetSize(344, popupBaseHeight + 2 * (OptionRowsHeight(1) + 2 * optionInset))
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
    local function AddControl(label, template)
        local title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        title:SetText(label)
        local control = CreateFrame("Frame", nil, panel, template)
        control:SetSize(256, controlHeight)
        controlRows[#controlRows + 1] = { title = title, control = control }
        return control
    end
    panel.outputGroup = AddControl("输出设备", "BackdropTemplate")
    SetupOptionGroup(panel.outputGroup, SelectDevice)
    local modeRow = AddControl("显示模式")
    local windowed = CreateModeButton(modeRow, "窗口化", 0)
    windowed:SetPoint("TOPLEFT", modeRow)
    windowed:SetPoint("BOTTOMRIGHT", modeRow, "BOTTOM", -4, 0)
    local fullscreen = CreateModeButton(modeRow, "全屏", 1)
    fullscreen:SetPoint("TOPLEFT", modeRow, "TOP", 4, 0)
    fullscreen:SetPoint("BOTTOMRIGHT", modeRow)
    panel.modeButtons = { [0] = windowed, [1] = fullscreen }

    panel.monitorGroup = AddControl("显示器", "BackdropTemplate")
    SetupOptionGroup(panel.monitorGroup, SelectMonitor)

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
        self.outputGroup.activeIndex = nil
        self.monitorGroup.activeIndex = nil
        Status()
        Refresh()
        RefreshVideo()
        UpdateAudioTicker()
        self:RegisterEvent("CVAR_UPDATE")
        self:RegisterEvent("SOUND_DEVICE_UPDATE")
        self:RegisterEvent("DISPLAY_SIZE_CHANGED")
        self:RegisterEvent("ADAPTER_LIST_CHANGED")
    end)
    panel:SetScript("OnHide", function(self)
        UpdateAudioTicker()
        self:UnregisterEvent("CVAR_UPDATE")
        self:UnregisterEvent("SOUND_DEVICE_UPDATE")
        self:UnregisterEvent("DISPLAY_SIZE_CHANGED")
        self:UnregisterEvent("ADAPTER_LIST_CHANGED")
        GameTooltip:Hide()
    end)
    panel:SetScript("OnEvent", function(_, event, key)
        if refreshing or changingDevice or changingWindow then return end
        if event == "SOUND_DEVICE_UPDATE" then Refresh()
        elseif event == "DISPLAY_SIZE_CHANGED" or event == "ADAPTER_LIST_CHANGED" then RefreshVideo()
        elseif type(key) == "string" and Readable(key) then
            local name = key:lower()
            if name:match("^sound_") then Refresh()
            elseif name == "gxmaximize" or name == "gxmonitor" then RefreshVideo() end
        end
    end)
    local function LayoutControlRows(labelX, controlX, width, y, step)
        for _, row in ipairs(controlRows) do
            row.title:ClearAllPoints()
            row.title:SetPoint("LEFT", panel, "TOPLEFT", labelX, y)
            row.control:ClearAllPoints()
            row.control:SetPoint("TOPLEFT", controlX, y + 12)
            row.control:SetWidth(width)
            y = y - step - (row.control:GetHeight() - controlHeight)
        end
    end

    local function Layout()
        local outputRows = math.min(maxVisibleOptionRows, math.max(1, panel.outputGroup.optionCount))
        local monitorRows = math.min(maxVisibleOptionRows, math.max(1, panel.monitorGroup.optionCount))
        if parent then
            local width, height = math.max(360, panel:GetWidth()), math.max(420, panel:GetHeight())
            local rowCount = #rows + #controlRows
            local fixedHeight = 128 - controlHeight
            -- Reserve a full control height per row before sharing space between the two lists.
            local listPadding = 2 * (OptionRowsHeight(1) + 2 * optionInset - optionRowStep)
            local rowBudget = math.floor((height - fixedHeight - rowCount * controlHeight - listPadding) / optionRowStep)
            outputRows = math.min(outputRows, math.max(math.ceil(rowBudget / 2), rowBudget - monitorRows))
            monitorRows = math.min(monitorRows, rowBudget - outputRows)
            local outputHeight = LayoutOptionGroup(panel.outputGroup, outputRows)
            local monitorHeight = LayoutOptionGroup(panel.monitorGroup, monitorRows)
            local step = math.min(64, math.max(32, (height - 160) / (rowCount + 1)),
                (height - fixedHeight - outputHeight - monitorHeight) / rowCount)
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
            LayoutControlRows(16, 100, width - 116, backgroundY - step, step)
            panel.status:SetWidth(width - 32)
        else
            local outputHeight = LayoutOptionGroup(panel.outputGroup, outputRows)
            local monitorHeight = LayoutOptionGroup(panel.monitorGroup, monitorRows)
            LayoutControlRows(12, 76, 256, -218, 28)
            panel:SetHeight(popupBaseHeight + outputHeight + monitorHeight)
        end
    end
    panel.LayoutControls = Layout
    if parent then
        panel:ClearAllPoints()
        panel:SetAllPoints(parent)
        panel:SetScript("OnSizeChanged", Layout)
    end
    Layout()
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
