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



-- Blizzard ItemArmorSubclass: Cloth 1, Leather 2, Mail 3, Plate 4.
local armorProficiency = {
    WARRIOR=4, PALADIN=4, HUNTER=3, ROGUE=2, PRIEST=1, DEATHKNIGHT=4,
    SHAMAN=3, MAGE=1, WARLOCK=1, MONK=2, DRUID=2, DEMONHUNTER=2, EVOKER=3,
}
local universalArmorSlots = {
    INVTYPE_CLOAK=true, INVTYPE_NECK=true, INVTYPE_FINGER=true, INVTYPE_TRINKET=true, INVTYPE_BODY=true,
    INVTYPE_TABARD=true, INVTYPE_HOLDABLE=true,
}
local dualWield = {WARRIOR=true, HUNTER=true, ROGUE=true, DEATHKNIGHT=true, SHAMAN=true, MONK=true, DEMONHUNTER=true}
local specializedArmor = {
    [6]={WARRIOR=true,PALADIN=true,SHAMAN=true}, -- Shield
    [7]={PALADIN=true}, -- Libram
    [8]={DRUID=true}, -- Idol
    [9]={SHAMAN=true}, -- Totem
    [10]={DEATHKNIGHT=true}, -- Sigil
    [11]={PALADIN=true,DRUID=true,SHAMAN=true,DEATHKNIGHT=true}, -- Relic
}

local weaponProficiency = {
    [0]={WARRIOR=true,PALADIN=true,HUNTER=true,SHAMAN=true,DEATHKNIGHT=true,MONK=true,DEMONHUNTER=true,EVOKER=true}, -- Axe
    [1]={WARRIOR=true,PALADIN=true,HUNTER=true,SHAMAN=true,DEATHKNIGHT=true,EVOKER=true}, -- Two-handed axe
    [2]={WARRIOR=true,HUNTER=true,ROGUE=true}, -- Bow
    [3]={WARRIOR=true,HUNTER=true,ROGUE=true}, -- Gun
    [4]={WARRIOR=true,PALADIN=true,ROGUE=true,PRIEST=true,DEATHKNIGHT=true,SHAMAN=true,MONK=true,DRUID=true,EVOKER=true}, -- Mace
    [5]={WARRIOR=true,PALADIN=true,DEATHKNIGHT=true,SHAMAN=true,DRUID=true,EVOKER=true}, -- Two-handed mace
    [6]={WARRIOR=true,PALADIN=true,HUNTER=true,DEATHKNIGHT=true,MONK=true,DRUID=true}, -- Polearm
    [7]={WARRIOR=true,PALADIN=true,HUNTER=true,ROGUE=true,DEATHKNIGHT=true,MAGE=true,WARLOCK=true,
        MONK=true,DEMONHUNTER=true,EVOKER=true}, -- Sword
    [8]={WARRIOR=true,PALADIN=true,HUNTER=true,DEATHKNIGHT=true,EVOKER=true}, -- Two-handed sword
    [9]={DEMONHUNTER=true}, -- Warglaive
    [10]={WARRIOR=true,HUNTER=true,PRIEST=true,SHAMAN=true,MAGE=true,WARLOCK=true,MONK=true,DRUID=true,EVOKER=true}, -- Staff
    [13]={WARRIOR=true,HUNTER=true,ROGUE=true,SHAMAN=true,MONK=true,DRUID=true,DEMONHUNTER=true,EVOKER=true}, -- Fist weapon
    [15]={WARRIOR=true,HUNTER=true,ROGUE=true,PRIEST=true,SHAMAN=true,MAGE=true,WARLOCK=true,DRUID=true,EVOKER=true}, -- Dagger
    [16]={WARRIOR=true,HUNTER=true,ROGUE=true}, -- Thrown
    [18]={WARRIOR=true,HUNTER=true,ROGUE=true}, -- Crossbow
    [19]={PRIEST=true,MAGE=true,WARLOCK=true}, -- Wand
}

