local module = {}
WoWTools.modules.enemy_handbook = module

local records, refreshPage
local seen, nextPrune = {}, 0
local factionByRace = {
    Human = "Alliance", Dwarf = "Alliance", NightElf = "Alliance", Gnome = "Alliance", Draenei = "Alliance",
    Worgen = "Alliance", VoidElf = "Alliance", LightforgedDraenei = "Alliance", DarkIronDwarf = "Alliance",
    KulTiran = "Alliance", Mechagnome = "Alliance",
    Orc = "Horde", Scourge = "Horde", Tauren = "Horde", Troll = "Horde", BloodElf = "Horde", Goblin = "Horde",
    HighmountainTauren = "Horde", Nightborne = "Horde", ZandalariTroll = "Horde", MagharOrc = "Horde", Vulpera = "Horde",
}

local function Readable(value, expectedType)
    return (not issecretvalue or not issecretvalue(value)) and type(value) == expectedType
end
module.Readable = Readable

local function NonEmpty(value)
    return Readable(value, "string") and value ~= "" and value or nil
end

local function PlayerGUID(value)
    return NonEmpty(value) and value:match("^Player%-%d+%-%x+$") and value or nil
end

local function Level(unit)
    local value = UnitLevel(unit)
    return Readable(value, "number") and value > 0 and value or nil
end

local function FullName(name, realm)
    if name and realm then return name .. "-" .. realm end
    return name
end

local function ObserveUnit(unit, guid)
    guid = guid or PlayerGUID(UnitGUID(unit))
    if not guid then return end
    local faction = UnitFactionGroup(unit)
    if not NonEmpty(faction) or unit == "player" then return end
    local name, qualifier = UnitFullName(unit)
    name, qualifier = NonEmpty(name), NonEmpty(qualifier)
    if RegionalUniqueNamesEnabled and RegionalUniqueNamesEnabled() then
        name = name and qualifier and (name .. " " .. qualifier) or name
        qualifier = nil
    end
    local now = GetTime()
    if now >= nextPrune then
        nextPrune = now + 15
        for key, observation in pairs(seen) do
            if now - observation.at > 15 then seen[key] = nil end
        end
    end
    local observation = { name = name, realm = qualifier, faction = faction, level = Level(unit), at = now }
    seen[guid] = observation
    return observation
end

local function Enemy(guid, logName, ownFaction)
    local unit = UnitTokenFromGUID(guid)
    local live = NonEmpty(unit) and PlayerGUID(UnitGUID(unit)) == guid and ObserveUnit(unit, guid) or nil
    local recent = seen[guid]
    if recent and GetTime() - recent.at > 15 then recent = nil end

    local ok, _, _, _, race, _, name, realm = pcall(GetPlayerInfoByGUID, guid)
    if not ok then race, name, realm = nil, nil, nil end
    local observed = live or recent
    local faction = observed and observed.faction or factionByRace[NonEmpty(race)]
    if (faction ~= "Alliance" and faction ~= "Horde") or faction == ownFaction then return end

    logName = NonEmpty(logName)
    local logRealm = logName and logName:match("%-(.+)$")
    local identity = FullName(observed and observed.name or NonEmpty(name),
        observed and observed.realm or NonEmpty(realm) or logRealm or NonEmpty(GetNormalizedRealmName()))
    return identity or logName or guid, observed and observed.level
end

function module.GetDeathContext()
    if not records then return end
    local _, instance = IsInInstance()
    if instance == "pvp" or instance == "arena" then return end
    local guid = PlayerGUID(UnitGUID("player"))
    local faction = UnitFactionGroup("player")
    if not guid or not NonEmpty(faction) or (faction ~= "Alliance" and faction ~= "Horde") then return end
    local name, realm = WoWTools.modules.character_info.PlayerIdentity()
    local zone, subZone = NonEmpty(GetZoneText()), NonEmpty(GetSubZoneText())
    local location = zone and subZone and zone ~= subZone and (zone .. " / " .. subZone) or zone or subZone
    return {
        at = GetServerTime(), faction = faction, victimGuid = guid,
        victim = FullName(name, realm) or guid, victimLevel = Level("player"), location = location,
    }
end

function module.IdentifyKiller(death, sourceGuid, sourceName, flags)
    local guid = PlayerGUID(sourceGuid)
    if not guid or guid == death.victimGuid or not Readable(flags, "number")
        or bit.band(flags, 0x440) ~= 0x440 then return end -- Player and hostile reaction
    local name, level = Enemy(guid, sourceName, death.faction)
    if not name then return end
    death.sourceGuid, death.source, death.sourceLevel = guid, name, level
    return death
end

