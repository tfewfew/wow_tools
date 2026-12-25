-- Forever native container interfaces at Gethe/wow-ui-source d3c9f5a2632e742b0314bd01ac547abf30d4b8f5.
-- Group native item buttons without changing which container owns them.
local module = { views = {}, settingsHeight = 240, active = false }
WoWTools.bagIntegration = module
local reagentBag = Enum.BagIndex.ReagentBag
local HasCharacterBankTab = WoWTools.compat.HasCharacterBankTab
local installed, applying = false, false
local layoutTimer
local retryLayout = false
local opening
local status = "背包整合已关闭。"
local decorations = {}
local dockedReagent
local inlineReagent
local events = CreateFrame("Frame")
local Reconcile, ScheduleLayout

local function Config()
    if type(wowDetectorDB) ~= "table" then return end
    if type(wowDetectorDB.bagIntegration) ~= "table" then wowDetectorDB.bagIntegration = {} end
    return wowDetectorDB.bagIntegration
end

function module.IsEnabled()
    local config = Config()
    return config and config.enabled == true or false
end

local function Readable(value)
    return not (issecretvalue and issecretvalue(value))
end

local function Integer(value)
    return Readable(value) and type(value) == "number" and value >= 0
        and value <= 2147483647 and value == math.floor(value)
end

local function Finite(value)
    return Readable(value) and type(value) == "number" and value == value and math.abs(value) < math.huge
end

local anchorPoints = {
    TOPLEFT = true, TOP = true, TOPRIGHT = true,
    LEFT = true, CENTER = true, RIGHT = true,
    BOTTOMLEFT = true, BOTTOM = true, BOTTOMRIGHT = true,
}

local function SavedPosition()
    local config = Config()
    local position = config and config.position
    if type(position) == "table" and Finite(position.x) and Finite(position.y)
        and anchorPoints[position.point or "TOPLEFT"] and anchorPoints[position.relativePoint or "TOPLEFT"] then
        return position
    end
end

local function SavePosition(frame)
    if not module.active then return end
    local config = Config()
    if not config then return end
    local scale, parentScale = frame:GetEffectiveScale(), UIParent:GetEffectiveScale()
    if not (Finite(scale) and scale > 0 and Finite(parentScale) and parentScale > 0) then return end
    local ratio = scale / parentScale
    -- Anchors remain readable during OnHide even when the visible rect is unavailable.
    local point, relative, relativePoint, offsetX, offsetY = frame:GetPoint(1)
    if (relative == UIParent or relative == nil) and anchorPoints[point] and anchorPoints[relativePoint]
        and Finite(offsetX) and Finite(offsetY) then
        local x, y = offsetX * ratio, offsetY * ratio
        if Finite(x) and Finite(y) then
            config.position = {point = point, relativePoint = relativePoint, x = x, y = y}
        end
        return
    end
    local left, top = frame:GetLeft(), frame:GetTop()
    local parentLeft, parentTop = UIParent:GetLeft(), UIParent:GetTop()
    if not (Finite(left) and Finite(top) and Finite(parentLeft) and Finite(parentTop)) then return end
    local x, y = left * ratio - parentLeft, top * ratio - parentTop
    if Finite(x) and Finite(y) then config.position = {x = x, y = y} end
end

local function ApplyScale(frame)
    if Readable(frame.suofang) and type(frame.suofang) == "number" and frame.suofang > 0 then
        frame:SetScale(frame.suofang)
    end
end

local function RestorePosition()
    local frame = ContainerFrameCombinedBags
    local position = SavedPosition()
    if not module.active or not position then return end
    ApplyScale(frame)
    local scale, parentScale = frame:GetEffectiveScale(), UIParent:GetEffectiveScale()
    if not (Finite(scale) and scale > 0 and Finite(parentScale) and parentScale > 0) then return end
    local ratio = parentScale / scale
    frame:ClearAllPoints()
    frame:SetPoint(position.point or "TOPLEFT", UIParent, position.relativePoint or "TOPLEFT",
        position.x * ratio, position.y * ratio)
end

