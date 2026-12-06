local handbook = WoWTools.modules.enemy_handbook
local pending, previousRecap
local retryDelays = { 0.3, 0.5, 1, 2 }

local function ReadKillingBlow()
    local ok, entries = pcall(C_DeathRecap.GetRecapEvents, nil)
    if not ok or not handbook.Readable(entries, "table") then return end
    -- Blizzard_DeathRecap marks the first entry as the cause of death.
    local entry = entries[1]
    if not handbook.Readable(entry, "table") then return end
    local stamp = handbook.Readable(entry.timestamp, "number") and entry.timestamp
    local source = handbook.Readable(entry.sourceGUID, "string") and entry.sourceGUID
        or handbook.Readable(entry.sourceName, "string") and entry.sourceName
    local spell = handbook.Readable(entry.spellId, "number") and entry.spellId
    local amount = handbook.Readable(entry.amount, "number") and entry.amount
    local key = table.concat({ tostring(stamp or ""), source or "", tostring(spell or ""), tostring(amount or "") }, "\31")
    return entry, key, stamp
end

local function IsRecorded(death)
    for _, record in ipairs(wowDetectorDB.enemyHandbook) do
        if record.victimGuid == death.victimGuid and record.sourceGuid == death.sourceGuid
            and math.abs(record.at - death.at) <= 5 then return true end
    end
end

local function Capture(death, recovery, attempt)
    if pending ~= death then return end

    local entry, key, stamp = ReadKillingBlow()
    local result = "no-recap"
    if entry and key == previousRecap then
        result = "previous-recap"
    elseif entry then
        -- Only recovery after a UI reload needs a trustworthy wall-clock timestamp.
        local at = stamp and math.floor(stamp > 1000000000000 and stamp / 1000 or stamp)
        if recovery and (not at or at > death.at + 2 or death.at - at > 15 * 60) then
            result = "recovery-time-unavailable"
        else
            local killer = handbook.IdentifyKiller(death, entry.sourceGUID, entry.sourceName)
            if killer then
                if recovery then death.at = at end
                if recovery and IsRecorded(killer) then
                    result = "already-recorded"
                else
                    handbook.Record(killer)
                    result = "recorded"
                end
            else
                result = "opposing-player-unconfirmed"
            end
        end
    end

    if result ~= "recorded" and result ~= "already-recorded" and retryDelays[attempt] then
        C_Timer.After(retryDelays[attempt], function() Capture(death, recovery, attempt + 1) end)
        return
    end
    if key then previousRecap = key end
    pending = nil
    wowDetectorDB.enemyHandbookLastCapture = { at = death.at, result = result }
end

local function BeginCapture(recovery)
    local death = handbook.GetDeathContext()
    pending = death
    if death then Capture(death, recovery, 1) end
end

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:SetScript("OnEvent", function(self, event, name, reloading)
    if event == "ADDON_LOADED" then
        if name ~= "wow_tools" then return end
        self:UnregisterEvent(event)
        self:RegisterEvent("PLAYER_DEAD")
        self:RegisterEvent("PLAYER_ENTERING_WORLD")
    elseif event == "PLAYER_DEAD" then
        BeginCapture(false)
    elseif not pending then
        if reloading and UnitIsDead("player") and not UnitIsGhost("player") then
            BeginCapture(true)
        else
            local _, key = ReadKillingBlow()
            previousRecap = key
        end
    end
end)
