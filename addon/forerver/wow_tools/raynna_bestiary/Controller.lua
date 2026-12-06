WoWTools.raynnaBestiary.RegisterSource(function(...)
local _, Addon = ...
local bindingHeld = false

function Addon.InspectHeld()
    local key = Addon.db.bestiary.hoverKey or 'ALT'
    if key == 'BINDING' then return bindingHeld end
    if key == 'SHIFT' then return IsShiftKeyDown() end
    if key == 'CTRL' then return IsControlKeyDown() end
    return IsAltKeyDown()
end

function WoWToolsRaynnaHover(keyState)
    if not Addon.ready or Addon.db.bestiary.hoverKey ~= 'BINDING' then return end
    bindingHeld = keyState == 'down'
    Addon.UpdateHoverInspection()
end

function WoWToolsRaynnaInspect()
    if not Addon.ready then return end
    local guid = UnitGUID('target')
    if (issecretvalue and issecretvalue(guid)) or type(guid) ~= 'string' then return end
    local kind, id = guid:match('^(%a+)%-%d+%-%d+%-%d+%-%d+%-(%d+)%-')
    if not id or (kind ~= 'Creature' and kind ~= 'Vehicle') then return end
    local name, level = UnitName('target'), UnitLevel('target')
    if issecretvalue and issecretvalue(name) then name = nil end
    if issecretvalue and issecretvalue(level) then level = nil end
    Addon.ShowBestiary(Addon.ReferenceMonster(tonumber(id), name, level, true), false, true)
    Addon.StartControllerNavigation()
end

function Addon.SetHoverKey(key)
    bindingHeld = false
    Addon.db.bestiary.hoverKey = key
    Addon.UpdateHoverInspection()
end

local events = CreateFrame('Frame')
events:RegisterEvent('PLAYER_LEAVING_WORLD')
events:SetScript('OnEvent', function() bindingHeld = false end)
end)
