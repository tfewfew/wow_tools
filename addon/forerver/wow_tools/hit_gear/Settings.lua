local module = WoWTools.modules.hit_gear
local character = WoWTools.modules.character_info
local style = character.panelStyle

local locations = {
    [1]="INVTYPE_HEAD", [2]="INVTYPE_NECK", [3]="INVTYPE_SHOULDER", [4]="INVTYPE_BODY",
    [5]="INVTYPE_CHEST", [6]="INVTYPE_WAIST", [7]="INVTYPE_LEGS", [8]="INVTYPE_FEET",
    [9]="INVTYPE_WRIST", [10]="INVTYPE_HAND", [11]="INVTYPE_FINGER", [12]="INVTYPE_TRINKET",
    [13]="INVTYPE_WEAPON", [14]="INVTYPE_SHIELD", [15]="INVTYPE_RANGED", [16]="INVTYPE_CLOAK",
    [17]="INVTYPE_2HWEAPON", [19]="INVTYPE_TABARD", [20]="INVTYPE_ROBE", [21]="INVTYPE_WEAPONMAINHAND",
    [22]="INVTYPE_WEAPONOFFHAND", [23]="INVTYPE_HOLDABLE", [25]="INVTYPE_THROWN",
    [26]="INVTYPE_RANGEDRIGHT", [28]="INVTYPE_RELIC",
}

local columns = {
    {"装备名称", "name", .175}, {"种类", "category", .065}, {"型号", "model", .085},
    {"部位", "slot", .072}, {"需求等级", "required", .064}, {"命中", "hit", .087},
    {"其他属性及效果", "attributes", .225}, {"获取方式", "source", .227},
}
local searchKeys = {"name", "category", "model", "slot", "hit", "attributes", "source"}
local statusOrder = {["当前可获取"]=1, ["首批团本相关"]=2, ["配方来源待核"]=3, ["来源待核"]=4,
    ["经典来源参考"]=5, ["旧军衔记录"]=6, ["旧版或旧团本"]=7}

local function ReadCatalog()
    local rows = {}
    for _, data in ipairs(module.catalog) do
        local id, name, class, subclass, inventory, required, quality, icon, model, slot, rating,
            hitEffect, attributes, source, status, classes, faction = unpack(data)
        local weapon = class == 2
        local hit = rating > 0 and ("+%g 等级"):format(rating) or hitEffect
        if rating > 0 and hitEffect ~= "" then hit = hit .. "\n" .. hitEffect end
        rows[#rows + 1] = {
            id=id, name=name, category=weapon and "武器" or "护甲", model=model, slot=slot, required=required,
            quality=quality, icon=icon, hit=hit, rating=rating, attributes=attributes, source=source, status=status,
            classes=classes, faction=faction, weapon=weapon,
            equipment={subclass=subclass, equipLocation=locations[inventory]},
        }
    end
    return rows
end

local function Usable(entry, classFile, classID, faction)
    if not classID or not classFile then return false end
    if entry.faction ~= "" and entry.faction ~= faction then return false end
    if entry.classes ~= "" and not entry.classes:find("/" .. classID .. "/", 1, true) then return false end
    return character.CanEquipItemType(entry.equipment, entry.weapon, classFile)
end

local function MatchesText(entry, query)
    if query == "" or tostring(entry.id) == query then return true end
    for _, key in ipairs(searchKeys) do
        if entry[key]:lower():find(query, 1, true) then return true end
    end
    return false
end

local function ItemStatus(entry)
    return entry.status == "当前可获取" and entry.source or entry.status .. " · " .. entry.source
end

local function HideTooltip(row)
    if GameTooltip:IsOwned(row) then GameTooltip:Hide() end
end

local function ShowTooltip(row)
    local entry = row.entry
    if not entry then return end
    local tooltip = style.BeginItemTooltip(row)
    if not tooltip then return end
    local link = "item:" .. entry.id
    local getItemInfo = C_Item and C_Item.GetItemInfo or GetItemInfo
    if getItemInfo and getItemInfo(entry.id) then
        tooltip:SetHyperlink(link)
    else
        tooltip:SetText(entry.name)
        tooltip:AddLine(entry.required > 0 and ("需求等级 %d"):format(entry.required) or "物品无等级门槛", 1, 1, 1)
        tooltip:AddLine(entry.attributes ~= "" and entry.attributes or "—", 1, 1, 1, true)
    end
    tooltip:AddLine("命中：" .. entry.hit, .35, .9, .55, true)
    tooltip:AddLine("获取：" .. ItemStatus(entry), 1, .83, .25, true)
    tooltip:AddLine(("物品 ID：%d"):format(entry.id), .6, .6, .6)
    style.ShowItemTooltip()
