local stats = {}
WoWTools.liveStats = stats

local frame = CreateFrame("Frame", nil, UIParent)
frame:Hide()
frame:SetSize(144, 96)
frame:SetClampedToScreen(true)
frame:SetMovable(true)
frame:EnableMouse(true)
frame:RegisterForDrag("LeftButton")

local background = frame:CreateTexture(nil, "BACKGROUND")
background:SetAllPoints()
background:SetColorTexture(0.04, 0.06, 0.09, 0.82)
for y = -24, 24, 24 do
    local divider = frame:CreateTexture(nil, "ARTWORK")
    divider:SetSize(124, 1)
    divider:SetPoint("CENTER", frame, "CENTER", 0, y)
    divider:SetColorTexture(1, 1, 1, 0.2)
end

local function AddStat(label, format, y, r, g, b)
    local title = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    title:SetPoint("LEFT", frame, "LEFT", 10, y)
    title:SetText(label)
    title:SetTextColor(r, g, b)
    local value = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    value:SetPoint("RIGHT", frame, "RIGHT", -10, y)
    return {title = title, value = value, format = format}
end

local mana = AddStat("回蓝", "%.1f 点/秒", 36, 0.47, 0.78, 1)
local speed = AddStat("移速", "%.1f 码/秒", 12, 0.45, 0.94, 0.73)
local firstHit = AddStat("主手命中", "%.2f%%", -12, 1, 0.82, 0.45)
local secondHit = AddStat("法术命中", "%.2f%%", -36, 1, 0.82, 0.45)
local wandUser, hunter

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

-- Cache character bonuses only. The target level and miss chance are always recomputed.
local bonuses = {}
local function IsNumber(n)
    return not IsSecret(n) and type(n) == "number" and n > -math.huge and n < math.huge
end

local function HitBonus(key, rating, modifier)
    if IsNumber(rating) and IsNumber(modifier) then
        bonuses[key] = rating + modifier
        return bonuses[key], false
    end
    return bonuses[key], true
end

local function ShowChance(row, miss, bonus, estimated)
    local format = estimated and "≈%.2f%%" or "%.2f%%"
    if row.format ~= format then
        row.format = format
        row.last = false
    end
    local chance = bonus and math.max(0, math.min(100, 100 - miss + bonus))
    UpdateStat(row, chance)
end

local function TargetLevels()
    local level = UnitLevel("player")
    if not IsNumber(level) or level <= 0 then return end
    if not UnitExists("target") then return level, 0, false end
    local target = UnitLevel("target")
    if not IsNumber(target) then return end
    local pvp = UnitIsPlayer("target")
    if target == -1 and not pvp then return level, 3, false end
    if target > 0 then return level, target - level, pvp end
end

local function SpellMiss(delta, pvp)
    -- Same level and +1/+2 have 4/5/6% miss. Each further level adds 11 points (7 in PvP).
    return 4 + math.min(delta, 2) + math.max(0, delta - 2) * (pvp and 7 or 11)
end

-- Wrath returns base weapon skill and its modifier separately for each weapon.
local function WeaponMiss(level, delta, pvp, base, modifier)
    if pvp then return 5 + delta * (delta > 0 and 0.2 or 0.1), false end
    local known = IsNumber(base) and base > 0 and IsNumber(modifier)
    local skill = known and (base + modifier) or level * 5
    local gap = (level + delta) * 5 - skill
    local miss = gap > 10 and 6 + (gap - 10) * 0.4 or 5 + gap * 0.1
    return miss, not known
end

local function ShowRangedHit(row, level, delta, pvp)
    local id = GetInventoryItemID("player", 18)
    if not IsSecret(id) and not id then
        UpdateStat(row, nil)
        return
    end
    -- Titan shares the physical hit modifier, but has a separate ranged rating and skill.
    local bonus, old = HitBonus("ranged", GetCombatRatingBonus(CR_HIT_RANGED or 7), GetHitModifier())
    local miss, estimated = WeaponMiss(level, delta, pvp, UnitRangedAttack("player"))
    ShowChance(row, miss, bonus, old or estimated)
end

local function RefreshHit()
    local dual = not wandUser and C_PaperDollInfo.OffhandHasWeapon()
    local label = dual and "副手命中" or hunter and "远程命中" or "法术命中"
    if secondHit.label ~= label then
        secondHit.label = label
        secondHit.title:SetText(label)
    end
    local level, delta, pvp = TargetLevels()
    if not level then
        UpdateStat(firstHit, nil)
        UpdateStat(secondHit, nil)
        return
    end
    if wandUser then
        ShowRangedHit(firstHit, level, delta, pvp)
    else
        local bonus, old = HitBonus("main", GetCombatRatingBonus(CR_HIT_MELEE or 6), GetHitModifier())
        local base, mod, offBase, offMod = UnitAttackBothHands("player")
        local penalty = dual and (not HasDualWieldPenalty or HasDualWieldPenalty()) and 19 or 0
        local miss, estimated = WeaponMiss(level, delta, pvp, base, mod)
        ShowChance(firstHit, miss + penalty, bonus, old or estimated)
        if dual then
            local offMiss, offEstimated = WeaponMiss(level, delta, pvp, offBase, offMod)
            ShowChance(secondHit, offMiss + penalty, bonus, old or offEstimated)
            return
        end
    end
    if hunter then
        ShowRangedHit(secondHit, level, delta, pvp)
    else
        local spell, spellOld = HitBonus("spell", GetCombatRatingBonus(CR_HIT_SPELL or 8), GetSpellHitModifier())
        ShowChance(secondHit, SpellMiss(delta, pvp), spell, spellOld)
    end
end

local function Refresh()
    UpdateStat(mana, ManaRate())
    UpdateStat(speed, GetUnitSpeed("player"))
    RefreshHit()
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
    local _, class = UnitClass("player")
    if not IsSecret(class) then
        wandUser = class == "MAGE" or class == "PRIEST" or class == "WARLOCK"
        hunter = class == "HUNTER"
    end
    firstHit.title:SetText(wandUser and "射击命中" or "主手命中")
    self:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
    lastMana = ReadNumber(UnitPower("player", Enum.PowerType.Mana))
    self:RegisterUnitEvent("UNIT_POWER_FREQUENT", "player")
    self:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
    mana.last, speed.last = false, false
    firstHit.last, secondHit.last = false, false
    Refresh()
    elapsed = 0
    self:SetScript("OnUpdate", OnUpdate)
end)
frame:SetScript("OnHide", function(self)
    FinishDrag(self)
    self:SetScript("OnUpdate", nil)
    self:UnregisterEvent("PLAYER_EQUIPMENT_CHANGED")
    bonuses = {}
    self:UnregisterEvent("UNIT_POWER_FREQUENT")
    self:UnregisterEvent("UNIT_SPELLCAST_SUCCEEDED")
    lastMana, lastLoss, lastCast = nil, nil, nil
end)
frame:RegisterEvent("PLAYER_LOGIN")
frame:SetScript("OnEvent", function(self, event, ...)
    if event == "PLAYER_LOGIN" then
        self:UnregisterEvent(event)
        self:SetShown(stats.IsEnabled())
    elseif event == "PLAYER_EQUIPMENT_CHANGED" then
        bonuses = {}
    else
        TrackMana(self, event, ...)
    end
end)
