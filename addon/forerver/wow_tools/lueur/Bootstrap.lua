local addon = {
    sourceVersion = "2.2.1",
    media = "Interface\\AddOns\\wow_tools\\lueur\\Media\\",
    sources = {},
}
WoWTools.lueur = addon
WoWTools.modules.lueur = addon

function addon.RegisterSource(initialize)
    addon.sources[#addon.sources + 1] = initialize
end

local function Database(root)
    if type(root.lueur) ~= "table" then root.lueur = {} end
    if type(root.lueur.db) ~= "table" then root.lueur.db = {} end
    return root.lueur.db
end

function addon.GetSettings()
    if type(wowDetectorDB) ~= "table" then wowDetectorDB = {} end
    if type(wowToolsCharacterSettings) ~= "table" then wowToolsCharacterSettings = {} end
    return Database(wowDetectorDB), Database(wowToolsCharacterSettings)
end

function addon.OpenSettings()
    WoWTools.settings.Open("lueur")
end

function addon.BuildSettings(parent)
    local panel = CreateFrame("Frame", nil, parent)
    panel:SetAllPoints(parent)
    local note = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    note:SetPoint("TOPLEFT", 16, -16)
    note:SetPoint("RIGHT", panel, "RIGHT", -16, 0)
    note:SetJustifyH("LEFT")

    local open = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    open:SetSize(152, 26)
    open:SetPoint("TOPLEFT", note, "BOTTOMLEFT", 0, -12)
    open:SetText("打开 Lueur 设置")
    open:SetScript("OnClick", function()
        if not addon.db then return end
        if SettingsPanel and SettingsPanel:IsShown() and HideUIPanel then HideUIPanel(SettingsPanel) end
        WoWTools.settings.window:Hide()
        addon.OpenMenu()
    end)
    panel:SetScript("OnShow", function()
        open:SetEnabled(addon.db ~= nil)
        note:SetText(WoWTools.thirdParty.IsActive("lueur")
            and "在游戏选项的「控制」中启用交互键后，Lueur 才能为键鼠的交互目标显示光效。"
            or "Lueur 已停用。可在插件列表中勾选后重载启用。")
    end)
    return panel
end

WoWTools.thirdParty.Register("lueur", "Lueur", addon.OpenSettings)
