local module = {sourceVersion = "1.1.1"}
WoWTools.modules.character_info = module
local manager = WoWTools.thirdParty

function module.IsActive()
    return manager.IsActive("character_info")
end

manager.Register("character_info", "角色数据", function() module.Show() end)
