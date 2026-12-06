local handbook = WoWTools.modules.enemy_handbook
local encounter, deathHandled

local function DamageEvent(event, ...)
    if event == "PARTY_KILL" or event == "SPELL_INSTAKILL" then return true, true end
    local offset = handbook.damageOffsets[event]
    if not offset then return end
    local amount, overkill = select(offset, ...)
    if not handbook.Readable(amount, "number") or amount <= 0 then return end
    return true, handbook.Readable(overkill, "number") and overkill >= 0
end

local function IsHostilePlayer(guid, flags)
    return handbook.PlayerGUID(guid) and handbook.Readable(flags, "number") and bit.band(flags, 0x440) == 0x440
end

local function AddAttacker(fight, context, guid, name)
    if fight.byGuid[guid] then return end
    local attacker = { guid = guid, name = handbook.Readable(name, "string") and name or nil }
    attacker.observed = handbook.IdentifyParticipant(context, guid, attacker.name)
    fight.byGuid[guid] = true
    fight.attackers[#fight.attackers + 1] = attacker
end

local function SaveFight(fight, death, recovery)
    local players = {}
    for _, attacker in ipairs(fight.attackers) do
        local observed = attacker.observed
        local player = handbook.IdentifyParticipant(death, attacker.guid, attacker.name) or observed
        if player then
            if recovery then
                player.sourceLevel = nil
            elseif observed then
                player.sourceLevel = player.sourceLevel or observed.sourceLevel
            end
            player.killingBlow = attacker.guid == fight.finalGuid
            players[#players + 1] = player
        end
    end
    if fight.review then
        handbook.QueueReview(death, players)
        return 0
    end
    handbook.RemoveReview(death)
    return handbook.RecordDeath(death, players, recovery)
end

local function FinishDeath(fight)
    if encounter ~= fight then return end
    encounter, deathHandled = nil, true
    SaveFight(fight, fight.death, false)
end

local function ConfirmDeath()
    if deathHandled or (encounter and encounter.death) then return end
    local death = handbook.GetDeathContext()
    if not death then
        encounter, deathHandled = nil, true
        return
    end
    local fight = encounter or { attackers = {}, byGuid = {} }
    encounter, fight.death = fight, death
    C_Timer.After(0, function() FinishDeath(fight) end)
end

local function ReadCombatEvent(_, event, _, sourceGuid, sourceName, flags, _, victimGuid, _, _, _, ...)
    if deathHandled or not handbook.Readable(event, "string") or not handbook.Readable(victimGuid, "string") then return end
    local damage, lethal = DamageEvent(event, ...)
    if not damage or victimGuid ~= UnitGUID("player") then return end
    if encounter and encounter.ended and not encounter.death and not UnitIsDeadOrGhost("player") then
        local health = UnitHealth("player")
        if handbook.Readable(health, "number") and health > 0 then encounter = nil end
    end
    local hostile = IsHostilePlayer(sourceGuid, flags)
    if not hostile and not (encounter and lethal) then return end

    encounter = encounter or { attackers = {}, byGuid = {} }
    if hostile then
        local faction = UnitFactionGroup("player")
        if handbook.Readable(faction, "string") then
            AddAttacker(encounter, { victimGuid = victimGuid, faction = faction }, sourceGuid, sourceName)
        end
    end
    if lethal then encounter.finalGuid = hostile and sourceGuid or nil end
end

local function EndCombat()
    local fight = encounter
    if not fight or fight.death then return end
    fight.ended = true
    C_Timer.After(0, function()
        if encounter == fight and fight.ended and not fight.death and not UnitIsDeadOrGhost("player") then
            encounter = nil
        end
    end)
end

local function ReadHistoryEntry(history, stamp, event, _, guid, name, flags, _, victimGuid, _, _, _, ...)
    if not handbook.Readable(victimGuid, "string") or victimGuid ~= history.victimGuid
        or not handbook.Readable(event, "string") then return end
    local at = handbook.HistoricalTime(stamp, history.now)
    if event == "UNIT_DIED" then
        local key = at and "combat:" .. tostring(stamp)
        local death = handbook.HistoricalContext(victimGuid, at, key)
        if not death and at and history.corpse then
            death = history.corpse
            death.at = at
        end
        history.corpse, history.fight = nil, nil
        local needsReview = not death
        if not death and at and history.player then
            death = { at = at, victimGuid = victimGuid, victim = history.player.victim, faction = history.player.faction }
        end
        if death then
            death.recapKey = key
            local fight = { death = death, attackers = {}, byGuid = {}, previousHit = at, review = needsReview }
            history.fights[#history.fights + 1] = fight
            history.fight = fight
        end
        return
    end

    local fight = history.fight
    if not fight or not at then return end
    local damage, lethal = DamageEvent(event, ...)
    if not damage then return end
    -- Buffered entries lack combat-start events. Stop at a break in the damage sequence.
    if fight.previousHit - at > 6 then
        history.fight = nil
        return
    end
    fight.previousHit = at
    if IsHostilePlayer(guid, flags) then
        AddAttacker(fight, fight.death, guid, name)
        if lethal and not fight.fatalSeen then fight.finalGuid = guid end
    end
    if lethal then fight.fatalSeen = true end
end

local function ImportHistory(reloading, attempt)
    local victimGuid = handbook.PlayerGUID(UnitGUID("player"))
    if not victimGuid then return end
    if CombatLogUpdateFrame and CombatLogUpdateFrame.refiltering then
        if (attempt or 0) < 2 then C_Timer.After(0.5, function() ImportHistory(reloading, (attempt or 0) + 1) end) end
        return
    end
    local player = handbook.GetDeathContext()
    local corpse = reloading and UnitIsDead("player") and not UnitIsGhost("player") and player or nil
    local history = { victimGuid = victimGuid, player = player, corpse = corpse, now = GetServerTime(), fights = {} }
    local ok = pcall(function()
        if C_CombatLog.IsCombatLogRestricted and C_CombatLog.IsCombatLogRestricted() then return end
        local count = C_CombatLog.GetEntryCount(true)
        local valid = C_CombatLog.SeekToNewestEntry(true)
        for _ = 1, count do
            if not valid then break end
            ReadHistoryEntry(history, C_CombatLog.GetCurrentEntryInfo())
            valid = C_CombatLog.SeekToPreviousEntry(true)
        end
        C_CombatLog.SeekToNewestEntry(true)
    end)
    if ok then
        local written = 0
        for _, fight in ipairs(history.fights) do written = written + SaveFight(fight, fight.death, true) end
        handbook.UpdateHistoryStatus(history.now, #history.fights, written)
    end
end
handbook.ScanHistory = function() ImportHistory(true) end

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:SetScript("OnEvent", function(self, event, name, reloading)
    if event == "ADDON_LOADED" then
        if name ~= "wow_tools" then return end
        self:UnregisterEvent(event)
        self:RegisterEvent("COMBAT_LOG_EVENT_UNFILTERED")
        self:RegisterEvent("PLAYER_DEAD")
        self:RegisterEvent("PLAYER_ALIVE")
        self:RegisterEvent("PLAYER_UNGHOST")
        self:RegisterEvent("PLAYER_ENTERING_WORLD")
        self:RegisterEvent("PLAYER_REGEN_ENABLED")
        self:RegisterEvent("PLAYER_REGEN_DISABLED")
        self:RegisterEvent("PLAYER_LOGOUT")
    elseif event == "COMBAT_LOG_EVENT_UNFILTERED" then
        ReadCombatEvent(C_CombatLog.GetCurrentEventInfo())
    elseif event == "PLAYER_DEAD" then
        ConfirmDeath()
    elseif event == "PLAYER_REGEN_ENABLED" then
        EndCombat()
    elseif event == "PLAYER_REGEN_DISABLED" then
        if encounter and encounter.ended and not encounter.death then encounter = nil end
    else
        if encounter and encounter.death then FinishDeath(encounter) end
        if event == "PLAYER_LOGOUT" then
            wowDetectorDB.enemyHandbookActiveFight = encounter and not encounter.ended and UnitAffectingCombat("player")
                and { victimGuid = UnitGUID("player"), fight = encounter } or nil
        elseif event == "PLAYER_ENTERING_WORLD" then
            local saved = wowDetectorDB.enemyHandbookActiveFight
            wowDetectorDB.enemyHandbookActiveFight = nil
            encounter, deathHandled = nil, nil
            if reloading and saved and saved.victimGuid == UnitGUID("player") and UnitAffectingCombat("player") then
                encounter = saved.fight
            end
            if name or reloading then ImportHistory(reloading) end
        else
            encounter, deathHandled = nil, nil
        end
    end
end)
