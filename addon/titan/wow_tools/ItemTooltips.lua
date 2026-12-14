-- One row per hover: equipped items first, hovered item last. Only the row moves sides.
local style = WoWTools.modules.character_info.panelStyle
local hover
local savedInsets
local unclamped = {}
local watchedButtons = setmetatable({}, {__mode="k"})

local function ReadNumber(value)
    if not (issecretvalue and issecretvalue(value)) and type(value) == "number" then return value end
end

-- Only the hovered item is constrained to screen coordinates. Independent
-- screen clamps would push an equipped item back over its neighbour.
local function ClampMain(left, right, top, bottom)
    local l, r, t, b = GameTooltip:GetClampRectInsets()
    if math.abs(left - l) > 0.01 or math.abs(right - r) > 0.01
        or math.abs(top - t) > 0.01 or math.abs(bottom - b) > 0.01 then
        savedInsets = savedInsets or {l, r, t, b}
        GameTooltip:SetClampRectInsets(left, right, top, bottom)
    end
end

local function RestoreFrames()
    if savedInsets and not GameTooltip:IsForbidden() then GameTooltip:SetClampRectInsets(unpack(savedInsets)) end
    savedInsets = nil
    for frame in pairs(unclamped) do
        if not frame:IsForbidden() then frame:SetClampedToScreen(true) end
        unclamped[frame] = nil
    end
end

local function Reset()
    hover = nil
    RestoreFrames()
end

local function PositionPanelTooltip(x, y, scale)
    GameTooltip:ClearAllPoints()
    GameTooltip:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x / scale, y / scale)
end

local function Measure(frame)
    local scale = ReadNumber(frame:GetEffectiveScale())
    local w, h = ReadNumber(frame:GetWidth()), ReadNumber(frame:GetHeight())
    if not scale or scale <= 0 or not w or not h or w <= 0 or h <= 0 then return end
    local inset = frame == GameTooltip and savedInsets and savedInsets[3] or select(3, frame:GetClampRectInsets())
    local header = inset * scale
    local label = frame.CompareHeader
    if label and label:IsShown() then
        header = math.max(header, label:GetHeight() * label:GetEffectiveScale())
    end
    return {frame=frame, width=w * scale, height=h * scale, header=header, scale=scale}
end

-- Pin the junction between the two items. Their outer edges can grow as
-- addons append lines. Reserve the largest extents seen during this hover
-- so a partial rebuild cannot move the row back towards the cursor.
local function PositionRow(current, main)
    local row = current.fixed
    local left = 0
    for _, box in ipairs(row.items) do left = left + box.width + row.gap end
    local total = left + row.mainWidth
    local margin = math.max(0, math.min(row.gap, (row.width - total) / 2))
    if not row.x then
        local roomRight = row.width - margin - current.x - row.offset
        local roomLeft = current.x - row.offset - margin
        local right = total <= roomRight or (total > roomLeft and roomRight >= roomLeft)
        row.x = right and current.x + row.offset + left or current.x - row.offset - row.mainWidth
        row.y = current.y - row.offset
    end
    -- When neither side fits, move the entire row inwards at native size.
    -- For a row wider than the screen, keep the hovered item visible.
    row.x = math.min(row.width - margin - row.mainWidth, math.max(margin + left, row.x))
    row.y = math.min(row.height - row.gap - row.header, math.max(row.gap + row.tallest, row.y))
    local scale = main.scale
    ClampMain(-row.x / scale, (row.width - row.x - main.width) / scale,
        (row.height - row.y) / scale, (main.height - row.y) / scale)
end

local function ApplyAnchor(frame, anchor)
    if frame:GetNumPoints() == 1 then
        local point, relative, target, x, y = frame:GetPoint(1)
        if point == anchor.point and relative == anchor.relative and target == anchor.target
            and ReadNumber(x) and ReadNumber(y) and math.abs(x - anchor.x) < 0.01
            and math.abs(y - anchor.y) < 0.01 then return end
    end
    frame:ClearAllPoints()
    frame:SetPoint(anchor.point, anchor.relative, anchor.target, anchor.x, anchor.y)
end

local function EndIcon(owner)
    if hover and hover.owner == owner then Reset() end
end

local function WatchIcon(current)
    current.icon = true
    local owner = current.owner
    if not watchedButtons[owner] then
        owner:HookScript("OnLeave", EndIcon)
        owner:HookScript("OnHide", EndIcon)
        watchedButtons[owner] = true
    end
end

local function ItemID()
    local _, link = GameTooltip:GetItem()
    if issecretvalue and issecretvalue(link) then return end
    if type(link) == "string" then return tonumber(link:match("item:(%d+)")) end
