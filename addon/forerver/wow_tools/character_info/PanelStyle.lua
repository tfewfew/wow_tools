local module = WoWTools.modules.character_info
local style = {}
module.panelStyle = style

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
