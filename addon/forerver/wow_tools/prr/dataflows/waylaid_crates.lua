WoWTools.prr.RegisterSource(function(...)
local ADDON, ns = ...
ns.Dataflows = ns.Dataflows or {}

local AuctionPrices = ns.Dataflows.AuctionPrices
local Crates = ns.Database.WaylaidCrates
local WaylaidCrates = {}
ns.Dataflows.WaylaidCrates = WaylaidCrates

local itemIDs = {}
local seen = {}
local cratesByItemID = {}
for _, crate in ipairs(Crates) do
    cratesByItemID[crate.itemID] = crate
    table.insert(itemIDs, crate.itemID)
    for _, bundle in ipairs(crate.bundles) do
        local itemID = bundle[1]
        if not seen[itemID] then
            seen[itemID] = true
            table.insert(itemIDs, itemID)
        end
    end
end
table.sort(itemIDs)
WaylaidCrates.ItemIDs = itemIDs

local function IsCheaper(first, second)
    if first.costPerFavor == second.costPerFavor then
        return first.itemID < second.itemID
    end
    return (first.costPerFavor or math.huge) < (second.costPerFavor or math.huge)
end

local function Evaluate(crate, getPrice)
    local row = {
        itemID = crate.itemID,
        favor = crate.favor,
        cratePrice = getPrice(crate.itemID),
        bundles = {},
    }
    for _, bundle in ipairs(crate.bundles) do
        local itemID, count = bundle[1], bundle[2]
        local unitPrice = getPrice(itemID)
        local cost = unitPrice and unitPrice * count
        local option = { itemID = itemID, count = count, cost = cost }
        table.insert(row.bundles, option)
        if cost and (not row.cheapest or cost < row.cheapest.cost) then
            row.cheapest = option
        end
    end
    if row.cratePrice and row.cheapest then
        row.total = row.cratePrice + row.cheapest.cost
        row.costPerFavor = row.total / row.favor
    end
    return row
end

function WaylaidCrates.ForItem(itemID)
    local crate = cratesByItemID[itemID]
    if crate then
        return Evaluate(crate, AuctionPrices.GetLatest)
    end
end

function WaylaidCrates.Rows()
    local prices = {}
    for _, itemID in ipairs(itemIDs) do
        prices[itemID] = AuctionPrices.GetLatest(itemID)
    end
    local function PriceForItem(itemID)
        return prices[itemID]
    end

    local rows = {}
    for _, crate in ipairs(Crates) do
        table.insert(rows, Evaluate(crate, PriceForItem))
    end
    table.sort(rows, IsCheaper)
    return rows
end
end)
