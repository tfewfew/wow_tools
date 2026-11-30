local initialized = false
local soundControl = WoWTools.modules.sound_control
local function OpenSettings()
    WoWTools.settings.Open()
end
local minimapButton = CreateFrame("Button", "wowToolsMinimapButton", Minimap)
minimapButton:SetFrameStrata("MEDIUM")
minimapButton:SetFrameLevel(Minimap:GetFrameLevel() + 8)
minimapButton:RegisterForClicks("LeftButtonUp", "RightButtonUp")
minimapButton:RegisterForDrag("LeftButton")
minimapButton:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
local minimapIcon = minimapButton:CreateTexture(nil, "BACKGROUND")
minimapIcon:SetPoint("CENTER")
minimapIcon:SetTexture("Interface\\AddOns\\wow_tools\\Media\\MinimapCat.tga")
-- Sample the supplied 228x219 image from the 256x256 texture.
minimapIcon:SetTexCoord(0, 228 / 256, 0, 219 / 256)
local minimapBorder = minimapButton:CreateTexture(nil, "OVERLAY")
minimapBorder:SetPoint("TOPLEFT")
minimapBorder:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")

local minimumMinimapSize, maximumMinimapSize, defaultMinimapSize = 50, 200, 150
local minimapSizeSlider
local function SetMinimapSize(percent)
    percent = tonumber(percent)
    if not percent or percent ~= percent then percent = defaultMinimapSize end
    percent = math.floor(math.max(minimumMinimapSize, math.min(maximumMinimapSize, percent)) + 0.5)
    wowDetectorDB.minimapSizePercent = percent

    local scale = percent / 100
    minimapButton:SetSize(32 * scale, 32 * scale)
    minimapIcon:SetSize(20 * scale, 20 * scale * 219 / 228)
    minimapBorder:SetSize(54 * scale, 54 * scale)
    return percent
end

function WoWTools.BuildMinimapSizeSetting(parent)
    local row = CreateFrame("Frame", nil, parent)
    row:SetSize(280, 26)
    row:SetPoint("TOPLEFT", 8, 0)

    local label = row:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    label:SetPoint("LEFT")
    label:SetText("橘猫图标大小")

    local slider = CreateFrame("Slider", nil, row, "MinimalSliderTemplate")
    slider:SetSize(140, 18)
    slider:SetPoint("LEFT", label, "RIGHT", 12, 0)
    slider:SetMinMaxValues(minimumMinimapSize, maximumMinimapSize)
    slider:SetValueStep(1)
    slider:SetObeyStepOnDrag(true)

    local valueText = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    valueText:SetPoint("LEFT", slider, "RIGHT", 12, 0)
    local percent = initialized and wowDetectorDB.minimapSizePercent or defaultMinimapSize
    slider:SetValue(percent)
    valueText:SetText(percent .. "%")
    slider:SetScript("OnValueChanged", function(_, value)
        if initialized then
            value = SetMinimapSize(value)
            soundControl.UpdateMinimapAnchor(minimapButton)
        end
        valueText:SetText(value .. "%")
    end)
    minimapSizeSlider = slider
    return row
end

local function PositionMinimapButton()
    local angle = math.rad(wowDetectorDB.minimapAngle or 225)
    local x, y = math.cos(angle), math.sin(angle)
    -- Follow the minimap edge; also support square minimaps.
    local shape = GetMinimapShape and GetMinimapShape() or "ROUND"
    if shape == "SQUARE" then
        local edge = math.max(math.abs(x), math.abs(y))
        x, y = x / edge, y / edge
    end
    minimapButton:ClearAllPoints()
    minimapButton:SetPoint("CENTER", Minimap, "CENTER",
        x * (Minimap:GetWidth() / 2 + 6), y * (Minimap:GetHeight() / 2 + 6))
    soundControl.UpdateMinimapAnchor(minimapButton)
end

minimapButton:SetScript("OnClick", function(_, button)
    if not initialized then return end
    if button == "RightButton" then
        WoWTools.modules.character_info.Show()
    else
        soundControl.Toggle()
    end
end)
minimapButton:SetScript("OnDragStart", function(self)
    if not initialized then return end
    GameTooltip:Hide()
    self:SetScript("OnUpdate", function()
        local x, y = GetCursorPosition()
        local cx, cy = Minimap:GetCenter()
        local scale = Minimap:GetEffectiveScale()
        wowDetectorDB.minimapAngle = math.deg(math.atan2(y / scale - cy, x / scale - cx)) % 360
        PositionMinimapButton()
    end)
end)
minimapButton:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
minimapButton:SetScript("OnHide", function(self) self:SetScript("OnUpdate", nil) end)
minimapButton:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:AddLine("wow_tools")
    GameTooltip:AddLine("左键打开或关闭独立声音面板", 1, 1, 1)
    GameTooltip:AddLine("右键打开角色数据", 1, 1, 1)
    GameTooltip:AddLine("拖动可以调整图标位置", 1, 1, 1)
    GameTooltip:Show()
end)
minimapButton:SetScript("OnLeave", function() GameTooltip:Hide() end)

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:SetScript("OnEvent", function(_, _, name)
    if name ~= "wow_tools" then return end
    if type(wowDetectorDB) ~= "table" then wowDetectorDB = {} end
    if type(wowDetectorDB.minimapAngle) ~= "number" then wowDetectorDB.minimapAngle = 225 end
    local percent = SetMinimapSize(wowDetectorDB.minimapSizePercent)
    if minimapSizeSlider then minimapSizeSlider:SetValue(percent) end
    initialized = true
    PositionMinimapButton()
end)
SLASH_WOWTOOLS1 = "/wowtools"
SlashCmdList.WOWTOOLS = OpenSettings