end

local function IsReward(owner)
    if issecretvalue and (issecretvalue(owner.objectType) or issecretvalue(owner.type)) then return false end
    return owner.objectType == "item" and (owner.type == "reward" or owner.type == "choice")
end

local function IsComparison(frame)
    return not frame:IsForbidden() and frame:IsShown() and frame:IsOwned(GameTooltip)
end

-- Anchor the right edge of each equipped tooltip to the left edge of the
-- next one, ending at GameTooltip. The gap follows the child's UI units.
local function BindEquipped(row)
    if row.binding then return end
    row.binding = true
    local neighbour = GameTooltip
    for i = #row.items, 1, -1 do
        local frame = row.items[i].frame
        if IsComparison(frame) then
            if frame:IsClampedToScreen() then
                unclamped[frame] = true
                frame:SetClampedToScreen(false)
            end
            ApplyAnchor(frame, {point="TOPRIGHT", relative=neighbour, target="TOPLEFT",
                x=-row.gap / row.items[i].scale, y=0})
            neighbour = frame
        end
    end
    row.binding = nil
end

-- The client may replace our points after the comparison callback. Repair
-- the link only, keeping the cursor snapshot and the row position intact.
local function OnComparisonPoint(frame, point, relative)
    local row = hover and hover.fixed
    if not row or row.binding or row.updating or not row[frame] or GameTooltip:IsForbidden()
        or not GameTooltip:IsOwned(hover.owner) or not IsComparison(frame) then return end
    if issecretvalue and (issecretvalue(point) or issecretvalue(relative)) then return end
    -- Blizzard first sets TOP, then attaches each column. Never reverse a
    -- partially built pair: wait for the final inter-tooltip point.
    if point == "TOP" then return end
    if relative == GameTooltip then
        if #row.items ~= 1 then return end
        for _, other in ipairs(GameTooltip.shoppingTooltips) do
            if other ~= frame and IsComparison(other) then return end
        end
    elseif not row[relative] or (point ~= "TOPLEFT" and point ~= "TOPRIGHT") then
        return
    end
    BindEquipped(row)
end

local function BindRow(current, bind)
    local row = current.fixed
    if row.updating or row.binding or GameTooltip:IsForbidden()
        or not GameTooltip:IsOwned(current.owner) then return end
    -- QuestInfo can request comparisons before GameTooltip:Show(). Its
    -- refresh just cleared every child point, even for the same item.
    local main = GameTooltip:IsShown() and Measure(GameTooltip)
    if not main then
        if bind then BindEquipped(row) end
        return
    end
    row.updating = true
    row.mainWidth = math.max(row.mainWidth, main.width)
    row.header = math.max(row.header, main.header)
    row.tallest = math.max(row.tallest, main.height)
    for _, box in ipairs(row.items) do
        local measured = IsComparison(box.frame) and Measure(box.frame)
        if measured then
            box.width = math.max(box.width, measured.width)
            box.scale = measured.scale
            row.header = math.max(row.header, measured.header)
            row.tallest = math.max(row.tallest, measured.height)
        end
    end
    if bind then BindEquipped(row) end
    PositionRow(current, main)
    if current.panel then
        ApplyAnchor(GameTooltip, {point="TOPLEFT", relative=UIParent, target="BOTTOMLEFT",
            x=row.x / main.scale, y=row.y / main.scale})
    end
    row.updating = nil
end

