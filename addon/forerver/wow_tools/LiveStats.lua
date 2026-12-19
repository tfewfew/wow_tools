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
local mainHit = AddStat("主手命中", "%.2f%%", -12, 1, 0.82, 0.45)
local secondHit = AddStat("法术命中", "%.2f%%", -36, 1, 0.82, 0.45)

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

-- Camelot PaperDollFrameStats maps equipped melee subclasses to skill lines.
local meleeSkills = {
    [0] = 44, [1] = 172, [4] = 54, [5] = 160, [6] = 229,
    [7] = 43, [8] = 55, [10] = 136, [13] = 162, [15] = 173,
}
local function WeaponSkill(slot)
    local id = GetInventoryItemID("player", slot)
    if IsSecret(id) then return end
    local skillID
    if id then
        local _, _, _, _, _, class, subclass = C_Item.GetItemInfoInstant(id)
        if class == Enum.ItemClass.Weapon then skillID = meleeSkills[subclass] end
    elseif slot == 16 then
        skillID = 162 -- Unarmed
    end
    if GetShapeshiftForm() ~= 0 and select(2, UnitClass("player")) == "DRUID" then
        skillID = 3014
    end
    if not skillID then return end
    local info = C_SkillInfo.GetSkillLineInfoByID(skillID)
    if info and IsNumber(info.rank) and info.rank > 0 and IsNumber(info.modifier) then
        return info.rank + info.modifier
    end
end

local function MeleeMiss(level, delta, pvp, slot)
    if pvp then return 5 + delta * 0.2, false end
    local skill = WeaponSkill(slot)
    local gap = (level + delta) * 5 - (skill or level * 5)
    -- Camelot gives 5/5.2/5.4% at +0/1/2. The displayed 71542 hit cap is 8% at +3.
    return 5 + gap * (gap > 10 and 0.2 or 0.04), not skill
end

local function RefreshHit()
    local dual = C_PaperDollInfo.OffhandHasWeapon()
    if secondHit.dual ~= dual then
        secondHit.dual = dual
        secondHit.title:SetText(dual and "副手命中" or "法术命中")
    end
    local melee = GetCombatRatingBonus(CR_HIT_MELEE or 6)
    local main, mainOld = HitBonus("main", melee, GetHitModifier())
    local off, offOld = HitBonus("off", melee, GetOffhandHitModifier())
    local spell, spellOld = HitBonus("spell", GetCombatRatingBonus(CR_HIT_SPELL or 8), GetSpellHitModifier())
    local level, delta, pvp = TargetLevels()
    if not level then
        UpdateStat(mainHit, nil)
        UpdateStat(secondHit, nil)
        return
    end
    local penalty = dual and HasDualWieldPenalty() and 19 or 0
    local miss, estimated = MeleeMiss(level, delta, pvp, 16)
    ShowChance(mainHit, miss + penalty, main, mainOld or estimated)
    if dual then
        local offMiss, offEstimated = MeleeMiss(level, delta, pvp, 17)
        ShowChance(secondHit, offMiss + penalty, off, offOld or offEstimated)
    else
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
    self:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
    mana.last, speed.last = false, false
    mainHit.last, secondHit.last = false, false
    Refresh()
    elapsed = 0
    self:SetScript("OnUpdate", OnUpdate)
end)
frame:SetScript("OnHide", function(self)
    FinishDrag(self)
    self:SetScript("OnUpdate", nil)
    self:UnregisterEvent("PLAYER_EQUIPMENT_CHANGED")
    bonuses = {}
end)
frame:RegisterEvent("PLAYER_LOGIN")
frame:SetScript("OnEvent", function(self, event)
    if event == "PLAYER_LOGIN" then
        self:UnregisterEvent(event)
        self:SetShown(stats.IsEnabled())
    elseif event == "PLAYER_EQUIPMENT_CHANGED" then
        bonuses = {}
    end
end)