function module.CanEquipItemType(metadata, weapon, classFile)
    local subtype, slot = metadata.subclass, metadata.equipLocation
    if weapon then
        if slot == "INVTYPE_WEAPONOFFHAND" and not dualWield[classFile] then return false end
        if subtype == 14 or subtype == 20 then return true end -- Miscellaneous weapons and fishing poles
        local classes = weaponProficiency[subtype]
        if module.client.rogueOneHandedAxes and subtype == 0 and classFile == "ROGUE" then return true end
        if not module.client.druidPolearms and subtype == 6 and classFile == "DRUID" then return false end
        return classes and classes[classFile] == true
    end
    if universalArmorSlots[slot] or subtype == 0 or subtype == 5 then return true end
    if type(subtype) == "number" and subtype >= 1 and subtype <= 4 then
        return subtype <= (armorProficiency[classFile] or 0)
    end
    local classes = specializedArmor[subtype]
    return classes and classes[classFile] == true
end

local function TooltipLines(reader, item)
    if type(reader) ~= "function" or not item then return nil end
    local ok, data = pcall(reader, item)
    if not ok or not Readable(data) or type(data) ~= "table" then return nil end
    local lines = data.lines
    if Readable(lines) and type(lines) == "table" and #lines > 0 then return lines end
end

