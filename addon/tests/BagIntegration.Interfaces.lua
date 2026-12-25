-- Forever native container interfaces at d3c9f5a2632e742b0314bd01ac547abf30d4b8f5.
local root = TEST_ROOT or "."
local hooks, pending, frames = {}, {}, {}
local cvar, loaded, anchorUpdates = "0", {}, 0
local windowPointWrites, nativeHides = 0, 0
local anchorBeforeShow
local parentScale, resetOnHide = 0.8, false
local closeCallbacks = {}
local itemPointWrites, familyReads = 0, 0
local familiesReady = true
local combat = false
local backpackExtra = 0
local slots = {[0] = 16, 4, 4, 4, 0, 4}
local families = {[0] = 0, 0, 0, 1, 0, 0}
WoWTools, wowDetectorDB = {}, {}
UIParent = {
    GetLeft = function() return 0 end,
    GetTop = function() return 900 end,
    GetEffectiveScale = function() return parentScale end,
}
EventRegistry = {
    RegisterCallback = function(_, event, callback, owner)
        assert(event == "ContainerFrame.CloseBag" and type(callback) == "function" and type(owner) == "table",
            "Native bag-close callbacks must preserve the event, callback and owner signature")
        closeCallbacks[#closeCallbacks + 1] = {callback = callback, owner = owner}
    end,
    TriggerEvent = function(_, event, frame)
        assert(event == "ContainerFrame.CloseBag" and type(frame) == "table")
        for _, entry in ipairs(closeCallbacks) do entry.callback(entry.owner, frame) end
    end,
}
Enum = {BagIndex = {ReagentBag = 5}, ItemClass = {Quiver = 11}, BankType = {Character = 0, Account = 2}}
local characterBankTabs = 0
local restricted = {}
issecretvalue = function(value) return value == restricted end
C_Bank = {
    FetchNumPurchasedBankTabs = function(bankType)
        assert(bankType == Enum.BankType.Character, "Only an initialized character bank makes the free-tab call unnecessary")
        return characterBankTabs
    end,
}
C_AddOns = {IsAddOnLoaded = function(name) assert(type(name) == "string") return loaded[name] end}
InputUtil = {IsGamepadUIEnabled = function() return false end}
C_Container = {
    GetContainerNumSlots = function(bagID)
        assert(type(bagID) == "number" and slots[bagID], "Unexpected container ID")
        return slots[bagID]
    end,
    GetContainerNumFreeSlots = function(bagID)
        assert(type(bagID) == "number" and families[bagID], "Unexpected family query")
        familyReads = familyReads + 1
        if not familiesReady then return 0, nil end
        return 0, families[bagID]
    end,
    ContainerIDToInventoryID = function(bagID)
        assert(bagID >= 1 and bagID <= 4, "Bag slots must use the native inventory conversion")
        return bagID + 19
    end,
}
function GetInventoryItemLink(unit, inventoryID)
    assert(unit == "player" and inventoryID >= 20 and inventoryID <= 23, "Equipment link signature mismatch")
    return "bag:" .. inventoryID
end
C_Item = {GetItemInfoInstant = function(link)
    assert(type(link) == "string" and link:match("^bag:"), "Instant item query must use a link")
    return 1, "Container", "Bag", "INVTYPE_BAG", 1, 1, 0
end}
C_XMLUtil = {GetTemplateInfo = function(template)
    assert(template == "ContainerFrameItemButtonTemplate", "Native item pool template mismatch")
    return {width = 37, height = 37}
end}
C_Timer = {After = function(delay, callback)
    assert(delay == 0 and type(callback) == "function", "Layout timer signature mismatch")
    pending[#pending + 1] = callback
end}
function C_Timer.NewTimer(delay, callback)
    local timer = {cancelled = false}
    function timer:Cancel() self.cancelled = true end
    C_Timer.After(delay, function() if not timer.cancelled then callback(timer) end end)
    return timer
end
bit = {band = function(value, mask)
    assert(mask == 3 and type(value) == "number", "Ammo bag-family mask mismatch")
    return value % 4
end}
function InCombatLockdown() return combat end
function GetCVar(name) assert(name == "combinedBags") return cvar end
function SetCVar() error("Bag layout must not write the client's combinedBags setting") end
local function Region(kind)
    local region = {kind = kind, shown = false, scripts = {}, events = {}}
    function region:SetPoint(point, relative, relativePoint, x, y)
        assert(type(point) == "string" and type(relative) == "table" and type(relativePoint) == "string"
            and type(x) == "number" and type(y) == "number", "Native anchor signature mismatch")
        if self.kind == "ItemButton" then
            itemPointWrites = itemPointWrites + 1
            self.anchor = {point, relative, relativePoint, x, y}
        end
        if self == ContainerFrameCombinedBags then
            assert(relative == UIParent, "Saved bag position must use the root frame")
            windowPointWrites = windowPointWrites + 1
            self.anchor = {point, relative, relativePoint, x, y}
            if point == "TOPLEFT" and relativePoint == "TOPLEFT" then
                local ratio = relative:GetEffectiveScale() / self:GetEffectiveScale()
                self.left = relative:GetLeft() * ratio + x
                self.top = relative:GetTop() * ratio + y
            end
        end
    end
    function region:ClearAllPoints() end
    function region:SetText(value) assert(type(value) == "string") end
    function region:SetHeight(value) assert(type(value) == "number") end
    function region:SetColorTexture(r, g, b, a)
        assert(type(r) == "number" and type(g) == "number" and type(b) == "number" and a == 1)
    end
    function region:Show()
        if self == ContainerFrameCombinedBags and not self.shown then anchorBeforeShow = self.anchor end
        self.shown = true
    end
    function region:Hide()
        local wasShown = self.shown
        self.shown = false
        if wasShown and self.scripts.OnHide then self.scripts.OnHide(self) end
    end
    function region:IsShown() return self.shown end
    function region:SetScript(event, callback) self.scripts[event] = callback end
    function region:RegisterEvent(event) self.events[event] = true end
    function region:UnregisterEvent(event) self.events[event] = nil end
    return region
end
local inlineView
function CreateFrame(kind, name, parent, template)
    if kind == "ItemButton" then
        assert(parent == inlineView and template == "ContainerFrameItemButtonTemplate" and name == nil)
        local button = Region(kind)
        function button:Initialize(owner, bag, slot)
            assert(owner == parent and bag == 5 and slot >= 1 and slot <= slots[5])
            self.bag, self.slot = bag, slot
            self:Show()
        end
        function button:GetBagID() return self.bag end
        function button:GetID() return self.slot end
        function button:SetFrameLevel(level) assert(level > ContainerFrameCombinedBags:GetFrameLevel()) end
        function button:SetScript() error("Native item button scripts must remain intact") end
        return button
    end
    assert(kind == "Frame")
    local frame = Region(kind)
    if parent then
        assert(parent == ContainerFrameCombinedBags and not inlineView)
        inlineView = frame
        function frame:SetAllPoints(target) assert(target == parent) end
        function frame:SetID(id) assert(id == 5) self.id = id end
        function frame:GetID() return self.id end
        function frame:UnregisterAllEvents() self.events = {} end
    end
    frames[#frames + 1] = frame
    return frame
end
local container = Region("Frame")
ContainerFrameCombinedBags = container
container.left, container.top = 120, 700
function container:GetLeft() return self.left end
function container:GetTop() return self.top end
function container:GetEffectiveScale() return (self.scale or 1) * parentScale end
function container:GetPoint(index)
    assert(index == 1, "Native bag anchor reads must use the first anchor")
    if self.pointOverride then return unpack(self.pointOverride) end
    if self.left == nil or self.top == nil then return end
    local ratio = UIParent:GetEffectiveScale() / self:GetEffectiveScale()
    return "TOPLEFT", UIParent, "TOPLEFT", self.left - UIParent:GetLeft() * ratio, self.top - UIParent:GetTop() * ratio
end
function container:OnHide()
    EventRegistry:TriggerEvent("ContainerFrame.CloseBag", self)
    nativeHides = nativeHides + 1
    if resetOnHide then self.left, self.top = 10, 20 end
end
-- XML binds this script when the frame is created, before the addon changes instance methods.
container.scripts.OnHide = container.OnHide
local nativeOnHide = container.OnHide
container.itemButtonPool = {
    GetTemplate = function() return "ContainerFrameItemButtonTemplate" end,
    Release = function(_, button) button:Hide() end,
}
function container:CreateFontString(name, layer, font)
    assert(name == nil and layer == "ARTWORK" and font == "GameFontHighlightSmall")
    return Region("FontString")
end
function container:CreateTexture(name, layer)
    assert(name == nil and layer == "ARTWORK")
    return Region("Texture")
end
function container:ClearItems() self.Items = {} end
function container:AcquireNewItemButton()
    local button = Region("ItemButton")
    function button:Initialize(containerFrame, bagID, slotID)
        assert(containerFrame == container, "Native Initialize requires its container frame before bag and slot")
        assert(type(bagID) == "number" and type(slotID) == "number" and slotID >= 1
            and slotID <= slots[bagID] + (bagID == 0 and backpackExtra or 0), "Pooled item Initialize signature mismatch")
        self.containerFrame = containerFrame
        self.bagID, self.slotID = bagID, slotID
    end
    function button:GetBagID() return self.bagID end
    function button:GetID() return self.slotID end
    self.Items[#self.Items + 1] = button
    return button
end
function container:SetBagSize()
    self.size = backpackExtra
    for bagID = 0, 4 do self.size = self.size + slots[bagID] end
end
function container:UpdateItemSlots()
    self:ClearItems()
    for bagID = 4, 0, -1 do
        local bagSize = slots[bagID] + (bagID == 0 and backpackExtra or 0)
        for slotID = bagSize, 1, -1 do self:AcquireNewItemButton():Initialize(self, bagID, slotID) end
    end
end
function container:EnumerateValidItems()
    return function(self, index)
        index = index + 1
        if index <= self.size then return index, self.Items[index] end
    end, self, 0
end
function container:MatchesBagID(bagID) return bagID >= 0 and bagID <= 4 end
function container:IsBagOpen(bagID) if self.shown and self:MatchesBagID(bagID) then return bagID end end
function container:UpdateItemLayout() end
function container:UpdateFrameSize() end
function container:HookScript(event, callback) self.scripts[event] = callback end
function container:GetColumns() return 10 end
function container:GetPaddingWidth() return 15 end
function container:CalculateExtraHeight() return 28 end
function container:LayoutAddSlots() end
function container:SetSize(width, height) assert(width > 0 and height > 0) self.height = height end
function container:GetHeight() return self.height end
function container:SetScale(value) assert(value > 0) self.scale = value end
function container:GetFrameLevel() return 10 end
local reagent = Region("Frame")
ContainerFrame6 = reagent
local reagentButton = Region("ItemButton")
reagentButton.containerFrame, reagentButton.parent, reagentButton.level = reagent, reagent, 10
function reagentButton:GetBagID() return 5 end
function reagentButton:GetID() return 1 end
function reagentButton:GetParent() return self.parent end
function reagentButton:SetParent(parent) self.parent = parent end
function reagentButton:GetFrameLevel() return self.level end
function reagentButton:SetFrameLevel(level) self.level = level end
function reagent:GetBagID() return 5 end
function reagent:SetScale(value) assert(value > 0) self.scale = value end
function reagent:IsClampedToScreen() return self.clamped end
function reagent:SetClampedToScreen(value) assert(type(value) == "boolean") self.clamped = value end
function reagent:GetPoint() return unpack(self.anchor, 1, 5) end
function reagent:SetPoint(point, relative, relativePoint, x, y)
    assert(type(point) == "string" and type(relativePoint) == "string" and type(x) == "number" and type(y) == "number")
    self.anchor = {point, relative, relativePoint, x, y}
end
function reagent:EnumerateValidItems() return ipairs({reagentButton}) end
function reagent:UpdateItemLayout()
    reagentButton:SetPoint("TOPLEFT", self, "TOPLEFT", 4, -8)
    hooks.reagentLayout(self)
end
reagent.scale, reagent.clamped = 0.75, true
reagent:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", -42, 85)
reagent.scripts.OnHide = function(self)
    EventRegistry:TriggerEvent("ContainerFrame.CloseBag", self)
    if container:IsShown() then
        UpdateContainerFrameAnchors()
        container.left, container.top = 10, 20
    end
end
BankFrame = Region("Frame")
MerchantFrame = Region("Frame")
local readOnlyBankState = {
    __newindex = function(_, key) error("Bag layout wrote native bank or bag state: " .. tostring(key)) end,
}
BankFrame.BankPanel = setmetatable({}, readOnlyBankState)
ContainerFrameMixin = {
    GetBagID = function(self) return self:GetID() end,
    IsCombinedBagContainer = function() return false end,
    EnumerateValidItems = container.EnumerateValidItems,
    CancelRefresh = function(self) assert(self == inlineView) end,
    AddItemsForRefresh = function(self) self:CancelRefresh(); self:UpdateItems() end,
    UpdateItems = function(self)
        assert(self:GetBagID() == 5 and self:GetBagSize() == slots[5])
        for slot, button in self:EnumerateValidItems() do
            assert(button:GetBagID() == 5 and button:GetID() == slot and button:IsShown())
        end
    end,
    UpdateSearchResults = function(self) assert(self == inlineView) end,
    UpdateCooldowns = function(self) assert(self == inlineView) end,
}
function ContainerFrame_UpdateLocked(view) assert(view == inlineView) end
function ToggleBackpack_Combined()
    if container:IsShown() then container:Hide() else ContainerFrame_GenerateFrame(container, 0, 0) end
end
local function NativeOpenReagent()
    hooks.reagentSlots(reagent)
    reagentButton:Show()
    reagent:Show()
    reagent:UpdateItemLayout()
    UpdateContainerFrameAnchors()
    if container:IsShown() then container.left, container.top = 10, 20 end
    hooks.ContainerFrame_GenerateFrame(reagent, slots[5], 5)
end
-- Only the client may enter bag generation. Do not let the layout callbacks
-- re-enter it or write the manager's cache when toggling a single bag.
function OpenBag() error("Unexpected addon-initiated bag open") end
function CloseBag() error("Unexpected addon-initiated bag close") end
function OpenBackpack() error("Unexpected addon-initiated backpack open") end
function CloseBackpack() error("Unexpected addon-initiated backpack close") end
function OpenAllBags() error("Bank owns OpenAllBags") end
function CloseAllBags() error("Bank owns CloseAllBags") end
ContainerFrameSettingsManager = {
    IsUsingCombinedBags = function(_, bagID) return (not bagID or bagID <= 4) and cvar == "1" end,
    OnCombinedBagSettingChanged = function() error("Only the native CVar event may call this handler") end,
}
setmetatable(ContainerFrameSettingsManager, readOnlyBankState)
local nativeMatchesBagID = container.MatchesBagID
local nativeIsBagOpen = container.IsBagOpen
local nativeIsUsingCombinedBags = ContainerFrameSettingsManager.IsUsingCombinedBags
function UpdateContainerFrameAnchors()
    anchorUpdates = anchorUpdates + 1
    container:SetScale(0.75)
    if reagent:IsShown() then
        reagent:SetScale(0.8)
        reagent:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", -90, 85)
    end
end
function ContainerFrame_GenerateFrame(frame, size, id)
    assert(frame == container and size == 0 and id == 0, "Native combined-bag opening signature mismatch")
    frame:SetBagSize()
    frame:UpdateItemSlots()
    hooks.UpdateItemSlots(frame)
    local wasShown = frame:IsShown()
    frame:Show()
    if not wasShown then frame.scripts.OnShow(frame) end
    frame:UpdateFrameSize()
    hooks.UpdateFrameSize(frame)
    frame:UpdateItemLayout()
    hooks.UpdateItemLayout(frame)
    UpdateContainerFrameAnchors()
    frame.left, frame.top = 10, 20
    frame.anchor = {"BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", -10, 20}
end
NineSliceUtil = {UpdateCornerCropping = function(frame, height)
    assert(frame == container and height == container:GetHeight(), "NineSlice interface mismatch")
end}
function hooksecurefunc(target, method, callback)
    if type(target) == "string" then
        assert((target == "ContainerFrame_GenerateFrame" or target == "UpdateContainerFrameAnchors"
            or target == "ToggleBackpack_Combined")
            and type(_G[target]) == "function" and type(method) == "function",
            "Native generation and window placement must use post-hooks")
        local native = _G[target]
        hooks[target] = method
        _G[target] = function(...) native(...); method(...) end
        return
    end
    if target == reagent then
        assert(type(callback) == "function" and (method == "UpdateItemLayout" or method == "UpdateItemSlots"))
        hooks[method == "UpdateItemLayout" and "reagentLayout" or "reagentSlots"] = callback
        return
    end
    assert(target == container and type(target[method]) == "function" and type(callback) == "function")
    hooks[method] = callback
end
dofile(root .. "/addon/forerver/wow_tools/Compatibility.lua")
dofile(root .. "/addon/forerver/wow_tools/BagIntegration.lua")
local bags = WoWTools.bagIntegration
local bagEvents = frames[#frames]
assert(bags.SetEnabled(true) and not bags.active and wowDetectorDB.bagIntegration.enabled,
    "Layout must wait for native combined bags without changing the client's preference")
characterBankTabs = restricted
assert(not WoWTools.compat.HasCharacterBankTab(), "A restricted bank count cannot authorize bag changes")
characterBankTabs = 1
bagEvents.scripts.OnEvent(bagEvents, "BANK_TABS_CHANGED", Enum.BankType.Character)
characterBankTabs = nil
assert(WoWTools.compat.HasCharacterBankTab() and not bags.active and cvar == "0",
    "Observing an initialized bank must not change the native bag mode")
cvar = "1"
bagEvents.scripts.OnEvent(bagEvents, "CVAR_UPDATE", "combinedBags")
assert(bags.active, "Presentation must follow the native combined mode")
assert(container.OnHide == nativeOnHide and container.scripts.OnHide == nativeOnHide and #closeCallbacks == 1,
    "Position capture must use the native close event while preserving the XML-bound OnHide script")
assert(container.MatchesBagID == nativeMatchesBagID and container.IsBagOpen == nativeIsBagOpen
    and ContainerFrameSettingsManager.IsUsingCombinedBags == nativeIsUsingCombinedBags,
    "BankFrameBaseMixin:OnShow must retain native routing through OpenAllBags")
assert(not container:MatchesBagID(5) and not container:MatchesBagID(6)
    and not ContainerFrameSettingsManager:IsUsingCombinedBags(5),
    "The native CVar must control combined bags and preserve separate reagent and bank routing")
container:SetBagSize()
container:UpdateItemSlots()
hooks.UpdateItemSlots(container)
assert(container.size == #container.Items and container.size == 28,
    "Presentation hooks must preserve the native combined enumeration")
hooks.UpdateItemSlots(container)
assert(container.size == #container.Items and container.size == 28, "Presentation hooks changed the pool size")
for _, button in container:EnumerateValidItems() do
    assert(button.containerFrame == container, "Every native item button must retain its owning container")
end
backpackExtra = 4
container:SetBagSize()
container:UpdateItemSlots()
hooks.UpdateItemSlots(container)
assert(container.size == #container.Items and container.size == 32,
    "Native account-extension slots must remain part of the enumeration")
container.meihang, container.suofang = 8, 1.1
container:Show()
container.scripts.OnShow(container)
hooks.UpdateFrameSize(container)
hooks.UpdateItemLayout(container)
for _, callback in ipairs(pending) do callback() end
assert(container.scale == 1.1, "Grouped item layout must preserve !Pig's scale binding")
assert(anchorUpdates == 0, "Grouped item layout must preserve ownership of the bag window's anchors")
assert(windowPointWrites == 0, "A new account without a closed position must retain its native opening anchor")
pending = {}
assert(bagEvents.events.PLAYER_LOGIN and type(bagEvents.scripts.OnEvent) == "function", "Missing native bag event handler")
assert(not bagEvents.events.BAG_UPDATE_DELAYED, "A complete native layout must release the content-update subscription")
local previousPoints, previousReads = itemPointWrites, familyReads
bagEvents.scripts.OnEvent(bagEvents, "BAG_UPDATE_DELAYED")
assert(#pending == 0 and itemPointWrites == previousPoints and familyReads == previousReads,
    "Ordinary item updates must retain the existing layout without extra timers or native geometry calls")
for _, callback in ipairs(pending) do callback() end
assert(anchorUpdates == 0, "Item-update callbacks must preserve the bag window's positioning interface")
container:Hide()
hooks.UpdateFrameSize(container)
hooks.UpdateItemLayout(container)
assert(#pending == 0, "Hidden native containers must defer layout work until shown")
container:Show()
familiesReady = false
hooks.UpdateItemLayout(container)
for _, callback in ipairs(pending) do callback() end
pending = {}
assert(bagEvents.events.BAG_UPDATE_DELAYED, "Unavailable bag families must subscribe for native-data recovery")
familiesReady = true
bagEvents.scripts.OnEvent(bagEvents, "BAG_UPDATE_DELAYED")
bagEvents.scripts.OnEvent(bagEvents, "BAG_UPDATE_DELAYED")
assert(#pending == 1, "Native-data retries must share one next-frame callback")
for _, callback in ipairs(pending) do callback() end
pending = {}
assert(not bagEvents.events.BAG_UPDATE_DELAYED, "Native-data recovery must release the retry subscription")
previousPoints = itemPointWrites
hooks.UpdateFrameSize(container)
hooks.UpdateItemLayout(container)
assert(#pending == 1, "Native layout and size hooks must remain coalesced")
for _, callback in ipairs(pending) do callback() end
pending = {}
assert(itemPointWrites > previousPoints, "Native layout regeneration must reapply the grouped geometry")
combat = true
previousPoints = itemPointWrites
hooks.UpdateFrameSize(container)
hooks.UpdateItemLayout(container)
for _, callback in ipairs(pending) do callback() end
pending = {}
assert(itemPointWrites > previousPoints and anchorUpdates == 0,
    "Combat native-layout callbacks must reapply grouped item geometry while retaining window anchors")
container:SetBagSize()
container:UpdateItemSlots()
hooks.UpdateItemSlots(container)
container:Show()
previousPoints = itemPointWrites
assert(type(container.scripts.OnShow) == "function", "Missing native container show hook")
container.scripts.OnShow(container)
for _, callback in ipairs(pending) do callback() end
pending = {}
assert(itemPointWrites > previousPoints and container.size == #container.Items,
    "Native buttons generated while in combat must bind to the same grouped presentation")
previousPoints = itemPointWrites
bagEvents.scripts.OnEvent(bagEvents, "BAG_UPDATE_DELAYED")
assert(#pending == 0 and itemPointWrites == previousPoints,
    "Ordinary combat item updates must retain the existing grouped presentation")
combat = false
local positionConfig = wowDetectorDB.bagIntegration
container.left, container.top = 240, 650
local ratio = container:GetEffectiveScale() / UIParent:GetEffectiveScale()
local expectedX = container:GetLeft() * ratio - UIParent:GetLeft()
local expectedY = container:GetTop() * ratio - UIParent:GetTop()
local previousHides = nativeHides
resetOnHide = true
container:Hide()
assert(nativeHides == previousHides + 1 and math.abs(positionConfig.position.x - expectedX) < 0.000001
    and math.abs(positionConfig.position.y - expectedY) < 0.000001 and container:GetLeft() == 10,
    "Closing must save the current root-relative position before the native OnHide reanchors it")
container.suofang, parentScale = 0.9, 0.7
local previousWindowPoints = windowPointWrites
ContainerFrame_GenerateFrame(container, 0, 0)
ratio = container:GetEffectiveScale() / UIParent:GetEffectiveScale()
assert(anchorBeforeShow and anchorBeforeShow[1] == "TOPLEFT"
    and math.abs(anchorBeforeShow[4] * ratio - expectedX) < 0.000001
    and math.abs(anchorBeforeShow[5] * ratio - expectedY) < 0.000001
    and math.abs(container:GetLeft() * ratio - UIParent:GetLeft() - expectedX) < 0.000001
    and math.abs(container:GetTop() * ratio - UIParent:GetTop() - expectedY) < 0.000001,
    "Native generation must set the closed anchor before Show and finish positioning before returning to the renderer")
local pointsBeforeTimers, readsBeforeTimers = itemPointWrites, familyReads
local windowPointsBeforeTimers = windowPointWrites
for _, callback in ipairs(pending) do callback() end
pending = {}
ratio = container:GetEffectiveScale() / UIParent:GetEffectiveScale()
assert(windowPointWrites > previousWindowPoints and windowPointWrites == windowPointsBeforeTimers
    and itemPointWrites == pointsBeforeTimers and familyReads == readsBeforeTimers
    and math.abs(container:GetLeft() * ratio - UIParent:GetLeft() - expectedX) < 0.000001
    and math.abs(container:GetTop() * ratio - UIParent:GetTop() - expectedY) < 0.000001,
    "Opening must complete grouped geometry and scaled positioning synchronously and cancel its deferred layout")
previousWindowPoints = windowPointWrites
hooks.UpdateFrameSize(container)
hooks.UpdateItemLayout(container)
for _, callback in ipairs(pending) do callback() end
pending = {}
assert(windowPointWrites == previousWindowPoints, "An existing open window must retain its current positioning interface")
container:Hide()
local closedPosition = positionConfig.position
container:Show()
container.scripts.OnShow(container)
local pointsAfterShow = windowPointWrites
container:Hide()
for _, callback in ipairs(pending) do callback() end
pending = {}
assert(math.abs(positionConfig.position.x - closedPosition.x) < 0.000001
    and math.abs(positionConfig.position.y - closedPosition.y) < 0.000001
    and windowPointWrites == pointsAfterShow,
    "An immediate close must save the synchronously restored anchor without a deferred position write")
previousWindowPoints = windowPointWrites
positionConfig.position = {x = "invalid", y = 0}
container:Show()
container.scripts.OnShow(container)
for _, callback in ipairs(pending) do callback() end
pending = {}
assert(windowPointWrites == previousWindowPoints, "Invalid saved coordinates must retain the native opening anchor")
container:Hide()
positionConfig.position = closedPosition
combat = true
container:Show()
container.scripts.OnShow(container)
for _, callback in ipairs(pending) do callback() end
pending = {}
assert(windowPointWrites == previousWindowPoints + 1, "Combat opening must retain the closed-position restoration interface")
combat = false
closedPosition = positionConfig.position
container.left = nil
container:Hide()
assert(positionConfig.position == closedPosition, "An unavailable native rect must preserve the last valid saved position")
container.left, container.top = 240, 650
container:Show()
container.pointOverride = {"CENTER", UIParent, "BOTTOMRIGHT", -350, 250}
container.left, container.top = nil, nil
container:Hide()
ratio = container:GetEffectiveScale() / UIParent:GetEffectiveScale()
assert(positionConfig.position.point == "CENTER" and positionConfig.position.relativePoint == "BOTTOMRIGHT"
    and positionConfig.position.x == -350 * ratio and positionConfig.position.y == 250 * ratio,
    "Native close callbacks must capture root-relative anchors even when the hidden rect is unavailable")
closedPosition = positionConfig.position
EventRegistry:TriggerEvent("ContainerFrame.CloseBag", {})
assert(positionConfig.position == closedPosition, "Closing another bag must preserve the combined window's saved anchor")
container.suofang, parentScale = 1.2, 0.9
container:Show()
container.scripts.OnShow(container)
for _, callback in ipairs(pending) do callback() end
pending = {}
ratio = UIParent:GetEffectiveScale() / container:GetEffectiveScale()
assert(container.anchor[1] == "CENTER" and container.anchor[3] == "BOTTOMRIGHT"
    and math.abs(container.anchor[4] - closedPosition.x * ratio) < 0.000001
    and math.abs(container.anchor[5] - closedPosition.y * ratio) < 0.000001,
    "Restoring a native anchor must retain both anchor names and convert offsets for the current scale")
container:Hide()
container.pointOverride = nil
positionConfig.position = {x = 150, y = -200}
container:Show()
container.scripts.OnShow(container)
for _, callback in ipairs(pending) do callback() end
pending = {}
assert(container.anchor[1] == "TOPLEFT" and container.anchor[3] == "TOPLEFT"
    and math.abs(container.anchor[4] - 150 * ratio) < 0.000001
    and math.abs(container.anchor[5] + 200 * ratio) < 0.000001,
    "Legacy coordinate-only records must retain their root-relative TOPLEFT anchor contract")
container.pointOverride = {"TOPLEFT", {}, "TOPLEFT", 1, 2}
container:Hide()
local fallbackX, fallbackY = positionConfig.position.x, positionConfig.position.y
assert(math.abs(fallbackX - 150) < 0.000001 and math.abs(fallbackY + 200) < 0.000001,
    "Anchors relative to another window must use the native rect to preserve root-relative coordinates")
container.pointOverride = nil
assert(bags.SetEnabled(false) and not bags.active and cvar == "1",
    "Disabling presentation must preserve the native combined mode")
assert(bags.SetEnabled(true) and bags.active and #closeCallbacks == 1,
    "Re-enabling must reuse the native close callback")
closedPosition = positionConfig.position
-- Both ToggleBag_Combined and the backpack binding use this native entry.
ToggleBackpack_Combined()
assert(inlineView and inlineView:IsShown() and #inlineView.Items == slots[5]
    and #container.Items == container.size and inlineView.Items[1].anchor[2] == container,
    "Single-bag opens must bind every reagent slot without extending the native combined pool")
for _, event in ipairs({"BAG_UPDATE", "BAG_UPDATE_DELAYED", "INVENTORY_SEARCH_UPDATE",
        "BAG_UPDATE_COOLDOWN", "ITEM_LOCK_CHANGED", "BAG_NEW_ITEMS_UPDATED"}) do
    assert(inlineView.events[event])
    inlineView.scripts.OnEvent(inlineView, event, 5)
end
ToggleBackpack_Combined()
assert(not inlineView:IsShown() and not next(inlineView.events), "Reagent view must release its subscriptions")
ToggleBackpack_Combined()
assert(not reagent:IsShown(), "Generating one native bag must not open another")
NativeOpenReagent()
assert(not inlineView:IsShown(), "Native reagent items must replace the single-bag section")
assert(reagentButton:GetParent() == container and reagentButton.anchor[2] == container
    and reagentButton.containerFrame == reagent and reagentButton:GetBagID() == 5 and reagentButton:GetID() == 1,
    "The native button must participate in the combined window's input hierarchy while retaining its bag and slot identity")
assert(reagent.anchor[1] == "TOPRIGHT" and reagent.anchor[2] == UIParent and reagent.anchor[3] == "BOTTOMLEFT"
    and reagentButton:GetFrameLevel() > container:GetFrameLevel(), "The visible item must be above the combined window's chrome")
ratio = container:GetEffectiveScale() / UIParent:GetEffectiveScale()
assert(math.abs(container:GetLeft() * ratio - UIParent:GetLeft() - closedPosition.x) < 0.000001
    and math.abs(container:GetTop() * ratio - UIParent:GetTop() - closedPosition.y) < 0.000001,
    "Opening the reagent bag must restore the combined window after its native anchor update")
pointsBeforeTimers, windowPointsBeforeTimers = itemPointWrites, windowPointWrites
for _, callback in ipairs(pending) do callback() end
pending = {}
assert(itemPointWrites == pointsBeforeTimers and windowPointWrites == windowPointsBeforeTimers,
    "The opening hooks must finish layout synchronously and cancel queued opening reflows")
UpdateContainerFrameAnchors()
for _, callback in ipairs(pending) do callback() end
pending = {}
assert(reagent.anchor[1] == "TOPRIGHT" and reagentButton.anchor[2] == container,
    "The native anchor refresh must retain the grouped item anchors")
assert(bags.SetEnabled(false) and not bags.active and cvar == "1",
    "Disabling must retain the combined CVar if it was already enabled")
assert(reagent:IsShown() and reagent.anchor[1] == "BOTTOMRIGHT" and reagent.anchor[4] == -90
    and reagent.clamped and reagentButton:GetParent() == reagent and reagentButton.anchor[2] == reagent
    and reagentButton:GetFrameLevel() == 10,
    "Disabling must restore the native window and return the item button to its native parent and frame level")
container:Hide()
assert(bags.SetEnabled(true) and bags.active and not container:IsShown(),
    "Showing a standalone reagent bag must leave the combined window closed")
ContainerFrame_GenerateFrame(container, 0, 0)
assert(reagentButton:GetParent() == container and reagentButton.containerFrame == reagent,
    "Native open in either order must retain reagent item ownership")
container.left, container.top = 180, 400
ratio = container:GetEffectiveScale() / UIParent:GetEffectiveScale()
expectedX, expectedY = container.left * ratio, container.top * ratio - UIParent:GetTop()
reagent:Hide()
for _, callback in ipairs(pending) do callback() end
pending = {}
assert(container:IsShown() and reagentButton:GetParent() == reagent,
    "Closing just the reagent bag must not close the combined window")
assert(math.abs(container.left * ratio - expectedX) < 0.000001
    and math.abs(container.top * ratio - UIParent:GetTop() - expectedY) < 0.000001,
    "The native reagent close must preserve the combined position")
-- MerchantFrame_OnShow may only refresh an existing combined container.
assert(bagEvents.events.MERCHANT_SHOW and not inlineView:IsShown())
MerchantFrame:Show()
bagEvents.scripts.OnEvent(bagEvents, "MERCHANT_SHOW")
assert(#pending == 1, "Merchant refresh must use the existing layout callback")
pending[1]()
pending = {}
assert(inlineView:IsShown() and inlineView:GetBagSize() == slots[5] and not reagent:IsShown(),
    "Merchant refresh must supply missing reagent slots without opening another native bag")
container:Hide()
ContainerFrame_GenerateFrame(container, 0, 0)
assert(inlineView:IsShown() and inlineView.Items[1].anchor[2] == container,
    "Merchant-generated backpack must include the equipped reagent bag")
MerchantFrame:Hide()
container:Hide()
ContainerFrame_GenerateFrame(container, 0, 0)
pending = {}
-- OpenAllBags can leave the existing combined frame alone. No new OnShow
-- or reagent frame is required for the bank event to supply the missing slots.
assert(bagEvents.events.BANKFRAME_OPENED and not inlineView:IsShown())
BankFrame:Show()
bagEvents.scripts.OnEvent(bagEvents, "BANKFRAME_OPENED")
assert(#pending == 1 and not inlineView:IsShown(), "Bank event must only queue layout")
pending[1]()
pending = {}
assert(inlineView:IsShown() and inlineView:GetBagSize() == slots[5] and not reagent:IsShown(),
    "The bank must display missing reagent slots without generating a native bag")
BankFrame:Hide()
container:Hide()
closedPosition = positionConfig.position
previousPoints, previousWindowPoints, previousReads = itemPointWrites, windowPointWrites, familyReads
-- Forever's bank is shown before OnShow opens the native bags and selects the first tab.
BankFrame:Show()
ContainerFrame_GenerateFrame(container, 0, 0)
assert(itemPointWrites == previousPoints and windowPointWrites == previousWindowPoints and familyReads == previousReads,
    "Bank-driven combined bag generation must leave the native geometry alone until bank initialization returns")
assert(#pending == 1 and not inlineView:IsShown())
pending[1]()
pending = {}
assert(inlineView:IsShown() and inlineView.Items[1].anchor[2] == container and not reagent:IsShown(),
    "Bank-driven combined-only generation must also supply bag 5")
previousWindowPoints, previousReads = windowPointWrites, familyReads
NativeOpenReagent()
assert(#pending == 1 and windowPointWrites == previousWindowPoints and familyReads == previousReads
    and reagentButton:GetParent() == reagent and inlineView:IsShown(),
    "Late reagent generation must defer slot replacement to the layout callback")
pending[1]()
pending = {}
assert(not inlineView:IsShown(), "Native bank slots must replace the inline slots without duplication")
BankFrame:Hide()
container:Hide()
reagent:Hide()
pending = {}
closedPosition = positionConfig.position
BankFrame:Show()
ContainerFrame_GenerateFrame(container, 0, 0)
NativeOpenReagent()
assert(#pending == 1 and not inlineView:IsShown() and reagentButton:GetParent() == reagent,
    "Combined and reagent generation must share a single deferred bank layout")
pending[1]()
pending = {}
ratio = container:GetEffectiveScale() / UIParent:GetEffectiveScale()
assert(reagentButton:GetParent() == container and reagentButton.containerFrame == reagent
    and math.abs(container:GetLeft() * ratio - UIParent:GetLeft() - closedPosition.x) < 0.000001
    and math.abs(container:GetTop() * ratio - UIParent:GetTop() - closedPosition.y) < 0.000001,
    "The deferred bank layout must restore the user's position and show the native reagent section")
BankFrame:Hide()
container:Hide()
reagent:Hide()
pending = {}
closedPosition = positionConfig.position
BankFrame:Show()
ContainerFrame_GenerateFrame(container, 0, 0)
BankFrame:Hide()
container:Hide()
assert(positionConfig.position == closedPosition, "A bank close before the deferred layout must preserve the saved position")
previousWindowPoints = windowPointWrites
pending[1]()
assert(windowPointWrites == previousWindowPoints, "The pending bank layout must not reposition a closed bag")
loaded.Baganator = true
assert(bags.SetEnabled(true) and not bags.active and cvar == "1", "A full bag replacement must retain native UI ownership")
print("PASS: forerver native bag routing, combined CVar event and presentation interface contracts.")
