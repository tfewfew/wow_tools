local module = WoWTools.modules.character_info
local sections = {"总览", "副本", "物品", "角色概要", "装备", "天赋", "专业", "货币", "邮件", "交易",
    "拍卖", "时光徽章", "游戏时间", "管理角色", "数据设置"}
local itemColumns = {{"物品名称", 29}, {"种类", 11}, {"型号", 13}, {"物品部位", 13},
    {"需求等级", 11}, {"物品等级", 11}, {"来源", 12}}
local overviewColumns = {{"角色", 13}, {"等级", 6}, {"当前经验", 13}, {"双倍经验", 13},
    {"金币", 11}, {"专业CD", 17}, {"所处位置", 14}, {"炉石绑定位置", 13}}
local professionColumns = {{"角色", 25}, {"所学专业", 39}, {"专业CD", 36}}
local infoColumns = {{"项目", 28}, {"内容", 46}, {"状态 / 时间", 26}}
local sourceOptions = {"所有物品", "银行", "背包", "邮箱", "公会银行", "战团银行"}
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
                rows[#rows + 1] = {values={item.count > 1 and (name .. " ×" .. item.count) or name,
                    data.category, data.model, data.slot, data.required, data.level, item.cod and "邮箱（付款）" or source},
                    id=item.id, link=data.link or item.link, icon=data.icon, quality=data.quality, source=source}
                local entry = rows[#rows]
                entry.detail = {slot=item.slot, count=item.count, link=entry.link, bound=item.bound,
                    bag=item.bag, source=source}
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
    for _, key in ipairs(module.CharacterKeys()) do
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

local function MailRows(rows, records, direction, day)
    for index = #(records or {}), 1, -1 do
        local record = records[index]
        if not day or module.JournalDay(record.at) == day then
            local party = record.recipient or record.sender or "—"
            local title = record.subject or "无主题"
            local summary = ("%s · %s · %s 附件"):format(direction, party, #(record.items or {}))
            if (record.cod or 0) > 0 then summary = summary .. " · 付款 " .. Amount(record.cod) end
            Add(rows, title, summary, When(record.at or record.expires), record)
        end
    end
end

local allRoleSections = {["专业"]=true, ["货币"]=true, ["副本"]=true, ["游戏时间"]=true}
local displayModes = {
    ["货币"]={{"all","全部货币"},{"watch","监控货币"}},
    ["副本"]={{"all","按角色"},{"instance","按副本"},{"watch","监控副本"}},
    ["邮件"]={{"all","收寄件明细"},{"inbox","收件箱"},{"sent","已发送"},{"received","已领取"}},
    ["拍卖"]={{"all","行情记录"},{"watch","关注物品"},{"owned","我的拍卖"}},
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
    return role.name .. " · " .. role.realm
end

local function HistoryDays(role, section)
    local choices, seen = {}, {}
    for _, field in ipairs(historyFields[section] or {}) do
        for _, record in ipairs(role and role[field] or {}) do
            local day = module.JournalDay(record.at)
            if day and not seen[day] then choices[#choices + 1], seen[day] = day, true end
        end
    end
    table.sort(choices, function(a,b) return a > b end)
    return choices
end

local function ScopedRoles(role)
    if role then return {role} end
    local records, characters = {}, module.Database().characters
    for _, key in ipairs(module.CharacterKeys()) do records[#records + 1] = characters[key] end
    return records
end

local function CurrencyRows(rows, selected, state, refresh)
    local watched = module.Preferences().currencyWatch or {}
    for _, role in ipairs(ScopedRoles(selected)) do
        local character = selected and "" or DisplayName(role)
        if state.view ~= "watch" then Add(rows, "金币", Amount(role.money), character) end
        for _, name in ipairs(SortedKeys(role.currency)) do
            local item = role.currency[name]
            local key = name
            if state.view ~= "watch" or watched[key] then
                local label = item.maximum and item.maximum > 0 and (" / " .. item.maximum) or ""
                local status = character .. (watched[key] and "  ·  已监控" or "")
                Add(rows, name, tostring(item.count or 0) .. label, status, function(details)
                    local monitored = (module.Preferences().currencyWatch or {})[key]
                    Action(details, monitored and "取消监控" or "监控货币", name, function()
                        module.ToggleWatch("currencyWatch", key)
                        refresh()
                    end)
                    AddDetails(details, item)
                end)
                rows[#rows].icon = item.icon
            end
        end
    end
end

local function InstanceRows(rows, selected, state, refresh)
    local watched = module.Preferences().instanceWatch or {}
    local groups = {}
    for _, role in ipairs(ScopedRoles(selected)) do
        local active = {}
        for _, instance in ipairs(role.instances or {}) do
            local key = instance.name
            active[key] = true
            if state.view ~= "watch" or watched[key] then
                local progress = ("%s %s/%s"):format(instance.difficulty or "", instance.progress or "?", instance.bosses or "?")
                local due = Remaining(instance.expires)
                if due == "可用" then due = "已重置" end
                if instance.extended then due = due .. " · 已延长" end
                local roleName = DisplayName(role)
                local detail = function(details)
                    local monitored = (module.Preferences().instanceWatch or {})[key]
                    Action(details, monitored and "取消监控" or "监控副本", key, function()
                        module.ToggleWatch("instanceWatch", key)
                        refresh()
                    end)
                    AddDetails(details, instance)
                end
                if not selected and state.view == "instance" then
                    groups[key] = groups[key] or {}
                    Add(groups[key], roleName, progress, due, detail)
                else
                    Add(rows, key, selected and progress or roleName .. " · " .. progress, due, detail)
                end
            end
        end
        if state.view == "watch" then
            for _, key in ipairs(SortedKeys(watched)) do
                if not active[key] then
                    Add(rows, key, DisplayName(role), role.instances and "无已记录锁定" or "未采集")
                end
            end
        end
    end
    for _, key in ipairs(SortedKeys(groups)) do
        local entries = groups[key]
        Add(rows, key, #entries .. " 个角色", "", function(details)
            for _, entry in ipairs(entries) do details[#details + 1] = entry end
        end)
    end
end

local function AuctionRows(rows, role, mode, refresh)
    local db = module.Database()
    local watched = module.Preferences().auctionWatch or {}
    if mode == "owned" then
        for _, auction in ipairs(role and role.auctions or {}) do
            local name, link = ItemName(auction)
            Add(rows, name, Amount(auction.price), tostring(auction.count or 1) .. " 件",
                auction, link)
        end
        return
    end
    local ids = {}
    for id in pairs(db.auctionPrices) do ids[id] = true end
    for id in pairs(watched) do ids[id] = true end
    for _, id in ipairs(SortedKeys(ids)) do
        if mode ~= "watch" or watched[id] then
            local history = db.auctionPrices[id] or {}
            local latest = history[#history]
            local name, link = ItemName({id=id, link=latest and latest.link})
            local label = watched[id] and "★ " .. name or name
            Add(rows, label, latest and Amount(latest.price), latest and When(latest.at), function(details)
                local isWatched = (module.Preferences().auctionWatch or {})[id]
                Action(details, isWatched and "取消关注" or "关注物品", name, function()
                    module.ToggleWatch("auctionWatch", id)
                    refresh()
                end)
                for index = #history, 1, -1 do
                    local entry = history[index]
                    Add(details, When(entry.at), Amount(entry.price), "", nil, entry.link or link)
                end
            end, link)
            rows[#rows].id = id
        end
    end
end

local function PlayedRows(rows, selected)
    local total, active = 0, 0
    for _, role in ipairs(ScopedRoles(selected)) do
        local played = role.played or {}
        if selected then
            Add(rows, "总游戏时间", Duration(played[1]))
            Add(rows, "当前等级游戏时间", Duration(played[2]))
        else
            Add(rows, DisplayName(role), Duration(played[1]), Duration(played[2]))
            total = total + (played[1] or 0)
            active = active + (played[2] or 0)
        end
    end
    if not selected and #rows > 0 then
        table.insert(rows, 1, {values={"已采集角色合计", Duration(total), Duration(active)}})
    end
end

local function ManageRows(rows, refresh, reset)
    local db = module.Database()
    Action(rows, "重置角色排序", "同级角色按名称排序", function()
        db.roleOrder = nil
        refresh()
    end)
    local keys = module.CharacterKeys(true)
    for position, key in ipairs(keys) do
        local role = db.characters[key]
        Add(rows, DisplayName(role), role.hidden and "已隐藏" or "可见", "管理角色", function(details)
            Action(details, (role.hidden and "显示 " or "隐藏 ") .. role.name, "", function()
                module.ManageCharacter(key, "toggle")
                refresh()
            end)
            for index, command in ipairs({"up", "down"}) do
                local neighbor = db.characters[keys[position + (index == 1 and -1 or 1)]]
                if neighbor and neighbor.level == role.level then
                    Action(details, index == 1 and "上移" or "下移", "调整同级角色顺序", function()
                        module.ManageCharacter(key, command)
                        reset()
                    end)
                end
            end
            if key ~= module.CurrentKey() then
                Action(details, "删除角色记录", "", function()
                    Confirm("删除 " .. DisplayName(role) .. " 的角色记录？", function()
                        module.ManageCharacter(key, "delete")
                        reset()
                    end)
                end)
            end
        end)
    end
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
    Action(rows, "采集角色信息", preferences.recordingPaused and "已暂停" or "已开启", function()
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

local function OverviewRows(rows)
    local characters = module.Database().characters
    local function NumberText(value)
        return BreakUpLargeNumbers and BreakUpLargeNumbers(value) or tostring(value)
    end
    for _, key in ipairs(module.CharacterKeys()) do
        local role = characters[key]
        local maximum, current, rested = role.xpMaximum, role.xp, role.restedXP
        local xp = maximum == 0 and "满级" or maximum and current
            and (NumberText(current) .. " / " .. NumberText(maximum))
        local restedText = maximum and maximum > 0 and rested
            and ("%s (%.1f%%)"):format(NumberText(rested), rested * 100 / maximum)
        local cooldowns = {}
        for _, id in ipairs(SortedKeys(role.cooldowns)) do
            local cd = role.cooldowns[id]
            cooldowns[#cooldowns + 1] = (cd.name or "法术 #" .. id) .. " " .. Remaining(cd.expires)
        end
        local cooldownText = table.concat(cooldowns, "、")
        rows[#rows + 1] = {
            values={DisplayName(role), role.level, xp, restedText, Amount(role.money), cooldownText,
                role.location, role.bindLocation},
            detail={["等级"]=role.level, ["当前经验"]=xp, ["双倍经验"]=restedText, ["金币"]=Amount(role.money),
                ["专业CD"]=cooldownText, ["所处位置"]=role.location, ["炉石绑定位置"]=role.bindLocation},
        }
    end
end

local function BuildInfo(rows, role, state, refresh)
    local section = state.section
    if section == "总览" then
        OverviewRows(rows)
    elseif section == "角色概要" and role then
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
        for _, glyph in ipairs(role.glyphs or {}) do
            local name = C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(glyph.spell) or "法术 #" .. glyph.spell
            Add(rows, name, "雕文", "插槽 " .. glyph.slot, glyph, "spell:" .. glyph.spell)
            rows[#rows].icon = glyph.icon
        end
        for _, rune in ipairs(role.runes or {}) do
            Add(rows, rune.name, "符文", "装备栏位 " .. rune.slot)
            rows[#rows].icon = rune.icon
        end
    elseif section == "货币" then
        CurrencyRows(rows, role, state, refresh)
    elseif section == "副本" then
        InstanceRows(rows, role, state, refresh)
    elseif section == "邮件" and role then
        local inbox = role.inventory and role.inventory["邮箱"]
        if not state.day and (state.view == "all" or state.view == "inbox") then
            MailRows(rows, inbox and inbox.details, "收件箱")
        end
        if state.view == "all" or state.view == "sent" then MailRows(rows, role.sentMail, "已发送", state.day) end
        if state.view == "all" or state.view == "received" then MailRows(rows, role.receivedMail, "已领取", state.day) end
    elseif section == "交易" and role then
        for index = #(role.trades or {}), 1, -1 do
            local trade = role.trades[index]
            if not state.day or module.JournalDay(trade.at) == state.day then
                Add(rows, trade.partner, ("给出 %d 件 · 收到 %d 件"):format(#trade.outgoing, #trade.incoming),
                    When(trade.at), trade)
            end
        end
    elseif section == "拍卖" then
        AuctionRows(rows, role, state.view, refresh)
    elseif section == "时光徽章" then
        local prices = module.Database().tokenPrices
        for index = #prices, 1, -1 do
            local entry = prices[index]
            Add(rows, index == #prices and "最新价格" or "时光徽章", Amount(entry.price), When(entry.at))
        end
    elseif section == "游戏时间" then
        PlayedRows(rows, role)
    elseif section == "数据设置" then
        OptionRows(rows, refresh)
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

function module.BuildCharacterView(host)
    local state = {section="总览", source="所有物品", category="", model="", slot="", itemSource="", view="all", sort=0}
    local frame = CreateFrame("Frame", nil, host)
    frame:SetPoint("TOPLEFT", host, "TOPLEFT", 111, 0)
    frame:SetPoint("BOTTOMRIGHT", host, "BOTTOMRIGHT", 0, 0)
    local divider = host:CreateTexture(nil, "ARTWORK")
    divider:SetColorTexture(0.38, 0.38, 0.38, 0.8)
    divider:SetWidth(1)
    divider:SetPoint("TOPLEFT", host, "TOPLEFT", 106, -8)
    divider:SetPoint("BOTTOMLEFT", host, "BOTTOMLEFT", 106, 10)
    local rows, columns, headers, Render, Reload = {}, itemColumns, {}
    local navigation, sourceTabs = {}, {}
    local search, grid, gridBar, useGrid, fixedOrder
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
    local function ResetFilters()
        state.category, state.model, state.slot, state.itemSource = "", "", "", ""
    end

    local function ClearSearch()
        if search and search:GetText() ~= "" then search:SetText("") end
        if search then search:ClearFocus() end
    end

    local function ResetView()
        state.sort, state.descending = 0, false
        ResetFilters()
        trail = {}
        Reload(true)
    end

    local roleMenu = SelectMenu("选择角色", 9, -7, 214, function(root)
        local characters = module.Database().characters
        local choices = {}
        if allRoleSections[state.section] then choices[#choices + 1] = {false, "所有角色"} end
        for _, key in ipairs(module.CharacterKeys()) do
            choices[#choices + 1] = {key, DisplayName(characters[key])}
        end
        Options(root, "role", choices, function()
            if state.role then state.singleRole = state.role end
            state.day = nil
            ClearSearch()
            ResetView()
        end)
    end)
    local function SelectSection(section)
        if state.section == section then return end
        if state.role then state.singleRole = state.role end
        state.section, state.view, state.day = section, "all", nil
        state.role = (not allRoleSections[section]) and state.singleRole or false
        ClearSearch()
        ResetView()
    end

    for index, section in ipairs(sections) do
        local button = CreateFrame("Button", nil, host)
        button:SetPoint("TOPLEFT", host, "TOPLEFT", 8, -8 - (index - 1) * 31)
        button:SetSize(92, 27)
        button:SetHighlightTexture("Interface/Buttons/UI-Listbox-Highlight2")
        local label = button:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        label:SetPoint("LEFT", 6, 0)
        label:SetText(section)
        button.label = label
        button:SetScript("OnClick", function() SelectSection(section) end)
        navigation[section] = button
    end

    for index, source in ipairs(sourceOptions) do
        local button = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
        button:SetPoint("TOPLEFT", frame, "TOPLEFT", 9 + (index - 1) * 77, -40)
        button:SetSize(74, 24)
        button:SetText(source)
        button:SetScript("OnClick", function()
            state.source = source
            ResetView()
        end)
        sourceTabs[source] = button
    end

    local modeMenu = SelectMenu("显示范围", 9, -40, 140, function(root)
        Options(root, "view", displayModes[state.section] or {}, function()
            state.day = nil
            ResetView()
        end)
    end)
    local dayMenu = SelectMenu("全部日期", 155, -40, 145, function(root)
        local role = state.role and module.Database().characters[state.role]
        local choices = {{false, "全部日期"}}
        if state.day == nil then state.day = false end
        for _, day in ipairs(HistoryDays(role, state.section)) do choices[#choices + 1] = {day,day} end
        Options(root, "day", choices, ResetView)
    end)
    local function FilterMenu(title, x, key, column)
        return SelectMenu(title, x, -70, 118, function(root)
            local choices, seen = {{"",title}}, {}
            for _, row in ipairs(rows) do
                local name = row.values[column]
                if name then seen[name] = true end
            end
            for _, name in ipairs(SortedKeys(seen)) do choices[#choices + 1] = {name,name} end
            Options(root, key, choices, function() Render(true) end)
        end)
    end
    local categoryMenu = FilterMenu("全部种类", 9, "category", 2)
    local modelMenu = FilterMenu("全部型号", 133, "model", 3)
    local slotMenu = FilterMenu("全部部位", 257, "slot", 4)
    local sourceMenu = SelectMenu("全部来源", 381, -70, 118, function(root)
        Options(root, "itemSource", {{"", "全部来源"}, {"银行", "银行"}, {"背包", "背包"}, {"邮箱", "邮箱"}},
            function() Render(true) end)
    end)
    local function Button(label, x, script)
        local button = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
        button:SetPoint("TOPLEFT", frame, "TOPLEFT", x, -39)
        button:SetSize(110, 24)
        button:SetText(label)
        button:SetScript("OnClick", script)
        return button
    end
    local gridSwitch = Button("列表视图", 385, function()
        state.listOnly = not state.listOnly
        ResetView()
    end)
    gridSwitch:SetPoint("TOPLEFT", frame, "TOPLEFT", 381, -70)
    local clearFilters = Button("清除筛选", 506, function()
        ResetFilters()
        ClearSearch()
        Reload(true)
    end)
    clearFilters:SetPoint("TOPLEFT", frame, "TOPLEFT", 506, -70)
    local refresh = Button("读取当前角色", 155, function() module.Request(state.section) end)
    local back = Button("返回上一级", 9, function() table.remove(trail); Reload(true) end)
    local deleteDay = Button("清除当天记录", 306, function()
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
    local addWatch = Button("关注物品 ID", 155, function()
        local query = search:GetText() or ""
        local id = tonumber(query) or tonumber(query:match("item:(%d+)"))
        if not id or id < 1 or id % 1 ~= 0 or id > 2147483647 then return end
        local prefs = module.Preferences()
        prefs.auctionWatch = prefs.auctionWatch or {}
        prefs.auctionWatch[id] = true
        state.view = "watch"
        search:SetText("")
        Reload(true)
    end)
    search = CreateFrame("EditBox", nil, frame, "SearchBoxTemplate")
    search:SetAutoFocus(false)
    search:SetPoint("TOPLEFT", frame, "TOPLEFT", 234, -7)
    search:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -12, -7)
    search:SetHeight(24)
    search:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    search:SetScript("OnTextChanged", function(self)
        SearchBoxTemplate_OnTextChanged(self)
        local query = self:GetText() or ""
        addWatch:SetEnabled((tonumber(query) or tonumber(query:match("item:(%d+)")) or 0) > 0)
        if Render then Render(true) end
    end)

    local status = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    status:SetPoint("BOTTOMLEFT", 9, 8)
    status:SetPoint("BOTTOMRIGHT", -9, 8)
    status:SetJustifyH("LEFT")
    status:SetWordWrap(false)
    local empty = frame:CreateFontString(nil, "ARTWORK", "GameFontDisable")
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

    local function HoverItem(owner)
        local item = owner.item
        local link = item and (item.link or item.id and ("item:" .. item.id))
        if not link then return end
        GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
        GameTooltip:SetHyperlink(link)
        if type(item.detail) == "table" and item.detail.bound then
            GameTooltip:AddLine("库存记录 · 已绑定", 0.95, 0.85, 0.45)
        end
        GameTooltip:Show()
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
        elseif item.detail then
            trail[#trail + 1] = item.detail
            if search:GetText() and search:GetText() ~= "" then search:SetText("") end
            Reload(true)
        end
    end

    if CreateScrollBoxListGridView then
        grid = CreateFrame("Frame", nil, frame, "WowScrollBoxList")
        grid:SetPoint("TOPLEFT", 10, -104)
        grid:SetPoint("BOTTOMRIGHT", -25, 28)
        gridBar = CreateFrame("EventFrame", nil, frame, "MinimalScrollBar")
        gridBar:SetPoint("TOPLEFT", grid, "TOPRIGHT", 4, 0)
        gridBar:SetPoint("BOTTOMLEFT", grid, "BOTTOMRIGHT", 4, 0)
        local gridView = CreateScrollBoxListGridView(11, 3, 3, 3, 3, 7, 7)
        gridView:SetElementSize(41, 41)
        gridView:SetElementInitializer("Button", function(button, item)
            if not button.icon then
                button.icon = button:CreateTexture(nil, "ARTWORK")
                button.icon:SetAllPoints()
                button.count = button:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                button.count:SetPoint("BOTTOMRIGHT", -2, 2)
                button:SetHighlightTexture("Interface/Buttons/ButtonHilight-Square")
                button:SetScript("OnEnter", HoverItem)
                button:SetScript("OnLeave", HideTooltip)
                button:SetScript("OnHide", HideTooltip)
                button:SetScript("OnClick", OpenRow)
            end
            button.item = item
            button.icon:SetTexture(item.icon or 134400)
            local count = item.detail and item.detail.count or 1
            button.count:SetText(count > 1 and count or "")
        end)
        ScrollUtil.InitScrollBoxListWithScrollBar(grid, gridBar, gridView)
    end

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
            for index = 1, #overviewColumns do
                local cell = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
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
            header:SetShown(column ~= nil and not useGrid)
            if column and not useGrid then
                local size = width * column[2] / 100
                local top = columns == itemColumns and -101 or -70
                header:SetPoint("TOPLEFT", frame, "TOPLEFT", 10 + offset, top)
                header:SetSize(math.max(1, size - 2), 24)
                header:SetText(column[1] .. (state.sort == index and (state.descending and " ↓" or " ↑") or ""))
                offset = offset + size
            end
        end
    end
    for index = 1, #overviewColumns do
        local header = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
        header:SetNormalFontObject(GameFontNormalSmall)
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
        local itemPage = columns == itemColumns
        for index, row in ipairs(rows) do
            local matches = query == "" or row.id and tostring(row.id) == query
            if not matches then
                for _, value in pairs(row.values) do
                    if tostring(value):lower():find(query, 1, true) then matches = true; break end
                end
            end
            if matches and (not itemPage or ((state.category == "" or row.values[2] == state.category)
                and (state.model == "" or row.values[3] == state.model) and (state.slot == "" or row.values[4] == state.slot)
                and (state.itemSource == "" or row.source == state.itemSource))) then
                row.index = index
                filtered[#filtered + 1] = row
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
        local provider = CreateDataProvider()
        for _, row in ipairs(filtered) do provider:Insert(row) end
        local list = useGrid and grid or scroll
        list:SetDataProvider(provider, ScrollBoxConstants.RetainScrollPosition)
        if resetScroll then list:ScrollToBegin(true) end
        empty:SetShown(#filtered == 0)
        status:SetText(("%d / %d 条%s"):format(#filtered, #rows, state.note and ("  ·  " .. state.note) or ""))
        LayoutHeaders()
    end

    Reload = function(resetScroll)
        local db = module.Database()
        local role = state.role and db.characters[state.role]
        local allRoles = allRoleSections[state.section] and state.role == false
        if not allRoles and (not role or role.hidden) then
            state.role = module.CurrentKey()
            role = state.role and db.characters[state.role]
            if not role or role.hidden then
                state.role = module.CharacterKeys()[1]
                role = state.role and db.characters[state.role]
            end
        end
        roleMenu:SetDefaultText(allRoles and "所有角色" or role and DisplayName(role) or "选择角色")
        roleMenu:SetShown(state.section ~= "总览" and state.section ~= "管理角色"
            and state.section ~= "数据设置" and state.section ~= "时光徽章")
        for section, button in pairs(navigation) do
            if section == state.section then button.label:SetTextColor(1, 0.8, 0.2)
            else button.label:SetTextColor(1, 1, 1) end
        end
        rows, state.note = {}, nil
        local isRoot = #trail == 0
        local itemPage = isRoot and (state.section == "物品" or state.section == "装备")
        local gridAvailable = grid and itemPage and (state.section == "装备" or state.source ~= "所有物品")
        useGrid = gridAvailable and not state.listOnly
        if grid then
            grid:SetShown(useGrid and true or false)
            gridBar:SetShown(useGrid and true or false)
        end
        scroll:SetShown(not useGrid)
        bar:SetShown(not useGrid)
        gridSwitch:SetShown(gridAvailable and true or false)
        gridSwitch:SetText(useGrid and "列表视图" or "图标视图")
        local allProfessions = allRoles and state.section == "专业"
        local overview = isRoot and state.section == "总览"
        fixedOrder = overview or isRoot and (allRoles or state.section == "管理角色")
        columns = itemPage and itemColumns or overview and overviewColumns
            or isRoot and allProfessions and professionColumns or infoColumns
        if state.sort > #columns then state.sort, state.descending = 0, false end
        scroll:SetPoint("TOPLEFT", frame, "TOPLEFT", 10, itemPage and -129 or -98)
        for source, button in pairs(sourceTabs) do
            button:SetShown(itemPage and state.section == "物品")
            button:SetEnabled(source ~= state.source)
        end
        categoryMenu:SetShown(itemPage)
        modelMenu:SetShown(itemPage)
        slotMenu:SetShown(itemPage)
        sourceMenu:SetShown(itemPage and state.section == "物品" and state.source == "所有物品")
        clearFilters:SetShown(itemPage)
        categoryMenu:SetDefaultText(state.category ~= "" and state.category or "全部种类")
        modelMenu:SetDefaultText(state.model ~= "" and state.model or "全部型号")
        slotMenu:SetDefaultText(state.slot ~= "" and state.slot or "全部部位")
        sourceMenu:SetDefaultText(state.itemSource ~= "" and state.itemSource or "全部来源")
        local modes = displayModes[state.section]
        modeMenu:SetShown(isRoot and modes ~= nil)
        for _, mode in ipairs(modes or {}) do
            if mode[1] == state.view then modeMenu:SetDefaultText(mode[2]); break end
        end
        local withJournal = isRoot and role and historyFields[state.section] and state.view ~= "inbox"
        dayMenu:SetShown(withJournal ~= nil and withJournal ~= false)
        dayMenu:SetDefaultText(state.day or "全部日期")
        deleteDay:SetShown(withJournal and state.day and true or false)
        addWatch:SetShown(isRoot and state.section == "拍卖" and state.view ~= "owned")
        local query = search:GetText() or ""
        local itemID = tonumber(query) or tonumber(query:match("item:(%d+)"))
        addWatch:SetEnabled(itemID ~= nil and itemID >= 1 and itemID <= 2147483647 and itemID % 1 == 0)
        back:SetShown(not isRoot)
        local needsRefresh = state.section == "游戏时间" or state.section == "副本" or state.section == "时光徽章"
        refresh:SetShown(isRoot and needsRefresh)
        refresh:SetEnabled(state.section == "时光徽章" or allRoles or state.role == module.CurrentKey())
        if not isRoot then
            local detail = trail[#trail]
            if type(detail) == "function" then detail(rows) else AddDetails(rows, detail) end
        elseif itemPage then
            if role then state.note = ItemRows(rows, role, state.section == "装备" and "装备" or state.source) end
        elseif allProfessions then
            AllProfessionRows(rows, db.characters)
        elseif state.section == "管理角色" then
            ManageRows(rows, function() Reload(false) end, ResetView)
        else
            BuildInfo(rows, role, state, function() Reload(false) end)
        end
        Render(resetScroll)
    end
    frame:RegisterEvent("GET_ITEM_INFO_RECEIVED")
    frame:SetScript("OnEvent", function(self, _, _, success)
        if self:IsVisible() and success then pendingItemInfo = true end
    end)
    host:SetScript("OnShow", function() Reload(false) end)
    host:SetScript("OnHide", function() search:ClearFocus() end)
    host.ShowOverview = function() SelectSection("总览") end
    host.ShowOfflineBank = function()
        SelectSection("物品")
        state.source = "银行"
        ResetView()
    end
    host.RefreshCharacterView = function()
        local now = math.floor(GetTime() / (state.section == "总览" and 1 or 30))
        if pendingItemInfo or module.ConsumeChanges()
            or ((state.section == "总览" and #trail == 0) or state.section == "专业" or state.section == "副本")
                and now ~= state.minute then
            pendingItemInfo, state.minute = false, now
            Reload(false)
        end
    end
    Reload(true)
end

local window
function module.GetWindow()
    if window then return window end
    local frame = CreateFrame("Frame", "WoWToolsCharacterDataWindow", UIParent, "BasicFrameTemplateWithInset")
    window = frame
    frame:SetSize(1060, 620)
    frame:SetPoint("CENTER")
    frame:SetFrameStrata("DIALOG")
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    frame.TitleText:SetText("角色数据")
    frame.InsetBg:Hide()
    frame.TopTileStreaks:Hide()
    frame:Hide()
    UISpecialFrames[#UISpecialFrames + 1] = "WoWToolsCharacterDataWindow"

    local prefs = module.Preferences()
    local slider = CreateFrame("Slider", nil, frame, "MinimalSliderTemplate")
    slider:SetPoint("TOPRIGHT", -66, -9)
    slider:SetSize(116, 18)
    slider:SetMinMaxValues(0, 100)
    slider:SetValueStep(1)
    slider:SetObeyStepOnDrag(true)
    local label = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    label:SetPoint("RIGHT", slider, "LEFT", -9, 0)
    local function ApplyTransparency(value)
        value = math.floor(value + 0.5)
        local alpha = 1 - value / 100
        frame.Bg:SetColorTexture(0.125, 0.125, 0.125, alpha)
        frame.TitleBg:SetColorTexture(0.125, 0.125, 0.125, alpha)
        label:SetText(("背景透明度 %d%%"):format(value))
    end
    local transparency = math.max(0, math.min(100, tonumber(prefs.backgroundTransparency) or 0))
    slider:SetValue(transparency)
    ApplyTransparency(transparency)
    slider:SetScript("OnValueChanged", function(_, value)
        prefs.backgroundTransparency = math.floor(value + 0.5)
        ApplyTransparency(value)
    end)

    local content = CreateFrame("Frame", nil, frame)
    content:SetPoint("TOPLEFT", 10, -35)
    content:SetPoint("BOTTOMRIGHT", -10, 8)
    module.BuildSettings(content)
    local elapsed = 0
    frame:SetScript("OnShow", function(self)
        local scale = math.min(1, (UIParent:GetWidth() - 32) / self:GetWidth(),
            (UIParent:GetHeight() - 48) / self:GetHeight())
        self:SetScale(math.max(0.1, scale))
        if panel and panel.ShowOverview then panel.ShowOverview() end
    end)
    frame:SetScript("OnUpdate", function(_, delta)
        elapsed = elapsed + delta
        if elapsed >= 0.5 then elapsed = 0; module.RefreshSettings() end
    end)
    return frame
end

function module.Show()
    if module.IsActive() then module.GetWindow():Show() end
end

SLASH_WOWTOOLSCHARACTERDATA1 = "/wtcharacters"
SlashCmdList.WOWTOOLSCHARACTERDATA = module.Show
SLASH_WOWTOOLSCHARACTERBANK1 = "/wtbank"
SlashCmdList.WOWTOOLSCHARACTERBANK = function()
    if not module.IsActive() then return end
    module.Show()
    if panel and panel.ShowOfflineBank then panel.ShowOfflineBank() end
end

function module.RefreshSettings()
    if panel and panel:IsVisible() and panel.RefreshCharacterView then panel.RefreshCharacterView() end
end
