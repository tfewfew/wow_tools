-- BigFootChat by Terry, rebased on official classic_titan 3.80.2.285 with host integration.
local issecretvalue = issecretvalue or function()
    return false
end
local _
local BFChatAddOn = LibStub("AceAddon-3.0"):NewAddon(
    "WoWToolsBigFootChannel",
    "AceEvent-3.0",
    "AceConsole-3.0",
    "AceHook-3.0",
    "AceTimer-3.0"
)
local L = LibStub("AceLocale-3.0"):GetLocale("WoWToolsBigFootChannel")
local BFC_IconTableMap = {}
local BFC_ReverseIconTableMap = {}
local db
local defaults = {
    profile = {
        enabletimestamp = false,
        enableOldChatFrameStyle = true,
        enableclasscolor = true,
        useshortname = true,
        enablecopy = false,
        enablechatchannelmove = true,
        enableRollButton = true,
        enableReportButton = true,
        enableRaidersButton = true,
        modules = { ["ICONFRAME"] = true, ["CHATFRAME"] = true },
    },
}
local types = Enum and Enum.AddOnRestrictionType
local states = Enum and Enum.AddOnRestrictionState
local getState = C_RestrictedActions and C_RestrictedActions.GetAddOnRestrictionState
local chatRestricted, combatRestricted = false, false
local inCombat = InCombatLockdown()
local pendingChannelSync, announceChannelSync = false, false

local function isChatRestricted()
    return chatRestricted or (C_ChatInfo and C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown()) or false
end

function BFChatAddOn:IsChatRestricted()
    return isChatRestricted()
end

function BFChatAddOn:IsReportRestricted()
    return inCombat or combatRestricted or InCombatLockdown() or isChatRestricted()
end

local syncingWorldChannels, restoreOnDisable = false, false
local restrictionEvents = CreateFrame("Frame")
local function refreshRestrictions(_, eventName, changedType, changedState)
    if eventName == "CHANNEL_UI_UPDATE" or eventName == "UPDATE_CHAT_WINDOWS" then
        if not restoreOnDisable and db.mute and not syncingWorldChannels then
            BFChatAddOn:ApplyWorldChannelMute(true, announceChannelSync)
        end
        return
    end
    if eventName == "PLAYER_REGEN_DISABLED" then
        inCombat = true
    elseif eventName == "PLAYER_REGEN_ENABLED" then
        inCombat = false
    elseif eventName == "PLAYER_ENTERING_WORLD" or not eventName then
        inCombat = InCombatLockdown()
    end

    if types and states and getState then
        -- 限制开始前就会派发事件，Activating 阶段也要立即停用。
        local function restricted(kind)
            if not kind then return false end
            local state = eventName == "ADDON_RESTRICTION_STATE_CHANGED" and changedType == kind and changedState or getState(kind)
            return state ~= states.Inactive
        end
        chatRestricted = restricted(types.Encounter) or restricted(types.ChallengeMode) or restricted(types.PvPMatch) or restricted(types.Chat)
        combatRestricted = restricted(types.Combat)
    end
    if restoreOnDisable then
        if not BFChatAddOn:IsReportRestricted() then
            restoreOnDisable = false
            restrictionEvents:UnregisterAllEvents()
            BFChatAddOn:ApplyWorldChannelMute(false)
        end
        return
    end
    BFChatAddOn:RefreshRestrictedButtons()
    if not BFChatAddOn:IsReportRestricted() then
        if pendingChannelSync then
            BFChatAddOn:ApplyWorldChannelMute(db.mute, announceChannelSync)
        end
        local resume = WoWTools.bigfootChannel.ResumeWorldChannel
        if resume then resume() end
    end
end

restrictionEvents:SetScript("OnEvent", refreshRestrictions)

function BFChatAddOn:CanPrefillChat(text)
    -- Insert 成功后，客户端仍可能在玩家按回车时拦截这条消息。
    if not InCombatLockdown() and not isChatRestricted() then return true end
    BFC_Print(string.format(L["Chat input restricted"], text))
    return false
end

function BFChatAddOn:GetActiveChatBox()
    if isChatRestricted() then return end
    local active = ChatFrameUtil and ChatFrameUtil.GetActiveWindow or ChatEdit_GetActiveWindow
    local box = active and active()
    if box and not (box.IsForbidden and box:IsForbidden()) then return box end
end

local function generateIconMap()
    for index, entry in pairs(BFC_IconTable) do
        BFC_IconTableMap[entry[1]] = entry[2]
    end
    for index, entry in pairs(BFC_IconTable) do
        BFC_ReverseIconTableMap[entry[2]] = entry[1]
    end
