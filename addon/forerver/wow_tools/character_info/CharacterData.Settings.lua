local module = WoWTools.modules.character_info
local style = module.panelStyle
local sections = {
    {"总览", "总览"}, {"副本", INSTANCE or "副本"},
    {"货币", CURRENCY or "货币"}, {"物品", ITEMS or "物品"}, {"全局物品", "全局\n物品"},
    {"专业材料", "专业\n材料"},
    {"所有专业", "所有\n专业"},
    {"邮件", BUTTON_LAG_MAIL or "邮件"},
    {"交易", TRADE or "交易"}, {"拍卖", AUCTIONS or "拍卖"}, {"时光徽章", ITEM_QUALITY8_DESC or "时光徽章"},
    {"游戏时间", (GAME or "游戏") .. "\n时间"}, {"管理角色", (CHAT_MODERATE or "管理") .. "\n" .. (CHARACTER or "角色")},
}
local itemColumns = {{"物品名称", 29}, {"种类", 11}, {"型号", 14}, {"物品部位", 12},
    {"需求等级", 10}, {"物品等级", 10}, {"来源", 14}}
local globalItemColumns = {{"物品名称", 24}, {"种类", 10}, {"型号", 12}, {"物品部位", 10},
    {"需求等级", 8}, {"物品等级", 8}, {"数量", 7}, {"来源", 21}}
local materialColumns = {{"名称", 34}, {"数量", 10}, {"持有人", 56}}
local recipeColumns = {{"配方名称", 34}, {"专业", 16}, {"制作角色", 50}}
local overviewColumns = {{"角色", 16}, {"当前经验", 8}, {"双倍经验", 8}, {"强化休息", 8},
    {"金币", 11}, {"专业", 14}, {"专业CD", 13}, {"所处位置", 11}, {"炉石绑定位置", 11}}
local overviewMoneyColumn = 5
local columnCount = math.max(#overviewColumns, #globalItemColumns)
local infoColumns = {{"项目", 28}, {"内容", 46}, {"状态 / 时间", 26}}
local sourceOptions = {"所有物品", "银行", "背包", "邮箱", "装备", "天赋"}
local dateFormat = "%Y-%m-%d %H:%M"

local function When(stamp)
    return type(stamp) == "number" and stamp > 0 and date(dateFormat, stamp) or ""
end

local function Amount(value)
    return type(value) == "number" and value >= 0 and GetMoneyString(value) or ""
end

local function CreateOverviewMoney(row, cell)
    local money = CreateFrame("Frame", nil, row)
    money:SetPoint("LEFT", cell, "LEFT")
    money:SetPoint("RIGHT", cell, "RIGHT")
    money:SetHeight(18)

    local silverIcon = money:CreateTexture(nil, "ARTWORK")
    silverIcon:SetTexture("Interface/MoneyFrame/UI-SilverIcon")
    silverIcon:SetSize(14, 14)
    silverIcon:SetPoint("RIGHT")
    local silver = style.Font(money, 14, true, true)
    silver:SetPoint("RIGHT", silverIcon, "LEFT", -2, 0)
    silver:SetWidth(20)
    silver:SetJustifyH("RIGHT")
    silver:SetWordWrap(false)

    local goldIcon = money:CreateTexture(nil, "ARTWORK")
    goldIcon:SetTexture("Interface/MoneyFrame/UI-GoldIcon")
    goldIcon:SetSize(14, 14)
    goldIcon:SetPoint("RIGHT", silver, "LEFT", -3, 0)
    local gold = style.Font(money, 14, true, true)
    gold:SetPoint("LEFT")
    gold:SetPoint("RIGHT", goldIcon, "LEFT", -2, 0)
    gold:SetJustifyH("RIGHT")
    gold:SetWordWrap(false)

    money.gold, money.silver = gold, silver
    return money
end

local function Duration(seconds)
    if type(seconds) ~= "number" then return "未记录" end
    local n = math.max(0, math.floor(seconds))
    if n >= 86400 then return ("%d天 %d小时"):format(math.floor(n / 86400), math.floor(n / 3600) % 24) end
    if n >= 3600 then return ("%d小时 %d分"):format(math.floor(n / 3600), math.floor(n / 60) % 60) end
    if n >= 60 then return ("%d分 %d秒"):format(math.floor(n / 60), n % 60) end
    return ("%d秒"):format(n)
end

local function ColorText(text, color)
    return color and color:WrapTextInColorCode(text) or text
end

local function CooldownText(id, cooldown, now, readyColor)
    local name = (cooldown.name or "法术 #" .. id) .. " "
    if type(cooldown.expires) ~= "number" then return name .. "未记录" end
    if cooldown.expires > now then return name .. Duration(cooldown.expires - now) end
    local text = name .. "可用"
    return text, ColorText(text, readyColor)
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
    cod="付款金额", class="职业", level="等级", location="地点", slot="格位",
    source="来源", bag="容器编号", bound="已绑定",
    locked="已锁定", extended="已延长", link="链接", price="价格", bid="出价", seconds="剩余秒数",
}
local ItemName
local function AddDetails(rows, data)
    for _, key in ipairs(SortedKeys(data)) do
        local value = data[key]
        local title = detailFields[key] or tostring(key)
        if type(value) == "table" and value.id and value.count then
            local name, link = ItemName(value)
            Add(rows, name, "×" .. value.count, "", nil, link)
        elseif type(value) == "table" then
            local size = #SortedKeys(value)
            Add(rows, title, ("%d 项  ›"):format(size), "", value)
        elseif type(value) ~= "nil" then
            if type(value) == "number" and (key == "at" or key == "expires") then value = When(value)
            elseif type(value) == "number" and (key == "money" or key == "cod" or key == "paid" or key == "received"
                or key == "price" or key == "bid") then value = Amount(value)
            elseif type(value) == "boolean" then value = value and "是" or "否" end
            local link = type(value) == "string" and value:find("|Hitem:", 1, true) and value or nil
            Add(rows, title, tostring(value), "", nil, link)
        end
    end
end

local function ItemMetadata(query)
    local get = C_Item.GetItemInfo or GetItemInfo
    if not get then return {} end
    local name, link, quality, level, required, category, subtype, _, loc, icon, _, class, subclass = get(query)
    local slot = loc and loc ~= "" and _G[loc] or nil
    local model = subtype and subtype ~= "" and subtype ~= category and subtype or nil
    if class and Enum.ItemClass and class == Enum.ItemClass.Armor and (loc == "INVTYPE_FINGER" or loc == "INVTYPE_NECK") then
        model = slot or model
    end
    if name and C_Item.GetDetailedItemLevelInfo then level = C_Item.GetDetailedItemLevelInfo(query) or level end
    return {name=name, link=link, quality=quality, level=level, required=required, category=category,
        model=model or slot, slot=slot, equipLocation=loc, class=class, subclass=subclass, icon=icon}
