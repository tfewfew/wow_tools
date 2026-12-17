local stats = {}
WoWTools.liveStats = stats

local frame = CreateFrame("Frame", nil, UIParent)
frame:Hide()
frame:SetSize(196, 28)
frame:SetClampedToScreen(true)
frame:SetMovable(true)
frame:EnableMouse(true)
frame:RegisterForDrag("LeftButton")

local background = frame:CreateTexture(nil, "BACKGROUND")
background:SetAllPoints()
background:SetColorTexture(0.04, 0.06, 0.09, 0.82)
local divider = frame:CreateTexture(nil, "ARTWORK")
divider:SetSize(1, 14)
divider:SetPoint("CENTER")
divider:SetColorTexture(1, 1, 1, 0.28)

local function AddStat(label, offset, r, g, b)
    local title = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    title:SetPoint("LEFT", frame, "LEFT", offset + 10, 0)
    title:SetText(label)
    title:SetTextColor(r, g, b)
    local value = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    value:SetPoint("RIGHT", frame, "LEFT", offset + 88, 0)
    return value
end

local manaText = AddStat("五回", 0, 0.47, 0.78, 1)
local speedText = AddStat("移速", 98, 0.45, 0.94, 0.73)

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

local function ReadNumber(value)
    if issecretvalue and issecretvalue(value) then return nil end
    if type(value) == "number" and value >= 0 and value < math.huge then return value end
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
        local mana = ReadNumber(UnitPower("player", Enum.PowerType.Mana))
        local spent = mana and lastMana and mana < lastMana
        lastMana = mana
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

local function ManaPerFive()
    if not UnitHasMana("player") then return nil end
    local base, casting = GetManaRegen()
    local rate = base
    if GetTime() < castingUntil then rate = casting end
    rate = ReadNumber(rate)
    return rate and math.floor(rate * 5)
end

local lastMP5, lastSpeed
local function Refresh()
    local mp5 = ManaPerFive()
    local current = ReadNumber(GetUnitSpeed("player"))
    local speed = current and math.floor(current / 7 * 100 + 0.5)
    if mp5 ~= lastMP5 then
        manaText:SetText(mp5 and tostring(mp5) or "—")
        lastMP5 = mp5
    end
    if speed ~= lastSpeed then
        speedText:SetText(speed and (speed .. "%") or "—")
        lastSpeed = speed
    end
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
    lastMP5, lastSpeed = false, false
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
