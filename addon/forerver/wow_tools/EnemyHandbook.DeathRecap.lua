local handbook = WoWTools.modules.enemy_handbook
local pending, previousRecap, history
local queued, rescanAfterCombat, QueueHistoryScan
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
    local last = entries[#entries]
    local lastStamp = handbook.Readable(last, "table") and handbook.Readable(last.timestamp, "number") and last.timestamp
    local original = table.concat({ tostring(stamp or ""), source or "", tostring(spell or ""), tostring(amount or "") }, "\31")
    local key = table.concat({ original, tostring(lastStamp or ""), tostring(#entries) }, "\31")
    return entries, key, stamp, original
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
    if rescanAfterCombat then
        rescanAfterCombat = nil
        QueueHistoryScan()
    end
end

local function FindContext(victimGuid, key, original, at)
    local closest, distance
    for index = #history, 1, -1 do
        local death = history[index]
        if death.victimGuid == victimGuid then
            if death.recapKey == key or death.recapKey == original then return death end
            if at and not death.recapKey then
                local gap = math.abs(death.at - at)
                if gap <= 2 and (not distance or gap < distance) then closest, distance = death, gap end
            end
        end
    end
    return closest
end

local function ImportRecap(scan, id, corpse)
    local entries, key, stamp, original = ReadRecap(id)
    if not entries then return end
    if scan.read[key] then return key end
    scan.read[key] = true
    scan.recaps = scan.recaps + 1
    local victimGuid = scan.player.victimGuid
    local at = handbook.HistoricalTime(stamp, scan.now)
    local death = FindContext(victimGuid, key, original, at) or handbook.HistoricalContext(victimGuid, at, key)
    if not death and corpse and at then corpse.at, death = at, corpse end
    if death then
        death.recapKey = key
        local actors, incomplete = Participants(death, entries)
        for _, actor in ipairs(actors) do actor.sourceLevel = nil end
        scan.written = scan.written + handbook.RecordDeath(death, actors, true)
        handbook.RemoveReview(death)
        if not incomplete then RemoveContext(death) end
    elseif at then
        local candidate = { at = at, victimGuid = victimGuid, victim = scan.player.victim,
            faction = scan.player.faction, recapKey = key }
        local actors = Participants(candidate, entries)
        for _, actor in ipairs(actors) do actor.sourceLevel = nil end
        handbook.QueueReview(candidate, actors)
    end
    return key
end

local function ScanSessions(scan)
    local meter, deathType = C_DamageMeter, Enum and Enum.DamageMeterType and Enum.DamageMeterType.Deaths
    if not (meter and deathType) then return end
    local function ReadSources(ok, detail)
        if not ok or not handbook.Readable(detail, "table") or not handbook.Readable(detail.combatSources, "table") then return end
        for _, source in ipairs(detail.combatSources) do
            if handbook.Readable(source, "table") and source.isLocalPlayer == true then
                local id, guid = source.deathRecapID, handbook.PlayerGUID(source.sourceGUID)
                if handbook.Readable(id, "number") and id > 0 and not scan.ids[id] and (not guid or guid == scan.player.victimGuid) then
                    scan.ids[id] = true
                    ImportRecap(scan, id)
                end
            end
        end
    end

    local sessionTypes = Enum.DamageMeterSessionType
    if sessionTypes and meter.GetCombatSessionFromType then
        for _, kind in ipairs({ "Current", "Expired", "Overall" }) do
            local value = sessionTypes[kind]
            if value then ReadSources(pcall(meter.GetCombatSessionFromType, value, deathType)) end
        end
    end
    local ok, sessions = pcall(meter.GetAvailableCombatSessions)
    if ok and handbook.Readable(sessions, "table") then
        for _, session in ipairs(sessions) do
            if handbook.Readable(session, "table") and handbook.Readable(session.sessionID, "number") then
                ReadSources(pcall(meter.GetCombatSessionFromID, session.sessionID, deathType))
            end
        end
    end
end

local function ImportHistory(reloading)
    if pending or (InCombatLockdown and InCombatLockdown()) then
        rescanAfterCombat = true
        return
    end
    local player = handbook.GetDeathContext()
    if not player then return end
    local scan = { player = player, now = GetServerTime(), ids = {}, read = {}, recaps = 0, written = 0 }
    local corpse = reloading and UnitIsDead("player") and not UnitIsGhost("player") and player or nil
    local latest = ImportRecap(scan, nil, corpse)
    if latest then previousRecap = latest end
    ScanSessions(scan)
    handbook.UpdateHistoryStatus(scan.now, scan.recaps, scan.written)
end
handbook.ScanHistory = function() ImportHistory(true) end

QueueHistoryScan = function()
    if queued then return end
    queued = true
    C_Timer.After(0.5, function()
        queued = nil
        ImportHistory()
    end)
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
        self:RegisterEvent("PLAYER_REGEN_ENABLED")
        self:RegisterEvent("DAMAGE_METER_COMBAT_SESSION_UPDATED")
    elseif event == "PLAYER_DEAD" then
        local death = handbook.GetDeathContext()
        pending = death
        if death then
            history[#history + 1] = death
            Capture(death, 1)
        end
    elseif event == "PLAYER_REGEN_ENABLED" then
        if rescanAfterCombat then
            rescanAfterCombat = nil
            QueueHistoryScan()
        end
    elseif event == "DAMAGE_METER_COMBAT_SESSION_UPDATED" then
        if Enum.DamageMeterType and name == Enum.DamageMeterType.Deaths then QueueHistoryScan() end
    elseif not pending then
        if name or reloading then
            ImportHistory(reloading)
            QueueHistoryScan()
        else
            local _, key = ReadRecap()
            previousRecap = key
        end
    end
end)
