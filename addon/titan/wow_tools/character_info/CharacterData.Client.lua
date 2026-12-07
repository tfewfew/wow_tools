-- Titan still exposes the personal bank as the legacy bank container plus purchased bag slots.
local client = {recipeEvents={"TRADE_SKILL_SHOW", "TRADE_SKILL_UPDATE"},
    recipeCatalogEvents={"TRADE_SKILL_FILTER_UPDATE", "NEW_RECIPE_LEARNED", "CRAFT_SHOW", "CRAFT_UPDATE"},
    recipeCloseEvents={"TRADE_SKILL_CLOSE", "CRAFT_CLOSE"},
    bankEvents={"PLAYERBANKBAGSLOTS_CHANGED"}}
WoWTools.modules.character_info.client = client

-- Wrath 3.80.2.71312 SkillLineAbility, SpellEffect and SpellCooldowns.
-- Use recovery or category recovery, excluding the global cooldown and item-use spells.
client.recipeCooldownIDs = {
    [11479]=true, [11480]=true, -- Metal transmutes
    [17559]=true, [17560]=true, [17561]=true, [17562]=true, -- Classic essence transmutes
    [17563]=true, [17564]=true, [17565]=true, [17566]=true,
    [28566]=true, [28567]=true, [28568]=true, [28569]=true, -- Primal transmutes
    [28580]=true, [28581]=true, [28582]=true, [28583]=true, [28584]=true, [28585]=true,
    [53771]=true, [53773]=true, [53774]=true, [53775]=true, -- Eternal transmutes
    [53776]=true, [53777]=true, [53779]=true, [53780]=true, [53781]=true,
    [53782]=true, [53783]=true, [53784]=true, [54020]=true,
    [66658]=true, [66659]=true, [66660]=true, [66662]=true, [66663]=true, [66664]=true, -- Epic gems
    [28027]=true, [28028]=true, -- Prismatic and Void Spheres
    [47280]=true, [62242]=true, -- Brilliant Glass and Icy Prism
    [56005]=true, -- Glacial Bag
    [60893]=true, [61177]=true, [61288]=true, -- Alchemy and Inscription research
}

-- Wrath includes the Rogue axe and Druid polearm proficiencies.
client.rogueOneHandedAxes = true
client.druidPolearms = true
client.titansGripSpell = 46917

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

function client.RecipeCooldowns(tracked, store)
    if not client.IsCraftingOpen() then return end
    if IsTradeSkillLinked and IsTradeSkillLinked() then return end
    local profession = GetTradeSkillLine and GetTradeSkillLine()
    for index = 1, GetNumTradeSkills() do
        local name, kind = GetTradeSkillInfo(index)
        if kind ~= "header" and kind ~= "subheader" then
            local link = GetTradeSkillRecipeLink(index)
            local id = link and tonumber(link:match("enchant:(%d+)"))
            if id and (tracked[id] or client.recipeCooldownIDs[id]) then
                store(id, name, GetTradeSkillCooldown(index), profession)
            end
        end
    end
end

local expandedProfession

function client.ResetRecipeScan()
    expandedProfession = nil
end

local function ReadKnownRecipes(source, complete)
    local key, name = source.key, source.name
    local canExpand = complete and expandedProfession ~= key
    local recipes, expanded = {}, {}

    -- Expand at most once per opening so delayed filter events only read the restored list.
    local ok = pcall(function()
        local index = 1
        while index <= source.count() do
            local recipe, kind, isExpanded = source.row(index)
            if kind == "header" or kind == "subheader" then
                if not isExpanded and canExpand then
                    expandedProfession = key
                    expanded[#expanded + 1] = index
                    source.expand(index)
                    local _, _, open = source.row(index)
                    if not open then complete = false end
                elseif not isExpanded then
                    complete = false
                end
            elseif recipe then
                local link = source.link(index)
                local id = link and tonumber(link:match("|Henchant:(%d+)") or link:match("|Hspell:(%d+)"))
                if id then
                    recipes[id] = {name=recipe, link=link, icon=source.icon and source.icon(index)}
                else
                    complete = false
                end
            else
                complete = false
            end
            index = index + 1
        end
    end)
    for index = #expanded, 1, -1 do
        if not pcall(source.collapse, expanded[index]) then complete = false end
    end
    if ok and next(recipes) then return {key=key, name=name, recipes=recipes, complete=complete} end
end

function client.KnownRecipes()
    local skillID = WoWTools.modules.character_info.ProfessionSkillID
    if client.IsCraftingOpen() then
        if IsTradeSkillLinked and IsTradeSkillLinked() then return end
        local name = GetTradeSkillLine()
        if not name or name == "" or name == "UNKNOWN" or name == UNKNOWN then return end
        local key = skillID(name) or name
        if name == "Smelting" or name == "熔炼" or name == "熔煉" then
            key = 186
            local mining = C_SkillInfo and C_SkillInfo.GetSkillLineInfoByID and C_SkillInfo.GetSkillLineInfoByID(key)
            name = mining and mining.name or name
        end
        local search = TradeSkillFrameEditBox and TradeSkillFrameEditBox:GetText()
        local complete = (search == "" or search == SEARCH)
            and TradeSkillFrameAvailableFilterCheckButton and not TradeSkillFrameAvailableFilterCheckButton:GetChecked()
            and GetTradeSkillSubClassFilter(0) == 1 and GetTradeSkillInvSlotFilter(0) == 1
        return ReadKnownRecipes({key=key, name=name, count=GetNumTradeSkills, link=GetTradeSkillRecipeLink,
            icon=GetTradeSkillIcon, expand=ExpandTradeSkillSubClass, collapse=CollapseTradeSkillSubClass,
            row=function(index)
                local recipe, kind, _, expanded = GetTradeSkillInfo(index)
                return recipe, kind, expanded
            end}, complete)
    end
    if CraftFrame and CraftFrame:IsShown() and GetCraftDisplaySkillLine then
        local name = GetCraftDisplaySkillLine()
        local key = skillID(name)
        if not key then return end
        local complete = GetCraftFilter(0)
            and CraftFrameAvailableFilterCheckButton and not CraftFrameAvailableFilterCheckButton:GetChecked()
        return ReadKnownRecipes({key=key, name=name, count=GetNumCrafts, link=GetCraftRecipeLink,
            icon=GetCraftIcon, expand=ExpandCraftSkillLine, collapse=CollapseCraftSkillLine,
            row=function(index)
                local recipe, _, kind, _, expanded = GetCraftInfo(index)
                return recipe, kind, expanded
            end}, complete)
    end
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

function client.TalentLoadouts()
    return ClassicTalentLoadouts()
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
