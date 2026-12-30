-- Initialize each client source against its API contract and typed UI methods.
local flavor = TEST_FLAVOR or "forerver"
local root = TEST_ROOT or "."
local addon = root .. "/addon/"..flavor.."/wow_tools/"
local frames, names, widgets = {}, {}, {}
local scale, width, height, dead, free = 0.7, 1920, 1080, false, 10
local pole, enchants, channelName, channelID, castName, castID = true, {}, nil, nil, nil, nil
local apiFailure, cvarWrites, menuEntries = false, 0, {}
local playerFaction = "Horde"
local targetGUID, targetName, interactable, interactCVar = nil, "模拟鱼漂", false, "3"
local guidFailure, interactFailure = false, false
local messages = {}
local gcValues, gcCalls, gcHeap = { setpause = 350, setstepmul = 250 }, 0, 1024
function collectgarbage(option, value)
    if option == "count" then
        assert(value == nil, "Heap sampling must use the read-only count API")
        return gcHeap
    end
    assert(gcValues[option] and type(value) == "number", "Unexpected GC operation")
    gcCalls = gcCalls + 1
    local previous = gcValues[option]
    gcValues[option] = value
    return previous
end
function date() return "12:00:00" end
function UnitFactionGroup(unit)
    assert(type(unit) == "string" and unit:lower() == "player", "Unexpected faction-query unit")
    return playerFaction
