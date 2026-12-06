WoWTools.prr.RegisterSource(function(...)
-- auction_prices.lua -- the lowest buyout per item seen on the auction house
-- (services/auction_scan_service.lua writes, the planner reads), kept between
-- sessions in PRRDB.auctionPrices:
--   [item id] = { price = copper per item (nil -- none on sale), time = when it was seen }

local ADDON, ns = ...
ns.Dataflows = ns.Dataflows or {}

local AuctionPrices = {}
ns.Dataflows.AuctionPrices = AuctionPrices

-- Copper per item, or nil: never seen or none on sale at the last scan.
function AuctionPrices.Get(itemID)
    local entry = itemID and ns.db.auctionPrices[itemID]
    return entry and entry.price or nil
end

-- price -- the lowest buyout per item, nil -- the auction house has none.
function AuctionPrices.Set(itemID, price)
    ns.db.auctionPrices[itemID] = { price = price, time = time() }
end

-- When an item was last looked up, or nil.
function AuctionPrices.SeenAt(itemID)
    local entry = ns.db.auctionPrices[itemID]
    return entry and entry.time or nil
end

-- How many items have a price (or "none on sale") saved.
function AuctionPrices.Count()
    local count = 0
    for _ in pairs(ns.db.auctionPrices) do
        count = count + 1
    end
    return count
end

-- Every saved price gone (the settings button): the planner has none until the next scan.
function AuctionPrices.Clear()
    ns.db.auctionPrices = {}
end

local SECONDS_PER_DAY = 86400

-- The price API of Auctionator (Auctionator.API.v1), nil without it (or with
-- another version of it).
local function AuctionatorApi()
    local auctionator = rawget(_G, "Auctionator")
    local api = type(auctionator) == "table" and type(auctionator.API) == "table" and auctionator.API.v1
    local hasPrices = type(api) == "table" and type(api.GetAuctionPriceByItemID) == "function"
    return hasPrices and api or nil
end

-- Auctionator is there, with the price API PRR reads.
function AuctionPrices.HasAuctionator()
    return AuctionatorApi() ~= nil
end

local function ReadAuctionatorPrice(api, itemID)
    local callerID = ns.Constants.ADDON_SHORT_TITLE
    local ok, price = pcall(api.GetAuctionPriceByItemID, callerID, itemID)
    if not ok or type(price) ~= "number" or not (price > 0) then return nil end

    if type(api.GetAuctionAgeByItemID) == "function" then
        local isRead, days = pcall(api.GetAuctionAgeByItemID, callerID, itemID)
        if isRead and type(days) == "number" then
            return price, days
        end
    end
    return price
end

-- The prices Auctionator saved from its own scans for these items:
-- { [item id] = { price, age = days since it saw it (nil -- not told) } }, how
-- many, the age of the newest (nil -- none told). Nothing without Auctionator
-- or before its first scan.
function AuctionPrices.ReadAuctionator(itemIDs)
    local api = AuctionatorApi()
    local found, count, newest = {}, 0, nil
    if not api then return found, count, newest end
    for _, itemID in ipairs(itemIDs) do
        local price, age = ReadAuctionatorPrice(api, itemID)
        if price then
            found[itemID] = { price = price, age = age }
            count = count + 1
            if age and (not newest or age < newest) then
                newest = age
            end
        end
    end
    return found, count, newest
end

-- The start (00:00) of the day of a moment.
local function DayStart(moment)
    local day = date("*t", moment)
    if type(day) ~= "table" then
        return moment - moment % SECONDS_PER_DAY   -- no calendar: the UTC day
    end
    day.hour, day.min, day.sec = 0, 0, 0
    return time(day)
end

-- Prefer a usable Auctionator price when PRR has none or can tell it is older.
-- Auctionator records whole days, so a PRR price from the same day takes precedence.
function AuctionPrices.GetLatest(itemID)
    local savedPrice = AuctionPrices.Get(itemID)
    local api = AuctionatorApi()
    if not api then return savedPrice end

    local price, age = ReadAuctionatorPrice(api, itemID)
    if not price then return savedPrice end
    if not savedPrice then return price end
    if age and age >= 0 then
        local seenAt = DayStart(time()) - age * SECONDS_PER_DAY
        if seenAt > (AuctionPrices.SeenAt(itemID) or 0) then
            return price
        end
    end
    return savedPrice
end

-- Auctionator's prices into ours; a price of ours seen later stays (a PRR scan
-- after Auctionator's). Auctionator tells only the day it saw a price: it is
-- dated the start of that day, so a scan of ours on the same day wins. How many
-- were taken.
function AuctionPrices.ImportAuctionator(itemIDs)
    local found = AuctionPrices.ReadAuctionator(itemIDs)
    local today = DayStart(time())
    local taken = 0
    for itemID, entry in pairs(found) do
        local seenAt = today - (entry.age or 0) * SECONDS_PER_DAY
        local ours = ns.db.auctionPrices[itemID]
        if not ours or (ours.time or 0) < seenAt then
            ns.db.auctionPrices[itemID] = { price = entry.price, time = seenAt }
            taken = taken + 1
        end
    end
    return taken
end
end)
