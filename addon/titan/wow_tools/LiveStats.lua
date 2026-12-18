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

local function ReadNumber(value)
    if IsSecret(value) then return nil end
    if type(value) == "number" and value >= 0 and value < math.huge then return value end
end

local function HasMana()
    local maximum = UnitPowerMax("player", Enum.PowerType.Mana)
    if not IsSecret(maximum) then return maximum and maximum > 0 end
    -- A restricted maximum does not mean the player has no mana.
    local _, class = UnitClass("player")
    if IsSecret(class) then return true end
    return class ~= "WARRIOR" and class ~= "ROGUE" and class ~= "DEATHKNIGHT"
end

-- Wrath exposes both rates. Match a mana loss with a successful cast in either
-- event order so a free cast or a change of equipment alone cannot start the rule.
local lastMana, lastLoss, lastCast
local castingUntil = 0
local function TrackMana(_, event, unit, power)
    if unit ~= "player" then return end
    local now = GetTime()
    if event == "UNIT_SPELLCAST_SUCCEEDED" then
        lastCast = now
    elseif event == "UNIT_POWER_FREQUENT" and power == "MANA" then
        local current = ReadNumber(UnitPower("player", Enum.PowerType.Mana))
        local spent = current and lastMana and current < lastMana
        lastMana = current
        if not spent then return end
        lastLoss = now
    else
        return
    end
    if lastLoss and lastCast and math.abs(lastLoss - lastCast) <= 0.5 then
        castingUntil = lastLoss + 5
        lastLoss, lastCast = nil, nil
    end
end

local function ManaRate()
    if not HasMana() then return nil end
    local base, casting = GetManaRegen()
    if GetTime() < castingUntil then return casting end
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
    lastMana = ReadNumber(UnitPower("player", Enum.PowerType.Mana))
    self:RegisterUnitEvent("UNIT_POWER_FREQUENT", "player")
    self:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
    mana.last, speed.last = false, false
    Refresh()
    elapsed = 0
    self:SetScript("OnUpdate", OnUpdate)
end)
frame:SetScript("OnHide", function(self)
    FinishDrag(self)
    self:SetScript("OnUpdate", nil)
    self:UnregisterEvent("UNIT_POWER_FREQUENT")
    self:UnregisterEvent("UNIT_SPELLCAST_SUCCEEDED")
    lastMana, lastLoss, lastCast = nil, nil, nil
end)
frame:RegisterEvent("PLAYER_LOGIN")
frame:SetScript("OnEvent", function(self)
    self:UnregisterEvent("PLAYER_LOGIN")
    self:SetScript("OnEvent", TrackMana)
    self:SetShown(stats.IsEnabled())
end)
