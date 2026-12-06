local module = {}
WoWTools.modules.enemy_handbook = module
local style = WoWTools.modules.character_info.panelStyle

local records, review, refreshPage
local enemies = {}
local enemyTooltipLabel = "仇人手册 · 仇人"
-- First deployment of the legacy handbook, before the recording start was saved.
local firstRelease = 1796543800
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
module.PlayerGUID = PlayerGUID

local function TooltipUnitGUID(tooltip)
    local _, unit = tooltip:GetUnit()
    if NonEmpty(unit) then return UnitGUID(unit) end
end

local function AddEnemyTooltipLine(tooltip, guid)
    if not enemies[PlayerGUID(guid)] then return end
    for index = 1, tooltip:NumLines() do
        local line = tooltip:GetLeftLine(index)
        local text = line and line:GetText()
        if Readable(text, "string") and text == enemyTooltipLabel then return end
    end
    tooltip:AddLine(enemyTooltipLabel, 1, 0.38, 0.3)
end

TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, function(tooltip, data)
    if tooltip ~= GameTooltip or tooltip:IsForbidden() or not Readable(data, "table") then return end
    local primary = tooltip:GetPrimaryTooltipData()
    if not Readable(primary, "table") or data ~= primary then return end
    local guid = data.guid
    if issecretvalue and issecretvalue(guid) then return end
    AddEnemyTooltipLine(tooltip, NonEmpty(guid) or TooltipUnitGUID(tooltip))
end)

module.damageOffsets = {
    SWING_DAMAGE = 1, ENVIRONMENTAL_DAMAGE = 2, SPELL_DAMAGE = 4,
    SPELL_PERIODIC_DAMAGE = 4, RANGE_DAMAGE = 4, DAMAGE_SHIELD = 4, DAMAGE_SPLIT = 4,
}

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
    local race = UnitRace(unit)
    local class, classFile = UnitClass(unit)
    local observation = {
        name = name, realm = qualifier, faction = faction, level = Level(unit), at = now,
        race = NonEmpty(race), class = NonEmpty(class), classFile = NonEmpty(classFile),
    }
    seen[guid] = observation
    return observation
end

local function Enemy(guid, logName, ownFaction)
    local unit = UnitTokenFromGUID(guid)
    local live = NonEmpty(unit) and PlayerGUID(UnitGUID(unit)) == guid and ObserveUnit(unit, guid) or nil
    local recent = seen[guid]
    if recent and GetTime() - recent.at > 15 then recent = nil end

    local ok, class, classFile, race, raceFile, _, name, realm = pcall(GetPlayerInfoByGUID, guid)
    if not ok then class = nil end
    local observed = live or recent
    local faction = observed and observed.faction or factionByRace[NonEmpty(raceFile)]
    if (faction ~= "Alliance" and faction ~= "Horde") or faction == ownFaction then return end

    logName = NonEmpty(logName)
    local logRealm = logName and logName:match("%-(.+)$")
    local identity = FullName(observed and observed.name or NonEmpty(name),
        observed and observed.realm or NonEmpty(realm) or logRealm or NonEmpty(GetNormalizedRealmName()))
    return identity or logName or guid, observed and observed.level, observed and observed.race or NonEmpty(race),
        observed and observed.class or NonEmpty(class), observed and observed.classFile or NonEmpty(classFile)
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

function module.IdentifyParticipant(death, sourceGuid, sourceName)
    local guid = PlayerGUID(sourceGuid)
    if not guid or guid == death.victimGuid then return end
    local name, level, race, class, classFile = Enemy(guid, sourceName, death.faction)
    if not name then return end
    return {
        sourceGuid = guid, source = name, sourceLevel = level,
        sourceRace = race, sourceClass = class, sourceClassFile = classFile,
    }
end

