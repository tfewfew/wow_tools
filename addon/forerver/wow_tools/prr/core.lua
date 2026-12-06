WoWTools.prr.RegisterSource(function(...)
-- core.lua -- initialization: settings from SavedVariables.
-- Called from events/addon_loaded.lua; before that ns.db == nil.

local ADDON, ns = ...

ns.Core = {}

function ns.Core.Init()
    local settings = ns.GetSettings()
    local saved = settings.db.settings
    if type(saved) == "table" and saved.showEnchantCost ~= nil then
        if saved.showRecipeCost == nil then
            saved.showRecipeCost = saved.showEnchantCost
        end
        saved.showEnchantCost = nil
    end
    settings.db = ns.Utilities.Defaults(settings.db, ns.Config.defaults)
    ns.db = settings.db
    if not settings.languageDefaultApplied then
        if ns.db.settings.language == "auto" then ns.db.settings.language = "zh" end
        settings.languageDefaultApplied = true
    end
    for _, key in ipairs({ "itemTooltipVisibility", "gatheringTooltipVisibility" }) do
        if ns.db.settings[key] == "alt" then
            ns.db.settings[key] = ns.Config.defaults.settings[key]
        end
    end
    ns.Localization.SetLanguage(ns.db.settings.language)
    ns.Constants.ADDON_TITLE = ns.Localization.Text("addon.title")
end

-- Reads quietly the recipes whose reagents the base does not know yet
-- (recipes added by Forever), so tooltips get them without any command.
function ns.Core.ScanMissingReagents()
    local spellIDs = ns.Dataflows.RecipeIndex.MissingReagents()
    if #spellIDs > 0 then
        ns.Services.RecipeScan.Start({ spellIDs = spellIDs, quiet = true })
    end
end
end)
