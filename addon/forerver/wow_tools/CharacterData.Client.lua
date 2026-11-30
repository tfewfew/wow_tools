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
        local _, name, _, _, _, _, spent = api.GetSpecializationInfo(index, false, false, nil, nil, group)
        if name then
            local row = {name=name, spent=spent, entries={}}
            for talent = 1, talentCount(index, false, false) or 0 do
                local info = api.GetTalentInfo({specializationIndex=index, talentIndex=talent,
                    isInspect=false, isPet=false, groupIndex=group})
                if info and type(info.name) == "string" and (info.rank or 0) > 0 then
                    row.entries[#row.entries + 1] = {name=info.name, rank=info.rank, maximum=info.maxRank}
                end
            end
            tabs[#tabs + 1] = row
        end
    end
    return #tabs > 0 and tabs or nil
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