function module.Record(death)
    death.faction = nil
    records[#records + 1] = death
    if refreshPage then refreshPage() end
end

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:SetScript("OnEvent", function(self, event, unit)
    if event == "ADDON_LOADED" then
        if unit ~= "wow_tools" then return end
        if type(wowDetectorDB) ~= "table" then wowDetectorDB = {} end
        if type(wowDetectorDB.enemyHandbook) ~= "table" then wowDetectorDB.enemyHandbook = {} end
        records = wowDetectorDB.enemyHandbook
        self:UnregisterEvent(event)
        self:RegisterEvent("PLAYER_ENTERING_WORLD")
        self:RegisterEvent("NAME_PLATE_UNIT_ADDED")
        self:RegisterEvent("PLAYER_TARGET_CHANGED")
        self:RegisterEvent("UPDATE_MOUSEOVER_UNIT")
    elseif event == "PLAYER_ENTERING_WORLD" then
        seen = {}
    else
        ObserveUnit(unit or (event == "PLAYER_TARGET_CHANGED" and "target" or "mouseover"))
    end
end)

function module.BuildSettings(parent)
    local page = CreateFrame("Frame", nil, parent)
    page:SetAllPoints(parent)

    local hint = page:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    hint:SetPoint("TOPLEFT", 16, -16)
    hint:SetText("自动记录战场和竞技场以外，敌对阵营玩家对本子账号角色的击杀。")

    local previous = CreateFrame("Button", nil, page, "UIPanelButtonTemplate")
    previous:SetSize(64, 24)
    previous:SetPoint("BOTTOMLEFT", 16, 16)
    previous:SetText("上一页")
    local nextPage = CreateFrame("Button", nil, page, "UIPanelButtonTemplate")
    nextPage:SetSize(64, 24)
    nextPage:SetPoint("LEFT", previous, "RIGHT", 6, 0)
    nextPage:SetText("下一页")
    local counter = page:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    counter:SetPoint("LEFT", nextPage, "RIGHT", 12, 0)
    local empty = page:CreateFontString(nil, "ARTWORK", "GameFontDisable")
    empty:SetPoint("TOPLEFT", 16, -81)
    empty:SetText("暂无击杀记录")

    local function MakeRow(y, font, labels)
        local row = CreateFrame("Frame", nil, page)
        row:SetPoint("TOPLEFT", 16, y)
        row:SetPoint("TOPRIGHT", -16, y)
        row:SetHeight(28)
        for index = 1, 4 do
            local label = row:CreateFontString(nil, "ARTWORK", font)
            label:SetJustifyH("LEFT")
            label:SetWordWrap(false)
            if index == 1 then label:SetPoint("LEFT") else label:SetPoint("LEFT", row[index - 1], "RIGHT", 8, 0) end
            if labels then label:SetText(labels[index]) end
            row[index] = label
        end
        return row
    end

    local heading = MakeRow(-40, "GameFontNormal", { "时间", "击杀者 / 等级", "被击杀角色 / 等级", "地点" })
    local function Character(name, level)
        return name .. (level and ("（" .. level .. "级）") or "（等级未知）")
    end
    local rows = {}
    for index = 1, 12 do
        local row = MakeRow(-68 - (index - 1) * 28, "GameFontHighlight")
        row:EnableMouse(true)
        row:SetScript("OnEnter", function(self)
            local record = self.record
            if not record then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine(date("%Y-%m-%d %H:%M:%S", record.at))
            GameTooltip:AddDoubleLine(Character(record.source, record.sourceLevel), record.sourceGuid)
            GameTooltip:AddDoubleLine(Character(record.victim, record.victimLevel), record.victimGuid)
            if record.location then GameTooltip:AddLine(record.location) end
            GameTooltip:Show()
        end)
        row:SetScript("OnLeave", function() GameTooltip:Hide() end)
        rows[index] = row
    end

    local function LayoutRow(row, width)
        row[1]:SetWidth(width * 0.22)
        row[2]:SetWidth(width * 0.25)
        row[3]:SetWidth(width * 0.25)
        row[4]:SetWidth(width * 0.28)
    end

    local pageNumber, pageCount = 1, 1
    local function Refresh()
        local width = math.max(4, page:GetWidth() - 56)
        local pageSize = math.min(#rows, math.max(1, math.floor((page:GetHeight() - 116) / 28)))
        local count = records and #records or 0
        pageCount = math.max(1, math.ceil(count / pageSize))
        pageNumber = math.min(pageNumber, pageCount)
        LayoutRow(heading, width)
        for index, row in ipairs(rows) do
            local record = index <= pageSize and records and records[count - (pageNumber - 1) * pageSize - index + 1]
            row.record = record
            if record then
                LayoutRow(row, width)
                row[1]:SetText(date("%Y-%m-%d %H:%M:%S", record.at))
                row[2]:SetText(Character(record.source, record.sourceLevel))
                row[3]:SetText(Character(record.victim, record.victimLevel))
                row[4]:SetText(record.location or "地点未知")
                row:Show()
            else
                row:Hide()
            end
        end
        empty:SetShown(count == 0)
        previous:SetEnabled(pageNumber > 1)
        nextPage:SetEnabled(pageNumber < pageCount)
        counter:SetFormattedText("%d / %d 页　共 %d 条", pageNumber, pageCount, count)
    end

    refreshPage = function()
        if page:IsVisible() then Refresh() end
    end
    previous:SetScript("OnClick", function()
        pageNumber = math.max(1, pageNumber - 1)
        Refresh()
    end)
    nextPage:SetScript("OnClick", function()
        pageNumber = math.min(pageCount, pageNumber + 1)
        Refresh()
    end)
    page:SetScript("OnShow", Refresh)
    page:SetScript("OnSizeChanged", Refresh)
    Refresh()
    return page
end
