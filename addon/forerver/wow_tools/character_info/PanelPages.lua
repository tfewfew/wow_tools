local module = WoWTools.modules.character_info
local style = module.panelStyle
local renderers = {}

local function Label(parent, text, white, size)
    local label = style.Font(parent, size, true, white)
    label:SetJustifyH("LEFT")
    label:SetText(text or "")
    return label
end

local function Button(parent, text, x, y, width, action)
    local button = style.Button(parent, text, action)
    button:SetSize(width, 22)
    button:SetPoint("TOPLEFT", x, y)
    return button
end

local function Roles(includeHidden)
    local db, rows = module.Database(), {}
    for _, key in ipairs(module.CharacterKeys(includeHidden)) do
        rows[#rows + 1] = {key=key, role=db.characters[key]}
    end
    return rows
end

local function TimeText(seconds)
    if type(seconds) ~= "number" then return "未记录" end
    seconds = math.max(0, math.floor(seconds))
    local days = math.floor(seconds / 86400)
    local hours = math.floor(seconds / 3600) % 24
    local minutes = math.floor(seconds / 60) % 60
    if days > 0 then return ("%d天 %d小时"):format(days, hours) end
    if hours > 0 then return ("%d小时 %d分"):format(hours, minutes) end
    if minutes > 0 then return ("%d分 %d秒"):format(minutes, seconds % 60) end
    return ("%d秒"):format(seconds)
end

local function Now()
    return GetServerTime and GetServerTime() or time()
end

local function Pane(parent, left, top, right, bottom)
    local pane = style.Frame(parent)
    pane:SetPoint("TOPLEFT", left, top)
    pane:SetPoint("BOTTOMRIGHT", right, bottom)
    return pane
end

local function DrawRole(row, entry)
    style.Character(row, entry.role, entry.role.name, false, entry.key == module.CurrentKey())
end

local function SetRoleStyle(width, row)
    if row.characterText then row.characterText:SetWidth(width) end
end

local function TimePlayed(page)
    local pane = Pane(page, 4, -22, -4, 4)
    local totalLabel = Label(page)
    totalLabel:SetPoint("TOPLEFT", 8, -3)
    local list = style.List(pane, 25, function(row, entry)
        DrawRole(row, entry)
        SetRoleStyle(126, row)
        row.characterText:ClearAllPoints()
        row.characterText:SetPoint("LEFT", row.current, "RIGHT", 2, 0)
        if not row.timeBar then
            row.timeBar = style.Frame(row, 1)
            row.timeBar:SetPoint("LEFT", 240, 0)
            row.timeBar:SetHeight(20)
            row.timeText = Label(row.timeBar, "", true)
            row.timeText:SetPoint("LEFT", 4, 0)
            row.request = style.Button(row, "刷新", function() module.Request("游戏时间") end)
            row.request:SetSize(45, 20)
            row.request:SetPoint("RIGHT", row.timeBar, "LEFT", -7, 0)
        end
        local fraction = entry.seconds / entry.longest
        row.timeBar:SetWidth(math.max(40, 635 * fraction))
        row.timeBar:SetBackdropColor(entry.seconds > 0 and 0.4 or 0.2,
            entry.seconds > 0 and 0.8 or 0.2, entry.seconds > 0 and 0.8 or 0.2, 1)
        row.timeText:SetText(entry.seconds > 0 and ("游戏时间 " .. TimeText(entry.seconds)) or "未记录")
        row.request:SetShown(entry.key == module.CurrentKey())
    end)
    return function()
        local rows, total, longest = Roles(), 0, 1
        for _, entry in ipairs(rows) do
            entry.seconds = (entry.role.played and entry.role.played[1]) or 0
            total, longest = total + entry.seconds, math.max(longest, entry.seconds)
        end
        for _, entry in ipairs(rows) do entry.longest = longest end
        totalLabel:SetText("总游戏时间 " .. TimeText(total))
        style.Populate(list, rows)
    end
end

local function RoleManager(page, context)
    local visible = style.Frame(page)
    visible:SetPoint("TOPLEFT", 4, -25)
    visible:SetPoint("BOTTOMRIGHT", page, "BOTTOM", -4, 4)
    local hidden = style.Frame(page)
    hidden:SetPoint("TOPLEFT", page, "TOP", 4, -25)
    hidden:SetPoint("BOTTOMRIGHT", -4, 4)
    local title = Label(page, "显示的角色")
    title:SetPoint("TOPLEFT", 9, -5)
    title = Label(page, "已隐藏的角色")
    title:SetPoint("TOPLEFT", hidden, "TOPLEFT", 5, 21)
    local refresh
    Button(page, "重置排序", 260, -1, 80, function()
        module.Database().roleOrder = nil
        refresh()
    end)

    local function CreateList(parent, hiddenList)
        return style.List(parent, 25, function(row, entry)
            DrawRole(row, entry)
            SetRoleStyle(172, row)
            row.characterText:ClearAllPoints()
            row.characterText:SetPoint("LEFT", row.level, "RIGHT", 3, 0)
            row.current:ClearAllPoints()
            row.current:SetPoint("LEFT", row.characterText, "RIGHT", 1, 0)
            if not row.toggle then
                row.toggle = style.Button(row, hiddenList and "显示" or "隐藏", function()
                    module.ManageCharacter(row.key, "toggle")
                    refresh()
                end)
                row.toggle:SetPoint("RIGHT", -2, 0)
                row.toggle:SetSize(42, 20)
                if hiddenList then
                    row.remove = style.Button(row, "×", function()
                        local key = row.key
                        context.confirm("删除 " .. row.role.name .. " 的角色记录？", function()
                            module.ManageCharacter(key, "delete")
                            refresh()
                        end)
                    end)
                    row.remove:SetPoint("RIGHT", row.toggle, "LEFT", -20, 0)
                    row.remove:SetSize(20, 20)
                else
                    row.down = style.Button(row, "↓", function()
                        module.ManageCharacter(row.key, "down")
                        refresh()
                    end)
                    row.down:SetPoint("RIGHT", row.toggle, "LEFT", -8, 0)
                    row.down:SetSize(20, 20)
                    row.up = style.Button(row, "↑", function()
                        module.ManageCharacter(row.key, "up")
                        refresh()
                    end)
                    row.up:SetPoint("RIGHT", row.down, "LEFT", -8, 0)
                    row.up:SetSize(20, 20)
                end
            end
            row.key, row.role = entry.key, entry.role
            if hiddenList then
                row.remove:SetShown(entry.key ~= module.CurrentKey())
            else
                row.up:SetShown(entry.canMoveUp)
                row.down:SetShown(entry.canMoveDown)
            end
        end)
    end

    local visibleList, hiddenList = CreateList(visible, false), CreateList(hidden, true)
    refresh = function()
        local shown, concealed = {}, {}
        for _, row in ipairs(Roles(true)) do
            local target = row.role.hidden and concealed or shown
            target[#target + 1] = row
        end
        for index, row in ipairs(shown) do
            row.canMoveUp = index > 1 and shown[index-1].role.level == row.role.level
            row.canMoveDown = index < #shown and shown[index+1].role.level == row.role.level
        end
        style.Populate(visibleList, shown)
        style.Populate(hiddenList, concealed)
    end
    return refresh
end

local function RoleMatrix(parent, top, rowHeight)
    local pane = Pane(parent, 4, top, -4, 4)
    local headers, columns, allColumns, rows = {}, {}, {}, {}
    local page, pageSize = 1, 6
    local draw
    local previous = Button(parent, "‹", 861, -1, 23, function()
        page = page - 1
        draw()
    end)
    local nextPage = Button(parent, "›", 922, -1, 23, function()
        page = page + 1
        draw()
    end)
    local indicator = Label(parent)
    indicator:SetPoint("CENTER", previous, "RIGHT", 19, 0)
    local width
    local list = style.List(pane, rowHeight, function(row, entry)
        DrawRole(row, entry)
        row.cells = row.cells or {}
        for index, column in ipairs(columns) do
            if not row.cells[index] then row.cells[index] = Label(row, "", true) end
            local cell = row.cells[index]
            cell:SetPoint("LEFT", 186 + (index - 1) * width, 0)
            cell:SetWidth(width - 5)
            cell:SetWordWrap(false)
            cell:SetText(entry.cells[column.key] or "—")
            cell:Show()
        end
        for index = #columns + 1, #row.cells do row.cells[index]:Hide() end
    end)
    draw = function()
        local pageCount = math.max(1, math.ceil(#allColumns / pageSize))
        page = math.max(1, math.min(page, pageCount))
        previous:SetShown(pageCount > 1)
        nextPage:SetShown(pageCount > 1)
        indicator:SetShown(pageCount > 1)
        previous:SetEnabled(page > 1)
        nextPage:SetEnabled(page < pageCount)
        indicator:SetText(page .. "/" .. pageCount)

        columns = {}
        local first = (page - 1) * pageSize + 1
        for index = first, math.min(first + pageSize - 1, #allColumns) do
            columns[#columns + 1] = allColumns[index]
        end
        width = math.min(260, (pane:GetWidth() - 207) / math.max(1, #columns))
        for index, column in ipairs(columns) do
            if not headers[index] then headers[index] = Label(parent) end
            local header = headers[index]
            header:SetPoint("BOTTOMLEFT", pane, "TOPLEFT", 187 + (index - 1) * width, 2)
            header:SetWidth(width - 5)
            header:SetWordWrap(false)
            header:SetText(column.label)
            header:Show()
        end
        for index = #columns + 1, #headers do headers[index]:Hide() end
        style.Populate(list, rows)
    end
    return function(newColumns, newRows)
        allColumns, rows = newColumns, newRows
        draw()
    end
end

local function Currencies(page)
    local matrix = RoleMatrix(page, -40, 40)
    local total = Label(page)
    total:SetPoint("TOPLEFT", 8, -1)
    local refresh
    Button(page, "选择监控货币", 8, -19, 110, function(owner)
        local names, choices = {}, {}
        for _, entry in ipairs(Roles()) do
            for name in pairs(entry.role.currency or {}) do
                if not names[name] then choices[#choices + 1], names[name] = name, true end
            end
        end
        table.sort(choices)
        MenuUtil.CreateContextMenu(owner, function(_, root)
            root:SetScrollMode(280)
            for _, name in ipairs(choices) do
                root:CreateCheckbox(name, function()
                    return (module.Preferences().currencyWatch or {})[name]
                end, function()
                    module.ToggleWatch("currencyWatch", name)
                    refresh()
                end)
            end
        end)
    end)
    local all = Button(page, "全部货币", 124, -19, 84, function()
        local preferences = module.Preferences()
        preferences.showAllCurrencies = not preferences.showAllCurrencies
        refresh()
    end)
    refresh = function()
        all:SetSelected(module.Preferences().showAllCurrencies == true)
        local columns, gold, names, watched = {{key="gold",label="金币"}}, 0, {}, {}
        local rows = Roles()
        local preferences = module.Preferences()
        for name in pairs(preferences.currencyWatch or {}) do names[name] = true end
        if preferences.showAllCurrencies then
            for _, entry in ipairs(rows) do
                for name in pairs(entry.role.currency or {}) do names[name] = true end
            end
        end
        for name in pairs(names) do watched[#watched + 1] = name end
        table.sort(watched)
        for _, name in ipairs(watched) do
            columns[#columns + 1] = {key=name, label=name}
        end
        for _, entry in ipairs(rows) do
            local role = entry.role
            gold = gold + (role.money or 0)
            entry.cells = {gold=role.money and GetMoneyString(role.money)}
            for _, name in ipairs(watched) do
                local currency = (role.currency or {})[name]
                if currency then
                    local maximum = currency.maximum
                    entry.cells[name] = tostring(currency.count or 0) .. (maximum and maximum > 0 and (" / " .. maximum) or "")
                end
            end
        end
        total:SetText("总计 " .. GetMoneyString(gold))
        matrix(columns, rows)
    end
    return refresh
end

local function RaidStatus(instance)
    local progress = tostring(instance.progress or "?") .. "/" .. tostring(instance.bosses or "?")
    local remaining = TimeText((instance.expires or 0) - Now())
    if (instance.expires or 0) <= Now() then remaining = "已重置" end
    return progress .. "  " .. remaining .. (instance.extended and " · 已延长" or "")
end

local function RaidList(pane)
    return style.List(pane, 24, function(row, entry)
        if not row.main then
            row.main, row.extra = Label(row, "", true), Label(row)
            row.main:SetPoint("LEFT", 4, 0)
            row.extra:SetPoint("RIGHT", -4, 0)
            row.main:SetWidth(282)
            row.main:SetWordWrap(false)
        end
        row.main:SetTextColor(entry.title and 0.1 or 1, 1, entry.title and 0.64 or 1)
        row.main:SetText(entry.label)
        row.extra:SetText(entry.status or "")
    end)
end

local function Instances(page)
    local matrixHost = CreateFrame("Frame", nil, page)
    matrixHost:SetAllPoints()
    local matrix = RoleMatrix(matrixHost, -27, 31)
    local grouped = CreateFrame("Frame", nil, page)
    grouped:SetAllPoints()
    local party, raids = style.Frame(grouped), style.Frame(grouped)
    party:SetPoint("TOPLEFT", 4, -20)
    party:SetPoint("BOTTOMRIGHT", grouped, "BOTTOM", -4, 4)
    raids:SetPoint("TOPLEFT", grouped, "TOP", 4, -20)
    raids:SetPoint("BOTTOMRIGHT", -4, 4)
    local partyList, raidsList = RaidList(party), RaidList(raids)
    local refresh
    Button(page, "↺", 10, -2, 18, function() module.Request("副本") end)
    Button(page, "⇄", 32, -2, 18, function()
        local prefs = module.Preferences()
        prefs.splitInstances = not prefs.splitInstances
        refresh()
    end)
    local watchOnly = Button(page, "监控副本", 154, -2, 80, function()
        local prefs = module.Preferences()
        prefs.watchInstancesOnly = not prefs.watchInstancesOnly
        refresh()
    end)
    Button(page, "选择监控副本", 54, -2, 96, function(owner)
        local names, choices = {}, {}
        for name in pairs(module.Preferences().instanceWatch or {}) do names[name] = true end
        for _, entry in ipairs(Roles()) do
            for _, instance in ipairs(entry.role.instances or {}) do names[instance.name] = true end
        end
        for name in pairs(names) do choices[#choices + 1] = name end
        table.sort(choices)
        MenuUtil.CreateContextMenu(owner, function(_, root)
            root:SetScrollMode(280)
            for _, name in ipairs(choices) do
                root:CreateCheckbox(name, function()
                    return (module.Preferences().instanceWatch or {})[name]
                end, function()
                    module.ToggleWatch("instanceWatch", name)
                    refresh()
                end)
            end
        end)
    end)
    refresh = function()
        local prefs = module.Preferences()
        local split = prefs.splitInstances == true
        local watched = prefs.instanceWatch or {}
        watchOnly:SetSelected(prefs.watchInstancesOnly == true)

        grouped:SetShown(split)
        matrixHost:SetShown(not split)
        local rows, columns, seen = Roles(), {}, {}
        local partyRows, raidRows = {}, {}
        for _, entry in ipairs(rows) do
            entry.cells = {}
            local perRole = {{}, {}}
            for _, instance in ipairs(entry.role.instances or {}) do
                local name = instance.name
                if not prefs.watchInstancesOnly or watched[name] then
                    if not seen[name] then columns[#columns + 1], seen[name] = {key=name,label=name}, true end
                    local status = RaidStatus(instance)
                    local label = instance.difficulty and instance.difficulty ~= "" and
                        (name .. " · " .. instance.difficulty) or name
                    if entry.cells[name] then
                        entry.cells[name] = entry.cells[name] .. " / " .. status
                    else
                        entry.cells[name] = status
                    end
                    local raid = instance.isRaid or instance.isRaid == nil and (instance.size or 0) >= 10
                    local target = perRole[raid and 2 or 1]
                    target[#target + 1] = {label=label, status=status}
                end
            end
            for index, instances in ipairs(perRole) do
                if #instances > 0 then
                    local destination = index == 1 and partyRows or raidRows
                    destination[#destination + 1] = {label=entry.role.name .. "  " .. (entry.role.level or ""), title=true}
                    for _, item in ipairs(instances) do destination[#destination + 1] = item end
                end
            end
        end
        if split then
            style.Populate(partyList, partyRows)
            style.Populate(raidsList, raidRows)
        else
            for name in pairs(watched) do
                if not seen[name] then columns[#columns + 1] = {key=name, label=name} end
            end
            table.sort(columns, function(a, b) return a.label < b.label end)
            matrix(columns, rows)
        end
    end
    return refresh
end

local function HistoryChart(parent, points)
    local lines = parent.lines
    if not lines then lines = {}; parent.lines = lines end
    local width, height = math.max(1, parent:GetWidth() - 22), math.max(1, parent:GetHeight() - 20)
    local minPrice, maxPrice = math.huge, 0
    for _, entry in ipairs(points) do
        minPrice = math.min(minPrice, entry.price)
        maxPrice = math.max(maxPrice, entry.price)
    end
    local domain = math.max(1, maxPrice - minPrice)
    local divisor = math.max(1, #points - 1)
    local lastY
    for index, entry in ipairs(points) do
        local y = 10 + (entry.price - minPrice) / domain * height
        if lastY and parent.CreateLine then
            local line = lines[index - 1] or parent:CreateLine(nil, "ARTWORK")
            lines[index - 1] = line
            line:SetStartPoint("BOTTOMLEFT", parent, 10 + (index - 2) * width / divisor, lastY)
            line:SetEndPoint("BOTTOMLEFT", parent, 10 + (index - 1) * width / divisor, y)
            line:SetColorTexture(0.15, 0.83, 0.39, 1)
            line:SetThickness(2)
            line:Show()
        end
        lastY = y
    end
    for index = math.max(1, #points), #lines do lines[index]:Hide() end
end

local function Tokens(page)
    local values = style.Frame(page)
    values:SetPoint("TOPLEFT", 4, -4)
    values:SetPoint("TOPRIGHT", -4, -4)
    values:SetHeight(200)
    local graph = style.Frame(page)
    graph:SetPoint("TOPLEFT", values, "BOTTOMLEFT", 0, -10)
    graph:SetPoint("BOTTOMRIGHT", -4, 4)
    local labels = {}
    for index = 1, 48 do
        local dateText, price = Label(values, "", true), Label(values)
        dateText:SetPoint("TOPLEFT", 4 + math.floor((index - 1) / 12) * 238, -4 - ((index - 1) % 12) * 16)
        price:SetPoint("LEFT", dateText, "LEFT", 124, 0)
        labels[index] = {dateText, price}
    end
    local refresh = function()
        local prices = module.Database().tokenPrices
        for index, pair in ipairs(labels) do
            local entry = prices[math.max(1, #prices - #labels + 1) + index - 1]
            pair[1]:SetText(entry and date("%Y-%m-%d %H:%M", entry.at) or "")
            pair[2]:SetText(entry and GetMoneyString(entry.price) or "")
        end
        local points = {}
        for index = math.max(1, #prices - 119), #prices do points[#points + 1] = prices[index] end
        HistoryChart(graph, points)
    end
    page:SetScript("OnShow", function() module.Request("时光徽章") end)
    return refresh
end


local function LocalizedSpellIcon(id)
    if id == nil then return nil end
    if C_Spell and C_Spell.GetSpellTexture then return C_Spell.GetSpellTexture(tonumber(id) or id) end
    if GetSpellTexture then return GetSpellTexture(tonumber(id) or id) end
end

local function Professions(page)
    local pane = Pane(page, 4, -40, -4, 4)
    local heading = Label(page, "所学专业")
    heading:SetPoint("BOTTOMLEFT", pane, "TOPLEFT", 161, 2)
    heading = Label(page, "专业CD")
    heading:SetPoint("BOTTOMLEFT", pane, "TOPLEFT", 365, 2)
    local modes = {"所有角色", "有CD角色", "已学专业角色", "未学专业角色"}
    local buttons, mode, refresh = {}, 1
    local function SkillLine(row, index)
        local line = row.skills[index]
        if line then return line end
        line = CreateFrame("Frame", nil, row)
        line:SetPoint("TOPLEFT", 0, -20 * (index - 1))
        line:SetPoint("TOPRIGHT", 0, -20 * (index - 1))
        line:SetHeight(20)
        line.skill = Label(line, "", true)
        line.skill:SetPoint("LEFT", 160, 0)
        line.icon = line:CreateTexture(nil, "ARTWORK")
        line.icon:SetSize(16, 16)
        line.icon:SetPoint("LEFT", 364, 0)
        line.cooldown = Label(line, "", true)
        line.cooldown:SetPoint("LEFT", line.icon, "RIGHT", 4, 0)
        line.cooldown:SetPoint("RIGHT", -5, 0)
        line.cooldown:SetWordWrap(false)
        row.skills[index] = line
        return line
    end

    local list = style.List(pane, 40, function(row, entry)
        row.skills = row.skills or {}
        if entry.role then
            DrawRole(row, entry)
            row.characterText:SetWidth(151)
        elseif row.characterText then
            row.characterText:Hide()
            row.faction:Hide()
            row.race:Hide()
            row.class:Hide()
            row.level:Hide()
            row.current:Hide()
        end
        if entry.role then row.characterText:Show() end
        for index = 1, 2 do
            local data = entry.lines[index]
            local line = SkillLine(row, index)
            line:SetShown(data ~= nil)
            if data then
                line.skill:SetText(data.skill)
                line.cooldown:SetText(table.concat(data.cooldowns, "　"))
                line.icon:SetTexture(data.icon)
            end
        end
    end)
    local function AddSkills(lines, byName, encoded)
        for _, name, rank, maximum in (encoded or ""):gmatch("(%d+)|([^|;]+)|(%d+)|(%d+)") do
            if not byName[name] then
                local entry = {skill=name .. " " .. rank .. "/" .. maximum, cooldowns={}}
                lines[#lines + 1], byName[name] = entry, entry
            end
        end
    end

    refresh = function()
        for index, button in ipairs(buttons) do button:SetSelected(mode == index) end
        local rows = {}
        local now = Now()
        for _, entry in ipairs(Roles()) do
            local role = entry.role
            local lines, byName = {}, {}
            AddSkills(lines, byName, role.professions)
            local learned = #lines > 0
            AddSkills(lines, byName, role.secondarySkills)
            local active, ids = false, {}
            for id in pairs(role.cooldowns or {}) do ids[#ids + 1] = id end
            table.sort(ids, function(a, b) return tostring(a) < tostring(b) end)
            for _, id in ipairs(ids) do
                local cd = role.cooldowns[id]
                local remaining = (cd.expires or now) - now
                local name = cd.profession or "—"
                local line = byName[name]
                if not line then
                    line = {skill=name, cooldowns={}}
                    lines[#lines + 1], byName[name] = line, line
                end
                active = active or remaining > 0
                line.cooldowns[#line.cooldowns + 1] =
                    (cd.name or ("法术 #" .. id)) .. " " .. (remaining > 0 and TimeText(remaining) or "可用")
                line.icon = line.icon or LocalizedSpellIcon(id)
            end
            if mode == 1 or mode == 2 and active or mode == 3 and learned or mode == 4 and not learned then
                if #lines == 0 then
                    lines[1] = {skill=role.professions and "无" or "未采集", cooldowns={}}
                end
                for index = 1, #lines, 2 do
                    rows[#rows + 1] = {key=entry.key, role=index == 1 and role or nil,
                        lines={lines[index], lines[index + 1]}}
                end
            end
        end
        style.Populate(list, rows)
    end
    for index, name in ipairs(modes) do
        local selected = index
        buttons[index] = Button(page, name, 120 * index, -6, 100, function()
            mode = selected
            refresh()
            list:ScrollToBegin(true)
        end)
    end
    return refresh
end

local function SetItemTooltip(owner, data)
    owner.item = data
    if owner:GetScript("OnEnter") then return end
    owner:SetScript("OnEnter", function(self)
        local item = self.item
        if not item then return end
        local link = item.link or item.id and ("item:" .. item.id)
        if not link and not item.name then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if link then GameTooltip:SetHyperlink(link) else GameTooltip:SetText(item.name) end
        if item.text then GameTooltip:AddLine(item.text, 1, 1, 1, true) end
        GameTooltip:Show()
    end)
    local function HideTooltip(self)
        if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
    end
    owner:SetScript("OnLeave", HideTooltip)
    owner:SetScript("OnHide", HideTooltip)
end

local function InsertItemLink(data)
    if not data or not data.link or not IsShiftKeyDown() then return false end
    local insert = ChatFrameUtil and ChatFrameUtil.InsertLink or ChatEdit_InsertLink
    if insert then insert(data.link) end
    return true
end

local function Auction(page, context)
    local left = style.Frame(page)
    left:SetPoint("TOPLEFT")
    left:SetPoint("BOTTOMLEFT")
    left:SetWidth(536)
    local right = style.Frame(page)
    right:SetPoint("TOPLEFT", left, "TOPRIGHT", -1, 0)
    right:SetPoint("BOTTOMRIGHT")
    local catalog = Pane(left, 0, -54, 0, 0)
    local history = Pane(right, 0, -40, 0, 0)
    local title = Label(right, "", true)
    title:SetPoint("TOPLEFT", 31, -4)
    title:SetPoint("TOPRIGHT", -6, -4)
    title:SetWordWrap(false)
    local icon = right:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("TOPLEFT", 6, -3)
    icon:SetSize(19, 19)
    local function Header(parent, name, x)
        local label = Label(parent, name)
        label:SetPoint("BOTTOMLEFT", parent, "TOPLEFT", x, 2)
    end
    Header(catalog, "关注", 2)
    Header(catalog, "物品名称", 50)
    Header(catalog, "单价", 347)
    Header(catalog, "时间", 448)
    Header(history, "记录时间", 5)
    Header(history, "单价", 240)

    local refresh, selected, watchedOnly, ownedOnly
    local search = CreateFrame("EditBox", nil, left, "SearchBoxTemplate")
    search:SetAutoFocus(false)
    search:SetPoint("TOPLEFT", 57, -3)
    search:SetSize(260, 24)
    search:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    search:SetScript("OnTextChanged", function(self)
        SearchBoxTemplate_OnTextChanged(self)
        if refresh then refresh() end
    end)
    page:SetScript("OnHide", function() search:ClearFocus() end)
    local focus = Button(left, "★", 16, -2, 23, function()
        watchedOnly, ownedOnly, selected = not watchedOnly, false, nil
        search:SetText("")
        refresh()
    end)
    local owned = Button(left, "我的拍卖", 323, -3, 80, function()
        ownedOnly, watchedOnly, selected = not ownedOnly, false, nil
        refresh()
    end)
    local roleKey
    local roleChoice = Button(left, "选择角色", 407, -3, 82, function(owner)
        if not ownedOnly then return end
        MenuUtil.CreateContextMenu(owner, function(_, root)
            root:SetScrollMode(280)
            for _, entry in ipairs(Roles()) do
                local key = entry.key
                root:CreateRadio(entry.role.name, function() return key == roleKey end, function()
                    roleKey, selected = key, nil
                    refresh()
                end)
            end
        end)
    end)
    local add = Button(left, "+", 496, -3, 26, function()
        local query = search:GetText() or ""
        local id = tonumber(query) or tonumber(query:match("item:(%d+)"))
        if not id or id < 1 or id > 2147483647 or id % 1 ~= 0 then return end
        local prefs = module.Preferences()
        prefs.auctionWatch = prefs.auctionWatch or {}
        prefs.auctionWatch[id] = true
        ownedOnly, watchedOnly, selected = false, true, id
        search:SetText("")
        refresh()
    end)
    local function Cell(row, x, width)
        local label = Label(row, "", true)
        label:SetPoint("LEFT", x, 0)
        label:SetWidth(width)
        label:SetWordWrap(false)
        return label
    end
    local main = style.List(catalog, 23, function(row, entry)
        if not row.name then
            row.star = style.Button(row, "☆", function()
                if not row.entry or not row.entry.id then return end
                module.ToggleWatch("auctionWatch", row.entry.id)
                refresh()
            end)
            row.star:SetPoint("LEFT", 5, 0)
            row.star:SetSize(24, 20)
            row.icon = row:CreateTexture(nil, "ARTWORK")
            row.icon:SetPoint("LEFT", 46, 0)
            row.icon:SetSize(19, 19)
            row.name, row.price, row.date = Cell(row, 70, 270), Cell(row, 345, 100), Cell(row, 450, 68)
            row:SetHighlightTexture("Interface/Buttons/UI-Listbox-Highlight2.blp")
            row:SetScript("OnClick", function(self)
                if not InsertItemLink(self.entry) then selected = self.entry.key; refresh() end
            end)
        end
        row.entry = entry
        row.icon:SetTexture(entry.icon or 134400)
        row.name:SetText(entry.link or entry.name)
        row.star:SetText(entry.watched and "★" or "☆")
        row.star:SetSelected(entry.watched)
        row.star:SetShown(not ownedOnly)
        row.price:SetText(entry.price and GetMoneyString(entry.price) or "")
        row.date:SetText(entry.at and date("%m-%d", entry.at) or "")
        if selected == entry.key then row:LockHighlight() else row:UnlockHighlight() end
        SetItemTooltip(row, entry)
    end)
    local details = style.List(history, 23, function(row, record)
        if not row.date then
            row.date, row.price = Cell(row, 5, 231), Cell(row, 240, 169)
            row:SetScript("OnClick", function(self) InsertItemLink(self.item) end)
        end
        row.date:SetText(record.at and date("%Y-%m-%d %H:%M", record.at) or record.label or "")
        row.price:SetText(record.price and GetMoneyString(record.price) or record.value or "")
        SetItemTooltip(row, record)
    end)

    refresh = function()
        local db, prefs = module.Database(), module.Preferences()
        local watched = prefs.auctionWatch or {}
        local visible, current = {}, nil
        local query = (search:GetText() or ""):lower()
        local idQuery = tonumber(query) or tonumber(query:match("item:(%d+)"))
        local function Append(key, id, latest, records)
            local data = context.itemMetadata(latest.link or id)
            local name = data.name or ("物品 #" .. id)
            if query ~= "" and idQuery ~= id and not name:lower():find(query, 1, true) then return end
            local entry = {key=key, id=id, name=name, icon=data.icon, link=data.link or latest.link,
                price=latest.price, at=latest.at, watched=watched[id], records=records}
            visible[#visible + 1] = entry
            if selected == key then current = entry end
        end
        focus:SetSelected(not not watchedOnly)
        owned:SetSelected(not not ownedOnly)
        roleChoice:SetShown(not not ownedOnly)
        add:SetEnabled(idQuery ~= nil and idQuery >= 1 and idQuery <= 2147483647 and idQuery % 1 == 0)
        if ownedOnly then
            local role = roleKey and db.characters[roleKey]
            if not role or role.hidden then
                roleKey = module.CurrentKey()
                role = roleKey and db.characters[roleKey]
                if not role or role.hidden then
                    roleKey = module.CharacterKeys()[1]
                    role = roleKey and db.characters[roleKey]
                end
            end
            roleChoice:SetText(role and role.name or "选择角色")
            for index, item in ipairs(role and role.auctions or {}) do
                local records = {
                    {label="数量", value=tostring(item.count or 1)},
                    {label="一口价", price=item.price},
                    {label="出价", price=item.bid},
                    {label="剩余时间", value=TimeText(item.seconds)},
                }
                Append(index, item.id, item, records)
            end
        else
            local ids, seen = {}, {}
            for id in pairs(watched) do ids[#ids + 1], seen[id] = id, true end
            if not watchedOnly then
                for id in pairs(db.auctionPrices) do
                    if not seen[id] then ids[#ids + 1] = id end
                end
            end
            table.sort(ids, function(a, b) return (tonumber(a) or 0) < (tonumber(b) or 0) end)
            for _, id in ipairs(ids) do
                local records = db.auctionPrices[id] or {}
                Append(id, id, records[#records] or {}, records)
            end
        end
        current = current or visible[1]
        selected = current and current.key
        title:SetText(current and (current.link or current.name) or "")
        icon:SetTexture(current and current.icon)
        local entries = {}
        for index = #(current and current.records or {}), 1, -1 do entries[#entries + 1] = current.records[index] end
        style.Populate(main, visible)
        style.Populate(details, entries)
    end
    return refresh
end


local function ItemButton(parent, size)
    local button = CreateFrame("Button", nil, parent)
    button:SetSize(size, size)
    button.icon = button:CreateTexture(nil, "ARTWORK")
    button.icon:SetAllPoints()
    button:SetHighlightTexture("Interface/Buttons/ButtonHilight-Square")
    button:SetScript("OnClick", function(self) InsertItemLink(self.item) end)
    return button
end


function module.BuildJournal(parent, context)
    local holder = Pane(parent, 0, -27, 0, 26)
    local function Attachment(row, line, index, item)
        local buttons = row.attachments[line]
        local button = buttons[index]
        if not button then
            button = ItemButton(row, 18)
            button:SetPoint("TOPLEFT", 280 + 20 * (index - 1), line == 1 and -1 or -21)
            button.count = Label(button, "", true, 10)
            button.count:SetPoint("BOTTOMRIGHT", 0, 0)
            buttons[index] = button
        end
        local metadata = context.itemMetadata(item.link or item.id)
        button.icon:SetTexture(metadata.icon or 134400)
        button.count:SetText(item.count and item.count > 1 and item.count or "")
        SetItemTooltip(button, {id=item.id, link=metadata.link or item.link, name=metadata.name})
        button:Show()
    end
    local provider = style.List(holder, 40, function(row, entry)
        if not row.title then
            row.attachments, row.markers, row.amounts = {{}, {}}, {}, {}
            row.title, row.party, row.note = Label(row, "", true), Label(row), Label(row, "", true, 12)
            row.title:SetPoint("LEFT", 4, 0)
            row.title:SetWidth(47)
            row.party:SetPoint("TOPLEFT", 55, -2)
            row.party:SetWidth(181)
            row.party:SetWordWrap(false)
            row.note:SetPoint("BOTTOMLEFT", 55, 3)
            row.note:SetWidth(181)
            row.note:SetWordWrap(false)
            row.note:SetTextColor(0.66, 0.66, 0.66)
            for index = 1, 2 do
                local color = index == 1 and {0.1, 1, 0.18} or {1, 0.22, 0.22}
                local marker, amount = Label(row), Label(row)
                row.markers[index], row.amounts[index] = marker, amount
                marker:SetPoint("TOPLEFT", 237, index == 1 and -2 or -22)
                amount:SetPoint("TOPRIGHT", -8, index == 1 and -2 or -22)
                marker:SetTextColor(unpack(color))
                amount:SetTextColor(unpack(color))
            end
            local separator = row:CreateTexture(nil, "BORDER")
            separator:SetPoint("BOTTOMLEFT", 1, 0)
            separator:SetPoint("BOTTOMRIGHT", -1, 0)
            separator:SetHeight(1)
            separator:SetColorTexture(0.3, 0.3, 0.3, 0.5)
            row:SetHighlightTexture("Interface/Buttons/UI-Listbox-Highlight2.blp")
            row:SetScript("OnClick", function(self) context.onDetails(self.record) end)
        end
        row.record = entry.record
        row.title:SetText(entry.stamp or "")
        row.party:SetText(entry.party or "—")
        row.note:SetText(entry.note or "")
        for index = 1, 2 do
            local side = entry.sides[index]
            row.markers[index]:SetText(side and side.label or "")
            row.amounts[index]:SetText(side and side.money and side.money > 0 and GetMoneyString(side.money) or "")
            local items = side and side.items or {}
            local visible = math.min(#items, 12)
            for i = 1, visible do Attachment(row, index, i, items[i]) end
            for i = visible + 1, #row.attachments[index] do row.attachments[index][i]:Hide() end
        end
    end)
    return function(entries, reset)
        holder:SetShown(entries ~= nil)
        if not entries then return end
        style.Populate(provider, entries)
        if reset then provider:ScrollToBegin(true) end
    end
end

local slots = {
    {1,"HeadSlot"}, {2,"NeckSlot"}, {3,"ShoulderSlot"}, {15,"BackSlot"},
    {5,"ChestSlot"}, {4,"ShirtSlot"}, {19,"TabardSlot"}, {9,"WristSlot"},
    {10,"HandsSlot"}, {6,"WaistSlot"}, {7,"LegsSlot"}, {8,"FeetSlot"},
    {11,"Finger0Slot"}, {12,"Finger1Slot"}, {13,"Trinket0Slot"}, {14,"Trinket1Slot"},
    {16,"MainHandSlot"}, {17,"SecondaryHandSlot"}, {18,"RangedSlot"},
}

local function Equipment(page, context)
    local doll = CreateFrame("Frame", nil, page)
    doll:SetPoint("TOPLEFT", 2, -44)
    doll:SetSize(352, 466)
    local textures = {
        {"L1", 256, 0, 14}, {"R1", 128, 256, 14},
        {"BottomLeft", 256, 0, -242}, {"BottomRight", 128, 256, -242},
    }
    for _, piece in ipairs(textures) do
        local texture = doll:CreateTexture(nil, "BORDER")
        texture:SetTexture("Interface/PaperDollInfoFrame/UI-Character-CharacterTab-" .. piece[1])
        texture:SetSize(piece[2], 256)
        texture:SetPoint("TOPLEFT", piece[3], piece[4])
    end
    local title, identity = Label(doll, "", true), Label(doll, "", true)
    title:SetPoint("TOP", 8, -3)
    identity:SetPoint("TOP", 8, -24)
    local details = style.Frame(page, 0.55)
    details:SetPoint("TOPLEFT", doll, "TOPRIGHT", -2, -15)
    details:SetPoint("BOTTOMRIGHT", -11, 27)
    local average = Label(details)
    average:SetPoint("TOPLEFT", 6, -29)
    local player = Label(details, "", true)
    player:SetPoint("TOPLEFT", 6, -6)
    local spec = Button(details, TALENT or "天赋", 314, -24, 78, context.showTalents)

    local detailSlots = {}
    for index, slot in ipairs(slots) do
        local button = ItemButton(doll, 36)
        local column = index <= 8 and 0 or 1
        if index <= 16 then
            button:SetPoint("TOPLEFT", column == 0 and 18 or 283, -74 - ((index - 1) % 8) * 40)
        else
            button:SetPoint("BOTTOMLEFT", 102 + (index - 17) * 43, 84)
        end
        local label = Label(details, "", true)
        local y = -51 - (index - 1) * 20
        label:SetPoint("TOPLEFT", 7, y)
        label:SetPoint("TOPRIGHT", -7, y)
        label:SetWordWrap(false)
        detailSlots[index] = {button=button, label=label, slot=slot}
    end
    return function(role)
        local snapshot = role and module.GetItems(role, "装备")
        local bySlot = {}
        for _, item in ipairs(snapshot and snapshot.items or {}) do bySlot[item.slot] = item end
        title:SetText(role and (role.name .. " · " .. (role.realm or "")) or "")
        local class = role and role.classId and GetClassInfo and GetClassInfo(role.classId)
        identity:SetText(role and ((LEVEL or "等级") .. (role.level or "?") .. " " .. (role.race or "") .. " " ..
            (class or "")) or "")
        player:SetText(role and role.name or "没有角色记录")
        average:SetText((STAT_AVERAGE_ITEM_LEVEL or "平均物品等级") .. "  " .. (role and role.itemLevel or "—"))
        spec:SetEnabled(role ~= nil)
        for _, entry in ipairs(detailSlots) do
            local id, slot = entry.slot[1], entry.slot[2]
            local item = bySlot[id]
            local data = item and context.itemMetadata(item.link or item.id)
            local _, emptyIcon
            if GetInventorySlotInfo then _, emptyIcon = GetInventorySlotInfo(slot) end
            local label = _G[slot:upper()] or slot
            entry.button.icon:SetTexture(data and data.icon or emptyIcon or 134400)
            SetItemTooltip(entry.button, item and {link=data.link or item.link, id=item.id, name=data.name,
                text=item.bound and "库存记录 · 已绑定" or nil} or {name=label})
            local description = item and (data.link or data.name or ("物品 #" .. item.id)) or "—"
            entry.label:SetText(label .. "  " .. (data and data.level and (data.level .. "  ") or "") .. description)
            entry.label:SetShown(id ~= 18 or item ~= nil)
            entry.button:SetShown(id ~= 18 or item ~= nil)
        end
    end
end

local function Talents(page)
    local field = Pane(page, 4, -30, -4, 64)
    local socketPane = style.Frame(page)
    socketPane:SetPoint("TOPLEFT", field, "BOTTOMLEFT", 0, -4)
    socketPane:SetPoint("BOTTOMRIGHT", -4, 4)
    local titles, buttons, sockets = {}, {}, {}
    local status = Label(field, "未采集天赋", true)
    status:SetPoint("CENTER")
    local function Talent(owner, pool, index, entry, x, y)
        local button = pool[index]
        if not button then
            button = ItemButton(owner, 28)
            button.rank = Label(button, "", true, 12)
            button.rank:SetPoint("BOTTOMRIGHT", 0, -4)
            pool[index] = button
        end
        button:SetSize(entry.size or 28, entry.size or 28)
        button:ClearAllPoints()
        button:SetPoint("TOPLEFT", x, y)
        button.icon:SetTexture(entry.icon or LocalizedSpellIcon(entry.spell) or 134400)
        button.icon:SetDesaturated(entry.rank == 0)
        button.rank:SetText(entry.rank and (entry.rank .. "/" .. (entry.maximum or entry.rank)) or "")
        SetItemTooltip(button, {name=entry.name, link=entry.spell and ("spell:" .. entry.spell) or nil,
            text=entry.rank and ((RANK or "等级") .. " " .. entry.rank .. "/" .. (entry.maximum or entry.rank)) or nil})
        button:Show()
    end
    return function(role)
        local trees = role and role.talents or {}
        local nodes = role and role.traitNodes or {}
        local width, height = field:GetWidth(), field:GetHeight()
        local treeWidth = width / math.max(1, #trees)
        local active = 0
        status:SetShown(#trees == 0 and #nodes == 0)
        for index, tree in ipairs(trees) do
            local heading = titles[index] or Label(field)
            titles[index] = heading
            heading:ClearAllPoints()
            heading:SetPoint("TOPLEFT", (index - 1) * treeWidth + 15, -8)
            heading:SetText(tree.name .. "  " .. (tree.spent or 0))
            heading:Show()
            if #nodes == 0 then
                for node, entry in ipairs(tree.entries or {}) do
                    active = active + 1
                    local column = entry.column or (node - 1) % 4 + 1
                    local tier = entry.tier or math.floor((node - 1) / 4) + 1
                    Talent(field, buttons, active, entry, (index - 1) * treeWidth + 15 + (column - 1) * 49,
                        -37 - (tier - 1) * 33)
                end
            end
        end
        if #nodes > 0 then
            local minX, maxX, minY, maxY = math.huge, -math.huge, math.huge, -math.huge
            for _, node in ipairs(nodes) do
                minX, maxX = math.min(minX, node.x), math.max(maxX, node.x)
                minY, maxY = math.min(minY, node.y), math.max(maxY, node.y)
            end
            local scale = math.min((width - 48) / math.max(1, maxX - minX),
                (height - 66) / math.max(1, maxY - minY))
            local offset = (width - (maxX - minX) * scale) * 0.5
            for index, node in ipairs(nodes) do
                Talent(field, buttons, index, node, offset - 10 + (node.x - minX) * scale,
                    -35 - (node.y - minY) * scale)
            end
            active = #nodes
        end
        for i = #trees + 1, #titles do titles[i]:Hide() end
        for i = active + 1, #buttons do buttons[i]:Hide() end
        active = 0
        for _, glyph in ipairs(role and role.glyphs or {}) do
            active = active + 1
            local name = C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(glyph.spell)
            Talent(socketPane, sockets, active, {name=name or "雕文", icon=glyph.icon, spell=glyph.spell}, 8 + (active - 1) * 34, -12)
        end
        for _, rune in ipairs(role and role.runes or {}) do
            active = active + 1
            Talent(socketPane, sockets, active, rune, 8 + (active - 1) * 34, -12)
        end
        for i = active + 1, #sockets do sockets[i]:Hide() end
        socketPane:SetShown(active > 0)
    end
end

function module.OpenInventoryPage(host, source, role, context)
    host.inventoryPages = host.inventoryPages or {}
    for key, page in pairs(host.inventoryPages) do page:SetShown(key == source) end
    if source ~= "装备" and source ~= "天赋" then return false end
    local page = host.inventoryPages[source]
    if not page then
        page = CreateFrame("Frame", nil, host)
        page:SetAllPoints()
        page.refresh = (source == "装备" and Equipment or Talents)(page, context)
        host.inventoryPages[source] = page
    end
    page.refresh(role)
    return true
end

renderers["专业"] = Professions
renderers["拍卖"] = Auction
renderers["游戏时间"] = TimePlayed
renderers["管理角色"] = RoleManager
renderers["货币"] = Currencies
renderers["副本"] = Instances
renderers["时光徽章"] = Tokens

function module.OpenPanelPage(host, name, context)
    host.dataPages = host.dataPages or {}
    local pages = host.dataPages
    for key, page in pairs(pages) do
        if key ~= name then page:Hide() end
    end
    local render = renderers[name]
    if not render then return false end
    local page = pages[name]
    if not page then
        page = CreateFrame("Frame", nil, host)
        page:SetAllPoints()
        page.refresh = render(page, context)
        pages[name] = page
    end
    page:Show()
    page.refresh()
    return true
end
