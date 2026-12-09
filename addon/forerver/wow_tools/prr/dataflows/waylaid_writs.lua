WoWTools.prr.RegisterSource(function(...)
local ADDON, ns = ...
ns.Dataflows = ns.Dataflows or {}

local AuctionPrices = ns.Dataflows.AuctionPrices
local ItemNames = ns.Dataflows.ItemNames
local Lower = ns.Utilities.Lower
local Writs = ns.Database.WaylaidWrits
local WritMaps = ns.Database.WaylaidWritMaps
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
    local isQuestCompleted = C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted
    if isOnQuest then
        for _, writ in ipairs(Writs) do
            local questID = writ[5]
            if isOnQuest(questID) and not (isQuestCompleted and isQuestCompleted(questID)) then
                quests[questID] = true
                activeCount = activeCount + 1
                pendingReputation = pendingReputation + writ[4]
            end
        end
    end
    return quests, activeCount, pendingReputation
end

local function TurnInWaypoint(questID)
    if not (C_QuestLog and C_QuestLog.ReadyForTurnIn and C_QuestLog.GetNextWaypoint
        and C_Map and C_Map.GetMapInfo) then return end
    if not C_QuestLog.ReadyForTurnIn(questID) then return end

    local mapID, x, y = C_QuestLog.GetNextWaypoint(questID)
    if not (mapID and x and y and x >= 0 and x <= 1 and y >= 0 and y <= 1) then return end
    return mapID, x * 100, y * 100
end

function WaylaidWrits.Rows(sortKey, ascending)
    sortKey = sortKey or "reputationPerGold"
    local prices = {}
    for _, itemID in ipairs(itemIDs) do
        prices[itemID] = AuctionPrices.GetLatest(itemID)
    end

    local rows = {}
    local activeQuests = WaylaidWrits.ActiveQuests()
    local isQuestCompleted = C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted
    local zoneNames = {}
    local bestRate
    for _, writ in ipairs(Writs) do
        local writID, itemID, count, reputation, questID, zone, x, y = unpack(writ)
        local isActive = activeQuests[questID] == true
        local isCompleted = not isActive and isQuestCompleted and isQuestCompleted(questID)
        local mapID = WritMaps[zone]
        if not mapID and isActive then
            mapID, x, y = TurnInWaypoint(questID)
        end
        if mapID then
            if zoneNames[mapID] == nil then
                zoneNames[mapID] = ns.Dataflows.Trainers.ZoneName(mapID) or false
            end
            zone = zoneNames[mapID] or zone
        end
        local writPrice, itemPrice = prices[writID], prices[itemID]
        local total = writPrice and itemPrice and writPrice + itemPrice * count
        local rate = total and total > 0 and reputation * COPPER_PER_GOLD / total or nil
        if rate and (not bestRate or rate > bestRate) then
            bestRate = rate
        end
        local name = sortKey == "name" and ItemNames.ItemPlainName(writID)
        rows[#rows + 1] = {
            writID = writID,
            itemID = itemID,
            count = count,
            reputation = reputation,
            isActive = isActive,
            isCompleted = isCompleted,
            statusOrder = isActive and 3 or (isCompleted and 1 or 2),
            map = mapID,
            x = x,
            y = y,
            name = name and Lower(name) or nil,
            destination = zone and string.format("%s %.1f, %.1f", zone, x, y),
            destinationOrder = zone and string.format("%s %05.1f %05.1f", Lower(zone), x, y),
            writPrice = writPrice,
            itemPrice = itemPrice,
            total = total,
            reputationPerGold = rate,
        }
    end

    table.sort(rows, function(first, second)
        if sortKey ~= "statusOrder" and first.isActive ~= second.isActive then
            return first.isActive
        end
        local firstValue, secondValue = first[sortKey], second[sortKey]
        if firstValue == secondValue then
            return first.writID < second.writID
        end
        if firstValue == nil or secondValue == nil then
            return firstValue ~= nil
        end
        if ascending then
            return firstValue < secondValue
        end
        return firstValue > secondValue
    end)
    return rows, bestRate
end
end)
