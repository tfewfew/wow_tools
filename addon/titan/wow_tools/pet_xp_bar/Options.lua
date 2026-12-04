local Addon = WoWTools.petXPBar
local Compat = Addon.Compat

local PURPLE = { r = 108 / 255, g = 0, b = 187 / 255 }
local BLUE = { r = 8 / 255, g = 36 / 255, b = 161 / 255 }
local minXPTextFontSize, maxXPTextFontSize = 8, 24

local DEFAULTS = {
    showXPBar = true,
    showPetLevel = true,
    xpTextMode = "percent",
    showXPPercent = false,
    xpPercentDecimals = 0,
    xpTextFontSize = 9,
    alwaysShowXPBar = false,
    alwaysShowPetLevel = false,
    locked = false,
    barWidth = Compat.isForever and 102 or 46,
    barHeight = Compat.isForever and 9 or 8,
    borderThickness = 1,
    badgeSize = Compat.isForever and 24 or 23,
    badgeFontSize = 10,
    showBadgeBackground = Compat.isForever,
    badgeX = Compat.isForever and -7 or 7,
    badgeY = Compat.isForever and -15 or 0,
}
Addon.DEFAULTS = DEFAULTS

local function CopyColor(color)
    return { r = color.r, g = color.g, b = color.b }
end

local function DefaultBadgeColor()
    return { r = 1, g = Compat.isForever and 1 or 0.82, b = Compat.isForever and 1 or 0 }
end

function Addon.InitializeDB()
    Addon.db = Addon.GetSettings().db
    local db = Addon.db
    if db.xpTextMode ~= "percent" and db.xpTextMode ~= "value" and db.xpTextMode ~= "none" then
        db.xpTextMode = DEFAULTS.xpTextMode
    elseif db.showXPPercent == nil then
        -- Older host settings displayed the chosen text continuously to one decimal place.
        db.showXPPercent = true
        db.xpPercentDecimals = 1
    end

    for key, value in pairs(DEFAULTS) do
        if Addon.db[key] == nil then
            Addon.db[key] = value
        end
    end
    local size = tonumber(db.xpTextFontSize)
    if not size or size ~= size then size = DEFAULTS.xpTextFontSize end
    db.xpTextFontSize = math.floor(math.max(minXPTextFontSize, math.min(maxXPTextFontSize, size)) + 0.5)

    if type(Addon.db.badgeTextColor) ~= "table" then
        Addon.db.badgeTextColor = DefaultBadgeColor()
    end
    if type(Addon.db.xpColor) ~= "table" then
        Addon.db.xpColor = CopyColor(Compat.isForever and PURPLE or BLUE)
    end
end

