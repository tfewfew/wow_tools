WoWTools.prr.RegisterSource(function(...)
-- items.lua -- an item reached the client from the server: save its name
-- (dataflows/item_names.lua) and redraw the item window; the bags changed:
-- the reagents to buy of the leveling plan follow; a skill went up: a plan
-- from the current skill follows; the profession window shows its recipes:
-- the learned ones are remembered (the plan opens them).
-- Reputation and currency events update the Waylaid header.

local ADDON, ns = ...

ns.Events.On("UPDATE_FACTION", ns.Components.WaylaidTab.RefreshStatus)
ns.Events.On("QUEST_LOG_UPDATE", function()
    ns.Components.WaylaidWritsTab.Refresh()
    ns.Components.WaylaidTab.RefreshStatus()
end)
ns.Events.On("CURRENCY_DISPLAY_UPDATE", function(currencyID)
    if currencyID == nil or currencyID == ns.Constants.MERCHANT_FAVOR_CURRENCY_ID then
        ns.Components.WaylaidTab.RefreshStatus()
    end
end)

ns.Events.On("GET_ITEM_INFO_RECEIVED", function(itemID, isSuccess)
    if not ns.db then return end
    if not (itemID and isSuccess) then return end
    -- redraw only for a name that is new to the cache
    local wasKnown = ns.Dataflows.ItemNames.IsKnown(itemID)
    ns.Dataflows.ItemNames.Remember(itemID)
    if not wasKnown then
        ns.Components.ItemWindow.RefreshSoon()
    end
end)

ns.Events.On("BAG_UPDATE_DELAYED", function()
    if not ns.db then return end
    ns.Components.LevelingTab.OnBagsChanged()
end)

ns.Events.On("SKILL_LINES_CHANGED", function()
    if not ns.db then return end
    ns.Components.LevelingTab.OnSkillsChanged()
    ns.Components.ItemWindow.RefreshSoon()
end)

local function RefreshLearnedRecipe(spellID)
    if ns.GameData.RememberLearnedRecipe(spellID) then
        ns.Components.LevelingTab.Refresh()
    end
    ns.Components.ItemWindow.RefreshSoon()
end

ns.Events.On("NEW_RECIPE_LEARNED", function(recipeID)
    if not ns.db then return end
    RefreshLearnedRecipe(recipeID)
end)

ns.Events.On("LEARNED_SPELL_IN_SKILL_LINE", function(spellID)
    if not ns.db or not ns.Dataflows.RecipeIndex.Get(spellID) then return end
    RefreshLearnedRecipe(spellID)
end)

ns.Events.On("SPELLS_CHANGED", function()
    if not ns.db then return end
    ns.Components.ItemWindow.RefreshSoon()
end)

local function RememberLearned()
    if not ns.db then return end
    if ns.GameData.RememberLearnedRecipes() then
        ns.Components.LevelingTab.Refresh()
        ns.Components.ItemWindow.RefreshSoon()
    end
end
ns.Events.On("TRADE_SKILL_SHOW", RememberLearned)
ns.Events.On("TRADE_SKILL_LIST_UPDATE", RememberLearned)

-- a trainer's window: the Current step learns its recipe from it (Learn)
local isTrainerDumped = false
ns.Events.On("TRAINER_SHOW", function()
    if not ns.db then return end
    ns.Dataflows.Trainers.SetWindowOpen(true)
    isTrainerDumped = false
    ns.Components.LevelingTab.Refresh()
end)
-- the list comes after TRAINER_SHOW: the test dump on its first update
ns.Events.On("TRAINER_UPDATE", function()
    if not ns.db then return end
    ns.Components.LevelingTab.Refresh()
    if ns.Config.DEBUG_TRAINER_WINDOW and not isTrainerDumped then
        isTrainerDumped = true
        ns.Dataflows.Trainers.DebugDump(ns.Components.LevelingTab.CurrentStepRecipe())
    end
end)
ns.Events.On("TRAINER_CLOSED", function()
    if not ns.db then return end
    ns.Dataflows.Trainers.SetWindowOpen(false)
    ns.Components.LevelingTab.Refresh()
end)
end)
