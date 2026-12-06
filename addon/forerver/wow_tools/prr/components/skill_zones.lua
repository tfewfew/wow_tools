WoWTools.prr.RegisterSource(function(...)
-- skill_zones.lua -- the skill-up zones of the recipe chosen in the game's
-- profession window, in the empty space at the bottom of its recipe page,
-- set like the "Reagents:" block above it:
--
--   Skill-ups:                                       PRR [plan] [gear]
--   Yellow  skill-up chance 83%
--   [ orange      | YELLOW  ◆      | green      | gray ]
--     65            95               110          125
--   Materials: 1g 20s 00c                              Sale: 2g 05s 00c
--
-- The zone the skill is in is bright, the others are dimmed; the marker (a
-- line with a diamond) stands on the skill. The zones -- for a recipe with
-- its levels known (SkillRange.Levels, the gray ones of one level too) and a
-- profession the character has; the prices -- for every recipe, by the
-- auction scan of the planner (CraftPlanner.Evaluate): the reagents of one
-- craft and what it makes. A recipe the base lacks is read from the game
-- (RecipeScan.ReadRecipe): prices only. The setting is
-- settings.showSkillZones -- the gear at the right says whose block this is
-- and opens that page of the settings; the steps beside it open the leveling
-- plan of the profession.
-- events/profession_window.lua attaches it to the recipe page.
--
-- The whole recipe page scrolls: once it is laid out (it has a size) it is put
-- into a scroll frame in its own place (the page is the scroll child; the game
-- anchoring the page anew anchors the scroll frame instead), the scroll bar at
-- the right edge of the page. The block stands under the lowest element of the
-- page (the reagents, the optional target of an enchant, the lines of other
-- addons under them), the page as tall as all of it and Track Recipe under it.
-- A page that is not shown right after that (no size) is put back where it was,
-- and the block then has a scrolling window of its own above Track Recipe.
-- The game lays the page out a little after Init (and other addons write their
-- lines later): the place is measured again then.
-- TEST_TOP_PADDING puts a red strip over the block to try the scroll (0 -- none);
-- DEBUG_PAGE_SCROLL tells in the chat how the page scroll went.

local ADDON, ns = ...
ns.Components = ns.Components or {}

local Config = ns.Config
local Text = ns.Localization.Text

local SkillZones = {}
ns.Components.SkillZones = SkillZones

-- placement on the recipe page: the left edge of "Reagents:", above Track Recipe
local SIDE_INSET = 28
local BOTTOM_OFFSET = 92
local CHECKBOX_GAP = 10

-- rows from the top of the panel
local STATUS_TOP = -16
local BAR_TOP = -36
local BAR_HEIGHT = 10
local LABEL_TOP = -5             -- the levels under the bar
local PRICES_TOP = -66           -- the prices under the levels
local PRICES_ONLY_TOP = -16      -- the prices under the title, without zones
local HEIGHT = 80
local PRICES_ONLY_HEIGHT = 30
local MIN_VIEW_HEIGHT = 30       -- less room than this: the window is not shown
local BOTTOM_RESERVE = 60        -- under the block on a scrolling page: Track Recipe and the bottom edge
local PAGE_BAR_RIGHT = 8         -- the scroll bar of the page inside its right edge
local CUT_TOLERANCE = 1          -- an element out of the holder by less than this still counts as in it
local PAGE_BAR_LEVEL = 20        -- above the frames of the page
local PAGE_WHEEL_STEP = 40       -- one turn of the mouse wheel
local PAGE_BAR_TOP = 40          -- under the favorite star of the page
local PAGE_BAR_BOTTOM = 8
local DEBUG_PAGE_SCROLL = false  -- for a test: how the page scroll went, in the chat
local ELEMENT_GAP = 20           -- the block under the lowest element of the page
local BIG_ELEMENT_SHARE = 0.6    -- an element this tall of the page is its background
local REFIT_DELAYS = { 0, 0.15, 0.8 }   -- the room again: the page laid out, the lines of other addons
local TEST_TOP_PADDING = 0       -- for a test of the scroll: a red strip this tall over the block (0 -- none)
local TEST_PADDING_COLOR = { 1, 0, 0, 0.5 }

local BAR_TEXTURE = "Interface\\TargetingFrame\\UI-StatusBar"
local WHITE = "Interface\\Buttons\\WHITE8X8"
local FRAME_COLOR = { 0.32, 0.26, 0.16, 1 }   -- the bronze edge of the window's insets
local SHADOW_COLOR = { 0, 0, 0, 0.9 }
local DIVIDER_ALPHA = 0.75
local DIM_ALPHA = 0.35           -- the zones the skill is not in
local GRAY_TAIL = 0.12           -- the part of the bar after the gray level
local MIN_GRAY_TAIL = 5          -- levels after gray at least: a recipe of one level is all gray
local LABEL_GAP = 6

local MARKER_WIDTH = 2
local MARKER_OVERHANG = 3        -- the line sticks out of the bar above and below
local DIAMOND_SIZE = 7
local DIAMOND_OUTLINE = 2
local MARKER_LEVEL = 5           -- above the zones and the dividers

local ICON_BUTTON_SIZE = 14
local ICON_BUTTON_GAP = 5        -- between "PRR" and the buttons, and between them
local ICON_COLOR = { 0.48, 0.48, 0.48 }   -- as the dim "PRR" (Config.COLOR_ADDON_MARK)
local ICON_HOVER_COLOR = { 1, 0.82, 0 }
local ICON_HIGHLIGHT = "Interface\\Buttons\\ButtonHilight-Square"
local SETTINGS_PAGE = "profession"

local ZONES = { "orange", "yellow", "green", "gray" }

local panels = {}                -- [recipe page] = panel

local function Hex(zone)
    local color = Config.SKILL_ZONE_COLORS[zone]
    return string.format("|cff%02x%02x%02x", color[1] * 255, color[2] * 255, color[3] * 255)
end

local function SetColor(texture, color)
    texture:SetColorTexture(color[1], color[2], color[3], color[4] or 1)
end

local function Rotate(texture)
    if texture.SetRotation then
        pcall(texture.SetRotation, texture, math.rad(45))
    end
end

-- The frame of the bar: a bronze edge and a dark line inside it, like the
-- insets of the profession window.
local function CreateBarFrame(bar)
    local edge = bar:CreateTexture(nil, "BACKGROUND", nil, -2)
    edge:SetPoint("TOPLEFT", -2, 2)
    edge:SetPoint("BOTTOMRIGHT", 2, -2)
    SetColor(edge, FRAME_COLOR)
    local shadow = bar:CreateTexture(nil, "BACKGROUND", nil, -1)
    shadow:SetPoint("TOPLEFT", -1, 1)
    shadow:SetPoint("BOTTOMRIGHT", 1, -1)
    SetColor(shadow, SHADOW_COLOR)
end

-- The marker of the skill: a white line through the bar with a dark outline
-- and a diamond on its top.
local function CreateMarker(bar)
    local marker = CreateFrame("Frame", nil, bar)
    marker:SetSize(DIAMOND_SIZE + DIAMOND_OUTLINE * 2, BAR_HEIGHT + MARKER_OVERHANG * 2)
    marker:SetFrameLevel(bar:GetFrameLevel() + MARKER_LEVEL)
    local outline = marker:CreateTexture(nil, "ARTWORK")
    outline:SetPoint("TOP")
    outline:SetPoint("BOTTOM")
    outline:SetWidth(MARKER_WIDTH + 2)
    SetColor(outline, SHADOW_COLOR)
    local line = marker:CreateTexture(nil, "OVERLAY")
    line:SetPoint("TOP", 0, -1)
    line:SetPoint("BOTTOM", 0, 1)
    line:SetWidth(MARKER_WIDTH)
    line:SetColorTexture(1, 1, 1, 1)
    local diamondOutline = marker:CreateTexture(nil, "OVERLAY", nil, 1)
    diamondOutline:SetSize(DIAMOND_SIZE + DIAMOND_OUTLINE, DIAMOND_SIZE + DIAMOND_OUTLINE)
    diamondOutline:SetPoint("CENTER", marker, "TOP", 0, 0)
    SetColor(diamondOutline, SHADOW_COLOR)
    Rotate(diamondOutline)
    local diamond = marker:CreateTexture(nil, "OVERLAY", nil, 2)
    diamond:SetSize(DIAMOND_SIZE, DIAMOND_SIZE)
    diamond:SetPoint("CENTER", marker, "TOP", 0, 0)
    diamond:SetColorTexture(1, 1, 1, 1)
    Rotate(diamond)
    return marker
end

-- A small white-art button of the title row (as the header buttons of Loot
-- Buddy): dim, gold under the mouse, a tooltip of the addon's title and two
-- lines (white, then gray) -- tooltipLines() gives them.
local function CreateIconButton(panel, texture, tooltipLines, onClick)
    local button = CreateFrame("Button", nil, panel)
    button:SetSize(ICON_BUTTON_SIZE, ICON_BUTTON_SIZE)
    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetAllPoints()
    icon:SetTexture(texture)
    icon:SetVertexColor(unpack(ICON_COLOR))
    button.icon = icon
    button:SetHighlightTexture(ICON_HIGHLIGHT, "ADD")
    -- pressed: the picture moves a pixel down and right, like game buttons
    button:SetScript("OnMouseDown", function()
        icon:ClearAllPoints()
        icon:SetPoint("TOPLEFT", 1, -1)
        icon:SetPoint("BOTTOMRIGHT", 1, -1)
    end)
    button:SetScript("OnMouseUp", function()
        icon:ClearAllPoints()
        icon:SetAllPoints()
    end)
    button:SetScript("OnClick", onClick)
    button:SetScript("OnEnter", function(self)
        icon:SetVertexColor(unpack(ICON_HOVER_COLOR))
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(ns.Constants.ADDON_TITLE)
        local title, hint = tooltipLines()
        GameTooltip:AddLine(title, 1, 1, 1, true)
        GameTooltip:AddLine(hint, 0.8, 0.8, 0.8, true)
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function()
        icon:SetVertexColor(unpack(ICON_COLOR))
        GameTooltip:Hide()
    end)
    return button
end

-- The gear: whose block this is and where it is turned off; a click opens that page of the settings.
local function CreateGear(panel)
    return CreateIconButton(panel, ns.Constants.SETTINGS_ICON, function()
        return Text("skill_zones.gear_title"), Text("skill_zones.gear_hint", Text("options.pages.profession"))
    end, function()
        ns.Components.OptionsPanel.Open(SETTINGS_PAGE)
    end)
end

-- The steps: what the craft planner is; a click opens its plan for the profession of the recipe.
local function CreatePlannerButton(panel)
    return CreateIconButton(panel, ns.Constants.PLANNER_ICON, function()
        return Text("skill_zones.planner_title"), Text("skill_zones.planner_hint")
    end, function()
        if panel.recipe then
            ns.Components.PlannerWindow.OpenLeveling(panel.recipe.profession)
        end
    end)
end

local function Create(parent)
    local panel = CreateFrame("Frame", nil, parent)
    panel:SetHeight(HEIGHT)

    panel.title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    panel.title:SetPoint("TOPLEFT")
    panel.title:SetText(Text("skill_zones.title"))

    panel.gear = CreateGear(panel)
    panel.gear:SetPoint("TOPRIGHT", 0, 1)
    panel.plannerButton = CreatePlannerButton(panel)
    panel.plannerButton:SetPoint("RIGHT", panel.gear, "LEFT", -ICON_BUTTON_GAP, 0)
    panel.mark = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    panel.mark:SetPoint("TOPRIGHT", panel.plannerButton, "TOPLEFT", -ICON_BUTTON_GAP, -1)
    panel.mark:SetText(Config.COLOR_ADDON_MARK .. ns.Constants.ADDON_SHORT_TITLE .. "|r")

    panel.status = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    panel.status:SetPoint("TOPLEFT", 0, STATUS_TOP)
    panel.status:SetJustifyH("LEFT")

    -- the cost of the reagents at the left, the price of what it makes at the right
    panel.cost = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    panel.cost:SetJustifyH("LEFT")
    panel.sale = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    panel.sale:SetJustifyH("RIGHT")

    local bar = CreateFrame("Frame", nil, panel)
    bar:SetPoint("TOPLEFT", 0, BAR_TOP)
    bar:SetPoint("TOPRIGHT", 0, BAR_TOP)
    bar:SetHeight(BAR_HEIGHT)
    panel.bar = bar
    CreateBarFrame(bar)

    panel.zones, panel.dividers, panel.labels = {}, {}, {}
    for _, zone in ipairs(ZONES) do
        local color = Config.SKILL_ZONE_COLORS[zone]
        local texture = bar:CreateTexture(nil, "ARTWORK")
        texture:SetTexture(BAR_TEXTURE)
        texture:SetVertexColor(color[1], color[2], color[3], 1)
        panel.zones[zone] = texture
        local divider = bar:CreateTexture(nil, "ARTWORK", nil, 1)
        divider:SetWidth(1)
        divider:SetPoint("TOP")
        divider:SetPoint("BOTTOM")
        SetColor(divider, { 0, 0, 0, DIVIDER_ALPHA })
        panel.dividers[zone] = divider
        panel.labels[zone] = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    end

    panel.marker = CreateMarker(bar)

    -- the bar has its width only once the page is laid out
    bar:SetScript("OnSizeChanged", function()
        SkillZones.Layout(panel)
    end)
    return panel
end

-- The Track Recipe checkbox of the page, by the names it had in the game's versions.
local function TrackCheckbox(page)
    for _, key in ipairs({ "TrackRecipeCheckbox", "TrackRecipeCheckBox", "TrackRecipeButton" }) do
        local checkbox = page[key]
        if type(checkbox) == "table" then
            return checkbox
        end
    end
    return nil
end

local views = {}                -- [panel] = its scrolling window
local wraps = {}                -- [page] = { scroll, parent, contentHeight } -- the page put into a scroll frame
local failed = {}               -- [page] = true -- it could not be: the window of the block scrolls instead

local function Debug(text)
    if DEBUG_PAGE_SCROLL then
        ns.Utilities.Print("zones: " .. text)
    end
end

-- The scroll bar of the page: the game's own, of a scroll frame of the game over
-- the holder with nothing in it (it cuts nothing: an empty child as tall as the
-- page); its scroll moves the page. At the right edge, from under the star down.
local function CreateBar(holder)
    local proxy = nil
    for _, template in ipairs({ "ScrollFrameTemplate", "UIPanelScrollFrameTemplate" }) do
        local ok, frame = pcall(CreateFrame, "ScrollFrame", nil, holder, template)
        if ok and frame then
            proxy = frame
            break
        end
    end
    proxy = proxy or CreateFrame("ScrollFrame", nil, holder)
    proxy:SetAllPoints(holder)
    local child = CreateFrame("Frame", nil, proxy)
    child:SetSize(1, 1)
    proxy:SetScrollChild(child)
    proxy.child = child
    local bar = proxy.ScrollBar
    if type(bar) == "table" then
        bar:ClearAllPoints()
        bar:SetPoint("TOPRIGHT", holder, "TOPRIGHT", -PAGE_BAR_RIGHT, -PAGE_BAR_TOP)
        bar:SetPoint("BOTTOMRIGHT", holder, "BOTTOMRIGHT", -PAGE_BAR_RIGHT, PAGE_BAR_BOTTOM)
        bar:SetFrameLevel(holder:GetFrameLevel() + PAGE_BAR_LEVEL)
    end
    return proxy
end

-- The window of the block on the scrolling page: only the part of it inside the
-- holder (the window scrolls its block to that part -- a frame of the page cuts
-- well, unlike one around the page); none -- hidden.
local function PlaceBlock(page, wrap)
    local view, blockTop, blockHeight = wrap.view, wrap.blockTop, wrap.blockHeight
    if not (view and blockTop and blockHeight and wrap.blockShown) then return end
    local offset, viewHeight = wrap.offset or 0, wrap.holder:GetHeight() or 0
    local visibleTop = math.max(blockTop, offset)
    local visibleBottom = math.min(blockTop + blockHeight, offset + viewHeight)
    if visibleBottom - visibleTop < 1 then
        view:Hide()
        return
    end
    view:ClearAllPoints()
    view:SetPoint("TOPLEFT", page, "TOPLEFT", SIDE_INSET, -visibleTop)
    -- as wide as the page; room for its scroll bar only when it is there
    local barSpace = (wrap.range or 0) > 1 and ns.UI.SCROLL_AREA_BAR_SPACE or 0
    view:SetPoint("TOPRIGHT", page, "TOPRIGHT", -SIDE_INSET - barSpace, -visibleTop)
    view:SetHeight(visibleBottom - visibleTop)
    view:SetContentHeight(blockHeight, true)
    view:SetVerticalScroll(visibleTop - blockTop)
    view:Show()
end

-- The frames and the lines of the page out of the holder are hidden (by alpha:
-- the game keeps showing and hiding them), the ones back in it shown again.
local function Cut(page, wrap)
    local holder = wrap.holder
    local top, bottom = holder:GetTop(), holder:GetBottom()
    if type(top) ~= "number" or type(bottom) ~= "number" then return end
    wrap.hidden = wrap.hidden or {}
    local hidden = wrap.hidden
    local function Look(element)
        if type(element) ~= "table" or element == wrap.view then return end
        local elementTop, elementBottom = element:GetTop(), element:GetBottom()
        if type(elementTop) ~= "number" or type(elementBottom) ~= "number" then return end
        local isIn = elementTop <= top + CUT_TOLERANCE and elementBottom >= bottom - CUT_TOLERANCE
        if isIn and hidden[element] then
            element:SetAlpha(hidden[element])
            hidden[element] = nil
        elseif not isIn and not hidden[element] then
            hidden[element] = element:GetAlpha() or 1
            element:SetAlpha(0)
        end
    end
    for _, child in ipairs({ page:GetChildren() }) do
        Look(child)
    end
    for _, region in ipairs({ page:GetRegions() }) do
        Look(region)
    end
    PlaceBlock(page, wrap)
end

-- The page at its offset in the holder: its top that much above the holder's top.
local function PlacePage(page, wrap)
    local wasMoving = wrap.isMoving
    wrap.isMoving = true
    page:ClearAllPoints()
    page:SetPoint("TOPLEFT", wrap.holder, "TOPLEFT", 0, wrap.offset or 0)
    wrap.isMoving = wasMoving
    Cut(page, wrap)
end

-- The page as tall as its content, at least as its holder; the bar only when it scrolls.
local function SizePage(page, wrap)
    local holder = wrap.holder
    local viewHeight = holder:GetHeight() or 0
    local pageHeight = math.max(wrap.contentHeight or 0, viewHeight)
    local wasMoving = wrap.isMoving
    wrap.isMoving = true     -- our own size of the page: not taken for the game's
    page:SetWidth(holder:GetWidth() or 0)
    page:SetHeight(pageHeight)
    wrap.isMoving = wasMoving
    local range = math.max(0, pageHeight - viewHeight)
    wrap.range = range
    wrap.offset = math.min(wrap.offset or 0, range)
    local proxy = wrap.proxy
    proxy.child:SetSize(math.max(holder:GetWidth() or 0, 1), math.max(pageHeight, 1))
    if proxy.UpdateScrollChildRect then
        proxy:UpdateScrollChildRect()
    end
    if type(proxy.ScrollBar) == "table" then
        proxy.ScrollBar:SetShown(range > 1)
    end
    PlacePage(page, wrap)
end

-- Scrolls the page to an offset (0 -- its top).
local function ScrollPage(page, wrap, offset)
    wrap.offset = math.max(0, math.min(offset or 0, wrap.range or 0))
    PlacePage(page, wrap)
    if math.abs((wrap.proxy:GetVerticalScroll() or 0) - wrap.offset) >= 0.5 then
        wrap.proxy:SetVerticalScroll(wrap.offset)   -- the bar follows
    end
end

-- The game anchored the page anew: those anchors go to the holder, the page
-- back to its place in it.
local function TakeAnchors(page, wrap)
    if wrap.isMoving then return end
    wrap.isMoving = true
    local holder = wrap.holder
    for index = 1, (page:GetNumPoints() or 0) do
        local point = { page:GetPoint(index) }
        if point[2] ~= holder then
            holder:SetPoint(unpack(point))
        end
    end
    wrap.isMoving = false
    SizePage(page, wrap)
end

-- The page back where it was (its holder did not work).
local function Unwrap(page, reason)
    local wrap = wraps[page]
    wraps[page], failed[page] = nil, true
    Debug("page scroll off (" .. tostring(reason) .. "), the block scrolls on its own")
    if not wrap then return end
    wrap.isMoving = true    -- the hooks do nothing from now on
    local ok, err = pcall(function()
        local holder = wrap.holder
        local points = {}
        for index = 1, (holder:GetNumPoints() or 0) do
            points[index] = { holder:GetPoint(index) }
        end
        page:SetParent(wrap.parent)
        page:ClearAllPoints()
        for _, point in ipairs(points) do
            page:SetPoint(unpack(point))
        end
        page:SetSize(wrap.width, wrap.height)
        for element, alpha in pairs(wrap.hidden or {}) do
            element:SetAlpha(alpha)
        end
        page:Show()
        holder:Hide()
    end)
    if not ok then
        Debug("putting the page back failed: " .. tostring(err))
    end
end

-- The page into a holder in its own place that cuts what is out of it (no scroll
-- frame of the game: a page in one was not drawn), once it has a size; nil -- not
-- (yet) so.
local function Wrap(page)
    if wraps[page] or failed[page] then return wraps[page] end
    if page.IsProtected and page:IsProtected() then
        failed[page] = true
        return nil
    end
    local parent = page:GetParent()
    local count = page:GetNumPoints() or 0
    if type(parent) ~= "table" or type(count) ~= "number" or count == 0 then
        failed[page] = true
        Debug("page scroll off: the page has no parent or anchors")
        return nil
    end
    local width, height = page:GetWidth() or 0, page:GetHeight() or 0
    if width <= 1 or height <= 1 or not page:IsVisible() then return nil end   -- not laid out yet
    local wrap = { parent = parent, width = width, height = height, contentHeight = height, offset = 0, range = 0 }
    wrap.isMoving = true
    local ok, err = pcall(function()
        local holder = CreateFrame("Frame", nil, parent)
        wrap.holder = holder
        wraps[page] = wrap
        -- the page stands by one anchor and a size of its own: the holder takes both
        holder:SetSize(width, height)
        for index = 1, count do
            holder:SetPoint(page:GetPoint(index))
        end
        holder:SetFrameLevel(page:GetFrameLevel())
        -- no cut by the holder: on this window a frame that cuts the page shows nothing
        -- of it (the game's scroll frame too); what is out of the holder is hidden (Cut)
        page:SetParent(holder)
        page:SetSize(width, height)
        wrap.proxy = CreateBar(holder)
        wrap.proxy:HookScript("OnVerticalScroll", function(_, value)
            if math.abs((wrap.offset or 0) - (value or 0)) >= 0.5 then
                ScrollPage(page, wrap, value)
            end
        end)
        wrap.Wheel = function(_, delta)
            if wraps[page] ~= wrap then return end
            ScrollPage(page, wrap, (wrap.offset or 0) - delta * PAGE_WHEEL_STEP)
        end
        holder:EnableMouseWheel(true)
        holder:SetScript("OnMouseWheel", wrap.Wheel)
        wrap.proxy:SetScript("OnMouseWheel", wrap.Wheel)
        page:EnableMouseWheel(true)
        page:HookScript("OnMouseWheel", wrap.Wheel)
        hooksecurefunc(page, "SetPoint", function() TakeAnchors(page, wrap) end)
        -- the game sizing the page (the small window) sizes the holder
        local function TakeSize(_, newWidth, newHeight)
            if wrap.isMoving then return end
            if type(newWidth) == "number" then holder:SetWidth(newWidth) end
            if type(newHeight) == "number" then holder:SetHeight(newHeight) end
            SizePage(page, wrap)
        end
        hooksecurefunc(page, "SetSize", TakeSize)
        hooksecurefunc(page, "SetWidth", function(self, newWidth) TakeSize(self, newWidth, nil) end)
        hooksecurefunc(page, "SetHeight", function(self, newHeight) TakeSize(self, nil, newHeight) end)
        holder:SetScript("OnSizeChanged", function() SizePage(page, wrap) end)
    end)
    wrap.isMoving = false
    if not ok then
        Unwrap(page, err)
        return nil
    end
    PlacePage(page, wrap)
    Debug(string.format("page scroll on (a holder, no cut), the page %.0f x %.0f, anchors %d, the holder %.0f x %.0f, cuts %s",
        width, height, count, wrap.holder:GetWidth() or 0, wrap.holder:GetHeight() or 0,
        tostring(wrap.holder.DoesClipChildren and wrap.holder:DoesClipChildren())))
    -- for the test: how the page and the holder are drawn, once laid out
    C_Timer.After(0.5, function()
        if wraps[page] ~= wrap or not DEBUG_PAGE_SCROLL then return end
        local function Describe(name, frame)
            if type(frame) ~= "table" then
                Debug(name .. ": none")
                return
            end
            local described, text = pcall(function()
                return string.format("%s: visible %s alpha %.2f level %s left %.0f top %.0f %.0f x %.0f parent %s",
                    name, tostring(frame:IsVisible()),
                    frame.GetEffectiveAlpha and frame:GetEffectiveAlpha() or -1,
                    tostring(frame.GetFrameLevel and frame:GetFrameLevel()),
                    frame:GetLeft() or -1, frame:GetTop() or -1, frame:GetWidth() or -1, frame:GetHeight() or -1,
                    tostring(frame:GetParent() == wrap.holder and "holder" or frame:GetParent() == wrap.parent
                        and "page parent" or frame:GetParent() == page and "page" or frame:GetParent()))
            end)
            Debug(described and text or (name .. ": " .. tostring(text)))
        end
        Describe("holder", wrap.holder)
        Describe("page", page)
        Describe("reagents", page.Reagents)
        Debug(string.format("offset %.0f of %.0f, strata %s", wrap.offset or 0, wrap.range or 0,
            tostring(wrap.holder:GetFrameStrata())))
        -- the frames of the window over the page: shown, crossing it, as high or higher
        local keys = {}
        for key, value in pairs(wrap.parent) do
            if type(value) == "table" then keys[value] = tostring(key) end
        end
        local left, top = wrap.holder:GetLeft() or 0, wrap.holder:GetTop() or 0
        local right, bottom = left + (wrap.holder:GetWidth() or 0), top - (wrap.holder:GetHeight() or 0)
        local over = {}
        for _, child in ipairs({ wrap.parent:GetChildren() }) do
            local listed, line = pcall(function()
                if child == wrap.holder or not child:IsVisible() then return nil end
                local cLeft, cTop, cRight, cBottom = child:GetLeft(), child:GetTop(), child:GetRight(), child:GetBottom()
                if not (cLeft and cTop and cRight and cBottom) then return nil end
                if cRight <= left or cLeft >= right or cTop <= bottom or cBottom >= top then return nil end
                return string.format("%s L%s %s %.0fx%.0f", keys[child] or child:GetName() or "?",
                    tostring(child:GetFrameLevel()), tostring(child:GetFrameStrata()), cRight - cLeft, cTop - cBottom)
            end)
            if listed and line then table.insert(over, line) end
        end
        Debug("over the page: " .. (#over > 0 and table.concat(over, "; ") or "nothing"))
    end)
    -- shown and of a size on the next frame, or put back
    C_Timer.After(0, function()
        if wraps[page] ~= wrap then return end
        local holderHeight, pageHeight = wrap.holder:GetHeight() or 0, page:GetHeight() or 0
        if holderHeight <= 1 or pageHeight <= 1 or not page:IsVisible() then
            Unwrap(page, string.format("holder %.0f, page %.0f, visible %s", holderHeight, pageHeight,
                tostring(page:IsVisible())))
        end
    end)
    return wrap
end

-- Whether a frame or a region stands by the bottom of the page (Track Recipe and
-- the like): it moves down with the page, it is not above the block.
local function IsAnchoredToBottom(element, page)
    for index = 1, (element:GetNumPoints() or 0) do
        local _, relativeTo, relativePoint = element:GetPoint(index)
        if (relativeTo == page or relativeTo == nil) and type(relativePoint) == "string"
            and relativePoint:find("BOTTOM") then
            return true
        end
    end
    return false
end

-- How far under the top of the page the lowest element ends (nil -- none known):
-- its shown frames and lines of text, not its backgrounds, not the ones at its
-- bottom, not the window of the block.
local function LowestElementDepth(page, view)
    local top, pageHeight = page:GetTop(), page:GetHeight()
    if type(top) ~= "number" or type(pageHeight) ~= "number" or pageHeight <= 0 then return nil end
    local skip = { [view] = true }
    local checkbox = TrackCheckbox(page)
    if checkbox then skip[checkbox] = true end
    local deepest = nil
    local function Look(element)
        if type(element) ~= "table" or skip[element] or not element:IsShown() then return end
        local bottom, height = element:GetBottom(), element:GetHeight()
        if type(bottom) ~= "number" or type(height) ~= "number" then return end
        if height <= 0 or height >= pageHeight * BIG_ELEMENT_SHARE then return end
        if IsAnchoredToBottom(element, page) then return end
        local depth = top - bottom
        if depth > 0 and (not deepest or depth > deepest) then
            deepest = depth
        end
    end
    for _, child in ipairs({ page:GetChildren() }) do
        Look(child)
    end
    for _, region in ipairs({ page:GetRegions() }) do
        local isText = type(region) == "table" and region.GetObjectType
            and region:GetObjectType() == "FontString" and (region:GetText() or "") ~= ""
        if isText then
            Look(region)
        end
    end
    return deepest
end

-- On a scrolling page: the block under the lowest element, the page as tall as it all.
local function FitOnPage(page, panel, view, wrap, contentHeight)
    local depth = LowestElementDepth(page, view)
    if not depth then return false end
    if wrap.view ~= view then
        wrap.view = view
        view:SetScript("OnMouseWheel", wrap.Wheel)   -- the wheel over the block scrolls the page
    end
    if type(view.ScrollBar) == "table" then
        view.ScrollBar:Hide()
    end
    wrap.blockTop, wrap.blockHeight, wrap.blockShown = depth + ELEMENT_GAP, contentHeight, true
    wrap.contentHeight = wrap.blockTop + contentHeight + BOTTOM_RESERVE
    panel.viewHeight = contentHeight
    SizePage(page, wrap)   -- places the page, cuts it, places the block
    return true
end

-- The window of the block: its bottom above Track Recipe, the scroll bar at its right.
local function AnchorView(view, page)
    view:ClearAllPoints()
    view:SetPoint("LEFT", page, "LEFT", SIDE_INSET, 0)
    view:SetPoint("RIGHT", page, "RIGHT", -SIDE_INSET, 0)   -- room for the scroll bar: Fit, when it is there
    local checkbox = TrackCheckbox(page)
    if checkbox then
        view:SetPoint("BOTTOM", checkbox, "TOP", 0, CHECKBOX_GAP)
    else
        view:SetPoint("BOTTOM", page, "BOTTOM", 0, BOTTOM_OFFSET)
    end
end

-- The bottom of the lowest element of the page above the window (nil -- none
-- known): its shown frames (not its backgrounds, not the window, not Track Recipe)
-- and its lines of text that end above the bottom of the window.
local function LowestElementBottom(page, view)
    local floor, pageHeight = view:GetBottom(), page:GetHeight()
    if type(floor) ~= "number" or type(pageHeight) ~= "number" or pageHeight <= 0 then return nil end
    local skip = { [view] = true }
    local checkbox = TrackCheckbox(page)
    if checkbox then skip[checkbox] = true end
    local lowest = nil
    local function Look(element)
        if type(element) ~= "table" or skip[element] or not element:IsShown() then return end
        local bottom, height = element:GetBottom(), element:GetHeight()
        if type(bottom) ~= "number" or type(height) ~= "number" then return end
        if height <= 0 or height >= pageHeight * BIG_ELEMENT_SHARE or bottom <= floor then return end
        if not lowest or bottom < lowest then
            lowest = bottom
        end
    end
    for _, child in ipairs({ page:GetChildren() }) do
        Look(child)
    end
    for _, region in ipairs({ page:GetRegions() }) do
        local isText = type(region) == "table" and region.GetObjectType
            and region:GetObjectType() == "FontString" and (region:GetText() or "") ~= ""
        if isText then
            Look(region)
        end
    end
    return lowest
end

-- The window from under the lowest element down to Track Recipe, as tall as the
-- block at most; a taller block scrolls in it. No room for even a line -- no window.
local function Fit(page, panel)
    local view = views[panel]
    if not panel.recipeToShow then
        if wraps[page] then
            wraps[page].blockShown = false
        end
        view:Hide()
        return
    end
    local zones = panel.hasZones
    panel.status:SetShown(zones)
    panel.bar:SetShown(zones)
    for _, label in pairs(panel.labels) do
        label:SetShown(zones)
    end
    local pricesTop = zones and PRICES_TOP or PRICES_ONLY_TOP
    panel.cost:ClearAllPoints()
    panel.cost:SetPoint("TOPLEFT", 0, pricesTop)
    panel.sale:ClearAllPoints()
    panel.sale:SetPoint("TOPRIGHT", 0, pricesTop)
    local height = zones and HEIGHT or PRICES_ONLY_HEIGHT
    panel:SetHeight(height)
    local contentHeight = TEST_TOP_PADDING + height

    local wrap = Wrap(page)
    if wrap and FitOnPage(page, panel, view, wrap, contentHeight) then
        if zones then
            SkillZones.Layout(panel)
        end
        return
    end
    AnchorView(view, page)
    local lowest = LowestElementBottom(page, view)
    local room = lowest and (lowest - ELEMENT_GAP - view:GetBottom()) or contentHeight
    if room < MIN_VIEW_HEIGHT then
        panel.viewHeight = false
        view:Hide()
        return
    end
    panel.viewHeight = math.min(contentHeight, room)
    local scrolls = contentHeight > panel.viewHeight + 1
    view:SetPoint("RIGHT", page, "RIGHT", -SIDE_INSET - (scrolls and ns.UI.SCROLL_AREA_BAR_SPACE or 0), 0)
    view:SetHeight(panel.viewHeight)
    view:SetContentHeight(contentHeight, true)
    if type(view.ScrollBar) == "table" then
        view.ScrollBar:SetShown(scrolls)
    end
    view:Show()
    if zones then
        SkillZones.Layout(panel)
    end
end

function SkillZones.Attach(page)
    if panels[page] then return panels[page] end
    local view = ns.UI.ScrollArea(page)
    AnchorView(view, page)
    local panel = Create(view.content)
    panel:SetPoint("TOPLEFT", view.content, "TOPLEFT", 0, -TEST_TOP_PADDING)
    panel:SetPoint("TOPRIGHT", view.content, "TOPRIGHT", 0, -TEST_TOP_PADDING)
    if TEST_TOP_PADDING > 0 then
        local strip = view.content:CreateTexture(nil, "BACKGROUND")
        strip:SetColorTexture(unpack(TEST_PADDING_COLOR))
        strip:SetPoint("TOPLEFT")
        strip:SetPoint("TOPRIGHT")
        strip:SetHeight(TEST_TOP_PADDING)
    end
    views[panel] = view
    view:Hide()
    panels[page] = panel
    return panel
end
SkillZones.Fit, SkillZones.views, SkillZones.wraps = Fit, views, wraps   -- for the test

-- The skill of the character in the profession of a recipe, or nil.
local function Skill(profession)
    local skill = ns.GameData.ProfessionSkill(profession)
    if skill then return skill end
    local api = C_TradeSkillUI
    if api and api.GetProfessionInfoBySkillLineID then
        local ok, info = pcall(api.GetProfessionInfoBySkillLineID, profession)
        info = ok and ns.Utilities.Open(info)
        local skill = type(info) == "table" and ns.Utilities.Open(info.skillLevel)
        if type(skill) == "number" and skill > 0 then
            return skill
        end
    end
    return nil
end

-- The status line: the zone the skill is in and the chance of a skill point
-- there (orange 100%, gray 0%).
function SkillZones.StatusText(zone)
    if zone.zone == "locked" then
        return Config.COLOR_HINT .. Text("skill_zones.locked", zone.learn) .. "|r"
    end
    return Hex(zone.zone) .. Text("skill_zones.zone_" .. zone.zone) .. "|r  "
        .. Text("skill_zones.chance", math.floor(zone.chance * 100 + 0.5))
end

-- Places the zones, the levels and the marker by the width of the bar.
function SkillZones.Layout(panel)
    local recipe, skill = panel.recipe, panel.skill
    if not recipe or not skill then return end
    local width = panel.bar:GetWidth()
    if not width or width <= 0 then return end
    local levels = ns.SkillRange.Levels(recipe)
    local current = ns.SkillRange.Zone(recipe, skill).zone
    local finish = levels.gray + math.max((levels.gray - levels.learn) * GRAY_TAIL / (1 - GRAY_TAIL), MIN_GRAY_TAIL)
    local function X(level)
        local share = (level - levels.learn) / math.max(finish - levels.learn, 1)
        return math.floor(math.max(0, math.min(1, share)) * width + 0.5)
    end
    local edges = {
        orange = { levels.learn, levels.yellow },
        yellow = { levels.yellow, levels.green },
        green = { levels.green, levels.gray },
        gray = { levels.gray, finish },
    }
    local labelRight = -LABEL_GAP
    for index, zone in ipairs(ZONES) do
        local left, right = X(edges[zone][1]), X(edges[zone][2])
        local hasWidth = right - left >= 1
        local texture = panel.zones[zone]
        texture:ClearAllPoints()
        texture:SetPoint("TOPLEFT", panel.bar, "TOPLEFT", left, 0)
        texture:SetPoint("BOTTOMLEFT", panel.bar, "BOTTOMLEFT", left, 0)
        texture:SetWidth(math.max(right - left, 1))
        texture:SetShown(hasWidth)
        texture:SetAlpha((zone == current) and 1 or DIM_ALPHA)
        -- a dark line between two zones
        local divider = panel.dividers[zone]
        divider:ClearAllPoints()
        divider:SetPoint("TOP", panel.bar, "TOPLEFT", left, 0)
        divider:SetPoint("BOTTOM", panel.bar, "BOTTOMLEFT", left, 0)
        divider:SetShown(index > 1 and hasWidth)
        -- the level where the zone starts, under its edge; none for an empty
        -- zone, pushed right of the one before
        local label = panel.labels[zone]
        label:SetText(Hex(zone) .. edges[zone][1] .. "|r")
        label:SetShown(hasWidth)
        if hasWidth then
            local labelWidth = label:GetStringWidth() or 0
            local x = math.max(left - labelWidth / 2, labelRight + LABEL_GAP, 0)
            x = math.min(x, width - labelWidth)
            label:ClearAllPoints()
            label:SetPoint("TOPLEFT", panel.bar, "BOTTOMLEFT", x, LABEL_TOP)
            labelRight = x + labelWidth
        end
    end
    panel.marker:ClearAllPoints()
    panel.marker:SetPoint("CENTER", panel.bar, "LEFT", X(skill), 0)
end

-- A recipe the base lacks, as the game gives it: { item, count, reagents }, or nil.
local function GameRecipe(spellID)
    local read = ns.Services.RecipeScan and ns.Services.RecipeScan.ReadRecipe
    local scan = read and C_TradeSkillUI and C_TradeSkillUI.GetRecipeSchematic and read(spellID)
    if not scan then return nil end
    local reagents = {}
    for i = 1, #scan.reagents, 2 do
        table.insert(reagents, { scan.reagents[i], scan.reagents[i + 1] })
    end
    return { spellID = spellID, item = scan.item, count = scan.count or 1, reagents = reagents,
             profession = scan.profession }
end

local function PriceText(copper)
    return ns.Utilities.Money(copper)
end

-- The cost of the reagents for one craft by the auction scan;
-- "+ ?" for partial costs unless markPartialCost is false, "no price" when none has.
function SkillZones.CostValueText(evaluation, markPartialCost)
    if evaluation.missing > 0 and evaluation.cost == 0 then
        return Config.COLOR_HINT .. Text("skill_zones.no_price") .. "|r"
    end
    local value = PriceText(evaluation.cost)
    if evaluation.missing > 0 and markPartialCost ~= false then
        value = value .. Config.COLOR_HINT .. " + ?|r"
    end
    return value
end

-- "Sale: 2g 05s 00c" -- what one craft makes, by the auction scan; "" for an
-- enchant (it makes no item).
function SkillZones.SaleText(evaluation)
    if not evaluation.recipe.item then return "" end
    local value = evaluation.sale and PriceText(evaluation.sale)
        or (Config.COLOR_HINT .. Text("skill_zones.no_price") .. "|r")
    return Config.COLOR_HINT .. Text("skill_zones.sale") .. "|r " .. value
end

-- Shows the zones and the prices of a recipe (spell id) on the page, or hides them.
function SkillZones.Show(page, spellID)
    local panel = panels[page]
    if not panel then return end
    panel.spellID = spellID
    local recipe = spellID and ns.db.settings.showSkillZones
        and (ns.Dataflows.RecipeIndex.Get(spellID) or GameRecipe(spellID))
    if not recipe then
        panel.recipe, panel.recipeToShow = nil, nil
        views[panel]:Hide()
        return
    end
    local skill = ns.SkillRange.Levels(recipe) and recipe.profession and Skill(recipe.profession)
    local hasZones = skill ~= nil
    panel.recipe, panel.skill, panel.hasZones = hasZones and recipe or nil, skill, hasZones
    panel.recipeToShow = recipe
    if hasZones then
        panel.status:SetText(SkillZones.StatusText(ns.SkillRange.Zone(recipe, skill)))
    end
    local evaluation = ns.Dataflows.CraftPlanner.Evaluate(recipe)
    local cost = SkillZones.CostValueText(evaluation)
    panel.cost:SetText(Config.COLOR_HINT .. Text("skill_zones.materials") .. "|r " .. cost)
    panel.sale:SetText(SkillZones.SaleText(evaluation))
    views[panel]:SetVerticalScroll(0)   -- a new recipe: the window and the page from their top
    if wraps[page] then
        ScrollPage(page, wraps[page], 0)
    end
    Fit(page, panel)
    -- the page is laid out after Init, other addons write their lines later: the room again
    for _, delay in ipairs(REFIT_DELAYS) do
        C_Timer.After(delay, function()
            if panel.recipeToShow == recipe then
                Fit(page, panel)
            end
        end)
    end
end

-- Again for the same recipes: the skill went up, the setting changed.
function SkillZones.RefreshAll()
    for page, panel in pairs(panels) do
        SkillZones.Show(page, panel.spellID)
    end
end
end)