function module.RecordDeath(death, participants, recovery)
    local seen = {}
    if recovery then
        for _, record in ipairs(records) do
            local sameDeath = record.recapKey and death.recapKey and record.recapKey == death.recapKey
                or (not record.recapKey or not death.recapKey) and record.at == death.at
            if sameDeath and record.victimGuid == death.victimGuid and record.sourceGuid then
                seen[record.sourceGuid] = true
                record.recapKey = record.recapKey or death.recapKey
            end
        end
    end
    local count = 0
    for _, participant in ipairs(participants) do
        local guid = participant.sourceGuid
        if not seen[guid] then
            seen[guid] = true
            participant.at, participant.location = death.at, death.location
            participant.victimGuid, participant.victim = death.victimGuid, death.victim
            participant.victimLevel = death.victimLevel
            participant.recapKey = death.recapKey
            records[#records + 1] = participant
            enemies[guid] = true
            count = count + 1
        end
    end
    if count > 0 and refreshPage then refreshPage() end
    return count
end

function module.HistoricalTime(timestamp, now)
    if not Readable(timestamp, "number") then return end
    local at = math.floor(timestamp > 1000000000000 and timestamp / 1000 or timestamp)
    if at >= wowDetectorDB.enemyHandbookStartedAt and at <= now + 2 then return at end
end

function module.HistoricalContext(victimGuid, at, recapKey)
    local closest, distance
    for _, record in ipairs(records) do
        if record.victimGuid == victimGuid then
            if recapKey and record.recapKey == recapKey then
                closest = record
                break
            elseif at and (not recapKey or not record.recapKey) then
                local gap = math.abs(record.at - at)
                if gap <= 2 and (not distance or gap < distance) then
                    closest, distance = record, gap
                end
            end
        end
    end
    local faction = UnitFactionGroup("player")
    if not closest or not NonEmpty(faction) or (faction ~= "Alliance" and faction ~= "Horde") then return end
    return {
        at = closest.at, faction = faction, location = closest.location,
        victimGuid = victimGuid, victim = closest.victim, victimLevel = closest.victimLevel, recapKey = recapKey,
    }
end

local function ReviewKey(death)
    return death.recapKey and death.victimGuid .. ":" .. death.recapKey
end

function module.QueueReview(death, actors)
    local key = ReviewKey(death)
    if not key or #actors == 0 then return end
    local saved = review[key]
    if not saved then
        review[key] = { death = death, actors = actors }
        return
    end
    local present = {}
    for _, actor in ipairs(saved.actors) do present[actor.sourceGuid] = true end
    for _, actor in ipairs(actors) do
        if not present[actor.sourceGuid] then saved.actors[#saved.actors + 1] = actor end
    end
end

function module.RemoveReview(death)
    local key = ReviewKey(death)
    if key then review[key] = nil end
end

function module.UpdateHistoryStatus(now, count, written)
    wowDetectorDB.enemyHandbookLastScan = { at = now, recaps = count, written = written }
    if refreshPage then refreshPage() end
end

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:SetScript("OnEvent", function(self, event, unit)
    if event == "ADDON_LOADED" then
        if unit ~= "wow_tools" then return end
        if type(wowDetectorDB) ~= "table" then wowDetectorDB = {} end
        if type(wowDetectorDB.enemyHandbookStartedAt) ~= "number" then
            local existing = type(wowDetectorDB.enemyHandbook) == "table"
            local now = GetServerTime and GetServerTime() or firstRelease
            wowDetectorDB.enemyHandbookStartedAt = existing and firstRelease or math.max(firstRelease, now)
        end
        if type(wowDetectorDB.enemyHandbook) ~= "table" then wowDetectorDB.enemyHandbook = {} end
        if type(wowDetectorDB.enemyHandbookReview) ~= "table" then wowDetectorDB.enemyHandbookReview = {} end
        records = wowDetectorDB.enemyHandbook
        review = wowDetectorDB.enemyHandbookReview
        for _, record in ipairs(records) do
            local guid = PlayerGUID(record.sourceGuid)
            if guid then enemies[guid] = true end
        end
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

local columns = {
    { key = "at", label = "时间", width = 20 },
    { key = "source", label = "对立玩家", width = 16 },
    { key = "sourceLevel", label = "等级", width = 7 },
    { key = "sourceRace", label = "种族", width = 9 },
    { key = "sourceClass", label = "职业", width = 9 },
    { key = "victim", label = "被击杀角色", width = 16 },
    { key = "victimLevel", label = "等级", width = 7 },
    { key = "location", label = "地点", width = 16 },
}

local filters = {
    { key = "victim", label = "全部被击杀角色", width = 146 },
    { key = "sourceRace", label = "全部种族", width = 112 },
    { key = "sourceClass", label = "全部职业", width = 112 },
    { key = "location", label = "全部地点", width = 155 },
}
local searchFields = {
    "source", "sourceGuid", "sourceRace", "sourceClass", "sourceLevel", "victim", "victimGuid", "victimLevel", "location",
}

local function PositionColumns(width, place)
    local left = 0
    for index, column in ipairs(columns) do
        local size = width * column.width / 100
        place(index, left, size)
        left = left + size
    end
end

local function PositionCells(row)
    PositionColumns(row:GetWidth(), function(index, left, width)
        row.cells[index]:SetPoint("LEFT", row, "LEFT", left + 4, 0)
        row.cells[index]:SetWidth(math.max(1, width - 8))
    end)
end

local function HideTooltip(row)
    if GameTooltip:IsOwned(row) then GameTooltip:Hide() end
end

local function ShowTooltip(row)
    local entry = row.entry
    local record = entry.record
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    GameTooltip:AddLine(entry.time)
    GameTooltip:AddDoubleLine(record.source, record.sourceGuid)
    GameTooltip:AddLine(record.killingBlow == false and "参与伤害" or "致命一击")
    GameTooltip:AddLine(("等级 %s  ·  %s  ·  %s"):format(record.sourceLevel or "未知", record.sourceRace or "种族未知",
        record.sourceClass or "职业未知"))
    GameTooltip:AddDoubleLine(record.victim, record.victimGuid)
    GameTooltip:AddLine("等级 " .. (record.victimLevel or "未知"))
    if record.location then GameTooltip:AddLine(record.location) end
    GameTooltip:Show()
end

local function InitRow(row, entry)
    if not row.cells then
        row.cells = {}
        row:SetHighlightTexture("Interface/Buttons/UI-Listbox-Highlight2")
        for index = 1, #columns do
            local cell = style.Font(row, 14, true, true)
            cell:SetJustifyH("LEFT")
            cell:SetWordWrap(false)
            row.cells[index] = cell
        end
        row:SetScript("OnSizeChanged", PositionCells)
        row:SetScript("OnEnter", ShowTooltip)
        row:SetScript("OnLeave", HideTooltip)
        row:SetScript("OnHide", HideTooltip)
    end
    local record = entry.record
    if row.entry and row.entry.record ~= record then HideTooltip(row) end
    row.entry = entry
    for index, column in ipairs(columns) do
        local value = column.key == "at" and entry.time or record[column.key]
        row.cells[index]:SetText(value ~= nil and tostring(value) or "未知")
    end
    local color = RAID_CLASS_COLORS and RAID_CLASS_COLORS[record.sourceClassFile]
    if color then row.cells[2]:SetTextColor(color.r, color.g, color.b) else row.cells[2]:SetTextColor(1, 1, 1) end
    PositionCells(row)
end

local function MatchesSearch(record, time, query)
    if query == "" then return true end
    if time:find(query, 1, true) then return true end
    for _, key in ipairs(searchFields) do
        if tostring(record[key] or "未知"):lower():find(query, 1, true) then return true end
    end
    return false
end

local function ReviewList()
    local list = {}
    for key, entry in pairs(review or {}) do
        list[#list + 1] = { key = key, death = entry.death, source = entry.actors[1].source }
    end
    table.sort(list, function(left, right)
        if left.death.at == right.death.at then return left.key < right.key end
        return left.death.at > right.death.at
    end)
    return list
end

local function ConfirmHistory(list)
    local key = "WOWTOOLS_ENEMY_HANDBOOK_HISTORY"
    StaticPopupDialogs[key] = StaticPopupDialogs[key] or {
        text = "%s", button1 = "补录", button2 = CANCEL or "取消", timeout = 0, whileDead = true,
        hideOnEscape = true, OnAccept = function(_, callback) callback() end,
    }
    local prompt = ("确认所选 %d 次死亡都发生在战场和竞技场之外？地点未知的记录将按原死亡时间补录。"):format(#list)
    StaticPopup_Show(key, prompt, nil, function()
        for _, item in ipairs(list) do
            local saved = review[item.key]
            if saved then
                review[item.key] = nil
                module.RecordDeath(saved.death, saved.actors, true)
            end
        end
        if refreshPage then refreshPage() end
    end)
end

local function BuildHistoryControls(page)
    local dropdown = style.Dropdown(page, "待补录死亡", function(root)
        local list = ReviewList()
        local function Offer(label, selected)
            root:CreateRadio(label, function() return false end, function() ConfirmHistory(selected) end)
        end
        if #list > 1 then Offer("补录全部待确认死亡", list) end
        for _, item in ipairs(list) do
            local label = date("%m-%d %H:%M:%S", item.death.at) .. "  " .. item.death.victim .. " · " .. item.source
            Offer(label, { item })
        end
    end)
    dropdown:SetSize(130, 22)
    dropdown:SetPoint("BOTTOMRIGHT", -10, 3)
    local rescan = style.Button(page, "重扫历史", function() module.ScanHistory() end)
    rescan:SetSize(90, 22)
    rescan:SetPoint("RIGHT", dropdown, "LEFT", -6, 0)
    local status = style.Font(page, 12, false, true)
    status:SetPoint("RIGHT", rescan, "LEFT", -12, 0)
    return function()
        local count = 0
        for _ in pairs(review or {}) do count = count + 1 end
        dropdown:SetDefaultText(("待确认 %d 次"):format(count))
        dropdown:SetEnabled(count > 0)
        local scan = wowDetectorDB.enemyHandbookLastScan
        if scan then status:SetFormattedText("可读死亡 %d 次", scan.recaps) else status:SetText("") end
    end
end

local function BuildTable(page)
    local selection, menus, headers = {}, {}, {}
    local sortKey, descending = "at", true
    local Render
    local refreshHistory = module.ScanHistory and BuildHistoryControls(page)

    local search = CreateFrame("EditBox", nil, page, "SearchBoxTemplate")
    search:SetPoint("TOPLEFT", 14, -8)
    search:SetPoint("TOPRIGHT", -14, -8)
    search:SetHeight(24)
    search:SetAutoFocus(false)

    local x = 10
    for _, filter in ipairs(filters) do
        local key, label = filter.key, filter.label
        local button = style.Dropdown(page, label, function(root)
            local function Option(value, text)
                root:CreateRadio(text, function() return selection[key] == value end, function()
                    selection[key] = value
                    Render(true)
                end)
            end
            local seen, choices = {}, {}
            for _, record in ipairs(records or {}) do
                local value = record[key] or "未知"
                if not seen[value] then
                    seen[value] = true
                    choices[#choices + 1] = value
                end
            end
            table.sort(choices)
            Option(nil, label)
            for _, value in ipairs(choices) do Option(value, value) end
        end)
        button:SetPoint("TOPLEFT", x, -38)
        button:SetSize(filter.width, 24)
        menus[key] = button
        x = x + filter.width + 6
    end
    local clear = style.Button(page, "清除筛选", function()
        wipe(selection)
        if search:GetText() == "" then Render(true) else search:SetText("") end
        search:ClearFocus()
    end)
    clear:SetPoint("TOPLEFT", x, -38)
    clear:SetSize(96, 24)

    local counter = style.Font(page, 14, false, true)
    counter:SetPoint("BOTTOMLEFT", 10, 8)
    local empty = style.Font(page, 14, false, true)
    empty:SetPoint("CENTER", 0, -16)
    local body = style.Frame(page)
    body:SetPoint("TOPLEFT", 10, -93)
    body:SetPoint("BOTTOMRIGHT", -10, 28)
    local list = style.List(body, 25, InitRow)

    local function PositionHeaders()
        PositionColumns(list:GetWidth(), function(index, left, width)
            local header = headers[index]
            header:SetPoint("TOPLEFT", list, "TOPLEFT", left, 25)
            header:SetSize(math.max(1, width - 2), 24)
        end)
    end
    for index, column in ipairs(columns) do
        local key = column.key
        headers[index] = style.Button(page, column.label, function()
            if sortKey == key then
                descending = not descending
            else
                sortKey, descending = key, key == "at"
            end
            Render(true)
        end)
    end
    list:HookScript("OnSizeChanged", PositionHeaders)
    PositionHeaders()

    Render = function(resetScroll)
        local query = (search:GetText() or ""):match("^%s*(.-)%s*$"):lower()
        local entries = {}
        for index, record in ipairs(records or {}) do
            local matches = true
            for key, value in pairs(selection) do
                if (record[key] or "未知") ~= value then
                    matches = false
                    break
                end
            end
            if matches then
                local time = date("%Y-%m-%d %H:%M:%S", record.at)
                if MatchesSearch(record, time, query) then
                    entries[#entries + 1] = { record = record, index = index, time = time }
                end
            end
        end
        table.sort(entries, function(a, b)
            local left, right = a.record[sortKey], b.record[sortKey]
            if type(left) == "string" then left = left:lower() end
            if type(right) == "string" then right = right:lower() end
            if left == right then
                if a.record.at ~= b.record.at then return a.record.at > b.record.at end
                return a.index > b.index
            end
            if left == nil then return false end
            if right == nil then return true end
            if descending then return left > right end
            return left < right
        end)
        for _, filter in ipairs(filters) do menus[filter.key]:SetDefaultText(selection[filter.key] or filter.label) end
        for index, column in ipairs(columns) do
            local arrow = sortKey == column.key and (descending and " ↓" or " ↑") or ""
            headers[index]:SetText(column.label .. arrow)
        end
        local total = records and #records or 0
        style.Populate(list, entries)
        if resetScroll then list:ScrollToBegin(true) end
        empty:SetText(total == 0 and "暂无击杀记录" or "没有符合筛选条件的记录")
        empty:SetShown(#entries == 0)
        counter:SetFormattedText("%d / %d 条", #entries, total)
        if refreshHistory then refreshHistory() end
    end
    search:HookScript("OnTextChanged", function() Render(true) end)
    return Render
end

function module.BuildSettings(parent)
    local viewport = CreateFrame("Frame", nil, parent)
    viewport:SetAllPoints(parent)
    local tablePage, render
    local function Fit()
        if not tablePage then return end
        local width = math.max(viewport:GetWidth(), 1)
        local scale = math.min(1, width / 740)
        tablePage:SetScale(scale)
        tablePage:SetSize(width / scale, math.max(viewport:GetHeight(), 1) / scale)
    end
    viewport:SetScript("OnSizeChanged", Fit)
    viewport:SetScript("OnShow", function()
        if not tablePage then
            tablePage = CreateFrame("Frame", nil, viewport)
            tablePage:SetPoint("TOPLEFT")
            Fit()
            render = BuildTable(tablePage)
        end
        render()
    end)
    refreshPage = function()
        if render and viewport:IsVisible() then render() end
    end
    return viewport
end
