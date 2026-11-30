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
        local name, header, _, _, _, count, icon, maximum = GetCurrencyListInfo(index)
        if name and not header then
            local getLink = C_CurrencyInfo and C_CurrencyInfo.GetCurrencyListLink or GetCurrencyListLink
            local link = getLink and getLink(index)
            local id = type(link) == "string" and tonumber(link:match("currency:(%d+)")) or nil
            rows[name] = {name=name, count=count, icon=icon, maximum=maximum, id=id}
        end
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

function client.AuctionPrices()
    if not GetNumAuctionItems or not GetAuctionItemInfo then return nil end
    local prices = {}
    for index = 1, GetNumAuctionItems("list") or 0 do
        local _, _, count, _, _, _, _, _, _, buyout, _, _, _, _, _, _, id, ready = GetAuctionItemInfo("list", index)
        if ready and id and type(buyout) == "number" and buyout > 0 then
            local price = buyout / math.max(1, count or 1)
            if not prices[id] or price < prices[id].price then
                prices[id] = {price=price, link=GetAuctionItemLink("list", index)}
            end
        end
    end
    return prices
end

function client.OwnedAuctions()
    if not GetNumAuctionItems or not GetAuctionItemInfo then return nil end
    local rows = {}
    for index = 1, GetNumAuctionItems("owner") or 0 do
        local _, _, count, _, _, _, _, _, _, price, bid, _, _, _, _, status, id = GetAuctionItemInfo("owner", index)
        if id then
            rows[#rows + 1] = {id=id, count=count, link=GetAuctionItemLink("owner", index),
                price=price, bid=bid, status=status}
        end
    end
    return rows
end
