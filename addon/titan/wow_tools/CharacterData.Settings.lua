local module = WoWTools.modules.character_info
local sections = {"物品", "角色概要", "专业", "装备", "天赋", "货币", "副本", "邮件", "交易", "拍卖", "时光徽章", "游戏时间", "管理角色"}
local itemColumns = {{"物品名称", 29}, {"种类", 11}, {"型号", 13}, {"物品部位", 13},
    {"需求等级", 11}, {"物品等级", 11}, {"来源", 12}}
local professionColumns = {{"角色", 25}, {"所学专业", 39}, {"专业CD", 36}}
local infoColumns = {{"项目", 28}, {"内容", 46}, {"状态 / 时间", 26}}
local sourceOptions = {"全部来源", "背包", "银行", "邮箱", "公会银行", "战团银行"}
local dateFormat = "%Y-%m-%d %H:%M"

local function When(stamp)
    return type(stamp) == "number" and stamp > 0 and date(dateFormat, stamp) or ""
end

local function Amount(value)
    return type(value) == "number" and value >= 0 and GetMoneyString(value) or ""
end

local function Duration(seconds)
    if type(seconds) ~= "number" then return "未记录" end
    local n = math.max(0, math.floor(seconds))
    if n >= 86400 then return ("%d天 %d小时"):format(math.floor(n / 86400), math.floor(n / 3600) % 24) end
    if n >= 3600 then return ("%d小时 %d分"):format(math.floor(n / 3600), math.floor(n / 60) % 60) end
    if n >= 60 then return ("%d分 %d秒"):format(math.floor(n / 60), n % 60) end
    return ("%d秒"):format(n)
end

local function Remaining(stamp)
    if type(stamp) ~= "number" then return "未记录" end
    local left = stamp - (GetServerTime and GetServerTime() or time())
    return left > 0 and Duration(left) or "可用"
end