end

ItemName = function(item)
    local data = ItemMetadata(item.link or item.id)
    return data.name or "物品 #" .. item.id, data.link or item.link
end

local function ItemRows(rows, role, selectedSource)
    local snapshots, missing = {}, {}
    local sources = selectedSource == "所有物品" and module.inventorySources or {selectedSource}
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
                local count = item.count or 1
                rows[#rows + 1] = {values={count > 1 and (name .. " ×" .. count) or name,
                    data.category, data.model, data.slot, data.required, data.level, item.cod and "邮箱（付款）" or source},
                    id=item.id, link=data.link or item.link, icon=data.icon, quality=data.quality, source=source,
                    metadata=data}
                local entry = rows[#rows]
                entry.detail = {slot=item.slot, count=count, link=entry.link, bound=item.bound,
                    bag=item.bag, source=source}
            end
        else
            missing[#missing + 1] = source
        end
    end
    if #missing > 0 then snapshots[#snapshots + 1] = "未采集：" .. table.concat(missing, "、") end
    return table.concat(snapshots, "  ·  ")
end

local function GlobalItemRows(rows, db, selectedSource, excludeBound, upgrades)
    local keys, labels = module.CharacterLabels(db)
    local sources = selectedSource == "" and module.inventorySources or {selectedSource}
    local items, current = {}, module.CurrentKey()
    for _, key in ipairs(keys) do
        local role = db.characters[key]
        local hideBound = excludeBound or upgrades and key ~= current
        for _, source in ipairs(sources) do
            local snapshot = module.GetItems(role, source)
            for _, item in ipairs(snapshot and snapshot.items or {}) do
                local count = item.count or 1
                if count > 0 and (not hideBound or item.bound ~= true) then
                    local query = upgrades and item.link or item.id
                    local total = items[query]
                    if not total then
                        total = {id=item.id, count=0, sources={}}
                        items[query] = total
                    end
                    local label = labels[key] .. "-" .. (item.cod and "邮箱（付款）" or source)
                    total.count = total.count + count
                    total.sources[label] = (total.sources[label] or 0) + count
                    total.link = total.link or item.link
                end
            end
        end
    end

    for _, query in ipairs(SortedKeys(items)) do
        local item = items[query]
        local data = ItemMetadata(query)
        rows[#rows + 1] = {values={data.name or "物品 #" .. item.id, data.category, data.model, data.slot,
            data.required, data.level, item.count, table.concat(SortedKeys(item.sources), "、")},
            id=item.id, link=data.link or item.link, icon=data.icon, quality=data.quality,
            metadata=data, detail=item.sources}
    end
end

local function MaterialRows(rows, db)
    local materials = module.MaterialInventory(db)
    for _, id in ipairs(SortedKeys(materials)) do
        local item = materials[id]
        local material = item.material
        local holders = {}
        for _, name in ipairs(SortedKeys(item.holders)) do
            holders[#holders + 1] = name .. " ×" .. item.holders[name]
        end
        local holderText = table.concat(holders, "、")
        local name = material.name or (item.link and item.link:match("|h%[(.-)%]|h")) or ("物品 #" .. id)
        rows[#rows + 1] = {values={name, item.count, holderText},
            id=id, icon=material.icon, quality=material.quality, link=item.link,
            detail=item.holders, holders=holderText, professions=material.professions}
    end
end

local function ProfessionRows(rows, db)
    local keys, labels = module.CharacterLabels(db)
    local professions = {}
    for _, key in ipairs(keys) do
        for professionID, profession in pairs(db.characters[key].recipes or {}) do
            local recipes = professions[professionID]
            if not recipes then
                recipes = {}
                professions[professionID] = recipes
            end
            for id, recipe in pairs(profession.recipes) do
                if not recipes[id] then
                    recipes[id] = {name=recipe.name, profession=profession.name, link=recipe.link,
                        icon=recipe.icon, crafters={}}
                end
                local entry = recipes[id]
                entry.link, entry.icon = entry.link or recipe.link, entry.icon or recipe.icon
                entry.crafters[#entry.crafters + 1] = labels[key]
            end
        end
    end
    for _, recipes in pairs(professions) do
        for id, recipe in pairs(recipes) do
            local crafters = table.concat(recipe.crafters, "、")
            rows[#rows + 1] = {values={recipe.name, recipe.profession, crafters}, recipeID=id,
                link=recipe.link, icon=recipe.icon, crafters=crafters}
        end
    end
    table.sort(rows, function(a, b)
        if a.values[2] ~= b.values[2] then return a.values[2] < b.values[2] end
        if a.values[1] ~= b.values[1] then return a.values[1] < b.values[1] end
        return a.recipeID < b.recipeID
    end)
end

local function JournalRows(rows, records, direction, day)
    for index = #(records or {}), 1, -1 do
        local record = records[index]
        if not day or module.JournalDay(record.at) == day then
            local stamp = record.at and date("%H:%M", record.at) or ""
            local sides, party, note
            if not direction then
                sides = {{label="收到", items=record.incoming, money=record.received},
                    {label="交出", items=record.outgoing, money=record.paid}}
                party, note = record.partner, record.location
            else
                local outgoing = direction == "寄出"
                sides = {[outgoing and 2 or 1]={label=direction, items=record.items, money=record.money}}
                party = record.recipient or record.sender
                note = record.subject or "无主题"
                if (record.cod or 0) > 0 then note = note .. " · 付款 " .. Amount(record.cod) end
            end
            rows[#rows + 1] = {record=record, stamp=stamp, party=party, note=note, sides=sides}
        end
    end
end

local displayModes = {
    ["邮件"]={{"all","收寄件明细"},{"inbox","收件箱"},{"sent","已发送"},{"received","已领取"}},
}
local historyFields = {["邮件"]={"sentMail","receivedMail"}, ["交易"]={"trades"}}

local function Action(rows, label, description, callback)
    Add(rows, label, description, "点击操作")
    rows[#rows].action = callback
end

local function Confirm(text, callback)
    if not StaticPopupDialogs or not StaticPopup_Show then return end
    local key = "WOWTOOLS_CHARACTER_INFO_CONFIRM"
    StaticPopupDialogs[key] = StaticPopupDialogs[key] or {
        text="%s", button1=ACCEPT or "确定", button2=CANCEL or "取消", timeout=0,
        whileDead=true, hideOnEscape=true,
        OnAccept=function(_, action) action() end,
    }
    StaticPopup_Show(key, text, nil, callback)
end

local function DisplayName(role)
    return role.name .. " " .. role.realm
end

local function HistoryDays(role, section, view)
    local choices, seen = {}, {}
    local fields = historyFields[section]
    if section == "邮件" and view == "sent" then fields = {"sentMail"} end
    if section == "邮件" and view == "received" then fields = {"receivedMail"} end
    for _, field in ipairs(fields or {}) do
        for _, record in ipairs(role and role[field] or {}) do
            local day = module.JournalDay(record.at)
            if day and not seen[day] then choices[#choices + 1], seen[day] = day, true end
        end
    end
    table.sort(choices, function(a,b) return a > b end)
    return choices
end

local optionLabels = {
    {"inventoryTooltip","物品提示显示跨角色库存"},
    {"openTradeBags","交易时打开背包"},
    {"tradePartnerInfo","交易时显示对方职业和等级"},
    {"tradeNotice","发送交易结果提示"},
    {"tradeSkipFriends","好友交易免提示"},
    {"tradeSuccessOnly","仅提示成功交易"},
}

local tradeChannels = {
    {"LOCAL","仅自己可见"}, {"WHISPER","密语对方"}, {"SAY","说话"}, {"PARTY","队伍"}, {"RAID","团队"},
}

local function OptionRows(rows, refresh)
    local preferences = module.Preferences()
    Action(rows, "采集详细角色信息", preferences.recordingPaused and "已暂停" or "已开启", function()
        module.PauseRecording(not preferences.recordingPaused)
        refresh()
    end)
    for _, setting in ipairs(optionLabels) do
        local key, label = setting[1], setting[2]
        Action(rows, label, preferences[key] and "已开启" or "已关闭", function()
            preferences[key] = not preferences[key]
            refresh()
        end)
    end
    for index, option in ipairs(tradeChannels) do
        if option[1] == (preferences.tradeChannel or "LOCAL") then
            Action(rows, "交易提示频道", option[2], function()
                preferences.tradeChannel = tradeChannels[index % #tradeChannels + 1][1]
                refresh()
            end)
            break
        end
    end
end

local function ProfessionLabels(encoded)
    local labels = {}
    if type(encoded) ~= "string" then return labels end
    for _, skill in ipairs(module.ProfessionEntries(encoded)) do
        labels[#labels + 1] = ("%s %d/%d"):format(skill.name, skill.rank, skill.maximum)
    end
    return labels
end

local function OverviewRows(rows)
    local characters = module.Database().characters
    local function NumberText(value)
        return BreakUpLargeNumbers and BreakUpLargeNumbers(value) or tostring(value)
    end
    local function ExperienceText(value, maximum)
        if type(value) ~= "number" or type(maximum) ~= "number" or maximum <= 0 then return nil end
        return NumberText(value), ("%.1f%%"):format(value * 100 / maximum)
    end
    local now = GetServerTime and GetServerTime() or time()
    local online = module.CurrentKey()
    for _, key in ipairs(module.CharacterKeys()) do
        local role = characters[key]
        local money = type(role.money) == "number" and role.money >= 0 and role.money or nil
        local maximum = role.xpMaximum
        local isOnline = key == online
        local highlight = tonumber(role.level) ~= 1
        local xp, xpPercent = ExperienceText(role.xp, maximum)
        local restedAmount = module.RestedExperience(role, isOnline, now)
        local rested, restedPercent = ExperienceText(restedAmount, maximum)
        local restedColor
        if highlight and rested and restedAmount > maximum then
            -- The rested XP cap is rounded down to a whole point.
            restedColor = restedAmount >= math.floor(maximum * 1.5) and RED_FONT_COLOR or NORMAL_FONT_COLOR
        end
        local boost = module.BoostedRestRemaining(role, isOnline)
        local boostedRest = boost and (boost > 0 and Duration(boost) or "无") or "未采集"
        local boostSample = boost and boost > 0 and not isOnline and "下线时" or nil
        local cooldowns, otherCooldowns = {}, {}
        local studyCooldown, studyDisplay
        for _, id in ipairs(SortedKeys(role.cooldowns)) do
            local cd = role.cooldowns[id]
            if module.CanDisplayCooldown(id, cd) then
                local text, colored = CooldownText(id, cd, now, highlight and RED_FONT_COLOR)
                cooldowns[#cooldowns + 1] = text
                if id == module.dedicatedStudySpellID then
                    studyCooldown, studyDisplay = text, colored or text
                else
                    otherCooldowns[#otherCooldowns + 1] = colored or text
                end
            end
        end
        local cooldownText = table.concat(cooldowns, "、")
        local otherCooldownText = table.concat(otherCooldowns, "、")
        local skills = ProfessionLabels(role.professions)
        local secondaryText = table.concat(ProfessionLabels(role.secondarySkills), "、")
        if secondaryText == "" then
            secondaryText = role.secondarySkills == "" and "未学习" or "未采集"
        end
        rows[#rows + 1] = {
            role=role, online=isOnline,
            values={DisplayName(role), xp, rested, boostedRest, money, skills[1], studyCooldown or cooldownText,
                role.location, role.bindLocation},
            displayValues={[3]=ColorText(rested, restedColor), [7]=studyDisplay or otherCooldownText},
            secondValues={[2]=xpPercent, [3]=ColorText(restedPercent, restedColor), [4]=boostSample, [6]=skills[2],
                [7]=studyCooldown and #otherCooldowns > 0 and otherCooldownText or nil},
            detail={["等级"]=role.level, ["当前经验"]=xp and (xp .. " " .. xpPercent),
                ["双倍经验"]=rested and (rested .. " " .. restedPercent), ["金币"]=Amount(role.money),
                ["强化休息"]=boostSample and (boostedRest .. " " .. boostSample) or boostedRest,
                ["专业"]=table.concat(skills, "、"), ["生活专业"]=secondaryText, ["专业CD"]=cooldownText,
                ["所处位置"]=role.location, ["炉石绑定位置"]=role.bindLocation},
        }
    end
end

local function BuildInfo(rows, state, refresh)
    local section = state.section
    if section == "总览" then
        OverviewRows(rows)
    elseif section == "数据设置" then
        OptionRows(rows, refresh)
    end
end

function module.BuildCharacterView(host)
    local state = {section="总览", source="所有物品", category="", model="", slot="", itemSource="",
        profession="", materialProfession=0, usable=false, upgrades=false, view="all", sort=0}
    local frame = CreateFrame("Frame", nil, host)
    frame:SetPoint("TOPLEFT", host, "TOPLEFT", 0, 0)
    frame:SetPoint("BOTTOMRIGHT", host, "BOTTOMRIGHT", 0, 0)
    local rows, columns, headers, Render, Reload = {}, itemColumns, {}
    local navigation, sourceTabs, materialFilters = {}, {}, {}
    local search, useGrid, showTable, fixedOrder, headersTop
    local trail = {}
    local pendingItemInfo, pendingEquipment

    local function SelectMenu(label, x, y, width, setup)
        local menu = style.Dropdown(frame, label, setup)
        menu:SetPoint("TOPLEFT", frame, "TOPLEFT", x, y)
        menu:SetSize(width, 24)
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
    local function ResetFilters()
        state.category, state.model, state.slot, state.itemSource, state.profession = "", "", "", "", ""
        state.usable, state.upgrades = false, false
        state.materialProfession = 0
    end

    local function ClearSearch()
        if search and search:GetText() ~= "" then search:SetText("") end
        if search then search:ClearFocus() end
    end

    local function ResetView()
        state.sort, state.descending = state.section == "专业材料" and 1 or 0, false
        ResetFilters()
        trail = {}
        Reload(true)
    end

    local function SelectSection(section)
        if state.section == section then return end
        if state.role and state.role ~= "sharedBank" then state.singleRole = state.role end
        state.section, state.view, state.day = section, "all", nil
        state.role = state.singleRole
        ClearSearch()
        ResetView()
    end

    local function SelectRole(key)
        if state.role == key then return end
        state.role = key
        if key ~= "sharedBank" then state.singleRole = key end
        state.day = nil
        ResetFilters()
        ClearSearch()
        trail = {}
        Reload(true)
    end

    local rolesPane = style.Frame(host)
    rolesPane:SetPoint("TOPLEFT")
    rolesPane:SetPoint("BOTTOMLEFT")
    rolesPane:SetWidth(190)
    rolesPane:Hide()
    local rolesList = style.List(rolesPane, 38, function(row, info)
        local label = info.role and info.role.name or (ACCOUNT_BANK_PANEL_TITLE or "战团银行")
        style.Character(row, info.role, label, state.role == info.key, module.CurrentKey() == info.key)
        row:SetScript("OnClick", function() SelectRole(info.key) end)
    end)

    local daysPane = style.Frame(host)
    daysPane:SetPoint("TOPLEFT", rolesPane, "TOPRIGHT", 2, 0)
    daysPane:SetPoint("BOTTOMLEFT", rolesPane, "BOTTOMRIGHT", 2, 0)
    daysPane:SetWidth(106)
    daysPane:Hide()
    local daysList = style.List(daysPane, 21, function(row, day)
        if not row.dayLabel then
            row.dayLabel = style.Font(row, 14, true)
            row.dayLabel:SetPoint("LEFT", 4, 0)
            row:SetHighlightTexture("Interface/Buttons/UI-Listbox-Highlight2.blp")
        end
        row.dayLabel:SetText(day)
        local selected = state.day == day
        row.dayLabel:SetTextColor(selected and 1 or 0, selected and 1 or 0.98, selected and 1 or 0.60)
        row:SetScript("OnClick", function()
            state.day = day
            trail = {}
            Reload(true)
        end)
    end)

    for index, entry in ipairs(sections) do
        local key, title = entry[1], entry[2]
        local button = style.Button(host, title, function() SelectSection(key) end)
        button:SetPoint("TOPRIGHT", host, "TOPLEFT", 1, -10 - (index - 1) * 39)
        button:SetSize(46, 32)
        button.label:SetWidth(42)
        navigation[key] = button
    end

    for index, source in ipairs(sourceOptions) do
        local button = style.Button(frame, source, function()
            state.source = source
            ResetView()
        end)
        button:SetPoint("TOPLEFT", frame, "TOPLEFT", 20 + (index - 1) * 80, -3)
        button:SetSize(index == 1 and 74 or 60, 22)
        sourceTabs[source] = button
    end

    local function AddMaterialFilter(profession, label)
        local button = style.Button(frame, label, function()
            state.materialProfession = profession
            Render(true)
        end)
        button:SetPoint("TOPLEFT", frame, "TOPLEFT", 8 + #materialFilters * 70, -4)
        button:SetSize(64, 22)
        materialFilters[#materialFilters + 1] = {profession=profession, button=button}
    end
    AddMaterialFilter(0, "全部")
    for _, profession in ipairs(module.materialProfessions) do
        AddMaterialFilter(profession[1], profession[2])
    end

    local modeMenu = SelectMenu("显示范围", 9, -40, 140, function(root)
        Options(root, "view", displayModes[state.section] or {}, function()
            state.day = nil
            ResetView()
        end)
    end)
    local function FilterMenu(title, x, key, column)
        return SelectMenu(title, x, -31, 94, function(root)
            local choices, seen = {{"",title}}, {}
            for _, row in ipairs(rows) do
                local name = row.values[column]
                if name then seen[name] = true end
            end
            for _, name in ipairs(SortedKeys(seen)) do choices[#choices + 1] = {name,name} end
            Options(root, key, choices, function() Reload(true) end)
        end)
    end
    local categoryMenu = FilterMenu("全部种类", 241, "category", 2)
    local modelMenu = FilterMenu("全部型号", 342, "model", 3)
    local slotMenu = FilterMenu("全部部位", 443, "slot", 4)
    local professionMenu = FilterMenu("全部专业", 145, "profession", 2)
    professionMenu:SetPoint("TOPLEFT", frame, "TOPLEFT", 145, -5)
    professionMenu:SetWidth(130)
    local sourceMenu = SelectMenu("全部来源", 145, -31, 89, function(root)
        Options(root, "itemSource", {{"", "全部来源"}, {"银行", "银行"}, {"背包", "背包"}, {"邮箱", "邮箱"}},
            function() Reload(true) end)
    end)
    local function Button(label, x, script)
        local button = style.Button(frame, label, script)
        button:SetPoint("TOPLEFT", frame, "TOPLEFT", x, -39)
        button:SetSize(110, 22)
        return button
    end
    local usabilityButton = Button("我能用的", 545, function()
        state.usable = not state.usable
        Reload(true)
    end)
    usabilityButton:SetWidth(94)
    local upgradeButton = Button("有提升的", 647, function()
        state.upgrades = not state.upgrades
        Reload(true)
    end)
    upgradeButton:SetWidth(94)
    local clearFilters = Button("清除筛选", 749, function()
        ResetFilters()
        ClearSearch()
        Reload(true)
    end)
    clearFilters:SetSize(90, 22)
    local back = Button("返回上一级", 9, function() table.remove(trail); Reload(true) end)
    local deleteDay = Button(DELETE or "删除", 306, function()
        local key, section, day = state.role, state.section, state.day
        if not key or not day then return end
        local fields = historyFields[section]
        if section == "邮件" and state.view == "sent" then fields = {"sentMail"} end
        if section == "邮件" and state.view == "received" then fields = {"receivedMail"} end
        Confirm("清除 " .. day .. " 的已保存" .. section .. "记录？", function()
            module.DeleteJournalDay(key, fields, day)
            if key == state.role and section == state.section and day == state.day then state.day = nil end
            Reload(true)
        end)
    end)
    deleteDay:ClearAllPoints()
    deleteDay:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -140, 4)
    deleteDay:SetSize(60, 18)
    search = CreateFrame("EditBox", nil, frame, "SearchBoxTemplate")
    search:SetAutoFocus(false)
    search:SetPoint("TOPLEFT", frame, "TOPLEFT", 234, -7)
    search:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -12, -7)
    search:SetHeight(24)
    search:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    search:SetScript("OnTextChanged", function(self)
        SearchBoxTemplate_OnTextChanged(self)
        if Render then Render(true) end
    end)

    local status = style.Font(frame, 14, false, true)
    status:SetPoint("BOTTOMLEFT", 9, 8)
    status:SetPoint("BOTTOMRIGHT", -215, 8)
    status:SetJustifyH("LEFT")
    status:SetWordWrap(false)
    local empty = style.Font(frame, 14, false, true)
    empty:SetPoint("CENTER", frame, "CENTER", 0, -10)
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

    local drawJournal = module.BuildJournal(frame, {itemMetadata=ItemMetadata, onDetails=function(record)
        trail[#trail + 1] = record
        Reload(true)
    end})

    local function HoverItem(owner)
        local item = owner.item
        local link = item and (item.link or item.id and ("item:" .. item.id)
            or item.recipeID and ("spell:" .. item.recipeID))
        if not link then return end
        local tooltip = style.BeginItemTooltip(owner)
        if not tooltip then return end
        tooltip:SetHyperlink(link)
        if type(item.detail) == "table" and item.detail.bound then
            tooltip:AddLine("库存记录 · 已绑定", 0.95, 0.85, 0.45)
        end
        if columns == globalItemColumns then
            tooltip:AddLine("点击查看各来源数量", 0.75, 0.85, 1)
        elseif item.holders then
            tooltip:AddLine("持有人  " .. item.holders, 0.75, 0.85, 1, true)
        elseif item.crafters then
            tooltip:AddLine("制作角色  " .. item.crafters, 0.75, 0.85, 1, true)
        end
        style.ShowItemTooltip()
    end

    local function HideTooltip(owner)
        if GameTooltip:IsOwned(owner) then GameTooltip:Hide() end
    end

    local function OpenRow(owner)
        local item = owner.item
        if not item then return end
        if item.link and IsShiftKeyDown() then
            local insert = ChatFrameUtil and ChatFrameUtil.InsertLink or ChatEdit_InsertLink
            if insert then insert(item.link) end
        elseif item.action then item.action()
        elseif item.detail and columns ~= itemColumns then
            trail[#trail + 1] = item.detail
            if search:GetText() and search:GetText() ~= "" then search:SetText("") end
            Reload(true)
        end
    end

    local gridPane = style.Frame(frame)
    gridPane:SetPoint("TOPLEFT", 4, -28)
    gridPane:SetPoint("BOTTOMRIGHT", -4, 26)
    local gridStride = 22
    local grid = style.List(gridPane, 36, function(row, entries)
        row.buttons = row.buttons or {}
        for index, item in ipairs(entries) do
            local button = row.buttons[index]
            if not button then
                button = CreateFrame("Button", nil, row)
                button:SetSize(33, 34)
                button:SetPoint("TOPLEFT", (index - 1) * 34 + 2, -1)
                button.icon = button:CreateTexture(nil, "ARTWORK")
                button.icon:SetAllPoints()
                button.count = button:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                button.count:SetPoint("BOTTOMRIGHT", -2, 2)
                button:SetHighlightTexture("Interface/Buttons/ButtonHilight-Square")
                button:SetScript("OnEnter", HoverItem)
                button:SetScript("OnLeave", HideTooltip)
                button:SetScript("OnHide", HideTooltip)
                button:SetScript("OnClick", OpenRow)
                row.buttons[index] = button
            end
            button.item = item
            button.icon:SetTexture(item.icon or 134400)
            local count = item.detail and item.detail.count or 1
            button.count:SetText(count > 1 and count or "")
            button:Show()
        end
        for index = #entries + 1, #row.buttons do row.buttons[index]:Hide() end
    end)

    local function CellPositions(row)
        local width, offset = math.max(1, row:GetWidth()), 0
        local item = row.item
        for index, cell in ipairs(row.cells) do
            local column = columns[index]
            local character = index == 1 and columns == overviewColumns and item and item.role
            local money = index == overviewMoneyColumn and columns == overviewColumns and item
                and item.values[index] ~= nil
            local split = column ~= nil and columns == overviewColumns and item and item.secondValues
                and item.secondValues[index] ~= nil
            local second = row.secondCells[index]
            cell:SetShown(column ~= nil and not character and not money)
            if second then second:SetShown(split == true) end
            if column then
                local inset = item and item.icon and index == 1 and 23 or 4
                local size = width * column[2] / 100
                local cellWidth = math.max(1, size - inset - 4)
                cell:SetPoint("LEFT", row, "LEFT", offset + inset, split and 9 or 0)
                cell:SetWidth(cellWidth)
                if second then second:SetWidth(cellWidth) end
                if character and row.overviewCharacter then
                    row.overviewCharacter:SetWidth(size)
                    row.overviewCharacter.characterText:SetWidth(cellWidth)
                end
                offset = offset + size
            end
        end
    end
    view:SetElementInitializer("Button", function(row, item)
        if not row.cells then
            row.cells, row.secondCells = {}, {}
            row:SetHighlightTexture("Interface/Buttons/UI-Listbox-Highlight2")
            row.icon = row:CreateTexture(nil, "ARTWORK")
            row.icon:SetPoint("LEFT", 2, 0)
            row.icon:SetSize(18, 18)
            for index = 1, columnCount do
                local cell = style.Font(row, 14, true, true)
                cell:SetJustifyH("LEFT")
                cell:SetWordWrap(false)
                row.cells[index] = cell
            end
            row:SetScript("OnSizeChanged", CellPositions)
            row:SetScript("OnEnter", HoverItem)
            row:SetScript("OnLeave", HideTooltip)
            row:SetScript("OnHide", HideTooltip)
            row:SetScript("OnClick", OpenRow)
        end
        row.item = item
        if item.role then
            if not row.overviewCharacter then
                local character = CreateFrame("Button", nil, row)
                character:SetPoint("TOPLEFT")
                character:SetPoint("BOTTOMLEFT")
                character:EnableMouse(false)
                row.overviewCharacter = character
            end
            style.Character(row.overviewCharacter, item.role, item.values[1], false, item.online)
        end
        if row.overviewCharacter then row.overviewCharacter:SetShown(item.role ~= nil) end
        local money = columns == overviewColumns and item.values[overviewMoneyColumn] or nil
        if money then
            row.overviewMoney = row.overviewMoney or CreateOverviewMoney(row, row.cells[overviewMoneyColumn])
            row.overviewMoney.gold:SetText(("%d"):format(math.floor(money / 10000)))
            row.overviewMoney.silver:SetText(("%2d"):format(math.floor(money / 100) % 100))
        end
        if row.overviewMoney then row.overviewMoney:SetShown(money ~= nil) end
        row.icon:SetTexture(item.icon)
        row.icon:SetShown(item.icon ~= nil)
        for i, cell in ipairs(row.cells) do
            local value = item.displayValues and item.displayValues[i] or item.values[i]
            cell:SetText(value ~= nil and value ~= "" and tostring(value) or "—")
            local lower = item.secondValues and item.secondValues[i]
            if lower then
                local second = row.secondCells[i]
                if not second then
                    second = style.Font(row, 14, true, true)
                    second:SetJustifyH("LEFT")
                    second:SetWordWrap(false)
                    second:SetPoint("LEFT", cell, "LEFT", 0, -18)
                    row.secondCells[i] = second
                end
                second:SetText(lower)
            end
            local color = i == 1 and item.quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[item.quality]
            if color then cell:SetTextColor(color.r, color.g, color.b) else cell:SetTextColor(1, 1, 1) end
        end
        CellPositions(row)
    end)

    local function LayoutHeaders()
        local width, offset = math.max(1, frame:GetWidth() - 35), 0
        for index, header in ipairs(headers) do
            local column = columns[index]
            header:SetShown(column ~= nil and showTable)
            if column and showTable then
                local size = width * column[2] / 100
                local top = columns == itemColumns and -58 or headersTop or -70
                header:SetPoint("TOPLEFT", frame, "TOPLEFT", 10 + offset, top)
                header:SetSize(math.max(1, size - 2), 24)
                header:SetText(column[1] .. (state.sort == index and (state.descending and " ↓" or " ↑") or ""))
                offset = offset + size
            end
        end
    end
    for index = 1, columnCount do
        local header = style.Button(frame, "")
        headers[index] = header
        header:SetScript("OnClick", function()
            if fixedOrder then return end
            if state.sort == index then state.descending = not state.descending
            else state.sort, state.descending = index, false end
            Render(true)
        end)
    end
    frame:SetScript("OnSizeChanged", LayoutHeaders)

    Render = function(resetScroll)
        local query = (search:GetText() or ""):match("^%s*(.-)%s*$"):lower()
        local filtered = {}
        local globalItems = columns == globalItemColumns
        local itemPage = columns == itemColumns or globalItems
        local usableOnly = itemPage and state.usable
        local upgrades = itemPage and state.upgrades and module.UpgradeFilter(ItemMetadata)
        local recipes = columns == recipeColumns
        local materials = columns == materialColumns
        local playerClass, playerClassFile
        if (usableOnly or upgrades) and UnitClass then playerClass, playerClassFile = UnitClass("player") end
        for index, row in ipairs(rows) do
            local id = row.id or row.recipeID
            local matches = query == "" or id and tostring(id) == query
            if not matches then
                for _, value in pairs(row.values) do
                    if tostring(value):lower():find(query, 1, true) then matches = true; break end
                end
            end
            if matches and (not recipes or state.profession == "" or row.values[2] == state.profession)
                and (not materials or state.materialProfession == 0 or row.professions[state.materialProfession])
                and (not itemPage or ((state.category == "" or row.values[2] == state.category)
                and (state.model == "" or row.values[3] == state.model) and (state.slot == "" or row.values[4] == state.slot)
                and (globalItems or state.itemSource == "" or row.source == state.itemSource))) then
                local bound = row.detail and row.detail.bound == true and not globalItems
                if (usableOnly or upgrades) and row.wearable == nil then
                    row.wearable = module.CanWearItem(row.metadata, row.link or "item:" .. row.id,
                        row.id, playerClass, playerClassFile) == true
                end
                if (not usableOnly or row.wearable and not bound)
                    and (not upgrades or row.wearable and upgrades(row.metadata)
                        and (not bound or state.role == module.CurrentKey())) then
                    row.index = index
                    filtered[#filtered + 1] = row
                end
            end
        end
        if state.sort > 0 and not fixedOrder then table.sort(filtered, function(a, b)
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
        end) end
        if state.section == "总览" and #trail > 0 then
            local professionIndex, secondaryIndex
            for index, row in ipairs(filtered) do
                local title = row.values[1]
                if title == "专业" then professionIndex = index
                elseif title == "生活专业" then secondaryIndex = index end
            end
            if professionIndex and secondaryIndex and secondaryIndex ~= professionIndex + 1 then
                local secondaryRow = table.remove(filtered, secondaryIndex)
                if secondaryIndex < professionIndex then professionIndex = professionIndex - 1 end
                table.insert(filtered, professionIndex + 1, secondaryRow)
            end
        end
        local list = useGrid and grid or scroll
        if useGrid then
            local groups = {}
            for index, item in ipairs(filtered) do
                local row = math.floor((index - 1) / gridStride) + 1
                local group = groups[row] or {}
                group[#group + 1], groups[row] = item, group
            end
            style.Populate(list, groups)
        else
            style.Populate(list, filtered)
        end
        if resetScroll then list:ScrollToBegin(true) end
        if materials then
            for _, filter in ipairs(materialFilters) do
                filter.button:SetSelected(filter.profession == state.materialProfession)
            end
        end
        empty:SetShown(#filtered == 0)
        empty:SetText(recipes and #rows == 0 and "请用各角色打开已学习的专业窗口以采集配方" or "没有可显示的记录")
        status:SetText(("%d / %d 条%s"):format(#filtered, #rows, state.note and ("  ·  " .. state.note) or ""))
        LayoutHeaders()
    end

    Reload = function(resetScroll)
        local db = module.Database()
        local isRoot = #trail == 0
        for key, button in pairs(navigation) do button:SetSelected(key == state.section) end
        if host.OnPageChanged then host.OnPageChanged(state.section) end
        if module.OpenPanelPage(host, isRoot and state.section or false, {confirm=Confirm, itemMetadata=ItemMetadata}) then
            frame:Hide()
            rolesPane:Hide()
            daysPane:Hide()
            return
        end
        frame:Show()
        local inventory = state.section == "物品"
        local globalItems = isRoot and state.section == "全局物品"
        local materials = isRoot and state.section == "专业材料"
        local recipes = isRoot and state.section == "所有专业"
        local journal = historyFields[state.section] ~= nil
        local showRoles = inventory or journal
        local showDays = journal and state.view ~= "inbox"
        local shared = inventory and state.role == "sharedBank" and db.sharedBank
        local role = state.role and db.characters[state.role]
        if showRoles and not shared and (not role or role.hidden) then
            state.role = module.CurrentKey()
            role = state.role and db.characters[state.role]
            if not role or role.hidden then
                state.role = module.CharacterKeys()[1]
                role = state.role and db.characters[state.role]
            end
        end
        rolesPane:SetShown(showRoles)
        daysPane:SetShown(showDays)
        frame:ClearAllPoints()
        if showDays then
            frame:SetPoint("TOPLEFT", daysPane, "TOPRIGHT", 2, 0)
        elseif showRoles then
            frame:SetPoint("TOPLEFT", rolesPane, "TOPRIGHT", 0, 0)
        else
            frame:SetPoint("TOPLEFT", host, "TOPLEFT", 0, 0)
        end
        frame:SetPoint("BOTTOMRIGHT", host, "BOTTOMRIGHT", 0, 0)
        if showRoles then
            local characters = {}
            if inventory and db.sharedBank then characters[1] = {key="sharedBank"} end
            for _, key in ipairs(module.CharacterKeys()) do
                characters[#characters + 1] = {key=key, role=db.characters[key]}
            end
            style.Populate(rolesList, characters)
        end
        if showDays then
            local days, found = HistoryDays(role, state.section, state.view), false
            for _, day in ipairs(days) do
                if day == state.day then found = true; break end
            end
            if not found then state.day = days[1] end
            style.Populate(daysList, days)
        end
        rows, state.note = {}, nil
        local inventoryPage = module.OpenInventoryPage(frame, isRoot and inventory and not shared and state.source or false,
            role, {
                itemMetadata=ItemMetadata,
                showTalents=function() state.source = "天赋"; ResetView() end,
                hideTalents=function() state.source = "装备"; ResetView() end,
            })
        local itemPage = globalItems or (isRoot and inventory and not inventoryPage)
        local allItems = globalItems or (itemPage and not shared and state.source == "所有物品")
        useGrid = itemPage and not allItems
        local overview = isRoot and state.section == "总览"
        fixedOrder = overview
        columns = globalItems and globalItemColumns or itemPage and itemColumns or materials and materialColumns
            or recipes and recipeColumns
            or overview and overviewColumns or infoColumns
        view:SetElementExtent(overview and 44 or 24)
        if state.sort > #columns then state.sort, state.descending = 0, false end
        headersTop = materials and -58 or not isRoot and -62 or -32
        scroll:SetPoint("TOPLEFT", frame, "TOPLEFT", 8, columns == itemColumns and -85 or headersTop - 28)
        local journalPage = isRoot and journal
        gridPane:SetPoint("TOPLEFT", frame, "TOPLEFT", 4, shared and -4 or -28)
        gridPane:SetShown(useGrid)
        showTable = not useGrid and not inventoryPage and not journalPage
        scroll:SetShown(showTable)
        bar:SetShown(showTable)
        status:SetShown(not inventoryPage)
        if inventoryPage or journalPage then
            empty:Hide()
            for _, header in ipairs(headers) do header:Hide() end
        end
        for source, button in pairs(sourceTabs) do
            button:SetShown(isRoot and inventory and not shared)
            button:SetSelected(source == state.source)
        end
        for _, filter in ipairs(materialFilters) do filter.button:SetShown(materials) end
        categoryMenu:SetShown(allItems)
        modelMenu:SetShown(allItems)
        slotMenu:SetShown(allItems)
        sourceMenu:SetShown(allItems)
        usabilityButton:SetShown(allItems)
        usabilityButton:SetSelected(state.usable)
        upgradeButton:SetShown(allItems)
        upgradeButton:SetSelected(state.upgrades)
        clearFilters:SetShown(allItems or recipes)
        professionMenu:SetShown(recipes)
        professionMenu:SetDefaultText(state.profession ~= "" and state.profession or "全部专业")
        categoryMenu:SetDefaultText(state.category ~= "" and state.category or "全部种类")
        modelMenu:SetDefaultText(state.model ~= "" and state.model or "全部型号")
        slotMenu:SetDefaultText(state.slot ~= "" and state.slot or "全部部位")
        sourceMenu:SetDefaultText(state.itemSource ~= "" and state.itemSource or "全部来源")
        search:ClearAllPoints()
        search:SetShown(allItems or recipes or materials)
        search:SetPoint("TOPLEFT", frame, "TOPLEFT", 8, (globalItems or recipes) and -4 or -30)
        search:SetWidth(130)
        local filterTop = globalItems and -5 or -31
        sourceMenu:SetPoint("TOPLEFT", frame, "TOPLEFT", 145, filterTop)
        categoryMenu:SetPoint("TOPLEFT", frame, "TOPLEFT", 241, filterTop)
        modelMenu:SetPoint("TOPLEFT", frame, "TOPLEFT", 342, filterTop)
        slotMenu:SetPoint("TOPLEFT", frame, "TOPLEFT", 443, filterTop)
        usabilityButton:SetPoint("TOPLEFT", frame, "TOPLEFT", 545, filterTop)
        upgradeButton:SetPoint("TOPLEFT", frame, "TOPLEFT", 647, filterTop)
        clearFilters:SetPoint("TOPLEFT", frame, "TOPLEFT", recipes and 284 or 749, recipes and -5 or filterTop)
        local modes = displayModes[state.section]
        modeMenu:SetShown(isRoot and modes ~= nil)
        modeMenu:ClearAllPoints()
        modeMenu:SetPoint("TOPLEFT", 6, -2)
        for _, mode in ipairs(modes or {}) do
            if mode[1] == state.view then modeMenu:SetDefaultText(mode[2]); break end
        end
        deleteDay:SetShown(showDays and state.day ~= nil and state.day ~= false)
        back:SetShown(not isRoot)
        if not journalPage then drawJournal(nil) end
        if inventoryPage then return end
        if journalPage then
            local records = {}
            if role and state.section == "交易" then
                JournalRows(records, role.trades, nil, state.day)
            elseif role then
                if state.view == "inbox" then
                    local inbox = role.inventory and role.inventory["邮箱"]
                    JournalRows(records, inbox and inbox.details, "收件")
                else
                    if state.view == "all" or state.view == "received" then
                        JournalRows(records, role.receivedMail, "收件", state.day)
                    end
                    if state.view == "all" or state.view == "sent" then
                        JournalRows(records, role.sentMail, "寄出", state.day)
                    end
                    table.sort(records, function(a, b) return (a.record.at or 0) > (b.record.at or 0) end)
                end
            end
            drawJournal(records, resetScroll)
            status:SetText(("%s记录  %d"):format(state.section, #records))
            empty:SetShown(#records == 0)
            return
        end
        if not isRoot then
            local detail = trail[#trail]
            if type(detail) == "function" then detail(rows) else AddDetails(rows, detail) end
        elseif globalItems then
            GlobalItemRows(rows, db, state.itemSource, state.usable, state.upgrades)
        elseif materials then
            MaterialRows(rows, db)
        elseif recipes then
            ProfessionRows(rows, db)
        elseif itemPage then
            if role or shared then state.note = ItemRows(rows, role, shared and "战团银行" or state.source) end
        else
            BuildInfo(rows, state, function() Reload(false) end)
        end
        Render(resetScroll)
    end
    frame:RegisterEvent("GET_ITEM_INFO_RECEIVED")
    frame:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
    frame:SetScript("OnEvent", function(_, event, _, success)
        if not host:IsVisible() then return end
        if event == "PLAYER_EQUIPMENT_CHANGED" then
            if state.upgrades then pendingEquipment = true end
        elseif success then
            pendingItemInfo = true
        end
    end)
    host:SetScript("OnShow", function() Reload(false) end)
    host:SetScript("OnHide", function() search:ClearFocus() end)
    host.ShowOptions = function() SelectSection("数据设置") end
    host.ShowOfflineBank = function()
        SelectSection("物品")
        state.source = "银行"
        ResetView()
    end
    host.RefreshCharacterView = function()
        local now = math.floor(GetTime() / (state.section == "总览" and 1 or 30))
        if pendingItemInfo or pendingEquipment or module.ConsumeChanges()
            or ((state.section == "总览" and #trail == 0) or state.section == "副本")
                and now ~= state.minute then
            pendingItemInfo, pendingEquipment, state.minute = false, false, now
            Reload(false)
        end
    end
    Reload(true)
end

local panel
local panelWidth, panelHeight, tabGutter = 1200, 540, 47

local function BuildPanel(parent)
    local frame = style.Frame(parent, 0.5)
    frame:SetSize(panelWidth, panelHeight)
    frame:SetPoint("TOPLEFT", tabGutter, 0)

    local title = style.Font(frame)
    title:SetPoint("TOP", 0, -3)
    title:SetText("角色数据")
    local settings = CreateFrame("Button", nil, frame)
    settings:SetSize(20, 20)
    settings:SetPoint("TOPRIGHT", -12, -1)
    settings:SetNormalTexture(132054)
    settings:SetHighlightTexture(130718)
    settings:SetScript("OnClick", function() panel.ShowOptions() end)

    local content = style.Frame(frame, 0.5)
    content:SetPoint("TOPLEFT", 0, -22)
    content:SetPoint("BOTTOMRIGHT")
    local prefs = module.Preferences()
    local slider = CreateFrame("Slider", nil, content, "MinimalSliderTemplate")
    slider:SetPoint("TOPRIGHT", -66, -4)
    slider:SetSize(116, 18)
    slider:SetMinMaxValues(0, 100)
    slider:SetValueStep(1)
    slider:SetObeyStepOnDrag(true)
    local label = style.Font(content, 14)
    label:SetPoint("RIGHT", slider, "LEFT", -9, 0)
    label:SetText("背景透明度")
    local valueText = style.Font(content)
    valueText:SetPoint("LEFT", slider, "RIGHT", 17, 0)
    local function ApplyTransparency(value)
        frame:SetBackdropColor(0.08, 0.08, 0.08, 1 - value / 100)
        content:SetBackdropColor(0.08, 0.08, 0.08, 0)
    end
    local transparency = tonumber(prefs.backgroundTransparency)
    transparency = transparency and math.max(0, math.min(100, transparency)) or 25
    ApplyTransparency(transparency)
    slider:SetValue(transparency)
    valueText:SetText(("%d%%"):format(transparency))
    slider:SetScript("OnValueChanged", function(_, value)
        value = math.floor(value + 0.5)
        prefs.backgroundTransparency = value
        ApplyTransparency(value)
        valueText:SetText(("%d%%"):format(value))
    end)
    local host = CreateFrame("Frame", nil, content)
    host:SetAllPoints(content)
    host.OnPageChanged = function(activePage)
        local visible = activePage == "总览"
        slider:SetShown(visible)
        label:SetShown(visible)
        valueText:SetShown(visible)
    end

    module.BuildCharacterView(host)
    return host
end

function module.BuildSettings(parent)
    local viewport = CreateFrame("Frame", nil, parent)
    viewport:SetAllPoints(parent)
    local layout
    local function Fit()
        if not layout then return end
        local scale = math.min(1, (viewport:GetWidth() - 16) / (panelWidth + tabGutter),
            (viewport:GetHeight() - 16) / panelHeight)
        layout:SetScale(math.max(0.01, scale))
    end
    viewport:SetScript("OnSizeChanged", Fit)
    viewport:SetScript("OnShow", function()
        if not layout then
            layout = CreateFrame("Frame", nil, viewport)
            layout:SetSize(panelWidth + tabGutter, panelHeight)
            layout:SetPoint("TOPLEFT", 8, -8)
            Fit()
            panel = BuildPanel(layout)
        else
            Fit()
        end
    end)
    return viewport
end

function module.Show()
    WoWTools.settings.Open("character_info")
end

SLASH_WOWTOOLSCHARACTERDATA1 = "/wtcharacters"
SlashCmdList.WOWTOOLSCHARACTERDATA = module.Show
SLASH_WOWTOOLSCHARACTERBANK1 = "/wtbank"
SlashCmdList.WOWTOOLSCHARACTERBANK = function()
    module.Show()
    if panel then panel.ShowOfflineBank() end
end

function module.RefreshSettings()
    if panel and panel:IsVisible() then panel.RefreshCharacterView() end
end