end

local function ColumnWidths(width, callback)
    local left = 0
    for index, column in ipairs(columns) do
        local size = math.max(1, width * column[3])
        callback(index, left, size)
        left = left + size
    end
end

local function LayoutRow(row)
    ColumnWidths(row:GetWidth(), function(index, left, width)
        local cell, inset = row.cells[index], index == 1 and 32 or 5
        cell:ClearAllPoints()
        cell:SetPoint("TOPLEFT", row, "TOPLEFT", left + inset, -3)
        cell:SetSize(math.max(1, width - inset - 4), 42)
    end)
end

local function BuildRow(row, entry)
    if row.entry ~= entry then HideTooltip(row) end
    row.entry = entry
    if not row.cells then
        row.cells = {}
        row.icon = row:CreateTexture(nil, "ARTWORK")
        row.icon:SetSize(23, 23)
        row.icon:SetPoint("LEFT", 4, 0)
        row:SetHighlightTexture("Interface/Buttons/UI-Listbox-Highlight2.blp")
        for index = 1, #columns do
            local cell = style.Font(row, 13, false, true)
            cell:SetJustifyH("LEFT")
            cell:SetJustifyV("MIDDLE")
            cell:SetWordWrap(index >= 6)
            row.cells[index] = cell
        end
        row:SetScript("OnEnter", ShowTooltip)
        row:SetScript("OnLeave", HideTooltip)
        row:SetScript("OnSizeChanged", LayoutRow)
        row:HookScript("OnHide", HideTooltip)
    end
    row.icon:SetTexture(entry.icon ~= 0 and entry.icon or 134400)
    local color = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[entry.quality]
    row.cells[1]:SetTextColor(color and color.r or 1, color and color.g or 1, color and color.b or 1)
    for index, column in ipairs(columns) do
        local value = entry[column[2]]
        if column[2] == "required" and value == 0 then value = "—" end
        if column[2] == "source" then value = ItemStatus(entry) end
        row.cells[index]:SetText(value ~= "" and value or "—")
    end
    LayoutRow(row)
end

