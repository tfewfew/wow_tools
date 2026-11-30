WoWTools.prr.RegisterSource(function(...)
-- trainers_tab.lua -- the Trainers tab of the planner (components/planner_window.lua):
-- the trainers of the chosen profession, nearest first (dataflows/trainers.lua):
--
--   [Leatherworking v] [Alliance v]   Click a trainer: ...   <- the planner's profession select, then the tab's
--   | Trainer                   | Teaches           | Zone            | Distance |    |
--   [icon] Kendor Kabonka         1-225               Stormwind City     320 yd     ^
--   [icon] Shandrina              1-300               Ashenvale          Kalimdor
--
-- The distance and the arrow follow the character while the tab is open (a few
-- times a second); the order follows it every few seconds. The ranks no trainer
-- teaches (Cooking, First Aid, Fishing) -- their book seller or quest giver.

local ADDON, ns = ...
ns.Components = ns.Components or {}

local Trainers = ns.Dataflows.Trainers
local Text = ns.Localization.Text

local TrainersTab = {}
ns.Components.TrainersTab = TrainersTab

local ROW_HEIGHT = 26
local ICON_SIZE = 22
local TEACHES_COLUMN_WIDTH = 190
local ZONE_COLUMN_WIDTH = 170
local DISTANCE_COLUMN_WIDTH = 130   -- "Eastern Kingdoms" for a trainer on another continent
local ARROW_COLUMN_WIDTH = 28
local ARROW_SIZE = 20
local ARROW_TEXTURE = "Interface\\Minimap\\MinimapArrow"   -- points up: north on the map
local ARROW_COLOR = { 1, 0.82, 0 }
local FACTION_SELECT_WIDTH = 160
local FACTION_SELECT_HEIGHT = 26     -- as the profession select it stands by
local SELECT_GAP = 8                 -- right of the profession select
local HINT_GAP = 14
local FACTION_CHOICES = { "A", "H", "both" }   -- Alliance, Horde, both
local UPDATE_SECONDS = 0.15      -- the distance and the arrow
local SORT_SECONDS = 3           -- the order of the rows
local FACTION_COLORS = { A = "|cff4a9eff", H = "|cffff4a4a" }   -- the other faction's names
local NO_VALUE = "--"
local KIND_COLOR = "|cff9d9d9d"

local tab = nil
local rows = {}
local player = nil
local sinceUpdate, sinceSort = 0, 0

local function Settings()
    return ns.db.settings.planner
end

-- The profession of the tab (its own: the planner's are crafting ones only).
function TrainersTab.CurrentProfession()
    local professions = Trainers.Professions()
    local saved = Settings().trainerProfession
    for _, profession in ipairs(professions) do
        if profession == saved then
            return saved
        end
    end
    -- the character's own first: its first profession with trainers
    for _, profession in ipairs(professions) do
        if ns.GameData.ProfessionSkill(profession) then
            return profession
        end
    end
    return professions[1]
end

function TrainersTab.Professions()
    return Trainers.Professions()
end

-- "A" | "H" | "both": the chosen one, else the character's own faction (both when unknown).
local function SelectedFaction()
    return Settings().trainersFaction or Trainers.PlayerFaction() or "both"
end

function TrainersTab.SetProfession(profession)
    Settings().trainerProfession = profession
    TrainersTab.Refresh()
end

-- "1-150": the skills of its lowest and highest ranks; a book seller / quest giver says so.
local function TeachesText(row)
    local text = row.from .. "-" .. row.rank
    if row.kind ~= "trainer" then
        text = text .. " " .. KIND_COLOR .. Text("trainers.kind_" .. row.kind) .. "|r"
    end
    return text
end

local function DistanceText(row)
    if row.distance then
        return Text("trainers.yards", math.floor(row.distance + 0.5))
    end
    if row.isFar then
        -- on another continent: its name (Kalimdor), the distance means nothing there
        return Trainers.ContinentName(row.map) or Text("trainers.far")
    end
    return NO_VALUE
end

local function FillRow(row, index)
    local trainer = rows[index]
    row.trainer = trainer
    row.icon.itemID, row.icon.spellID = nil, nil
    row.icon.icon:SetTexture(ns.GameData.ProfessionIcon(TrainersTab.CurrentProfession()))
    row.icon.border:Hide()
    local name = trainer.name
    if not trainer.isOwnFaction then
        name = (FACTION_COLORS[trainer.faction] or "") .. name .. "|r"
    end
    row.name:SetText(name)
    row.cells[1]:SetText(TeachesText(trainer))
    row.cells[2]:SetText(Trainers.ZoneName(trainer.map) or NO_VALUE)
    row.cells[3]:SetText(DistanceText(trainer))
    local hasWay = trainer.angle ~= nil and player ~= nil
    row.arrow:SetShown(hasWay)
    if hasWay then
        local facing = GetPlayerFacing and GetPlayerFacing() or 0
        row.arrow:SetRotation(trainer.angle - (facing or 0))
    end
end

local function ShowTooltip(row)
    local trainer = row.trainer
    if not trainer then return end
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    GameTooltip:SetText(trainer.name)
    GameTooltip:AddLine(string.format("%s  %.1f, %.1f", Trainers.ZoneName(trainer.map) or NO_VALUE, trainer.x, trainer.y),
        1, 1, 1)
    -- the range and the name of its highest rank: 1-225 Expert
    GameTooltip:AddLine(TeachesText(trainer) .. "  " .. Text("trainers.rank_" .. trainer.rank), 1, 0.82, 0, true)
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine(Text("trainers.click_hint"), 0.6, 0.6, 0.6, true)
    GameTooltip:Show()
end

-- The rows again: the list of the profession, sorted by the distance now.
local function Rebuild(keepPosition)
    player = Trainers.PlayerPosition()
    rows = Trainers.Sort(Trainers.List(TrainersTab.CurrentProfession(), SelectedFaction()), player)
    tab.empty:SetShown(#rows == 0)
    tab.list:Fill(#rows, FillRow, keepPosition)
    sinceSort = 0
end

-- The distances and the arrows of the rows in view, the order unchanged.
local function UpdateBearings()
    player = Trainers.PlayerPosition()
    for _, row in ipairs(rows) do
        row.distance, row.angle = Trainers.Bearing(row.npc, player)
        if row.angle == "far" then
            row.angle, row.isFar = nil, true
        end
    end
    tab.list:Render()
end

function TrainersTab.Create(parent)
    tab = CreateFrame("Frame", nil, parent)
    tab:SetAllPoints()

    -- whose trainers: Alliance / Horde / both; the character's own until chosen
    tab.factionSelect = ns.UI.Select(tab, {
        width = FACTION_SELECT_WIDTH,
        height = FACTION_SELECT_HEIGHT,
        choices = function()
            local choices = {}
            for _, faction in ipairs(FACTION_CHOICES) do
                table.insert(choices, { value = faction, text = Text("trainers.faction_" .. faction) })
            end
            return choices
        end,
        selected = SelectedFaction,
        onChange = function(faction)
            Settings().trainersFaction = faction
            Rebuild(false)
        end,
    })
    -- placed right of the planner's profession select (TrainersTab.PlaceBy); the tab's
    -- child all the same: shown with the tab only
    tab.factionSelect:SetPoint("TOPLEFT", 0, 0)

    tab.hint = tab:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    tab.hint:SetPoint("LEFT", tab.factionSelect, "RIGHT", HINT_GAP, 0)
    tab.hint:SetText(Text("trainers.click_hint"))

    tab.list = ns.UI.ColumnList(tab, {
        title = Text("trainers.trainer"),
        columns = {
            { title = Text("trainers.teaches"), width = TEACHES_COLUMN_WIDTH },
            { title = Text("trainers.zone"), width = ZONE_COLUMN_WIDTH },
            { title = Text("trainers.distance"), width = DISTANCE_COLUMN_WIDTH },
            { title = "", width = ARROW_COLUMN_WIDTH },
        },
        rowHeight = ROW_HEIGHT,
        iconSize = ICON_SIZE,
        onCreateRow = function(row)
            row.arrow = row:CreateTexture(nil, "OVERLAY")
            row.arrow:SetSize(ARROW_SIZE, ARROW_SIZE)
            row.arrow:SetPoint("CENTER", row.cells[4], "CENTER", 0, 0)
            row.arrow:SetTexture(ARROW_TEXTURE)
            row.arrow:SetVertexColor(ARROW_COLOR[1], ARROW_COLOR[2], ARROW_COLOR[3])
        end,
        onEnter = ShowTooltip,
        -- a click: a pin (and TomTom's arrow); Shift+click: the world map open there too
        onClick = function(row)
            if row.trainer then
                TrainersTab.GoTo(row.trainer)
            end
        end,
    })
    tab.list:SetPoint("TOPLEFT", 0, 0)
    tab.list:SetPoint("BOTTOMRIGHT")

    tab.empty = tab:CreateFontString(nil, "OVERLAY", "GameFontDisable")
    tab.empty:SetPoint("CENTER", tab.list, "CENTER")
    tab.empty:SetText(Text("trainers.none"))
    tab.empty:Hide()

    -- the character moves and turns: the distances and the arrows follow, the order now and then
    tab:SetScript("OnUpdate", function(_, elapsed)
        sinceUpdate = sinceUpdate + elapsed
        sinceSort = sinceSort + elapsed
        if sinceSort >= SORT_SECONDS then
            sinceUpdate = 0
            Rebuild(true)
        elseif sinceUpdate >= UPDATE_SECONDS then
            sinceUpdate = 0
            UpdateBearings()
        end
    end)
    tab:Hide()
    return tab
end

-- To a trainer: the game's pin and, with TomTom, its arrow; Shift -- the world
-- map open there too. The chat says what was done.
function TrainersTab.GoTo(trainer)
    if IsShiftKeyDown and IsShiftKeyDown() then
        Trainers.OpenMap(trainer)
    end
    local zone = Trainers.ZoneName(trainer.map) or NO_VALUE
    local hasArrow = Trainers.PutTomTomArrow(trainer)
    local hasPin = Trainers.PutPin(trainer)
    if hasArrow then
        ns.Utilities.Print(Text("trainers.arrow_put", trainer.name, zone))
    elseif hasPin then
        ns.Utilities.Print(Text("trainers.pin_put", trainer.name, zone))
    else
        ns.Utilities.Print(Text("trainers.pin_failed", trainer.name, zone, trainer.x, trainer.y))
    end
end

local GO_ATLAS = "Waypoint-MapPin-Tracked"         -- the yellow target of the game's waypoints
local GO_ICON = "Interface\\Icons\\INV_Misc_Map_01"   -- a client without the atlas
local GO_COLOR = { 1, 0.82, 0 }
local WARNING_COLOR = { 1, 0.5, 0.25 }
local LEARN_HINT_COLOR = { 0.1, 1, 0.1 }   -- as the "Use:" lines of the game's tooltips

-- The tooltip of the button to the nearest trainer of a recipe.
local function ShowGoTooltip(button)
    local trainer = button.recipe and Trainers.NearestFor(button.recipe, button.skill)
    GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
    GameTooltip:SetText(Text("trainers.go_title"))
    if trainer then
        local zone = Trainers.ZoneName(trainer.map) or NO_VALUE
        GameTooltip:AddLine(trainer.name, 1, 1, 1)
        GameTooltip:AddLine(string.format("%s  %.1f, %.1f", zone, trainer.x, trainer.y), 1, 1, 1)
        GameTooltip:AddLine(Text("trainers.go_teaches", trainer.from .. "-" .. trainer.rank), 1, 0.82, 0)
        GameTooltip:AddLine(DistanceText(trainer), 0.8, 0.8, 0.8)
    else
        GameTooltip:AddLine(Text("trainers.go_none"), 1, 1, 1, true)
    end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine(Text("trainers.go_click"), 0.6, 0.6, 0.6, true)
    GameTooltip:AddLine(Text("trainers.go_shift"), 0.6, 0.6, 0.6, true)
    -- at the trainer this button becomes the recipe: Learn (CreateLearnButton)
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine(Text("trainers.go_learn_hint"), LEARN_HINT_COLOR[1], LEARN_HINT_COLOR[2], LEARN_HINT_COLOR[3], true)
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine(Text("trainers.go_guess"), WARNING_COLOR[1], WARNING_COLOR[2], WARNING_COLOR[3], true)
    GameTooltip:Show()
end

-- A button with the yellow target: to the nearest trainer that may teach a
-- recipe not learned yet (the Current step card). button:SetRecipe(recipe,
-- skill) -- shown while there is such a trainer.
function TrainersTab.CreateGoButton(parent, size)
    local button = ns.UI.IconToolButton(parent, {
        size = size,
        atlas = GO_ATLAS,
        icon = GO_ICON,
        onClick = function(self)
            local trainer = self.recipe and Trainers.NearestFor(self.recipe, self.skill)
            if trainer then
                TrainersTab.GoTo(trainer)
            end
        end,
    })
    if button.icon.SetVertexColor and not (C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(GO_ATLAS)) then
        button.icon:SetVertexColor(GO_COLOR[1], GO_COLOR[2], GO_COLOR[3])
    end
    button:SetScript("OnEnter", ShowGoTooltip)
    button:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)
    function button:SetRecipe(recipe, skill)
        self.recipe, self.skill = recipe, skill
        self:SetShown(recipe ~= nil and Trainers.NearestFor(recipe, skill) ~= nil)
    end
    button:Hide()
    return button
end

local LEARN_DISABLED_COLOR = { 1, 0.3, 0.3 }

local function RecipeIconTexture(recipe)
    if recipe.item and C_Item and C_Item.GetItemIconByID then
        local icon = C_Item.GetItemIconByID(recipe.item)
        if icon then return icon end
    end
    if C_Spell and C_Spell.GetSpellTexture then
        return C_Spell.GetSpellTexture(recipe.spellID)
    end
    return GO_ICON
end

local LEARN_REASONS = {
    skill = "trainers.learn_unavailable",
    money = "trainers.learn_money",
    unavailable = "trainers.learn_unavailable",
}

local function ShowLearnTooltip(button)
    local service = button.recipe and Trainers.FindService(button.recipe)
    GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
    GameTooltip:SetText(Text("trainers.learn_title"))
    if service then
        GameTooltip:AddLine(service.name, 1, 1, 1)
        local trainerName = UnitName and UnitName("npc")
        if trainerName then
            GameTooltip:AddLine(Text("trainers.learn_trainer", trainerName), 1, 0.82, 0)
        end
        if service.cost and service.cost > 0 then
            GameTooltip:AddLine(Text("trainers.learn_cost", ns.Components.PlannerWindow.MoneyText(service.cost)), 1, 1, 1)
        end
        local canLearn, reason = Trainers.CanLearn(service)
        GameTooltip:AddLine(" ")
        if canLearn then
            GameTooltip:AddLine(Text("trainers.learn_click"), 0.6, 0.6, 0.6, true)
        elseif reason == "skill" and service.skillName and service.skillLevel then
            GameTooltip:AddLine(Text("trainers.learn_requires", service.skillName, service.skillLevel),
                LEARN_DISABLED_COLOR[1], LEARN_DISABLED_COLOR[2], LEARN_DISABLED_COLOR[3], true)
        elseif LEARN_REASONS[reason] then
            GameTooltip:AddLine(Text(LEARN_REASONS[reason]),
                LEARN_DISABLED_COLOR[1], LEARN_DISABLED_COLOR[2], LEARN_DISABLED_COLOR[3], true)
        end
    end
    GameTooltip:Show()
end

-- With a trainer's window open that teaches the recipe: Learn from it at once
-- (the Current step card, in place of the yellow target). button:SetRecipe(recipe)
-- -- shown while the open trainer has it (not learned); gray while it can't be bought.
function TrainersTab.CreateLearnButton(parent, size)
    local button = ns.UI.IconToolButton(parent, {
        size = size,
        icon = GO_ICON,
        onClick = function(self)
            if self.recipe and Trainers.Learn(self.recipe) then
                GameTooltip:Hide()
            end
        end,
    })
    button:SetScript("OnEnter", ShowLearnTooltip)
    button:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)
    -- true -- shown (the open trainer teaches it)
    function button:SetRecipe(recipe)
        local service = recipe and Trainers.FindService(recipe)
        local isShown = service ~= nil and service.status ~= "used"
        self.recipe = isShown and recipe or nil
        self:SetShown(isShown)
        if isShown then
            self.icon:SetTexture(RecipeIconTexture(recipe))
            if self.icon.SetDesaturated then
                self.icon:SetDesaturated(not Trainers.CanLearn(service))
            end
        end
        return isShown
    end
    button:Hide()
    return button
end

-- The faction select right of the planner's profession select, in its row.
function TrainersTab.PlaceBy(professionSelect)
    tab.factionSelect:ClearAllPoints()
    tab.factionSelect:SetPoint("LEFT", professionSelect, "RIGHT", SELECT_GAP, 0)
end

function TrainersTab.Refresh()
    if not (tab and tab:IsShown()) then return end
    tab.factionSelect:Refresh()
    Rebuild(false)
end

function TrainersTab.OnProfessionChanged()
end
end)
