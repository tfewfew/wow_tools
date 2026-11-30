WoWTools.prr.RegisterSource(function(...)
-- trainers.lua -- the profession trainers of database/trainers.lua for the
-- Trainers tab (components/trainers_tab.lua): who teaches a profession, up to
-- which rank, where they stand, how far from the character and which way.
--
-- Positions: the map spot of a trainer (uiMapID, x, y in percent) and of the
-- character go to world positions (C_Map.GetWorldPosFromMapPos: yards on a
-- continent). The way to a trainer is read on the axes of the character's map:
-- two spots of it a little apart give east and south in world terms, so the
-- arrow does not depend on how the world axes run.

local ADDON, ns = ...
ns.Dataflows = ns.Dataflows or {}

local Trainers = {}
ns.Dataflows.Trainers = Trainers

local Database = ns.Database.ProfessionTrainers
local AXIS_STEP = 0.1                       -- the two spots of the map that give its axes
local FACTIONS = { Alliance = "A", Horde = "H" }

local CONTINENT_MAP_TYPE = 2                -- Enum.UIMapType.Continent
local MAX_MAP_DEPTH = 10                    -- the parents of a map walked up to its continent

local worldOf = {}   -- [npc id] = { continent, x, y } | false -- the world spot, once
local continentOf = {}   -- [uiMapID] = the name of its continent | false

-- A spot of a map (x, y from 0 to 1) in the world: continent, x, y; nil -- the game does not tell.
local function WorldPosition(map, x, y)
    if not (C_Map and C_Map.GetWorldPosFromMapPos and CreateVector2D) then return nil end
    local ok, continent, world = pcall(C_Map.GetWorldPosFromMapPos, map, CreateVector2D(x, y))
    if not ok or not continent or type(world) ~= "table" then return nil end
    local worldX, worldY = world.x, world.y
    if world.GetXY then
        worldX, worldY = world:GetXY()
    end
    if type(worldX) ~= "number" or type(worldY) ~= "number" then return nil end
    return continent, worldX, worldY
end

local function NpcWorld(npcID)
    if worldOf[npcID] == nil then
        local npc = Database.Npcs[npcID]
        local continent, x, y = WorldPosition(npc.map, npc.x / 100, npc.y / 100)
        worldOf[npcID] = continent and { continent = continent, x = x, y = y } or false
    end
    return worldOf[npcID] or nil
end

-- The skill lines that have trainers, by their names in the game's language.
function Trainers.Professions()
    local professions = {}
    for profession in pairs(Database.Teach) do
        table.insert(professions, profession)
    end
    table.sort(professions, function(a, b)
        return ns.GameData.ProfessionName(a) < ns.GameData.ProfessionName(b)
    end)
    return professions
end

-- "A" | "H" | nil -- the faction of the character in the terms of the base.
function Trainers.PlayerFaction()
    local faction = UnitFactionGroup and UnitFactionGroup("player")
    return FACTIONS[faction]
end

-- Where the character is: { continent, x, y, east = { x, y }, north = { x, y } }
-- (the unit axes of its map in the world), nil -- not known (an instance, no map).
function Trainers.PlayerPosition()
    if not (C_Map and C_Map.GetBestMapForUnit and C_Map.GetPlayerMapPosition) then return nil end
    local map = C_Map.GetBestMapForUnit("player")
    local spot = map and C_Map.GetPlayerMapPosition(map, "player")
    if not spot then return nil end
    local spotX, spotY = spot.x, spot.y
    if spot.GetXY then
        spotX, spotY = spot:GetXY()
    end
    local continent, x, y = WorldPosition(map, spotX, spotY)
    local _, eastX, eastY = WorldPosition(map, spotX + AXIS_STEP, spotY)
    local _, southX, southY = WorldPosition(map, spotX, spotY + AXIS_STEP)
    if not (continent and eastX and southX) then return nil end
    local function Unit(dx, dy)
        local length = math.sqrt(dx * dx + dy * dy)
        if length == 0 then return nil end
        return { x = dx / length, y = dy / length }
    end
    local east = Unit(eastX - x, eastY - y)
    local south = Unit(southX - x, southY - y)
    if not (east and south) then return nil end
    return { continent = continent, x = x, y = y, east = east, north = { x = -south.x, y = -south.y } }
end

-- How far a trainer is (yards) and which way: the angle from north towards
-- west, as the game turns the character (GetPlayerFacing). nil, "far" -- on
-- another continent; nil -- not known.
function Trainers.Bearing(npcID, player)
    local spot = NpcWorld(npcID)
    if not (spot and player) then return nil end
    if spot.continent ~= player.continent then return nil, "far" end
    local dx, dy = spot.x - player.x, spot.y - player.y
    local distance = math.sqrt(dx * dx + dy * dy)
    local north = dx * player.north.x + dy * player.north.y
    local east = dx * player.east.x + dy * player.east.y
    local atan2 = math.atan2 or math.atan
    return distance, atan2(-east, north)
end

-- The trainers of a profession: { npc, name, faction, map, x, y, from, rank
-- (the skills it teaches: 1-150), kind ("trainer" | "book" | "quest"), isOwnFaction };
-- faction -- "A" | "H" (its trainers and the neutral ones) | "both".
function Trainers.List(profession, faction)
    local own = Trainers.PlayerFaction()
    local rows = {}
    local function Add(npcID, from, rank, kind)
        local npc = Database.Npcs[npcID]
        if not npc then return end
        local isShown = npc.faction == "" or faction == "both" or npc.faction == faction
        if not isShown then return end
        local isOwn = npc.faction == "" or own == nil or npc.faction == own
        table.insert(rows, {
            npc = npcID, name = npc.name, faction = npc.faction, map = npc.map, x = npc.x, y = npc.y,
            from = from, rank = rank, kind = kind, isOwnFaction = isOwn,
        })
    end
    for npcID, span in pairs(Database.Teach[profession] or {}) do
        Add(npcID, span[1], span[2], "trainer")
    end
    for _, special in ipairs(Database.Special[profession] or {}) do
        Add(special.npc, special.from, special.rank, special.kind)
    end
    return rows
end

-- Rows nearest first (the ones with no distance last), then the higher rank, then by name.
function Trainers.Sort(rows, player)
    for _, row in ipairs(rows) do
        row.distance, row.angle = Trainers.Bearing(row.npc, player)
        if row.angle == "far" then
            row.angle, row.isFar = nil, true
        else
            row.isFar = false
        end
    end
    table.sort(rows, function(a, b)
        if (a.distance ~= nil) ~= (b.distance ~= nil) then
            return a.distance ~= nil
        end
        if a.distance and b.distance and a.distance ~= b.distance then
            return a.distance < b.distance
        end
        if a.rank ~= b.rank then
            return a.rank > b.rank
        end
        return a.name < b.name
    end)
    return rows
end

-- The skill a trainer asks to open its list: the requirement of its lowest rank
-- (Journeyman 50, Expert 125, Artisan 200).
local OPEN_SKILLS = { [1] = 0, [75] = 50, [150] = 125, [225] = 200 }

-- The nearest trainer of the character's faction (and the neutral ones) that
-- may teach a recipe: one whose ranks reach past the skill the recipe asks and
-- that opens its list at the character's skill; the nearest first (Sort). A
-- guess: the lists of what a trainer teaches are not complete. nil -- none.
function Trainers.NearestFor(recipe, skill)
    local faction = Trainers.PlayerFaction() or "both"
    local rows = {}
    for _, row in ipairs(Trainers.List(recipe.profession, faction)) do
        local opensAt = OPEN_SKILLS[row.from] or 0
        local reaches = (recipe.skill or 0) < row.rank
        if row.kind == "trainer" and reaches and (skill or 0) >= opensAt then
            table.insert(rows, row)
        end
    end
    if #rows == 0 then return nil end
    return Trainers.Sort(rows, Trainers.PlayerPosition())[1]
end

-- The zone of a trainer in the game's language, nil -- the map is unknown.
function Trainers.ZoneName(map)
    local info = C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(map)
    return info and info.name or nil
end

-- The continent a map lies on, in the game's language (Kalimdor): its parents
-- walked up to the continent one; nil -- the game does not tell.
function Trainers.ContinentName(map)
    if continentOf[map] == nil then
        local continentType = (Enum and Enum.UIMapType and Enum.UIMapType.Continent) or CONTINENT_MAP_TYPE
        local name = false
        local info = C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(map)
        for _ = 1, MAX_MAP_DEPTH do
            if not info then break end
            if info.mapType == continentType then
                name = info.name or false
                break
            end
            info = info.parentMapID and info.parentMapID ~= 0 and C_Map.GetMapInfo(info.parentMapID) or nil
        end
        continentOf[map] = name
    end
    return continentOf[map] or nil
end

-- With TomTom: its waypoint at a trainer, with its arrow on the screen (the
-- "crazy arrow"); true -- set.
function Trainers.PutTomTomArrow(row)
    local tomTom = rawget(_G, "TomTom")
    if not (type(tomTom) == "table" and type(tomTom.AddWaypoint) == "function") then return false end
    local ok, waypoint = pcall(tomTom.AddWaypoint, tomTom, row.map, row.x / 100, row.y / 100, {
        title = row.name,
        persistent = false,
        minimap = true,
        world = true,
        crazy = true,
    })
    if not (ok and waypoint) then return false end
    -- the arrow points to this one, not to an older waypoint
    if type(tomTom.SetCrazyArrow) == "function" then
        pcall(tomTom.SetCrazyArrow, tomTom, waypoint, tomTom.profile and tomTom.profile.arrow
            and tomTom.profile.arrow.arrival or 15, row.name)
    end
    return true
end

-- The world map open on the trainer's zone (its pin is there); true -- opened.
function Trainers.OpenMap(row)
    local ok = pcall(function()
        if OpenWorldMap then
            OpenWorldMap(row.map)
        elseif WorldMapFrame then
            WorldMapFrame:Show()
            WorldMapFrame:SetMapID(row.map)
        else
            error("no world map")
        end
    end)
    return ok
end

-- A pin on the world map at a trainer (the game's own waypoint); true -- put.
function Trainers.PutPin(row)
    local canPin = C_Map and C_Map.SetUserWaypoint and UiMapPoint and UiMapPoint.CreateFromCoordinates
    if not canPin then return false end
    if C_Map.CanSetUserWaypointOnMap and not C_Map.CanSetUserWaypointOnMap(row.map) then
        return false
    end
    local ok = pcall(function()
        C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(row.map, row.x / 100, row.y / 100))
        if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then
            C_SuperTrack.SetSuperTrackedUserWaypoint(true)
        end
    end)
    return ok
end

-- The window of a trainer the character talks to (TRAINER_SHOW .. TRAINER_CLOSED,
-- events/items.lua): what it teaches -- for Learn in the Current step card.
local isWindowOpen = false

function Trainers.SetWindowOpen(isOpen)
    isWindowOpen = isOpen == true
end

function Trainers.IsWindowOpen()
    return isWindowOpen
end

local function ServiceItemID(index)
    if not GetTrainerServiceItemLink then return nil end
    local ok, link = pcall(GetTrainerServiceItemLink, index)
    return ok and type(link) == "string" and tonumber(link:match("item:(%d+)")) or nil
end

local SERVICE_TYPES = { available = true, unavailable = true, used = true, header = true }

-- The type of a service: the second value of GetTrainerServiceInfo on a client
-- like Forever's (name, type, icon, level), the third on an old one (name, rank, type).
local function ServiceType(second, third)
    if SERVICE_TYPES[second] then return second end
    if SERVICE_TYPES[third] then return third end
    return nil
end

local function ServiceAt(index)
    local ok, name, second, third = pcall(GetTrainerServiceInfo, index)
    if not ok or not name then return nil end
    local status = ServiceType(second, third)
    if status == "header" then return nil end
    local service = { index = index, name = name, status = status, item = ServiceItemID(index) }
    if GetTrainerServiceCost then
        local isOk, cost = pcall(GetTrainerServiceCost, index)
        service.cost = isOk and cost or nil
    end
    if GetTrainerServiceSkillReq then
        local isOk, skillName, skillLevel, hasReq = pcall(GetTrainerServiceSkillReq, index)
        if isOk then
            service.skillName, service.skillLevel, service.hasSkill = skillName, skillLevel, hasReq
        end
    end
    return service
end

-- The services of the open trainer; {} -- no trainer open or no such API on the client.
function Trainers.Services()
    if not (isWindowOpen and GetNumTrainerServices and GetTrainerServiceInfo) then return {} end
    local ok, count = pcall(GetNumTrainerServices)
    local services = {}
    for index = 1, (ok and tonumber(count) or 0) do
        local service = ServiceAt(index)
        if service then
            table.insert(services, service)
        end
    end
    return services
end

-- The service of the open trainer that teaches the recipe: by the name of its
-- spell, else by the item it makes; nil -- not this trainer's (or none open).
function Trainers.FindService(recipe)
    if not recipe then return nil end
    local services = Trainers.Services()
    local spellName = ns.GameData.SpellName(recipe.spellID) or recipe.name
    for _, service in ipairs(services) do
        if spellName and service.name == spellName then
            return service
        end
    end
    if recipe.item then
        for _, service in ipairs(services) do
            if service.item == recipe.item then
                return service
            end
        end
    end
    return nil
end

-- "available" with the money for it; else false and why: "used" | "skill" | "money" | "unavailable".
function Trainers.CanLearn(service)
    if service.status == "used" then return false, "used" end
    if service.status ~= "available" then
        return false, service.hasSkill == false and "skill" or "unavailable"
    end
    if service.cost and GetMoney and service.cost > GetMoney() then
        return false, "money"
    end
    return true
end

-- Learns the recipe from the open trainer (from a click); true -- asked the game.
function Trainers.Learn(recipe)
    local service = Trainers.FindService(recipe)
    if not (service and Trainers.CanLearn(service) and BuyTrainerService) then return false end
    BuyTrainerService(service.index)
    return true
end

-- For a test in the game (Config.DEBUG_TRAINER_WINDOW): what the client tells of the trainer.
function Trainers.DebugDump(recipe)
    local Print = ns.Utilities.Print
    Print(string.format("trainer: open %s, GetNumTrainerServices %s, GetTrainerServiceInfo %s, BuyTrainerService %s, ItemLink %s",
        tostring(isWindowOpen), type(GetNumTrainerServices), type(GetTrainerServiceInfo), type(BuyTrainerService),
        type(GetTrainerServiceItemLink)))
    local services = Trainers.Services()
    Print("trainer: services " .. #services)
    for i, service in ipairs(services) do
        if i > 12 then break end
        Print(string.format("  %d %s [%s] cost %s item %s skill %s %s %s", service.index, service.name, tostring(service.status),
            tostring(service.cost), tostring(service.item), tostring(service.skillName), tostring(service.skillLevel),
            tostring(service.hasSkill)))
    end
    if recipe then
        local service = Trainers.FindService(recipe)
        Print(string.format("trainer: current step %s (%s) -> %s", tostring(ns.GameData.SpellName(recipe.spellID)),
            tostring(recipe.spellID), service and (service.index .. " " .. tostring(service.status)) or "not found"))
    end
end
end)
