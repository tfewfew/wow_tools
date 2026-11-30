WoWTools.prr.RegisterSource(function(...)
-- window.lua -- commands for the item window, planner and settings:
--   /prr, /prr show  -- show/hide the item window
--   /prr planner     -- show/hide the craft planner
--   /prr options     -- the addon page in the game settings

local ADDON, ns = ...


ns.Commands.Add("show", {
    run = function()
        ns.Components.ItemWindow.Toggle()
    end,
    helpKey = "commands.show.help",
})

ns.Commands.Add("planner", {
    run = function()
        ns.Components.PlannerWindow.Toggle()
    end,
    helpKey = "commands.planner.help",
})

ns.Commands.Add("options", {
    run = function()
        ns.Components.OptionsPanel.Open()
    end,
    helpKey = "commands.options.help",
})
end)