end
local function getpoint(point)
    local point, relPoint, relp, xoff, yoff = unpack(point)
    local relObj = _G[relPoint]
    return point, relObj, relp, xoff, yoff
end
local function setpoint(point, relObj, relp, xoff, yoff)
    return { point, relObj:GetName(), relp, xoff, yoff }
end
local function getCurrentFont()
    local _, font = SELECTED_CHAT_FRAME:GetFont()
    font = ceil(font)
    return font
end
local function isTextProcessable(text)
    if type(text) ~= "string" then
        return false
    end
    if issecretvalue(text) then
        return false
    end
    if text == "" then
        return false
    end
    return true
end
function BFC_Print(...)
    local str = ...
    SELECTED_CHAT_FRAME:AddMessage("|cff00adef[" .. L["BFChat"] .. "]|r" .. str)
end
function BFCChatFrame_SavePos(self)
    local point, rel, relp, xoff, yoff = unpack(self.oripoint)
    db.frameposition =
        setpoint(point, rel, relp, xoff + self.endx - self.startx, yoff + self.endy - self.starty)
    self:SetPoint(getpoint(db.frameposition))
end
local function parseText(text)
    if not isTextProcessable(text) then
        return text
    end
    for tag in string.gmatch(text, "({[^}]+})") do
        if BFC_IconTableMap[tag] then
            local fontSize = getCurrentFont()
            text = text:gsub(tag, "|T" .. BFC_IconTableMap[tag] .. ":" .. fontSize .. "|t", 1)
            break
        end
    end
    return text
end
function BFChatAddOn:ReverseParseText(text, font)
    for tag in string.gmatch(text, "|T([^:]+):" .. font .. "|t") do
        if BFC_ReverseIconTableMap[tag] then
            text = string.gsub(text, "|T[^:]+:" .. font .. "|t", BFC_ReverseIconTableMap[tag], 1)
        end
    end
    return text
end
function BFChatAddOn:MaskSystemColoring(flag)
    local m_ChatTypeInfo
    for k, v in pairs(getmetatable(ChatTypeInfo) or {}) do
        if k == "__index" then
            m_ChatTypeInfo = v
        end
    end
    m_ChatTypeInfo = m_ChatTypeInfo or ChatTypeInfo
    if flag then
        for _chatType, _table in pairs(m_ChatTypeInfo) do
            ToggleChatColorNamesByClassGroup(1, _chatType)
        end
    else
        for _chatType, _isColoring in pairs(m_ChatTypeInfo) do
            ToggleChatColorNamesByClassGroup(nil, _chatType)
        end
    end
end
function BFChatAddOn:UnhookEvents()
    self:UnregisterAllEvents()
end
function BFChatAddOn:Refresh()
    local previous = db
    db = self.db.profile
    if previous and previous ~= db then self:ApplyWorldChannelMute(db.mute) end
    BFCChatFrame:SetMovable(db.enablechatchannelmove)
    if WoWTools.bigfootChannel.RefreshCopy then
        WoWTools.bigfootChannel.RefreshCopy()
    end
    BFChatAddOn:MaskSystemColoring(db.enableclasscolor)
    if db and db.frameposition then
        BFCChatFrame:SetPoint(unpack(db.frameposition))
    else
        BFCChatFrame:SetPoint("TOPLEFT", ChatFrame1, "BOTTOMLEFT", -5, -2)
    end
    for name, module in self:IterateModules() do
        if module.db then
            if db.modules[name] then
                self:EnableModule(name)
            else
                self:DisableModule(name)
            end
            module:Refresh()
        end
    end
    if BFChannelMuteButton then
        BFChannel_RefreshMuteButton()
    end
end
function BFChatAddOn:OnInitialize()
    if not WoWTools.thirdParty.IsActive("bigfoot_channel") then
        self:SetEnabledState(false)
        return
    end
    self.db = LibStub("AceDB-3.0"):New(WoWTools.bigfootChannel.GetSettings().chat, defaults, "Default")
    self.db.RegisterCallback(self, "OnProfileChanged", "Refresh")
    self.db.RegisterCallback(self, "OnProfileCopied", "Refresh")
    self.db.RegisterCallback(self, "OnProfileReset", "Refresh")
    db = self.db.profile
    self:SetupOptions()
    generateIconMap()
end
-- Keep reply state outside Blizzard's edit boxes. Never inspect the outgoing message.
local replyChannels = {}
local function isWhisper(channel)
    return channel == "WHISPER" or channel == "BN_WHISPER"
end

