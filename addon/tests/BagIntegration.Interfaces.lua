-- Forever native container interfaces at d9c22e32cb240afb82bb2ecefbb78ef935333f59.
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
local combinedChanges = 0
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
function SetCVar(name, value)
    assert(name == "combinedBags" and (value == "0" or value == "1"), "Unexpected CVar write")
    cvar = value
    combinedChanges = combinedChanges + 1
end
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
function CreateFrame(kind)
    assert(kind == "Frame", "Runtime integration must use the native item pool")
    local frame = Region(kind)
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
local reagentOpens, reagentCloses = 0, 0
function OpenBag(id)
    assert(id == 5, "Backpack companion must open only the native reagent bag")
    reagentOpens = reagentOpens + 1
    reagent:Show()
    reagent:UpdateItemLayout()
    UpdateContainerFrameAnchors()
    if container:IsShown() then container.left, container.top = 10, 20 end
end
function CloseBag(id)
    assert(id == 5 and not container:IsShown(), "Backpack companion must close only the native reagent bag")
    reagentCloses = reagentCloses + 1
    reagent:Hide()
end
function OpenBackpack()
    if not container:IsShown() then ContainerFrame_GenerateFrame(container, 0, 0) end
end
function CloseBackpack()
    container:Hide()
end
function ToggleBackpack_Combined()
    if container:IsShown() then CloseBackpack() else OpenBackpack() end
end
function ToggleBackpack() ToggleBackpack_Combined() end
function ToggleBag_Individual(id)
    assert(id == 5, "The equipped reagent bag must use the native individual toggle")
    if slots[id] == 0 then return end
    if reagent:IsShown() then reagent:Hide() else OpenBag(id) end
end
function ToggleBag(id)
    if id == 5 then ToggleBag_Individual(id) else ToggleBackpack_Combined() end
end
ContainerFrameSettingsManager = {
    IsUsingCombinedBags = function(_, bagID) return (not bagID or bagID <= 4) and cvar == "1" end,
    OnCombinedBagSettingChanged = function() error("Only the native CVar event may call this handler") end,
}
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
            or target == "ToggleBackpack_Combined" or target == "ToggleBag_Individual")
            and type(_G[target]) == "function" and type(method) == "function",
            "Native generation and window placement must use post-hooks")
        local native = _G[target]
        hooks[target] = method
        _G[target] = function(...) native(...); method(...) end
        return
    end
    if target == reagent then
        assert(method == "UpdateItemLayout" and type(callback) == "function")
        hooks.reagentLayout = callback
        return
    end
    assert(target == container and type(target[method]) == "function" and type(callback) == "function")
    hooks[method] = callback
