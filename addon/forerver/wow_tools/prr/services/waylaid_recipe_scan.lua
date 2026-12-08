WoWTools.prr.RegisterSource(function(...)
-- A manual snapshot of the recipe offers at the currently open merchant.
local ADDON, ns = ...
ns.Services = ns.Services or {}

local WaylaidRecipeScan = {}
ns.Services.WaylaidRecipeScan = WaylaidRecipeScan

local WaylaidRecipes = ns.Dataflows.WaylaidRecipes
local RECIPE_CLASS = 9
local ENGLISH_RANKS = { "Hated", "Hostile", "Unfriendly", "Neutral", "Friendly", "Honored", "Revered", "Exalted" }
local reputationTooltip

local function ItemInfo(index)
    if C_MerchantFrame and C_MerchantFrame.GetItemInfo then
        return C_MerchantFrame.GetItemInfo(index)
    end
    local name, _, price, stackCount, _, _, _, extendedCost, currencyID = GetMerchantItemInfo(index)
    return { name = name, price = price, stackCount = stackCount, hasExtendedCost = extendedCost,
        currencyID = currencyID }
end

local function CostItems(index, hasExtendedCost)
    local costs = {}
    local count = GetMerchantItemCostInfo(index) or 0
    if hasExtendedCost and count == 0 then return nil end
    for costIndex = 1, count do
        local texture, amount, link, name = GetMerchantItemCostItem(index, costIndex)
        local itemID, currencyID
        if link then
            name = name or link:match("%[(.-)%]")
            itemID = tonumber(link:match("|Hitem:(%d+)"))
            currencyID = tonumber(link:match("|Hcurrency:(%d+)"))
        end
        if not (amount and (name or itemID or currencyID or texture)) then return nil end
        local cost = { amount = amount, itemID = itemID, currencyID = currencyID,
            name = name, texture = texture }
        cost.currencyID = WaylaidRecipes.CostCurrencyID(cost)
        costs[#costs + 1] = cost
    end
    return costs
end

local function TextReputation(text, red, green, blue)
    if type(text) ~= "string" or ns.Utilities.IsSecret(text) then return nil end
    text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    local englishRank = text:match("^%s*Requires (%a+) with this faction%.?%s*$")
    for rank, name in ipairs(ENGLISH_RANKS) do
        if englishRank == name then return { rank = rank, text = text } end
    end

    -- Forever also emits this purchase requirement as plain red text.
    if not (red and green and blue and red > 0.75 and green < 0.4 and blue < 0.4) then return nil end
    local matchedRank, matchedLength
    for rank = 1, #ENGLISH_RANKS do
        local label = _G["FACTION_STANDING_LABEL" .. rank]
        if label and text:find(label, 1, true) and (not matchedLength or #label > matchedLength) then
            matchedRank, matchedLength = rank, #label
        end
    end
    if matchedRank then return { rank = matchedRank, text = text } end
end

local function DataReputation(data)
    if not (data and data.lines) then return nil end
    local lineTypes = Enum and Enum.TooltipDataLineType
    local requirementTypes = Enum and Enum.TooltipDataUsageRequirementType
    for _, line in ipairs(data.lines) do
        if lineTypes and lineTypes.UsageRequirement and requirementTypes and requirementTypes.Reputation
            and line.type == lineTypes.UsageRequirement and line.requirementType == requirementTypes.Reputation
            and (line.reactionLevel or line.leftText) then
            return { factionID = line.factionID, rank = line.reactionLevel, text = line.leftText }
        end
        local color = line.leftColor
        local requirement = TextReputation(line.leftText, color and color.r, color and color.g, color and color.b)
        if requirement then return requirement end
    end
end

local function RenderedReputation(setTooltip, index)
    local tooltip = reputationTooltip
    if not setTooltip then return nil end
    tooltip:SetOwner(UIParent, "ANCHOR_NONE")
    tooltip:ClearLines()
    setTooltip(tooltip, index)
    local requirement
    for i = 1, tooltip:NumLines() do
        local line = _G[tooltip:GetName() .. "TextLeft" .. i]
        if line then
            requirement = TextReputation(line:GetText(), line:GetTextColor())
            if requirement then break end
        end
    end
    tooltip:Hide()
    return requirement
end

local function ReputationRequirement(index, itemID)
    if C_TooltipInfo then
        local merchantData = C_TooltipInfo.GetMerchantItem and C_TooltipInfo.GetMerchantItem(index)
        local requirement = DataReputation(merchantData)
        if requirement then return requirement end
        local itemData = C_TooltipInfo.GetItemByID and C_TooltipInfo.GetItemByID(itemID)
        requirement = DataReputation(itemData)
        if requirement then return requirement end
    end
    if not reputationTooltip then
        reputationTooltip = CreateFrame("GameTooltip", "PRRWaylaidReputationTooltip", UIParent, "GameTooltipTemplate")
    end
    return RenderedReputation(reputationTooltip.SetMerchantItem, index)
        or RenderedReputation(reputationTooltip.SetItemByID, itemID)
end

function WaylaidRecipeScan.Scan()
    local guid = MerchantFrame and MerchantFrame:IsShown() and UnitGUID("npc")
    local merchantID = guid and tonumber(guid:match("^Creature%-%d+%-%d+%-%d+%-%d+%-(%d+)%-"))
    if not merchantID then return nil, "open_merchant" end

    local merchantName = UnitName("npc")
    local count = GetMerchantNumItems()
    if not merchantName or not count or count == 0 then return nil, "loading" end

    local offers = {}
    local recipes = 0
    local professions = {}
    for index = 1, count do
        local info = ItemInfo(index)
        if not (info and info.name) then return nil, "loading" end
        if not info.currencyID then
            local itemID = GetMerchantItemID(index)
            if not itemID then return nil, "loading" end
            local _, _, _, _, _, class, subclass = C_Item.GetItemInfoInstant(itemID)
            if not class then
                ns.Dataflows.ItemNames.Request(itemID)
                return nil, "loading"
            end
            local taughtProfession = WaylaidRecipes.TaughtProfession(itemID)
            if class == RECIPE_CLASS or taughtProfession then
                local profession = taughtProfession or WaylaidRecipes.SubclassProfession(subclass)
                local costs = CostItems(index, info.hasExtendedCost)
                if not costs or info.price == nil then return nil, "loading" end
                if not offers[itemID] then recipes = recipes + 1 end
                offers[itemID] = { name = info.name, profession = profession, copper = info.price,
                    stackCount = math.max(info.stackCount or 1, 1), costs = costs,
                    reputation = ReputationRequirement(index, itemID) }
                if profession then professions[profession] = true end
            end
        end
    end
    if recipes == 0 then return nil, "no_recipes" end

    -- Generic recipe books lack a profession subclass. A specialist selling
    -- recipes for exactly one profession provides enough context for those books.
    local profession = next(professions)
    if profession and not next(professions, profession) then
        for _, offer in pairs(offers) do
            offer.profession = offer.profession or profession
        end
    end

    WaylaidRecipes.SaveMerchant(merchantID, { name = merchantName, scannedAt = time(), offers = offers })
    return recipes, merchantName
end
end)
