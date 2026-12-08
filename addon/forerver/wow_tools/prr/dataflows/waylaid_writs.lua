WoWTools.prr.RegisterSource(function(...)
local ADDON, ns = ...
ns.Dataflows = ns.Dataflows or {}

local AuctionPrices = ns.Dataflows.AuctionPrices
local Writs = ns.Database.WaylaidWrits
local WaylaidWrits = {}
ns.Dataflows.WaylaidWrits = WaylaidWrits

local COPPER_PER_GOLD = 10000
local itemIDs, seen = {}, {}
for _, writ in ipairs(Writs) do
    for column = 1, 2 do
        local itemID = writ[column]
        if not seen[itemID] then
            seen[itemID] = true
            itemIDs[#itemIDs + 1] = itemID
        end
    end
end
table.sort(itemIDs)
WaylaidWrits.ItemIDs = itemIDs

function WaylaidWrits.ActiveQuests()
    local quests = {}
    local activeCount, pendingReputation = 0, 0
    local isOnQuest = C_QuestLog and C_QuestLog.IsOnQuest
    if isOnQuest then
        for _, writ in ipairs(Writs) do
            local questID = writ[5]
            if isOnQuest(questID) then
                quests[questID] = true
                activeCount = activeCount + 1
                pendingReputation = pendingReputation + writ[4]
            end
        end
    end
    return quests, activeCount, pendingReputation
end

function WaylaidWrits.Rows()
    local prices = {}
    for _, itemID in ipairs(itemIDs) do
        prices[itemID] = AuctionPrices.GetLatest(itemID)
    end

    local rows = {}
    local activeQuests = WaylaidWrits.ActiveQuests()
    local bestRate
    for _, writ in ipairs(Writs) do
        local writID, itemID, count, reputation, questID = unpack(writ)
        local writPrice, itemPrice = prices[writID], prices[itemID]
        local total = writPrice and itemPrice and writPrice + itemPrice * count
        local rate = total and total > 0 and reputation * COPPER_PER_GOLD / total or nil
        if rate and (not bestRate or rate > bestRate) then
            bestRate = rate
        end
        rows[#rows + 1] = {
            writID = writID,
            itemID = itemID,
            count = count,
            reputation = reputation,
            isActive = activeQuests[questID] == true,
            writPrice = writPrice,
            itemPrice = itemPrice,
            total = total,
            reputationPerGold = rate,
        }
    end

    table.sort(rows, function(first, second)
        if first.isActive ~= second.isActive then
            return first.isActive
        end
        if first.reputationPerGold == second.reputationPerGold then
            return first.writID < second.writID
        end
        return (first.reputationPerGold or 0) > (second.reputationPerGold or 0)
    end)
    return rows, bestRate
end
end)