end
dofile(root .. "/addon/forerver/wow_tools/Compatibility.lua")
dofile(root .. "/addon/forerver/wow_tools/BagIntegration.lua")
local bags = WoWTools.bagIntegration
local bagEvents = frames[#frames]
assert(bags.SetEnabled(true) and not bags.active and wowDetectorDB.bagIntegration.enabled and combinedChanges == 0,
    "The addon must leave the native CVar alone before the character's free bank tab is purchased")
cvar = "1" -- Simulate the player enabling the native combined layout.
bagEvents.scripts.OnEvent(bagEvents, "CVAR_UPDATE", "combinedBags")
assert(bags.active and combinedChanges == 0, "Presentation can use a native combined layout that is already enabled")
container.shown = true
hooks.ToggleBackpack_Combined()
container.shown = false
reagent.shown = true
hooks.ToggleBag_Individual(5)
assert(reagentOpens == 0 and not container:IsShown(),
    "Neither bag toggle may trigger a second native opening before the bank is initialized")
reagent.shown = false
wowDetectorDB.bagIntegration.previousCombinedBags = "0"
assert(bags.SetEnabled(false) and cvar == "1" and combinedChanges == 0,
    "Disabling integration must defer a pending CVar restoration too")
characterBankTabs = restricted
assert(not WoWTools.compat.HasCharacterBankTab(), "A restricted bank count cannot authorize bag changes")
cvar = "0"
assert(bags.SetEnabled(true) and not bags.active)
BankFrame:Show()
bagEvents.scripts.OnEvent(bagEvents, "BANKFRAME_OPENED")
characterBankTabs = 1
bagEvents.scripts.OnEvent(bagEvents, "BANK_TABS_CHANGED", Enum.BankType.Character)
assert(combinedChanges == 0, "The native bank event must only read the purchased-tab count")
characterBankTabs = nil
BankFrame:Hide()
bagEvents.scripts.OnEvent(bagEvents, "BANKFRAME_CLOSED")
assert(#pending == 1, "The bank close event must queue one reconciliation after native cleanup")
pending[1]()
pending = {}
assert(bags.active and wowDetectorDB.bagIntegration.enabled,
    "Confirmed bank initialization must apply the saved setting through the native CVar")
assert(container.OnHide == nativeOnHide and container.scripts.OnHide == nativeOnHide and #closeCallbacks == 1,
    "Position capture must use the native close event while preserving the XML-bound OnHide script")
assert(container.MatchesBagID == nativeMatchesBagID and container.IsBagOpen == nativeIsBagOpen
    and ContainerFrameSettingsManager.IsUsingCombinedBags == nativeIsUsingCombinedBags,
    "BankFrameBaseMixin:OnShow must retain native routing through OpenAllBags")
assert(combinedChanges == 1 and not container:MatchesBagID(5) and not container:MatchesBagID(6)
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
assert(bags.SetEnabled(false) and not bags.active and cvar == "0",
    "Disabling must restore the prior combinedBags interface setting")
assert(combinedChanges == 2, "Restore the previous layout with the CVar only")
SetCVar("combinedBags", "1")
assert(bags.SetEnabled(true) and bags.active and combinedChanges == 3,
    "Enabling must reuse the combined CVar if another addon already enabled it")
assert(#closeCallbacks == 1, "Re-enabling integration must reuse its native close callback")
BankFrame:Show()
ToggleBag(3)
for _, callback in ipairs(pending) do callback() end
pending = {}
assert(reagentOpens == 0 and not reagent:IsShown(), "The backpack hooks must leave the open bank's native bag routing alone")
BankFrame:Hide()
container:Hide()
closedPosition = positionConfig.position
-- The backpack button's BagSlotOnClick calls ToggleBag with bag ID 0.
ToggleBag(0)
assert(reagentOpens == 1 and reagent:IsShown(), "The native backpack click must open its equipped reagent bag")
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
ToggleBag(3)
assert(reagentCloses == 1 and not reagent:IsShown() and reagentButton:GetParent() == reagent,
    "Closing via an equipped bag must close a reagent bag automatically opened by the backpack button")
for index, bagID in ipairs({3, 1}) do
    ToggleBag(bagID)
    assert(container:IsShown() and reagentOpens == index + 1 and reagentButton:GetParent() == container,
        "Ammo and ordinary bag buttons must lay out native reagent items before the native toggle returns")
    ToggleBag(bagID)
    assert(not container:IsShown() and reagentCloses == index + 1 and reagentButton:GetParent() == reagent,
        "The combined toggle must also close the automatically opened reagent bag for each equipped bag")
end
ToggleBackpack()
assert(reagentOpens == 4 and reagentButton.anchor[2] == container,
    "The backpack binding must use the same synchronous native bag layout as the click")
UpdateContainerFrameAnchors()
for _, callback in ipairs(pending) do callback() end
pending = {}
assert(reagent.anchor[1] == "TOPRIGHT" and reagentButton.anchor[2] == container,
    "The native anchor refresh must retain the grouped item anchors")
assert(bags.SetEnabled(false) and not bags.active and cvar == "1" and combinedChanges == 3,
    "Disabling must retain the combined CVar if it was already enabled")
assert(reagent:IsShown() and reagent.anchor[1] == "BOTTOMRIGHT" and reagent.anchor[4] == -90
    and reagent.clamped and reagentButton:GetParent() == reagent and reagentButton.anchor[2] == reagent
    and reagentButton:GetFrameLevel() == 10,
    "Disabling must restore the native window and return the item button to its native parent and frame level")
container:Hide()
ToggleBag(5)
ToggleBag(5)
assert(reagent:IsShown() and not container:IsShown(),
    "The reagent toggle must retain its native routing when integration is disabled")
ToggleBag(5)
assert(bags.SetEnabled(true) and bags.active, "The reagent toggle must reuse installed hooks when re-enabled")
BankFrame:Show()
ToggleBag(5)
assert(reagent:IsShown() and not container:IsShown(),
    "A reagent toggle at the bank must retain the native individual window")
ToggleBag(5)
BankFrame:Hide()
ToggleBag(5)
assert(container:IsShown() and reagentButton:GetParent() == container and reagentButton.containerFrame == reagent,
    "The native reagent toggle must open the combined window with the original reagent button")
container.left, container.top = 180, 400
ratio = container:GetEffectiveScale() / UIParent:GetEffectiveScale()
expectedX, expectedY = container.left * ratio, container.top * ratio - UIParent:GetTop()
ToggleBag(5)
assert(not container:IsShown() and not reagent:IsShown() and reagentButton:GetParent() == reagent,
    "Closing the native reagent bag must close the combined window and restore the native button")
assert(math.abs(positionConfig.position.x - expectedX) < 0.000001
    and math.abs(positionConfig.position.y - expectedY) < 0.000001,
    "The reagent close event must capture the combined position before native anchoring moves it")
pending = {}
ToggleBag(5)
ToggleBag(1)
assert(not container:IsShown() and not reagent:IsShown(),
    "An ordinary bag toggle must close a combined window opened via the reagent bag")
pending = {}
closedPosition = positionConfig.position
previousPoints, previousWindowPoints, previousReads = itemPointWrites, windowPointWrites, familyReads
-- Forever's bank is shown before OnShow opens the native bags and selects the first tab.
BankFrame:Show()
OpenBackpack()
assert(itemPointWrites == previousPoints and windowPointWrites == previousWindowPoints and familyReads == previousReads,
    "Bank-driven combined bag generation must leave the native geometry alone until bank initialization returns")
OpenBag(5)
assert(#pending == 1 and windowPointWrites == previousWindowPoints and familyReads == previousReads
    and reagentButton:GetParent() == reagent,
    "The native bank open must keep item ownership and queue only one deferred layout")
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
OpenBackpack()
BankFrame:Hide()
container:Hide()
assert(positionConfig.position == closedPosition, "A bank close before the deferred layout must preserve the saved position")
previousWindowPoints = windowPointWrites
pending[1]()
assert(windowPointWrites == previousWindowPoints, "The pending bank layout must not reposition a closed bag")
loaded.Baganator = true
assert(bags.SetEnabled(true) and not bags.active and cvar == "1", "A full bag replacement must retain native UI ownership")
print("PASS: forerver native bag routing, combined CVar event and presentation interface contracts.")
