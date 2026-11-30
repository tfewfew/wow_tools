-- Forever exposes bank storage as purchased C_Bank tabs and carries a reagent bag.
local client = {recipeEvents={"TRADE_SKILL_SHOW", "TRADE_SKILL_LIST_UPDATE"},
    bankEvents={"BANK_TABS_CHANGED"}}
WoWTools.modules.character_info.client = client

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

function client.RecipeCooldowns(store)
    local api = C_TradeSkillUI
    if not client.IsCraftingOpen() or not api.IsTradeSkillReady() or api.IsTradeSkillLinked()
        or api.IsTradeSkillGuild() then return end
    local profession = api.GetBaseProfessionInfo()
    local getRecipes = api.GetAllRecipeIDs or api.GetFilteredRecipeIDs
    if not getRecipes then return end
    for _, id in ipairs(getRecipes() or {}) do
        local info = api.GetRecipeInfo(id)
        if info and info.learned then
            local remaining, _, charges = api.GetRecipeCooldown(id)
            if type(charges) == "number" and charges > 0 then remaining = 0 end
            store(id, info.name, remaining, profession and profession.professionName)
        end
    end
end

function client.Talents()
    local api = C_SpecializationInfo
    if not api or not api.GetSpecializationInfo or not api.GetTalentInfo then return nil end
    local tabCount = GetNumTalentTabs or api.GetNumSpecializations
    local talentCount = GetNumTalents or api.GetNumTalents
    if not tabCount or not talentCount then return nil end
    local tabs = {}
    local group = api.GetActiveSpecGroup and api.GetActiveSpecGroup()
    for index = 1, tabCount(false, false) or 0 do
        local _, name, _, icon, _, _, spent = api.GetSpecializationInfo(index, false, false, nil, nil, group)
        if name then
            local row = {name=name, icon=icon, spent=spent, entries={}}
            for talent = 1, talentCount(index, false, false) or 0 do
                local info = api.GetTalentInfo({specializationIndex=index, talentIndex=talent,
                    isInspect=false, isPet=false, groupIndex=group})
                if info and type(info.name) == "string" then
                    row.entries[#row.entries + 1] = {name=info.name, rank=info.rank or 0, maximum=info.maxRank,
                        tier=info.tier, column=info.column, icon=info.icon or info.iconID, spell=info.spellID}
                end
            end
            tabs[#tabs + 1] = row
        end
    end
    return #tabs > 0 and tabs or nil
end


function client.TraitTalents()
    local api = C_Traits
    local getConfig = C_ClassTalents and C_ClassTalents.GetActiveConfigID
    if not getConfig or not api or not api.GetConfigInfo or not api.GetTreeNodes or not api.GetNodeInfo
        or not api.GetEntryInfo or not api.GetDefinitionInfo then return nil end
    local configID = getConfig()
    local config = configID and api.GetConfigInfo(configID)
    if not config or not config.treeIDs then return nil end
    local groups, nodes, seen = {}, {}, {}
    for _, treeID in ipairs(config.treeIDs) do
        local displays = api.GetGroupDisplayInfoByTreeID and api.GetGroupDisplayInfoByTreeID(treeID) or {}
        local groupIDs = {}
        for _, display in ipairs(displays) do groupIDs[#groupIDs + 1] = display.groupID end
        local amounts = {}
        if #groupIDs > 0 and api.GetGroupCurrencyInfo then
            for _, group in ipairs(api.GetGroupCurrencyInfo(configID, groupIDs) or {}) do
                local spent = 0
                for _, currency in ipairs(group.currencyInfos or {}) do spent = spent + (currency.spent or 0) end
                if group.traitNodeGroupID then amounts[group.traitNodeGroupID] = spent end
            end
        end
        table.sort(displays, function(a, b) return (a.orderIndex or 0) < (b.orderIndex or 0) end)
        for _, display in ipairs(displays) do
            if type(display.displayName) == "string" then
                groups[#groups + 1] = {name=display.displayName, icon=display.icon, spent=amounts[display.groupID], entries={}}
            end
        end
        for _, id in ipairs(api.GetTreeNodes(treeID) or {}) do
            local node = not seen[id] and api.GetNodeInfo(configID, id)
            seen[id] = true
            if node and node.isVisible ~= false and type(node.posX) == "number" and type(node.posY) == "number" then
                local entryID = node.activeEntry and node.activeEntry.entryID or node.entryIDs and node.entryIDs[1]
                local entry = entryID and api.GetEntryInfo(configID, entryID)
                local definition = entry and entry.definitionID and api.GetDefinitionInfo(entry.definitionID)
                if definition then
                    local spell = definition.spellID
                    local name = definition.overrideName or (spell and C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(spell))
                    if name then
                        nodes[#nodes + 1] = {name=name, icon=definition.overrideIcon, spell=spell, rank=node.activeRank or 0,
                            maximum=node.maxRanks, x=node.posX, y=node.posY, size=24}
                    end
                end
            end
        end
    end
    if #nodes > 0 then return {groups=groups, nodes=nodes} end
end

function client.Glyphs()
    if not GetGlyphSocketInfo then return nil end
    local rows = {}
    local group = C_SpecializationInfo and C_SpecializationInfo.GetActiveSpecGroup
    group = group and group() or GetActiveTalentGroup and GetActiveTalentGroup()
    for slot = 1, NUM_GLYPH_SLOTS or 6 do
        local enabled, kind, _, spell, icon, id = GetGlyphSocketInfo(slot, group)
        if enabled and spell then rows[#rows + 1] = {slot=slot, kind=kind, spell=spell, icon=icon, id=id} end
    end
    return rows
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
