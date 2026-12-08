WoWTools.prr.RegisterSource(function(...)
local ADDON, ns = ...
local Text = ns.Localization.Text

ns.Commands.Add("wrs", {
    helpKey = "waylaid.scan_help",
    run = function()
        local count, result = ns.Services.WaylaidRecipeScan.Scan()
        if not count then
            ns.Utilities.Print(Text("waylaid." .. result))
            return
        end
        ns.Utilities.Print(Text("waylaid.scanned", count, result))
        ns.Components.WaylaidRecipesTab.Refresh()
    end,
})
end)
