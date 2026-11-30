local initialized = false
local soundControl = WoWTools.modules.sound_control
local function OpenSettings()
    WoWTools.settings.Open()
end
local minimapButton = CreateFrame("Button", "wowToolsMinimapButton", Minimap)
minimapButton:SetSize(32, 32)
minimapButton:SetFrameStrata("MEDIUM")
minimapButton:SetFrameLevel(Minimap:GetFrameLevel() + 8)
minimapButton:RegisterForClicks("LeftButtonUp", "RightButtonUp")
minimapButton:RegisterForDrag("LeftButton")
minimapButton:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
local minimapIcon = minimapButton:CreateTexture(nil, "BACKGROUND")
minimapIcon:SetSize(20, 20 * 219 / 228)
minimapIcon:SetPoint("CENTER")
minimapIcon:SetTexture("Interface\\AddOns\\wow_tools\\Media\\MinimapCat.tga")
-- Sample the supplied 228x219 image from the 256x256 texture.
minimapIcon:SetTexCoord(0, 228 / 256, 0, 219 / 256)
local minimapBorder = minimapButton:CreateTexture(nil, "OVERLAY")
minimapBorder:SetSize(54, 54)
minimapBorder:SetPoint("TOPLEFT")
minimapBorder:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")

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
        WoWTools.settings.Open("sound_control")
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
    GameTooltip:AddLine("wow_tools · 声音控制")
    GameTooltip:AddLine("左键打开或关闭独立声音面板", 1, 1, 1)
    GameTooltip:AddLine("右键打开统一设置的声音页", 1, 1, 1)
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
    initialized = true
    PositionMinimapButton()
end)
SLASH_WOWTOOLS1 = "/wowtools"
SlashCmdList.WOWTOOLS = OpenSettings
