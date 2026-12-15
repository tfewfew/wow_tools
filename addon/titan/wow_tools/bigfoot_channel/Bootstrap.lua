-- Extracted from the Forever chat-only BigFoot installation, including embedded Ace3.
local channel = {
    sourceVersion = "3.80.2.279（整合包）",
    sourceCommit = "4fa6dd690a581e9dceee2e368afa9f217eac989d",
}
WoWTools.bigfootChannel = channel

function channel.GetSettings()
    if type(wowDetectorDB) ~= "table" then
        wowDetectorDB = {}
    end
    if type(wowDetectorDB.bigfootChannel) ~= "table" then
        wowDetectorDB.bigfootChannel = {}
    end
    local settings = wowDetectorDB.bigfootChannel
    if type(settings.chat) ~= "table" then
        settings.chat = {}
    end
    if settings.autoJoinWorld == nil then
        settings.autoJoinWorld = true
    end
    return settings
end

if type(BigFoot_ShowNewbieTooltip) ~= "function" then
    function BigFoot_ShowNewbieTooltip(title, text)
        GameTooltip:SetOwner(UIParent, "ANCHOR_CURSOR")
        GameTooltip:SetText(title or "", 1, 0.82, 0)
        if text then
            GameTooltip:AddLine(text, 1, 1, 1, true)
        end
        GameTooltip:Show()
    end
end

if type(BigFoot_HideNewbieTooltip) ~= "function" then
    function BigFoot_HideNewbieTooltip()
        GameTooltip:Hide()
    end
end

local function Show(tab)
    if WoWTools.settings then WoWTools.settings.Open("bigfoot_channel", tab); return end
    if not channel.addon or not channel.addon.db then
        return
    end
    local dialog = LibStub("AceConfigDialog-3.0")
    dialog:Open("WoWToolsBigFootChannel")
    if tab then
        dialog:SelectGroup("WoWToolsBigFootChannel", tab)
    end
end

local function IsShown()
    if WoWTools.settings then return WoWTools.settings.IsGroupShown("bigfoot_channel") end
    local frame = LibStub("AceConfigDialog-3.0").OpenFrames.WoWToolsBigFootChannel
    return frame and frame.frame:IsShown() or false
end

local function Hide()
    if WoWTools.settings then WoWTools.settings.HideGroup("bigfoot_channel"); return end
    LibStub("AceConfigDialog-3.0"):Close("WoWToolsBigFootChannel")
end

WoWTools.modules.bigfoot_channel = {
    Show = Show,
    Hide = Hide,
    IsShown = IsShown,
    Toggle = function()
        if IsShown() then
            Hide()
        else
            Show()
        end
    end,
}
SLASH_WOWTOOLSBIGFOOT1 = "/bigfootchannel"
SLASH_WOWTOOLSBIGFOOT2 = "/bfchat"
SLASH_WOWTOOLSBIGFOOT3 = "/bigfoot"
SlashCmdList.WOWTOOLSBIGFOOT = function(message)
    Show(message and message:lower():match("^filter") and "filters" or nil)
end
SLASH_WOWTOOLSBIGFOOTFILTER1 = "/bffilter"
SlashCmdList.WOWTOOLSBIGFOOTFILTER = function()
    Show("filters")
end
