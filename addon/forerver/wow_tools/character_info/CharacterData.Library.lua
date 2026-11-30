local module = WoWTools.modules.character_info

function module.Preferences()
    local db = module.Database()
    db.preferences = db.preferences or {}
    return db.preferences
end

function module.ProfessionEntries(encoded)
    local skills = {}
    for id, name, rank, maximum in (encoded or ""):gmatch("(%d+)|([^|;]+)|(%d+)|(%d+)") do
        skills[#skills + 1] = {id=tonumber(id), name=name, rank=tonumber(rank), maximum=tonumber(maximum)}
    end
    return skills
end

local function Readable(value)
    return not (issecretvalue and issecretvalue(value))
end

local function UnmetRequirement(line)
    if not Readable(line) then return true end
    if TooltipUtil and TooltipUtil.SurfaceArgs then TooltipUtil.SurfaceArgs(line) end
    local kinds = Enum and Enum.TooltipDataLineType
    local text, color = line.leftText, line.leftColor
    if not Readable(text) or not Readable(color) or not Readable(line.type) then return true end
    if not color then return false end
    if not Readable(color.r) or not Readable(color.g) or not Readable(color.b) then return true end
    local red = (color.r or 0) >= 0.75 and (color.g or 1) <= 0.3 and (color.b or 1) <= 0.3
    if not red then return false end
    if kinds and line.type ~= nil and (line.type == kinds.UsageRequirement or line.type == kinds.ErrorLine) then return true end
    if type(text) ~= "string" then return false end
    for _, localized in ipairs({"ITEM_CLASSES_ALLOWED", "ITEM_RACES_ALLOWED", "ITEM_MIN_LEVEL", "ITEM_REQ_SKILL",
        "ITEM_REQ_REPUTATION", "ITEM_REQ_SPECIALIZATION"}) do
        local format = _G[localized]
        local prefix = type(format) == "string" and format:match("^([^%%]+)")
        if prefix and text:sub(1, #prefix) == prefix then return true end
    end
    return false
end

function module.CanWearItem(metadata, item, level)
    if not metadata or not metadata.name or not Readable(level) or type(level) ~= "number" or level < 1 then return false end
    local classes = Enum and Enum.ItemClass
    local weapon, armor = classes and classes.Weapon or 2, classes and classes.Armor or 4
    if metadata.class ~= weapon and metadata.class ~= armor then return false end
    if not metadata.equipLocation or metadata.equipLocation == "" or not metadata.required or metadata.required > level then
        return false
    end

    local usable = C_Item and C_Item.IsUsableItem or IsUsableItem
    if type(usable) == "function" then
        local ok, allowed = pcall(usable, item)
        if not ok or not Readable(allowed) or allowed ~= true then return false end
    end
    local tooltip = C_TooltipInfo and C_TooltipInfo.GetHyperlink
    if not tooltip then return type(usable) == "function" end
    local link = type(item) == "number" and ("item:" .. item) or item
    local ok, data = pcall(tooltip, link)
    if not ok or not Readable(data) or not data or not Readable(data.lines) or not data.lines then return false end
    for _, line in ipairs(data.lines) do
        if UnmetRequirement(line) then return false end
    end
    return true
end

function module.CharacterKeys(includeHidden)
    local db = module.Database()
    local keys, rank = {}, {}
    for index, key in ipairs(db.roleOrder or {}) do rank[key] = rank[key] or index end
    for key, role in pairs(db.characters) do
        if includeHidden or not role.hidden then keys[#keys + 1] = key end
    end
    table.sort(keys, function(left, right)
        local leftLevel = tonumber(db.characters[left].level) or 0
        local rightLevel = tonumber(db.characters[right].level) or 0
        if leftLevel ~= rightLevel then return leftLevel > rightLevel end
        local leftRank, rightRank = rank[left] or math.huge, rank[right] or math.huge
        if leftRank ~= rightRank then return leftRank < rightRank end
        return left < right
    end)
    return keys
end

function module.ManageCharacter(key, action)
    local db = module.Database()
    local role = db.characters[key]
    if not role then return end
    if action == "toggle" then
        role.hidden = not role.hidden
    elseif action == "delete" then
        if key == module.CurrentKey() then return end
        db.characters[key] = nil
        db.roleOrder = module.CharacterKeys(true)
    elseif not role.hidden and (action == "up" or action == "down") then
        local keys = module.CharacterKeys(true)
        local step = action == "up" and -1 or 1
        for index, candidate in ipairs(keys) do
            if candidate == key then
                local nextIndex = index + step
                while keys[nextIndex] and db.characters[keys[nextIndex]].hidden do
                    nextIndex = nextIndex + step
                end
                local neighbor = db.characters[keys[nextIndex]]
                if neighbor and neighbor.level == role.level then
                    keys[index], keys[nextIndex] = keys[nextIndex], keys[index]
                end
                break
            end
        end
        db.roleOrder = keys
    end
end

function module.JournalDay(stamp)
    return type(stamp) == "number" and date("%Y-%m-%d", stamp) or nil
end

function module.DeleteJournalDay(key, fields, day)
    local role = module.Database().characters[key]
    if not role or not day then return end
    for _, field in ipairs(fields) do
        local history = role[field] or {}
        for index = #history, 1, -1 do
            if module.JournalDay(history[index].at) == day then table.remove(history, index) end
        end
    end
end

function module.ToggleWatch(preference, key)
    local prefs = module.Preferences()
    prefs[preference] = prefs[preference] or {}
    local watched = prefs[preference]
    if watched[key] then watched[key] = nil else watched[key] = true end
end

local function Count(items, itemID)
    local count = 0
    for _, item in ipairs(items or {}) do
        if item.id == itemID then count = count + item.count end
    end
    return count
end

local function AddInventoryTooltip(tooltip, data)
    if not tooltip or tooltip:IsForbidden() or type(data) ~= "table" then return end
    if issecretvalue and (issecretvalue(data) or issecretvalue(data.id)) then return end
    local itemID = data.id
    if type(itemID) ~= "number" or not module.Preferences().inventoryTooltip then return end
    local db = module.Database()
    for _, key in ipairs(module.CharacterKeys()) do
        local role = db.characters[key]
        local owned = {}
        for _, source in ipairs({"背包", "银行", "邮箱", "装备"}) do
            local snapshot = module.GetItems(role, source)
            local quantity = snapshot and Count(snapshot.items, itemID) or 0
            if quantity > 0 then owned[#owned + 1] = source .. " " .. quantity end
        end
        if #owned > 0 then
            tooltip:AddLine(role.name .. " · " .. role.realm .. "  " .. table.concat(owned, "  "), 0.75, 0.85, 1)
        end
    end
    local shared = db.sharedBank and Count(db.sharedBank.items, itemID) or 0
    if shared > 0 then tooltip:AddLine("战团银行  " .. shared, 0.75, 0.85, 1) end
end

function module.InstallInventoryTooltip()
    if TooltipDataProcessor and Enum and Enum.TooltipDataType and Enum.TooltipDataType.Item then
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, AddInventoryTooltip)
    elseif GameTooltip and GameTooltip.HasScript and GameTooltip:HasScript("OnTooltipSetItem") then
        GameTooltip:HookScript("OnTooltipSetItem", function(tooltip)
            if tooltip:IsForbidden() or not module.Preferences().inventoryTooltip then return end
            local _, link = tooltip:GetItem()
            AddInventoryTooltip(tooltip, {id=type(link) == "string" and tonumber(link:match("item:(%d+)"))})
        end)
    end
end
