local handbook = WoWTools.modules.enemy_handbook
local pending, previousRecap, history
local retryDelays = { 0.3, 0.5, 1, 2 }

local function ReadRecap(id)
    local ok, entries = pcall(C_DeathRecap.GetRecapEvents, id)
    if not ok or not handbook.Readable(entries, "table") then return end
    -- The first entry identifies the killing blow even when its source is not a player.
    local entry = entries[1]
    if not handbook.Readable(entry, "table") then return end
    local stamp = handbook.Readable(entry.timestamp, "number") and entry.timestamp
    local source = handbook.Readable(entry.sourceGUID, "string") and entry.sourceGUID
        or handbook.Readable(entry.sourceName, "string") and entry.sourceName
    local spell = handbook.Readable(entry.spellId, "number") and entry.spellId
    local amount = handbook.Readable(entry.amount, "number") and entry.amount
    local key = table.concat({ tostring(stamp or ""), source or "", tostring(spell or ""), tostring(amount or "") }, "\31")
    return entries, key, stamp
end

local function Participants(death, entries)
    local actors, seen, incomplete = {}, {}, false
    for index, entry in ipairs(entries) do
        if handbook.Readable(entry, "table") then
            local guid = handbook.PlayerGUID(entry.sourceGUID)
            local event = handbook.Readable(entry.event, "string") and entry.event
            local damage = index == 1 or handbook.damageOffsets[event] or event == "SPELL_INSTAKILL"
            if damage and guid and not seen[guid] then
                seen[guid] = true
                local actor = handbook.IdentifyParticipant(death, guid, entry.sourceName)
                if actor then
                    actor.killingBlow = index == 1
                    actors[#actors + 1] = actor
                else
                    incomplete = true
                end
            elseif damage and event ~= "ENVIRONMENTAL_DAMAGE" and not handbook.Readable(entry.sourceGUID, "string") then
                incomplete = true
            end
        else
            incomplete = true
        end
    end
    return actors, incomplete
end

local function RemoveContext(death)
    for index, context in ipairs(history) do
        if context == death then
            table.remove(history, index)
            return
        end
    end
end

local function Capture(death, attempt)
    if pending ~= death then return end
    local entries, key = ReadRecap()
    local result, actors = "no-recap"
    if entries and key == previousRecap then
        result = "previous-recap"
    elseif entries then
        death.recapKey = key
        local incomplete
        actors, incomplete = Participants(death, entries)
        if not incomplete then
            result = #actors > 0 and "recorded" or "no-opposing-player"
        else
            result = #actors > 0 and "partial" or "opposing-player-unconfirmed"
        end
    end

    if result ~= "recorded" and result ~= "no-opposing-player" and retryDelays[attempt] then
        C_Timer.After(retryDelays[attempt], function() Capture(death, attempt + 1) end)
        return
    end
    local count = actors and handbook.RecordDeath(death, actors, false) or 0
    if result == "recorded" or result == "no-opposing-player" then RemoveContext(death) end
    if key then previousRecap = key end
    pending = nil
    wowDetectorDB.enemyHandbookLastCapture = { at = death.at, result = result, participants = count }
end

local function FindContext(victimGuid, key, at)
    for index = #history, 1, -1 do
        local death = history[index]
        if death.victimGuid == victimGuid and ((key and death.recapKey == key)
            or (at and math.abs(death.at - at) <= 5)) then return death end
    end
end

local function ImportRecap(id, victimGuid, now, corpse)
    local entries, key, stamp = ReadRecap(id)
    if not entries then return end
    local at = handbook.HistoricalTime(stamp, now)
    local death = FindContext(victimGuid, key, at) or handbook.HistoricalContext(victimGuid, at)
    if not death and corpse and at then
        corpse.at, death = at, corpse
    end
    if death then
        local actors, incomplete = Participants(death, entries)
        for _, actor in ipairs(actors) do actor.sourceLevel = nil end
        handbook.RecordDeath(death, actors, true)
        if not incomplete then RemoveContext(death) end
    end
    return key
end

local function ImportHistory(reloading)
    local victimGuid = handbook.PlayerGUID(UnitGUID("player"))
    if not victimGuid then return end
    local now = GetServerTime()
    local corpse = reloading and UnitIsDead("player") and not UnitIsGhost("player") and handbook.GetDeathContext() or nil
    previousRecap = ImportRecap(nil, victimGuid, now, corpse)
    local meter, deaths = C_DamageMeter, Enum and Enum.DamageMeterType and Enum.DamageMeterType.Deaths
    if not (meter and deaths) then return end
    local ok, sessions = pcall(meter.GetAvailableCombatSessions)
    if not ok or not handbook.Readable(sessions, "table") then return end
    local visited = {}
    for _, session in ipairs(sessions) do
        if handbook.Readable(session, "table") and handbook.Readable(session.sessionID, "number") then
            local got, detail = pcall(meter.GetCombatSessionFromID, session.sessionID, deaths)
            if got and handbook.Readable(detail, "table") and handbook.Readable(detail.combatSources, "table") then
                for _, source in ipairs(detail.combatSources) do
                    if handbook.Readable(source, "table") and source.isLocalPlayer == true
                        and handbook.Readable(source.deathRecapID, "number") and source.deathRecapID > 0
                        and not visited[source.deathRecapID] then
                        local guid = handbook.PlayerGUID(source.sourceGUID)
                        if not guid or guid == victimGuid then
                            visited[source.deathRecapID] = true
                            ImportRecap(source.deathRecapID, victimGuid, now)
                        end
                    end
                end
            end
        end
    end
end

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:SetScript("OnEvent", function(self, event, name, reloading)
    if event == "ADDON_LOADED" then
        if name ~= "wow_tools" then return end
        self:UnregisterEvent(event)
        if type(wowDetectorDB.enemyHandbookPendingRecaps) ~= "table" then wowDetectorDB.enemyHandbookPendingRecaps = {} end
        history = wowDetectorDB.enemyHandbookPendingRecaps
        self:RegisterEvent("PLAYER_DEAD")
        self:RegisterEvent("PLAYER_ENTERING_WORLD")
    elseif event == "PLAYER_DEAD" then
        local death = handbook.GetDeathContext()
        pending = death
        if death then
            history[#history + 1] = death
            Capture(death, 1)
        end
    elseif not pending then
        if name or reloading then
            ImportHistory(reloading)
        else
            local _, key = ReadRecap()
            previousRecap = key
        end
    end
end)