local function Conflict()
    for _, name in ipairs({"Bagnon", "Bagnonium", "Combuctor", "Baganator", "AdiBags", "BetterBags", "ArkInventory", "Sorted"}) do
        if C_AddOns.IsAddOnLoaded(name) then return name end
    end
    local elvBags = ElvUI and ElvUI[1] and ElvUI[1].private and ElvUI[1].private.bags
    if C_AddOns.IsAddOnLoaded("ElvUI") and (not elvBags or elvBags.enable ~= false) then return "ElvUI" end
    local nduiBags = NDui and NDui[2] and NDui[2].db and NDui[2].db.Bags
    if C_AddOns.IsAddOnLoaded("NDui") and (not nduiBags or nduiBags.Enable ~= false) then return "NDui" end
end

local function UpdateViews()
    for _, view in ipairs(module.views) do
        view.enabled:SetChecked(module.IsEnabled())
        view.status:SetText(status)
    end
end

local function HideDecorations()
    for _, decoration in pairs(decorations) do
        decoration.label:Hide()
        decoration.line:Hide()
    end
end

local function GetShownReagent()
    local frame = ContainerFrame6 -- The dedicated reagent-capable container in Forever's ContainerFrame.xml.
    return frame and frame:IsShown() and frame:GetBagID() == reagentBag and frame
end

-- When the client only generates bags 0-4, give bag 5 its own
-- buttons without opening ContainerFrame6 or touching either native pool.
-- The XML template owns clicks, dragging, stack splitting and tooltips.
local function HideInlineReagent()
    if not inlineReagent or not inlineReagent:IsShown() then return end
    inlineReagent:UnregisterAllEvents()
    inlineReagent:CancelRefresh()
    inlineReagent:Hide()
    inlineReagent.size = 0
end

local function InlineReagentEvent(self, event, bagID)
    if event == "BAG_UPDATE" then
        if Readable(bagID) and bagID == reagentBag then self.dirty = true end
    elseif event == "BAG_UPDATE_DELAYED" then
        local count = C_Container.GetContainerNumSlots(reagentBag)
        if not Integer(count) or count ~= self.size then
            ScheduleLayout()
        elseif self.dirty then
            self.dirty = nil
            ContainerFrameMixin.AddItemsForRefresh(self)
        end
    elseif event == "INVENTORY_SEARCH_UPDATE" then
        ContainerFrameMixin.UpdateSearchResults(self)
    elseif event == "BAG_UPDATE_COOLDOWN" then
        ContainerFrameMixin.UpdateCooldowns(self)
    elseif event == "ITEM_LOCK_CHANGED" then
        if Readable(bagID) and bagID == reagentBag then ContainerFrame_UpdateLocked(self) end
    else
        ContainerFrameMixin.AddItemsForRefresh(self)
    end
end

