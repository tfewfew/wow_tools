local BFChat = LibStub("AceAddon-3.0"):GetAddon("WoWToolsBigFootChannel")
local L = LibStub("AceLocale-3.0"):GetLocale("WoWToolsBigFootChannel")

local function displayReport(msg)
    if IsShiftKeyDown() and BFChat:AppendStatReport(BF_StatReport .. msg) then return end
    if DEFAULT_CHAT_FRAME then
        DEFAULT_CHAT_FRAME:AddMessage(StatReport_Preview, 1, 0.9, 0.4)
        DEFAULT_CHAT_FRAME:AddMessage(msg, 1, 0.9, 0.4)
    end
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

-- 无限服每个职业只有一个基础专精，按实际投入点数选择天赋组。
local function foreverTalent()
    local configID = read(C_ClassTalents and C_ClassTalents.GetActiveConfigID)
    if not configID or not C_Traits then return end
    local config = read(C_Traits.GetConfigInfo, configID)
    local tree = config and config.treeIDs and config.treeIDs[1]
    local groups = tree and read(C_Traits.GetGroupDisplayInfoByTreeID, tree)
    if not groups or #groups == 0 then return end
    local ids, spent = {}, {}
    for i, group in ipairs(groups) do ids[i] = group.groupID end
    local currencies = read(C_Traits.GetGroupCurrencyInfo, configID, ids)
    for _, group in ipairs(currencies or {}) do
        local currency = group.currencyInfos and group.currencyInfos[1]
        spent[group.traitNodeGroupID] = currency and currency.spent or 0
    end
    table.sort(groups, function(a, b) return a.orderIndex < b.orderIndex end)
    return talentSummary(#groups, function(i)
        local group = groups[i]
        return group.displayName, spent[group.groupID] or 0
    end)
end

local function talentInfo()
    local ok, talent, tree = pcall(foreverTalent)
    if ok and talent then return talent, tree end
    local spec = C_SpecializationInfo or {}
    local index = read(spec.GetSpecialization)
    if not index then return end
    local _, name, _, _, role = read(spec.GetSpecializationInfo, index)
    if name and role and _G[role] then name = name .. "(" .. _G[role] .. ")" end
    return name, nil, role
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

local function statProfile(class, tree, role)
    local assigned = read(UnitGroupRolesAssigned, "player")
    if assigned and assigned ~= "NONE" then role = assigned end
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
        modifier = GetRangedHitModifier or GetHitModifier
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

local function addExpertise(parts, ranged)
    local main, second, distance = read(GetExpertise)
    if ranged then main = distance end
    if not main then return end
    local _, offSpeed = read(UnitAttackSpeed, "player")
    if not ranged and offSpeed and second and second ~= main then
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
    local base, bonus = read(UnitDefenseSkill, "player")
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
        crit, haste = read(GetSpellCritChance), read(UnitSpellHaste, "player")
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
    if profile == "MELEE" or ranged then addExpertise(parts, ranged) end
    if profile ~= "HEALER" then addHit(parts, profile) end

    if profile == "TANK" then
        addDefense(parts)
    elseif caster then
        addCaster(parts, profile == "HEALER")
    else
        addAttackPower(parts, ranged)
    end
end

function createReportFrame()
    local button = BFCIconFrameReportButton
    if BFChatFrame_CheckNumber then
        button:SetPoint("LEFT", BFCIconFrameRollButton, "RIGHT", 1, 0)
    else
        button:SetPoint("TOPLEFT", BFCChatFrame, "TOPLEFT", 295, -3)
    end
    if BFChat.db.profile.enableReportButton then button:Show() end
    button:SetScript("OnEnter", function() BigFoot_ShowNewbieTooltip(L["Report"], L["Report hint"]) end)
    button:SetScript("OnLeave", function() BigFoot_HideNewbieTooltip() end)
end

local function buildReport()
    local name, class = read(UnitClass, "player")
    if not name then return end
    local parts = { name }
    local talent, tree, role = talentInfo()
    if talent then addStat(parts, StatReport_Strings_TALENT, talent) end
    local _, equipped = read(GetAverageItemLevel)
    if equipped then addStat(parts, StatReport_Strings_ILVL, math.floor(equipped)) end
    addClassicStats(parts, statProfile(class, tree, role))
    return table.concat(parts, StatReport_Strings_COMMA)
end

function BFCIconFrameReportButton_OnClick(self, button)
    if button ~= "LeftButton" or BFChat:IsReportRestricted() or not self:IsEnabled() then return end
    local ok, msg = pcall(buildReport)
    if ok and msg then
        displayReport(msg)
    elseif DEFAULT_CHAT_FRAME then
        DEFAULT_CHAT_FRAME:AddMessage("bigfoot_channel：当前属性数据暂不可读。")
    end
end