local function BuildPage(page)
    local rows, Render
    local headers, filterButtons = {}, {}
    local state = {descending=false, usable=false}

    local search = CreateFrame("EditBox", nil, page, "InputBoxTemplate")
    search:SetPoint("TOPLEFT", page, "TOPLEFT", 15, -10)
    search:SetSize(210, 24)
    search:SetAutoFocus(false)
    search:SetScript("OnEscapePressed", search.ClearFocus)
    search:SetScript("OnEnterPressed", search.ClearFocus)
    local hint = style.Font(page, 12, false, true)
    hint:SetPoint("LEFT", search, "LEFT", 4, 0)
    hint:SetTextColor(.65, .65, .65)
    hint:SetText("搜索装备、物品 ID 或来源")

    local function Filter(key, title, left, top, width, choices)
        local button = style.Dropdown(page, title, function(root)
            local function Select(value, label)
                root:CreateRadio(label, function() return state[key] == value end, function()
                    state[key] = value
                    if key == "category" then state.model = nil end
                    Render(true)
                end)
            end
            Select(nil, title)
            for _, value in ipairs(choices()) do Select(value, value) end
        end)
        button:SetPoint("TOPLEFT", page, "TOPLEFT", left, top)
        button:SetSize(width, 24)
        filterButtons[key] = {button=button, title=title}
    end

    local function Choices(key)
        local values, seen = {}, {}
        for _, row in ipairs(rows or {}) do
            local value = row[key]
            if not seen[value] and (key ~= "model" or not state.category or row.category == state.category) then
                seen[value] = true
                values[#values + 1] = value
            end
        end
        table.sort(values)
        return values
    end

    Filter("category", "全部种类", 242, -10, 103, function() return Choices("category") end)
    Filter("model", "全部型号", 353, -10, 113, function() return Choices("model") end)
    Filter("slot", "全部部位", 474, -10, 106, function() return Choices("slot") end)
    Filter("status", "全部获取状态", 12, -39, 129, function() return Choices("status") end)
    Filter("level", "全部等级", 149, -39, 112, function() return {"当前等级"} end)

    local wearable = style.Button(page, "我能用的", function()
        state.usable = not state.usable
        Render(true)
    end)
    wearable:SetPoint("TOPLEFT", page, "TOPLEFT", 269, -39)
    wearable:SetSize(105, 24)
    local clear = style.Button(page, "清除筛选", function()
        state.category, state.model, state.slot, state.status, state.level, state.usable = nil, nil, nil, nil, nil, false
        search:SetText("")
        search:ClearFocus()
        Render(true)
    end)
    clear:SetPoint("TOPLEFT", page, "TOPLEFT", 382, -39)
    clear:SetSize(100, 24)

    local legend = style.Font(page, 12, false, true)
    legend:SetPoint("TOPLEFT", page, "TOPLEFT", 13, -72)
    legend:SetText("10 命中等级 = 1% 命中　　我能用的按当前职业与阵营筛选，需求等级可另外筛选。")
    local count = style.Font(page, 12, false, true)
    count:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", 13, 10)
    local version = style.Font(page, 12, false, true)
    version:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", -13, 10)
    version:SetText("无限服数据 " .. module.build)

    local listFrame = CreateFrame("Frame", nil, page)
    listFrame:SetPoint("TOPLEFT", 8, -116)
    listFrame:SetPoint("BOTTOMRIGHT", -8, 31)
    local list = style.List(listFrame, 48, BuildRow)
    local empty = style.Font(page, 14, false, true)
    empty:SetPoint("CENTER")
    empty:SetText("没有符合筛选条件的装备")
    empty:Hide()

    local function PositionHeaders()
        ColumnWidths(list:GetWidth(), function(index, left, width)
            local header, column = headers[index], columns[index]
            header:ClearAllPoints()
            header:SetPoint("TOPLEFT", page, "TOPLEFT", 9 + left, -88)
            header:SetSize(math.max(1, width - 2), 24)
            header:SetText(column[1] .. (state.sort == column[2] and (state.descending and " ↓" or " ↑") or ""))
        end)
    end

    for index, column in ipairs(columns) do
        local key = column[2]
        headers[index] = style.Button(page, column[1], function()
            if state.sort == key then state.descending = not state.descending
            else state.sort, state.descending = key, key == "hit" end
            Render(true)
        end)
    end
    list:SetScript("OnSizeChanged", PositionHeaders)

    Render = function(resetScroll)
        if not rows then rows = ReadCatalog() end
        local query = (search:GetText() or ""):match("^%s*(.-)%s*$"):lower()
        local _, classFile, classID = UnitClass("player")
        local faction = UnitFactionGroup("player")
        local level = UnitLevel("player")
        local filtered = {}
        for _, entry in ipairs(rows) do
            if (not state.category or entry.category == state.category)
                and (not state.model or entry.model == state.model)
                and (not state.slot or entry.slot == state.slot)
                and (not state.status or entry.status == state.status)
                and (not state.level or (level and entry.required <= level))
                and (not state.usable or Usable(entry, classFile, classID, faction))
                and MatchesText(entry, query) then
                filtered[#filtered + 1] = entry
            end
        end
        table.sort(filtered, function(a, b)
            if not state.sort then
                if a.status ~= b.status then return statusOrder[a.status] < statusOrder[b.status] end
                if a.required ~= b.required then return a.required < b.required end
                return a.id < b.id
            end
            local key = state.sort == "hit" and "rating" or state.sort
            local left, right = a[key], b[key]
            if left == right then return a.id < b.id end
            if state.descending then return left > right end
            return left < right
        end)
        for key, filter in pairs(filterButtons) do filter.button:SetDefaultText(state[key] or filter.title) end
        wearable:SetSelected(state.usable)
        style.Populate(list, filtered)
        if resetScroll then list:ScrollToBegin(true) end
        empty:SetShown(#filtered == 0)
        hint:SetShown(query == "")
        count:SetText(("%d / %d 件"):format(#filtered, #rows))
        PositionHeaders()
    end

    search:SetScript("OnTextChanged", function() if page:IsVisible() then Render(true) end end)
    page:SetScript("OnEvent", function() if state.level then Render(false) end end)
    return Render
end

function module.BuildSettings(parent)
    local page = style.Frame(parent)
    page:SetAllPoints(parent)
    local refresh
    page:SetScript("OnShow", function(self)
        if not refresh then refresh = BuildPage(self) end
        self:RegisterEvent("PLAYER_LEVEL_UP")
        refresh(false)
    end)
    page:SetScript("OnHide", function(self) self:UnregisterEvent("PLAYER_LEVEL_UP") end)
    return page
end