local function getChatType(editBox)
    if editBox.GetChatType then return editBox:GetChatType() end
    return editBox:GetAttribute("chatType")
end

local function restoreReplyChannel(editBox)
    local previous = replyChannels[editBox]
    if not previous then return end
    replyChannels[editBox] = nil
    if not db.enableOldChatFrameStyle or isChatRestricted() then return end
    local channel = getChatType(editBox)
    if issecretvalue(channel) or not isWhisper(channel) then return end
    if editBox.SetStickyType and editBox.SetChatType and editBox.UpdateHeader then
        editBox:SetStickyType(previous)
        editBox:SetChatType(previous)
        editBox:UpdateHeader()
    else
        editBox:SetAttribute("stickyType", previous)
        editBox:SetAttribute("chatType", previous)
        if editBox.UpdateHeader then editBox:UpdateHeader() elseif ChatEdit_UpdateHeader then ChatEdit_UpdateHeader(editBox) end
    end
end

local function rememberReplyChannel()
    if not db.enableOldChatFrameStyle then return end
    local editBox = BFChatAddOn:GetActiveChatBox()
    if not editBox then return end
    local channel = getChatType(editBox)
    if issecretvalue(channel) or not isWhisper(channel) then return end
    local previous
    if editBox.GetStickyType then previous = editBox:GetStickyType() else previous = editBox:GetAttribute("stickyType") end
    if issecretvalue(previous) or not previous or isWhisper(previous) then return end
    replyChannels[editBox] = previous
    if editBox.ClearChat then
        if not BFChatAddOn:IsHooked(editBox, "ClearChat") then
            BFChatAddOn:SecureHook(editBox, "ClearChat", restoreReplyChannel)
        end
    elseif ChatEdit_ClearChat and not BFChatAddOn:IsHooked("ChatEdit_ClearChat") then
        BFChatAddOn:SecureHook("ChatEdit_ClearChat", restoreReplyChannel)
    end
end

function BFChatAddOn:EnableOldStyleReply()
    for _, name in ipairs({"ReplyTell", "ReplyTell2"}) do
        if ChatFrameUtil and ChatFrameUtil[name] then
            self:SecureHook(ChatFrameUtil, name, rememberReplyChannel)
        elseif _G["ChatFrame_" .. name] then
            self:SecureHook("ChatFrame_" .. name, rememberReplyChannel)
        end
    end
end

function BFChatAddOn:FCF_FadeInChatFrame(chatFrame)
    BFChannelMuteButton:Show()
    UIFrameFadeIn(BFChannelMuteButton, CHAT_FRAME_FADE_TIME, 0.5, 1)
    if ChannelFilterMuteButton then
        ChannelFilterMuteButton:Show()
        UIFrameFadeIn(ChannelFilterMuteButton, CHAT_FRAME_FADE_TIME, 0.5, 1)
    end
end
function BFChatAddOn:FCF_FadeOutChatFrame(chatFrame)
    UIFrameFadeOut(BFChannelMuteButton, CHAT_FRAME_FADE_OUT_TIME, BFChannelMuteButton:GetAlpha(), 0)
    if ChannelFilterMuteButton then
        UIFrameFadeOut(
            ChannelFilterMuteButton,
            CHAT_FRAME_FADE_OUT_TIME,
            ChannelFilterMuteButton:GetAlpha(),
            0
        )
    end
end
function BFChatAddOn:GetChannelListTab(...)
    return { ... }
end
local channelAbbreviations = {
    ["大脚世界频道"] = "世界",
    ["本地防务"] = "防务",
    ["寻求组队"] = "组队",
    ["新手聊天"] = "新手",
    ["预创建队伍"] = "预建",
}
local function shortenChannelName(
    chatFrame,
    event,
    message,
    speaker,
    language,
    channelName,
    target,
    flags,
    zoneChannelID,
    channelIndex,
    channelBaseName,
    ...
)
    if
        isChatRestricted()
        or not db.useshortname
        or not isTextProcessable(channelName)
        or not isTextProcessable(channelBaseName)
        or issecretvalue(zoneChannelID)
        or issecretvalue(channelIndex)
        or type(zoneChannelID) ~= "number"
        or type(channelIndex) ~= "number"
        or not chatFrame.channelList
    then
        return false
    end

    local channelLength = strlen(channelName)
    local prefix = channelName:match("(%d+. )")
    if not prefix then
        return false
    end

    for full, short in pairs(channelAbbreviations) do
        if channelName:find(full, 1, true) then
            local baseName = strupper(channelBaseName)
            for index, value in pairs(chatFrame.channelList) do
                if isTextProcessable(value) and channelLength > strlen(value) then
                    local zoneID = chatFrame.zoneChannelList and chatFrame.zoneChannelList[index]
                    local matchingZone = zoneChannelID > 0
                        and not issecretvalue(zoneID)
                        and zoneID == zoneChannelID
                    if matchingZone or strupper(value) == baseName then
                        local info = ChatTypeInfo["CHANNEL" .. channelIndex]
                        if not info then
                            return false
                        end
                        local color = CreateColor(info.r, info.g, info.b)
                        local abbreviatedName = prefix .. C_ColorUtil.WrapTextInColor(short, color)
                        return false,
                            message,
                            speaker,
                            language,
                            abbreviatedName,
                            target,
                            flags,
                            zoneChannelID,
                            channelIndex,
                            channelBaseName,
                            ...
                    end
                end
            end
            break
        end
    end
    return false
