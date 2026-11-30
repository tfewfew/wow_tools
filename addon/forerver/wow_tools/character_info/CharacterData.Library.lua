local module = WoWTools.modules.character_info

function module.Preferences()
    local db = module.Database()
    db.preferences = db.preferences or {}
    return db.preferences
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