local function Add(rows, name, content, status, detail, link)
    rows[#rows + 1] = {values={name, content or "", status or ""}, detail=detail, link=link}
end

local function SortedKeys(data)
    local keys = {}
    for key in pairs(data or {}) do keys[#keys + 1] = key end
    table.sort(keys, function(a, b)
        if type(a) == "number" and type(b) == "number" then return a < b end
        return tostring(a) < tostring(b)
    end)
    return keys
end

local detailFields = {
    expires="到期", at="记录时间", name="名称", rank="等级", maximum="上限", count="数量",
    sender="发件人", recipient="收件人", subject="主题", items="物品", money="金币",
    paid="给出金币", received="收到金币", partner="交易对象", outgoing="给出", incoming="收到",
    encounters="首领", defeated="已击败", difficulty="难度", progress="进度", bosses="首领总数",
}
local function AddDetails(rows, data)
    for _, key in ipairs(SortedKeys(data)) do
        local value = data[key]
        local title = detailFields[key] or tostring(key)
        if type(value) == "table" then
            local size = #SortedKeys(value)
            Add(rows, title, ("%d 项  ›"):format(size), "", value)
        elseif type(value) ~= "nil" then
            if type(value) == "number" and (key == "at" or key == "expires") then value = When(value)
            elseif type(value) == "boolean" then value = value and "是" or "否" end
            local link = type(value) == "string" and value:find("|Hitem:", 1, true) and value or nil
            Add(rows, title, tostring(value), "", nil, link)
        end
    end
end

local function ItemMetadata(query)
    local get = C_Item.GetItemInfo or GetItemInfo
    if not get then return {} end
    local name, link, quality, level, required, category, subtype, _, loc, icon, _, class = get(query)
    local slot = loc and loc ~= "" and _G[loc] or nil
    local model = subtype and subtype ~= "" and subtype ~= category and subtype or nil
    if class == Enum.ItemClass.Armor and (loc == "INVTYPE_FINGER" or loc == "INVTYPE_NECK") then
        model = slot or model
    end
    if name and C_Item.GetDetailedItemLevelInfo then level = C_Item.GetDetailedItemLevelInfo(query) or level end
    return {name=name, link=link, quality=quality, level=level, required=required, category=category,
        model=model or slot, slot=slot, icon=icon}
end

local function ItemName(item)
    local data = ItemMetadata(item.link or item.id)
    return data.name or "物品 #" .. item.id, data.link or item.link
end

local function ItemRows(rows, role, selectedSource)
    local snapshots, missing = {}, {}
    local sources = selectedSource == "全部来源" and module.inventorySources or {selectedSource}
    local metadata = {}
    for _, source in ipairs(sources) do
        local snapshot = module.GetItems(role, source)
        if snapshot then
            snapshots[#snapshots + 1] = source .. "：" .. When(snapshot.at)
            for _, item in ipairs(snapshot.items or {}) do
                local query = item.link or item.id
                local data = metadata[query]
                if not data then data = ItemMetadata(query); metadata[query] = data end
                local name = data.name or "物品 #" .. item.id
                rows[#rows + 1] = {values={item.count > 1 and (name .. " ×" .. item.count) or name,
                    data.category, data.model, data.slot, data.required, data.level, item.cod and "邮箱（付款）" or source},
                    id=item.id, link=data.link or item.link, icon=data.icon, quality=data.quality}
            end
        else
            missing[#missing + 1] = source
        end
    end
    if #missing > 0 then snapshots[#snapshots + 1] = "未采集：" .. table.concat(missing, "、") end
    return table.concat(snapshots, "  ·  ")
end

local function AddSkills(rows, encoded)
    for _, name, rank, limit in (encoded or ""):gmatch("(%d+)|([^|;]+)|(%d+)|(%d+)") do
        Add(rows, name, rank .. "/" .. limit, "", nil, nil)
    end
end

local function AllProfessionRows(rows, characters)
    for _, key in ipairs(SortedKeys(characters)) do
        local role = characters[key]
        if not role.hidden then
            local skills, cooldowns = {}, {}
            AddSkills(skills, role.professions)
            AddSkills(skills, role.secondarySkills)
            for _, id in ipairs(SortedKeys(role.cooldowns)) do
                local cd = role.cooldowns[id]
                local profession = cd.profession or ""
                cooldowns[profession] = cooldowns[profession] or {}
                table.insert(cooldowns[profession], (cd.name or "法术 #" .. id) .. " " .. Remaining(cd.expires))
            end
            local name = role.name .. " · " .. role.realm
            if #skills == 0 and not next(cooldowns) then Add(rows, name, role.professions and "无" or "未采集") end
            for _, skill in ipairs(skills) do
                local profession = skill.values[1]
                Add(rows, name, profession .. " " .. skill.values[2], table.concat(cooldowns[profession] or {}, "、"))
                cooldowns[profession] = nil
            end
            for _, profession in ipairs(SortedKeys(cooldowns)) do
                Add(rows, name, profession, table.concat(cooldowns[profession], "、"))
            end
        end
    end
end

local function MailRows(rows, records, direction)
    for _, record in ipairs(records or {}) do
        local party = record.recipient or record.sender or "—"
        local title = record.subject or "无主题"
        local summary = ("%s · %s · %s 附件"):format(direction, party, #(record.items or {}))
        if (record.cod or 0) > 0 then summary = summary .. " · 付款 " .. Amount(record.cod) end
        Add(rows, title, summary, When(record.at), record)
    end
end

local function BuildInfo(rows, role, section)
    local db = module.Database()
    if section == "角色概要" and role then
        local class = role.classId and GetClassInfo and GetClassInfo(role.classId)
        Add(rows, "角色", role.name, role.realm)
        Add(rows, "职业", class or role.classId, role.level and (role.level .. " 级"))
        Add(rows, "种族与阵营", role.race, role.faction == "Horde" and "部落" or role.faction == "Alliance" and "联盟" or "")
        Add(rows, "装备等级", role.itemLevel)
        Add(rows, "炉石位置", role.bindLocation)
        Add(rows, "空余背包格", role.freeBagSlots and role.freeBagSlots >= 0 and role.freeBagSlots or nil)
    elseif section == "专业" and role then
        AddSkills(rows, role.professions)
        AddSkills(rows, role.secondarySkills)
        for _, id in ipairs(SortedKeys(role.cooldowns)) do
            local cd = role.cooldowns[id]
            Add(rows, cd.name or "法术 #" .. id, cd.profession, Remaining(cd.expires))
        end
    elseif section == "天赋" and role then
        for _, tree in ipairs(role.talents or {}) do
            Add(rows, tree.name, "已分配 " .. (tree.spent or 0) .. " 点", "", tree.entries)
            for _, talent in ipairs(tree.entries) do
                Add(rows, talent.name, talent.rank .. "/" .. (talent.maximum or talent.rank), tree.name)
            end
        end
    elseif section == "货币" and role then
        Add(rows, "金币", Amount(role.money))
        for _, name in ipairs(SortedKeys(role.currency)) do
            local item = role.currency[name]
            Add(rows, name, item.count, item.maximum and item.maximum > 0 and ("上限 " .. item.maximum) or "")
        end
    elseif section == "副本" and role then
        for _, instance in ipairs(role.instances or {}) do
            local progress = ("%s %s/%s"):format(instance.difficulty or "", instance.progress or "?", instance.bosses or "?")
            Add(rows, instance.name, progress, Remaining(instance.expires), instance)
        end
    elseif section == "邮件" and role then
        local inbox = role.inventory and role.inventory["邮箱"]
        MailRows(rows, inbox and inbox.details, "收件箱")
        MailRows(rows, role.sentMail, "已发送")
        MailRows(rows, role.receivedMail, "已领取")
    elseif section == "交易" and role then
        for _, trade in ipairs(role.trades or {}) do
            Add(rows, trade.partner, ("给出 %d 件 · 收到 %d 件"):format(#trade.outgoing, #trade.incoming), When(trade.at), trade)
        end
    elseif section == "拍卖" then
        for _, auction in ipairs(role and role.auctions or {}) do
            local name, link = ItemName(auction)
            Add(rows, name, Amount(auction.price), "我的拍卖", auction, link)
        end
        for _, id in ipairs(SortedKeys(db.auctionPrices)) do
            local history = db.auctionPrices[id]
            local latest = history[#history]
            if latest then
                local name, link = ItemName({id=id, link=latest.link})
                Add(rows, name, Amount(latest.price), When(latest.at), history, link)
            end
        end
    elseif section == "时光徽章" then
        for _, entry in ipairs(db.tokenPrices) do Add(rows, "时光徽章", Amount(entry.price), When(entry.at)) end
    elseif section == "游戏时间" and role then
        local played = role.played or {}
        Add(rows, "总游戏时间", Duration(played[1]))
        Add(rows, "当前等级游戏时间", Duration(played[2]))
    end
end

local panel
function module.BuildSettings(parent)
    panel = CreateFrame("Frame", nil, parent)
    panel:SetAllPoints(parent)
    panel:SetScript("OnShow", function(frame)
        frame:SetScript("OnShow", nil)
        module.BuildCharacterView(frame)
    end)
    return panel
end

function module.BuildCharacterView(frame)
    local state = {section="物品", source="全部来源", category="", model="", slot="",
        sort=1, descending=false}
    local rows, columns, headers, Render, Reload = {}, itemColumns, {}
    local trail = {}
    local pendingItemInfo

    local function SelectMenu(label, x, y, width, setup)
        local menu = CreateFrame("DropdownButton", nil, frame, "WowStyle1DropdownTemplate")
        menu:SetPoint("TOPLEFT", frame, "TOPLEFT", x, y)
        menu:SetSize(width, 24)
        menu:SetDefaultText(label)
        menu:SetupMenu(function(_, root)
            root:SetScrollMode(280)
            setup(root)
        end)
        return menu
    end
    local function Options(root, key, choices, refresh)
        for _, choice in ipairs(choices) do
            local value, label = choice[1], choice[2]
            root:CreateRadio(label, function() return state[key] == value end, function()
                state[key] = value
                refresh()
            end)
        end
    end
    local function ResetView()
        state.sort, state.descending = 1, false
        state.category, state.model, state.slot = "", "", ""
        trail = {}
        Reload(true)
    end

    local roleMenu = SelectMenu("选择角色", 9, -7, 214, function(root)
        local characters = module.Database().characters
        local choices = {}
        if state.section == "专业" then choices[#choices + 1] = {false, "所有角色"} end
        for _, key in ipairs(SortedKeys(characters)) do
            local role = characters[key]
            if not role.hidden then choices[#choices + 1] = {key, role.name .. " · " .. role.realm} end
        end
        Options(root, "role", choices, ResetView)
    end)
    local sectionMenu = SelectMenu("物品", 230, -7, 135, function(root)
        local choices = {}
        for _, section in ipairs(sections) do choices[#choices + 1] = {section, section} end
        Options(root, "section", choices, function()
            if state.section == "专业" then state.role = false end
            ResetView()
        end)
    end)
    local sourceMenu = SelectMenu("全部来源", 9, -39, 121, function(root)
        local choices = {}
        for _, source in ipairs(sourceOptions) do choices[#choices + 1] = {source, source} end
        Options(root, "source", choices, function() Reload(true) end)
    end)
    local function FilterMenu(title, x, key, column)
        return SelectMenu(title, x, -39, 118, function(root)
            local choices, seen = {{"",title}}, {}
            for _, row in ipairs(rows) do
                local name = row.values[column]
                if name then seen[name] = true end
            end
            for _, name in ipairs(SortedKeys(seen)) do choices[#choices + 1] = {name,name} end
            Options(root, key, choices, function() Render(true) end)
        end)
    end
    local categoryMenu = FilterMenu("全部种类", 136, "category", 2)
    local modelMenu = FilterMenu("全部型号", 260, "model", 3)
    local slotMenu = FilterMenu("全部部位", 384, "slot", 4)
    local function Button(label, x, script)
        local button = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
        button:SetPoint("TOPLEFT", frame, "TOPLEFT", x, -39)
        button:SetSize(110, 24)
        button:SetText(label)
        button:SetScript("OnClick", script)
        return button
    end
    local refresh = Button("读取当前角色", 9, function() module.Request(state.section) end)
    local back = Button("返回上一级", 184, function() table.remove(trail); Reload(true) end)
    local search = CreateFrame("EditBox", nil, frame, "SearchBoxTemplate")
    search:SetAutoFocus(false)
    search:SetPoint("TOPLEFT", frame, "TOPLEFT", 382, -7)
    search:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -12, -7)
    search:SetHeight(24)
    search:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    search:SetScript("OnTextChanged", function(self)
        SearchBoxTemplate_OnTextChanged(self)
        if Render then Render(true) end
    end)

    local status = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    status:SetPoint("BOTTOMLEFT", 9, 8)
    status:SetPoint("BOTTOMRIGHT", -9, 8)
    status:SetJustifyH("LEFT")
    status:SetWordWrap(false)
    local empty = frame:CreateFontString(nil, "ARTWORK", "GameFontDisable")
    empty:SetPoint("CENTER")
    empty:SetText("没有可显示的记录")

    local scroll = CreateFrame("Frame", nil, frame, "WowScrollBoxList")
    scroll:SetPoint("TOPLEFT", 10, -98)
    scroll:SetPoint("BOTTOMRIGHT", -25, 28)
    local bar = CreateFrame("EventFrame", nil, frame, "MinimalScrollBar")
    bar:SetPoint("TOPLEFT", scroll, "TOPRIGHT", 4, 0)
    bar:SetPoint("BOTTOMLEFT", scroll, "BOTTOMRIGHT", 4, 0)
    local view = CreateScrollBoxListLinearView()
    view:SetElementExtent(24)
    ScrollUtil.InitScrollBoxListWithScrollBar(scroll, bar, view)

    local function CellPositions(row)
        local width, offset = math.max(1, row:GetWidth()), 0
        for index, cell in ipairs(row.cells) do
            local column = columns[index]
            cell:SetShown(column ~= nil)
            if column then
                local inset = row.item and row.item.icon and index == 1 and 23 or 4
                local size = width * column[2] / 100
                cell:SetPoint("LEFT", row, "LEFT", offset + inset, 0)
                cell:SetWidth(math.max(1, size - inset - 4))
                offset = offset + size
            end
        end
    end
    view:SetElementInitializer("Button", function(row, item)
        if not row.cells then
            row.cells = {}
            row:SetHighlightTexture("Interface/Buttons/UI-Listbox-Highlight2")
            row.icon = row:CreateTexture(nil, "ARTWORK")
            row.icon:SetPoint("LEFT", 2, 0)
            row.icon:SetSize(18, 18)
            for index = 1, #itemColumns do
                local cell = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
                cell:SetJustifyH("LEFT")
                cell:SetWordWrap(false)
                row.cells[index] = cell
            end
            row:SetScript("OnSizeChanged", CellPositions)
            row:SetScript("OnEnter", function(self)
                local link = self.item and self.item.link
                if not link then return end
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:SetHyperlink(link)
                GameTooltip:Show()
            end)
            local function HideTooltip(self) if GameTooltip:IsOwned(self) then GameTooltip:Hide() end end
            row:SetScript("OnLeave", HideTooltip)
            row:SetScript("OnHide", HideTooltip)
            row:SetScript("OnClick", function(self)
                if self.item.link and IsShiftKeyDown() then
                    local insert = ChatFrameUtil and ChatFrameUtil.InsertLink or ChatEdit_InsertLink
                    if insert then insert(self.item.link) end
                elseif self.item.action then self.item.action()
                elseif self.item.detail then
                    trail[#trail + 1] = self.item.detail
                    Reload(true)
                end
            end)
        end
        row.item = item
        row.icon:SetTexture(item.icon)
        row.icon:SetShown(item.icon ~= nil)
        for i, cell in ipairs(row.cells) do
            local value = item.values[i]
            cell:SetText(value ~= nil and value ~= "" and tostring(value) or "—")
            local color = i == 1 and item.quality and ITEM_QUALITY_COLORS[item.quality]
            if color then cell:SetTextColor(color.r, color.g, color.b) else cell:SetTextColor(1, 1, 1) end
        end
        CellPositions(row)
    end)

    local function LayoutHeaders()
        local width, offset = math.max(1, frame:GetWidth() - 35), 0
        for index, header in ipairs(headers) do
            local column = columns[index]
            header:SetShown(column ~= nil)
            if column then
                local size = width * column[2] / 100
                header:SetPoint("TOPLEFT", frame, "TOPLEFT", 10 + offset, -70)
                header:SetSize(math.max(1, size - 2), 24)
                header:SetText(column[1] .. (state.sort == index and (state.descending and " ↓" or " ↑") or ""))
                offset = offset + size
            end
        end
    end
    for index = 1, #itemColumns do
        local header = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
        header:SetNormalFontObject(GameFontNormalSmall)
        headers[index] = header
        header:SetScript("OnClick", function()
            if state.sort == index then state.descending = not state.descending
            else state.sort, state.descending = index, false end
            Render(true)
        end)
    end
    frame:SetScript("OnSizeChanged", LayoutHeaders)

    Render = function(resetScroll)
        local query = (search:GetText() or ""):match("^%s*(.-)%s*$"):lower()
        local filtered = {}
        local itemPage = columns == itemColumns
        for index, row in ipairs(rows) do
            local matches = query == "" or row.id and tostring(row.id) == query
            if not matches then
                for _, value in pairs(row.values) do
                    if tostring(value):lower():find(query, 1, true) then matches = true; break end
                end
            end
            if matches and (not itemPage or ((state.category == "" or row.values[2] == state.category)
                and (state.model == "" or row.values[3] == state.model) and (state.slot == "" or row.values[4] == state.slot))) then
                row.index = index
                filtered[#filtered + 1] = row
            end
        end
        table.sort(filtered, function(a, b)
            local x, y = a.values[state.sort], b.values[state.sort]
            if x == y then return a.index < b.index end
            if x == nil then return false end
            if y == nil then return true end
            if type(x) ~= type(y) then
                if state.descending then return type(x) == "string" end
                return type(x) == "number"
            end
            if state.descending then return x > y end
            return x < y
        end)
        local provider = CreateDataProvider()
        for _, row in ipairs(filtered) do provider:Insert(row) end
        scroll:SetDataProvider(provider, ScrollBoxConstants.RetainScrollPosition)
        if resetScroll then scroll:ScrollToBegin(true) end
        empty:SetShown(#filtered == 0)
        status:SetText(("%d / %d 条%s"):format(#filtered, #rows, state.note and ("  ·  " .. state.note) or ""))
        LayoutHeaders()
    end

    Reload = function(resetScroll)
        local db = module.Database()
        local role = state.role and db.characters[state.role]
        local allProfessions = state.section == "专业" and state.role == false
        if not allProfessions and (not role or role.hidden) then
            state.role = module.CurrentKey()
            role = state.role and db.characters[state.role]
            if not role or role.hidden then
                state.role, role = nil, nil
                for _, key in ipairs(SortedKeys(db.characters)) do
                    if not db.characters[key].hidden then state.role, role = key, db.characters[key]; break end
                end
            end
        end
        roleMenu:SetDefaultText(allProfessions and "所有角色" or role and (role.name .. " · " .. role.realm) or "选择角色")
        sectionMenu:SetDefaultText(state.section)
        rows, state.note = {}, nil
        local itemPage = #trail == 0 and (state.section == "物品" or state.section == "装备")
        columns = itemPage and itemColumns or allProfessions and professionColumns or infoColumns
        if state.sort > #columns then state.sort, state.descending = 1, false end
        sourceMenu:SetShown(itemPage and state.section == "物品")
        categoryMenu:SetShown(itemPage)
        modelMenu:SetShown(itemPage)
        slotMenu:SetShown(itemPage)
        back:SetShown(#trail > 0)
        refresh:SetShown(#trail == 0 and (state.section == "游戏时间" or state.section == "副本" or state.section == "时光徽章"))
        refresh:SetEnabled(state.section == "时光徽章" or state.role == module.CurrentKey())
        if #trail > 0 then
            AddDetails(rows, trail[#trail])
        elseif itemPage and role then
            state.note = ItemRows(rows, role, state.section == "装备" and "装备" or state.source)
        elseif allProfessions then
            AllProfessionRows(rows, db.characters)
        elseif state.section == "管理角色" then
            for _, key in ipairs(SortedKeys(db.characters)) do
                local record = db.characters[key]
                Add(rows, record.name, record.realm, record.hidden and "已隐藏 · 点击显示" or "可见 · 点击隐藏")
                rows[#rows].action = function() record.hidden = not record.hidden; Reload(false) end
            end
        else
            BuildInfo(rows, role, state.section)
        end
        Render(resetScroll)
    end
    frame:RegisterEvent("GET_ITEM_INFO_RECEIVED")
    frame:SetScript("OnEvent", function(self, _, _, success)
        if self:IsVisible() and success then pendingItemInfo = true end
    end)
    frame:SetScript("OnShow", function() Reload(false) end)
    frame:SetScript("OnHide", function() search:ClearFocus() end)
    frame.RefreshCharacterView = function()
        local now = math.floor(GetTime() / 30)
        if pendingItemInfo or module.ConsumeChanges()
            or (state.section == "专业" or state.section == "副本") and now ~= state.minute then
            pendingItemInfo, state.minute = false, now
            Reload(false)
        end
    end
    Reload(true)
end

function module.RefreshSettings()
    if panel and panel:IsVisible() and panel.RefreshCharacterView then panel.RefreshCharacterView() end
end
