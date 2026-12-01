local addon = WoWTools.lueur
local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:SetScript("OnEvent", function(self, _, name)
    if name ~= "wow_tools" then return end
    self:UnregisterEvent("ADDON_LOADED")
    if WoWTools.thirdParty.IsActive("lueur") then
        for _, initialize in ipairs(addon.sources) do initialize(name, addon) end
        addon.Initialize()
    end
    addon.sources = nil
end)
