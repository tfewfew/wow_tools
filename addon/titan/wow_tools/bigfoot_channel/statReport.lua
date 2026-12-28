local BFChat = LibStub("AceAddon-3.0"):GetAddon("WoWToolsBigFootChannel")
local L = LibStub("AceLocale-3.0"):GetLocale("WoWToolsBigFootChannel")
local function StatReport_Print(msg)
    if DEFAULT_CHAT_FRAME then
        DEFAULT_CHAT_FRAME:AddMessage(StatReport_Preview, 1, 0.9, 0.4)
        DEFAULT_CHAT_FRAME:AddMessage(tostring(msg), 1, 0.9, 0.4)
    end
end
local function displayReport(msg)
    if IsShiftKeyDown() and BFChat:AppendStatReport(msg) then return end
    StatReport_Print(msg)
end

local isSecret = issecretvalue or function() return false end

-- 各服可用的属性接口不同，单项不可读时仍通报其余属性。
local function read(api, ...)
    if not api then return end
    local ok, a, b, c, d, e = pcall(api, ...)
    if ok and not (isSecret(a) or isSecret(b) or isSecret(c) or isSecret(d) or isSecret(e)) then
        return a, b, c, d, e
    end
end

local function talentSummary(count, getTab)
    local distribution = {}
    local best, tree, most = nil, nil, 0
    for i = 1, count do
        local name, points = getTab(i)
        if type(points) == "number" then
            distribution[#distribution + 1] = points
            if points > most then best, tree, most = name, i, points end
        end
    end
    if best and #distribution == count then
        best = best .. "(" .. table.concat(distribution, "/") .. ")"
    end
    return best, tree
end

local function talentInfo()
    local group = read(GetActiveTalentGroup, false, false) or 1
    return talentSummary(read(GetNumTalentTabs) or 3, function(i)
        local id, name, legacyPoints, _, points = read(GetTalentTabInfo, i, false, false, group)
        if type(id) == "string" then return id, legacyPoints end
        return name, points
    end)
end

local function addStat(parts, label, value)
    parts[#parts + 1] = label .. ": " .. value
end

local function formatRating(percent, rating)
    local value = string.format("%.1f%%", percent)
    return rating and value .. "(" .. rating .. ")" or value
end

local function addValue(parts, label, value)
    if label and value and value ~= 0 then addStat(parts, label, math.floor(value)) end
end

local function rating(id)
    if id then return read(GetCombatRating, id) end
end

local function addPercent(parts, label, percent, id)
    if not percent or percent <= 0 then return end
    local amount = rating(id)
    addStat(parts, label, formatRating(percent, amount and amount > 0 and amount))
end

local function spellCrit()
    local lowest
    for i = 2, MAX_SPELL_SCHOOLS or 7 do
        local chance = read(GetSpellCritChance, i)
        if chance and (not lowest or chance < lowest) then lowest = chance end
    end
    return lowest
end

local function statProfile(class, tree)
    local role = read(UnitGroupRolesAssigned, "player")
    if role == "TANK" or role == "HEALER" then return role end
    local form = class == "DRUID" and read(GetShapeshiftFormID)
    if form and (form == (BEAR_FORM or 5) or form == (DIRE_BEAR_FORM or 8)) then return "TANK" end
    if role ~= "DAMAGER" and tree then
        if (class == "WARRIOR" and tree == 3) or (class == "PALADIN" and tree == 2)
            or (class == "DEATHKNIGHT" and tree == 1) then return "TANK" end
        if (class == "PRIEST" and tree ~= 3) or (class == "PALADIN" and tree == 1)
            or ((class == "DRUID" or class == "SHAMAN") and tree == 3) then return "HEALER" end
    end
    if class == "HUNTER" then return "RANGED" end
    if class == "MAGE" or class == "PRIEST" or class == "WARLOCK"
        or (class == "SHAMAN" and tree ~= 2) or (class == "DRUID" and tree ~= 2) then return "SPELL" end
    return "MELEE"
end

local function addHit(parts, profile)
    local id, modifier = CR_HIT_MELEE or 6, GetHitModifier
    if profile == "SPELL" then
        id, modifier = CR_HIT_SPELL or 8, GetSpellHitModifier
    elseif profile == "RANGED" then
        id = CR_HIT_RANGED or 7
    end
    local bonus = read(GetCombatRatingBonus, id) or 0
    addPercent(parts, StatReport_Strings_HIT, bonus + (read(modifier) or 0), id)
end

local function addAttackPower(parts, ranged)
    local base, positive, negative = read(ranged and UnitRangedAttackPower or UnitAttackPower, "player")
    if base then
        addValue(parts, StatReport_Strings_AP, base + (positive or 0) + (negative or 0))
    end
end

local function addExpertise(parts)
    local main, second = read(GetExpertisePercent)
    if not main then
        addValue(parts, StatReport_Strings_EXPER, read(GetExpertise))
        return
    end
    local _, offSpeed = read(UnitAttackSpeed, "player")
    if offSpeed and second and second ~= main then
        addStat(parts, StatReport_Strings_EXPER, formatRating(main) .. "/" .. formatRating(second))
    else
        addPercent(parts, StatReport_Strings_EXPER, main, CR_EXPERTISE or 24)
    end
end

local function manaPerFive(rate)
    return math.floor(rate * 5 * 10 + 0.5) / 10
end

local function addCaster(parts, healer)
    local power = read(GetSpellBonusHealing) or 0
    for i = 2, MAX_SPELL_SCHOOLS or 7 do
        power = math.max(power, read(GetSpellBonusDamage, i) or 0)
    end
    addValue(parts, StatReport_Strings_POWER, power)
    if healer then
        local _, spirit = read(UnitStat, "player", 5)
        addValue(parts, StatReport_Strings_SPI, spirit)
    end
    local base, casting = read(GetManaRegen)
    local regen = base and manaPerFive(base)
    if regen and regen > 0 then
        local value = casting and regen .. "(" .. manaPerFive(casting) .. ")" or regen
        addStat(parts, StatReport_Strings_MP5, value)
    end
end

local function addDefense(parts)
    local _, armor = read(UnitArmor, "player")
    addValue(parts, StatReport_Strings_ARMOR, armor)
    local base, bonus = read(UnitDefense, "player")
    if base then addValue(parts, StatReport_Strings_DEF, base + (bonus or 0)) end
    addPercent(parts, StatReport_Strings_DODGE, read(GetDodgeChance), CR_DODGE)
    addPercent(parts, StatReport_Strings_PARRY, read(GetParryChance), CR_PARRY)
    addPercent(parts, StatReport_Strings_BLOCK, read(GetBlockChance), CR_BLOCK)
end

local function addClassicStats(parts, profile)
    local ranged = profile == "RANGED"
    local caster = profile == "SPELL" or profile == "HEALER"
    local crit, haste, critID, hasteID
    if caster then
        crit, haste = spellCrit(), read(UnitSpellHaste, "player")
        critID, hasteID = CR_CRIT_SPELL or 11, CR_HASTE_SPELL or 20
    elseif ranged then
        local base, ammo = read(GetRangedHaste)
        crit, haste = read(GetRangedCritChance), base and base + (ammo or 0)
        critID, hasteID = CR_CRIT_RANGED or 10, CR_HASTE_RANGED or 19
    else
        crit, haste = read(GetCritChance), read(GetMeleeHaste)
        critID, hasteID = CR_CRIT_MELEE or 9, CR_HASTE_MELEE or 18
    end
    addPercent(parts, StatReport_Strings_HASTE, haste or read(GetCombatRatingBonus, hasteID), hasteID)
    addPercent(parts, StatReport_Strings_CRIT, crit, critID)
    if profile == "MELEE" then addExpertise(parts) end
    if profile ~= "HEALER" then addHit(parts, profile) end

    if profile == "TANK" then
        addDefense(parts)
    elseif caster then
        addCaster(parts, profile == "HEALER")
    else
        addAttackPower(parts, ranged)
    end
end

local function buildReport()
    local name, class = read(UnitClass, "player")
    if not name then return end
    local parts = { name }
    local talent, tree = talentInfo()
    if talent then addStat(parts, StatReport_Strings_TALENT, talent) end
    local average, equipped = read(GetAverageItemLevel)
    if equipped then
        local value = math.floor(equipped)
        if average then value = string.format("%d(%d)", math.floor(average), value) end
        addStat(parts, StatReport_Strings_ILVL, value)
    end
    addClassicStats(parts, statProfile(class, tree))
    return BF_StatReport .. table.concat(parts, StatReport_Strings_COMMA)
end

function createReportFrame()
    local reportButton = _G.BFCIconFrameReportButton
    if BFChatFrame_CheckNumber then
        reportButton:SetPoint("LEFT", _G.BFCIconFrameRollButton, "RIGHT", 1, 0)
    else
        reportButton:SetPoint("TOPLEFT", BFCChatFrame, "TOPLEFT", 295, -3)
    end
    if BFChat.db.profile.enableReportButton then
        reportButton:Show()
    end
    reportButton:SetScript("OnEnter", function(self)
        BigFoot_ShowNewbieTooltip(L["Report"], L["Report hint"])
    end)
    reportButton:SetScript("OnLeave", function(self)
        BigFoot_HideNewbieTooltip()
    end)
end
function BFCIconFrameReportButton_OnClick(self, button)
    if button == "LeftButton" and self:IsEnabled() and not BFChat:IsReportRestricted() then
        local ok, msg = pcall(buildReport)
        if ok and msg then
            displayReport(msg)
        elseif DEFAULT_CHAT_FRAME then
            DEFAULT_CHAT_FRAME:AddMessage("bigfoot_channel：当前属性数据暂不可读。")
        end
    end
end