local function MeetsItemClassRestriction(lines, className, classFile)
    local format = ITEM_CLASSES_ALLOWED
    local prefix = type(format) == "string" and format:match("^([^%%]+)")
    if not prefix then return true end
    local male = LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[classFile]
    local female = LOCALIZED_CLASS_NAMES_FEMALE and LOCALIZED_CLASS_NAMES_FEMALE[classFile]
    for _, line in ipairs(lines or {}) do
        if Readable(line) and type(line) == "table" then
            if TooltipUtil and TooltipUtil.SurfaceArgs then pcall(TooltipUtil.SurfaceArgs, line) end
            local text = line.leftText
            if Readable(text) and type(text) == "string" then
                text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
                if text:sub(1, #prefix) == prefix then
                    local classes = text:sub(#prefix + 1):gsub("、", ","):gsub("，", ",")
                    for name in classes:gmatch("[^,]+") do
                        local token = name:match("^%s*(.-)%s*$")
                        if token == className or token == male or token == female then return true end
                    end
                    return false
                end
            end
        end
    end
    return true
end

function module.CanWearItem(metadata, link, itemID, className, classFile)
    if not metadata or not metadata.name or not Readable(classFile) or type(classFile) ~= "string" then return false end
    local classes = Enum and Enum.ItemClass
    local weapon, armor = classes and classes.Weapon or 2, classes and classes.Armor or 4
    if metadata.class ~= weapon and metadata.class ~= armor then return false end
    if not metadata.equipLocation or metadata.equipLocation == "" then return false end
    if not module.CanEquipItemType(metadata, metadata.class == weapon, classFile) then return false end

    local tooltip = C_TooltipInfo
    local lines = tooltip and (TooltipLines(tooltip.GetHyperlink, link) or TooltipLines(tooltip.GetItemByID, itemID))
    className = Readable(className) and className or nil
    return MeetsItemClassRestriction(lines, className, classFile)
end

local upgradeSlots = {
    INVTYPE_HEAD={1}, INVTYPE_NECK={2}, INVTYPE_SHOULDER={3}, INVTYPE_CHEST={5},
    INVTYPE_ROBE={5}, INVTYPE_WAIST={6}, INVTYPE_LEGS={7}, INVTYPE_FEET={8},
    INVTYPE_WRIST={9}, INVTYPE_HAND={10}, INVTYPE_FINGER={11, 12}, INVTYPE_TRINKET={13, 14},
    INVTYPE_CLOAK={15}, INVTYPE_WEAPONMAINHAND={16}, INVTYPE_2HWEAPON={16},
    INVTYPE_WEAPONOFFHAND={17}, INVTYPE_SHIELD={17}, INVTYPE_HOLDABLE={17},
    INVTYPE_RANGED={18}, INVTYPE_RANGEDRIGHT={18}, INVTYPE_THROWN={18}, INVTYPE_RELIC={18},
}
local mainHand, eitherHand = {16}, {16, 17}
local titansGripWeapons = {[1]=true, [5]=true, [8]=true}

function module.UpgradeFilter(itemMetadata)
    local equipment, mainWeapon = {}
    if GetInventoryItemID and GetInventoryItemLink then
        for slot = 1, 18 do
            local id = GetInventoryItemID("player", slot)
            if Readable(id) then
                if not id then
                    equipment[slot] = 0
                else
                    local link = GetInventoryItemLink("player", slot)
                    if Readable(link) and link then
                        local item = itemMetadata(link)
                        equipment[slot] = item.level
                        if slot == 16 then mainWeapon = item end
                    end
                end
            end
        end
    end
    local dual = CanDualWield and CanDualWield()
    local gripSpell = module.client.titansGripSpell
    local isKnown = IsPlayerSpell or IsSpellKnown
    local grip = gripSpell and isKnown and isKnown(gripSpell)
    local offHandAvailable = not mainWeapon or mainWeapon.equipLocation ~= "INVTYPE_2HWEAPON"
        or grip and titansGripWeapons[mainWeapon.subclass]
    return function(item)
        local location, level = item.equipLocation, item.level
        if type(level) ~= "number" or level <= 0 then return false end
        local slots = upgradeSlots[location]
        if location == "INVTYPE_WEAPON" then
            slots = dual and eitherHand or mainHand
        elseif location == "INVTYPE_2HWEAPON" and grip and titansGripWeapons[item.subclass] then
            slots = eitherHand
        elseif location == "INVTYPE_WEAPONOFFHAND" and not dual then
            return false
        end
        if not slots then return false end
        for _, slot in ipairs(slots) do
            if equipment[slot] and level > equipment[slot] and (slot ~= 17 or offHandAvailable) then return true end
        end
        return false
    end
end

function module.RestedExperience(record, online, now)
    local maximum = record.xpMaximum
    if type(maximum) ~= "number" or maximum <= 0 then return nil end
    local snapshot = record.offlineRest
    if online or type(snapshot) ~= "table" or snapshot.maximum ~= maximum
        or type(snapshot.at) ~= "number" or type(snapshot.resting) ~= "boolean"
        or type(snapshot.amount) ~= "number" then
        return type(record.restedXP) == "number" and record.restedXP or nil
    end
    -- One 5% segment per eight hours in an inn or city, one quarter as
    -- quickly elsewhere. Rested XP is capped at 150% of the current level.
    local elapsed = math.max(0, now - snapshot.at)
    local rate = snapshot.resting and 20 or 80
    local gained = math.floor(elapsed * maximum / (8 * 3600 * rate))
    return math.min(math.floor(maximum * 1.5), snapshot.amount + gained)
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

function module.CharacterLabels(db)
    local keys, nameCounts, labels = module.CharacterKeys(true), {}, {}
    for _, key in ipairs(keys) do
        local name = db.characters[key].name or key
        labels[key] = name
        nameCounts[name] = (nameCounts[name] or 0) + 1
    end
    for _, key in ipairs(keys) do
        local name = labels[key]
        if nameCounts[name] > 1 then labels[key] = name .. "（" .. (db.characters[key].realm or key) .. "）" end
    end
    return keys, labels
end

function module.MaterialInventory(db)
    local totals = {}
    local function AddInventory(snapshot, holder)
        for _, item in ipairs(snapshot and snapshot.items or {}) do
            local material = module.materialsByItem[item.id]
            local count = item.count or 1
            if material and count > 0 and not item.cod then
                local total = totals[item.id]
                if not total then
                    total = {count=0, holders={}, material=material}
                    totals[item.id] = total
                end
                total.count = total.count + count
                total.holders[holder] = (total.holders[holder] or 0) + count
                total.link = total.link or item.link
            end
        end
    end
    local keys, labels = module.CharacterLabels(db)
    for _, key in ipairs(keys) do
        for _, source in ipairs(module.inventorySources) do
            AddInventory(module.GetItems(db.characters[key], source), labels[key])
        end
    end
    AddInventory(db.sharedBank, ACCOUNT_BANK_PANEL_TITLE or "战团银行")
    return totals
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
