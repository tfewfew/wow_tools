local handbook = WoWTools.modules.enemy_handbook
local deathSerial, consumedStamp = 0

local function ReadLatestDeath(death)
    local ok, entries = pcall(C_DeathRecap.GetRecapEvents)
    if not ok or not handbook.Readable(entries, "table") then return end
    for _, entry in ipairs(entries) do
        if handbook.Readable(entry, "table") then
            local stamp, overkill, event = entry.timestamp, entry.overkill, entry.event
            local lethal = (handbook.Readable(overkill, "number") and overkill >= 0)
                or (handbook.Readable(event, "string") and event == "SPELL_INSTAKILL")
            if lethal and handbook.Readable(stamp, "number") and math.abs(stamp - death.at) <= 2
                and (not consumedStamp or stamp > consumedStamp) then
                consumedStamp = stamp
                local killer = handbook.IdentifyKiller(death, entry.sourceGUID, entry.sourceName, entry.sourceFlags)
                if killer then handbook.Record(killer) end
                return true
            end
        end
    end
end

local function ImportDeath(death, serial, attempt)
    if serial ~= deathSerial or ReadLatestDeath(death) then return end
    -- The native recap can arrive a frame or more after PLAYER_DEAD.
    if attempt < 4 then
        C_Timer.After(0.5, function() ImportDeath(death, serial, attempt + 1) end)
    end
end

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:SetScript("OnEvent", function(self, event, name)
    if event == "ADDON_LOADED" then
        if name ~= "wow_tools" then return end
        self:UnregisterEvent(event)
        self:RegisterEvent("PLAYER_DEAD")
        self:RegisterEvent("PLAYER_ENTERING_WORLD")
    else
        deathSerial = deathSerial + 1
        if event == "PLAYER_DEAD" then
            local death = handbook.GetDeathContext()
            if death then ImportDeath(death, deathSerial, 1) end
        end
    end
end)
