-- Check the production skill sampler against each client's native return shapes.
local root = TEST_ROOT or "."
local flavor = assert(TEST_FLAVOR)
local frame = {}
local env = setmetatable({
    CreateFrame = function(kind) assert(kind == "Frame"); return frame end,
    WoWTools = {modules={character_info={}}},
}, { __index = _G })
local registeredEvents = {}
function frame:RegisterEvent(event) registeredEvents[event] = true end
function frame:UnregisterEvent(event) registeredEvents[event] = nil end
function frame:SetScript(event, callback) self[event] = callback end
local source = root .. "/addon/" .. flavor .. "/wow_tools/character_info/"
local chunk = assert(loadfile(source .. "CharacterData.Profile.lua"))
setfenv(chunk, env)
chunk()
local OnProfileEvent = frame.OnEvent
chunk = assert(loadfile(source .. "CharacterData.lua"))
setfenv(chunk, env)
chunk()

local function FindUpvalue(callback, target, visited)
    visited = visited or {}
    if visited[callback] then return end
    visited[callback] = true
    for index = 1, math.huge do
        local name, value = debug.getupvalue(callback, index)
        if not name then return end
        if name == target then return value end
        if type(value) == "function" then
            local found = FindUpvalue(value, target, visited)
            if found then return found end
        end
    end
end
local Skills = assert(FindUpvalue(OnProfileEvent, "CharacterSkills"))
local secret = {}
env.issecretvalue = function(value) return rawequal(value, secret) end
local loaded, queries = 8, 0
local records = {
    [129] = { skillID = 129, name = "急救", rank = 150, maxRank = 225 },
    [171] = { skillID = 171, name = "Alchemy", rank = 225, maxRank = 300 },
    [182] = { skillID = 182, name = "Herbalism", rank = 200, maxRank = 300 },
    [185] = { skillID = 185, name = "Cooking", rank = 100, maxRank = 150 },
    [356] = { skillID = 356, name = "Fishing", rank = 175, maxRank = 225 },
    [794] = { skillID = 794, name = "Archaeology", rank = 0, maxRank = 0 },
}
env.C_SkillInfo = {
    GetNumSkillLines = function() return loaded end,
    GetSkillLineInfoByID = function(id) queries = queries + 1; return records[id] end,
    GetSkillLineInfo = function() error("ID lookup must be independent of visible skill rows") end,
    ExpandSkillHeader = function() error("ID lookup must not change skill headers") end,
    CollapseSkillHeader = function() error("ID lookup must not change skill headers") end,
}
env.GetProfessions = function() error("Native skill APIs take precedence over profession stubs") end
local primary, secondary = Skills()
assert(primary == "171|Alchemy|225|300;182|Herbalism|200|300", primary)
local learnedSecondary = "129|急救|150|225;185|Cooking|100|150;356|Fishing|175|225"
assert(secondary == learnedSecondary, secondary)
env.UnitFullName = function(unit) assert(unit == "player"); return "角色", "服务器" end
env.GetRealmName = function() return "服务器" end
env.time = function() return 12345678 end
env.GetMaxPlayerLevel = function() return 60 end
env.GetMaxLevelForLatestExpansion = env.GetMaxPlayerLevel
env.C_Container = {
    GetContainerNumSlots = function(bag) return bag == 0 and 16 or 0 end,
    GetContainerNumFreeSlots = function(bag) assert(bag == 0); return 0, 0 end,
}
OnProfileEvent(frame, "ADDON_LOADED", "wow_tools")
OnProfileEvent(frame, "PLAYER_ENTERING_WORLD")
local db = env.wowToolsCharacterInfoDB
local role = db.characters["角色@服务器"]
assert(role.secondarySkills == learnedSecondary and role.professions == primary,
    "The shared character record must preserve both skill categories, including First Aid")
assert(role.freeBagSlots == 0 and role.recordedAt == 12345678, "Missing or invalid saved profile fields")
assert(db.realmLevels["服务器"].maxLevel == 60 and db.realmLevels["服务器"].recordedAt == role.recordedAt)
assert(env.wowToolsCharacterRecord == nil and env.wowToolsRealmLevels == nil)
loaded, queries = 0, 0
primary, secondary = Skills()
assert(primary == "?" and secondary == "?" and queries == 0)
loaded = 8
records[171] = secret
primary, secondary = Skills()
assert(primary == "?" and secondary == learnedSecondary)
records[129], records[171], records[182], records[185], records[356] = nil, nil, nil, nil, nil
primary, secondary = Skills()
assert(primary == "" and secondary == "")
records[356] = { name = "Fishing", rank = 0, maxRank = 75 }
primary, secondary = Skills()
assert(primary == "" and secondary == "356|Fishing|0|75")

