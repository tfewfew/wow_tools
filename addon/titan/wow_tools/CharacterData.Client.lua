-- Titan still exposes the personal bank as the legacy bank container plus purchased bag slots.
local client = {recipeEvents={"TRADE_SKILL_SHOW", "TRADE_SKILL_UPDATE"},
    bankEvents={"PLAYERBANKBAGSLOTS_CHANGED"}}
WoWTools.modules.character_info.client = client

function client.CarriedBags()
    local bags = {}
    for id = 0, NUM_BAG_SLOTS or 4 do bags[#bags + 1] = id end
    return bags
end

function client.BankBags()
    local bank = Enum.BagIndex.Bank or BANK_CONTAINER
    local purchased = GetNumBankSlots()
    if not bank or type(purchased) ~= "number" or purchased < 0 or purchased > 7
        or C_Container.GetContainerNumSlots(bank) <= 0 then return nil end
    local bags = {bank}
    for offset = 1, purchased do bags[#bags + 1] = (NUM_BAG_SLOTS or 4) + offset end
    return bags
end

function client.Currencies()
    if not GetCurrencyListSize or not GetCurrencyListInfo then return nil end
    local rows = {}
    for index = 1, GetCurrencyListSize() do
        local name, header, _, _, _, count, icon, maximum, _, _, _, itemId = GetCurrencyListInfo(index)
        if name and not header then rows[name] = {name=name, count=count, icon=icon, maximum=maximum, id=itemId} end
    end
    return rows
end

function client.IsCraftingOpen()
    return TradeSkillFrame and TradeSkillFrame:IsShown()
end

function client.RecipeCooldowns(store)
    if not client.IsCraftingOpen() then return end
    if IsTradeSkillLinked and IsTradeSkillLinked() then return end
    local profession = GetTradeSkillLine and GetTradeSkillLine()
    for index = 1, GetNumTradeSkills() do
        local name, kind = GetTradeSkillInfo(index)
        if kind ~= "header" and kind ~= "subheader" then
            local link = GetTradeSkillRecipeLink(index)
            local id = link and tonumber(link:match("enchant:(%d+)"))
            if id then store(id, name, GetTradeSkillCooldown(index), profession) end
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