function Addon.BuildOptions(parent)
    local controls = {}
    local colorRadios = {}
    local customLabel
    local customSample
    local precisionRadios = {}
    local textRadios = {}
    local sliders = {}
    local refreshingSliders = false

    local function ColorToHex(color)
        local r = math.floor((color.r or 0) * 255 + 0.5)
        local g = math.floor((color.g or 0) * 255 + 0.5)
        local b = math.floor((color.b or 0) * 255 + 0.5)
        return string.format("#%02X%02X%02X", r, g, b)
    end

    local function SameColor(a, b)
        return a and b and math.abs(a.r - b.r) < 0.001 and math.abs(a.g - b.g) < 0.001 and math.abs(a.b - b.b) < 0.001
    end

    local function Apply()
        Addon.Refresh()
    end

    local function RefreshControls()
        refreshingSliders = true
        for key, slider in pairs(sliders) do
            slider:SetValue(tonumber(Addon.db[key]) or DEFAULTS[key])
        end
        refreshingSliders = false
        for key, check in pairs(controls) do
            check:SetChecked(Addon.db[key])
        end
        local mode = Addon.db.xpColorMode
        if not mode then
            if SameColor(Addon.db.xpColor, PURPLE) then
                mode = "purple"
            elseif SameColor(Addon.db.xpColor, BLUE) then
                mode = "blue"
            else
                mode = "custom"
            end
        end
        for key, radio in pairs(colorRadios) do
            radio:SetChecked(key == mode)
        end
        for key, radio in pairs(textRadios) do
            radio:SetChecked(key == Addon.db.xpTextMode)
        end
        for decimals, radio in pairs(precisionRadios) do
            radio:SetChecked((Addon.db.xpPercentDecimals == 1 and 1 or 0) == decimals)
        end
        if customSample then
            local color = mode == "custom" and Addon.db.xpColor or { r = 1, g = 1, b = 1 }
            customSample:SetColorTexture(color.r, color.g, color.b)
        end
        if customLabel then
            customLabel:SetText(mode == "custom" and ("自定义颜色（" .. ColorToHex(Addon.db.xpColor) .. "）") or "自定义颜色")
        end
    end

    local function SetColor(color, mode)
        Addon.db.xpColor = CopyColor(color)
        Addon.db.xpColorMode = mode
        RefreshControls()
        Apply()
    end

    local function ResetDefaults()
        for key, value in pairs(DEFAULTS) do
            Addon.db[key] = value
        end
        Addon.db.badgeTextColor = DefaultBadgeColor()
        Addon.db.xpColor = CopyColor(Compat.isForever and PURPLE or BLUE)
        Addon.db.xpColorMode = Compat.isForever and "purple" or "blue"
        RefreshControls()
        Addon.ApplyXPTextFontSize()
        Apply()
        if Addon.ResetPosition then
            Addon.ResetPosition()
        end
    end
    Addon.ResetDefaults = ResetDefaults

    local scroll = CreateFrame("ScrollFrame", nil, parent, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT")
    scroll:SetPoint("BOTTOMRIGHT", -26, 40)
    local panel = CreateFrame("Frame", nil, scroll)
    panel.name = "宠物经验"
    panel:SetSize(math.max(1, parent:GetWidth() - 26), 760)
    scroll:SetScrollChild(panel)
    scroll:SetScript("OnSizeChanged", function(_, width) panel:SetWidth(math.max(1, width)) end)
    Addon.optionsPanel = panel
    Addon.RefreshControls = RefreshControls

    local title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -16)
    title:SetText("宠物经验")

    local subtitle = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    subtitle:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -8)
    subtitle:SetText("猎人宠物经验条与等级显示")

    local function MakeCheckbox(label, key, y, x)
        local check = CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate")
        check:SetPoint("TOPLEFT", x or 16, y)
        local textRegion = check.Text or check.text
        if textRegion then
            textRegion:SetText(label)
        end
        controls[key] = check
        check:SetScript("OnShow", function(self)
            if Addon.db then
                self:SetChecked(Addon.db[key])
            end
        end)
        check:SetScript("OnClick", function(self)
            Addon.db[key] = self:GetChecked() and true or false
            Apply()
        end)
        return check
    end

    MakeCheckbox("显示经验条", "showXPBar", -58)
    MakeCheckbox("显示宠物等级", "showPetLevel", -58, 240)

    local behaviorTitle = panel:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    behaviorTitle:SetPoint("TOPLEFT", 16, -96)
    behaviorTitle:SetText("显示规则")

    MakeCheckbox("始终显示经验条", "alwaysShowXPBar", -120)
    MakeCheckbox("始终显示宠物等级", "alwaysShowPetLevel", -120, 240)

    local behaviorNote = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    behaviorNote:SetPoint("TOPLEFT", 16, -152)
    behaviorNote:SetWidth(430)
    behaviorNote:SetJustifyH("LEFT")
    behaviorNote:SetText(
        "宠物无法获得经验时自动隐藏经验条，满级时自动隐藏等级。"
    )

    local appearanceTitle = panel:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    appearanceTitle:SetPoint("TOPLEFT", 16, -194)
    appearanceTitle:SetText("经验条颜色")

    local function MakeButton(label, x, y, width, onClick)
        local button = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
        button:SetSize(width, 22)
        button:SetPoint("TOPLEFT", x, y)
        button:SetText(label)
        button:SetScript("OnClick", onClick)
        return button
    end

    local function MakeColorRadio(key, label, color, y)
        local radio = CreateFrame("CheckButton", nil, panel, "UIRadioButtonTemplate")
        radio:SetPoint("TOPLEFT", 16, y)
        colorRadios[key] = radio

        local sample = panel:CreateTexture(nil, "ARTWORK")
        sample:SetSize(18, 18)
        sample:SetPoint("LEFT", radio, "RIGHT", 4, 0)
        sample:SetColorTexture(color.r, color.g, color.b)

        local textRegion = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        textRegion:SetPoint("LEFT", sample, "RIGHT", 8, 0)
        textRegion:SetText(label)

        radio:SetScript("OnClick", function()
            SetColor(color, key)
        end)
        return radio, textRegion
    end

    MakeColorRadio("purple", "无限服紫色", PURPLE, -218)
    MakeColorRadio("blue", "经典蓝色", BLUE, -248)

    local customRadio = CreateFrame("CheckButton", nil, panel, "UIRadioButtonTemplate")
    customRadio:SetPoint("TOPLEFT", 16, -278)
    colorRadios.custom = customRadio

    customSample = panel:CreateTexture(nil, "ARTWORK")
    customSample:SetSize(18, 18)
    customSample:SetPoint("LEFT", customRadio, "RIGHT", 4, 0)
    customSample:SetColorTexture(1, 1, 1)

    customLabel = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    customLabel:SetPoint("LEFT", customSample, "RIGHT", 8, 0)
    customLabel:SetText("自定义颜色")

    local function OpenColorPicker()
        local old = CopyColor(Addon.db.xpColor)
        local oldMode = Addon.db.xpColorMode
        Addon.db.xpColorMode = "custom"
        RefreshControls()

        local function changed()
            local r, g, b = ColorPickerFrame:GetColorRGB()
            customSample:SetColorTexture(r, g, b)
            SetColor({ r = r, g = g, b = b }, "custom")
        end
        local function cancelled(previous)
            local restore = (type(previous) == "table" and previous.r) and previous or old
            customSample:SetColorTexture(restore.r, restore.g, restore.b)
            SetColor(restore, oldMode)
        end

        if ColorPickerFrame.SetupColorPickerAndShow then
            ColorPickerFrame:SetupColorPickerAndShow({
                r = old.r,
                g = old.g,
                b = old.b,
                swatchFunc = changed,
                cancelFunc = cancelled,
                hasOpacity = false,
            })
        else
            ColorPickerFrame.hasOpacity = false
            ColorPickerFrame.previousValues = old
            ColorPickerFrame.func = changed
            ColorPickerFrame.cancelFunc = cancelled
            ColorPickerFrame:SetColorRGB(old.r, old.g, old.b)
            ColorPickerFrame:Show()
        end
    end
    customRadio:SetScript("OnClick", OpenColorPicker)
    local positionTitle = panel:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    positionTitle:SetPoint("TOPLEFT", 16, -322)
    positionTitle:SetText("位置")

    MakeCheckbox("锁定位置", "locked", -344)
    MakeButton("重置位置", 42, -376, 112, function()
        if Addon.ResetPosition then
            Addon.ResetPosition()
        end
    end)

    local percentTitle = panel:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    percentTitle:SetPoint("TOPLEFT", 240, -194)
    percentTitle:SetText("经验条文字")

    MakeCheckbox("始终显示经验文字", "showXPPercent", -218, 240)

    local function MakePrecisionRadio(decimals, label, y)
        local radio = CreateFrame("CheckButton", nil, panel, "UIRadioButtonTemplate")
        radio:SetPoint("TOPLEFT", 260, y)
        local text = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        text:SetPoint("LEFT", radio, "RIGHT", 6, 0)
        text:SetText(label)
        precisionRadios[decimals] = radio
        radio:SetScript("OnClick", function()
            Addon.db.xpPercentDecimals = decimals
            RefreshControls()
            Apply()
        end)
    end

    MakePrecisionRadio(0, "整数百分比（67%）", -250)
    MakePrecisionRadio(1, "一位小数（67.4%）", -280)

    local function MakeTextRadio(key, label, y)
        local radio = CreateFrame("CheckButton", nil, panel, "UIRadioButtonTemplate")
        radio:SetPoint("TOPLEFT", 260, y)
        local text = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        text:SetPoint("LEFT", radio, "RIGHT", 6, 0)
        text:SetText(label)
        textRadios[key] = radio
        radio:SetScript("OnClick", function()
            Addon.db.xpTextMode = key
            RefreshControls()
            Apply()
        end)
    end
    MakeTextRadio("percent", "百分比", -310)
    MakeTextRadio("value", "当前经验 / 所需经验", -340)
    MakeTextRadio("none", "隐藏文字", -370)

    local function MakeSizeSlider(key, label, minimum, maximum, y, apply, x)
        local slider = CreateFrame("Slider", nil, panel, "MinimalSliderTemplate")
        slider:SetPoint("TOPLEFT", x or 250, y)
        slider:SetSize(170, 16)
        slider:SetMinMaxValues(minimum, maximum)
        slider:SetValueStep(1)
        slider:SetObeyStepOnDrag(true)
        local caption = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        caption:SetPoint("BOTTOMLEFT", slider, "TOPLEFT", 0, 1)
        slider:SetScript("OnValueChanged", function(_, value)
            value = math.floor(value + 0.5)
            caption:SetText(label .. " " .. value)
            if not refreshingSliders and Addon.db then
                Addon.db[key] = value
                apply()
            end
        end)
        sliders[key] = slider
        caption:SetText(label .. " " .. DEFAULTS[key])
    end

    MakeSizeSlider("xpTextFontSize", "经验文字字号", minXPTextFontSize, maxXPTextFontSize, -418, Addon.ApplyXPTextFontSize)
    MakeSizeSlider("barWidth", "经验条宽度", 30, 300, -460, Addon.ApplyBarSize)
    MakeSizeSlider("barHeight", "经验条高度", 4, 32, -502, Addon.ApplyBarSize)
    MakeSizeSlider("borderThickness", "边框粗细", 0, 5, -544, Addon.ApplyBarSize)

    local badgeTitle = panel:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    badgeTitle:SetPoint("TOPLEFT", 16, -578)
    badgeTitle:SetText("等级徽章外观")
    MakeCheckbox("显示徽章背景", "showBadgeBackground", -598)
    MakeSizeSlider("badgeSize", "徽章尺寸", 12, 64, -642, Addon.ApplyBadgeAppearance, 26)
    MakeSizeSlider("badgeFontSize", "等级字号", 6, 32, -642, Addon.ApplyBadgeAppearance)
    MakeSizeSlider("badgeX", "水平偏移", -100, 100, -688, Addon.ApplyBadgeAppearance, 26)
    MakeSizeSlider("badgeY", "垂直偏移", -100, 100, -688, Addon.ApplyBadgeAppearance)

    MakeButton("等级文字颜色", 250, -598, 150, function()
        local old = CopyColor(Addon.db.badgeTextColor)
        local function changed()
            local r, g, b = ColorPickerFrame:GetColorRGB()
            Addon.db.badgeTextColor = { r = r, g = g, b = b }
            Addon.ApplyBadgeAppearance()
        end
        local function cancelled()
            Addon.db.badgeTextColor = old
            Addon.ApplyBadgeAppearance()
        end
        if ColorPickerFrame.SetupColorPickerAndShow then
            ColorPickerFrame:SetupColorPickerAndShow({
                r = old.r,
                g = old.g,
                b = old.b,
                swatchFunc = changed,
                cancelFunc = cancelled,
                hasOpacity = false,
            })
        else
            ColorPickerFrame.hasOpacity = false
            ColorPickerFrame.previousValues = old
            ColorPickerFrame.func = changed
            ColorPickerFrame.cancelFunc = cancelled
            ColorPickerFrame:SetColorRGB(old.r, old.g, old.b)
            ColorPickerFrame:Show()
        end
    end)

    local defaultsButton = MakeButton("恢复默认", 16, -736, 96, ResetDefaults)
    defaultsButton:SetParent(parent)
    defaultsButton:ClearAllPoints()
    defaultsButton:SetPoint("BOTTOMLEFT", 16, 8)
    RefreshControls()
end
