-- Forever exposes bank storage as purchased C_Bank tabs and carries a reagent bag.
local client = {recipeEvents={"TRADE_SKILL_SHOW", "TRADE_SKILL_LIST_UPDATE"},
    recipeCatalogEvents={"TRADE_SKILL_DATA_SOURCE_CHANGED", "NEW_RECIPE_LEARNED"},
    bankEvents={"BANK_TABS_CHANGED"}}
WoWTools.modules.character_info.client = client

-- Forever 1.60.1.71309 SkillLineAbility, SpellEffect and SpellCooldowns.
-- Use recovery or category recovery, excluding the global cooldown and item-use spells.
client.recipeCooldownIDs = {
    [11479]=true, [11480]=true, -- Metal transmutes
    [17559]=true, [17560]=true, [17561]=true, [17562]=true, -- Essence transmutes
    [17563]=true, [17564]=true, [17565]=true, [17566]=true,
    [22430]=true, -- Refined Scale of Onyxia
    [25146]=true, -- Transmute: Elemental Fire
    [1317279]=true, -- Transmute: Legionite
}

function client.CarriedBags()
    local bags = {}
    for id = 0, NUM_BAG_SLOTS or 4 do bags[#bags + 1] = id end
    local reagent = Enum.BagIndex.ReagentBag
    if reagent and reagent > bags[#bags] then bags[#bags + 1] = reagent end
    return bags
end

function client.BankBags()
    local function Tabs(bankType)
        if not C_Bank.CanViewBank(bankType) then return nil end
        local tabs = C_Bank.FetchPurchasedBankTabData(bankType)
        if type(tabs) ~= "table" then return nil end
        local bags = {}
        for _, tab in ipairs(tabs) do
            local bag = tab.ID
            if type(bag) ~= "number" or C_Container.GetContainerNumSlots(bag) <= 0 then return nil end
            bags[#bags + 1] = bag
        end
        return bags
    end
    return Tabs(Enum.BankType.Character), Tabs(Enum.BankType.Account)
end

function client.Currencies()
    local rows = {}
    for index = 1, C_CurrencyInfo.GetCurrencyListSize() do
        local info = C_CurrencyInfo.GetCurrencyListInfo(index)
        if info and info.name and not info.isHeader then
            rows[info.name] = {name=info.name, count=info.quantity, icon=info.iconFileID,
                maximum=info.maxQuantity, id=info.currencyID}
        end
    end
    return rows
end

function client.IsCraftingOpen()
    return ProfessionsFrame and ProfessionsFrame:IsShown()
end

function client.RecipeCooldowns(tracked, store)
    local api = C_TradeSkillUI
    if not client.IsCraftingOpen() or not api.IsTradeSkillReady() or api.IsTradeSkillLinked()
        or api.IsTradeSkillGuild() then return end
    local profession = api.GetBaseProfessionInfo()
    local getRecipes = api.GetAllRecipeIDs or api.GetFilteredRecipeIDs
    if not getRecipes then return end
    for _, id in ipairs(getRecipes() or {}) do
        local info = (tracked[id] or client.recipeCooldownIDs[id]) and api.GetRecipeInfo(id)
        if info and info.learned then
            local remaining, _, charges = api.GetRecipeCooldown(id)
            if not (issecretvalue and issecretvalue(charges)) and type(charges) == "number" and charges > 0 then
                remaining = 0
            end
            store(id, info.name, remaining, profession and profession.professionName)
        end
    end
end

function client.KnownRecipes()
    local api = C_TradeSkillUI
    if not client.IsCraftingOpen() or not api or not api.IsTradeSkillReady() or api.IsTradeSkillLinked()
        or api.IsTradeSkillGuild() or (api.IsTradeSkillGuildMember and api.IsTradeSkillGuildMember())
        or (api.IsNPCCrafting and api.IsNPCCrafting()) then return end
    local info = api.GetBaseProfessionInfo()
    local name = info and info.professionName
    if not name or name == "" or info.maxSkillLevel == 0 then return end
    local key = WoWTools.modules.character_info.ProfessionSkillID(name) or info.professionID or name
    local ids = api.GetAllRecipeIDs and api.GetAllRecipeIDs()
    local complete = ids and #ids > 0
    if not complete then
        ids = api.GetFilteredRecipeIDs and api.GetFilteredRecipeIDs()
        local search = api.GetRecipeItemNameFilter and api.GetRecipeItemNameFilter()
        complete = (not search or search == "") and Professions and Professions.IsUsingDefaultFilters
            and Professions.IsUsingDefaultFilters(true)
    end
    local recipes, learned = {}, false
    for _, id in ipairs(ids or {}) do
        local recipe = api.GetRecipeInfo(id)
        if recipe and recipe.learned == true and type(recipe.name) == "string" and not recipe.isDummyRecipe then
            recipes[id] = {name=recipe.name, link=recipe.hyperlink or api.GetRecipeLink and api.GetRecipeLink(id),
                icon=recipe.icon}
            learned = true
        elseif recipe and recipe.learned == false then
            recipes[id] = false
        else
            complete = false
        end
    end
    if next(recipes) then return {key=key, name=name, recipes=recipes, complete=complete and learned} end
end


local function ReadTalent(fn, ...)
    if type(fn) ~= "function" then return end
    local ok, value = pcall(fn, ...)
    if ok and not (issecretvalue and issecretvalue(value)) then return value end
end

local function Glyphs(group)
    if not GetGlyphSocketInfo then return end
    local rows = {}
    for slot = 1, NUM_GLYPH_SLOTS or 6 do
        local ok, enabled, kind, _, spell, icon = pcall(GetGlyphSocketInfo, slot, group)
        if ok and enabled and type(spell) == "number" and spell > 0 then
            rows[#rows + 1] = {slot=slot, kind=kind, spell=spell, icon=icon}
        end
    end
    return rows
end

local function TalentTab(index, group)
    local api = C_SpecializationInfo
    local _, name, _, icon, spent, background
    if GetTalentTabInfo then
        _, name, _, icon, spent, background = GetTalentTabInfo(index, false, false, group)
    elseif api and api.GetSpecializationInfo then
        _, name, _, icon, _, _, spent, background = api.GetSpecializationInfo(index, false, false, nil, nil, group)
    end
    if not name then return end

    local tab = {index=index, name=name, icon=icon, spent=spent or 0, background=background, entries={}}
    local count = ReadTalent(GetNumTalents or api and api.GetNumTalents, index, false, false) or MAX_NUM_TALENTS or 40
    for number = 1, count do
        local info
        if api and api.GetTalentInfo then
            info = ReadTalent(api.GetTalentInfo, {specializationIndex=index, talentIndex=number,
                isInspect=false, isPet=false, groupIndex=group})
        end
        local talent, texture, tier, column, rank, maxRank
        if GetTalentInfo then
            local ok, nameValue, iconValue, tierValue, columnValue, rankValue, maximum =
                pcall(GetTalentInfo, index, number, false, false, group)
            if ok then talent, texture, tier, column, rank, maxRank = nameValue, iconValue, tierValue, columnValue, rankValue, maximum end
        end
        if not talent and info then
            talent, texture, tier, column, rank, maxRank =
                info.name, info.icon, info.tier, info.column, info.rank, info.maxRank
        end
        if talent and type(tier) == "number" and tier > 0 and tier <= 15
            and type(column) == "number" and column >= 1 and column <= 4 then
            local link = ReadTalent(GetTalentLink, index, number, false, false, group)
            local prerequisites = {}
            if GetTalentPrereqs then
                local result = {pcall(GetTalentPrereqs, index, number, false, false, group)}
                if result[1] then
                    for i = 2, #result, 3 do
                        if type(result[i]) == "number" and result[i] > 0
                            and type(result[i + 1]) == "number" and result[i + 1] > 0 then
                            prerequisites[#prerequisites + 1] = {tier=result[i], column=result[i + 1]}
                        end
                    end
                end
            end
            tab.entries[#tab.entries + 1] = {name=talent, icon=texture, tier=tier, column=column, rank=rank or 0,
                maximum=maxRank, link=link, spell=info and info.spellID, prerequisites=prerequisites}
        end
    end
    if #tab.entries > 0 then return tab end
end

local function ClassicTalentLoadouts()
    local api = C_SpecializationInfo
    local tabCount = ReadTalent(GetNumTalentTabs or api and api.GetNumSpecializations, false, false)
    if type(tabCount) ~= "number" or tabCount <= 0 then return end
    local groupCount = ReadTalent(GetNumTalentGroups or api and api.GetNumSpecGroups, false, false) or 1
    local active = ReadTalent(GetActiveTalentGroup or api and api.GetActiveSpecGroup, false, false) or 1
    local loadouts = {}
    for group = 1, math.max(1, groupCount) do
        local trees, spent = {}, 0
        for index = 1, tabCount do
            local tab = TalentTab(index, group)
            if tab then
                trees[#trees + 1] = tab
                spent = spent + tab.spent
            end
        end
        if #trees > 0 then
            local points = ReadTalent(GetUnspentTalentPoints, false, false, group)
            loadouts[#loadouts + 1] = {name=group == 1 and (TALENT_SPEC_PRIMARY or "主天赋")
                or (TALENT_SPEC_SECONDARY or "副天赋"), active=group == active,
                trees=trees, glyphs=Glyphs(group), available=type(points) == "number" and (spent + points) or nil}
        end
    end
    if #loadouts > 0 then return loadouts end
end


local function TraitLoadout(api, configID, active)
    local config = api.GetConfigInfo(configID)
    if not config or not config.treeIDs then return end
    local groups, nodes, seen, available, spent = {}, {}, {}, 0, 0
    for _, treeID in ipairs(config.treeIDs) do
        local displays = ReadTalent(api.GetGroupDisplayInfoByTreeID, treeID) or {}
        local groupIDs = {}
        for _, display in ipairs(displays) do groupIDs[#groupIDs + 1] = display.groupID end
        local amounts = {}
        if #groupIDs > 0 then
            for _, group in ipairs(ReadTalent(api.GetGroupCurrencyInfo, configID, groupIDs) or {}) do
                local used, maximum = 0, 0
                for _, currency in ipairs(group.currencyInfos or {}) do
                    used = used + (currency.spent or 0)
                    maximum = maximum + (currency.maxQuantity or (currency.quantity or 0) + (currency.spent or 0))
                end
                if group.traitNodeGroupID then
                    amounts[group.traitNodeGroupID] = used
                    spent, available = spent + used, available + maximum
                end
            end
        end
        for _, display in ipairs(displays) do
            if type(display.displayName) == "string" then
                groups[#groups + 1] = {id=display.groupID, name=display.displayName, icon=display.icon,
                    spent=amounts[display.groupID], order=display.orderIndex or 0}
            end
        end
        for _, id in ipairs(api.GetTreeNodes(treeID) or {}) do
            local node = not seen[id] and api.GetNodeInfo(configID, id)
            seen[id] = true
            if node and node.isVisible ~= false and type(node.posX) == "number" and type(node.posY) == "number" then
                local activeEntry = node.activeEntry and node.activeEntry.entryID
                local choices, selected = {}, nil
                for _, entryID in ipairs(node.entryIDs or {}) do
                    local entry = api.GetEntryInfo(configID, entryID)
                    local definition = entry and entry.definitionID and api.GetDefinitionInfo(entry.definitionID)
                    if definition then
                        local spell = definition.spellID
                        local name = definition.overrideName or ReadTalent(C_Spell and C_Spell.GetSpellName, spell)
                        if name then
                            local option = {name=name, icon=definition.overrideIcon, spell=spell}
                            choices[#choices + 1] = option
                            if activeEntry == entryID then selected = option end
                        end
                    end
                end
                selected = selected or choices[1]
                if selected then
                    local edges = {}
                    for _, edge in ipairs(node.visibleEdges or {}) do
                        if edge.targetNode then edges[#edges + 1] = {target=edge.targetNode, active=edge.isActive == true} end
                    end
                    nodes[#nodes + 1] = {id=id, group=node.groupIDs and node.groupIDs[1], name=selected.name,
                        icon=selected.icon, spell=selected.spell, rank=node.activeRank or 0, maximum=node.maxRanks,
                        x=node.posX, y=node.posY, choices=#choices > 1 and choices or nil, edges=edges}
                end
            end
        end
    end
    if #nodes == 0 then return end
    table.sort(groups, function(a, b) return a.order < b.order end)
    return {active=active, name=config.name, trees=groups, nodes=nodes, spent=spent,
        available=available > 0 and available or nil}
end

local function TraitLoadouts()
    local api = C_Traits
    local talents = C_ClassTalents
    if not talents or not api or not api.GetConfigInfo or not api.GetTreeNodes or not api.GetNodeInfo
        or not api.GetEntryInfo or not api.GetDefinitionInfo then return end
    local active = ReadTalent(talents.GetActiveConfigID)
    if not active then return end

    local current = ReadTalent(TraitLoadout, api, active, true)
    if not current then return end
    current.name = current.name or TALENT_SPEC_PRIMARY or "当前天赋"
    local loadouts, seen = {current}, {[active]=true}
    local specs = C_SpecializationInfo
    local count = ReadTalent(GetNumSpecializations or specs and specs.GetNumSpecializations, false, false) or 0
    local specLookup = GetSpecializationInfo or specs and specs.GetSpecializationInfo
    for index = 1, count do
        local specID = ReadTalent(specLookup, index, false, false)
        if specID then
            for _, id in ipairs(ReadTalent(talents.GetConfigIDsBySpecID, specID) or {}) do
                if not seen[id] then
                    seen[id] = true
                    local saved = ReadTalent(TraitLoadout, api, id, false)
                    if saved then
                        saved.name = saved.name or ("天赋方案 " .. id)
                        loadouts[#loadouts + 1] = saved
                    end
                end
            end
        end
    end
    return loadouts
end

function client.TalentLoadouts()
    return TraitLoadouts() or ClassicTalentLoadouts()
end

function client.Runes()
    local api = C_Engraving
    if not api or not api.IsEngravingEnabled or not api.IsEngravingEnabled() then return nil end
    local rows = {}
    for slot = 1, 19 do
        local rune = api.GetRuneForEquipmentSlot(slot)
        if rune then rows[#rows + 1] = {slot=slot, name=rune.name, icon=rune.iconTexture} end
    end
    return rows
end