-- Visible rows can expose a different internal ID for a recognized skill name.
env.C_SkillInfo.GetSkillLineInfoByID = nil
env.C_SkillInfo.GetNumSkillLines = function() return 1 end
env.C_SkillInfo.GetSkillLineInfo = function()
    return { skillID = 900001, name = "Fishing", rank = 125, maxRank = 150, isHeader = false, isCollapsed = false }
end
primary, secondary = Skills()
assert(primary == "" and secondary == "356|Fishing|125|150")

-- Titan's global tuple API remains available when the namespace is absent.
env.C_SkillInfo = false
env.GetNumSkillLines = function() return 3 end
env.GetSkillLineInfo = function(index)
    if index == 1 then return "Mining", false, false, 200, 0, 0, 300 end
    if index == 2 then return "急救", false, false, 150, 0, 0, 225 end
    return "Fishing", false, false, 125, 0, 0, 150
end
primary, secondary = Skills()
assert(primary == "186|Mining|200|300" and secondary == "129|急救|150|225;356|Fishing|125|150")
print("PASS: " .. flavor .. " character skill ID/tuple contracts, unloaded data, unlearned skills and restricted values.")

-- The loading-screen event can show a single-line notice without a global popup slot or timer.
-- Model a recipe API that returns the same cooldown even for ordinary recipes.
chunk = assert(loadfile(source .. "CharacterData.Client.lua"))
setfenv(chunk, env)
chunk()
local recipeIDs = {3859, 18560, 11479, 11480}
local recipeNames = {"碧蓝丝质外衣", "月布", "转化：点铁成金", "转化：秘银点真银"}
local recipeDurations = {[3859]=60, [18560]=60, [11479]=60, [11480]=1.5}
local recipeReads = {}
local function RecipeCooldown(id)
    recipeReads[id] = true
    return assert(recipeDurations[id])
end
local tradeFrame = {IsShown=function() return true end}
if flavor == "titan" then
    env.TradeSkillFrame = tradeFrame
    env.GetTradeSkillLine = function() return "裁缝" end
    env.GetNumTradeSkills = function() return #recipeIDs end
    env.GetTradeSkillInfo = function(index) return recipeNames[index], "optimal" end
    env.GetTradeSkillRecipeLink = function(index) return "|Henchant:" .. recipeIDs[index] .. "|h" end
    env.GetTradeSkillCooldown = function(index) return RecipeCooldown(recipeIDs[index]) end
else
    env.ProfessionsFrame = tradeFrame
    env.C_TradeSkillUI = {
        IsTradeSkillReady=function() return true end,
        IsTradeSkillLinked=function() return false end,
        IsTradeSkillGuild=function() return false end,
        GetBaseProfessionInfo=function() return {professionName="裁缝"} end,
        GetAllRecipeIDs=function() return recipeIDs end,
        GetRecipeInfo=function(id) return {learned=true, name="配方 #" .. id} end,
        GetRecipeCooldown=RecipeCooldown,
    }
end

local label = {}
function label:SetPoint(point) assert(point == "TOP") end
function label:SetWordWrap(wrap) assert(wrap == false) end
function label:SetNonSpaceWrap(wrap) assert(wrap == false) end
function label:SetMaxLines(count) assert(count == 1) end
function label:SetText(text) self.text = text end
function label:GetUnboundedStringWidth() return 418.25 end
function label:GetStringHeight() return 15 end
local messages, scheduled = {}, nil
local name = "WoWToolsCharacterCooldownNotice"
local popup = {}
function popup:CreateFontString(_, layer, font)
    assert(layer == "ARTWORK" and font == "GameFontHighlight")
    return label