local function Layout(current)
    if current.fixed or GameTooltip:IsForbidden() or not GameTooltip:IsShown()
        or not GameTooltip:IsOwned(current.owner) then return end
    local items = {}
    for _, frame in ipairs(GameTooltip.shoppingTooltips) do
        if IsComparison(frame) then
            local box = Measure(frame)
            if not box then return end
            items[#items + 1] = box
        end
    end
    if #items == 0 and not current.panel then return end
    local main = Measure(GameTooltip)
    if not main then return end
    local uiScale = UIParent:GetEffectiveScale()
    current.fixed = {
        items=items, mainWidth=main.width, tallest=main.height, header=main.header,
        width=UIParent:GetWidth() * uiScale, height=UIParent:GetHeight() * uiScale,
        gap=8 * uiScale, offset=14 * uiScale,
    }
    for _, box in ipairs(items) do current.fixed[box.frame] = box end
    BindRow(current, true)
end

-- Retry only if the client has not supplied visible, measurable frames yet.
local function QueueLayout()
    local current = hover
    if not current or current.building or current.fixed or current.pending then return end
    current.pending = true
    C_Timer.After(0, function()
        if hover ~= current then return end
        if not current.fixed then Layout(current) end
        current.pending = nil
    end)
end

-- Place a complete native row before the first paint. Deferring every
-- comparison would briefly expose Blizzard's opposite column order.
local function ShowRow(current)
    if not current or current.building then return end
    if current.fixed then
        BindRow(current, true)
    else
        Layout(current)
        if not current.fixed then QueueLayout() end
    end
end

local function OnComparison()
    if GameTooltip:IsForbidden() then return end
    local owner = GameTooltip:GetOwner()
    if (issecretvalue and issecretvalue(owner)) or not owner then return end
    if hover and hover.owner ~= owner then Reset() end
    if owner.IsForbidden and owner:IsForbidden() then return end
    if not hover or not hover.panel then
        local id = ItemID()
        if hover and id and hover.id and hover.id ~= id then Reset() end
        if not hover then
            local x, y = GetCursorPosition()
            hover = {owner=owner, x=x, y=y}
            if IsReward(owner) or (owner.IsObjectType and owner:IsObjectType("Button")) then WatchIcon(hover) end
        end
        if id then hover.id = id end
    end

    if hover.fixed then
        -- A newly enabled comparison can add a column to a single-item
        -- tooltip. Retain the original cursor even when that group changes.
        for _, frame in ipairs(GameTooltip.shoppingTooltips) do
            if not hover.fixed[frame] and IsComparison(frame) then
                hover.fixed = nil
                RestoreFrames()
                break
            end
        end
    end
    ShowRow(hover)
    -- TitanBistooltip optionally replaces comparison points in a zero-delay
    -- OnShow callback. Repair only the links, never recompute the cursor side.
    local db = TitanBistooltipAddon and TitanBistooltipAddon.db
    local row = hover and hover.fixed
    if row and not row.recheck and db and db.global and db.global.smart_position then
        row.recheck = true
        C_Timer.After(0, function()
            row.recheck = nil
            if hover and hover.fixed == row and not GameTooltip:IsForbidden()
                and GameTooltip:IsShown() and GameTooltip:IsOwned(hover.owner) then BindEquipped(row) end
        end)
    end
end

local function OnResize()
    if hover and hover.fixed then BindRow(hover, false) else QueueLayout() end
end

GameTooltip:HookScript("OnHide", function()
    -- Buttons rebuild the same item through temporary hides. Chat links and
    -- other owners lack a button leave event for each individual item.
    if hover and not hover.icon then Reset() end
end)
GameTooltip:HookScript("OnShow", function()
    if not hover or GameTooltip:IsForbidden() then return end
    if not GameTooltip:IsOwned(hover.owner) then Reset()
    else ShowRow(hover) end
end)
GameTooltip:HookScript("OnSizeChanged", OnResize)
for _, frame in ipairs(GameTooltip.shoppingTooltips) do
    hooksecurefunc(frame, "SetPoint", OnComparisonPoint)
    frame:HookScript("OnShow", function(tip)
        -- A frame can receive its final point while still hidden.
        local row = hover and hover.fixed
        if row and row[tip] and #row.items == 1 and not tip:IsForbidden() and tip:GetNumPoints() > 0 then
            BindRow(hover, true)
        else
            OnResize()
        end
    end)
    frame:HookScript("OnSizeChanged", OnResize)
    frame:HookScript("OnHide", QueueLayout)
end

hooksecurefunc("GameTooltip_ShowCompareItem", function(tooltip, anchorFrame)
    if tooltip and tooltip ~= GameTooltip then return end
    local anchor = anchorFrame or GameTooltip.overrideComparisonAnchorFrame
    if not anchor or anchor == GameTooltip then
        OnComparison()
    end
end)

function style.BeginItemTooltip(owner)
    if GameTooltip:IsForbidden() then return nil end
    local item = owner.item or owner.entry
    local key = item and (item.link or item.id or item.recipeID or item.name)
    local sameIcon = hover and hover.panel and hover.owner == owner and hover.key == key
    if sameIcon and GameTooltip:IsOwned(owner) then return GameTooltip end
    if not sameIcon then
        Reset()
        local x, y = GetCursorPosition()
        hover = {owner=owner, key=key, x=x, y=y, panel=true}
        WatchIcon(hover)
    end
    hover.building = true
    GameTooltip:SetOwner(owner, "ANCHOR_NONE")
    local row = hover.fixed or hover
    PositionPanelTooltip(row.x, row.y, GameTooltip:GetEffectiveScale())
    return GameTooltip
end

function style.ShowItemTooltip()
    GameTooltip:Show()
    if hover and hover.panel then
        hover.building = nil
        ShowRow(hover)
    end
end