local function AppendInlineReagent(frame, buttons)
    local view = inlineReagent
    local count = C_Container.GetContainerNumSlots(reagentBag)
    if not Integer(count) or count == 0 then HideInlineReagent() return end
    local resized = view.size ~= count
    for slot = count + 1, #view.Items do view.Items[slot]:Hide() end
    view.size = count
    for slot = 1, count do
        local button = view.Items[slot]
        if not button then
            button = CreateFrame("ItemButton", nil, view, "ContainerFrameItemButtonTemplate")
            view.Items[slot] = button
            button:Initialize(view, reagentBag, slot)
        end
        button:SetFrameLevel(frame:GetFrameLevel() + 2)
        button:Show()
        buttons[#buttons + 1] = button
    end
    if resized then
        view.dirty = nil
        ContainerFrameMixin.AddItemsForRefresh(view)
        if view.refresh then view:UpdateItems() end
    end
end

local function ShowInlineReagent(frame)
    if not inlineReagent then
        local view = CreateFrame("Frame", nil, frame)
        view:SetAllPoints(frame)
        view:SetID(reagentBag)
        view.Items, view.size = {}, 0
        view.GetBagSize = function(self) return self.size end
        view.GetBagID = ContainerFrameMixin.GetBagID
        view.IsCombinedBagContainer = ContainerFrameMixin.IsCombinedBagContainer
        view.EnumerateValidItems = ContainerFrameMixin.EnumerateValidItems
        view.CancelRefresh = ContainerFrameMixin.CancelRefresh
        view.UpdateItems = ContainerFrameMixin.UpdateItems
        view:SetScript("OnEvent", InlineReagentEvent)
        inlineReagent = view
    end
    inlineReagent:RegisterEvent("BAG_UPDATE")
    inlineReagent:RegisterEvent("BAG_UPDATE_DELAYED")
    inlineReagent:RegisterEvent("BAG_NEW_ITEMS_UPDATED")
    inlineReagent:RegisterEvent("BAG_UPDATE_COOLDOWN")
    inlineReagent:RegisterEvent("INVENTORY_SEARCH_UPDATE")
    inlineReagent:RegisterEvent("ITEM_LOCK_CHANGED")
    inlineReagent:Show()
end

local function RememberReagentAnchor(dock)
    local frame = dock.frame
    local point, relative, relativePoint, x, y = frame:GetPoint(1)
    if point == "TOPRIGHT" and relative == UIParent and relativePoint == "BOTTOMLEFT" and x == -32 and y == -32 then return end
    dock.anchor = point and {point, relative, relativePoint, x, y}
end

local function RestoreReagentLayout()
    local dock = dockedReagent
    if not dock then return end
    dockedReagent = nil
    local frame = dock.frame
    for button, level in pairs(dock.buttonLevels) do
        button:ClearAllPoints()
        button:SetParent(frame)
        button:SetFrameLevel(level)
    end
    frame:SetClampedToScreen(dock.clamped)
    frame:ClearAllPoints()
    if dock.anchor then frame:SetPoint(unpack(dock.anchor, 1, 5)) end
    if frame:IsShown() then frame:UpdateItemLayout() end
end

local function DockReagent(reagent)
    if not dockedReagent then
        dockedReagent = {frame = reagent, clamped = reagent:IsClampedToScreen(), buttonLevels = {}}
        RememberReagentAnchor(dockedReagent)
    end
    -- Keep the native bag and its pool active. The window chrome can sit off-screen because
    -- the items are parented to the visible combined window for mouse hit testing.
    reagent:SetClampedToScreen(false)
    reagent:ClearAllPoints()
    reagent:SetPoint("TOPRIGHT", UIParent, "BOTTOMLEFT", -32, -32)
    return dockedReagent.buttonLevels
end

local function BagGroup(bagID)
    if bagID == 0 then return 1 end
    if bagID == reagentBag then return 2 end
    if C_Container.GetContainerNumSlots(bagID) == 0 then return 1 end
    local ok, _, family = pcall(C_Container.GetContainerNumFreeSlots, bagID)
    if not ok or not Integer(family) then return end
    -- Arrow and bullet bag families are bits 1 and 2 on this client.
    if bit.band(family, 3) ~= 0 then return 3 end
    local inventoryID = C_Container.ContainerIDToInventoryID(bagID)
    local link = GetInventoryItemLink("player", inventoryID)
    if Readable(link) and link then
        local info = { pcall(C_Item.GetItemInfoInstant, link) }
        if info[1] and Readable(info[7]) and info[7] == Enum.ItemClass.Quiver then return 3 end
    end
    return family == 0 and 1 or 2
end

local function Layout(bankLayout)
    local frame = ContainerFrameCombinedBags
    -- Native bag reflows also run in combat, and their grouped geometry must follow.
    if not module.active or not frame:IsShown() then return end
    local conflict = Conflict()
    if conflict or InputUtil.IsGamepadUIEnabled() then Reconcile() return end
    local groups = {{}, {}, {}}
    local groupByBag = {}
    for _, button in frame:EnumerateValidItems() do
        local bagID = button:GetBagID()
        if bagID >= 0 and bagID <= reagentBag then
            local group = groupByBag[bagID] or BagGroup(bagID)
            if not group then
                retryLayout = true
                events:RegisterEvent("BAG_UPDATE_DELAYED")
                status = "背包类型暂不可读，等待背包数据更新。"
                UpdateViews()
                return
            end
            groupByBag[bagID] = group
            groups[group][#groups[group] + 1] = button
        end
    end
    local template = C_XMLUtil.GetTemplateInfo(frame.itemButtonPool:GetTemplate())
    local columns = frame.meihang or frame:GetColumns()
    if not Integer(columns) or columns < 1 or not template then return end
    local reagent = GetShownReagent()
    local hasReagentSlots = groupByBag[reagentBag] ~= nil
    if reagent then
        local buttonLevels = DockReagent(reagent)
        for _, button in reagent:EnumerateValidItems() do
            if not bankLayout or button:IsShown() then
                if button:GetParent() ~= frame then
                    buttonLevels[button] = buttonLevels[button] or button:GetFrameLevel()
                    button:SetParent(frame)
                end
                button:SetFrameLevel(frame:GetFrameLevel() + 1)
                groups[2][#groups[2] + 1] = button
                hasReagentSlots = true
            end
        end
    else
        RestoreReagentLayout()
    end
    if hasReagentSlots then
        HideInlineReagent()
    else
        -- Merchant and bank OpenAllBags can return with only the backpack
        -- visible. Fill missing slots without re-entering native bag generation.
        local merchantShown = MerchantFrame and MerchantFrame:IsShown()
        if (bankLayout or merchantShown) and ContainerFrameMixin and not (inlineReagent and inlineReagent:IsShown()) then
            local count = C_Container.GetContainerNumSlots(reagentBag)
            if Integer(count) and count > 0 then ShowInlineReagent(frame) end
        end
        if inlineReagent and inlineReagent:IsShown() then AppendInlineReagent(frame, groups[2]) end
    end
    local itemWidth, itemHeight = template.width, template.height
    local width = columns * itemWidth + (columns - 1) * 5 + frame:GetPaddingWidth()
    local offset, visibleGroups = 64, 0
    local labels = {"普通背包", "材料袋", "弹药袋"}
    HideDecorations()
    for groupIndex, buttons in ipairs(groups) do
        if #buttons > 0 then
            table.sort(buttons, function(left, right)
                if left:GetBagID() == right:GetBagID() then return left:GetID() < right:GetID() end
                return left:GetBagID() < right:GetBagID()
            end)
            local decoration = decorations[groupIndex]
            if not decoration then
                decoration = {label = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall"),
                    line = frame:CreateTexture(nil, "ARTWORK")}
                decoration.line:SetHeight(1)
                decoration.line:SetColorTexture(0.45, 0.45, 0.45, 1)
                decorations[groupIndex] = decoration
            end
            if visibleGroups > 0 then
                decoration.line:ClearAllPoints()
                decoration.line:SetPoint("TOPLEFT", frame, "TOPLEFT", 8, -offset - 10)
                decoration.line:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -8, -offset - 10)
                decoration.line:Show()
                offset = offset + 22
            end
            decoration.label:ClearAllPoints()
            decoration.label:SetPoint("TOPLEFT", frame, "TOPLEFT", 8, -offset)
            decoration.label:SetText(labels[groupIndex])
            decoration.label:Show()
            offset = offset + 18
            for index, button in ipairs(buttons) do
                local column = (index - 1) % columns
                local row = math.floor((index - 1) / columns)
                button:ClearAllPoints()
                button:SetPoint("TOPLEFT", frame, "TOPLEFT", 8 + column * (itemWidth + 5), -offset - row * (itemHeight + 5))
            end
            offset = offset + math.ceil(#buttons / columns) * (itemHeight + 5) - 5
            visibleGroups = visibleGroups + 1
        end
    end
    frame:SetSize(width, offset + frame:CalculateExtraHeight() + 12)
    NineSliceUtil.UpdateCornerCropping(frame, frame:GetHeight())
    frame:LayoutAddSlots()
    -- Native opening and movement addons own the window anchors during item reflows.
    ApplyScale(frame)
    retryLayout = false
    events:UnregisterEvent("BAG_UPDATE_DELAYED")
    status = "背包整合已开启，按普通背包、材料袋、弹药袋分区显示。"
    UpdateViews()
end

local function IsBankShown()
    return BankFrame and BankFrame:IsShown()
end

ScheduleLayout = function()
    if not module.active or layoutTimer or not ContainerFrameCombinedBags:IsShown() then return end
    -- Run after native and !Pig layout hooks, including hooks installed later.
    layoutTimer = C_Timer.NewTimer(0, function()
        layoutTimer = nil
        local restoreAnchor = opening == "bank" or opening == "reagent"
        opening = nil
        Layout(IsBankShown())
        if restoreAnchor and ContainerFrameCombinedBags:IsShown() then RestorePosition() end
    end)
end

local function FinishOpeningLayout()
    opening = nil
    if layoutTimer then
        layoutTimer:Cancel()
        layoutTimer = nil
    end
    Layout()
    RestorePosition()
end

-- BankFrame:OnShow calls OpenAllBags before selecting its tab. Generating another
-- bag from an addon also writes the native bag manager and its button pools.
-- Keep all bag opens, closes and combined-mode changes on the client's own path:
-- even after the bank closes, item clicks still read BankPanel.bankType.
local function CanPositionBags()
    return module.active and not InputUtil.IsGamepadUIEnabled() and not IsBankShown()
end

local function NativeReady()
    local frame = ContainerFrameCombinedBags
    return frame and type(frame.EnumerateValidItems) == "function" and type(frame.UpdateItemSlots) == "function"
        and type(frame.UpdateItemLayout) == "function" and type(frame.UpdateFrameSize) == "function"
        and EventRegistry and type(EventRegistry.RegisterCallback) == "function"
        and type(ContainerFrame_GenerateFrame) == "function" and type(UpdateContainerFrameAnchors) == "function"
        and type(C_Timer.NewTimer) == "function"
end

local function InstallHooks()
    if installed then return end
    installed = true
    local frame = ContainerFrameCombinedBags
    -- The bank's OnShow runs OpenAllBags before the protected first-tab purchase.
    -- Defer geometry writes during that native call; ordinary bag opens still finish synchronously.
    hooksecurefunc(frame, "UpdateItemSlots", function(self)
        if not CanPositionBags() then return end
        -- Native generation creates the slots before Show, so prepare the opening anchor here.
        if not self:IsShown() then RestorePosition() end
    end)
    hooksecurefunc(frame, "UpdateItemLayout", ScheduleLayout)
    hooksecurefunc(frame, "UpdateFrameSize", ScheduleLayout)
    if ContainerFrame6 then
        -- The backpack binding and equipped bags use this toggle. A bank
        -- opening is handled separately by the deferred layout.
        if type(ToggleBackpack_Combined) == "function" and ContainerFrameMixin then
            hooksecurefunc("ToggleBackpack_Combined", function()
                if not CanPositionBags() or not frame:IsShown() or GetShownReagent() then return end
                local count = C_Container.GetContainerNumSlots(reagentBag)
                if not Integer(count) or count == 0 then return end
                ShowInlineReagent(frame)
                Layout()
            end)
        end
        -- Native Open All Bags generates the reagent container after the backpack.
        -- Remember the combined anchor before the client's window placement pass.
        hooksecurefunc(ContainerFrame6, "UpdateItemSlots", function(container)
            if container:GetBagID() ~= reagentBag then return end
            if IsBankShown() then ScheduleLayout() return end
            HideInlineReagent()
            if CanPositionBags() and frame:IsShown() then
                SavePosition(frame)
                opening = "reagent"
            end
        end)
        hooksecurefunc(ContainerFrame6, "UpdateItemLayout", function(container)
            if container:GetBagID() == reagentBag then ScheduleLayout() end
        end)
        hooksecurefunc("UpdateContainerFrameAnchors", function()
            if dockedReagent then RememberReagentAnchor(dockedReagent) end
            if GetShownReagent() then ScheduleLayout() end
        end)
    end
    frame:HookScript("OnShow", function()
        if not module.active then return end
        opening = IsBankShown() and "bank" or "bag"
        if opening == "bag" then RestorePosition() end
        ScheduleLayout()
    end)
    hooksecurefunc("ContainerFrame_GenerateFrame", function(container)
        if container == ContainerFrame6 and opening == "reagent" and CanPositionBags() then
            FinishOpeningLayout()
            return
        end
        if container ~= frame or opening ~= "bag" then return end
        -- Generation reanchors after Show. Finish in this call, before the first rendered frame.
        FinishOpeningLayout()
    end)
    -- Native OnHide emits this event before rearranging windows and !Pig's saved-point hook.
    EventRegistry:RegisterCallback("ContainerFrame.CloseBag", function(_, container)
        if container == frame then
            HideInlineReagent()
            if opening ~= "bank" and opening ~= "reagent" then SavePosition(container) end
            opening = nil
            RestoreReagentLayout()
        elseif container == ContainerFrame6 then
            -- The reagent frame reanchors open bags after this event and before its toggle returns.
            if container:GetBagID() == reagentBag and frame:IsShown() and CanPositionBags() then
                SavePosition(frame)
                opening = "reagent"
            end
            RestoreReagentLayout()
            ScheduleLayout()
        end
    end, module)
end

local function ApplyActive(enabled)
    local wasActive = module.active
    module.active = enabled
    if enabled then
        InstallHooks()
        ScheduleLayout()
    elseif wasActive then
        HideInlineReagent()
        HideDecorations()
        RestoreReagentLayout()
        opening = nil
        retryLayout = false
        events:UnregisterEvent("BAG_UPDATE_DELAYED")
        local frame = ContainerFrameCombinedBags
        if frame:IsShown() then
            frame:UpdateFrameSize()
            frame:UpdateItemLayout()
        end
    end
end

Reconcile = function()
    if applying then return end
    if InCombatLockdown() then
        status = "设置已保存，脱战后应用背包布局。"
        UpdateViews()
        return
    end
    applying = true
    local config = Config()
    local enabled = config and config.enabled == true
    local conflict = enabled and Conflict()
    local gamepad = enabled and InputUtil and InputUtil.IsGamepadUIEnabled()
    if not config or not NativeReady() then
        status = enabled and "等待原生背包界面加载。" or "背包整合已关闭。"
    else
        local combined = GetCVar("combinedBags") == "1"
        ApplyActive(enabled and not conflict and not gamepad and combined)
        if conflict then
            status = "已暂停背包整合，" .. conflict .. " 正在接管背包。停用对应背包模块或插件并重载后可启用。"
        elseif gamepad then
            status = "手柄背包模式下暂停分区，使用客户端布局。"
        elseif enabled and not combined then
            status = "请在游戏选项中开启原生合并背包，开启后自动应用分区。"
        else
            status = enabled and "背包整合已开启，打开背包后显示分区。" or "背包整合已关闭。"
        end
    end
    applying = false
    UpdateViews()
end

function module.SetEnabled(enabled)
    local config = Config()
    if not config then return false end
    config.enabled = enabled == true
    Reconcile()
    return true
end

function module.BuildSettings(parent)
    local view = {}
    module.views[#module.views + 1] = view
    view.enabled = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    view.enabled:SetPoint("TOPLEFT", 4, -8)
    view.enabled:SetSize(28, 28)
    local label = parent:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    label:SetPoint("LEFT", view.enabled, "RIGHT", 4, 0)
    label:SetText("启用背包整合")
    local hint = parent:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    hint:SetPoint("TOPLEFT", 8, -48)
    hint:SetJustifyH("LEFT")
    hint:SetText("开启原生合并背包后，单击行囊、普通背包或弹药袋即可同时显示材料袋。打开商店或银行时也会在整合背包内显示已装备的材料袋。")
    local compatibility = parent:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    compatibility:SetPoint("TOPLEFT", 8, -110)
    compatibility:SetJustifyH("LEFT")
    compatibility:SetText("使用原生物品格子。兼容 !Pig 的行数、缩放与物品标记。检测到完整接管背包的插件时自动暂停。安装更新后首次使用需 /reload。")
    view.status = parent:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    view.status:SetPoint("TOPLEFT", 8, -180)
    view.status:SetJustifyH("LEFT")
    view.enabled:SetScript("OnClick", function(self) module.SetEnabled(self:GetChecked()) end)
    local function Resize()
        local width = math.max(320, parent:GetWidth() - 16)
        hint:SetWidth(width)
        compatibility:SetWidth(width)
        view.status:SetWidth(width)
    end
    parent:SetScript("OnSizeChanged", Resize)
    parent:SetScript("OnShow", UpdateViews)
    Resize()
    UpdateViews()
end

events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("CVAR_UPDATE")
events:RegisterEvent("MERCHANT_SHOW")
events:RegisterEvent("BANKFRAME_OPENED")
events:RegisterEvent("BANK_TABS_CHANGED")
events:SetScript("OnEvent", function(_, event, name)
    if event == "MERCHANT_SHOW" or event == "BANKFRAME_OPENED" or event == "BANK_TABS_CHANGED" then
        if event ~= "MERCHANT_SHOW" then HasCharacterBankTab() end
        -- A backpack that was already visible gets no new OnShow.
        ScheduleLayout()
        return
    end
    if event == "BAG_UPDATE_DELAYED" then
        if retryLayout then ScheduleLayout() end
        return
    end
    if event == "CVAR_UPDATE" and name ~= "combinedBags" and name ~= "combinedbags" then return end
    if event == "ADDON_LOADED" and not module.IsEnabled() then return end
    Reconcile()
end)
