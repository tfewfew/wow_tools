WoWTools.prr.RegisterSource(function(...)
-- Waylaid merchant offers from the bundled and local vendor scans.
local ADDON, ns = ...
ns.Dataflows = ns.Dataflows or {}

local WaylaidRecipes = {}
ns.Dataflows.WaylaidRecipes = WaylaidRecipes

-- ItemRecipeSubclass values from the client, mapped to profession skill lines.
local PROFESSION_BY_SUBCLASS = {
    [1] = 165, [2] = 197, [3] = 202, [4] = 164, [5] = 185, [6] = 171,
    [7] = 129, [8] = 333, [9] = 356, [10] = 755, [11] = 773,
}

function WaylaidRecipes.TaughtProfession(itemID)
    local recipes = ns.Dataflows.RecipeIndex.TaughtBy(itemID)
    return recipes and recipes[1] and recipes[1].profession
end

function WaylaidRecipes.SubclassProfession(subclass)
    return PROFESSION_BY_SUBCLASS[subclass]
end

function WaylaidRecipes.SaveMerchant(merchantID, snapshot)
    -- The client may omit a requirement when the current character meets it.
    local previous = ns.db.waylaidRecipes[merchantID]
    if previous then
        for itemID, offer in pairs(snapshot.offers) do
            local oldOffer = previous.offers[itemID]
            offer.reputation = offer.reputation or (oldOffer and oldOffer.reputation)
        end
    end
    ns.db.waylaidRecipes[merchantID] = snapshot
end

-- Older merchant scans may have a name and icon for the currency but no hyperlink.
function WaylaidRecipes.CostCurrencyID(cost)
    if cost.currencyID then return cost.currencyID end
    if cost.itemID then return nil end
    local favorID = ns.Constants.MERCHANT_FAVOR_CURRENCY_ID
    local favor = C_CurrencyInfo and C_CurrencyInfo.GetCurrencyInfo and C_CurrencyInfo.GetCurrencyInfo(favorID)
    if cost.name == "Merchant's Favor" or (favor and ((cost.name and cost.name == favor.name)
        or (cost.texture and cost.texture == favor.iconFileID))) then
        return favorID
    end
end

function WaylaidRecipes.Rows()
    local merchants = {}
    for merchantID, snapshot in pairs(ns.Database.WaylaidRecipes) do
        merchants[tonumber(merchantID)] = snapshot
    end
    for merchantID, snapshot in pairs(ns.db.waylaidRecipes) do
        local bundled = merchants[merchantID]
        if not bundled or snapshot.scannedAt >= bundled.scannedAt then
            merchants[merchantID] = snapshot
        end
    end

    local rows = {}
    for merchantID, snapshot in pairs(merchants) do
        local bundled = ns.Database.WaylaidRecipes[tostring(merchantID)]
        for itemID, offer in pairs(snapshot.offers) do
            local bundledOffer = bundled and bundled.offers[tostring(itemID)]
            itemID = tonumber(itemID)
            local profession = WaylaidRecipes.TaughtProfession(itemID) or offer.profession
            rows[#rows + 1] = {
                itemID = itemID,
                name = ns.Dataflows.ItemNames.ItemPlainName(itemID) or offer.name,
                professionID = profession,
                profession = profession and ns.GameData.ProfessionName(profession) or nil,
                merchantID = merchantID,
                merchant = snapshot.name,
                reputation = offer.reputation or (bundledOffer and bundledOffer.reputation),
                copper = offer.copper,
                stackCount = offer.stackCount,
                costs = offer.costs,
            }
        end
    end
    table.sort(rows, function(first, second)
        if first.profession ~= second.profession then
            return (first.profession or "") < (second.profession or "")
        end
        if first.name ~= second.name then return first.name < second.name end
        if first.itemID ~= second.itemID then return first.itemID < second.itemID end
        return first.merchantID < second.merchantID
    end)
    return rows
end
end)
