-- Check the production skill sampler against each client's native return shapes.
local root = TEST_ROOT or "."
local flavor = assert(TEST_FLAVOR)
local frame = {}
local env = setmetatable({
    CreateFrame = function(kind) assert(kind == "Frame"); return frame end,
    WoWTools = {modules={character_info={}}},
}, { __index = _G })
function frame:RegisterEvent() end
function frame:UnregisterEvent() end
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

if flavor == "forerver" then
    local handlers = assert(FindUpvalue(frame.OnEvent, "handlers"))
    local collectors = assert(FindUpvalue(handlers.SPELL_UPDATE_COOLDOWN, "collect"))
    local studyID = 1225469
    local seconds = 82799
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
            return duration
        end,
        GetSpellCooldown = function(id)
            assert(id == studyID)
            return { startTime=0, duration=0, isEnabled=true }
        end,
    }
    env.C_Traits = {
        GetConfigIDByTreeID = function(treeID)
            assert(treeID == 1187)
            return 4
        end,
        GetNodeInfo = function(configID, nodeID)
            assert(configID == 4 and nodeID == 110284)
            return { entryIDsWithCommittedRanks={136844} }
        end,
    }
    env.C_SpellBook = { IsSpellKnownOrInSpellBook = function() return false end }

    local active = {}
    collectors.studyCooldown(active)
    assert(active.cooldowns[studyID].expires == env.time() + seconds)

    seconds = 0
    local ready = {}
    collectors.studyCooldown(ready)
    assert(ready.cooldowns[studyID].expires == 0, "The committed Legacy talent should be available with a zero cooldown")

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
    print("PASS: forerver Dedicated Study spell duration, committed Legacy node and action slot interfaces.")
end
