local BFChat = LibStub("AceAddon-3.0"):GetAddon("WoWToolsBigFootChannel")
local L = LibStub("AceLocale-3.0"):GetLocale("WoWToolsBigFootChannel")
local MODNAME = "CHATFRAME"
local BFChatFrame = BFChat:NewModule(MODNAME)
local defaults = { profile = { enablechatchannel = false, enablechatchannelmove = false } }
local db
local buttons = {}
local tabs = {
    { text = L.Say, command = "/s ", tooltip = L.SayTooltip },
    { text = L.PartyShort, command = "/p ", tooltip = L.PartyTooltip },
    { text = L.RaidShort, command = "/raid ", tooltip = L.RaidTooltip },
    { text = L.BattleGroundShort, command = "/i ", tooltip = L.BGTooltip },
    { text = L.GuildShort, command = "/g ", tooltip = L.GuildTooltip },
    { text = L.YellShort, command = "/y ", tooltip = L.YellTooltip },
    { text = L.WhisperToShort, command = "/w ", tooltip = L.WhisperTooltip },
    { text = L.OfficerShort, command = "/o ", tooltip = L.OfficerTooltip },
    { text = L.BigFootShort, tooltip = L.BigFootTooltip },
}
local optGetter, optSetter
do
    local mod = BFChatFrame
    function optGetter(info)
        local key = info[#info]
        return db[key]
    end
    function optSetter(info, value)
        local key = info[#info]
        db[key] = value
        mod:Refresh()
    end
end
local function BigFoot_LocateKeyBinding()
    Settings.OpenToCategory(Settings.KEYBINDINGS_CATEGORY_ID or "keybindings")
end
local options
local getOptions = function()
    if not options then
        options = {
            type = "group",
            name = L["ChatFrame"],
            arg = MODNAME,
            get = optGetter,
            set = optSetter,
            args = {
                intro = {
                    order = 1,
                    type = "description",
                    name = L["Fast chat channel provides you easy access to different channels"],
                },
                enablechatchannel = {
                    order = 2,
                    type = "toggle",
                    name = L["Enable channel buttons"],
                    get = function()
                        return BFChat:GetModuleEnabled(MODNAME)
                    end,
                    set = function(info, value)
                        BFChat:SetModuleEnabled(MODNAME, value)
                    end,
                    width = "full",
                },
                showbfckeybinding = {
                    order = 3,
                    type = "execute",
                    name = L["Show BFC keybinding"],
                    func = function()
                        WoWTools.modules.bigfoot_channel.Hide()
                        BigFoot_LocateKeyBinding()
                    end,
                },
                enableRollButton = {
                    order = 4,
                    type = "toggle",
                    name = L["Enable roll buttons"],
                    get = function()
                        return BFChat.db.profile.enableRollButton
                    end,
                    set = function()
                        BFChat:BFChannelRollButton_OnClick()
                    end,
                    width = "full",
                },
                enableReportButton = {
                    order = 5,
                    type = "toggle",
                    name = L["Enable report buttons"],
                    get = function()
                        return BFChat.db.profile.enableReportButton
                    end,
                    set = function()
                        BFChat:BFChannelReportButton_OnClick()
                    end,
                    width = "full",
                },
                enableRaidersButton = {
                    order = 6,
                    type = "toggle",
                    name = L["Enable raiders buttons"],
                    get = function()
                        return BFChat.db.profile.enableRaidersButton
                    end,
                    set = function()
                        BFChat:BFChannelRaidersButton_OnClick()
                    end,
                    width = "full",
                },
            },
        }
    end
    return options
end
local isSecret = issecretvalue or function() return false end
local getActive = ChatFrameUtil and ChatFrameUtil.GetActiveWindow or ChatEdit_GetActiveWindow
local chooseBox = ChatFrameUtil and ChatFrameUtil.ChooseBoxForSend or ChatEdit_ChooseBoxForSend
local activate = ChatFrameUtil and ChatFrameUtil.ActivateChat or ChatEdit_ActivateChat

local function activeChatBox()
    if BFChat:IsChatRestricted() or not getActive or not chooseBox then return end
    local active = getActive()
    local box = active or chooseBox(SELECTED_CHAT_FRAME)
    if not box or (box.IsForbidden and box:IsForbidden()) or box.disableActivate then return end
    if (not active or not box:IsShown()) and (not activate or not pcall(activate, box) or getActive() ~= box) then return end
    return box
end

local function findChannel(wanted, alternate)
    local channels = { GetChannelList() }
    for i = 1, #channels, 3 do
        local id, name = channels[i], channels[i + 1]
        if not isSecret(id) and not isSecret(name) and type(id) == "number" and id > 0 then
            if id == wanted or name == wanted or (alternate and name == alternate) then
                return id
            end
        end
    end
end

function getBigFootChannel()
    return findChannel(L.BigFootChannel, BFChat.nextChannel)
end

local chatTypes = {
    s = "SAY", p = "PARTY", raid = "RAID", i = "INSTANCE_CHAT", bg = "INSTANCE_CHAT",
    g = "GUILD", y = "YELL", o = "OFFICER", w = "WHISPER",
}

-- nil 代表大脚世界频道，数字 1 代表寻求组队，"/1 " 代表频道编号。
local function resolveChannel(command)
    if command == nil then return "CHANNEL", getBigFootChannel() end
    if command == 1 then return "CHANNEL", findChannel(L.LFGChannel) end
    if type(command) ~= "string" then return end
    local token = command:match("^/(%w+)%s*$")
    if not token then return end
    if token:match("^%d+$") then return "CHANNEL", findChannel(tonumber(token)) end
    return chatTypes[token:lower()]
end

-- 只在原生光标处插入，不读取或重写草稿，发送交给玩家按回车完成。
local function insertText(box, text)
    if box and box:IsShown() then
        local ok, result = pcall(box.Insert, box, text)
        if ok and result ~= false then return end
    end
    BFC_Print(string.format(L["Chat input restricted"], text))
end

-- Append reports without reading the draft or replacing selected text.
local function appendReport(box, text)
    box:ClearHighlightText()
    box:SetCursorPosition(box:GetMaxBytes())
    return box:Insert(text)
end

function BFChat:AppendStatReport(text)
    if self:IsReportRestricted() or isSecret(text) or type(text) ~= "string" then return false end
    local box = activeChatBox()
    if not box or not box:IsShown() then return false end
    local ok, inserted = pcall(appendReport, box, text)
    return ok and not isSecret(inserted) and inserted ~= false
end

function BFChat:InsertChatIcon(text)
    if isSecret(text) or type(text) ~= "string" or text == "" then return end
    if self:IsChatRestricted() then return end
    insertText(activeChatBox(), text)
end

function BFC_SetChatType(command)
    if BFChat:IsChatRestricted() then return end
    local chatType, channel = resolveChannel(command)
    if not chatType or (chatType == "CHANNEL" and not channel) then return end
    if chatType == "WHISPER" then
        -- 不猜测密语对象，也不把已有草稿的第一个词当作收件人。
        if not BFChat:CanPrefillChat("/w ") then return end
        local box = activeChatBox()
        local length = box and box:GetNumLetters()
        if isSecret(length) or length ~= 0 then box = nil end
        insertText(box, "/w ")
        return
    end

    local box = activeChatBox()
    if not box then return end
    if box.SetChatType and box.UpdateHeader and (not channel or box.SetChannelTarget) then
        if channel then box:SetChannelTarget(channel) end
        box:SetChatType(chatType)
        box:UpdateHeader()
    else
        if channel then box:SetAttribute("channelTarget", channel) end
        box:SetAttribute("chatType", chatType)
        if box.UpdateHeader then box:UpdateHeader() elseif ChatEdit_UpdateHeader then ChatEdit_UpdateHeader(box) end
    end
end

local function showTab(index, text, command, tooltip)
    local button = buttons[index]
    if not button then
        local name = "BFCChatTab" .. index
        button = _G[name] or CreateFrame("Button", name, UIParent, "BFCChatTabTemplate")
        buttons[index] = button
        button:SetScript("OnEnter", function(self) BigFoot_ShowNewbieTooltip(self.tooltip) end)
        button:SetScript("OnLeave", function() BigFoot_HideNewbieTooltip() end)
    end
    button.text, button.type, button.tooltip = text, command, tooltip
    _G[button:GetName() .. "Text"]:SetText(text)
    button:SetPoint("LEFT", buttons[index - 1] or BFCIconFrameCalloutButton, "RIGHT", 1, 0)
    button:Show()
end

local function positionEditBoxes(offset)
    for i = 1, 10 do
        local frame = _G["ChatFrame" .. i]
        local box = _G["ChatFrame" .. i .. "EditBox"]
        if box then
            box:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", -5, offset)
            box:SetPoint("TOPRIGHT", frame, "BOTTOMRIGHT", 5, offset)
        end
    end
end

local function updateChannels()
    local count = #tabs
    local channels = { GetChannelList() }
    for i = 1, #channels, 3 do
        local id, name = channels[i], channels[i + 1]
        if count == 21 then break end
        if not isSecret(id) and not isSecret(name) and type(id) == "number" and id > 5 then
            count = count + 1
            showTab(count, tostring(id), "/" .. id .. " ", name)
        end
    end
    for i = count + 1, #buttons do buttons[i]:Hide() end
    BFChatFrame_CheckNumber = count
    BFCIconFrameRollButton:SetPoint("LEFT", buttons[count], "RIGHT", 1, 0)
    BFCIconFrameReportButton:SetPoint("LEFT", BFCIconFrameRollButton, "RIGHT", 1, 0)
    BFCIconFrameRaidersButton:SetPoint("LEFT", BFCIconFrameReportButton, "RIGHT", 1, 0)
end

local channelEvents = CreateFrame("Frame")
channelEvents:SetScript("OnEvent", updateChannels)

function BFChatFrame:OnInitialize()
    if not WoWTools.thirdParty.IsActive("bigfoot_channel") then
        self:SetEnabledState(false)
        return
    end
    self.db = BFChat.db:RegisterNamespace(MODNAME, defaults)
    db = self.db.profile
    self:SetEnabledState(BFChat:GetModuleEnabled(MODNAME))
    BFChat:RegisterModuleOptions(MODNAME, getOptions, L["ChatFrame"])
end

function BFChatFrame:Refresh()
end

function BFChatFrame:OnEnable()
    for i, tab in ipairs(tabs) do
        showTab(i, tab.text, tab.command, tab.tooltip)
    end
    channelEvents:RegisterEvent("CHANNEL_UI_UPDATE")
    updateChannels()
    positionEditBoxes(-24)
    BFCChatFrame:Show()
    self:Refresh()
end

function BFChatFrame:OnDisable()
    channelEvents:UnregisterEvent("CHANNEL_UI_UPDATE")
    positionEditBoxes(-2)
    for _, button in ipairs(buttons) do
        button:ClearAllPoints()
        button:Hide()
    end
    self:Refresh()
end