end

local function filter(chatFrame, event, message, ...)
    if
        isChatRestricted()
        or not BFChatAddOn:GetModuleEnabled("ICONFRAME")
        or not isTextProcessable(message)
        or not message:find("{", 1, true)
    then
        return false
    end
    local ok, text = pcall(parseText, message)
    if ok and text ~= message then
        return false, text, ...
    end
    return false
end
local filterEvents = {
    "CHAT_MSG_CHANNEL",
    "CHAT_MSG_SAY",
    "CHAT_MSG_YELL",
    "CHAT_MSG_RAID",
    "CHAT_MSG_RAID_LEADER",
    "CHAT_MSG_PARTY",
    "CHAT_MSG_PARTY_LEADER",
    "CHAT_MSG_GUILD",
    "CHAT_MSG_AFK",
    "CHAT_MSG_DND",
    "CHAT_MSG_INSTANCE_CHAT",
    "CHAT_MSG_INSTANCE_CHAT_LEADER",
    "CHAT_MSG_WHISPER",
    "CHAT_MSG_WHISPER_INFORM",
}
local function isWorldChannel(name)
    return not issecretvalue(name) and type(name) == "string"
        and (name == L["BigFootChannel"] or name:match("^大脚世界频道%d*$") or name:match("^大腳世界頻道%d*$"))
end

-- The native channel panel toggles one branch at a time. Only mirror primary-window selections.
local function rememberChannelSelection(checked, name)
    if syncingWorldChannels or issecretvalue(checked) or not isWorldChannel(name) then return end
    if not ChatConfigChannelSettings or not ChatConfigChannelSettings:IsVisible()
        or not FCF_GetCurrentChatFrame or FCF_GetCurrentChatFrame() ~= ChatFrame1 then return end
    db.mute = not checked
    BFChannel_RefreshMuteButton()
    BFChatAddOn:ApplyWorldChannelMute(db.mute)
end

function BFChatAddOn:OnEnable()
    restoreOnDisable = false
    if ToggleChatChannel then self:SecureHook("ToggleChatChannel", rememberChannelSelection) end
    restrictionEvents:RegisterEvent("PLAYER_ENTERING_WORLD")
    restrictionEvents:RegisterEvent("ZONE_CHANGED_NEW_AREA")
    restrictionEvents:RegisterEvent("CHANNEL_UI_UPDATE")
    restrictionEvents:RegisterEvent("UPDATE_CHAT_WINDOWS")
    restrictionEvents:RegisterEvent("PLAYER_REGEN_DISABLED")
    restrictionEvents:RegisterEvent("PLAYER_REGEN_ENABLED")
    if types and states and getState
        and (not C_EventUtils or not C_EventUtils.IsEventValid or C_EventUtils.IsEventValid("ADDON_RESTRICTION_STATE_CHANGED")) then
        restrictionEvents:RegisterEvent("ADDON_RESTRICTION_STATE_CHANGED")
    end
    refreshRestrictions()
    for _, event in ipairs(filterEvents) do
        ChatFrameUtil.AddMessageEventFilter(event, filter)
    end
    ChatFrameUtil.AddMessageEventFilter("CHAT_MSG_CHANNEL", shortenChannelName)
    self:SecureHook("FCF_FadeInChatFrame")
    self:SecureHook("FCF_FadeOutChatFrame")
    self:EnableOldStyleReply()
    BFChannel_RefreshMuteButton()
    if db.mute then self:ApplyWorldChannelMute(true) end
