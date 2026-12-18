local stats = {}
WoWTools.liveStats = stats

local frame = CreateFrame("Frame", nil, UIParent)
frame:Hide()
frame:SetSize(100, 48)
frame:SetClampedToScreen(true)
frame:SetMovable(true)
frame:EnableMouse(true)
frame:RegisterForDrag("LeftButton")

local background = frame:CreateTexture(nil, "BACKGROUND")
background:SetAllPoints()
background:SetColorTexture(0.04, 0.06, 0.09, 0.82)
local divider = frame:CreateTexture(nil, "ARTWORK")
divider:SetSize(80, 1)
divider:SetPoint("CENTER")
divider:SetColorTexture(1, 1, 1, 0.2)

local function AddStat(label, y, r, g, b)
    local title = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    title:SetPoint("LEFT", frame, "LEFT", 10, y)
    title:SetText(label)
    title:SetTextColor(r, g, b)
    local value = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    value:SetPoint("RIGHT", frame, "RIGHT", -10, y)
    return {title = title, value = value}
end

local mana = AddStat("五回", 12, 0.47, 0.78, 1)
local speed = AddStat("移速", -12, 0.45, 0.94, 0.73)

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
    if IsSecret(value) then return nil, true end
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

-- Only probe with public constants. Some client builds reject fractional divisors.
local function DisplayOptions(divisor, suffix, sample, expected)
    local options = {breakpointData = {{
        breakpoint = 0, significandDivisor = divisor, fractionDivisor = 1,
        abbreviation = suffix, abbreviationIsGlobal = false,
    }}}
    if not AbbreviateNumbers then return false end
    local ok, preview = pcall(AbbreviateNumbers, sample, options)
    if ok and not IsSecret(preview) and preview == expected then return options end
    return false
end

local function DisplayRestricted(stat, raw)
    if stat.options == nil then
        if stat == mana then
            stat.options = DisplayOptions(1 / 5, "", 3.2, "16")
        else
            -- Avoid truncating a normal run to 99% in the native formatter.
            stat.options = DisplayOptions(7 / 100 - 0.00000001, "%", 10.5, "150%")
        end
    end
    if stat.options then
        local ok, text = pcall(AbbreviateNumbers, raw, stat.options)
        if ok and (IsSecret(text) or type(text) == "string" and text ~= "") then
            stat.value:SetText(text)
            return
        end
        stat.options = false
    end
    -- Pass the unscaled rate directly to the native font string with its real unit.
    if stat == mana then
        if not stat.perSecond then
            stat.title:SetText("回蓝")
            stat.perSecond = true
        end
        stat.value:SetFormattedText("%.1f/s", raw)
    else
        stat.value:SetFormattedText("%.1f码/s", raw)
    end
end

local function UpdateStat(stat, raw)
    local value, restricted = ReadNumber(raw)
    if restricted then
        -- Never compare or cache a restricted value or its formatted string.
        stat.last = false
        DisplayRestricted(stat, raw)
        return
    end
    if stat.perSecond then
        stat.title:SetText("五回")
        stat.perSecond = nil
    end
    if value then
        value = stat == mana and math.floor(value * 5) or math.floor(value / 7 * 100 + 0.5)
    end
    if stat.last == value then return end
    stat.value:SetText(value and (tostring(value) .. (stat == speed and "%" or "")) or "—")
    stat.last = value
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
