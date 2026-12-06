local handbook = WoWTools.modules.enemy_handbook
local pending, pendingAt, confirmedAt, recorded

local function SaveConfirmed()
    if recorded or not (pending and confirmedAt) or math.abs(confirmedAt - pendingAt) > 2 then return end
    recorded = true
    handbook.Record(pending)
    pending = nil
end

local function ConfirmDeath()
    confirmedAt = confirmedAt or GetTime()
    SaveConfirmed()
end

local spellDamage = {
    SPELL_DAMAGE = true, SPELL_PERIODIC_DAMAGE = true, RANGE_DAMAGE = true,
    DAMAGE_SHIELD = true, DAMAGE_SPLIT = true,
}

local function ReadCombatEvent(_, event, _, sourceGuid, sourceName, sourceFlags, _, victimGuid, _, _, _, ...)
    if recorded or not handbook.Readable(event, "string") or not handbook.Readable(victimGuid, "string") then return end
    if event == "UNIT_DIED" then
        if victimGuid == UnitGUID("player") then ConfirmDeath() end
        return
    end

    if event ~= "PARTY_KILL" and event ~= "SPELL_INSTAKILL" then
        local overkill
        if spellDamage[event] then overkill = select(5, ...)
        elseif event == "SWING_DAMAGE" then overkill = select(2, ...)
        elseif event == "ENVIRONMENTAL_DAMAGE" then overkill = select(3, ...) end
        if not handbook.Readable(overkill, "number") or overkill < 0 then return end
    end
    if victimGuid ~= UnitGUID("player") then return end

    local death = handbook.GetDeathContext()
    pending = death and handbook.IdentifyKiller(death, sourceGuid, sourceName, sourceFlags)
    pendingAt = GetTime()
    SaveConfirmed()
end

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:SetScript("OnEvent", function(self, event, name)
    if event == "ADDON_LOADED" then
        if name ~= "wow_tools" then return end
        self:UnregisterEvent(event)
        self:RegisterEvent("COMBAT_LOG_EVENT_UNFILTERED")
        self:RegisterEvent("PLAYER_DEAD")
        self:RegisterEvent("PLAYER_ALIVE")
        self:RegisterEvent("PLAYER_UNGHOST")
        self:RegisterEvent("PLAYER_ENTERING_WORLD")
    elseif event == "COMBAT_LOG_EVENT_UNFILTERED" then
        ReadCombatEvent(C_CombatLog.GetCurrentEventInfo())
    elseif event == "PLAYER_DEAD" then
        ConfirmDeath()
    else
        pending, pendingAt, confirmedAt, recorded = nil, nil, nil, nil
    end
end)