end
function InCombatLockdown() return false end
function ClearOverrideBindings() end
function SetOverrideBindingClick() end
local secret = setmetatable({}, {
    __eq = function() error("Compared a restricted value") end,
    __tostring = function() error("Printed a restricted value") end,
})
function issecretvalue(value) return rawequal(value, secret) end
local VisibilityChanged
local function widget(name, parent, kind)
    local object = { scripts = {}, events = {}, textures = {}, shown = true, text = "", enabled = true, mockParent = parent, kind = kind }
    function object:SetAttribute() end
    function object:SetScript(event, callback) self.scripts[event] = callback end
    function object:HookScript(event, callback)
        local previous = self.scripts[event]
        self.scripts[event] = function(...)
            if previous then previous(...) end
            callback(...)
        end
    end
    function object:RegisterEvent(event) self.events[event] = true end
    function object:UnregisterEvent(event) self.events[event] = nil end
    function object:CreateTexture()
        local texture = widget(nil, self, "Texture")
        self.textures[#self.textures + 1] = texture
        return texture
    end
    function object:CreateLine(name, drawLayer, templateName, subLevel)
        assert(name == nil or type(name) == "string", "CreateLine argument 1 must be a name")
        assert(templateName == nil or type(templateName) == "string", "CreateLine argument 3 must be a template name")
        assert(subLevel == nil or type(subLevel) == "number", "CreateLine argument 4 must be a sublevel")
        local line = widget(name, self, "Line")
        line.drawLayer, line.subLevel = drawLayer, subLevel
        function line:SetStartPoint(anchor, target, x, y)
            assert(anchor == "TOPLEFT" and target == self:GetParent() and type(x) == "number" and type(y) == "number")
            self.startY = y
        end
        function line:SetEndPoint(anchor, target, x, y)
            assert(anchor == "TOPLEFT" and target == self:GetParent() and type(x) == "number" and type(y) == "number")
            self.endY = y
        end
        function line:SetThickness(value) self.thickness = value end
        return line
    end
    function object:CreateMaskTexture() return widget() end
    function object:AddMaskTexture(mask) self.mask=mask end
    function object:RemoveMaskTexture(mask) if self.mask==mask then self.mask=nil end end
    function object:SetTextureSliceMargins(...) self.sliceMargins={ ... } end
    function object:ClearTextureSlice() self.sliceMargins=nil end
    function object:CreateFontString() return widget(nil, self, "FontString") end
    function object:GetParent() return self.mockParent end
    function object:GetChildren()
        local children = {}
        for _, child in ipairs(widgets) do
            if child.mockParent == self and child.kind ~= "FontString" and child.kind ~= "Texture" then
                children[#children + 1] = child
            end
        end
        return unpack(children)
    end
    function object:GetRegions()
        local regions = {}
        for _, region in ipairs(widgets) do
            if region.mockParent == self and (region.kind == "FontString" or region.kind == "Texture") then
                regions[#regions + 1] = region
            end
        end
        return unpack(regions)
    end
    function object:GetObjectType() return self.kind end
    function object:GetNumPoints() return self.point and 1 or 0 end
    function object:SetFrameStrata(value) self.strata = value end
    -- SimpleFrameAPI exposes the same boolean signature on both clients.
    function object:SetUserPlaced(value)
        assert(self.kind == "Frame" and type(value) == "boolean", "SetUserPlaced requires a frame and a boolean")
        self.userPlaced = value
    end
    function object:GetFrameStrata()
        return self.strata or (self.mockParent and self.mockParent:GetFrameStrata()) or "MEDIUM"
    end
    function object:IsVisible() return self.shown and (not self.mockParent or self.mockParent:IsVisible()) end
    function object:SetParent(parent)
        local visible = self:IsVisible()
        self.mockParent = parent
        VisibilityChanged(self, visible)
    end
    function object:GetEffectiveScale() return scale end
    function object:GetCenter() return 960, 540 end
    function object:SetSize(w, h) self.width, self.height = w, h end
    function object:GetWidth() return self.fill and self.fill:GetWidth() or self.width or 140 end
    function object:GetHeight() return self.fill and self.fill:GetHeight() or self.height or 140 end
    function object:SetWidth(value) self.width = value end
    function object:SetHeight(value) self.height = value end
    function object:SetAllPoints(target) self.fill = target or self.mockParent end
    function object:SetColorTexture(...) self.color = { ... } end
    function object:SetVertexColor(...) self.vertex = { ... } end
    function object:SetAlpha(value) self.alpha = value end
    function object:GetAlpha() return self.alpha or 1 end
    for _, state in ipairs({"Normal","Pushed","Highlight","Disabled"}) do
        object["Get"..state.."Texture"] = function(self) return self[state.."Texture"] end
        object["Set"..state.."Texture"] = function(self, texture) self[state.."Texture"] = texture end
    end
    function object:SetPoint(...) self.point = { ... } end
    function object:GetPoint() return "LEFT", nil, "CENTER", -20, 0 end
    function object:SetText(value)
        if self.text == value then return end
        self.text = value
        if self.kind == "EditBox" and self.scripts.OnTextChanged then self.scripts.OnTextChanged(self, false) end
    end
    function object:SetJustifyH(value) self.justifyH = value end
    function object:GetText() return self.text end
    function object:GetFontString()
        self.buttonText = self.buttonText or widget(nil, self, "FontString")
        return self.buttonText
    end
    function object:SetFormattedText(format, ...) self:SetText(string.format(format, ...)) end
    function object:GetFont() return "mock-font", 12, "" end
    function object:SetFont(path, size, flags) self.appliedFont = { path, size, flags } end
    if kind == "FontString" then
        function object:GetStringHeight() return 36 end
        function object:GetStringWidth() return #self.text * 8 end
        function object:SetWordWrap(value) self.wordWrap = value end
        function object:SetMaxLines(value) self.maxLines = value end
        function object:SetDrawLayer() end
        function object:SetShadowColor() end
        function object:SetShadowOffset() end
    elseif kind == "Texture" then
        function object:SetHorizTile() end
        function object:SetVertTile() end
        function object:SetRotation(value) self.rotation = value end
    elseif kind == "StatusBar" then
        function object:SetStatusBarTexture(texture)
            self.statusTexture = widget(nil, self, "Texture")
            self.statusTexture:SetTexture(texture)
        end
        function object:GetStatusBarTexture() return self.statusTexture end
        function object:SetStatusBarColor(...) self.statusColor = {...} end
    elseif kind == "EditBox" then
        function object:GetNumLines()
            local _, newlines = self.text:gsub("\n", "")
            return self.mockLineCount or newlines + 1
        end
        function object:GetSpacing() return self.spacing or 0 end
        function object:HasFocus() return false end
        function object:SetTextInsets(...) self.textInsets = {...} end
    elseif kind == "ScrollFrame" then
        function object:UpdateScrollChildRect() self.scrollRectUpdated = true end
        function object:GetVerticalScroll() return self.verticalScroll or 0 end
        function object:GetVerticalScrollRange()
            return self.scrollChild and math.max(0, self.scrollChild:GetHeight() - self:GetHeight()) or 0
        end
        function object:SetScrollChild(child)
            assert(type(child) == "table" and child.GetChildren, "SetScrollChild requires a frame")
            self.scrollChild = child
        end
        function object:SetVerticalScroll(value)
            assert(type(value) == "number", "Vertical scroll expects a numeric offset")
            self.verticalScroll = value
        end
    end
    function object:GetScript(event) return self.scripts[event] end
    function object:SetEnabled(value) self.enabled = value end
    function object:Enable() self.enabled = true end
    function object:Disable() self.enabled = false end
    function object:GetChecked() return self.checked end
    function object:SetNumeric(value) self.numeric = value end
    function object:SetChecked(value) self.checked = value end
    function object:Hide() local visible=self:IsVisible(); self.shown=false; VisibilityChanged(self,visible) end
    function object:Show() local visible=self:IsVisible(); self.shown=true; VisibilityChanged(self,visible) end
    function object:IsShown() return self.shown end
    function object:SetShown(value) if value then self:Show() else self:Hide() end end
    function object:GetFrameLevel() return 1 end
    function object:SetValue(value)
        self.value = value
        if self.scripts.OnValueChanged then self.scripts.OnValueChanged(self, value) end
    end
    function object:GetValue() return self.value end
    function object:GetThumbTexture() self.thumb = self.thumb or widget(nil, self); return self.thumb end
    function object:IsEnabled() return self.enabled end
    function object:IsMouseOver() return false end
    function object:SetupMenu(generator) self.generator = generator end
    function object:GenerateMenu()
        self.generator(self, {SetScrollMode=function() end, CreateRadio=function() end})
    end
    function object:SetDefaultText(text) self.defaultText = text end
    function object:CloseMenu() self.menuClosed = true end
    local harmless = {
        "SetBackdrop", "SetBackdropColor", "SetBackdropBorderColor", "SetHitRectInsets", "SetFrameLevel", "SetScale", "SetButtonState", "LockHighlight", "UnlockHighlight", "SetClampedToScreen", "SetMovable", "EnableMouse",
        "RegisterForDrag", "RegisterForClicks", "SetHighlightTexture", "SetTexture", "SetNormalFontObject",
        "ClearAllPoints", "SetAutoFocus",
        "SetMaxLetters", "ClearFocus", "StartMoving", "StopMovingOrSizing", "SetMultiLine", "SetFontObject", "SetBlendMode", "SetTexCoord",
        "SetAtlas", "SetOrientation", "SetMinMaxValues", "SetValueStep", "SetObeyStepOnDrag", "SetThumbTexture", "EnableMouseWheel", "SetTextColor",
        "SetPropagateKeyboardInput", "EnableKeyboard",
    }
    for _, method in ipairs(harmless) do object[method] = function() end end
    if kind == "Texture" then
        function object:SetTexture(value) self.texture = value end
        function object:GetTexture() return self.texture end
        function object:SetAtlas(atlas) self.atlas = atlas end
        function object:SetDesaturated(value) self.desaturated = value end
        function object:SetTexCoord(...) self.coordinates = {...} end
        function object:GetTexCoord() return unpack(self.coordinates or {0, 1, 0, 1}) end
        function object:GetVertexColor() return unpack(self.vertex or {1, 1, 1, 1}) end
    end
    widgets[#widgets + 1] = object
    object.lastVisible = object:IsVisible()
    if name then names[name] = object end
    return object
end
VisibilityChanged = function()
    local changes = {}
    for _, object in ipairs(widgets) do
        local visible = object:IsVisible()
        if visible ~= object.lastVisible then
            object.lastVisible = visible
            changes[#changes + 1] = {object=object, event=visible and "OnShow" or "OnHide"}
        end
    end
    for _, change in ipairs(changes) do
        local callback = change.object.scripts[change.event]
        if callback then callback(change.object) end
    end
end
function CreateFrame(kind, name, parent, template)
    assert(kind ~= "OffScreenFrame", "Portraits must not create the retired protected snapshot frame")
    assert(template ~= "UIDropDownMenuTemplate", "Forever still depends on legacy dropdown templates")
    local object = widget(name, parent, kind)
    object.template = template
    if template == "MaximizeMinimizeButtonFrameTemplate" then
        object.MaximizeButton = widget(nil, object, "Button")
        object.MinimizeButton = widget(nil, object, "Button")
    end
    if template == "UICheckButtonTemplate" then object.Text = widget(nil, object, "FontString") end
    if template == "ScrollFrameTemplate" then
        assert(kind == "ScrollFrame", "ScrollFrameTemplate requires a ScrollFrame")
        object.ScrollBar = widget(nil, object, "EventFrame")
        function object.ScrollBar:SetHideIfUnscrollable(value)
            assert(type(value) == "boolean", "HideIfUnscrollable requires a boolean")
            self.hideIfUnscrollable = value
        end
        function object:SetPanExtent(value)
            assert(type(value) == "number", "Pan extent requires a numeric offset")
            self.panExtent = value
        end
    end
    if template == "MinimalTabTemplate" then
        object.Text = widget(nil, object, "FontString")
        function object:SetSelected(value) self.selected = value end
        function object:IsSelected() return self.selected == true end
        object:SetScript("OnClick", function(self) self.nativeClicks = (self.nativeClicks or 0) + 1 end)
    end
    if template == "BasicFrameTemplateWithInset" then
        object.CloseButton = widget(nil, object, "Button")
        object.TitleText = widget(nil, object, "FontString")
        object.Bg = widget(nil, object, "Texture")
        object.InsetBg = widget(nil, object, "Texture")
        object.TitleBg = widget(nil, object, "Texture")
        object.TopTileStreaks = widget(nil, object, "Texture")
    end
    frames[#frames + 1] = object
    return object
end
function CreateRadioButtonGroup()
    local group = { buttons = {} }
    function group:AddButton(button)
        self.buttons[#self.buttons + 1] = button
        button.selectionGroup = self
        local index = #self.buttons
        button:HookScript("OnClick", function() self:SelectAtIndex(index) end)
    end
    function group:SelectAtIndex(index)
        assert(self.buttons[index], "Radio selection is outside the registered tabs")
        for buttonIndex, button in ipairs(self.buttons) do
            button:SetSelected(buttonIndex == index)
        end
    end
    return group
end
UIParent, Minimap, FramerateFrame, GameTooltip = widget(), widget(), widget(), widget()
ItemRefTooltip = widget()
GameTooltip.shoppingTooltips = {widget(), widget()}
if flavor == "forerver" then
    TooltipComparisonManager = {tooltip=GameTooltip, anchorFrame=GameTooltip, AnchorShoppingTooltips=function() end}
end
FramerateLabel = flavor=="titan" and widget() or nil
function GameTooltip:SetOwner(owner, anchor)
    self.owner, self.anchor, self.lines = owner, anchor, {}
end
function GameTooltip:GetOwner() return self.owner end
function GameTooltip:IsOwned(owner) return self.owner == owner end
function GameTooltip:IsForbidden() return self.forbidden == true end
function GameTooltip:AddLine(text)
    self.lines = self.lines or {}
    self.lines[#self.lines + 1] = text
end
DEFAULT_CHAT_FRAME = { AddMessage = function(_, message) messages[#messages + 1] = message end }
SlashCmdList, UISpecialFrames, StaticPopupDialogs = {}, {}, {}
YES, NO = "Yes", "No"
BackdropTemplateMixin = {}
local registeredCategories, addonCategories = {}, {}
Settings = { RegisterCanvasLayoutCategory = function(frame, name)
    local category = {frame=frame,name=name}
    registeredCategories[#registeredCategories + 1] = category
    return category
end, RegisterAddOnCategory = function(category) addonCategories[#addonCategories + 1] = category end }
function GetMinRenderScale() return 0.5 end
function GetMaxRenderScale() return 2 end
local resampleCVars = {ResampleQuality = "3", ResampleAlwaysSharpen = "0", ResampleSharpness = "0.2", RenderScale = "1"}
local textureCVars = {
    graphicsTextureResolution = flavor == "titan" and "1" or "2", textureFilteringMode = "5",
    worldBaseMip = "0", terrainMipLevel = "0", componentTextureLevel = "0", useHighResTextures = "1",
}
local allocationCVars = {
    componentTexCacheSize = "32", componentTexLoadLimit = "16", componentCompress = "1",
    GxAllowCachelessShaderMode = "0", ThreadPoolPerThreadAllocator = "1",
    FrameBufferCacheForceNoHeaps = "0", worldPreloadHighResTextures = "1",
}
C_CVar = { GetCVar = function(key)
    assert(type(key) == "string", "CVar getter requires a name")
    return key == "softTargetInteract" and interactCVar or resampleCVars[key] or textureCVars[key] or allocationCVars[key]
end, SetCVar = function(key, value)
    assert(type(key) == "string" and type(value) == "string", "CVar setter requires name and value strings")
    cvarWrites = cvarWrites + 1
end }
MenuUtil = { CreateContextMenu = function(owner, generator)
    menuEntries = {}
    local description = {
        CreateTitle = function() end,
        CreateCheckbox = function(_, title, isSelected, onSelect)
            menuEntries[#menuEntries + 1] = { title = title, isSelected = isSelected, onSelect = onSelect }
        end,
    }
    generator(owner, description)
end }
Enum = { WeaponSlot = {MainHand = 0}, ItemEnchantType = {Permanent = 1, Temporary = 2, Imbue = 3} }
local trainerSpellPostCall
local enemyUnitTooltipPostCall
local itemTooltipPostCalls = {}
if flavor == "forerver" then
    Enum.TooltipDataType = {Item = 0, Spell = 1, Unit = 2}
    TooltipDataProcessor = {AddTooltipPostCall = function(dataType, callback)
        if dataType == Enum.TooltipDataType.Item then
            itemTooltipPostCalls[#itemTooltipPostCalls + 1] = callback
            return
        end
        if dataType == Enum.TooltipDataType.Unit and debug.getinfo(callback, "S").source:match("EnemyHandbook%.lua$") then
            assert(not enemyUnitTooltipPostCall, "Enemy handbook registered the unit tooltip twice")
            enemyUnitTooltipPostCall = callback
            return
        end
        if dataType ~= Enum.TooltipDataType.Spell then return end
        assert(not trainerSpellPostCall and type(callback) == "function", "Invalid spell tooltip post-call binding")
        trainerSpellPostCall = callback
    end}
    function GameTooltip:GetProcessingTooltipInfo() return self.processingInfo end
    function GameTooltip:GetPrimaryTooltipInfo() return self.primaryInfo end
    function GameTooltip:GetPrimaryTooltipData() return self.primaryInfo and self.primaryInfo.tooltipData end
end
ItemLocation = { CreateFromEquipmentSlot = function(_, slot) assert(slot == 16); return {slot = slot} end }
C_Item = {
    GetItemInfo = function(itemID) return "物品" .. itemID, "item:" .. itemID, 1 end,
    GetItemIconByID = function() return 134400 end,
    GetItemID = function(location) assert(location.slot == 16); return 1 end,
    GetItemInfoInstant = function() return 1, nil, nil, nil, nil, 2, pole and 20 or 7 end,
    GetWeaponEnchantInfo = function(slot)
        assert(flavor~="titan", "Titan used Forever's namespaced enchant list")
        assert(slot == Enum.WeaponSlot.MainHand, "Wrong weapon-slot enumeration")
        if apiFailure then error("Unavailable enchant scan") end
        return enchants
    end,
}
C_Spell = { GetSpellName = function() return "Fishing" end }
C_Map = {
    GetMapInfo = function(uiMapID)
        assert(type(uiMapID) == "number", "Map info requires a numeric UI map ID")
        return {name = "Zone " .. uiMapID}
    end,
    GetAreaInfo = function(areaID)
        assert(type(areaID) == "number", "Area info requires a numeric area ID")
        return "Area " .. areaID
    end,
}
function GetBuildInfo() return flavor == "titan" and "3.80.2" or "1.60.1", "70790" end
local localizedNameReads = 0
LibQuestieDB = {Npc = {Get = function(id, field)
    if field == "zoneID" then return id == 9990001 and 14 or nil end
    assert(field == "name", "Localized NPC adapter requested the wrong field")
    localizedNameReads = localizedNameReads + 1
    return id == 6 and "狗头人歹徒" or nil
end}}
if TEST_PLUGIN_LANGUAGE then
    local namedQuestieDB = LibQuestieDB
    LibQuestieDB = nil
    function GetLibQuestieDB(contract, addonName)
        assert(contract == 6 and addonName == "wow_tools", "Incorrect named QuestieDB contract")
        return namedQuestieDB
    end
end
function GetInventoryItemLink(unit, slot)
    assert(unit=="player" and slot==16)
    return pole and "fishing-pole" or "sword"
end
function GetWeaponEnchantInfo()
    assert(flavor=="titan", "Forever used Titan's legacy enchant tuple")
    if apiFailure then error("Unavailable enchant scan") end
    for _, enchant in ipairs(enchants) do
        if enchant.enchantType==2 then return enchant.hasEnchant, enchant.timeLeft end
    end
    return false, nil
end
C_Container = {
    GetContainerNumSlots = function(bag) return bag == 0 and 16 or 0 end,
    GetContainerNumFreeSlots = function() return free, 0 end,
}
if flavor == "forerver" then Enum.BagIndex = {ReagentBag = 5} end
function UnitIsDeadOrGhost() return dead end
local ghost=false
UnitIsDead=UnitIsDeadOrGhost
function UnitIsGhost() return ghost end
function UnitClass() return "战士", "WARRIOR", 1 end
function GetPhysicalScreenSize() return width, height end
function UnitChannelInfo() return channelName, nil, nil, nil, nil, nil, nil, channelID end
function UnitCastingInfo() return castName, nil, nil, nil, nil, nil, "cast-guid", false, castID end
function UnitGUID(unit)
    assert(unit == "softinteract", "Wrong interaction target")
    if guidFailure then error("Unavailable GUID") end
    return targetGUID
end
function UnitIsInteractable(unit)
    assert(unit == "softinteract", "Wrong interactability target")
    if interactFailure then error("Unavailable interaction") end
    return interactable
end
function UnitName(unit) assert(unit == "softinteract"); return targetName end
function UnitExists() error("Do not reject GameObjects with UnitExists") end
-- Native pet contracts are present in both client sources.
function HasPetUI() return false, false end
function IsAltKeyDown() return false end
function GetPetExperience() return 0, 1000 end
function UnitLevel(unit)
    assert(unit == "player" or unit == "pet", "Unexpected pet-level unit")
    return unit == "player" and 60 or 59
end
if flavor == "titan" then
    function GetMaxLevelForLatestExpansion() return 80 end
else
    function GetMaxPlayerLevel() return 60 end
end
local chatMock = dofile(root .. "/addon/tests/BigFootChannel.Mock.lua")
local groupFinderLoader
EventUtil = {}
function EventUtil.ContinueOnAddOnLoaded(name, callback)
    assert(name == "Blizzard_GroupFinder_VanillaStyle" and type(callback) == "function")
    assert(not groupFinderLoader)
    groupFinderLoader = callback
end
function C_Timer.NewTicker(seconds, callback)
    assert(type(seconds) == "number" and seconds > 0 and type(callback) == "function")
    return {Cancel = function() end}
end
local originalHook = hooksecurefunc
function hooksecurefunc(target, method, callback)
    if method == "AnchorShoppingTooltips" then
        assert(flavor == "forerver" and target == TooltipComparisonManager and type(target[method]) == "function")
        chatMock.hooks[method] = callback
    elseif method == "SetPoint" and (target == GameTooltip.shoppingTooltips[1] or target == GameTooltip.shoppingTooltips[2]) then
        local original = target.SetPoint
        assert(type(original) == "function" and type(callback) == "function")
        target.SetPoint = function(...) original(...); callback(...) end
    elseif type(target) == "table" and (method == "SetBarText" or method == "Init" or method == "Invalidate") then
        local original = target[method]
        assert(type(original) == "function", "Post-hooks require a native method")
        target[method] = function(...) original(...); callback(...) end
    else originalHook(target, method, callback) end
end
local recipeHoverEvent = "Professions.RecipeListOnEnter"
local nativeRecipeHover
local function CreateNativeProfessionForm()
    ProfessionsFrame = CreateFrame("Frame", nil, UIParent)
    local page = CreateFrame("Frame", nil, ProfessionsFrame)
    ProfessionsFrame.CraftingPage = page
    page.RecipeList = CreateFrame("Frame", nil, page)
    local form = CreateFrame("Frame", nil, page)
    page.SchematicForm = form
    form:SetSize(360, 484)
    form.currentRecipeInfo = {recipeID = 2159}
    form.TrackRecipeCheckbox = CreateFrame("CheckButton", nil, form, "UICheckButtonTemplate")
    local checkbox = form.TrackRecipeCheckbox
    checkbox.nativeClick = function(self) self:SetChecked(not self:GetChecked()) end
    checkbox:SetScript("OnClick", checkbox.nativeClick)
    function form:GetRecipeInfo() return self.currentRecipeInfo end
    function form:Init(info)
        self.currentRecipeInfo = info
        self.TrackRecipeCheckbox:SetShown(info ~= nil)
    end
    return form
end
if flavor == "forerver" and TEST_PROFESSIONS_PRELOADED then CreateNativeProfessionForm() end
local xpText = widget(nil, nil, "FontString")
local xpBar = {OverlayFrame = {Text = xpText}}
function xpBar:SetBarText(text) self.OverlayFrame.Text:SetText(text) end
function xpBar:UpdateCurrentText() self:SetBarText("100 / 1000") end
StatusTrackingBarInfo = {BarsEnum = {Experience = 4}}
StatusTrackingBarManager = {barContainers = {{bars = {[4] = xpBar}}}}
function GetXPExhaustion() return 12345 end
function UnitXP(unit) assert(unit == "player"); return 100 end
function UnitXPMax(unit) assert(unit == "player"); return 1000 end
-- zhCN GlobalStrings, Titan 3.80.2.71312 and Forever 1.60.1.71427.
ERR_QUEST_REWARD_EXP_I = "获得经验值：%d"
ERR_ZONE_EXPLORED_XP = "发现%s：获得%d点经验值"
COMBATLOG_XPGAIN_FIRSTPERSON = "%s死亡，你获得%d点经验值。"
COMBATLOG_XPGAIN_FIRSTPERSON_GROUP = "%s死亡，你获得了%d点经验值。（+%d点组队奖励）"
COMBATLOG_XPGAIN_FIRSTPERSON_UNNAMED = "你获得了%d点经验值。"
COMBATLOG_XPGAIN_FIRSTPERSON_UNNAMED_RAID = "你获得%d点经验值。（-%d点团队惩罚）"
for line in io.lines(addon .. "wow_tools.toc") do
    if line:match("%.lua%s*$") or line:match("%.xml%s*$") then
        chatMock.LoadAddonFile(addon .. line:gsub("\\", "/"):gsub("%s+$", ""))
    end
end
do
    local compare = assert(chatMock.hooks[flavor == "forerver" and "AnchorShoppingTooltips" or "GameTooltip_ShowCompareItem"])
    local style = WoWTools.modules.character_info.panelStyle
    assert(type(style.BeginItemTooltip) == "function" and type(style.ShowItemTooltip) == "function")
    local previousWidth, previousHeight, cursor = UIParent.width, UIParent.height, GetCursorPosition
    UIParent.width, UIParent.height = 1920, 1080
    if flavor == "titan" then
        function GameTooltip:GetItem() return "Item", "|Hitem:2231:0|h[Item]|h" end
    else
        GameTooltip.primaryInfo = {tooltipData={type=Enum.TooltipDataType.Item, id=2231}}
    end
    local function mockScale(frame, base)
        function frame:GetScale() return base end
        function frame:GetEffectiveScale() return scale * base end
        function frame:SetScale() error("Item comparison must not change the configured tooltip scale") end
    end
    local getScale, effectiveScale, setScale = GameTooltip.GetScale, GameTooltip.GetEffectiveScale, GameTooltip.SetScale
    mockScale(GameTooltip, 1)
    function GameTooltip:GetClampRectInsets()
        return self.leftInset or 0, self.rightInset or 0, self.topInset or 25, self.bottomInset or 0
    end
    function GameTooltip:SetClampRectInsets(left, right, top, bottom)
        assert(type(left) == "number" and type(right) == "number" and type(top) == "number" and type(bottom) == "number")
        self.leftInset, self.rightInset, self.topInset, self.bottomInset = left, right, top, bottom
    end
    for _, tip in ipairs(GameTooltip.shoppingTooltips) do
        tip.GetClampRectInsets = GameTooltip.GetClampRectInsets
        function tip:SetClampRectInsets() error("Equipped tooltips must not have independent screen positions") end
        function tip:IsClampedToScreen() return self.clamped ~= false end
        function tip:SetClampedToScreen(value)
            assert(type(value) == "boolean")
            self.clamped = value
        end
        tip.IsForbidden, tip.IsOwned, tip.owner = GameTooltip.IsForbidden, GameTooltip.IsOwned, GameTooltip
        -- Different effective scales must be converted before binding the anchor offsets.
        function tip:GetPoint(index)
            assert(index == 1 and self.point)
            return unpack(self.point)
        end
        mockScale(tip, 1 / scale)
        assert(tip.scripts.OnShow and tip.scripts.OnHide and tip.scripts.OnSizeChanged)
    end
    local function checkPosition(frame, x, y)
        local left, right, top, bottom = frame:GetClampRectInsets()
        local units = frame:GetEffectiveScale()
        assert(math.abs(left * units + x) < 0.01, "Wrong horizontal position for the item row")
        assert(math.abs((right + frame:GetWidth()) * units + x - UIParent:GetWidth() * scale) < 0.01,
            "Horizontal clamp must allow exactly one position in the frame's own units")
        assert(math.abs(top * units + y - UIParent:GetHeight() * scale) < 0.01
            and math.abs((frame:GetHeight() - bottom) * units - y) < 0.01,
            "Vertical clamp must keep the same top in the frame's own units")
    end
    local function checkRestored(frame)
        local left, right, top, bottom = frame:GetClampRectInsets()
        assert(left == 0 and right == 0 and top == 25 and bottom == 0, "Tooltip clamp insets were not restored")
    end
    local function checkInitialLayout(callback)
        local after = C_Timer.After
        function C_Timer.After() error("A complete item row must be positioned before the first paint") end
        callback()
        C_Timer.After = after
    end
    -- In all cases the hovered item precedes the equipped column(s). The
    -- origin is the pointer in physical pixels, independent of anchor type.
    local cases = {
        {kind="reward", x=120, right=true}, {kind="choice", x=1260},
        {kind="choice", x=160, right=true, nativePoints=true},
        {kind="bag", x=1100, grow=true}, -- main alone fits on the right, the row does not
        {kind="link", x=100, right=true, dual=true}, {kind="reward", x=1160, dual=true},
        {kind="choice", x=175, right=true, dual=true, viewport=600, shift=true},
        {kind="choice", x=245, dual=true, viewport=600, shift=true},
        {kind="bag", x=200, viewport=600, right=true, shift=true},
        {kind="bag", x=220, viewport=600, shift=true},
        {kind="bag", x=840, right=true, grow=true},
        {kind="panel", x=300, right=true}, {kind="panel", x=1230, single=true, right=true},
        {kind="panel", x=1250, single=true},
    }
    local tip, second = unpack(GameTooltip.shoppingTooltips)
    second:SetWidth(110)
    local gap, offset = 8 * scale, 14 * scale
    for _, case in ipairs(cases) do
        local owner = widget()
        UIParent.width = case.viewport or 1920
        owner.type, owner.objectType = case.kind, "item"
        function owner:IsObjectType(kind) return kind == "Button" and case.kind ~= "link" end
        function GetCursorPosition() return case.x, 500 end
        tip:SetShown(not case.single)
        second:SetShown(case.dual or false)
        local function showComparison()
            if flavor == "forerver" then compare(TooltipComparisonManager, true, case.dual or false) else compare(GameTooltip) end
        end
        checkInitialLayout(function()
            if case.kind == "panel" then
                owner.item = {id=2231}
                assert(style.BeginItemTooltip(owner) == GameTooltip)
                style.ShowItemTooltip()
            else
                GameTooltip:SetOwner(owner, case.right and "ANCHOR_LEFT" or "ANCHOR_RIGHT")
                GameTooltip:Show()
                showComparison()
            end
        end)
        local y = 500 - offset
        local columns = {GameTooltip}
        if not case.single then columns[#columns+1] = tip end
        if case.dual then columns[#columns+1] = second end
        local x = -GameTooltip.leftInset * GameTooltip:GetEffectiveScale()
        local function checkLinkedEdges()
            local edge = (GameTooltip:GetWidth() - GameTooltip.leftInset) * GameTooltip:GetEffectiveScale()
            for i = 2, #columns do
                local frame = columns[i]
                local point, relative, target, dx, dy = frame:GetPoint(1)
                assert(point == "TOPLEFT" and relative == columns[i-1] and target == "TOPRIGHT",
                    "Each equipped item must attach to the right edge of the previous tooltip")
                assert(not frame:IsClampedToScreen(), "Independent clamping could push equipped items onto the main item")
                local units = frame:GetEffectiveScale()
                assert(math.abs(dx * units - gap) < 0.01 and dy == 0, "Incorrect edge gap")
                edge = edge + (dx + frame:GetWidth()) * units
            end
            return edge
        end
        checkPosition(GameTooltip, x, y)
        local last = checkLinkedEdges()
        assert(x >= gap - 0.01 and last <= UIParent:GetWidth() * scale - gap + 0.01, "Item row clipped")
        if case.shift then
            local edge = case.right and UIParent:GetWidth() * scale - last or x
            assert(math.abs(edge - gap) < 0.01, "An oversized group must slide as one row at full size")
        elseif case.right then
            assert(math.abs(x - case.x - offset) < 0.01, "Whole row must start to the right of the cursor")
        else
            assert(math.abs(last - case.x + offset) < 0.01, "Whole row must end to the left of the cursor")
        end
        local after, setOwner = C_Timer.After, GameTooltip.SetOwner
        function C_Timer.After() error("Locked comparison requested another layout") end
        function GetCursorPosition() error("Locked comparison read the cursor again") end
        function GameTooltip:SetOwner() error("Same item reset the tooltip owner") end
        if case.nativePoints then
            -- QuestInfo can leave the native left-hand points in place when
            -- GameTooltip becomes visible. Its OnShow must recover the link.
            tip.point = {"RIGHT", GameTooltip, "LEFT", 0, 0}
            GameTooltip.scripts.OnShow(GameTooltip)
            assert(math.abs(checkLinkedEdges() - last) < 0.01,
                "Quest tooltip moved the equipped column")
            -- Native comparison code can write the points after OnShow as well.
            tip:SetPoint("TOP", GameTooltip, 0, 0)
            tip:SetPoint("RIGHT", GameTooltip, "LEFT", 0, 0)
            assert(math.abs(checkLinkedEdges() - last) < 0.01,
                "A late native anchor changed the distance to the pointer")
            tip.point = {"TOPRIGHT", GameTooltip, "TOPLEFT", 0, 0}
            tip.scripts.OnShow(tip)
            assert(math.abs(checkLinkedEdges() - last) < 0.01)
            checkPosition(GameTooltip, case.x + offset, y)
        end
        if case.grow then
            -- Additional bag text changes both widths. The cursor-side edge stays fixed.
            local original, mainWidth = tip:GetWidth(), GameTooltip:GetWidth()
            tip:SetWidth(original + 95)
            tip.scripts.OnSizeChanged(tip, tip:GetWidth(), tip:GetHeight())
            GameTooltip:SetWidth(240)
            GameTooltip.scripts.OnSizeChanged(GameTooltip, 240, GameTooltip:GetHeight())
            local growth = 95 * tip:GetEffectiveScale() + (240 - mainWidth) * GameTooltip:GetEffectiveScale()
            checkPosition(GameTooltip, case.right and x or x - growth, y)
            assert(math.abs(checkLinkedEdges() - (case.right and last + growth or last)) < 0.01)
            tip.width, GameTooltip.width = nil, nil
        end
        if case.kind == "panel" then
            assert(style.BeginItemTooltip(owner) == GameTooltip)
            style.ShowItemTooltip()
        else
            showComparison()
        end
        C_Timer.After, GameTooltip.SetOwner = after, setOwner
        if case.kind == "link" then
            GameTooltip:Hide()
        else
            assert(owner.scripts.OnLeave and owner.scripts.OnHide)
            owner.scripts[case.dual and "OnHide" or "OnLeave"](owner)
        end
        checkRestored(GameTooltip)
        assert(tip:IsClampedToScreen() and second:IsClampedToScreen(), "Original screen clamping was not restored")
        assert(GameTooltip:GetScale() == 1 and tip:GetScale() == 1 / scale and second:GetScale() == 1 / scale)
        tip:Hide()
        second:Hide()
    end
    second.width = nil
    GameTooltip.GetScale, GameTooltip.GetEffectiveScale, GameTooltip.SetScale = getScale, effectiveScale, setScale
    GetCursorPosition = cursor
    GameTooltip:Hide()
    if flavor == "titan" then GameTooltip.GetItem = nil else GameTooltip.primaryInfo = nil end
    UIParent.width, UIParent.height = previousWidth, previousHeight
end
function GameTooltip:SetText(text) self.text = text end
EventRegistry = EventRegistry or {}
function EventRegistry:RegisterCallback(event, callback, recipient)
    if event ~= recipeHoverEvent then return end
    assert(not nativeRecipeHover, "PRR registered the native recipe hover event twice")
    assert(type(callback) == "function" and type(recipient) == "table", "Native callback registry signature mismatch")
    nativeRecipeHover = function(row, info) callback(recipient, row, {recipeInfo = info}) end
end
-- SavedVariables become available after the TOC scripts and before ADDON_LOADED.
if TEST_PLUGIN_LANGUAGE then
    wowDetectorDB = {prr = {db = {settings = {language = TEST_PLUGIN_LANGUAGE}}}}
    wowToolsCharacterSettings = {raynnaBestiary = {db = {language = TEST_PLUGIN_LANGUAGE}}}
end
if TEST_PRR_AUTO_LANGUAGE then
    wowDetectorDB = {prr = {languageDefaultApplied = true, db = {settings = {language = "auto"}}}}
end
if TEST_THIRD_PARTY_DISABLED then
    wowDetectorDB = {thirdPartyAddons = {bigfoot_channel = false, ls_toasts = false, forever_faces = false, better_vendor_ui = false, pet_xp_bar = false,
        raynna_bestiary = false, prr = false, character_info = false, lueur = false}}
end
wowDetectorDB = wowDetectorDB or {}
if flavor == "forerver" and not TEST_THIRD_PARTY_DISABLED then
    wowDetectorDB.petXPBar = { db = { xpTextFontSize = 16 } }
end
if flavor == "forerver" then
    wowDetectorDB.lueur = {db = {schema = 11, savedCVars = {SoftTargetInteract = "1", SoftTargetInteractRange = "20"}}}
    wowToolsCharacterSettings = wowToolsCharacterSettings or {}
    wowToolsCharacterSettings.lueur = {db = {bodyScale = 80}}
end
wowDetectorDB.autoShop = {[159] = 1}
wowDetectorDB.autoShopExitOnPurchase = true
local characterInfo = assert(WoWTools.modules.character_info)
local originalAddonAPI = C_AddOns
local function RejectPigAccess()
    error("Character data accessed !Pig")
end
local isolatedPig = {__index=RejectPigAccess, __newindex=RejectPigAccess}
PIGA, PIG = setmetatable({}, isolatedPig), setmetatable({}, isolatedPig)
C_AddOns = setmetatable({IsAddOnLoaded=function(name)
    assert(name ~= "!Pig", "Character data queried !Pig's loaded state")
    return originalAddonAPI and originalAddonAPI.IsAddOnLoaded and originalAddonAPI.IsAddOnLoaded(name)
end}, {__index=originalAddonAPI})
do
    local showPanel, showButton = ShowUIPanel, UIPanelButton_OnShow
    local showPopup, eachDialog = StaticPopup_Show, StaticPopup_ForEachShownDialog
    ShowUIPanel, UIPanelButton_OnShow, StaticPopup_Show = function() end, function() end, function() end
    StaticPopup_ForEachShownDialog = function(callback, ...)
        assert(type(callback) == "function" and select("#", ...) == 0, "Expected one popup visitor")
    end
    for _, frame in ipairs(frames) do
        if frame.events.ADDON_LOADED then frame.scripts.OnEvent(frame, "ADDON_LOADED", "wow_tools") end
    end
    for _, name in ipairs({"ShowUIPanel", "UIPanelButton_OnShow", "StaticPopup_Show"}) do
        assert(type(chatMock.hooks[name]) == "function", "Missing button skin hook for " .. name)
    end
    chatMock.hooks.StaticPopup_Show("GENERIC_CONFIRMATION")
    -- A forbidden parent may reject even a lookup of GetNumChildren.
    local createHook = assert(chatMock.hooks.CreateFrame)
    local oldAccess, indexed = canaccesstable, false
    local forbidden = setmetatable({}, {__index = function()
        indexed = true
        error("Forbidden frame access")
    end})
    canaccesstable = function(value)
        assert(type(value) == "table")
        return not rawequal(value, forbidden)
    end
    createHook("Button", nil, forbidden, "AuraButtonTemplate")
    assert(not indexed, "CreateFrame hook inspected a forbidden parent")
    canaccesstable = nil
    createHook("Button", nil, forbidden, "AuraButtonTemplate")
    canaccesstable = oldAccess
    ShowUIPanel, UIPanelButton_OnShow = showPanel, showButton
    StaticPopup_Show, StaticPopup_ForEachShownDialog = showPopup, eachDialog
end
assert(characterInfo.Database() == wowToolsCharacterInfoDB and not next(wowToolsCharacterInfoDB.characters),
    "Character data did not initialize its own empty database")
assert((characterInfo.Preferences().recordingPaused == true) == (TEST_THIRD_PARTY_DISABLED == true),
    "Character data did not honor the saved collection preference")
assert(WoWTools and type(WoWTools.modules) == "table", "Addon namespace failed to initialize")
for _, name in ipairs({"wowDetector", "fight_detector", "pet_tamer", "button_style", "ui_addons"}) do
    assert(type(WoWTools.modules[name]) == "table", "Missing module export " .. name)
end
assert(WoWTools.settings and type(WoWTools.settings.Open) == "function", "Missing settings interface")
assert(WoWTools.settings.categories[3].selected == "third_party",
    "Plugin list must be the initial third-party tab")
do
    local drivers = { "系统默认", "XG32UCWG (NVIDIA High Definition Audio)", "Headset Earphone (Plantronics)", "Speakers" }
    local getCVar = C_CVar.GetCVar
    local indexReads, nameReads, enumerations = 0, 0, 0
    C_CVar.GetCVar = function(key)
        if key == "Sound_OutputDriverIndex" then indexReads = indexReads + 1; return "2" end
        if key == "Sound_OutputDriverName" then nameReads = nameReads + 1; return drivers[3] end
        return getCVar(key)
    end
    Sound_GameSystem_GetNumOutputDrivers = function()
        enumerations = enumerations + 1
        return #drivers
    end
    Sound_GameSystem_GetOutputDriverNameByIndex = function(index)
        assert(type(index) == "number" and drivers[index + 1], "Expected a zero-based output driver index")
        return drivers[index + 1]
    end
    Sound_GameSystem_RestartSoundSystem = function() error("Reading output devices must not restart sound") end
    local minimapButton = names.wowToolsMinimapButton
    minimapButton:GetScript("OnClick")(minimapButton, "LeftButton")
    local soundPanel = names.wowToolsSoundControlPanel
    assert(soundPanel:IsShown() and soundPanel.events.CVAR_UPDATE and soundPanel.events.SOUND_DEVICE_UPDATE,
        "Sound popup must use the minimap entry point and register sound events")
    local output = soundPanel.outputGroup
    assert(enumerations >= 2 and indexReads == enumerations and nameReads == enumerations,
        "Output driver enumeration must include both numeric index and full name on every read")
    assert(output.template == "BackdropTemplate" and output.scroll.template == "ScrollFrameTemplate"
        and #output.buttons == #drivers and output.selectedIndex == 2, "Output device group failed its client API contract")
    local driverIndices = { 0, 2, 3, 1 }
    for index, button in ipairs(output.buttons) do
        local driverIndex = driverIndices[index]
        local label = drivers[driverIndex + 1]
        assert(button:GetParent() == output.content and button:GetText() == label
            and button.option.value == driverIndex and button.option.driver == (index == 1 and "System Default" or label)
            and type(button:GetScript("OnMouseDown")) == "function"
            and type(button:GetScript("OnClick")) == "function", "Output driver button was not bound")
    end
    local closeButton = soundPanel.CloseButton
    local close = assert(closeButton:GetScript("OnClick"), "Sound popup must bind the template close button")
    close(closeButton)
    assert(not soundPanel:IsShown() and not soundPanel.events.CVAR_UPDATE
        and not soundPanel.events.SOUND_DEVICE_UPDATE and not soundPanel.events.DISPLAY_SIZE_CHANGED
        and not soundPanel.events.ADAPTER_LIST_CHANGED,
        "Sound popup close button must hide its parent and run the OnHide cleanup")
    C_CVar.GetCVar = getCVar
    Sound_GameSystem_GetNumOutputDrivers, Sound_GameSystem_GetOutputDriverNameByIndex = nil, nil
    Sound_GameSystem_RestartSoundSystem = nil
end
if flavor == "forerver" then
    local bestiary, prr = WoWTools.raynnaBestiary, WoWTools.prr
    local lueur = assert(WoWTools.lueur, "Missing Lueur namespace")
    assert(lueur == WoWTools.modules.lueur and WoWTools.settings.pages.lueur, "Missing Lueur settings binding")
    if TEST_THIRD_PARTY_DISABLED then
        assert(not lueur.db and not SlashCmdList.LUEUR, "Disabled Lueur initialized its runtime")
    else
        local account, character = lueur.GetSettings()
        assert(account == lueur.db and account == wowDetectorDB.lueur.db
            and character == wowToolsCharacterSettings.lueur.db and character.bodyScale == 80,
            "Lueur account and character persistence binding failed")
        assert(type(SlashCmdList.LUEUR) == "function" and type(lueur.OpenMenu) == "function",
            "Missing Lueur settings or slash command")
        assert(type(lueur.EFFECTS.pond) == "table" and type(lueur.PondStyle) == "function"
            and lueur.EFFECTS[lueur.DEFAULTS.markerStyle], "Missing Lueur pond effect or marker binding")
        assert(account.savedCVars.SoftTargetInteract == nil and account.savedCVars.SoftTargetInteractRange == "20",
            "Migration must discard the native checkbox snapshot and keep the glow range")
        local getCVar, setCVar, evaluate = C_CVar.GetCVar, C_CVar.SetCVar, lueur.Evaluate
        local writes = {}
        C_CVar.GetCVar = function() return "3" end
        C_CVar.SetCVar = function(name, value) writes[name] = value end
        lueur.Evaluate = function() end
        account.savedCVars.SoftTargetInteract = "1"
        lueur.ApplyCVars()
        lueur.ReturnCVars()
        lueur.RestoreCVars()
        C_CVar.GetCVar, C_CVar.SetCVar, lueur.Evaluate = getCVar, setCVar, evaluate
        assert(not writes.SoftTargetInteract and writes.SoftTargetInteractRange == "20",
            "Lueur may restore glow variables only")
    end
    assert(bestiary == WoWTools.modules.raynna_bestiary and prr == WoWTools.modules.prr,
        "Bestiary/PRR module namespaces are not isolated")
    assert(bestiary.sourceVersion == "2.4.17" and prr.sourceVersion == "1.10.1" and lueur.sourceVersion == "2.3.0",
        "Adopted source versions differ")
    if TEST_THIRD_PARTY_DISABLED then
        assert(not bestiary.db and not bestiary.BuildBestiary and not RaynnaBestiaryAPI,
            "Disabled Bestiary initialized its runtime")
        assert(not prr.db and not prr.Events and not prr.ready, "Disabled PRR initialized its runtime")
        assert(not trainerSpellPostCall, "Disabled PRR registered the trainer tooltip post-call")
        assert(not nativeRecipeHover, "Disabled PRR registered the native recipe hover event")
    else
        assert(bestiary.db == wowToolsCharacterSettings.raynnaBestiary.db,
            "Bestiary character settings binding failed")
        assert(prr.db == wowDetectorDB.prr.db and prr.ready, "PRR account settings or options binding failed")
        local expectedLanguage = TEST_PLUGIN_LANGUAGE or "zh"
        assert(prr.db.settings.language == (TEST_PRR_AUTO_LANGUAGE and "auto" or expectedLanguage),
            "PRR language default/persistence binding failed")
        assert(prr.Constants.ADDON_TITLE == (expectedLanguage == "zh" and "PRR 配方用途" or "PRR: Professions, Recipes, Reagents"),
            "PRR title localization failed")
        assert(type(prr.Components.ItemTooltip.Fill) == "function"
            and type(prr.Components.GatherTooltip.FillNode) == "function"
            and type(prr.Dataflows.Disenchant.Results) == "function",
            "PRR tooltip component load order failed")
        local options = chatMock.options.WoWToolsPRR().args
        assert(not prr.Components.MinimapButton and not options.interface.args.minimap,
            "Embedded PRR exposes its retired minimap button interface")
        assert(options.gathering.args.recordGathering.type == "toggle"
            and options.gathering.args.showGatheringLevels.type == "toggle"
            and options.gathering.args.showGatheringSkillUp.type == "toggle"
            and options.profession.args.showSkillZones.type == "toggle"
            and options.planner.args.showAuctionPanel.type == "toggle"
            and options.planner.args.useAuctionatorPrices.type == "toggle"
            and options.planner.args.deleteAuctionPrices.type == "execute",
            "PRR controls did not bind to the shared settings canvas")
        assert(type(prr.Components.AuctionPanel.Place) == "function"
            and type(prr.Dataflows.AuctionPrices.ImportAuctionator) == "function"
            and type(prr.Dataflows.Trainers.List) == "function"
            and prr.Database.ProfessionTrainers.Npcs[514].name == "Smith Argus"
            and prr.Database.Trainers[11097].faction == "Alliance",
            "PRR trainer and auction components or recipe-specific trainer data failed to load")
        assert(type(bestiary.AdvanceHoverLoot) == "function", "Bestiary progressive source interface did not load")
        assert(prr.GameData.RememberLearnedRecipe(2149)
            and prr.GameData.IsRecipeKnown(2149), "PRR learned recipe event data binding failed")
        local recipeRow = prr.Components.RecipeRow.Create(CreateFrame("Frame"), function() end)
        prr.Components.RecipeRow.Fill(recipeRow, {
            spellID = 2149, item = 2302, recipeItem = 2406, count = 1,
            reagents = {{2318, 2}, {2320, 1}},
        }, 2318)
        for _, icon in ipairs({recipeRow.result, recipeRow.recipeItem}) do
            local marker = assert(icon.prrKnownRecipe, "PRR learned icon marker binding failed")
            assert(marker.gray.fill == icon.icon and marker.gray.desaturated
                and marker.gray:GetTexture() == icon.icon:GetTexture(), "PRR learned icon grayscale binding failed")
            assert(marker.check:GetTexture() == 136814 and marker.check:IsShown(),
                "PRR learned icon uses a different check mark from Vendor")
        end
        prr.Components.RecipeRow.Fill(recipeRow, {
            spellID = 2152, item = 2303, count = 1, reagents = {},
        }, 2318)
        assert(not recipeRow.result.prrKnownRecipe.check:IsShown()
            and not recipeRow.result.prrKnownRecipe.gray:IsShown()
            and not recipeRow.recipeItem.prrKnownRecipe.check:IsShown(), "PRR recipe row retained an old marker binding")
        assert(type(chatMock.options.WoWToolsPRR) == "function", "PRR options were not registered")
        local options = chatMock.options.WoWToolsPRR()
        assert(options.args.general and options.args.tooltip and options.args.language,
            "PRR embedded options lost pages")
        local postCallCount = #itemTooltipPostCalls
        bestiary.events.scripts.OnEvent(bestiary.events, "PLAYER_LOGIN")
        assert(#itemTooltipPostCalls == postCallCount + 1, "Bestiary item tooltip post-call is not registered")
        local bestiaryItemPostCall = itemTooltipPostCalls[#itemTooltipPostCalls]
        assert(bestiary.ready and type(bestiary.OpenBrowser) == "function", "Bestiary initialization contract failed")
        assert(bestiary.language == expectedLanguage and bestiary.db.language == expectedLanguage,
            "Bestiary language default/persistence binding failed")
        assert(bestiary.Text("Item sources") == (expectedLanguage == "zh" and "物品来源" or "Item sources"),
            "Bestiary text resource binding failed")
        local nameReadsBefore = localizedNameReads
        local name = bestiary.EntityName("Npc", 6, "Kobold Vermin")
        assert(name == (expectedLanguage == "zh" and "狗头人歹徒" or "Kobold Vermin"),
            "Bestiary localized NPC name API binding failed")
        bestiary.EntityName("Npc", 6, "Kobold Vermin")
        assert(localizedNameReads == nameReadsBefore + (expectedLanguage == "zh" and 1 or 0),
            "Bestiary repeated its localized name lookup")
        assert(bestiary.Text("Skinning") == (expectedLanguage == "zh" and "剥皮" or "Skinning"),
            "Bestiary skinning text resource binding failed")
        assert(bestiary.SkinningReference.creatures[113][1] == 113,
            "Bestiary skinning data dependency/load order failed")
        assert(bestiary.ReferenceMonster(250660).drops[271204]
            and bestiary.ReferenceItem(271204).drops[250660],
            "Bestiary Forever dungeon source binding failed")
        local hammer = bestiary.ReferenceItem(285289)
        local observedVendor = assert(bestiary.ReferenceItem(21099).drops["vendor:4553"],
            "Bestiary omitted an observed recipe vendor")
        local referenceVendor = assert(hammer.drops["vendor:248197"], "Bestiary omitted a reference recipe vendor")
        -- Both sources cover 71619. Historical offers retain their earlier source.
        local currentVendor = assert(bestiary.ReferenceItem(5789).drops["vendor:4897"])
        assert(currentVendor.details == "Area 15"
            and currentVendor.source == "Efficient Games Forever vendor observations",
            "Bestiary current Forever vendor source binding failed")
        assert(hammer.recipeItem and observedVendor.kind == "Vendor" and observedVendor.npcID == 4553
            and observedVendor.details == "Area 1497"
            and observedVendor.source == "Efficient Games Forever vendor observations"
            and referenceVendor.details == "Area 17"
            and referenceVendor.source == "DungeonsForeverProf Forever vendor reference"
            and hammer.drops["vendor:256730"].details == "Area 44"
            and hammer.drops["vendor:256730"].source == "DungeonsForeverProf Forever vendor reference"
            and bestiary.ReferenceItem(21099).drops["vendor:5160"].source
                == "DungeonsForeverProf earlier Forever vendor reference",
            "Bestiary recipe vendor identity, area or provenance binding failed")
        assert(bestiary.BundledMetadata.sourceVersion == "1.1.19"
            and bestiary.ReferenceItem(16302).drops["vendor:12776"].source
                == "Efficient Games earlier Forever vendor observations"
            and bestiary.ReferenceItem(21099).drops["vendor:4223"].source
                == "Efficient Games earlier Forever vendor observations"
            and bestiary.ReferenceItem(16382).drops["vendor:5815"].source
                == "Efficient Games earlier Forever vendor observations"
            and bestiary.ReferenceItem(277716).drops["vendor:3168"].source == "QuestieDB Forever metadata",
            "Bestiary earlier and QuestieDB recipe vendor provenance binding failed")
        local spawn = bestiary.SourceLocations(6)[1]
        assert(spawn and type(spawn.area) == "number" and type(spawn.x) == "number"
            and type(spawn.y) == "number" and type(bestiary.ShowSourceLocation) == "function",
            "Bestiary spawn data and map interface binding failed")
        local leatherSources = bestiary.ReferenceItem(2318).drops
        local skinningSource = assert(leatherSources["skinning:113"], "Bestiary item-to-skinning query binding failed")
        assert(skinningSource.kind == "Skinning" and skinningSource.npcID == 113
            and type(skinningSource.rate) == "number" and skinningSource.rate > 0 and skinningSource.rate <= 100,
            "Bestiary skinning source lost its NPC identity or probability contract")
        assert(not leatherSources[113] and not bestiary.ReferenceItem(769).drops[113].kind,
            "Bestiary skinning sources collided with corpse loot")
        local boar = bestiary.ReferenceMonster(113)
        assert(boar.skinning[2318].kind == "Skinning" and boar.skinning[2318].link == "item:2318"
            and boar.skinning[2318].rate == skinningSource.rate and boar.drops[769] and not boar.drops[2318],
            "Bestiary creature skinning query lost its independent loot table or probability units")
        local detail = bestiary.detailFrame
        local originalCursor = GetCursorPosition
        local originalWidth, originalHeight = UIParent.GetWidth, UIParent.GetHeight
        local originalParentScale = UIParent.GetEffectiveScale
        local originalSetScale, originalEffectiveScale = detail.SetScale, detail.GetEffectiveScale
        local cursorX, cursorY, frameScale = 600, 540, 1
        local viewportWidth, viewportHeight, parentScale = width, height, scale
        function GetCursorPosition() return cursorX, cursorY end
        function UIParent:GetWidth() return viewportWidth / parentScale end
        function UIParent:GetHeight() return viewportHeight / parentScale end
        function UIParent:GetEffectiveScale() return parentScale end
        function detail:SetScale(value) frameScale = value end
        function detail:GetEffectiveScale() return parentScale * frameScale end
        local raptor = prr.Dataflows.RecipeIndex.Get(1250153)
        assert(raptor.item == 250076 and raptor.recipeItem == 250184,
            "PRR Raptor Rouladen output and recipe IDs changed")
        local craftingID = "crafting:" .. raptor.spellID
        local prrDataflows, prrDB = prr.Dataflows, prr.db
        prr.Dataflows, prr.db = nil, nil -- The PRR bootstrap remains present when disabled.
        assert(not bestiary.ReferenceItem(raptor.item).drops[craftingID]
            and bestiary.ReferenceItem(raptor.recipeItem).drops[4357],
            "Bestiary item sources must work with PRR disabled")
        bestiary.ShowBestiary(bestiary.ReferenceItem(raptor.recipeItem), false, true)
        assert(not detail.prr:IsShown(), "Bestiary exposed an item lookup with PRR disabled")
        prr.Dataflows, prr.db = prrDataflows, prrDB
        local crafting = assert(bestiary.ReferenceItem(raptor.item).drops[craftingID],
            "Bestiary did not use PRR's created-item index")
        assert(crafting.kind == "Crafting" and crafting.source == "PRR" and crafting.spellID == raptor.spellID
            and crafting.name == prr.GameData.SpellName(raptor.spellID)
            and crafting.details == prr.GameData.ProfessionName(raptor.profession)
            and not bestiary.ReferenceItem(raptor.recipeItem).drops[craftingID],
            "Bestiary crafting provenance, recipe name, profession or item identity binding failed")
        local originalAlt, originalContainerID = IsAltKeyDown, C_Container.GetContainerItemID
        function IsAltKeyDown() return true end
        function C_Container.GetContainerItemID(bag, slot)
            assert(bag == 0 and slot == 4, "Bestiary used the wrong native bag/slot arguments")
            return raptor.recipeItem
        end
        local produced = {type = Enum.TooltipDataType.Item, id = raptor.item, hyperlink = "item:" .. raptor.item}
        for _, request in ipairs({
            {getterName = "GetItemByID", getterArgs = {raptor.recipeItem}},
            {getterName = "GetHyperlink", getterArgs = {"|Hitem:" .. raptor.recipeItem .. ":0|h[Recipe]|h"}},
            {getterName = "GetBagItem", getterArgs = {0, 4}},
        }) do
            detail:Hide()
            request.tooltipData = produced
            GameTooltip.primaryInfo = request
            bestiaryItemPostCall(GameTooltip, {type = produced.type, id = raptor.item})
            assert(not detail:IsShown(), "An appended preview claimed the Bestiary Alt selection")
            bestiaryItemPostCall(GameTooltip, produced)
            assert(detail:IsShown() and detail.name:GetText() == "物品" .. raptor.recipeItem
                and detail.columns[1].rows[1].entry.id == 4357,
                "Bestiary did not use the primary request to show the recipe's Bloodfen Lashtail source")
        end
        detail:Hide()
        GameTooltip.primaryInfo = {getterName = "GetItemByID", getterArgs = {raptor.item}, tooltipData = produced}
        bestiaryItemPostCall(GameTooltip, produced)
        local craftingRow = detail.columns[1].rows[1]
        assert(detail:IsShown() and detail.name:GetText() == "物品" .. raptor.item
            and craftingRow.entry.id == craftingID and craftingRow.location:GetText() == crafting.details
            and craftingRow.detail:GetText() == (expectedLanguage == "zh" and "制造业" or "Crafting"),
            "Bestiary primary tooltip did not bind the crafted item and its profession source row")
        local itemWindow = prr.Components.ItemWindow
        local showCraftingRecipe = assert(itemWindow.ShowCraftingRecipe, "PRR crafting navigation entry point is missing")
        local openedItem, openedSpell
        itemWindow.ShowCraftingRecipe = function(itemID, spellID)
            openedItem, openedSpell = itemID, spellID
        end
        local clickCrafting = assert(craftingRow:GetScript("OnClick"))
        clickCrafting(craftingRow, "RightButton")
        assert(not openedItem and detail:IsShown(), "Bestiary sent a right click to PRR")
        clickCrafting(craftingRow, "LeftButton")
        itemWindow.ShowCraftingRecipe = showCraftingRecipe
        assert(openedItem == raptor.item and openedSpell == raptor.spellID and not detail:IsShown(),
            "Bestiary crafting source did not hand off the crafted item and spell to PRR")
        bestiaryItemPostCall(GameTooltip, produced)
        assert(not detail:IsShown(), "The same Alt press reopened Bestiary after the PRR handoff")
        bestiary.ShowBestiary(bestiary.ReferenceItem(raptor.recipeItem), false, true)
        assert(detail.prr:IsShown() and detail.prr:GetText() == "PRR"
            and detail.prr.point[1] == "RIGHT" and detail.prr.point[2] == detail.pin
            and detail.prr.point[3] == "LEFT" and detail.prr.point[4] < 0,
            "Bestiary item lookup must be immediately left of Pin")
        local setItem, openedFromHeader = itemWindow.SetItem
        itemWindow.SetItem = function(itemID) openedFromHeader = itemID end
        detail.prr:GetScript("OnClick")(detail.prr, "LeftButton")
        itemWindow.SetItem = setItem
        assert(openedFromHeader == raptor.recipeItem and not detail:IsShown(),
            "Bestiary header lookup must pass the selected item ID to PRR")
        GameTooltip.primaryInfo = nil
        IsAltKeyDown, C_Container.GetContainerItemID = originalAlt, originalContainerID
        local savedScale = bestiary.db.bestiary.scale
        local right = detail.columns[2]
        bestiary.ShowBestiary(boar, false, false)
        assert(detail:GetWidth() == 600 and right.frame:IsShown() and not detail.prr:IsShown()
            and right.section:GetText() == bestiary.Text("SKINNING  /  ") .. "2"
            and right.rows[1].entry.drop.kind == "Skinning"
            and right.rows[1].detail:GetText():find("%%")
            and right.frame.point[2] == 300,
            "Bestiary two-column labels, rates, rows or parent anchors are not bound")
        for _, viewport in ipairs({{1920, 1080, 0.7}, {800, 600, 1.25}}) do
            viewportWidth, viewportHeight, parentScale = unpack(viewport)
            for _, configuredScale in ipairs({0.4, 1, 1.8}) do
                bestiary.db.bestiary.scale = configuredScale
                for _, cursor in ipairs({{8, 8}, {viewportWidth / 2, viewportHeight / 2},
                    {viewportWidth - 8, viewportHeight - 8}}) do
                    cursorX, cursorY = unpack(cursor)
                    bestiary.ShowBestiary(boar, false, false)
                    local effective = detail:GetEffectiveScale()
                    local left, top = detail.point[4] * effective, detail.point[5] * effective
                    local panelWidth, panelHeight = detail:GetWidth() * effective, detail:GetHeight() * effective
                    assert(detail.point[2] == UIParent and detail.point[3] == "BOTTOMLEFT"
                        and left >= 7.99 and left + panelWidth <= viewportWidth - 7.99
                        and top <= viewportHeight - 7.99 and top - panelHeight >= 7.99
                        and (left >= cursorX + 15.99 or left + panelWidth <= cursorX - 15.99),
                        "Bestiary cursor/screen coordinate contract fails for combined width and effective scale")
                    assert(bestiary.db.bestiary.scale == configuredScale,
                        "Bestiary cursor fitting changed the saved scale")
                end
            end
        end
        bestiary.ShowBestiary(bestiary.ReferenceMonster(6), false, true)
        assert(detail:GetWidth() == 300 and not right.frame:IsShown(),
            "Bestiary single-column creature binding retained the skinning column")
        bestiary.ShowBestiary(bestiary.ReferenceItem(2318), false, true)
        assert(detail:GetWidth() == 300 and not right.frame:IsShown()
            and detail.columns[1].rows[1].location:IsShown(),
            "Bestiary item-source row binding changed with the creature columns")
        local potion = bestiary.ReferenceItem(5642)
        assert(potion.drops["vendor:3348"] and potion.drops["vendor:12245"],
            "Bestiary failed to merge existing and observed recipe vendor records")
        local flask = bestiary.ReferenceItem(13519)
        assert(flask.drops[10363].rate and flask.drops["vendor:227853"],
            "Bestiary lost the existing drop or the supplemental recipe vendor")
        bestiary.ShowBestiary(flask, false, true)
        assert(detail.columns[1].rows[1].entry.drop.kind == "Vendor"
            and detail.columns[1].rows[1].detail:GetText() == bestiary.Text("Vendor sale")
            and detail.columns[1].rows[2].entry.id == 10363,
            "Bestiary recipe sources do not put the vendor sale ahead of a rated drop")
        detail:Hide()
        bestiary.db.bestiary.scale = savedScale
        GetCursorPosition = originalCursor
        UIParent.GetWidth, UIParent.GetHeight = originalWidth, originalHeight
        UIParent.GetEffectiveScale = originalParentScale
        detail.SetScale, detail.GetEffectiveScale = originalSetScale, originalEffectiveScale
        local recipes = prr.Dataflows.RecipeIndex.ReagentFor(2318)
        assert(type(recipes) == "table" and #recipes > 0 and recipes[1].spellID,
            "PRR indexed item recipe query contract failed")
        assert(not bestiary.CreateRecipeView and not bestiary.RefreshRecipeView and not prr.GetItemRecipes
            and not bestiary.detailFrame.recipeView and not bestiary.detailFrame.recipesTab,
            "Bestiary still loads its retired recipe integration")
        local repairedRecipe = prr.Dataflows.RecipeIndex.CraftedBy(2308)[1]
        assert(repairedRecipe.spellID == 2159 and repairedRecipe.skill == 50 and not repairedRecipe.skillReference,
            "PRR native Forever skill supplement binding failed")
        local sourceDetails = assert(repairedRecipe.details, "PRR recipe detail dependency/load order failed")
        assert(sourceDetails.trainers[1].npcID == 1385 and not sourceDetails.trainers[1].reference
            and prr.Database.Trainers[1385].name == "Brawn", "PRR named trainer identity binding failed")
        assert(prr.Database.RecipeDetails[3861].skill == 150 and not prr.Database.RecipeDetails[3861].skillReference,
            "PRR observed Forever skill requirement did not replace the conflicting borrowed value")
        assert(prr.SkillRange.Text({skill = 185, skillReference = true}):find("[185*]", 1, true),
            "PRR borrowed skill label lost its reference marker")
        prr.Components.RecipeRow.Fill(recipeRow, repairedRecipe, 2318)
        assert(recipeRow.trainers:IsShown()
            and recipeRow.trainers:GetText():find("Zone 1434 (31.7, 28.8)", 1, true)
            and not recipeRow.trainers:GetText():find("Brawn", 1, true),
            "PRR recipe row does not bind its location-only map/coordinate summary")
        assert(prr.RecipeSources.TrainerLocation(3184) == "Zone 1411 (55.5, 74.1)",
            "PRR documented Forever trainer location is missing")
        assert(prr.RecipeSources.TrainerLocation(9990001) == "Area 14",
            "PRR trainer location did not bind the Questie zone/native area fallback")
        local ruggedRecipe = prr.Dataflows.RecipeIndex.CraftedBy(8170)[1]
        assert(ruggedRecipe.skill == 225
            and prr.SkillRange.Text(ruggedRecipe):find("[225]", 1, true)
            and prr.RecipeSources.Summary(ruggedRecipe):find("Zone 1444 (74.4, 43.1)", 1, true)
            and not prr.RecipeSources.Summary(ruggedRecipe):find("1425", 1, true)
            and not prr.RecipeSources.Summary(ruggedRecipe):find("1434", 1, true),
            "PRR Rugged Leather still binds the unknown requirement or Stranglethorn trainer list")
        prr.RecipeSources.AddTooltip(GameTooltip, repairedRecipe)
        local locationLines = {}
        prr.RecipeSources.AddTooltip({AddLine = function(_, line) locationLines[#locationLines + 1] = line end}, {
            spellID = 2159,
            details = {trainers = {{npcID = 1385, reference = true}, {npcID = 1385}, {npcID = 1385}}},
        })
        assert(#locationLines == 1 and locationLines[1]:find("Zone 1434 (31.7, 28.8)", 1, true)
            and not locationLines[1]:find("Brawn", 1, true),
            "PRR location tooltip must deduplicate locations and prefer observed source provenance")
        local factionRecipe = {details = {trainers = {
            {npcID = 11097}, {npcID = 11098}, {npcID = 2836}, {npcID = 2836},
            {npcID = 11097, reference = true},
        }}}
        local text = prr.Localization.Text
        local function checkFactionLocations(faction, included, excluded)
            playerFaction = faction
            local location = prr.RecipeSources.TrainerLocation(included)
            local neutral = prr.RecipeSources.TrainerLocation(2836)
            assert(prr.RecipeSources.Summary(factionRecipe) == text("tooltip.learning_location", location)
                .. text("tooltip.other_locations", 1),
                "PRR location summary or count includes an opposing-faction trainer")
            local lines = {}
            prr.RecipeSources.AddTooltip({AddLine = function(_, line) lines[#lines + 1] = line end}, factionRecipe)
            assert(#lines == 1 and lines[1]:find(location, 1, true) and lines[1]:find(neutral, 1, true)
                and not lines[1]:find(prr.RecipeSources.TrainerLocation(excluded), 1, true),
                "PRR tooltip did not retain friendly and neutral learning locations")
            local opposing = {details = {trainers = {{npcID = excluded}, {npcID = excluded, reference = true}}}}
            assert(prr.RecipeSources.Summary(opposing) == nil, "An opposing-only recipe still shows a learning location")
            lines = {}
            prr.RecipeSources.AddTooltip({AddLine = function(_, line) lines[#lines + 1] = line end}, opposing)
            assert(#lines == 0, "An opposing-only recipe still adds tooltip locations")
        end
        checkFactionLocations("Alliance", 11097, 11098)
        checkFactionLocations("Horde", 11098, 11097)
        playerFaction = secret
        assert(prr.RecipeSources.Summary(factionRecipe) == text("tooltip.learning_location",
            prr.RecipeSources.TrainerLocation(2836)), "A restricted player faction leaked faction-specific locations")
        playerFaction = "Horde"
        local unknownTeacher = {details = {trainers = {{npcID = 9990001}}}}
        assert(prr.RecipeSources.Summary(unknownTeacher) == nil,
            "A teacher with unknown faction was treated as neutral")
        local neutralReference = {details = {trainers = {{npcID = 11557, reference = true}}}}
        assert(prr.RecipeSources.Summary(neutralReference) == text("tooltip.learning_location",
            prr.RecipeSources.TrainerLocation(11557) .. text("tooltip.reference_mark")),
            "A neutral reputation teacher lost its location or reference marker")
        local form = ProfessionsFrame and ProfessionsFrame.CraftingPage.SchematicForm
        if not form then
            form = CreateNativeProfessionForm()
            for _, frame in ipairs(frames) do
                if frame.events.ADDON_LOADED then frame.scripts.OnEvent(frame, "ADDON_LOADED", "Blizzard_Professions") end
            end
        end
        local checkbox = form.TrackRecipeCheckbox
        form:Init({recipeID = 2159})
        assert(not checkbox.prrSkillRange and checkbox:IsShown()
            and checkbox:GetScript("OnClick") == checkbox.nativeClick,
            "The native tracking checkbox must remain visible with its native click binding and no PRR skill label")
        local hover = assert(nativeRecipeHover, "PRR did not register the native recipe hover event")
        local list = ProfessionsFrame.CraftingPage.RecipeList
        local scrollTarget = CreateFrame("Frame", nil, list)
        local row = CreateFrame("Button", nil, scrollTarget)
        row.Label = row:CreateFontString()
        local info = {recipeID = 2149, name = "Handstitched Leather Boots"}
        local hoverLevels = prr.SkillRange.Text(prr.Dataflows.RecipeIndex.Get(info.recipeID))
        local skillLine = text("tooltip.skill_range", hoverLevels)
        GameTooltip:Hide()
        hover(row, info)
        assert(GameTooltip:IsOwned(row) and GameTooltip.anchor == "ANCHOR_RIGHT"
            and GameTooltip:GetText() == info.name and GameTooltip.lines[1] == skillLine,
            "Native hover must use the hovered recipe ID and native tooltip API")
        GameTooltip:SetOwner(row.Label, "ANCHOR_RIGHT")
        GameTooltip:AddLine(info.name)
        GameTooltip:Show()
        hover(row, info)
        assert(GameTooltip:IsOwned(row.Label) and #GameTooltip.lines == 2
            and GameTooltip.lines[1] == info.name and GameTooltip.lines[2] == skillLine,
            "PRR did not append the skill range to the native truncated-title tooltip")
        local otherListRow = CreateFrame("Button", nil, ProfessionsFrame)
        hover(otherListRow, info)
        hover(row, {recipeID = secret})
        hover(row, {recipeID = 99999999, name = "Unknown recipe"})
        assert(GameTooltip:IsOwned(row.Label) and #GameTooltip.lines == 2,
            "PRR decorated a foreign recipe list or a recipe without a readable skill range")
        GameTooltip:Hide()

        local trainerPostCall = assert(trainerSpellPostCall, "PRR did not bind the native spell tooltip post-call")
        local showRecipeCost = prr.db.settings.showRecipeCost
        prr.db.settings.showRecipeCost = false
        local trainerLevels = prr.SkillRange.Text(prr.Dataflows.RecipeIndex.Get(9198))
        GameTooltip.lines = {"Native trainer tooltip"}
        GameTooltip.processingInfo = {getterName = "GetTrainerService"}
        trainerPostCall(GameTooltip, {id = 9198})
        assert(GameTooltip.lines[1] == "Native trainer tooltip"
            and GameTooltip.lines[2] == text("tooltip.skill_range", trainerLevels),
            "PRR trainer tooltip did not append the indexed recipe skill range")
        local trainerRecipe = prr.Dataflows.RecipeIndex.Get(1257426)
        assert(trainerRecipe.skill == 140 and trainerRecipe.yellow == 145)
        local aboveYellow = prr.Dataflows.RecipeIndex.Get(10619)
        assert(prr.SkillRange.Zone(aboveYellow, 224).zone == "locked"
            and prr.SkillRange.Zone(aboveYellow, 225).zone ~= "locked",
            "PRR skill zones did not honor a verified above-yellow learning requirement")
        local nativeTrainerRank = 150
        function GetTrainerServiceSkillReq(serviceIndex)
            assert(serviceIndex == 7, "PRR did not use the tooltip's trainer service index")
            return "Tailoring", nativeTrainerRank, false
        end
        GameTooltip.processingInfo.getterArgs = {7}
        GameTooltip.lines = {}
        trainerPostCall(GameTooltip, {id = trainerRecipe.spellID})
        assert(GameTooltip.lines[1] == text("tooltip.skill_range", prr.SkillRange.Text(trainerRecipe, 150))
            and GameTooltip.lines[1]:find("[150]", 1, true),
            "PRR did not use the native trainer rank for the current teaching route")
        nativeTrainerRank = secret
        trainerPostCall(GameTooltip, {id = trainerRecipe.spellID})
        assert(GameTooltip.lines[2] == text("tooltip.skill_range", prr.SkillRange.Text(trainerRecipe)),
            "PRR did not fall back to the index for a restricted trainer rank")
        GetTrainerServiceSkillReq = nil
        trainerPostCall(GameTooltip, {id = 99999999})
        trainerPostCall(GameTooltip, {id = secret})
        GameTooltip.processingInfo = {getterName = "GetSpellByID"}
        trainerPostCall(GameTooltip, {id = 9198})
        assert(#GameTooltip.lines == 2, "PRR added trainer levels to an unrelated or unreadable spell")
        GameTooltip.processingInfo = nil
        prr.db.settings.showRecipeCost = true
        function GameTooltip:AddDoubleLine(left, right)
            assert(type(left) == "string" and type(right) == "string", "PRR cost tooltip line requires two strings")
            self:AddLine(left)
        end
        GameTooltip.lines = {}
        trainerPostCall(GameTooltip, {id = 9198})
        assert(#GameTooltip.lines == 2 and GameTooltip.lines[2]:find(text("tooltip.recipe_reagents"), 1, true),
            "PRR recipe tooltip did not bind the material cost line")
        GameTooltip.AddDoubleLine = nil
        prr.db.settings.showRecipeCost = showRecipeCost
        ProfessionsFrame:Hide()
        WoWTools.settings.Open("raynna_bestiary")
        assert(bestiary.optionsPanel and bestiary.optionsPanel:GetParent() == bestiary.settingsPanel,
            "Bestiary options are not embedded in the shared canvas")
        assert(bestiary.languageDropdown.template == "WowStyle1DropdownTemplate",
            "Bestiary language selector is not the native dropdown")
        bestiary.languageDropdown:GenerateMenu()
        WoWTools.settings.window:Hide()
    end
end
local experienceText = assert(WoWTools.experienceText, "Missing experience text module")
assert(type(experienceText.SetPercentEnabled) == "function"
    and type(experienceText.IsPercentEnabled) == "function", "Missing XP percentage interfaces")
assert(not experienceText.IsPercentEnabled(), "XP percentage must default to disabled")
assert(experienceText.SetEnabled(true) and experienceText.SetPercentEnabled(true), "XP text setters failed")
assert(wowDetectorDB.displayFonts.showRestedXP and wowDetectorDB.displayFonts.showXPPercent
    and xpText:GetText() == "100 / 1000-10.0%（12345-1234.5%）", "XP text API or persistence binding failed")
local xpEvents
for _, frame in ipairs(frames) do
    if frame.events.PLAYER_LEVEL_UP and frame.events.PLAYER_XP_UPDATE and frame.events.ADDON_LOADED then
        assert(not xpEvents, "Experience text events are registered more than once")
        xpEvents = frame
    end
end
assert(xpEvents, "Missing XP level-up event binding")
local levelRefresh, originalAfter = nil, C_Timer.After
C_Timer.After = function(delay, callback)
    assert(delay == 0 and type(callback) == "function", "XP level-up refresh timer signature failed")
    assert(not levelRefresh, "XP level-up refresh registered more than once")
    levelRefresh = callback
end
xpEvents.scripts.OnEvent(xpEvents, "PLAYER_LEVEL_UP", 61)
C_Timer.After = originalAfter
assert(levelRefresh, "Missing XP level-up refresh callback")
levelRefresh()
local settingsWindow, settingsCanvas = WoWTools.settings.window, WoWTools.settings.canvas
for _, texture in ipairs({settingsWindow.Bg, settingsWindow.InsetBg, settingsWindow.TitleBg, settingsCanvas.background}) do
    assert(texture.color and texture.color[1] == 32 / 255 and texture.color[2] == 32 / 255
        and texture.color[3] == 32 / 255 and texture.color[4] == 1, "Settings background must use opaque solid dark gray")
end
assert(not settingsWindow.TopTileStreaks:IsShown(), "Settings background retains native streak artwork")
assert(settingsCanvas.background:GetParent() == settingsCanvas and settingsCanvas.background.fill == settingsCanvas,
    "Solid settings background does not cover the shared canvas")
assert(WoWTools.settings.pages.button_style.frame == WoWTools.buttonStyle.panel
    and WoWTools.modules.button_style == WoWTools.buttonStyle, "Button skin page module binding failed")
assert(#WoWTools.buttonStyle.editors == 1, "Button skin editor is registered more than once")

local graphicControls, graphicTabs, uiTabs = {}, {}, {}
local hoverControl, framerateControl
local graphicContent = WoWTools.settings.pages.inner_graphic_config.content
local uiContent = WoWTools.settings.pages.ui_addons.content
for _, frame in ipairs(frames) do
    local definition = frame.definition
    if definition and definition.cvar then
        assert(not graphicControls[definition.cvar], "Graphics control was registered twice " .. definition.cvar)
        graphicControls[definition.cvar] = frame
    end
    if definition and definition.key == "chatItemHover" then
        assert(not hoverControl, "Chat item hover checkbox must be unique")
        hoverControl = frame
    elseif definition and definition.key == "frameratePosition" then
        framerateControl = frame
    end
    if frame.template == "MinimalTabTemplate" and frame:GetParent() == graphicContent then
        graphicTabs[frame.Text:GetText()] = frame
    elseif frame.template == "MinimalTabTemplate" and frame:GetParent() == uiContent then
        uiTabs[frame.Text:GetText()] = frame
    end
end
for _, name in ipairs({"缓存与分配", "界面", "字体", "Lua"}) do
    assert(uiTabs[name] and not graphicTabs[name], "UI category is bound to the wrong settings page " .. name)
end
assert(hoverControl and framerateControl and hoverControl:GetParent() == framerateControl:GetParent(),
    "Chat item hover must share the UI interface tab")
do
    local keys = {xpPercent = true, restedXP = true, xpJourney = true, xpGainPercent = true}
    local xpControls = {}
    for _, frame in ipairs(frames) do
        local key = frame.definition and frame.definition.key
        if keys[key] then
            assert(not xpControls[key] and frame:GetParent() == framerateControl:GetParent()
                and frame.template == "UICheckButtonTemplate", "XP option must be a unique Interface checkbox " .. key)
            xpControls[key] = frame
        end
    end
    local percent = assert(xpControls.xpPercent, "Missing XP percent checkbox")
    local rested = assert(xpControls.restedXP, "Missing rested XP checkbox")
    local journey = assert(xpControls.xpJourney, "Missing XP journey checkbox")
    uiTabs["界面"].scripts.OnClick(uiTabs["界面"])
    assert(percent:GetChecked() and rested:GetChecked() and not journey:GetChecked(),
        "XP checkboxes must reflect the existing account values and default journey to disabled")

    local originalLevel = UnitLevel
    function UnitLevel(unit)
        assert(unit == "player", "XP journey must query the player level")
        return 59
    end
    journey:SetChecked(true)
    journey.scripts.OnClick(journey)
    local progress = flavor == "titan" and "5275725/5516005(95.64%)" or "3875000/4084700(94.87%)"
    assert(wowDetectorDB.displayFonts.showXPJourney and
        xpText:GetText() == "100 / 1000-10.0%（12345-1234.5%）    " .. progress,
        "XP journey must append the client-specific cumulative XP, with two decimal places")
    percent:SetChecked(false)
    percent.scripts.OnClick(percent)
    rested:SetChecked(false)
    rested.scripts.OnClick(rested)
    assert(xpEvents.events.PLAYER_XP_UPDATE and xpText:GetText() == "100 / 1000    " .. progress,
        "The journey checkbox must be independent of the other XP options")

    UnitLevel = originalLevel
    xpBar:SetBarText("100 / 1000")
    local total = flavor == "titan" and "5516005" or "4084700"
    assert(xpText:GetText() == "100 / 1000    " .. total .. "/" .. total .. "(100.00%)",
        "XP past the level 60 goal must be capped at the goal")
    journey:SetChecked(false)
    journey.scripts.OnClick(journey)
    assert(wowDetectorDB.displayFonts.showXPJourney == false and not xpEvents.events.PLAYER_XP_UPDATE
        and xpText:GetText() == "100 / 1000", "Disabling the last XP option must restore native text")

    local gain = assert(xpControls.xpGainPercent, "Missing XP gain percentage checkbox").definition
    assert(not gain.isEnabled() and gain.setEnabled(true) and wowDetectorDB.displayFonts.showXPGainPercent)
    local combat = assert(chatMock.filters.CHAT_MSG_COMBAT_XP_GAIN)
    local system = assert(chatMock.filters.CHAT_MSG_SYSTEM)
    assert(#combat == 1 and #system == 1 and not xpEvents.events.PLAYER_XP_UPDATE,
        "XP gain filters must be independent of bar updates and third-party chat addons")
    local originalMax = UnitXPMax
    function UnitXPMax(unit) assert(unit == "player"); return 3000 end
    local discard, text, sender, unused, id = combat[1](ChatFrame1, "CHAT_MSG_COMBAT_XP_GAIN",
        COMBATLOG_XPGAIN_FIRSTPERSON_GROUP:format("7号目标", 38, 5), "sender", nil, 42)
    assert(discard == false and text == "7号目标死亡，你获得了38点经验值（1.27%）。（+5点组队奖励）"
        and sender == "sender" and unused == nil and id == 42, "XP filter must preserve the chat event tuple")
    local function SystemText(message)
        local blocked, replacement = system[1](ChatFrame1, "CHAT_MSG_SYSTEM", message)
        assert(blocked == false)
        return replacement
    end
    assert(SystemText(ERR_QUEST_REWARD_EXP_I:format(375)) == "获得经验值：375（12.50%）")
    assert(SystemText(ERR_ZONE_EXPLORED_XP:format("第9区", 30)) == "发现第9区：获得30点经验值（1.00%）")
    assert(not SystemText(secret) and not SystemText("你获得了15点公会经验。"))
    function UnitXPMax() return 0 end
    assert(not SystemText(ERR_QUEST_REWARD_EXP_I:format(375)))
    UnitXPMax = originalMax
    assert(gain.setEnabled(false) and not gain.isEnabled() and #combat == 0 and #system == 0)
end
assert(hoverControl.template == "UICheckButtonTemplate" and not hoverControl:GetChecked(),
    "Chat item hover must initially be optional")
hoverControl:SetChecked(true)
hoverControl.scripts.OnClick(hoverControl)
assert(WoWTools.chatItemHover.IsEnabled() and wowDetectorDB.chatItemHover == true,
    "Chat item hover checkbox must save its account value")
hoverControl:SetChecked(false)
hoverControl.scripts.OnClick(hoverControl)
assert(not WoWTools.chatItemHover.IsEnabled(), "Chat item hover checkbox must support disabling")
if flavor == "forerver" then
    local categoryControl
    for _, frame in ipairs(frames) do
        local definition = frame.definition
        if definition and definition.categoryCollapse then
            assert(not categoryControl, "Category collapse checkbox must be unique")
            categoryControl = frame
        end
    end
    assert(categoryControl and framerateControl and categoryControl:GetParent() == framerateControl:GetParent(),
        "Category collapse must share the UI interface tab")
    assert(categoryControl.template == "UICheckButtonTemplate" and not categoryControl:GetChecked(),
        "Category collapse must initially be optional")
    categoryControl:SetChecked(true)
    categoryControl.scripts.OnClick(categoryControl)
    assert(WoWTools.categoryCollapse.IsEnabled() and wowDetectorDB.categoryCollapse.enabled == true,
        "Category collapse checkbox must bind to the account setter")
    categoryControl:SetChecked(false)
    categoryControl.scripts.OnClick(categoryControl)
    assert(not WoWTools.categoryCollapse.IsEnabled(), "Category collapse checkbox must support disabling")
    assert(uiTabs["背包整合"] and not graphicTabs["背包整合"], "Bag integration settings page binding failed")
    local bags = assert(WoWTools.bagIntegration, "Missing bag integration module")
    assert(type(bags.SetEnabled) == "function" and type(bags.IsEnabled) == "function", "Missing bag settings interfaces")
    assert(not bags.IsEnabled() and not bags.active, "Bag integration must initially be optional")
    assert(#bags.views == 1 and bags.views[1].enabled.template == "UICheckButtonTemplate",
        "Bag integration checkbox must bind to the shared UI page")
end
for tabName, values in pairs({["重采样"] = resampleCVars, ["贴图质量"] = textureCVars, ["缓存与分配"] = allocationCVars}) do
    local tabs = tabName == "缓存与分配" and uiTabs or graphicTabs
    local tab = assert(tabs[tabName], "Missing settings tab " .. tabName)
    assert(tab.Text.wordWrap == false and tab:GetWidth() >= tab.Text:GetStringWidth(),
        "Graphics navigation does not fit its single-line label " .. tabName)
    local pageParent
    for key, value in pairs(values) do
        local control = assert(graphicControls[key], "Missing graphics control " .. key)
        local definition = control.definition
        assert(type(definition.description) == "string" and #definition.description > 0, "Missing graphics value descriptions")
        pageParent = pageParent or control:GetParent()
        assert(control:GetParent() == pageParent, "Graphics controls use different category pages")
        local content = tabName == "缓存与分配" and uiContent or graphicContent
        assert(pageParent:GetParent():GetParent() == content, "CVar control has the wrong settings host")
        if definition.numeric then
            assert(control.input.numeric == not definition.decimal, "Numeric CVar input mode does not match its type")
            assert(tonumber(control.input:GetText()) == tonumber(value), "CVar input binding failed")
        else
            assert(control:GetChecked() == (value ~= "0"), "Boolean CVar binding failed")
        end
    end
end
assert(graphicControls.graphicsTextureResolution.definition.maximum == (flavor == "titan" and 1 or 2),
    "Texture resolution enum uses the other client's range")
assert(graphicControls.textureFilteringMode.definition.maximum == 5
    and graphicControls.textureFilteringMode.definition.meanings[5], "Texture filtering enum contract failed")
assert(graphicControls.ThreadPoolPerThreadAllocator.definition.maximum == 2
    and graphicControls.ThreadPoolPerThreadAllocator.definition.meanings[0], "Thread allocator enum contract failed")
assert(graphicControls.ResampleQuality.definition.maximum == 3 and graphicControls.ResampleQuality.definition.meanings[0],
    "Resample quality enum contract failed")
assert(graphicControls.ResampleAlwaysSharpen.definition.meanings[0] and graphicControls.ResampleAlwaysSharpen.definition.meanings[1],
    "Sharpening boolean contract failed")
assert(graphicControls.ResampleSharpness.definition.disabledValue == -1 and graphicControls.ResampleSharpness.definition.maximum == 2,
    "Resample sharpness range contract failed")
assert(graphicControls.RenderScale.definition.minimum == GetMinRenderScale()
    and graphicControls.RenderScale.definition.maximum == GetMaxRenderScale(), "Render scale native bounds binding failed")

assert(WoWTools.luaGC and type(WoWTools.luaGC.Save) == "function", "Missing Lua GC settings interface")
assert(#WoWTools.luaGC.views > 0, "Missing Lua GC settings controls")
for _, view in ipairs(WoWTools.luaGC.views) do
    assert(view.period:GetText() == "60", "Lua GC period must default to 60 seconds")
end
local secondsLabel
for _, object in ipairs(widgets) do
    if object.kind == "FontString" and object:GetText() == "校准周期（秒）" then secondsLabel = object end
end
assert(secondsLabel, "Lua GC period unit must be seconds")
do
    local monitor
    for _, frame in ipairs(frames) do
        local onEvent = frame.scripts.OnEvent
        if frame.events.PLAYER_ENTERING_WORLD and onEvent and debug.getinfo(onEvent, "S").source:match("LuaGC%.lua$") then
            monitor = frame
            break
        end
    end
    assert(monitor and monitor.events.PLAYER_LOGOUT, "Lua heap monitor must bind to the client lifecycle")
    local nativeTicker, nativeNewProxy = C_Timer.NewTicker, newproxy
    local sample, marker
    function C_Timer.NewTicker(seconds, callback)
        sample = callback
        return nativeTicker(seconds, callback)
    end
    function newproxy(prototype)
        local proxy = nativeNewProxy(prototype)
        if prototype ~= true then marker = proxy end
        return proxy
    end
    monitor.scripts.OnEvent(monitor, "PLAYER_ENTERING_WORLD")
    assert(type(sample) == "function" and type(getmetatable(marker).__gc) == "function",
        "Lua heap monitor must bind to the native ticker and proxy finalizer")
    WoWTools.settings.Open("ui_addons")
    uiTabs.Lua.scripts.OnClick(uiTabs.Lua)
    local view = WoWTools.luaGC.views[1]
    assert(view.heap:IsVisible() and view.heap:GetText() == "Lua 堆大小  1.00 MiB", "Live heap must bind to the Lua panel")
    gcHeap = 768
    getmetatable(marker).__gc(marker)
    sample()
    assert(view.collection:IsVisible() and view.collection:GetText():find("12:00:00", 1, true)
        and view.collection:GetText():find("256.00 KiB", 1, true), "GC estimate must bind to the Lua panel")
    monitor.scripts.OnEvent(monitor, "PLAYER_LOGOUT")
    C_Timer.NewTicker, newproxy, gcHeap = nativeTicker, nativeNewProxy, 1024
end

local petXP = WoWTools.petXPBar
assert(petXP == WoWTools.modules.pet_xp_bar, "Pet XP module export failed")
assert(WoWTools.settings.pages.pet_xp_bar.frame == petXP.settingsPanel, "Pet XP settings page binding failed")
assert(petXP.sourceVersion == "1.4.0" and petXP.sourceCommit == "76f8e03d3e595039870fd5a28e5bd9233f9f0f32",
    "Pet XP upstream identity mismatch")
assert(petXP.Compat.isForever == (flavor == "forerver"), "Pet XP client identity mismatch")
assert(petXP.Compat.GetLevelCap() == (flavor == "titan" and 80 or 60), "Pet XP level-cap API binding failed")
if TEST_THIRD_PARTY_DISABLED then
    assert(not petXP.ready and not petXP.frame and not petXP.db, "Disabled Pet XP initialized its runtime")
else
    assert(petXP.ready and petXP.db == wowDetectorDB.petXPBar.db, "Pet XP account persistence binding failed")
    WoWTools.settings.Open("pet_xp_bar")
    assert(petXP.optionsPanel and petXP.optionsPanel.name == "宠物经验", "Pet XP options builder contract failed")
    assert(type(petXP.Refresh) == "function" and type(petXP.HandleCommand) == "function", "Pet XP runtime load order failed")
    local expectedFontSize = flavor == "forerver" and 16 or 9
    local font = petXP.frame.bar.percentText.appliedFont
    assert(petXP.db.xpTextFontSize == expectedFontSize, "Pet XP setting stored the wrong font size")
    assert(font and font[1] == petXP.frame.bar.percentText:GetFont()
        and font[2] == expectedFontSize and font[3] == "OUTLINE", "Pet XP must scale the experience text using its font template")
    WoWTools.settings.Open("wowDetector")
end

local vendor = WoWTools.betterVendorUI
assert(vendor and vendor == WoWTools.modules.better_vendor_ui, "Embedded vendor module export failed")
assert(WoWTools.settings.pages.better_vendor_ui.frame == vendor.settingsPanel, "Vendor settings page binding failed")
assert(vendor.sourceVersion == "1.3.5" and vendor.sourceFileID == 10602593, "Vendor upstream identity mismatch")
if TEST_THIRD_PARTY_DISABLED then
    assert(not vendor.ready and not vendor.DB, "Disabled vendor registered its runtime")
else
    assert(vendor.ready and vendor.DB == wowDetectorDB.betterVendorUI.db, "Vendor account persistence binding failed")
    assert(type(vendor.ToggleConfig) == "function" and type(vendor.PassesFilters) == "function", "Vendor source load order failed")
    assert(type(vendor.ThawFilters) == "function" and type(vendor.CanFilterItems) == "function"
        and type(vendor.SearchShown) == "function" and type(vendor.FilterButtonShown) == "function"
        and type(vendor.LeatrixState) == "function", "Vendor filter and integration API bindings failed")
    assert(vendor.Get("knownRecipes") == true, "Known recipe marks lack their default")
    WoWTools.settings.Open("better_vendor_ui")
    assert(vendor.optionsPanel and vendor.optionsPanel:GetParent() == vendor.settingsPanel, "Vendor options were not embedded")
    assert(vendor.optionsPanel.name == "商人增强", "Vendor settings title is not localized")
    WoWTools.settings.Open("wowDetector")
end

local expectedCategories = {
    wowDetector="game_assist", fight_detector="game_assist", pet_tamer="game_assist", auto_shop="game_assist",
    button_style="game_settings", inner_graphic_config="game_settings", ui_addons="game_settings", sound_control="game_settings",
    bigfoot_channel="third_party", ls_toasts="third_party", forever_faces="third_party", better_vendor_ui="third_party", pet_xp_bar="third_party", third_party="third_party",
    raynna_bestiary="third_party", prr="third_party", lueur="third_party",
    pet_skills="information", character_info="information",
    macro_generator="utilities", enemy_handbook="utilities",
}
if flavor == "forerver" then
    expectedCategories.hit_gear = "information"
    expectedCategories.proc_gear = "information"
end
assert(#WoWTools.settings.categories == 5, "Wrong primary settings category count")
local categoryWidth = math.max(1, settingsCanvas:GetWidth() - 16) / #WoWTools.settings.categories
local divider = assert(settingsCanvas.categoryDivider, "Missing primary navigation divider")
assert(divider:GetParent() == settingsCanvas and divider.kind == "Texture" and divider:GetHeight() == 1,
    "Primary divider texture binding failed")
assert(divider.point[1] == "TOPRIGHT" and divider.point[2] == settingsCanvas
    and divider.point[3] == "TOPRIGHT" and divider.point[4] == -8 and divider.point[5] == -49,
    "Primary divider must stretch across the canvas below the tabs")
assert(divider.color[1] == 0.4 and divider.color[2] == 0.4 and divider.color[3] == 0.4 and divider.color[4] == 1,
    "Primary divider color binding failed")
for index, label in ipairs({"游戏辅助", "游戏设置", "三方插件", "信息展示", "便利工具"}) do
    local category = WoWTools.settings.categories[index]
    local tab = WoWTools.settings.categoryTabs[category.key]
    assert(category.label == label and tab.Text:GetText() == label and tab.Text.wordWrap == false,
        "Primary category label binding failed")
    assert(tab.template == "MinimalTabTemplate" and tab.selectionGroup,
        "Primary navigation lacks the native tab/radio interface")
    assert(tab:GetParent() == settingsCanvas and tab.point[1] == "TOPLEFT"
        and tab.point[2] == 8 + (index - 1) * categoryWidth and tab.point[3] == -8,
        "Primary category anchor must use the top horizontal row")
    assert(tab:GetWidth() == categoryWidth and tab:GetHeight() == 37,
        "Primary tabs must divide the canvas width equally")
end
local secondaryRow = 0
for _, group in ipairs(WoWTools.settings.groups) do
    assert(group.category == expectedCategories[group.key], "Settings page has the wrong primary category " .. group.key)
    local tab = WoWTools.settings.tabs[group.key]
    assert(tab.Text:GetText() == group.label and tab.Text.wordWrap == false,
        "Secondary tab label is not a single unwrapped line")
    local activeCategory = group.category == WoWTools.settings.selectedCategory
    assert(tab:IsShown() == activeCategory, "Secondary navigation has the wrong category binding")
    if activeCategory then
        assert(tab.point[1] == "TOPLEFT" and tab.point[2] == 8 and tab.point[3] == -57 - secondaryRow * 45,
            "Secondary tab anchor must use the left column")
        secondaryRow = secondaryRow + 1
    end
end
if flavor == "forerver" then
    assert(WoWTools.settings.tabs.hit_gear:GetParent() == settingsCanvas
        and WoWTools.settings.tabs.hit_gear.Text:GetText() == "命中装备"
        and WoWTools.settings.pages.hit_gear.frame, "Hit gear catalog is missing its settings integration")
    assert(WoWTools.settings.tabs.proc_gear:GetParent() == settingsCanvas
        and WoWTools.settings.tabs.proc_gear.Text:GetText() == "触伤装备"
        and WoWTools.settings.pages.proc_gear.frame, "Proc gear catalog is missing its settings integration")
end
do
    local settings = WoWTools.settings
    local previous = settings.selected
    settings.Select("macro_generator")
    assert(settings.selectedCategory == "utilities" and settings.tabs.macro_generator:GetParent() == settingsCanvas,
        "Macro generator settings category binding failed")
    local page = settings.pages.macro_generator.frame
    local drop, open, weaponGroup, sequenceGroup, extra = page:GetChildren()
    assert(not extra and drop:GetText() == "拖放生成指向宏" and open:GetText() == "打开宏面板",
        "Macro generator must show the drop area and the native macro shortcut directly")
    assert(weaponGroup and weaponGroup.template == "BackdropTemplate" and weaponGroup.point[2] == drop
        and weaponGroup.point[3] == "BOTTOMLEFT" and weaponGroup.point[5] < 0,
        "Weapon macro controls must share a bordered group below the spell drop area")
    local normal, alt, generate, extraControl = weaponGroup:GetChildren()
    assert(normal and alt and generate and not extraControl and generate:GetText() == "生成宏",
        "Weapon macro group must contain two item drops and the generate button")
    local function CheckItemSlot(slot, label)
        assert(slot:GetWidth() == slot:GetHeight(), "Weapon macro item slot must be square")
        local _, icon, prompt, caption = slot:GetRegions()
        assert(caption:GetText() == label and caption.point[2] == slot and caption.point[3] == "BOTTOM"
            and caption.point[5] < 0, "Item slot caption must appear below the icon")
        return icon, prompt
    end
    local normalIcon, normalPrompt = CheckItemSlot(normal, "默认道具")
    local altIcon, altPrompt = CheckItemSlot(alt, "按住 Alt 时的道具")
    assert(sequenceGroup and sequenceGroup.template == "BackdropTemplate" and sequenceGroup.point[2] == weaponGroup
        and sequenceGroup.point[3] == "BOTTOMLEFT" and sequenceGroup.point[5] < 0,
        "Sequence macro controls must share a separate bordered group below the weapon macro")
    local sequence = { sequenceGroup:GetChildren() }
    assert(#sequence == 10, "Expected five spells, three resets, a time input and a generate button")
    for index = 1, 5 do
        local field = sequence[index]
        assert(field.kind == "Button" and field:GetWidth() == field:GetHeight()
            and field:GetScript("OnReceiveDrag") and field:GetScript("OnClick"), "Missing sequence spell drop binding")
    end
    for index, label in ipairs({"切换目标", "脱离战斗", "时间"}) do
        local check = sequence[index + 5]
        assert(check.template == "UICheckButtonTemplate" and check.Text:GetText() == label and not check:GetChecked(),
            "Missing sequence reset checkbox " .. label)
    end
    assert(sequence[8]:GetScript("OnClick") and sequence[9].template == "InputBoxTemplate"
        and sequence[9].numeric and not sequence[9]:IsEnabled()
        and sequence[9].point[2] == sequence[8] and sequence[9].point[3] == "RIGHT",
        "Sequence timeout needs a numeric input next to the time checkbox")
    assert(sequence[10]:GetText() == "生成宏" and sequence[10]:GetScript("OnClick"),
        "Missing sequence macro generator binding")
    local receive = assert(drop:GetScript("OnReceiveDrag"), "Spell drop handler is missing")
    local showMacroFrame, opened = ShowMacroFrame, false
    function ShowMacroFrame() opened = true end
    assert(open:GetScript("OnClick"), "Macro panel shortcut is missing")(open)
    ShowMacroFrame = showMacroFrame
    assert(opened, "Macro panel shortcut must open the native window")

    local accountLimit = 120
    local savedConstants, savedSpellBook = Constants, C_SpellBook
    local savedBank = Enum.SpellBookSpellBank
    local savedAccountLimit, savedCharacterLimit = MAX_ACCOUNT_MACROS, MAX_CHARACTER_MACROS
    local savedBookType = BOOKTYPE_SPELL
    local name, spellID, slot = "真言术：盾", 17, 12
    local expectedBody = "#showtooltip\n/cast [@mouseover,exists][@target,exists][@focus,exists][@player,exists] " .. name
    local cursor, cursorItemID, createdBody = "spell"
    if flavor == "forerver" then
        Constants = { MacroConsts = { MAX_ACCOUNT_MACROS = accountLimit, MAX_CHARACTER_MACROS = 30 } }
        Enum.SpellBookSpellBank = { Player = 0, Pet = 1 }
        C_SpellBook = { GetSpellBookItemName = function(index, bank)
            assert(index == slot and bank == Enum.SpellBookSpellBank.Player, "Forever expects a numeric spell bank")
            return name
        end }
    else
        MAX_ACCOUNT_MACROS, MAX_CHARACTER_MACROS, BOOKTYPE_SPELL = accountLimit, 30, "spell"
        function GetSpellInfo(id)
            assert(id == spellID, "Titan expects a spell ID")
            return name
        end
    end
    function GetCursorInfo()
        if cursor == "spell" then return cursor, slot, "spell", flavor == "titan" and spellID or nil end
        return cursor, cursorItemID
    end
    function GetNumMacros() return 0, createdBody and 1 or 0 end
    function GetMacroInfo(index)
        assert(index == accountLimit + 1, "Macro lookup must use the character macro index")
        return name, 134400, createdBody
    end
    function GetMacroIndexByName(macroName)
        assert(macroName == name, "Unexpected localized character macro name")
        return 0
    end
    function CreateMacro(macroName, icon, body, perCharacter)
        assert(not createdBody, "An identical character macro must be reused")
        assert(macroName == name and icon == 134400 and perCharacter == true, "Invalid native CreateMacro signature")
        assert(body == expectedBody, "Unexpected macro body")
        createdBody = body
        return accountLimit + 1
    end
    function ClearCursor() cursor = nil end
    function PickupMacro(index)
        assert(index == accountLimit + 1 and cursor == nil, "PickupMacro must receive the index on a cleared cursor")
        cursor = "macro"
    end
    receive(drop)
    assert(createdBody and cursor == "macro", "The native macro creation and pickup contract did not complete")
    cursor = "spell"
    receive(drop)
    assert(cursor == "macro", "An identical character macro must also be picked up")

    do
        local getTexture = C_Spell.GetSpellTexture
        function C_Spell.GetSpellTexture(identifier)
            assert(identifier == (flavor == "titan" and spellID or name), "Invalid cursor spell identifier")
            return 135940
        end
        cursor, createdBody = "spell", nil
        sequence[1]:GetScript("OnReceiveDrag")(sequence[1])
        local _, icon = sequence[1]:GetRegions()
        assert(icon:GetTexture() == 135940 and not cursor, "Sequence spell icon must use the client spell API")
        C_Spell.GetSpellTexture = getTexture
        sequence[3].spellName, sequence[5].spellName = "恢复", name
        name = "序列"
        expectedBody = "#showtooltip\n/castsequence 真言术：盾, 恢复, 真言术：盾"
        sequence[10]:GetScript("OnClick")(sequence[10])
        assert(createdBody == expectedBody and cursor == "macro", "Unexpected default cast sequence clause")

        cursor, createdBody = nil, nil
        expectedBody = "#showtooltip\n/castsequence reset=8/target/combat 真言术：盾, 恢复, 真言术：盾"
        for index = 6, 8 do sequence[index]:SetChecked(true) end
        sequence[9]:SetText("8")
        sequence[10]:GetScript("OnClick")(sequence[10])
        assert(createdBody == expectedBody and cursor == "macro", "Invalid native cast sequence macro contract")
    end

    local savedGetItemInfo, savedGetItemIcon = C_Item.GetItemInfo, C_Item.GetItemIconByID
    local names = { [2862] = "劣质磨刀石", [3239] = "劣质平衡石" }
    local icons = { [2862] = 135248, [3239] = 135256 }
    C_Item.GetItemInfo = function(itemID)
        return assert(names[itemID], "Item drop must query the cursor's item ID")
    end
    C_Item.GetItemIconByID = function(itemID) return icons[itemID] end
    createdBody, name = nil, "武器道具"
    expectedBody = "#showtooltip [mod:alt] 劣质平衡石; 劣质磨刀石\n"
        .. "/use [mod:alt] 劣质平衡石; 劣质磨刀石\n/use [btn:1] 16; [btn:2] 17"
    cursor, cursorItemID = "item", 2862
    assert(normal:GetScript("OnReceiveDrag"), "Default item drop handler is missing")(normal)
    assert(cursor == nil and normalIcon:GetTexture() == icons[2862] and not normalPrompt:IsShown(),
        "Default item drop must display the item icon and return the item")
    cursor, cursorItemID = "item", 3239
    assert(alt:GetScript("OnReceiveDrag"), "Alt item drop handler is missing")(alt)
    assert(cursor == nil and altIcon:GetTexture() == icons[3239] and not altPrompt:IsShown(),
        "Alt item drop must display the item icon and return the item")
    assert(generate:GetScript("OnClick"), "Weapon macro generate callback is missing")(generate)
    assert(createdBody == expectedBody and cursor == "macro", "Weapon macro creation and pickup contract failed")
    C_Item.GetItemInfo, C_Item.GetItemIconByID = savedGetItemInfo, savedGetItemIcon

    GetCursorInfo, GetNumMacros, GetMacroInfo, GetMacroIndexByName, CreateMacro, ClearCursor, PickupMacro = nil, nil, nil, nil, nil, nil, nil
    Constants, C_SpellBook, Enum.SpellBookSpellBank = savedConstants, savedSpellBook, savedBank
    MAX_ACCOUNT_MACROS, MAX_CHARACTER_MACROS, BOOKTYPE_SPELL = savedAccountLimit, savedCharacterLimit, savedBookType
    if flavor == "titan" then GetSpellInfo = nil end
    settings.Select(previous)
end
do
    local settings = WoWTools.settings
    assert(settings.tabs.enemy_handbook.Text:GetText() == "仇人手册",
        "Enemy handbook settings category binding failed")
    local collector
    for _, frame in ipairs(frames) do
        local onEvent = frame.scripts.OnEvent
        if onEvent and debug.getinfo(onEvent, "S").source:match("EnemyHandbook%.%w+%.lua$") then collector = frame end
    end
    assert(collector and collector.events.PLAYER_DEAD, "Missing enemy handbook death event")
    assert((collector.events.COMBAT_LOG_EVENT_UNFILTERED == true) == (flavor == "titan"),
        "Enemy handbook used the wrong client combat log interface")
    local records = assert(wowDetectorDB.enemyHandbook, "Missing account SavedVariables binding")
    local keys = {"UnitGUID", "UnitFullName", "UnitFactionGroup", "UnitLevel", "UnitTokenFromGUID", "UnitRace", "UnitClass",
        "UnitIsDead", "UnitIsGhost", "IsInInstance",
        "GetPlayerInfoByGUID", "GetSubZoneText", "GetServerTime", "C_CombatLog", "C_DeathRecap", "bit"}
    local saved = {}
    for _, key in ipairs(keys) do saved[key] = _G[key] end

    local victim, attacker, unseen = "Player-1000-0000000A", "Player-1001-0000000B", "Player-1001-0000000C"
    local flags, stamp, instance = 0x548, 1796545000, "pvp"
    function UnitGUID(unit) return unit == "player" and victim or unit == "nameplate1" and attacker end
    function UnitTokenFromGUID(guid) if guid == attacker then return "nameplate1" end end
    function UnitFullName(unit)
        if unit == "player" then return "角色甲", "测试服务器" end
        assert(unit == "nameplate1")
        return "角色乙", "邻服"
    end
    function UnitFactionGroup(unit) return unit == "player" and "Horde" or "Alliance" end
    function UnitLevel(unit) return unit == "player" and 55 or 60 end
    function UnitRace(unit) assert(unit == "nameplate1"); return "矮人", "Dwarf", 3 end
    function UnitClass(unit) assert(unit == "nameplate1"); return "猎人", "HUNTER", 3 end
    function IsInInstance() return instance ~= "none", instance end
    function GetPlayerInfoByGUID(guid)
        if guid == attacker then return "猎人", "HUNTER", "矮人", "Dwarf", 2, "角色乙", "邻服" end
        assert(guid == unseen)
        return "法师", "MAGE", "侏儒", "Gnome", 3, "角色丙", "邻服"
    end
    function GetSubZoneText() return "码头" end
    function GetServerTime() return stamp end
    bit = {band = function(value, mask) assert(value == flags and mask == 0x440); return 0x440 end}
    local handbook = WoWTools.modules.enemy_handbook
    assert(not handbook.GetDeathContext(), "Battleground is eligible for enemy handbook")
    instance = "none"
    local out = collector.scripts.OnEvent
    local nextEvent, recap
    local oldAfter = C_Timer.After
    C_Timer.After = function(delay, callback)
        assert(type(delay) == "number" and type(callback) == "function")
        callback()
    end
    local function Hit(at, guid, name, overkill)
        return {at, "SPELL_PERIODIC_DAMAGE", false, guid, name, flags, 0, victim, "角色甲", 0, 0,
            123, "测试法术", 32, 345, overkill}
    end
    local function Recap(at)
        return {
            {timestamp = at, event = "SPELL_PERIODIC_DAMAGE", sourceGUID = attacker, sourceName = "角色乙-邻服"},
            {timestamp = at - 1, event = "SWING_DAMAGE", sourceGUID = attacker, sourceName = "角色乙-邻服"},
            {timestamp = at - 3, event = "SPELL_DAMAGE", sourceGUID = unseen, sourceName = "角色丙-邻服"},
            {timestamp = at - 4, event = "SWING_DAMAGE", sourceGUID = "Creature-0-1-2-3-4-FADE"},
        }
    end
    if flavor == "titan" then
        C_CombatLog = {GetCurrentEventInfo = function(...)
            assert(select("#", ...) == 0, "Titan requires a zero-argument combat log getter")
            return unpack(nextEvent)
        end}
        for _, entry in ipairs({ Hit(stamp - 3, unseen, "角色丙-邻服", -1), Hit(stamp - 1, attacker, "角色乙-邻服", -1),
            Hit(stamp, attacker, "角色乙-邻服", 0) }) do
            nextEvent = entry
            out(collector, "COMBAT_LOG_EVENT_UNFILTERED")
        end
    else
        recap = Recap(1943.47)
        C_DeathRecap = {GetRecapEvents = function(...)
            assert(select("#", ...) == 1 and ... == nil, "Forever requires the local player's default death recap")
            return recap
        end}
    end
    out(collector, "PLAYER_DEAD")
    assert(#records == 2, "Each distinct hostile player in the death payload must have one record")
    local record = records[1].sourceGuid == attacker and records[1] or records[2]
    local participant = records[1].sourceGuid == unseen and records[1] or records[2]
    assert(record.victimGuid == victim and record.sourceGuid == attacker and record.victim == "角色甲-测试服务器"
        and record.source == "角色乙-邻服" and record.victimLevel == 55 and record.sourceLevel == 60
        and record.sourceRace == "矮人" and record.sourceClass == "猎人" and record.sourceClassFile == "HUNTER"
        and record.at == stamp and record.location == "测试区域 / 码头" and record.killingBlow == true,
        "Wrong account death record fields")
    assert(participant.sourceGuid == unseen and participant.killingBlow == false and participant.at == stamp
        and participant.victimGuid == victim and participant.sourceRace == "侏儒" and participant.sourceClass == "法师",
        "Combat participant did not bind the native GUID tuple and death context")

    do
        local tip = GameTooltip
        local getUnit, numLines, getLine, lines, primaryInfo = tip.GetUnit, tip.NumLines, tip.GetLeftLine, tip.lines, tip.primaryInfo
        local oldUnitGUID = UnitGUID
        local unitGuid = attacker
        function UnitGUID(unit) if unit == "mouseover" then return unitGuid end; return oldUnitGUID(unit) end
        function tip:GetUnit() return "角色乙", "mouseover" end
        function tip:NumLines() return #self.lines end
        function tip:GetLeftLine(index) return {GetText = function() return self.lines[index] end} end

        local function Rebuild(guid)
            unitGuid = guid
            if flavor == "titan" then
                assert(tip.scripts.OnTooltipSetUnit, "Titan enemy label must use the native unit-tooltip script")(tip)
            else
                local data = { guid = guid }
                tip.primaryInfo = {tooltipData = data}
                assert(enemyUnitTooltipPostCall, "Forever enemy label must bind the unit post-call")(tip, data)
            end
        end

        tip.lines = {"角色乙"}
        Rebuild(attacker)
        Rebuild(attacker)
        assert(#tip.lines == 2 and tip.lines[2] == "仇人手册 · 仇人", "Tracked GUID must add exactly one tooltip line")
        tip.lines = {"角色乙"}
        Rebuild("Player-1002-0000000D")
        assert(#tip.lines == 1, "Same-name players must be matched by GUID")
        Rebuild(attacker)
        assert(#tip.lines == 2, "A native tooltip rebuild must restore the enemy line")

        UnitGUID = oldUnitGUID
        tip.GetUnit, tip.NumLines, tip.GetLeftLine, tip.lines, tip.primaryInfo = getUnit, numLines, getLine, lines, primaryInfo
    end

    local historical = stamp - 60
    function UnitIsDead(unit) assert(unit == "player"); return true end
    function UnitIsGhost(unit) assert(unit == "player"); return false end
    if flavor == "titan" then
        local entries = {
            {historical, "UNIT_DIED", false, false, "", 0, 0, victim, "角色甲", 0, 0},
            Hit(historical, attacker, "角色乙-邻服", 0),
            Hit(historical - 2, unseen, "角色丙-邻服", -1),
        }
        local cursor
        function C_CombatLog.GetEntryCount(ignoreFilter) assert(ignoreFilter == true); return #entries end
        function C_CombatLog.SeekToNewestEntry(ignoreFilter) assert(ignoreFilter == true); cursor = 1; return true end
        function C_CombatLog.SeekToPreviousEntry(ignoreFilter) assert(ignoreFilter == true); cursor = cursor + 1; return cursor <= #entries end
        function C_CombatLog.GetCurrentEntryInfo() return unpack(entries[cursor]) end
    else
        recap = Recap(historical)
    end
    out(collector, "PLAYER_ENTERING_WORLD", false, true)
    assert(#records == 4 and records[3].at == historical and records[4].at == historical
        and records[3].victimGuid == victim and records[4].victimGuid == victim,
        "Retained native death data did not bind to its original death time and account")
    out(collector, "PLAYER_ENTERING_WORLD", false, true)
    assert(#records == 4, "Reloading must not duplicate retained death records")
    local missing = table.remove(records)
    function UnitIsDead() return false end
    out(collector, "PLAYER_ENTERING_WORLD", false, true)
    assert(#records == 4 and records[4].sourceGuid == missing.sourceGuid and records[4].at == historical,
        "A retained death must fill a missing participant using the existing death context")
    if flavor == "forerver" then
        local previousMeter, previousTypes, previousSessionTypes = C_DamageMeter, Enum.DamageMeterType, Enum.DamageMeterSessionType
        local older = historical - 20
        local olderRecap = Recap(older)
        local currentRecap, expiredRecap = Recap(older - 20), Recap(older - 23)
        records[5] = { at = older, sourceGuid = attacker, source = "角色乙-邻服", victimGuid = victim,
            victim = "角色甲-测试服务器", victimLevel = 55, location = "测试区域 / 码头" }
        Enum.DamageMeterType = { Deaths = 9 }
        Enum.DamageMeterSessionType = { Overall = 0, Current = 1, Expired = 2 }
        local function DeathSource(id)
            return { combatSources = {{isLocalPlayer = true, sourceGUID = victim, deathRecapID = id}} }
        end
        C_DamageMeter = {
            GetAvailableCombatSessions = function() return {{sessionID = 32}} end,
            GetCombatSessionFromID = function(id, kind)
                assert(id == 32 and kind == Enum.DamageMeterType.Deaths)
                return DeathSource(17)
            end,
            GetCombatSessionFromType = function(kind, deathType)
                assert(deathType == Enum.DamageMeterType.Deaths)
                if kind == Enum.DamageMeterSessionType.Current then return DeathSource(18) end
                if kind == Enum.DamageMeterSessionType.Expired then return DeathSource(19) end
                assert(kind == Enum.DamageMeterSessionType.Overall)
                return DeathSource(17)
            end,
        }
        C_DeathRecap.GetRecapEvents = function(id)
            if id == nil then return recap end
            if id == 18 then return currentRecap end
            if id == 19 then return expiredRecap end
            assert(id == 17, "Archived session must use the native death recap ID")
            return olderRecap
        end
        out(collector, "PLAYER_ENTERING_WORLD", false, true)
        assert(#records == 6 and records[6].sourceGuid == unseen and records[6].at == older
            and records[6].location == records[5].location, "Archived death recap must enrich the matching world death")
        local recoveries = {}
        for _, candidate in pairs(wowDetectorDB.enemyHandbookReview) do
            recoveries[#recoveries + 1] = candidate
            local death = candidate.death
            assert(death.victimGuid == victim and not death.location and #candidate.actors == 2)
            handbook.RecordDeath(death, candidate.actors, true)
        end
        assert(#recoveries == 2 and #records == 10, "Closely spaced deaths from different sessions must remain distinct")
        wipe(wowDetectorDB.enemyHandbookReview)
        C_DamageMeter, Enum.DamageMeterType, Enum.DamageMeterSessionType = previousMeter, previousTypes, previousSessionTypes
    end
    wipe(records)
    C_Timer.After = oldAfter
    for _, key in ipairs(keys) do _G[key] = saved[key] end
end
do
    local settings = WoWTools.settings
    local previous = settings.selected
    assert(settings.tabs.pet_skills.Text:GetText() == "宠物技能", "Pet skills secondary tab is not labeled")
    local panel = settings.pages.pet_skills.frame
    local function FindLabel(text, sameRow)
        for _, region in ipairs(widgets) do
            local parent = region:GetParent()
            if parent and (parent == panel or parent:GetParent() == panel) and region.kind == "FontString"
                and region:IsVisible() and region:GetText() == text
                and (not sameRow or region.point[3] == sameRow.point[3] and region.point[5] == sameRow.point[5]) then
                return region
            end
        end
    end
    if flavor == "titan" then
        settings.Open("pet_skills")
        assert(FindLabel("时光服没有可通过抓宠领悟的猎人宠物技能。") and not panel.scripts.OnEvent,
            "Titan pet skills must not use the Forever Beast Training interface")
    else
        local learnedStatus = "有 |A:common-icon-checkmark:14:14:0:-1|a"
        local unlearnedStatus = "无 |A:common-icon-redx:14:14:0:-1|a"
        local function FindStatus(skillName, status)
            local name = FindLabel(skillName)
            return name and FindLabel(status, name)
        end
        settings.Open("pet_skills")
        assert(FindLabel("请使用猎人角色查看。") and not FindLabel("公共技能") and not FindLabel("家族技能"),
            "The pet skill sections are visible on a non-hunter")
        local savedUnitClass, savedSpellName, savedSpellBook = UnitClass, C_Spell.GetSpellName, C_SpellBook
        local savedCharacterSettings = wowToolsCharacterSettings
        wowToolsCharacterSettings = {knownPetSkills = {[3666] = true}}
        function UnitClass(unit)
            assert(unit == "player", "Pet skills must query the hunter")
            return "猎人", "HUNTER", 3
        end
        function C_Spell.GetSpellName(spellID)
            if spellID == 17261 then return "本地化撕咬" end
        end
        Enum.SpellBookSpellBank = {Player = 0, Pet = 1}
        C_SpellBook = {IsSpellKnown = function(spellID, bank)
            assert(type(spellID) == "number" and bank == Enum.SpellBookSpellBank.Player,
                "Pet skills must check the hunter's teaching spell in the player bank")
            return spellID == 24599 or spellID == 17267 or spellID == 17261
        end}
        panel.scripts.OnEvent(panel, "PLAYER_LOGIN")
        settings.Open("pet_skills")
        assert(FindLabel("公共技能") and FindLabel("家族技能") and FindLabel("闪电吐息", assert(FindLabel("风蛇"))),
            "Pet skills must display the two sections and exclusive family labels")
        assert(FindStatus("本地化撕咬", unlearnedStatus) and FindStatus("爪击", learnedStatus)
            and FindStatus("狂怒之嚎", learnedStatus),
            "Pet skill rows must append the correct icon for the highest teaching rank")
        assert(not FindLabel("低吼") and not FindLabel("畏缩"), "NPC trainer spells must stay out of the list")
        do
            local wolf, carrionBird = assert(FindLabel("狼")), assert(FindLabel("食腐鸟"))
            local howl = assert(FindLabel("狂怒之嚎", wolf))
            local screech = assert(FindLabel("挫志尖啸", carrionBird))
            local status, separator = assert(FindLabel(learnedStatus, wolf)), assert(FindLabel("-", wolf))
            assert(wolf.justifyH == "CENTER" and carrionBird.justifyH == "CENTER"
                and wolf:GetWidth() == carrionBird:GetWidth() and wolf.point[4] == carrionBird.point[4]
                and howl.point[4] == screech.point[4] and separator.point[4] == wolf.point[4] + wolf:GetWidth()
                and howl.justifyH == "CENTER" and status.justifyH == "CENTER",
                "Short and long family names must share centered, fixed columns and aligned separators")
        end

        local savedTrainer, savedTooltip = C_Trainer, C_TooltipInfo
        local savedCount, savedServiceInfo = GetNumTrainerServices, GetTrainerServiceInfo
        local trainerType = 0
        Enum.TrainerType = {Pet = 3}
        C_Trainer = {GetTrainerType = function() return trainerType end}
        function GetNumTrainerServices() return 2 end
        function GetTrainerServiceInfo(index)
            if index == 1 then return "本地化撕咬", "used", nil, 48, "等级 7" end
            return "突进", "unavailable", nil, 50, nil
        end
        C_TooltipInfo = {GetTrainerService = function(index)
            if index == 1 then return {id = 17267} end
        end}
        panel.scripts.OnEvent(panel, "TRAINER_SHOW")
        assert(FindStatus("突进", unlearnedStatus), "NPC trainer windows must not mark a spell learned")
        trainerType = Enum.TrainerType.Pet
        panel.scripts.OnEvent(panel, "TRAINER_UPDATE")
        assert(FindStatus("突进", learnedStatus) and FindStatus("本地化撕咬", unlearnedStatus),
            "Beast Training must distinguish exact ranks even when a row omits the rank text")
        panel.scripts.OnEvent(panel, "LEARNED_SPELL_IN_SKILL_LINE", 17268)
        assert(FindStatus("本地化撕咬", learnedStatus) and wowToolsCharacterSettings.knownPetSkills[17268],
            "Learned teaching spell event must bind to the character record")
        local savedLearnText = ERR_LEARN_ABILITY_S
        ERR_LEARN_ABILITY_S = "你学会了%s。"
        panel.scripts.OnEvent(panel, "CHAT_MSG_SYSTEM", "你学会了|Hspell:1264482|h[音爆]|h。")
        assert(FindLabel("音爆", assert(FindLabel("蝙蝠"))) and FindStatus("音爆", learnedStatus)
            and wowToolsCharacterSettings.knownPetSkills[1264488],
            "The client learning message must bind the exact pet spell to its teaching ID")
        ERR_LEARN_ABILITY_S = savedLearnText
        UnitClass, C_Spell.GetSpellName, C_SpellBook = savedUnitClass, savedSpellName, savedSpellBook
        wowToolsCharacterSettings = savedCharacterSettings
        C_Trainer, C_TooltipInfo = savedTrainer, savedTooltip
        GetNumTrainerServices, GetTrainerServiceInfo = savedCount, savedServiceInfo
    end
    settings.Open(previous)
end
local loginPoint = assert(names.wowToolsLoginPoint, "Missing shared in-world mode marker")
assert(WoWTools.loginPoint == loginPoint and loginPoint:GetParent() == UIParent and #loginPoint.textures == 1
    and type(SlashCmdList.WOWTOOLSREST) == "function" and SLASH_WOWTOOLSREST1 == "/wowrest",
    "Shared mode marker or rest entry point contract failed")
local autoShop = assert(WoWTools.modules.auto_shop, "Missing automatic shopping module")
assert(type(autoShop.BuildSettings) == "function" and type(SlashCmdList.WOWTOOLSAUTOSHOP) == "function"
    and SLASH_WOWTOOLSAUTOSHOP1 == "/autoshop" and not autoShop.IsEnabled(),
    "Automatic shopping settings, slash command or initial state contract failed")
local shopPanel = assert(WoWTools.settings.pages.auto_shop.frame, "Missing shopping settings panel")
local shopExitCheck, shopList, shopAdd, shopNameEvents
local shopInputs = {}
for _, child in ipairs(frames) do
    if child:GetParent() == shopPanel then
        if child.kind == "CheckButton" and child.template == "UICheckButtonTemplate" then
            shopExitCheck = child
        elseif child.template == "BackdropTemplate" then
            shopList = child
        elseif child.kind == "EditBox" then
            shopInputs[#shopInputs + 1] = child
        elseif child.kind == "Button" and child:GetText() == "添加" then
            shopAdd = child
        elseif child.events.GET_ITEM_INFO_RECEIVED and child.events.ITEM_DATA_LOAD_RESULT then
            shopNameEvents = child
        end
    end
end
assert(#shopInputs == 2 and shopInputs[1].numeric and shopInputs[2].numeric
    and shopInputs[1].template == "InputBoxTemplate" and shopInputs[2].template == "InputBoxTemplate"
    and shopAdd and type(shopAdd.scripts.OnClick) == "function", "Shopping item entry controls are missing")
assert(shopNameEvents and type(shopNameEvents.scripts.OnEvent) == "function", "Shopping item-name events are unbound")
local shopScroll, shopContent, shopRow, shopQuantity
for _, child in ipairs(frames) do
    if child:GetParent() == shopList and child.template == "UIPanelScrollFrameTemplate" then
        shopScroll = child
    elseif shopScroll and child:GetParent() == shopScroll and child.kind == "Frame" then
        shopContent = child
    elseif shopContent and child:GetParent() == shopContent and child.kind == "Frame" then
        shopRow = child
    elseif shopRow and child:GetParent() == shopRow and child.kind == "EditBox" then
        shopQuantity = child
    end
end
assert(shopList and shopScroll and shopContent and shopRow, "Missing shopping list frame hierarchy")
assert(shopQuantity and shopQuantity.template == "InputBoxTemplate" and shopQuantity.numeric
    and shopQuantity:GetText() == "1", "Shopping quantity did not bind loaded SavedVariables to an editable row")
for _, target in ipairs({shopList, shopScroll, shopContent, shopRow, shopQuantity}) do
    assert(type(target.scripts.OnReceiveDrag) == "function" and type(target.scripts.OnMouseUp) == "function",
        "Shopping list drag/drop interface is unbound")
end
local shopHeaders, shopLabels = {}, {}
for _, widget in ipairs(widgets) do
    if widget.kind == "FontString" then
        if widget:GetParent() == shopList then shopHeaders[widget:GetText()] = true end
        if widget:GetParent() == shopRow then shopLabels[widget:GetText()] = true end
    end
end
assert(shopHeaders["物品名称"] and shopHeaders.ID and shopHeaders["数量"], "Shopping list column headers are missing")
assert(shopLabels["物品159"] and shopLabels["159"], "Loaded shopping row is missing its resolved name or item ID")
assert(shopExitCheck and shopExitCheck.Text:GetText() == "买到后下线并关闭游戏（仅限 wowAuto 单商品任务）"
    and shopExitCheck:GetChecked() and shopExitCheck:IsEnabled(), "Automatic shopping exit checkbox binding failed")
assert(WoWTools.settings.tabs.third_party.Text:GetText() == "插件列表", "Plugin list label binding failed")
local firstThirdPartyGroup
for _, group in ipairs(WoWTools.settings.groups) do
    if group.category == "third_party" then
        firstThirdPartyGroup = group
        break
    end
end
assert(firstThirdPartyGroup.key == "third_party", "Plugin list must be the top third-party tab")
do
    local settings = WoWTools.settings
    local previous = settings.selected
    local names = {
        bigfoot_channel = "大脚聊天",
        ls_toasts = "ls_Toasts",
        forever_faces = "Forever 3D Portraits",
        better_vendor_ui = "Better Vendor UI",
        pet_xp_bar = "PetXPBarPlus",
    }
    if flavor == "forerver" then
        names.raynna_bestiary = "Raynna's Bestiary"
        names.prr = "PRR"
        names.lueur = "Lueur"
    end
    settings.Select("third_party")
    for key, name in pairs(names) do
        local tab = settings.tabs[key]
        assert(tab:IsShown() and tab.Text:GetText() == name and tab.Text.wordWrap == false,
            "Third-party tab must use the complete plugin name: " .. key)
        assert(tab:GetWidth() >= tab.Text:GetStringWidth(), "Third-party tab does not fit the plugin name: " .. key)
    end
    settings.Select(previous)
end
assert(WoWTools.settings.pages.third_party and WoWTools.modules.third_party.BuildSettings,
    "Missing third-party settings interface")
assert(#WoWTools.thirdParty.entries == (flavor == "forerver" and 8 or 5), "Wrong client plugin list")
assert(not WoWTools.thirdPartyCatalog.character_info, "Character data is still in the third-party catalog")
for _, row in ipairs(WoWTools.thirdParty.panel.rows) do
    local entry = row.entry
    local metadata = assert(WoWTools.thirdPartyCatalog[entry.key], "Missing plugin catalog entry")
    assert(entry.version == metadata.version and entry.updatedAt == metadata.updatedAt,
        "Plugin row metadata binding failed")
    assert(row.label:GetText() == entry.label .. "  " .. metadata.version .. "  " .. metadata.updatedAt,
        "Plugin name must be followed by its version and update date")
end
do
    function CreateScrollBoxListLinearView()
        return {
            SetElementExtent=function(_, height) assert(height > 0) end,
            SetElementInitializer=function(view, kind, initializer)
                assert(kind == "Button" and type(initializer) == "function")
                view.initialize = initializer
            end,
        }
    end
    function CreateDataProvider()
        return {Insert=function(self, entry) self[#self + 1] = entry end}
    end
    ScrollBoxConstants = {RetainScrollPosition={}}
    ScrollUtil = ScrollUtil or {}
    function ScrollUtil.InitScrollBoxListWithScrollBar(scroll, bar, view)
        assert(scroll.template == "WowScrollBoxList" and bar.template == "MinimalScrollBar" and view.SetElementInitializer)
        function scroll:SetDataProvider(provider, retain)
            assert(provider.Insert and retain == ScrollBoxConstants.RetainScrollPosition)
            self.contractEntries = provider
            if provider[1] then
                local row = self.contractRow or CreateFrame("Button", nil, self)
                self.contractRow = row
                view.initialize(row, provider[1])
            end
        end
        function scroll:ScrollToBegin() end
    end
    do
        local settings = WoWTools.settings
        local previous = settings.selected
        local records = wowDetectorDB.enemyHandbook
        records[1] = { at = 1780435200, source = "角色甲-邻服", sourceLevel = 60, victim = "角色乙-测试服务器",
            victimLevel = 55, location = "码头" }
        settings.Open("enemy_handbook")
        local viewport = settings.pages.enemy_handbook.frame
        local list
        for _, frame in ipairs(frames) do
            if frame.contractEntries and frame:GetParent():GetParent():GetParent() == viewport then list = frame end
        end
        assert(settings.selectedCategory == "utilities" and list and #list.contractEntries == 1,
            "Enemy handbook must bind the saved account records to the shared table")
        local cells = list.contractRow.cells
        assert(#cells == 8 and cells[2]:GetText() == records[1].source and cells[3]:GetText() == "60"
            and cells[4]:GetText() == "未知" and cells[5]:GetText() == "未知"
            and cells[6]:GetText() == records[1].victim and cells[7]:GetText() == "55",
            "Enemy handbook must show separate name and level columns and accept records without race or class")
        records[1] = nil
        settings.Select(previous)
    end
    if flavor == "forerver" then
        local settings = WoWTools.settings
        local previous = settings.selected
        for _, key in ipairs({"hit_gear", "proc_gear"}) do
            settings.Open(key)
            local page = settings.pages[key].frame
            local catalog = WoWTools.modules[key].catalog
            local listing
            for _, candidate in ipairs(frames) do
                if candidate.contractEntries and candidate:GetParent():GetParent() == page then
                    listing = candidate
                    break
                end
            end
            assert(listing and #listing.contractEntries == #catalog and listing.contractRow.cells[8],
                key .. " must bind the catalog to its native scroll list and eight columns")
            if key == "proc_gear" then
                local byID = {}
                for _, entry in ipairs(listing.contractEntries) do
                    assert(not byID[entry.id] and entry.trigger and entry.effectDetail ~= "" and entry.source ~= "",
                        "Proc gear rows must include a unique item ID, trigger, effect and source")
                    byID[entry.id] = entry
                end
                assert(byID[1168].trigger == "受击反伤" and byID[17182].effect == "命中触发\n受击反伤",
                    "Proc gear settings must bind all trigger categories for an item")
            end
        end
        settings.Select(previous)
    end
    function GetServerTime() return 12345678 end
    function GetMoneyString(value) assert(type(value) == "number"); return tostring(value) end
    function SearchBoxTemplate_OnTextChanged() end
    local originalItemInfo, originalTooltipInfo = C_Item.GetItemInfo, C_TooltipInfo
    local originalClass, originalLevel, originalClassesAllowed = UnitClass, UnitLevel, ITEM_CLASSES_ALLOWED
    local originalClassIcons = CLASS_ICON_TCOORDS
    CLASS_ICON_TCOORDS = setmetatable({ROGUE={0, 0.25, 0, 0.25}}, {__index=originalClassIcons or {}})
    local originalTextureAPI = C_Texture
    local rogueAtlas = "talent-background-rogue"
    local rogueAtlases = {
        [rogueAtlas] = {},
        ["talents-background-rogue-assassination"] = {},
        ["talents-background-rogue-outlaw"] = {},
        ["talents-background-rogue-subtlety"] = {},
    }
    if flavor == "forerver" then
        C_Texture = {GetAtlasInfo=function(atlas) return rogueAtlases[atlas] end}
    end
    function UnitClass(unit) assert(unit == "player"); return "德鲁伊", "DRUID", 11 end
    function UnitLevel(unit) if unit == "player" then return 8 end; return originalLevel(unit) end
    ITEM_CLASSES_ALLOWED = "职业：%s"
    local sampleGear = {
        [14365]={name="秘术师斗篷", level=10, class=4, subclass=1, slot="INVTYPE_CLOAK"},
        [2310]={name="雕花皮质披风", level=8, class=4, subclass=1, slot="INVTYPE_CLOAK"},
        [123]={name="高等级皮甲", level=50, class=4, subclass=2, slot="INVTYPE_CHEST"},
        [127]={name="单手剑", level=10, class=2, subclass=7, slot="INVTYPE_WEAPON"},
        [124]={name="其他职业", level=10, class=4, subclass=1, slot="INVTYPE_CLOAK"},
        [125]={name="板甲", level=70, class=4, subclass=4, slot="INVTYPE_CHEST"},
        [126]={name="材料", level=1, class=7, subclass=0},
        [128]={name="高等级法杖", level=50, class=2, subclass=10, slot="INVTYPE_2HWEAPON"},
    }
    C_Item.IsUsableItem = function() return false end
    C_Item.GetItemInfo = function(query)
        local id = tonumber(query) or tonumber(query:match("item:(%d+)"))
        local gear = sampleGear[id]
        if not gear then return originalItemInfo(query) end
        return gear.name, "item:" .. id, 1, 60, gear.level, "种类", "型号", 1,
            gear.slot, 134400, 0, gear.class, gear.subclass
    end
    Enum.TooltipDataLineType = Enum.TooltipDataLineType or {}
    Enum.TooltipDataLineType.UsageRequirement = 43
    Enum.TooltipDataLineType.EquipSlot = 21
    C_TooltipInfo = {
        GetHyperlink=function(link)
            if link == "item:124" then return {lines={{type=43, leftText="职业：法师、牧师"}}} end
            if link == "item:128" then return {lines={{type=43, leftText="需要等级 50", leftColor={r=1,g=0.1,b=0.1}}}} end
            if link == "item:123" then return {lines={{type=21, leftText="胸部"}}} end
        end,
        GetItemByID=function(id)
            if id == 14365 then return {lines={{type=21, leftText="背部"}}} end
        end,
    }
    local characterDB = characterInfo.Database()
    characterDB.characters["fixture@realm"] = {
        name="角色", realm="realm", level=8, classFile="ROGUE", money=1000, played={3600},
        xp=4321, xpMaximum=10000, restedXP=450, boostedRestSeconds=725,
        offlineRest={amount=450, maximum=10000, resting=true, at=12345678-8*3600},
        professions="165|制皮|300|300;182|草药学|275|300",
        secondarySkills="129|急救|150|225;185|烹饪|125|150;356|钓鱼|175|225",
        cooldowns={[19566]={name="筛盐", profession="制皮", expires=12345978}},
        inventory={["背包"]={at=12345678, items={{id=14365, count=1},{id=2310, count=1},{id=123, count=1},
            {id=124, count=1},{id=125, count=1},{id=126, count=1},{id=127, count=1},{id=128, count=1}}},
            ["装备"]={at=12345678, items={{id=123, count=1, slot=1},
                {id=2310, count=1, slot=10}, {id=127, count=1, slot=16}}}},
        sentMail={{at=12345678, recipient="邮箱角色", subject="主题", items={{id=123, count=1}}}},
        trades={{at=12345678, partner="交易角色", incoming={{id=123, count=1}}, outgoing={}}},
        talents={{name="制式天赋", spent=1, background="RogueAssassination",
            entries={{name="天赋", tier=1, column=1, rank=1, maximum=1},
                {name="进阶天赋", tier=2, column=1, rank=0, maximum=1, prerequisites={{tier=1, column=1}}}}}},
        instances={{name="副本", expires=12345978, progress=1, bosses=2, size=10}},
    }
    if flavor == "forerver" then
        characterDB.characters["fixture@realm"].talentLoadouts = {{
            name="当前", active=true,
            trees={{id=1,name="奇袭",order=0},{id=2,name="战斗",order=1},{id=3,name="敏锐",order=2}},
            nodes={{id=11, name="天赋一", group=1, x=20, y=20, rank=0, edges={{target=14, active=false}}},
                   {id=12, name="天赋二", group=2, x=30, y=20, rank=1},
                   {id=13, name="天赋三", group=3, x=40, y=20, rank=0},
                   {id=14, name="进阶天赋", group=1, x=20, y=30, rank=0}},
        }}
    end
    characterDB.auctionPrices[123] = {{at=12345678, price=420}}
    local settings = WoWTools.settings
    local previous = settings.selected
    settings.Open("pet_skills")
    local tab = settings.tabs.character_info
    assert(tab:IsVisible() and tab.Text:GetText() == "角色数据"
        and tab.point[3] == settings.tabs.pet_skills.point[3] - 45, "Missing character data tab beside pet skills")
    tab:GetScript("OnClick")(tab)
    local viewport = settings.pages.character_info.frame
    assert(settings.IsGroupShown("character_info") and viewport:IsVisible()
        and not settings.pages.pet_skills:IsVisible(), "Character data was not shown within information display")
    local embedded
    for _, object in ipairs(widgets) do
        if object.kind == "FontString" and object:GetText() == "角色数据" and object:IsVisible() then
            local frame = object:GetParent()
            if frame and frame:GetParent() and frame:GetParent():GetParent() == viewport then
                embedded = frame
                break
            end
        end
    end
    assert(embedded and embedded:GetWidth() == 1200 and embedded:GetHeight() == 540
        and settings.window:GetWidth() == 1446, "Character data layout is missing its expanded settings canvas")
    local function VisibleText(text)
        for _, object in ipairs(widgets) do
            if object.kind == "FontString" and object:IsVisible() and object:GetText() == text then return object end
        end
    end
    local function AssertTwoLines(firstText, secondText)
        local first, second = VisibleText(firstText), VisibleText(secondText)
        assert(first and second and second.point[2] == first and second.point[4] == 0 and second.point[5] < 0,
            "Missing aligned lines for " .. firstText .. " and " .. secondText)
    end
    AssertTwoLines("制皮 300/300", "草药学 275/300")
    AssertTwoLines("4321", "43.2%")
    AssertTwoLines("950", "9.5%")
    if flavor == "forerver" then
        AssertTwoLines("12分 5秒", "下线时")
        assert(VisibleText("强化休息"), "The Forever overview is missing the Boosted Rest column")
    else
        assert(not VisibleText("强化休息"), "Boosted Rest is specific to Forever")
    end
    local badge = assert(VisibleText("角色 realm")):GetParent()
    assert(badge.faction:IsShown() and badge.race:IsShown() and badge.class:IsShown()
        and tostring(badge.level:GetText()) == "8" and not VisibleText("等级"),
        "Overview must use the character list style and omit its separate level column")
    for _, object in ipairs(widgets) do
        assert(not (object.kind == "Button" and object:IsVisible() and object.point and object.point[1] == "TOPRIGHT"
            and object:GetText() == (TRADE_SKILLS or "专业")), "The profession navigation tab must be removed")
    end
    assert(not names.WoWToolsCharacterDataWindow, "Character data opened a separate window")
    settings.Open("pet_skills")
    SlashCmdList.WOWTOOLSCHARACTERDATA()
    assert(settings.IsGroupShown("character_info") and embedded:IsVisible(), "Character data shortcut did not select the embedded tab")
    local function SectionButton(label)
        for _, object in ipairs(widgets) do
            if object.kind == "Button" and object.label and object.GetText and object:GetText() == label
                and object:IsVisible() and object:GetScript("OnClick") then return object end
        end
        error("Missing character-data interface for " .. label)
    end
    for _, label in ipairs({"副本", "货币", "物品", "银行", "装备", "天赋", "邮件",
        "交易", "拍卖", "时光徽章", "游戏\n时间", "管理\n角色"}) do
        local button = SectionButton(label)
        button:GetScript("OnClick")(button)
        if label == "物品" then
            local wearButton = SectionButton("我能用的")
            assert(wearButton.selected == false and not wearButton.menuLabel, "Expected an unselected usability button")
            wearButton:GetScript("OnClick")(wearButton)
            assert(wearButton.selected == true and VisibleText("秘术师斗篷") and not VisibleText("其他职业"),
                "Item filter did not highlight or use the current player's eligibility")
            local itemList
            for _, child in ipairs(frames) do
                if child:IsVisible() and child.contractEntries and child.contractEntries[1]
                    and child.contractEntries[1].metadata then itemList = child; break end
            end
            local results = itemList and itemList.contractEntries
            assert(results and #results == 4 and results[1].id == 14365 and results[2].id == 2310
                and results[3].id == 123 and results[4].id == 128,
                "Item filtering should depend on class rather than level or the action-bar usability flag")
            wearButton:GetScript("OnClick")(wearButton)
            assert(wearButton.selected == false and #itemList.contractEntries == 8,
                "Turning off the usability filter must clear selection and restore items")
        elseif label == "装备" then
            local itemButtons = {}
            for _, object in ipairs(widgets) do
                if object.kind == "Button" and object:IsVisible() and object.item and object.item.id then
                    itemButtons[object.item.id] = object
                end
            end
            local left = assert(itemButtons[123]).point
            local right = assert(itemButtons[2310]).point
            local weapon = assert(itemButtons[127]).point
            assert(left[2] == 22 and left[3] == -60 and right[2] == 307 and right[3] == -60
                and weapon[1] == "TOPLEFT" and weapon[3] == "BOTTOMLEFT" and weapon[4] == 122 and weapon[5] == 95,
                "Equipment buttons must use the paper doll's left, right and weapon slot coordinates")
            local head, hands = assert(VisibleText("item:123")), assert(VisibleText("item:2310"))
            assert(head.point[1] == "RIGHT" and hands.point[1] == "RIGHT"
                and head:GetParent():GetParent() == hands:GetParent():GetParent(),
                "Equipment names must share a right bound in the details panel")
            local level, slot
            for _, object in ipairs(widgets) do
                if object.kind == "FontString" and object:GetParent() == head:GetParent() then
                    if object.justifyH == "RIGHT" then level = object end
                    if object:GetText() == (HEADSLOT or "HeadSlot") then slot = object end
                end
            end
            assert(level and level:GetText():match("^%d+$") and slot,
                "Each equipment row must have separate labels for its slot, level and item")
        elseif label == "天赋" then
            local displayed, connection = {}, nil
            for _, object in ipairs(widgets) do
                if object:IsVisible() then
                    if object.kind == "Texture" then displayed[object.atlas or object:GetTexture() or false] = true end
                    if object.kind == "Line" then connection = object end
                end
            end
            assert(connection and connection.drawLayer == "ARTWORK" and connection.subLevel == -1
                and connection.thickness == 2 and connection.startY > connection.endY,
                "Talent line must use the native constructor and connect the two talent rows")
            if flavor == "forerver" then
                assert(VisibleText("奇袭 (0)") and VisibleText("战斗 (0)") and VisibleText("敏锐 (0)"),
                    "Talent tree headings must render for snapshots containing connections")
                assert(displayed[rogueAtlas], "Forever must use its native panoramic rogue talent background")
                for atlas in pairs(rogueAtlases) do
                    if atlas ~= rogueAtlas then
                        assert(not displayed[atlas], "Mainline talent art must stay hidden on Forever: " .. atlas)
                    end
                end
            else
                assert(displayed["Interface/TalentFrame/RogueAssassination-TopLeft"]
                    and displayed["Interface/TalentFrame/RogueAssassination-BottomRight"],
                    "Classic talents must use the background returned by the native specialization API")
            end
        end
    end
    C_Item.GetItemInfo, C_Item.IsUsableItem, C_TooltipInfo = originalItemInfo, nil, originalTooltipInfo
    UnitClass, UnitLevel, ITEM_CLASSES_ALLOWED = originalClass, originalLevel, originalClassesAllowed
    CLASS_ICON_TCOORDS = originalClassIcons
    C_Texture = originalTextureAPI
    settings.Open(previous)
    assert(not embedded:IsVisible(), "Character data remained visible after selecting another settings tab")
    characterDB.characters["fixture@realm"], characterDB.auctionPrices[123] = nil, nil
end
PIGA, PIG = nil, nil
C_AddOns = originalAddonAPI
if TEST_THIRD_PARTY_DISABLED then
    assert(not WoWTools.lsToasts.C.db, "Disabled toast addon initialized its database")
    assert(not WoWTools.bigfootChannel.addon.db, "Disabled chat addon initialized its database")
else
    assert(WoWTools.lsToasts.C.db and WoWTools.bigfootChannel.addon.db, "Enabled addons failed to initialize")
    assert(type(WoWTools.bigfootChannel.addon.ApplyWorldChannelMute) == "function"
        and type(WoWTools.bigfootChannel.addon.IsReportRestricted) == "function"
        and type(WoWTools.bigfootChannel.addon.AppendStatReport) == "function"
        and type(WoWTools.bigfootChannel.ResumeWorldChannel) == "function",
        "BigFoot channel subscription and restriction interfaces must load together")
    if flavor == "forerver" then
        local isWorld = WoWTools.bigfootChannel.IsWorldChannel
        assert(isWorld("大脚世界频道") and isWorld("大脚世界频道10") and isWorld("大脚世界频道 10")
            and isWorld("大腳世界頻道 10") and isWorld(nil, "5. 大脚世界频道 10"),
            "Forever CHAT_MSG_CHANNEL base and numbered display names must identify world channels")
        assert(not isWorld(secret, secret) and not isWorld("大脚世界频道交易")
            and not isWorld("其他大脚世界频道", "5. 其他大脚世界频道 10"),
            "Unreadable or unrelated channel names must not match")
    end
end
do
    assert(WoWTools.foreverFaces ~= WoWTools.lsToasts, "Portrait and toast namespaces overlap")
    assert(WoWTools.settings.pages.forever_faces and WoWTools.modules.forever_faces == WoWTools.foreverFaces,
        "Missing unified portrait settings page or module")
    assert(WoWTools.settings.pages.forever_faces.frame == WoWTools.foreverFaces.settingsPanel,
        "Portrait settings page did not use the embedded settings interface")
    assert(WoWTools.foreverFaces.ToggleWindow == WoWTools.foreverFaces.Toggle,
        "Portrait legacy settings entry did not use the unified interface")
    assert(WoWTools.foreverFaces.DB() == wowDetectorDB.foreverFaces.db, "Portrait persistence binding failed")
    if not TEST_THIRD_PARTY_DISABLED then
        if WoWTools.foreverFaces.InitLevelCircle then WoWTools.foreverFaces.InitLevelCircle() end
        local recheckPortraits, newTicker = nil, C_Timer.NewTicker
        C_Timer.NewTicker = function(delay, callback)
            recheckPortraits = callback
            return newTicker(delay, callback)
        end
        WoWTools.foreverFaces.InitPortraits()
        C_Timer.NewTicker = newTicker
        WoWTools.foreverFaces.InitUI()
        assert((type(WoWTools.foreverFaces.UpdateMinimapButton) == "function") == (flavor == "titan"),
            "Embedded portrait module minimap interface does not match the client")
        local portraitPanel = WoWTools.foreverFaces.settingsPanel
        local isVisible = portraitPanel.IsVisible
        portraitPanel.IsVisible = function() return true end
        WoWTools.foreverFaces.RefreshSettings()
        portraitPanel.IsVisible = isVisible
        assert(ForeverFacesWindow:GetParent() == portraitPanel.content,
            "Portrait controls did not initialize in the unified settings card")
        assert(portraitPanel.submenus.general and portraitPanel.submenus.style,
            "Portrait settings lack the general/style submenus")
        assert(portraitPanel.scroll.scrollRectUpdated, "Portrait scroll-child geometry was not refreshed")
        local style = WoWTools.foreverFaces.style
        assert(style.Config() == wowDetectorDB.foreverFaces.db.style,
            "Portrait style defaults or persistence binding failed")
        local stylePanel = WoWTools.foreverFaces.BuildStyleSettings(portraitPanel.content)
        stylePanel:Refresh()
        for _, option in ipairs(style.options) do
            local control = assert(stylePanel.controls[option.key], "Missing portrait style control " .. option.key)
            assert(option.help and control:GetScript("OnEnter") and control:GetScript("OnLeave"),
                "Missing portrait tooltip binding on control " .. option.key)
            if option.minimum then
                assert(control:GetScript("OnTextChanged") and control:GetScript("OnEditFocusGained")
                    and control:GetScript("OnEditFocusLost") and control:GetScript("OnEscapePressed"),
                    "Portrait numeric control lacks editing/save bindings " .. option.key)
                assert(control.apply:GetScript("OnClick") and control.apply:GetScript("OnEnter"),
                    "Portrait apply button lacks save/tooltip bindings " .. option.key)
            end
        end
        local modelContract = {
            SetUnit = function(_, unit, blend, ...)
                assert(type(unit) == "string" and type(blend) == "boolean" and select("#", ...) == 0,
                    "Portrait SetUnit must use the common two-argument client signature")
                return true
            end,
            SetDisplayInfo = function(_, id)
                assert(type(id) == "number" and id > 0, "Portrait DisplayID binding failed")
            end,
            SetModel = function(_, id, noMip)
                assert(type(id) == "number" and id > 0 and type(noMip) == "boolean",
                    "Portrait model FileID/noMip binding failed")
            end,
            SetPaused = function(_, paused) assert(type(paused) == "boolean", "Portrait pause binding failed") end,
            SetAnimation = function(_, animation) assert(animation == 0, "Portrait idle animation binding failed") end,
        }
        local savedStyle = wowDetectorDB.foreverFaces.db.style
        wowDetectorDB.foreverFaces.db.style = {pixelEnabled=true, resolution=48, fps=12, filter="LINEAR", displayID=123}
        local migratedStyle = style.Config()
        for _, key in ipairs({"pixelEnabled", "resolution", "fps", "filter"}) do
            assert(migratedStyle[key] == nil and stylePanel.controls[key] == nil,
                "Retired snapshot settings must not be exposed or saved " .. key)
        end
        assert(migratedStyle.displayID == 123, "Snapshot cleanup must preserve model settings")
        WoWTools.foreverFaces.SetStyle("displayID", 456)
        WoWTools.foreverFaces.SetStyle("fileID", 789)
        assert(style.Config() == wowDetectorDB.foreverFaces.db.style
            and style.Config().displayID == 456 and style.Config().fileID == 789,
            "Portrait style setters failed to retain saved values across notifications")
        for _, source in ipairs({"unit", "display", "file"}) do
            wowDetectorDB.foreverFaces.db.style = {source=source, displayID=123, fileID=456, animation="idle"}
            assert(style.Load(modelContract, "player"), "Portrait model source interface failed " .. source)
        end
        wowDetectorDB.foreverFaces.db.style = savedStyle
        local unitPortraitHook = chatMock.hooks.UnitFramePortrait_Update
        assert(type(unitPortraitHook) == "function", "Missing native unit-frame portrait hook")
        local unitFrame = CreateFrame("Frame")
        unitFrame:SetAttribute("unit", "target")
        unitFrame.unit = "target"
        unitFrame.portrait = {
            GetObjectType = function() return "Texture" end,
            GetParent = function() return unitFrame end,
            GetSize = function() return 58, 58 end,
            GetAlpha = function() return 1 end,
            IsShown = function() return false end,
        }
        local originalGUID, boundUnit = UnitGUID
        UnitGUID = function(unit) boundUnit = unit end
        unitPortraitHook(unitFrame)
        UnitGUID = originalGUID
        assert(boundUnit == "target", "Native unit-frame portrait argument binding failed")

        local createFrame = CreateFrame
        local unitExists, unitVisible, unitReady, getTime = UnitExists, UnitIsVisible, IsUnitModelReadyForUI, GetTime
        local model, cameraConfigured, modelAlpha, boundModelUnit
        local modelFile, displayID, binds = 0, 0, 0
        local combat, unitPresent = false, false
        local oldLockdown, oldTargetFrameToT = InCombatLockdown, TargetFrameToT
        InCombatLockdown = function() return combat end
        local portraitGUID, playerGUID = "test-target-of-target", secret
        local checkCachedModel, after = nil, C_Timer.After
        C_Timer.After = function(delay, callback)
            assert(type(delay) == "number" and type(callback) == "function", "Invalid portrait load timer")
            checkCachedModel = callback
        end
        CreateFrame = function(kind, ...)
            local frame = createFrame(kind, ...)
            if kind == "PlayerModel" or kind == "Frame" then
                for _, method in ipairs({"Show", "Hide", "SetShown"}) do
                    local original = frame[method]
                    frame[method] = function(self, ...)
                        assert(not combat, "Prepared portrait must not toggle protected frames in combat")
                        return original(self, ...)
                    end
                end
            end
            if kind == "PlayerModel" then
                assert(not combat, "The protected target chain must not allocate a model in combat")
                model = frame
                frame.ClearModel = function() modelFile, displayID = 0, 0 end
                frame.GetModelFileID = function() return modelFile end
                frame.GetDisplayInfo = function() return displayID end
                frame.SetModelAlpha = function(_, alpha) modelAlpha = alpha end
                frame.SetCamDistanceScale = function(_, value) assert(type(value) == "number") end
                frame.SetPosition = function(_, x, y, z) assert(x == 0 and y == 0 and z == 0) end
                frame.SetPortraitZoom = function(_, zoom) cameraConfigured = zoom == 1 end
                frame.SetUnit = function(_, unit, blend, ...)
                    assert(blend == false and select("#", ...) == 0)
                    boundModelUnit = unit
                    binds = binds + 1
                    return true
                end
            end
            return frame
        end
        local function TargetOfTargetAPI(unit, ...)
            assert(unit == "targettarget" and select("#", ...) == 0, "Invalid target-of-target unit argument")
            return unitPresent
        end
        UnitExists, UnitIsVisible = TargetOfTargetAPI, TargetOfTargetAPI
        IsUnitModelReadyForUI = function(unit, ...)
            assert((unit == "targettarget" or unit == "player") and select("#", ...) == 0,
                "Unexpected model readiness unit argument")
            return false
        end
        UnitGUID = function(unit)
            assert(unit == "targettarget" or unit == "player", "Unexpected model identity query")
            return unit == "player" and playerGUID or portraitGUID
        end
        GetTime = function() return 0 end
        unitFrame.unit = "targettarget"
        TargetFrameToT = unitFrame
        function unitFrame:GetAttribute(key) if key == "unit" then return self.unit end end
        function unitFrame:IsProtected() return true end
        unitFrame:Hide()
        local portrait = unitFrame:CreateTexture()
        unitFrame.portrait = portrait
        portrait.GetObjectType = function() return "Texture" end
        portrait.GetSize = function() return 36, 36 end
        local hook = hooksecurefunc
        hooksecurefunc = function(target, method, callback)
            if target == portrait and (method == "SetTexture" or method == "SetAtlas") then
                local setter = target[method]
                target[method] = function(self, ...)
                    setter(self, ...)
                    callback(self, ...)
                end
            else
                hook(target, method, callback)
            end
        end
        unitPortraitHook(unitFrame)
        hooksecurefunc = hook
        assert(model and model:GetWidth() < 36 and model:IsShown() and model:GetAlpha() == 0 and binds == 0,
            "The native target-chain hook must prepare a transparent model and anchors before a unit exists")
        combat, unitPresent = true, true
        unitFrame:Show()
        unitPortraitHook(unitFrame)
        assert(model and cameraConfigured and boundModelUnit == "targettarget",
            "Target-of-target must bind the chain token when aliases lack a public match")
        assert(modelAlpha == nil and unitFrame.portrait:GetAlpha() == 1,
            "SetUnit success alone must keep the native portrait during loading")
        model:GetScript("OnModelLoaded")(model)
        recheckPortraits()
        assert(modelAlpha == 1 and unitFrame.portrait:GetAlpha() == 0,
            "OnModelLoaded must show an assembled unit even when its file ID remains zero")
        portrait:SetTexture("Interface\\TargetingFrame\\UI-Classes-Circles")
        unitPortraitHook(unitFrame)
        portrait:SetAtlas("classicon-rogue")
        unitPortraitHook(unitFrame)
        assert(binds == 1 and portrait:GetAlpha() == 0,
            "Class texture and atlas post-hooks must preserve the unchanged native unit-model binding")
        combat = false

        local portraitWatcher
        for _, frame in ipairs(frames) do
            if frame.events.UNIT_MODEL_CHANGED then portraitWatcher = frame; break end
        end
        assert(portraitWatcher, "Missing native model-change binding")
        portraitWatcher:GetScript("OnEvent")(portraitWatcher, "UNIT_MODEL_CHANGED", "targettarget")
        assert(modelFile == 0 and displayID == 0 and unitFrame.portrait:GetAlpha() == 1,
            "A same-unit model change must clear the old model and restore the native portrait")
        displayID = 123
        checkCachedModel()
        assert(unitFrame.portrait:GetAlpha() == 0,
            "A fresh cached DisplayID must confirm the bound unit without a FileID or callback")
        displayID = 0
        recheckPortraits()
        assert(unitFrame.portrait:GetAlpha() == 1,
            "Losing a previously observed model ID must restore the native portrait")

        portraitGUID, playerGUID = "test-player", "test-player"
        wowDetectorDB.foreverFaces.db.style = {source="display", displayID=123}
        unitPortraitHook(unitFrame)
        assert(boundModelUnit == "player" and unitFrame.portrait:GetAlpha() == 1,
            "A matching direct model unit must bind without using player-only style overrides")
        wowDetectorDB.foreverFaces.db.style = savedStyle
        do
            local oldTarget, oldFocus = TargetFrame, FocusFrame
            local function NativeFrame(unit)
                local frame = CreateFrame("Button")
                frame.unit, frame.portrait = unit, frame:CreateTexture()
                function frame:IsProtected() return true end
                function frame.portrait:IsShown() return combat and secret or true end
                function frame.portrait:GetSize()
                    assert(not combat and unit == "target", "Native target and focus share one public size")
                    return 58, 58
                end
                return frame
            end
            TargetFrame, FocusFrame = NativeFrame("target"), NativeFrame("focus")
            UnitExists = function(unit)
                assert(unit == "target" or unit == "focus")
                return combat
            end
            UnitIsVisible = UnitExists
            UnitGUID = function(unit)
                if unit == "targettarget" then return portraitGUID end
                if combat then return "test-" .. unit end
            end
            unitPortraitHook(TargetFrame)
            local targetModel = model
            unitPortraitHook(FocusFrame)
            combat = true
            for _, frame in ipairs({TargetFrame, FocusFrame}) do
                boundModelUnit = nil
                unitPortraitHook(frame)
                assert(boundModelUnit == frame.unit, "Prepared native model must bind the public token with restricted IsShown")
            end
            -- PLAYER_TARGET_CHANGED carries no unit argument on either client.
            -- The canonical token is available even when the redraw hook cannot read frame.unit.
            TargetFrame.unit, boundModelUnit = secret, nil
            UnitGUID = function(unit)
                if unit == "targettarget" then return portraitGUID end
                if unit == "target" then return "test-new-target" end
            end
            UnitIsVisible = function() return secret end
            portraitWatcher:GetScript("OnEvent")(portraitWatcher, "PLAYER_TARGET_CHANGED")
            assert(boundModelUnit == "target", "A target-change event must bind the native target token independently")
            targetModel:GetScript("OnModelLoaded")(targetModel)
            assert(targetModel:GetAlpha() == 1 and TargetFrame.portrait:GetAlpha() == 0,
                "Combat binding must expose a confirmed model through alpha alone")
            local secrets = C_Secrets
            C_Secrets = {ShouldUnitIdentityBeSecret = function(unit) return unit == "target" end}
            UnitGUID = function(unit) return unit == "target" and secret or portraitGUID end
            UnitIsVisible, boundModelUnit = UnitExists, nil
            portraitWatcher:GetScript("OnEvent")(portraitWatcher, "PLAYER_TARGET_CHANGED")
            assert(not boundModelUnit and targetModel:GetAlpha() == 0 and TargetFrame.portrait:GetAlpha() == 1,
                "SetUnit requires a public identity and a restricted target cannot retain the old model")
            C_Secrets = secrets
            combat = false
            TargetFrame, FocusFrame = oldTarget, oldFocus
        end
        CreateFrame, UnitGUID, GetTime = createFrame, originalGUID, getTime
        UnitExists, UnitIsVisible, IsUnitModelReadyForUI = unitExists, unitVisible, unitReady
        InCombatLockdown, TargetFrameToT, C_Timer.After = oldLockdown, oldTargetFrameToT, after
    end
end
assert(#registeredCategories == 1 and #addonCategories == 1, "Settings category interface failed")
for _, name in ipairs({"WOWDETECTOR", "FIGHTDETECTOR", "WOWTOOLS"}) do
    assert(type(SlashCmdList[name]) == "function", "Missing slash-command interface " .. name)
end
if not TEST_THIRD_PARTY_DISABLED then
    local recording
    for _, frame in ipairs(frames) do
        if frame.events.PLAYER_ENTERING_WORLD and frame.events.MAIL_INBOX_UPDATE
            and frame.events.BANKFRAME_OPENED then
            recording = frame
            break
        end
    end
    assert(recording, "Missing character data world-entry interface")
    local qualifier = flavor == "forerver" and "霜" or "时光测试"
    function UnitFullName(unit) assert(unit == "player"); return "采集测试", qualifier end
    function UnitName() return secret end
    function GetRealmName() return "" end
    function GetNormalizedRealmName() return "" end
    if flavor == "forerver" then
        function RegionalUniqueNamesEnabled() return true end
        Enum.GameRule = {HardcoreRuleset=10, PvPRuleset=213, RPRuleset=214}
        C_GameRules = {IsGameRuleActive=function(rule) return rule == Enum.GameRule.PvPRuleset end}
    end
    local name, realm = characterInfo.PlayerIdentity()
    local expectedName, expectedRealm = "采集测试", "时光测试"
    if flavor == "forerver" then expectedName, expectedRealm = "采集测试 霜", "PvP" end
    assert(name == expectedName and realm == expectedRealm, "Native player identity fallback failed")
    recording.scripts.OnEvent(recording, "PLAYER_ENTERING_WORLD", true, false)
    local characters = characterInfo.Database().characters
    local key = expectedName .. "@" .. expectedRealm
    assert(characterInfo.CurrentKey() == key and characters[key] and characters[key].level == 60,
        "A missing GetRealmName value blocked the account character record")

    if flavor == "forerver" then
        qualifier = "雪"
        recording.scripts.OnEvent(recording, "PLAYER_ENTERING_WORLD", true, false)
        assert(characters[key] ~= characters["采集测试 雪@PvP"] and characters["采集测试 雪@PvP"],
            "Regional names with different surnames share an account character record")
    else
        function GetRealmName() return "原有服务器" end
        local legacyName, legacyRealm = characterInfo.PlayerIdentity()
        assert(legacyName == expectedName and legacyRealm == "原有服务器", "The standard realm key changed")
    end

    local maximum, resting, stamp = 10000, false, 12345678
    function UnitLevel() return 8 end
    function UnitXPMax(unit) assert(unit == "player"); return maximum end
    function UnitXP(unit) assert(unit == "player"); return 2500 end
    function GetXPExhaustion() return 400 end
    function IsResting() return resting end
    function GetServerTime() return stamp end
    local originalAuras, originalGetTime = C_UnitAuras, GetTime
    local auraClock, boostedAura = 200, {expirationTime=925}
    if flavor == "forerver" then
        assert(recording.events.UNIT_AURA, "Boosted Rest must subscribe to the native aura event")
        GetTime = function() return auraClock end
        C_UnitAuras = {GetUnitAuraBySpellID=function(unit, spellID)
            assert(unit == "player" and spellID == 1229451)
            return boostedAura
        end}
    end
    recording.scripts.OnEvent(recording, "PLAYER_ENTERING_WORLD", true, false)
    local role = characters[characterInfo.CurrentKey()]
    if flavor == "forerver" then
        assert(characterInfo.BoostedRestRemaining(role, true) == 725, "Native aura expiration was not recorded")
        auraClock, boostedAura = 245, {expirationTime=secret}
        recording.scripts.OnEvent(recording, "UNIT_AURA", "player")
        assert(characterInfo.BoostedRestRemaining(role, true) == 680, "The live timer lost a valid sample")
    end
    assert(role.xp == 2500 and role.xpMaximum == 10000 and role.restedXP == 400, "Valid Level 8 player XP was not accepted")
    maximum = 0
    recording.scripts.OnEvent(recording, "PLAYER_LEAVING_WORLD")
    recording.scripts.OnEvent(recording, "PLAYER_LOGOUT")
    assert(role.xp == 2500 and role.xpMaximum == 10000 and role.offlineRest.resting == false
        and role.offlineRest.at == stamp, "World teardown corrupted uncapped XP or lost the logout snapshot")
    local afterEightHours = stamp + 8*3600
    assert(characterInfo.RestedExperience(role, false, afterEightHours) == 525, "Non-rest-area accrual is wrong")
    role.offlineRest.resting = true
    assert(characterInfo.RestedExperience(role, false, afterEightHours) == 900, "Rest-area accrual is wrong")
    assert(characterInfo.RestedExperience(role, true, afterEightHours) == 400, "Online XP should use the client value")
    assert(characterInfo.RestedExperience(role, false, stamp+30*86400) == 15000, "Rested XP cap was ignored")
    if flavor == "forerver" then
        auraClock, boostedAura = 1200, nil
        assert(characterInfo.BoostedRestRemaining(role, false) == 680, "The last logout timer must be preserved offline")
        recording.scripts.OnEvent(recording, "PLAYER_ENTERING_WORLD", true, false)
        assert(characterInfo.BoostedRestRemaining(role, true) == 0, "A removed aura survived a fresh scan")
    end
    C_UnitAuras, GetTime = originalAuras, originalGetTime
end
do
    local collectTalents = characterInfo.client.TalentLoadouts
    if flavor == "titan" then
        function GetNumTalentTabs() return 1 end
        function GetNumTalents() return 1 end
        function GetNumTalentGroups() return 2 end
        function GetActiveTalentGroup() return 2 end
        function GetTalentTabInfo(index, inspect, pet, group)
            assert(index == 1 and inspect == false and pet == false and group <= 2)
            return 1, "武器", nil, 123, group, "WarriorArms"
        end
        function GetTalentInfo(_, _, inspect, pet, group)
            assert(inspect == false and pet == false)
            return "战术", 123, 2, 3, group, 3
        end
        function GetGlyphSocketInfo(slot, group)
            if slot == 2 then return true, 1, nil, 100 + group, 123 end
        end
        local specs = collectTalents()
        assert(#specs == 2 and specs[2].active and specs[1].glyphs[1].spell == 101 and specs[2].glyphs[1].spell == 102,
            "Classic main/secondary talent and glyph capture failed")
        assert(specs[2].trees[1].entries[1].tier == 2 and specs[2].trees[1].entries[1].rank == 2,
            "Classic talent grid binding failed")
    else
        function GetNumSpecializations() return 1 end
        function GetSpecializationInfo() return 123 end
        C_ClassTalents = {GetActiveConfigID=function() return 1 end,
            GetConfigIDsBySpecID=function(id) assert(id == 123); return {1,2} end}
        C_Traits = {
            GetConfigInfo=function(id) return {name="方案 " .. id, treeIDs={10}} end,
            GetTreeNodes=function(tree) assert(tree == 10); return {20,21} end,
            GetNodeInfo=function(id, node)
                return {posX=10, posY=node, entryIDs={31,32}, activeEntry={entryID=31+id-1},
                    activeRank=1, isVisible=true, maxRanks=1, visibleEdges=node == 20 and {{targetNode=21,isActive=true}} or {}}
            end,
            GetEntryInfo=function(_, id) return {definitionID=id} end,
            GetDefinitionInfo=function(id) return {overrideName="天赋 " .. id, spellID=id} end,
        }
        local specs = collectTalents()
        assert(#specs == 2 and specs[1].active and specs[2].name == "方案 2",
            "Forever native trait loadout capture failed")
        assert(specs[2].nodes[1].name == "天赋 32" and #specs[2].nodes[1].choices == 2
            and specs[2].nodes[1].edges[1].target == 21, "Trait selection or prerequisite binding failed")
    end
end
do
    local control, overlay
    for _, frame in ipairs(frames) do
        if frame.definition and frame.definition.key == "liveStats" then
            assert(not control and frame.template == "UICheckButtonTemplate"
                and frame:GetParent() == framerateControl:GetParent(), "Live stats requires one Interface checkbox")
            control = frame.definition
        end
        local login = frame.scripts.OnEvent
        if frame.events.PLAYER_LOGIN and login and debug.getinfo(login, "S").source:match("LiveStats%.lua$") then
            overlay = frame
        end
    end
    assert(control and control.label == "显示实时回蓝、移速和命中贴片" and control.isEnabled == WoWTools.liveStats.IsEnabled
        and control.setEnabled == WoWTools.liveStats.SetEnabled and not control.isEnabled())
    assert(overlay and overlay:GetParent() == UIParent and overlay.scripts.OnDragStart and overlay.scripts.OnDragStop)

    -- Initialize the saved setting against the native power and movement return tuples.
    Enum.PowerType = {Mana = 0}
    local rate, current, maximum = 17.5, 10.5, 500
    local playerClass = "SHAMAN"
    function UnitClass(unit) assert(unit == "player"); return playerClass, playerClass end
    function UnitPowerMax(unit, power) assert(unit == "player" and power == 0); return maximum end
    function GetUnitSpeed(unit)
        assert(unit == "player")
        return current, 7, 14, 4.72
    end
    function GetManaRegen(...)
        assert(select("#", ...) == 0)
        if flavor == "titan" then return rate, 3.5 end
        return 17.5, rate
    end
    local targetLevel, dual, hidden = nil, false, false
    function UnitExists(unit) assert(unit == "target"); return targetLevel ~= nil end
    function UnitLevel(unit)
        if unit == "player" then return 60 end
        assert(unit == "target" and targetLevel, "Without a target use the player's level")
        return targetLevel
    end
    function UnitIsPlayer(unit) assert(unit == "target"); return false end
    C_PaperDollInfo = {OffhandHasWeapon = function() return dual end}
    function HasDualWieldPenalty() return dual end
    local rangedSubclass, rangedSkill
    function GetInventoryItemID(unit, slot)
        assert(unit == "player")
        if slot == 18 then return rangedSubclass and 1003 end
        assert(flavor == "forerver" and (slot == 16 or (dual and slot == 17)))
        return slot == 16 and 1001 or 1002
    end
    function GetCombatRatingBonus(index)
        assert(index == 6 or index == 7 or index == 8)
        if hidden then return secret end
        if index == 7 then return 2.25 end
        return index == 6 and 1.25 or 1.5
    end
    function GetHitModifier() return hidden and secret or 0.75 end
    function GetSpellHitModifier() return hidden and secret or 0.5 end
    if flavor == "titan" then
        function UnitAttackBothHands(unit)
            assert(unit == "player")
            return 299, 1, 294, 1
        end
        function UnitRangedAttack(unit)
            assert(unit == "player" and rangedSubclass)
            return 294, 1
        end
        function UnitPower(unit, power) assert(unit == "player" and power == 0); return 250 end
        function GetTime() return 100 end
        function overlay:RegisterUnitEvent(event, unit)
            assert(unit == "player" and (event == "UNIT_POWER_FREQUENT" or event == "UNIT_SPELLCAST_SUCCEEDED"))
            self.events[event] = true
        end
    else
        rate = 3.5
        function UnitAffectingCombat(unit) assert(unit == "player"); return true end
        function GetOffhandHitModifier() return hidden and secret or 1.75 end
        function GetRangedHitModifier() return hidden and secret or 1.25 end
        function GetShapeshiftForm() return 0 end
        Enum.ItemClass = {Weapon = 2}
        function C_Item.GetItemInfoInstant(id)
            if id == 1003 then return id, "Weapon", "", "INVTYPE_RANGEDRIGHT", 123, 2, rangedSubclass end
            assert(id == 1001 or id == 1002)
            return id, "Weapon", "", "INVTYPE_WEAPON", 123, 2, id == 1001 and 7 or 15
        end
        C_SkillInfo = {GetSkillLineInfoByID = function(id)
            if id == rangedSkill then return {rank = 294, modifier = 1} end
            assert(id == 43 or id == 173)
            return {rank = 299, modifier = 1}
        end}
    end
    wowDetectorDB.showLiveStats = true
    overlay.scripts.OnEvent(overlay, "PLAYER_LOGIN")
    assert(control.isEnabled() and overlay.scripts.OnUpdate and overlay.scripts.OnHide)
    assert(overlay.events.PLAYER_EQUIPMENT_CHANGED, "Invalidate hit bonuses after gear changes")
    if flavor == "titan" then
        assert(overlay.events.UNIT_POWER_FREQUENT and overlay.events.UNIT_SPELLCAST_SUCCEEDED)
    end
    local fields, anchors = {}, {}
    for _, region in ipairs({overlay:GetRegions()}) do
        if region.kind == "FontString" then
            fields[#fields + 1] = region
            anchors[#anchors + 1] = region.point
        end
    end
    assert(#fields == 8)
    for i = 1, 7, 2 do
        assert(anchors[i][5] == anchors[i + 1][5] and (i == 1 or anchors[i - 2][5] > anchors[i][5])
            and anchors[i][4] == anchors[1][4] and anchors[i + 1][4] == anchors[2][4],
            "Live stats must anchor four aligned label and value pairs")
    end
    local manaRate = flavor == "titan" and "17.5 点/秒" or "3.5 点/秒"
    assert(fields[1]:GetText() == "回蓝" and fields[2]:GetText() == manaRate
        and fields[3]:GetText() == "移速" and fields[4]:GetText() == "10.5 码/秒")
    assert(fields[5]:GetText() == "主手命中" and fields[6]:GetText() == "97.00%"
        and fields[7]:GetText() == "法术命中" and fields[8]:GetText() == "98.00%")
    targetLevel = -1
    overlay.scripts.OnShow(overlay)
    assert(fields[6]:GetText() == "94.00%" and fields[8]:GetText() == "85.00%")
    dual, targetLevel = true, 63
    overlay.scripts.OnShow(overlay)
    assert(fields[6]:GetText() == "75.00%" and fields[7]:GetText() == "副手命中"
        and fields[8]:GetText() == (flavor == "titan" and "73.00%" or "76.00%"),
        "Use the client's hand-specific skill and hit modifier tuples")
    hidden, dual, targetLevel = true, false, 61
    overlay.scripts.OnShow(overlay)
    assert(fields[6]:GetText() == (flavor == "titan" and "≈96.50%" or "≈96.80%")
        and fields[7]:GetText() == "法术命中" and fields[8]:GetText() == "≈97.00%",
        "Recompute against the current target level without arithmetic on restricted hit values")

    -- Ranged skill and rating deliberately differ from the main hand and spell values.
    playerClass, hidden, targetLevel = "HUNTER", false, nil
    for subclass, skill in pairs({[2] = 45, [3] = 46, [18] = 226}) do
        rangedSubclass, rangedSkill = subclass, skill
        overlay.scripts.OnShow(overlay)
        assert(fields[5]:GetText() == "主手命中" and fields[6]:GetText() == "97.00%"
            and fields[7]:GetText() == "远程命中"
            and fields[8]:GetText() == (flavor == "titan" and "97.50%" or "98.30%"))
    end
    hidden, targetLevel = true, 61
    overlay.scripts.OnShow(overlay)
    assert(fields[8]:GetText() == (flavor == "titan" and "≈97.00%" or "≈98.10%"),
        "A restricted ranged bonus must still use the selected target's level")
    hidden, dual, targetLevel = false, true, 63
    overlay.scripts.OnShow(overlay)
    assert(fields[7]:GetText() == "副手命中" and fields[8]:GetText() == (flavor == "titan" and "73.00%" or "76.00%"))
    dual, rangedSubclass, rangedSkill = false, 19, 228
    for _, class in ipairs({"MAGE", "PRIEST", "WARLOCK"}) do
        playerClass = class
        overlay.scripts.OnShow(overlay)
        assert(fields[5]:GetText() == "射击命中" and fields[6]:GetText() == (flavor == "titan" and "93.00%" or "94.50%")
            and fields[7]:GetText() == "法术命中" and fields[8]:GetText() == "85.00%",
            "Wand shots use the ranged weapon skill and keep the separate spell hit chance")
    end
    rangedSubclass = nil
    overlay.scripts.OnShow(overlay)
    assert(fields[6]:GetText() == "—" and fields[8]:GetText() == "85.00%", "No shot without a ranged weapon")

    -- Both public and restricted numbers use the native formatter with the same units.
    local function CheckNativeUnits(self, format, value)
        assert(format == (self == fields[2] and "%.1f 点/秒" or "%.1f 码/秒"))
        if issecretvalue(value) then
            self:SetText("native")
        else
            self:SetText(string.format(format, value))
        end
    end
    fields[2].SetFormattedText, fields[4].SetFormattedText = CheckNativeUnits, CheckNativeUnits
    maximum, rate, current = secret, secret, secret
    overlay.scripts.OnShow(overlay)
    assert(fields[2]:GetText() == "native" and fields[4]:GetText() == "native",
        "Restricted rates must reach both font strings even when maximum mana is restricted")
    current = 0
    overlay.scripts.OnShow(overlay)
    assert(fields[2]:GetText() == "native" and fields[4]:GetText() == "0.0 码/秒")
    rate, current = 4, secret
    overlay.scripts.OnShow(overlay)
    assert(fields[1]:GetText() == "回蓝" and fields[2]:GetText() == "4.0 点/秒" and fields[4]:GetText() == "native")
    maximum = 0
    overlay.scripts.OnShow(overlay)
    assert(fields[2]:GetText() == "—", "A player without mana must retain the unavailable marker")
end
do
    -- Vanilla-style browse frame in Titan 71312 and Forever 71619. The native
    -- list owns row construction, using a linear provider or tree respectively.
    local updateHook, timer, rendered, sorted
    local browse = widget()
    LFGBrowseFrame = browse
    browse.IsForbidden = GameTooltip.IsForbidden
    browse.SearchingSpinner, browse.RefreshButton, browse.NoResultsFound = widget(), widget(), widget()
    browse.ActivityDropdown = {selectedValues = TEST_THIRD_PARTY_DISABLED and {} or {9}}
    function browse.ActivityDropdown:ValueIsSelected(id)
        assert(self == browse.ActivityDropdown and type(id) == "number")
        return self.selectedValues[1] == id
    end
    browse.CategoryDropdown = {GetValue = function() return 2 end}
    browse.ScrollBox = {GetDataProvider = function() return nil end}
    browse.results, browse.searching, browse.searchFailed = {}, true, false
    function browse:UpdateResults()
        assert(self == browse and self.totalResults == 1 and self.results[1] == 42)
        rendered = true
    end
    function hooksecurefunc(frame, method, callback)
        assert(frame == browse and method == "UpdateResults" and type(callback) == "function")
        updateHook = callback
    end
    function C_Timer.After(seconds, callback)
        assert(type(seconds) == "number" and type(callback) == "function")
        timer = callback
    end
    C_ChatInfo.InChatMessagingLockdown = flavor == "forerver" and function() return false end or nil
    function LFGBrowseUtil_SortSearchResults(ids)
        assert(#ids == 1 and ids[1] == 42)
        sorted = true
    end
    C_LFGList = {
        GetFilteredSearchResults = function() return 3, {41, 42, 43} end,
        GetSearchResultInfo = function(id)
            assert(id == 41 or id == 42 or id == 43)
            if id ~= 41 then return {activityIDs = {id == 42 and 9 or 10}, isDelisted = false} end
        end,
        GetActivityInfoTable = function(id)
            assert(#browse.ActivityDropdown.selectedValues == 0)
            return {categoryID = id == 9 and 2 or 3}
        end,
    }
    local originalResults, accessedTree = browse.results, false
    if flavor == "forerver" then
        C_LFGList.GetFilteredSearchResults = function() accessedTree = true error("Native tree data is restricted") end
        browse.ScrollBox.GetDataProvider = function() accessedTree = true error("Native tree provider is private") end
    end
    assert(groupFinderLoader, "Missing group finder TOC entry or load callback")()
    assert(updateHook and timer, "Missing browse update or timer binding")
    local listener
    for _, frame in ipairs(frames) do
        if frame.events.LFG_LIST_SEARCH_RESULTS_RECEIVED and frame.events.LFG_LIST_SEARCH_FAILED then
            listener = frame.scripts.OnEvent
        end
    end
    assert(type(listener) == "function", "Missing native search event bindings")
    timer()
    if flavor == "forerver" then
        assert(not accessedTree and not sorted and not rendered and browse.results == originalResults and browse.totalResults == nil,
            "Forever timeout recovery must preserve the native tree and its search results")
    else
        assert(sorted and rendered, "Native sorting and display require valid, matching result IDs")
    end
end
print("PASS: " .. flavor .. " TOC initialization, third-party " .. (TEST_THIRD_PARTY_DISABLED and "disabled" or "enabled")
    .. " module exports, native templates and typed UI/API compatibility.")
