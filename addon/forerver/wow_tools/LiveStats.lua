local stats = {}
WoWTools.liveStats = stats

local frame = CreateFrame("Frame", nil, UIParent)
frame:Hide()
frame:SetSize(128, 48)
frame:SetClampedToScreen(true)
frame:SetMovable(true)
frame:EnableMouse(true)
frame:RegisterForDrag("LeftButton")

local background = frame:CreateTexture(nil, "BACKGROUND")
background:SetAllPoints()
background:SetColorTexture(0.04, 0.06, 0.09, 0.82)
local divider = frame:CreateTexture(nil, "ARTWORK")
divider:SetSize(108, 1)
divider:SetPoint("CENTER")
divider:SetColorTexture(1, 1, 1, 0.2)

local function AddStat(label, format, y, r, g, b)
    local title = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    title:SetPoint("LEFT", frame, "LEFT", 10, y)
    title:SetText(label)
    title:SetTextColor(r, g, b)
    local value = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    value:SetPoint("RIGHT", frame, "RIGHT", -10, y)
    return {value = value, format = format}
end

local mana = AddStat("回蓝", "%.1f 点/秒", 12, 0.47, 0.78, 1)
local speed = AddStat("移速", "%.1f 码/秒", -12, 0.45, 0.94, 0.73)

local function Place()
    local pos = wowDetectorDB.liveStatsPosition
    frame:ClearAllPoints()
    if type(pos) == "table" and type(pos.x) == "number" and type(pos.y) == "number" then
        frame:SetPoint("CENTER", UIParent, "CENTER", pos.x, pos.y)
    else
        frame:SetPoint("TOP", UIParent, "TOP", 0, -16)
    end
end

local dragging = false
frame:SetScript("OnDragStart", function(self)
    dragging = true
    self:StartMoving()
end)

local function FinishDrag(self)
    if not dragging then return end
    dragging = false
    self:StopMovingOrSizing()
    self:SetUserPlaced(false)
    local x, y = self:GetCenter()
    local cx, cy = UIParent:GetCenter()
    if x and y and cx and cy then
        wowDetectorDB.liveStatsPosition = {x = x - cx, y = y - cy}
        Place()
    end
end
frame:SetScript("OnDragStop", FinishDrag)

local function IsSecret(value)
    return issecretvalue and issecretvalue(value)
end

local function HasMana()
    local maximum = UnitPowerMax("player", Enum.PowerType.Mana)
    if not IsSecret(maximum) then return maximum and maximum > 0 end
    -- A restricted maximum does not mean the player has no mana.
    local _, class = UnitClass("player")
    if IsSecret(class) then return true end
    return class ~= "WARRIOR" and class ~= "ROGUE"
end

-- Camelot's PaperDollFrame uses the second rate for combat.
local function ManaRate()
    if not HasMana() then return nil end
    local base, combat = GetManaRegen()
    if UnitAffectingCombat("player") then return combat end
    return base
end

local function UpdateStat(stat, rate)
    if IsSecret(rate) then
        -- Let the native font string display restricted rates without comparing or storing them.
        stat.last = false
    else
        if not (type(rate) == "number" and rate >= 0 and rate < math.huge) then rate = nil end
        if stat.last == rate then return end
        stat.last = rate
        if rate == nil then
            stat.value:SetText("—")
            return
        end
    end
    stat.value:SetFormattedText(stat.format, rate)
end

local function Refresh()
    UpdateStat(mana, ManaRate())
    UpdateStat(speed, GetUnitSpeed("player"))
end

local elapsed = 0
local function OnUpdate(_, delta)
    elapsed = elapsed + delta
    if elapsed < 0.1 then return end
    elapsed = 0
    Refresh()
end

function stats.IsEnabled()
    return type(wowDetectorDB) == "table" and wowDetectorDB.showLiveStats == true
end

function stats.SetEnabled(enabled)
    if type(wowDetectorDB) ~= "table" then wowDetectorDB = {} end
    wowDetectorDB.showLiveStats = enabled == true
    frame:SetShown(stats.IsEnabled())
end

frame:SetScript("OnShow", function(self)
    Place()
    mana.last, speed.last = false, false
    Refresh()
    elapsed = 0
    self:SetScript("OnUpdate", OnUpdate)
end)
frame:SetScript("OnHide", function(self)
    FinishDrag(self)
    self:SetScript("OnUpdate", nil)
end)
frame:RegisterEvent("PLAYER_LOGIN")
frame:SetScript("OnEvent", function(self)
    self:UnregisterEvent("PLAYER_LOGIN")
    self:SetScript("OnEvent", nil)
    self:SetShown(stats.IsEnabled())
end)