end
function popup:SetSize(width, height) assert(width >= 419 and height > 15) end
function popup:SetPoint(point) assert(point == "TOP") end
function popup:SetFrameStrata(strata) assert(strata == "DIALOG") end
function popup:SetClampedToScreen(value) assert(value == true) end
function popup:EnableMouse(value) assert(value == true) end
function popup:SetScript(event, callback) self[event] = callback end
function popup:IsShown() return self.shown end
function popup:Show()
    self.shown = true
    messages[#messages + 1] = label.text
end
function popup:Hide()
    self.shown = false
    if self.OnHide then self:OnHide() end
end
local button = {}
function button:SetSize() end
function button:SetPoint(point) assert(point == "BOTTOM") end
function button:SetText(text) assert(text == "确定") end
function button:SetScript(event, callback) self[event] = callback end
env.UIParent, env.UISpecialFrames = {}, {}
env.StaticPopup_Show = function() error("The reminder must not wait for a shared popup") end
env.CreateFrame = function(kind, frameName, parent, template)
    if kind == "Button" then
        assert(parent == popup and template == "UIPanelButtonTemplate")
        return button
    end
    assert(kind == "Frame" and frameName == name and parent == env.UIParent and template == "BackdropTemplate")
    return popup
end
local character = env.WoWTools.modules.character_info
character.panelStyle = { Backdrop=function(owner, opacity) assert(owner == popup and opacity > 0) end }
character.Preferences = function() return {} end
character.PlayerIdentity = function() return "Alpha", "West" end
character.InstallInventoryTooltip = function() end
env.C_CreatureInfo = { GetClassInfo=function(id) assert(id == 8); return {classFile="MAGE"} end }
env.C_ClassColor = { GetClassColor=function(classFile)
    local colors = {WARRIOR="ffc79c6e", MAGE="ff3fc7eb"}
    return { WrapTextInColorCode=function(_, text) return "|c" .. assert(colors[classFile]) .. text .. "|r" end }
end }
db.characters = {
    ["Alpha@West"]={name="Alpha", classFile="WARRIOR", cooldowns={
        [17187]={name="奥金锭", expires=env.time()},
        [19566]={name="筛盐", expires=env.time()-1},
        [18560]={name="月布", expires=env.time()-1},
    }},
    B={name="Beta", classId=8, cooldowns={
        [19566]={name="筛盐", expires=env.time()+4294967+32580},
        [11479]={name="转化：点铁\r\n成金", expires=env.time()},
        [3859]={name="碧蓝丝质外衣", expires=env.time()},
        [1229504]={name="阵营旗帜", expires=env.time()},
    }},
}
if flavor == "forerver" then
    db.characters.C = {name="Gamma", cooldowns={[1225469]={name="潜心研究", expires=env.time()-1}}}
end
env.C_Timer = { After=function(delay, callback)
    assert(delay == 0 and not scheduled)
    scheduled = callback
end }
frame.OnEvent(frame, "ADDON_LOADED", "wow_tools")
assert(registeredEvents.LOADING_SCREEN_DISABLED)
frame.OnEvent(frame, "LOADING_SCREEN_DISABLED")
assert(not registeredEvents.LOADING_SCREEN_DISABLED and env.UISpecialFrames[1] == name)
assert(not recipeReads[3859] and recipeReads[18560] and recipeReads[11479] and recipeReads[11480],
    "Only recipes with a verified cooldown should reach the native cooldown API")
local cooldowns = db.characters["Alpha@West"].cooldowns
assert(cooldowns[18560].expires == env.time()+60 and cooldowns[11479].expires == env.time()+60)
assert(not cooldowns[3859] and not cooldowns[11480], "Ordinary recipes and a transient GCD must stay out of the record")
assert(not db.characters.B.cooldowns[3859] and not db.characters.B.cooldowns[1229504],
    "Previously unverified cooldowns on offline characters must be removed before displaying notices")
assert(db.characters.B.cooldowns[19566].expires == env.time()+32580,
    "An offline Salt Shaker deadline must not include the unsigned millisecond cycle")
assert(not scheduled and #messages == 1 and messages[1] == "|cffc79c6eAlpha|r 的 奥金锭 CD 已经抵达")
for _, expected in ipairs({"|cffc79c6eAlpha|r 的 筛盐 CD 已经抵达", "|cff3fc7ebBeta|r 的 转化：点铁 成金 CD 已经抵达"}) do
    button:OnClick()
    local callback = assert(scheduled)
    scheduled = nil
    callback()
    assert(messages[#messages] == expected)
end
popup:Hide()
assert(#messages == 3 and not scheduled)
print("PASS: " .. flavor .. " recipe cooldown interfaces, legacy record filtering and class-colored popup text.")

do
    local sample = assert(FindUpvalue(frame.OnEvent, "collect")).salt
    local stamp, clock = 1700000000, 50000
    env.GetServerTime = function() return stamp end
    env.GetTime = function() return clock end
    local function ReadSalt(start, duration, enabled, count, spell)
        env.C_Container.GetItemCooldown = function(id)
            assert(id == 15846)
            return start, duration, enabled
        end
        env.C_Item = {GetItemCount=function(id) assert(id == 15846); return count end}
        env.C_Spell = {GetSpellCooldown=function(id) assert(id == 19566); return spell end}
        local record = {cooldowns={[19566]={expires=stamp+600}}}
        sample(record)
        return record.cooldowns[19566].expires
    end
    -- 71 hours total, 9h 3m remaining. Both raw start values represent the same instant.
    local wrapped = 4294967.296 - 173020.25
    local fallback = {startTime=wrapped, duration=255600, isEnabled=true}
    assert(ReadSalt(wrapped, 255600, 1) == stamp+32580)
    assert(ReadSalt(-173020.25, 255600, 1) == stamp+32580)
    assert(ReadSalt(clock-30, 3600, 1, 1, fallback) == stamp+3570)
    assert(ReadSalt(nil, nil, nil, nil, fallback) == stamp+32580)
    assert(ReadSalt(0, 0, 1, 1, fallback) == 0)
    assert(ReadSalt(0, 0, 1, 0) == stamp+600)
    assert(ReadSalt(0, 0, 0, 1) == stamp+600)
    assert(ReadSalt(secret, 255600, 1) == stamp+600)
    assert(ReadSalt(clock+300, 255600, 1) == stamp+600)
    assert(ReadSalt(clock, 1.5, 1) == stamp+600)
    env.GetServerTime, env.GetTime, env.C_Container.GetItemCooldown, env.C_Item, env.C_Spell = nil, nil, nil, nil, nil
    print("PASS: " .. flavor .. " Salt Shaker item/spell clock, availability and restricted value contracts.")
end

chunk = assert(loadfile(source .. "CharacterData.Library.lua"))
setfenv(chunk, env)
chunk()

local foreignBook = false
local catalogEvent = flavor == "titan" and "TRADE_SKILL_FILTER_UPDATE" or "TRADE_SKILL_DATA_SOURCE_CHANGED"
assert(registeredEvents[catalogEvent] and registeredEvents.NEW_RECIPE_LEARNED)
local collectors = assert(FindUpvalue(frame.OnEvent, "collect"))
if flavor == "titan" then
    local expanded = false
    env.IsTradeSkillLinked = function() return foreignBook end
    env.GetNumTradeSkills = function() return expanded and 2 or 1 end
    env.GetTradeSkillInfo = function(index)
        if index == 1 then return "布甲", "header", nil, expanded end
        assert(index == 2 and expanded)
        return recipeNames[1], "optimal"
    end
    env.ExpandTradeSkillSubClass = function(index) assert(index == 1); expanded = true end
    env.CollapseTradeSkillSubClass = function(index) assert(index == 1 and expanded); expanded = false end
    env.GetTradeSkillRecipeLink = function(index) assert(index == 2 and expanded); return "|Henchant:3859|h" end
    env.TradeSkillFrameEditBox = {GetText=function() return "" end}
    env.TradeSkillFrameAvailableFilterCheckButton = {GetChecked=function() return false end}
    env.GetTradeSkillSubClassFilter = function(index) assert(index == 0); return 1 end
    env.GetTradeSkillInvSlotFilter = env.GetTradeSkillSubClassFilter
    local scan = assert(character.client.KnownRecipes())
    assert(not expanded and scan.complete and scan.recipes[3859].name == recipeNames[1])
    assert(not character.client.KnownRecipes(), "Filter events must not expand the same headers again")
    frame.OnEvent(frame, "TRADE_SKILL_CLOSE")

    env.TradeSkillFrame = nil
    env.CraftFrame = tradeFrame
    env.GetCraftDisplaySkillLine = function() return "附魔", 150, 225 end
    env.GetCraftFilter = function(index) assert(index == 0); return true end
    env.CraftFrameAvailableFilterCheckButton = env.TradeSkillFrameAvailableFilterCheckButton
    env.GetNumCrafts = function() return 1 end
    env.GetCraftInfo = function(index) assert(index == 1); return "附魔胸甲", "", "optimal" end
    env.GetCraftRecipeLink = function(index) assert(index == 1); return "|Henchant:7420|h" end
    local craft = assert(character.client.KnownRecipes())
    assert(craft.key == 333 and craft.recipes[7420].name == "附魔胸甲")
    env.TradeSkillFrame, env.CraftFrame = tradeFrame, nil
else
    local api = env.C_TradeSkillUI
    api.GetAllRecipeIDs = nil
    api.GetFilteredRecipeIDs = function() return {3859, 18560} end
    api.IsNPCCrafting = function() return foreignBook end
    api.GetRecipeInfo = function(id)
        return {name=recipeNames[1], icon=133, learned=id == 3859}
    end
    api.GetRecipeLink = function(id) assert(id == 3859); return "|Henchant:3859|h" end
    local scan = assert(character.client.KnownRecipes())
    assert(not scan.complete and scan.recipes[3859].link == "|Henchant:3859|h" and scan.recipes[18560] == false)
end
local sample = {name="Tailor", realm="West", professions="197|裁缝|125|150",
    recipes={[197]={name="裁缝", recipes={[18560]={name="月布"}}}}}
db.characters["Tailor@West"] = sample
foreignBook = true
collectors.recipes(sample)
assert(sample.recipes[197].recipes[18560] and not sample.recipes[197].recipes[3859],
    "An inspected or NPC recipe list must not become the player's recipe record")
foreignBook = false
collectors.recipes(sample)
assert(sample.recipes[197].recipes[3859].name == recipeNames[1] and not sample.recipes[197].recipes[18560],
    "Known recipes must be saved under the character's profession and remove verified unlearned rows")
character.RecordProfile({name="Tailor", realm="West", professions=""})
assert(not sample.recipes[197], "A removed profession must also remove its recipe record")

local equipment = {
    [5]={level=170}, [11]={level=150}, [12]={level=160},
    [16]={level=155, equipLocation="INVTYPE_WEAPONMAINHAND"}, [17]={level=140}, [18]={},
}
local dualWield = false
env.CanDualWield = function() return dualWield end
env.GetInventoryItemID = function(unit, slot) assert(unit == "player"); return equipment[slot] and slot end
env.GetInventoryItemLink = function(unit, slot) assert(unit == "player" and equipment[slot]); return "equipped:" .. slot end
local function Metadata(link) return assert(equipment[tonumber(link:match("^equipped:(%d+)$"))]) end
local upgrades = character.UpgradeFilter(Metadata)
assert(upgrades({equipLocation="INVTYPE_ROBE", level=171}) and not upgrades({equipLocation="INVTYPE_ROBE", level=170}))
assert(upgrades({equipLocation="INVTYPE_FINGER", level=151}) and not upgrades({equipLocation="INVTYPE_FINGER", level=149}))
assert(upgrades({equipLocation="INVTYPE_TRINKET", level=1}) and not upgrades({equipLocation="INVTYPE_RANGED", level=200}))
assert(not upgrades({equipLocation="INVTYPE_WEAPON", level=145}))
dualWield = true
assert(character.UpgradeFilter(Metadata)({equipLocation="INVTYPE_WEAPON", level=145}))
print("PASS: " .. flavor .. " known recipe, saved profession and live equipped slot interfaces.")

chunk = assert(loadfile(source .. "CharacterData.Materials.lua"))
setfenv(chunk, env)
chunk()
local catalog = character.materialsByItem
local supported = {}
for _, profession in ipairs(character.materialProfessions) do
    assert(not supported[profession[1]])
    supported[profession[1]] = true
end
for _, material in pairs(catalog) do
    assert((material.name == nil or type(material.name) == "string" and material.name ~= "") and next(material.professions))
    for profession in pairs(material.professions) do assert(supported[profession]) end
end
assert(catalog[2589].name == "亚麻布" and catalog[2589].professions[129])
assert(catalog[6291].professions[185] and catalog[6291].professions[356])
assert(catalog[3356].professions[165] and catalog[3356].professions[171])

local savedCharacters, savedSharedBank = db.characters, db.sharedBank
db.characters = {
    ["Alpha@West"]={name="Alpha", realm="West", inventory={
        ["背包"]={items={{id=3356, count=4}, {id=2589, bound=true}}},
        ["银行"]={items={{id=3356, count=3}}},
        ["邮箱"]={items={{id=3356, count=5, cod=200}, {id=6291, count=6}}},
    }},
    ["Alpha@East"]={name="Alpha", realm="East", hidden=true, inventory={
        ["背包"]={items={{id=3356, count=2}, {id=25, count=20}}},
    }},
}
db.sharedBank = {items={{id=3356, count=1}}}
local stock = character.MaterialInventory(db)
db.characters, db.sharedBank = savedCharacters, savedSharedBank
assert(stock[3356].count == 10 and stock[3356].material == catalog[3356])
assert(stock[3356].holders["Alpha（West）"] == 7 and stock[3356].holders["Alpha（East）"] == 2)
assert(stock[3356].holders["战团银行"] == 1 and stock[2589].count == 1 and stock[6291].count == 6)
assert(not stock[25])
print("PASS: " .. flavor .. " offline materials, overlapping profession IDs and saved holder totals.")

if flavor == "forerver" then
    local handlers = assert(FindUpvalue(frame.OnEvent, "handlers"))
    local collectors = assert(FindUpvalue(handlers.SPELL_UPDATE_COOLDOWN, "collect"))
    local studyID = 1225469
    local seconds = 82799
    local reads = 0
    local duration = {
        HasSecretValues = function() return false end,
        GetRemainingDuration = function(self)
            assert(type(self) == "table")
            return seconds
        end,
    }
    env.C_Spell = {
        GetSpellCooldownDuration = function(id, ignoreGCD)
            assert(id == studyID and ignoreGCD == true)
            reads = reads + 1
            return duration
        end,
        GetSpellCooldown = function(id)
            assert(id == studyID)
            return { startTime=0, duration=0, isEnabled=true }
        end,
    }
    local committed = {}
    env.C_Traits = {
        GetConfigIDByTreeID = function(treeID)
            assert(treeID == 1187)
            return 4
        end,
        GetNodeInfo = function(configID, nodeID)
            assert(configID == 4 and nodeID == 110284)
            return {activeEntry={entryID=136844, rank=1}, entryIDsWithCommittedRanks=committed}
        end,
    }
    local spellKnown = false
    env.C_SpellBook = {
        IsSpellKnown = function(id) assert(id == studyID); return spellKnown end,
        IsSpellKnownOrInSpellBook = function() return true end,
    }

    local unlearned = {}
    collectors.studyCooldown(unlearned)
    assert(not unlearned.cooldowns and reads == 0, "An uncommitted talent must not read or record a cooldown")

    committed = {136843}
    local oldExpiry = env.time() - 1
    local legacy = {cooldowns={[studyID]={expires=oldExpiry}}}
    assert(not character.CanDisplayCooldown(studyID, legacy.cooldowns[studyID]))
    collectors.studyCooldown(legacy)
    assert(legacy.cooldowns[studyID].learned == false and reads == 0,
        "A different committed entry must leave the old cooldown hidden without reading a new timer")

    committed = {136844}
    local active = {}
    collectors.studyCooldown(active)
    assert(active.cooldowns[studyID].expires == env.time() + seconds and character.CanDisplayCooldown(studyID, active.cooldowns[studyID]))

    seconds = 0
    local ready = {}
    collectors.studyCooldown(ready)
    assert(ready.cooldowns[studyID].expires == 0 and character.CanDisplayCooldown(studyID, ready.cooldowns[studyID]),
        "A new available talent must record zero remaining seconds")

    committed = {}
    spellKnown = true
    collectors.studyCooldown(legacy)
    assert(legacy.cooldowns[studyID].expires == oldExpiry and character.CanDisplayCooldown(studyID, legacy.cooldowns[studyID]),
        "An exactly known spell must restore the saved expiry while the trait entry is unavailable")
    spellKnown = false
    committed = {136844}

    env.C_ActionBar = {
        FindSpellActionButtons = function(id)
            assert(id == studyID)
            return { 13 }
        end,
        GetActionCooldownDuration = function(slot, ignoreGCD)
            assert(slot == 13 and ignoreGCD == true)
            return { GetRemainingDuration=function() return 620 end }
        end,
    }
    local action = {}
    collectors.studyCooldown(action)
    assert(action.cooldowns[studyID].expires == env.time() + 620, "The action cooldown should supply the active deadline")

    committed = nil
    collectors.studyCooldown(action)
    assert(action.cooldowns[studyID].expires == env.time() + 620, "Unavailable trait data must preserve a confirmed record")
    committed = {}
    collectors.studyCooldown(action)
    assert(action.cooldowns[studyID].learned == false and action.cooldowns[studyID].expires == env.time() + 620,
        "A confirmed talent reset must hide the cooldown and preserve its cached expiry")
    print("PASS: forerver Dedicated Study trait and spellbook proof, saved expiry, spell duration and action slot interfaces.")
end
