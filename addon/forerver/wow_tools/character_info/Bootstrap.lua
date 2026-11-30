local module = {sourceVersion = "1.0.0"}
WoWTools.modules.character_info = module
local manager = WoWTools.thirdParty
local pigOptions, originalOpen

local function BeginPigTakeover()
    local isLoaded = C_AddOns and C_AddOns.IsAddOnLoaded or IsAddOnLoaded
    if not isLoaded or not isLoaded("!Pig") or _G.PIG_StatsInfoUI then return end
    local settings = type(_G.PIGA) == "table" and _G.PIGA.StatsInfo
    if type(settings) ~= "table" or settings.Open ~= true then return end
    if not pcall(module.GetWindow) then return end

    -- Pig creates its role-data UI and collectors during PLAYER_LOGIN.
    -- Leave its saved preference intact when the client next writes SavedVariables.
    pigOptions, originalOpen = settings, settings.Open
    settings.Open = false

    local create = type(_G.PIG) == "table" and _G.PIG[1]
    if type(create) == "table" and type(create.PIGModbutton) == "function" then
        pcall(create.PIGModbutton, "角色数据", 134149, "WoWToolsCharacterDataWindow", 10)
    end
end

function module.IsActive()
    return manager.IsActive("character_info")
end

manager.Register("character_info", "角色数据", function() module.Show() end)
local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:SetScript("OnEvent", function(self, event, addon)
    if event == "ADDON_LOADED" and addon == "wow_tools" then
        self:UnregisterEvent("ADDON_LOADED")
        if module.IsActive() then
            self:RegisterEvent("PLAYER_LOGOUT")
            BeginPigTakeover()
        end
    elseif event == "PLAYER_LOGOUT" and pigOptions then
        if type(_G.PIGA) == "table" and _G.PIGA.StatsInfo == pigOptions and pigOptions.Open == false then
            pigOptions.Open = originalOpen
        end
        pigOptions, originalOpen = nil, nil
    end
end)
