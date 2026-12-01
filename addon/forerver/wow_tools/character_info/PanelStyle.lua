local module = WoWTools.modules.character_info
local style = {}
module.panelStyle = style

local itemHover, itemTooltipHooksInstalled

local function MeasureTooltip(frame)
    local scale = frame:GetEffectiveScale()
    local header = frame.CompareHeader
    local topPadding = header and header:IsShown() and header:GetHeight() * header:GetEffectiveScale() or 0
    return {frame=frame, scale=scale, width=frame:GetWidth() * scale, height=frame:GetHeight() * scale,
        topPadding=topPadding}
end

local function PositionTooltip(box, left, top)
    box.frame:ClearAllPoints()
    box.frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left / box.scale, top / box.scale)
end

local function LayoutItemTooltips(hover)
    if not hover or GameTooltip:IsForbidden() or not GameTooltip:IsShown()
        or not GameTooltip:IsOwned(hover.owner) then return end

    local uiScale = UIParent:GetEffectiveScale()
    local width, height = UIParent:GetWidth() * uiScale, UIParent:GetHeight() * uiScale
    local margin, gap = 8 * uiScale, 14 * uiScale
    local boxes = {MeasureTooltip(GameTooltip)}
    for _, comparison in ipairs(GameTooltip.shoppingTooltips) do
        if comparison:IsShown() and comparison:IsOwned(GameTooltip) then
            boxes[#boxes + 1] = MeasureTooltip(comparison)
        end
    end

    local groupWidth, groupHeight, tallest, headerHeight = gap * (#boxes - 1), gap * (#boxes - 1), 0, 0
    for _, box in ipairs(boxes) do
        groupWidth = groupWidth + box.width
        groupHeight = groupHeight + box.height + box.topPadding
        tallest = math.max(tallest, box.height)
        headerHeight = math.max(headerHeight, box.topPadding)
    end

    if groupWidth <= width - 2 * margin then
        local roomRight = width - margin - hover.x - gap
        local roomLeft = hover.x - gap - margin
        local toRight = groupWidth <= roomRight or (groupWidth > roomLeft and roomRight >= roomLeft)
        local left = toRight and hover.x + gap or hover.x - gap - groupWidth
        left = math.max(margin, math.min(width - margin - groupWidth, left))
        local top = math.min(height - margin - headerHeight, math.max(margin + tallest, hover.y - gap))
        local edge = toRight and left or left + groupWidth
        for _, box in ipairs(boxes) do
            PositionTooltip(box, toRight and edge or edge - box.width, top)
            edge = edge + (toRight and 1 or -1) * (box.width + gap)
        end
    else
        local top = math.min(height - margin, math.max(margin + groupHeight, hover.y - gap))
        for index, box in ipairs(boxes) do
            local boxTop = top - box.topPadding
            if index == 1 or boxTop - box.height >= margin then
                local left = math.max(margin, math.min(width - margin - box.width, hover.x + gap))
                PositionTooltip(box, left, boxTop)
                top = boxTop - box.height - gap
            else
                box.frame:Hide()
            end
        end
    end
end

local function QueueItemTooltipLayout()
    local hover = itemHover
    if not hover or hover.layoutPending or GameTooltip:IsForbidden() or not GameTooltip:IsOwned(hover.owner) then return end
    hover.layoutPending = true
    C_Timer.After(0, function()
        if itemHover ~= hover then return end
        hover.layoutPending = false
        LayoutItemTooltips(hover)
    end)
end

local function InstallItemTooltipHooks()
    if itemTooltipHooksInstalled then return end
    itemTooltipHooksInstalled = true
    GameTooltip:HookScript("OnHide", function() itemHover = nil end)
    GameTooltip:HookScript("OnSizeChanged", QueueItemTooltipLayout)
    for _, comparison in ipairs(GameTooltip.shoppingTooltips) do
        comparison:HookScript("OnShow", QueueItemTooltipLayout)
        comparison:HookScript("OnHide", QueueItemTooltipLayout)
        comparison:HookScript("OnSizeChanged", QueueItemTooltipLayout)
    end
    -- Native comparisons can anchor again when their data loads or the player cycles equipment.
    hooksecurefunc(TooltipComparisonManager, "AnchorShoppingTooltips", function(manager)
        if itemHover and manager.tooltip == GameTooltip then
            LayoutItemTooltips(itemHover)
            QueueItemTooltipLayout()
        end
    end)
end

function style.BeginItemTooltip(owner)
    if GameTooltip:IsForbidden() then return nil end
    InstallItemTooltipHooks()
    GameTooltip:SetOwner(owner, "ANCHOR_NONE")
    local x, y = GetCursorPosition()
    itemHover = {owner=owner, x=x, y=y}
    PositionTooltip(MeasureTooltip(GameTooltip), x, y)
    return GameTooltip
end

function style.ShowItemTooltip()
    GameTooltip:Show()
    LayoutItemTooltips(itemHover)
    QueueItemTooltipLayout()
end

local backdrop = {
    bgFile = "Interface/ChatFrame/ChatFrameBackground.blp",
    edgeFile = "Interface/AddOns/wow_tools/character_info/Media/Border256.blp",
    edgeSize = 6, tile = true, tileSize = 0,
}

function style.Backdrop(frame, opacity)
    frame:SetBackdrop(backdrop)
    frame:SetBackdropColor(0.08, 0.08, 0.08, opacity or 0)
    frame:SetBackdropBorderColor(0.4, 0.4, 0.4, 0.8)
end

function style.Frame(parent, opacity)
    local frame = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    style.Backdrop(frame, opacity)
    return frame
end

function style.Font(parent, size, outline, white)
    local label = parent:CreateFontString(nil, "ARTWORK")
    label:SetFont("Fonts/ARHei.ttf", size or 14, outline and "OUTLINE" or "")
    if white then label:SetTextColor(1, 1, 1) else label:SetTextColor(1, 0.843, 0) end
    return label
end

function style.Button(parent, text, onClick)
    local button = CreateFrame("Button", nil, parent, "BackdropTemplate")
    button:SetBackdrop(backdrop)
    button.label = style.Font(button)
    button.label:SetPoint("CENTER")
    function button:SetText(value) self.label:SetText(value) end
    function button:GetText() return self.label:GetText() end
    function button:SetSelected(selected)
        self.selected = selected
        if selected then
            self:SetBackdropColor(0.32, 0.1647, 0.0353, 0.8)
            self:SetBackdropBorderColor(1, 1, 0, 1)
            self.label:SetTextColor(1, 1, 1)
        else
            self:SetBackdropColor(0.1, 0.1, 0.1, 0.8)
            self:SetBackdropBorderColor(0.2, 0.2, 0.2, 0.9)
            self.label:SetTextColor(1, 0.843, 0)
        end
    end
    button:SetSelected(false)
    button:SetText(text or "")
    button:SetScript("OnEnter", function(self)
        if not self.selected and self:IsEnabled() then self:SetBackdropBorderColor(0, 0.8, 1, 0.9) end
    end)
    button:SetScript("OnLeave", function(self)
        if not self.selected then self:SetBackdropBorderColor(0.2, 0.2, 0.2, 0.9) end
    end)
    button:SetScript("OnClick", function(self)
        if PlaySound and SOUNDKIT and SOUNDKIT.IG_CHARACTER_INFO_TAB then PlaySound(SOUNDKIT.IG_CHARACTER_INFO_TAB) end
        if onClick then onClick(self) end
    end)
    return button
end

function style.List(parent, extent, initialize)
    local scroll = CreateFrame("Frame", nil, parent, "WowScrollBoxList")
    local bar = CreateFrame("EventFrame", nil, parent, "MinimalScrollBar")
    scroll:SetPoint("TOPLEFT", 1, -1)
    scroll:SetPoint("BOTTOMRIGHT", -17, 1)
    bar:SetPoint("TOPLEFT", scroll, "TOPRIGHT", 4, 0)
    bar:SetPoint("BOTTOMLEFT", scroll, "BOTTOMRIGHT", 4, 0)
    local view = CreateScrollBoxListLinearView()
    view:SetElementExtent(extent)
    view:SetElementInitializer("Button", initialize)
    ScrollUtil.InitScrollBoxListWithScrollBar(scroll, bar, view)
    return scroll
end

function style.Populate(scroll, rows)
    local provider = CreateDataProvider()
    for _, row in ipairs(rows) do provider:Insert(row) end
    scroll:SetDataProvider(provider, ScrollBoxConstants.RetainScrollPosition)
end


local menuList, menuPopup, menuMeasure
local function OpenDropdown(owner, populate)
    if not menuPopup then
        menuPopup = CreateFrame("Frame", "WoWToolsCharacterDataDropdown", UIParent, "BackdropTemplate")
        style.Backdrop(menuPopup, 1)
        menuPopup:SetBackdropColor(0.1, 0.1, 0.1, 1)
        menuPopup:SetFrameStrata("FULLSCREEN_DIALOG")
        menuPopup:SetClampedToScreen(true)
        menuPopup:EnableMouse(true)
        menuPopup:Hide()
        UISpecialFrames[#UISpecialFrames + 1] = "WoWToolsCharacterDataDropdown"
        menuMeasure = style.Font(menuPopup)
        menuMeasure:Hide()
        menuPopup:SetScript("OnEvent", function(self)
            if not self:IsMouseOver() and not self:GetParent():IsMouseOver() then self:Hide() end
        end)
        menuPopup:SetScript("OnShow", function(self) self:RegisterEvent("GLOBAL_MOUSE_DOWN") end)
        menuPopup:SetScript("OnHide", function(self) self:UnregisterEvent("GLOBAL_MOUSE_DOWN") end)
        menuList = style.List(menuPopup, 16, function(row, entry)
            if not row.menuText then
                local highlight = row:CreateTexture(nil, "HIGHLIGHT")
                highlight:SetTexture("Interface/QuestFrame/UI-QuestTitleHighlight")
                highlight:SetBlendMode("ADD")
                highlight:SetAllPoints()
                row.check = row:CreateTexture(nil, "BORDER")
                row.check:SetTexture("Interface/Common/UI-DropDownRadioChecks")
                row.check:SetSize(16, 16)
                row.check:SetPoint("LEFT", 3, 0)
                row.menuText = style.Font(row, 14, false, true)
                row.menuText:SetPoint("LEFT", 21, 0)
                row.menuText:SetPoint("RIGHT", -3, 0)
                row.menuText:SetJustifyH("LEFT")
                row.menuText:SetWordWrap(false)
                row:SetScript("OnClick", function(self)
                    menuPopup:Hide()
                    self.menuAction()
                end)
            end
            row.menuText:SetText(entry.text)
            local selected, top = entry.selected(), entry.checkbox and 0 or 0.5
            row.check:SetTexCoord(selected and 0 or 0.5, selected and 0.5 or 1, top, top + 0.5)
            row.menuAction = entry.action
        end)
    elseif menuPopup:IsShown() and menuPopup:GetParent() == owner then
        menuPopup:Hide()
        return
    end

    local entries = {}
    local function Add(text, selected, action, checkbox)
        entries[#entries + 1] = {text=text, selected=selected, action=action, checkbox=checkbox}
    end
    populate({
        CreateRadio=function(_, text, selected, action) Add(text, selected, action, false) end,
        CreateCheckbox=function(_, text, selected, action) Add(text, selected, action, true) end,
    })
    menuPopup:Hide()
    if #entries == 0 then return end
    local width = owner:GetWidth()
    for _, entry in ipairs(entries) do
        menuMeasure:SetText(entry.text)
        width = math.max(width, menuMeasure:GetStringWidth() + 46)
    end
    menuPopup:SetParent(owner)
    menuPopup:SetFrameLevel(owner:GetFrameLevel() + 10)
    menuPopup:ClearAllPoints()
    menuPopup:SetPoint("TOPLEFT", owner, "BOTTOMLEFT")
    menuPopup:SetSize(math.min(width, 430), math.min(#entries, 16) * 16 + 4)
    menuPopup:Show()
    style.Populate(menuList, entries)
    menuList:ScrollToBegin(true)
end

function style.Dropdown(parent, text, populate)
    local owner = CreateFrame("Button", nil, parent, "BackdropTemplate")
    style.Backdrop(owner, 0.5)
    local label = style.Font(owner, 14, false, true)
    owner.menuLabel = label
    label:SetPoint("LEFT", 4, 0)
    label:SetPoint("RIGHT", -26, 0)
    label:SetJustifyH("RIGHT")
    label:SetWordWrap(false)
    function owner:SetDefaultText(value) label:SetText(value) end
    owner:SetDefaultText(text)
    local arrow = owner:CreateTexture(nil, "ARTWORK")
    arrow:SetAtlas("NPE_ArrowDown")
    arrow:SetPoint("RIGHT", -2, -1)
    arrow:SetSize(21, 30)
    owner:HookScript("OnMouseDown", function() arrow:SetPoint("RIGHT", -0.5, -2.5) end)
    owner:HookScript("OnMouseUp", function() arrow:SetPoint("RIGHT", -2, -1) end)
    owner:HookScript("OnHide", function(self)
        if menuPopup and menuPopup:GetParent() == self then menuPopup:Hide() end
    end)
    owner:SetScript("OnClick", function(self) OpenDropdown(self, populate) end)
    return owner
end

local fallbackRaces = {
    Scourge="undead", HighmountainTauren="highmountain", LightforgedDraenei="lightforged",
    ZandalariTroll="zandalari", EarthenDwarf="earthen",
}

function style.Character(row, role, label, selected, current)
    if not row.characterText then
        local selection = row:CreateTexture(nil, "BACKGROUND")
        selection:SetTexture("Interface/Buttons/UI-Listbox-Highlight.blp")
        selection:SetPoint("TOPLEFT", 2, -1)
        selection:SetPoint("BOTTOMRIGHT", -2, 1)
        selection:SetAlpha(0.8)
        row:SetHighlightTexture("Interface/Buttons/UI-Listbox-Highlight2.blp")
        row.selection = selection
        row.faction = row:CreateTexture(nil, "ARTWORK")
        row.race = row:CreateTexture(nil, "ARTWORK")
        row.class = row:CreateTexture(nil, "ARTWORK")
        row.current = row:CreateTexture(nil, "ARTWORK")
        row.faction:SetTexture("Interface/Glues/CharacterCreate/UI-CharacterCreate-Factions.blp")
        row.class:SetTexture("Interface/Glues/CharacterCreate/UI-CharacterCreate-Classes.blp")
        row.current:SetTexture("Interface/Common/Indicator-Green.blp")
        for _, texture in ipairs({row.faction, row.race, row.class, row.current}) do texture:SetSize(17, 17) end
        row.faction:SetPoint("TOPLEFT", 3, -2)
        row.race:SetPoint("LEFT", row.faction, "RIGHT", 1, 0)
        row.class:SetPoint("LEFT", row.race, "RIGHT", 1, 0)
        row.level = style.Font(row, 14, true)
        row.level:SetPoint("LEFT", row.class, "RIGHT", 2, 0)
        row.current:SetPoint("LEFT", row.level, "RIGHT", 1, 0)
        row.characterText = style.Font(row, 14, true)
        row.characterText:SetWidth(172)
        row.characterText:SetJustifyH("LEFT")
        row.characterText:SetWordWrap(false)
    end
    row.selection:SetShown(selected)
    row.characterText:ClearAllPoints()
    row.characterText:SetText(label)
    row.faction:SetShown(role ~= nil)
    row.race:SetShown(role ~= nil)
    row.class:SetShown(role ~= nil)
    row.level:SetShown(role ~= nil)
    row.current:SetShown(role ~= nil and current)
    if not role then
        row.characterText:SetPoint("LEFT", 3, 0)
        row.characterText:SetTextColor(0, 1, 1)
        return
    end

    local horde = role.faction == "Horde"
    row.faction:SetTexCoord(horde and 0.5 or 0, horde and 1 or 0.5, 0, 1)
    local token = role.raceFile
    if not token and role.raceId and C_CreatureInfo and C_CreatureInfo.GetRaceInfo then
        local info = C_CreatureInfo.GetRaceInfo(role.raceId)
        token = info and info.clientFileString
    end
    local key = token and (fallbackRaces[token] or token:lower())
    local atlas = key and ("raceicon-" .. key .. (role.sex == 3 and "-female" or "-male"))
    if atlas and C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(atlas) then
        row.race:SetAtlas(atlas)
    else
        row.race:SetAtlas("Forge-ColorSwatchBackground")
    end
    local classInfo = role.classId and C_CreatureInfo and C_CreatureInfo.GetClassInfo and C_CreatureInfo.GetClassInfo(role.classId)
    local classFile = role.classFile or classInfo and classInfo.classFile
    local texCoords = classFile and CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[classFile]
    if texCoords then row.class:SetTexCoord(unpack(texCoords)) end
    row.class:SetShown(texCoords ~= nil)
    row.level:SetText(role.level or "—")
    row.characterText:SetPoint("TOPLEFT", row.faction, "BOTTOMLEFT", 0, -1)
    local color = classFile and RAID_CLASS_COLORS and RAID_CLASS_COLORS[classFile]
    if color then row.characterText:SetTextColor(color.r, color.g, color.b) else row.characterText:SetTextColor(1, 1, 1) end
end