end
function BFChatAddOn:OnDisable()
    -- Keep the restriction listener until the main window can be restored.
    restoreOnDisable = db.mute and self:IsReportRestricted()
    if not restoreOnDisable then
        restrictionEvents:UnregisterAllEvents()
        if db.mute then self:ApplyWorldChannelMute(false) end
    end
    pendingChannelSync, announceChannelSync = false, false
    wipe(replyChannels)
    for _, event in ipairs(filterEvents) do
        ChatFrameUtil.RemoveMessageEventFilter(event, filter)
    end
    ChatFrameUtil.RemoveMessageEventFilter("CHAT_MSG_CHANNEL", shortenChannelName)
    self:UnhookAll()
    self:UnhookEvents()
end
function BFChatAddOn:GetModuleEnabled(module)
    return db.modules[module]
end
function BFChatAddOn:SetModuleEnabled(module, value)
    local old = db.modules[module]
    db.modules[module] = value
    if old ~= value then
        if value then
            self:EnableModule(module)
        else
            self:DisableModule(module)
        end
    end
end
function BFChannel_RefreshMuteButton()
    if db.mute then
        BFChannelMuteButtonMute:Show()
    else
        BFChannelMuteButtonMute:Hide()
    end
end
local function primaryHasChannel(chat, channel)
    local contains = chat.ContainsChannel or ChatFrame_ContainsChannel
    if not contains then return nil end
    local subscribed = contains(chat, channel)
    if not issecretvalue(subscribed) and type(subscribed) == "boolean" then
        return subscribed
    end
end

local function setWorldSubscription(chat, channel, enabled)
    local current = primaryHasChannel(chat, channel)
    if current == nil or current == enabled then return false end
    if chat.SetChannelEnabled then
        return pcall(chat.SetChannelEnabled, chat, channel, enabled)
    else
        local add = (ChatFrameUtil and ChatFrameUtil.AddChannel) or ChatFrame_AddChannel
        local remove = (ChatFrameUtil and ChatFrameUtil.RemoveChannel) or ChatFrame_RemoveChannel
        local toggle = add
        if not enabled then toggle = remove end
        if not toggle then return false end
        return pcall(toggle, chat, channel)
    end
end

-- Only the primary window changes. Keep membership and other tabs intact.
function BFChatAddOn:ApplyWorldChannelMute(muted, announce)
    if syncingWorldChannels then return end
    pendingChannelSync = self:IsReportRestricted()
    if pendingChannelSync then
        announceChannelSync = announce or false
        return
    end
    announceChannelSync = false
    local chat = ChatFrame1
    if not chat then return end
    local channels = { GetChannelList() }
    local changed = false
    syncingWorldChannels = true
    for i = 1, #channels, 3 do
        local id, name = channels[i], channels[i + 1]
        if not issecretvalue(id) and type(id) == "number" and id > 0
            and isWorldChannel(name) then
            changed = setWorldSubscription(chat, name, not muted) or changed
        end
    end
    syncingWorldChannels = false
    if not changed then return end
    if announce then
        BFC_Print(muted and L["BigFoot Channel has been blocked"] or L["BigFoot Channel has been unblocked"])
    end
    if ChatConfigChannelSettings and ChatConfigChannelSettings:IsVisible()
        and FCF_GetCurrentChatFrame and FCF_GetCurrentChatFrame() == chat then
        local refresh = ChatConfigChannelSettings_UpdateCheckboxes or ChatConfigChannelSettings_OnShow
        if refresh then refresh() end
    end
end

function BFChannelMuteButton_OnClick()
    local subscribed
    if ChatFrame1 and not pendingChannelSync and not BFChatAddOn:IsReportRestricted() then
        local channel = L["BigFootChannel"]
        local id = GetChannelName(channel)
        if not issecretvalue(id) and type(id) == "number" and id > 0 then
            subscribed = primaryHasChannel(ChatFrame1, channel)
        end
    end
    if subscribed == nil then subscribed = not db.mute end
    db.mute = subscribed
    BFChatAddOn:ApplyWorldChannelMute(db.mute, true)
    BFChannel_RefreshMuteButton()
end
function BFChatAddOn:BFChannelRollButton_OnClick()
    self.db.profile.enableRollButton = not self.db.profile.enableRollButton
    self:GetModule("ICONFRAME"):Refresh()
end
function BFChatAddOn:BFChannelReportButton_OnClick()
    self.db.profile.enableReportButton = not self.db.profile.enableReportButton
    self:GetModule("ICONFRAME"):Refresh()
end
function BFChatAddOn:BFChannelRaidersButton_OnClick()
    self.db.profile.enableRaidersButton = not self.db.profile.enableRaidersButton
    createRaidersFrame()
end
WoWTools.bigfootChannel.addon = BFChatAddOn
