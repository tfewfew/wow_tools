-- One row per hover: equipped items first, hovered item last. Only the row moves sides.
local style = WoWTools.modules.character_info.panelStyle
local hover
local savedInsets, savedScales = {}, {}
local watchedButtons = setmetatable({}, {__mode="k"})

local function ReadNumber(value)
    if not (issecretvalue and issecretvalue(value)) and type(value) == "number" then return value end
end

local function RestoreInsets(frame)
    local original = savedInsets[frame]
    if not original then return end
    if not frame:IsForbidden() then frame:SetClampRectInsets(unpack(original)) end
    savedInsets[frame] = nil
end

local function Clamp(frame, left, right, top, bottom)
    local l, r, t, b = frame:GetClampRectInsets()
    if math.abs(left - l) > 0.01 or math.abs(right - r) > 0.01
        or math.abs(top - t) > 0.01 or math.abs(bottom - b) > 0.01 then
        savedInsets[frame] = savedInsets[frame] or {l, r, t, b}
        frame:SetClampRectInsets(left, right, top, bottom)
    end
end

local function RestoreScale(frame)
    if savedScales[frame] then
        if not frame:IsForbidden() then frame:SetScale(savedScales[frame]) end
        savedScales[frame] = nil
    end
end

local function RestoreFrames()
    for frame in pairs(savedInsets) do RestoreInsets(frame) end
    for frame in pairs(savedScales) do RestoreScale(frame) end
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
    local header = select(3, frame:GetClampRectInsets()) * scale
    local label = frame.CompareHeader
    if label and label:IsShown() then
        header = math.max(header, label:GetHeight() * label:GetEffectiveScale())
    end
    return {frame=frame, width=w * scale, height=h * scale, header=header, scale=scale}
end

-- Work in physical pixels using the cursor captured at the start of this
-- hover. Side selection determines the row's origin, never its column order.
local function PlaceRow(current, boxes)
    local uiScale = UIParent:GetEffectiveScale()
    local width, height = UIParent:GetWidth() * uiScale, UIParent:GetHeight() * uiScale
    local margin, offset, gap = 8 * uiScale, 14 * uiScale, 8 * uiScale
    local gaps = (#boxes - 1) * gap
    local total, tallest, header = 0, 0, 0
    for _, box in ipairs(boxes) do
        total = total + box.width
        tallest = math.max(tallest, box.height)
        header = math.max(header, box.header)
    end
    local roomRight = width - margin - current.x - offset
    local roomLeft = current.x - offset - margin
    local right = total + gaps <= roomRight or (total + gaps > roomLeft and roomRight >= roomLeft)
    local room = right and roomRight or roomLeft
    local factor = math.min(1, (room - gaps) / total, (height - 2 * margin) / (tallest + header))
    if factor <= 0 then return end
    local rowWidth = total * factor + gaps
    local x = right and current.x + offset or current.x - offset - rowWidth
    local top = math.min(height - margin - header * factor, math.max(margin + tallest * factor, current.y - offset))
    local row = {width=width, height=height, margin=margin}
    for _, box in ipairs(boxes) do
        local column = box.width * factor
        -- The last column may grow into unused space, but never across the pointer.
        local available = right and box.frame == GameTooltip and column + math.max(0, room - rowWidth) or column
        row[box.frame] = {x=x, y=top, room=available, limit=box.scale * factor}
        x = x + column + gap
    end
    return row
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

-- The client can clear points and resize a tooltip on every UpdateTooltip.
-- Only translate the stored top-left into frame units. Neither the cursor
-- nor the changing bounds of a sibling can affect this position.
local function HoldPosition(current, frame, bind)
    local fixed = current.fixed
    local pos = fixed and fixed[frame]
    if not pos or frame:IsForbidden() or not frame:IsShown() then return end
    if frame ~= GameTooltip and not frame:IsOwned(GameTooltip) then return end
    local scale = ReadNumber(frame:GetEffectiveScale())
    local w, h = ReadNumber(frame:GetWidth()), ReadNumber(frame:GetHeight())
    if not scale or scale <= 0 or not w or not h or w <= 0 or h <= 0 then return end
    -- Late addon lines can grow past the next column. Fit only this frame
    -- inside the existing space and keep that scale through partial rebuilds.
    local limit = math.min(pos.room / w, (pos.y - fixed.margin) / h, pos.limit)
    if limit > 0 and scale > limit + 0.0001 then
        local actual = ReadNumber(frame:GetScale())
        if not actual or actual <= 0 then return end
        savedScales[frame] = savedScales[frame] or actual
        pos.limit = limit
        frame:SetScale(actual * limit / scale)
        scale = limit
    end
    local x, y = pos.x / scale, pos.y / scale
    Clamp(frame, -x, (fixed.width - pos.x) / scale - w, (fixed.height - pos.y) / scale, h - y)
    if bind and (frame ~= GameTooltip or current.panel) then
        ApplyAnchor(frame, {point="TOPLEFT", relative=UIParent, target="BOTTOMLEFT", x=x, y=y})
    end
end

local function BindRow(current)
    HoldPosition(current, GameTooltip, true)
    for _, frame in ipairs(GameTooltip.shoppingTooltips) do
        HoldPosition(current, frame, true)
    end
end

local function Layout(current)
    if current.fixed or GameTooltip:IsForbidden() or not GameTooltip:IsShown()
        or not GameTooltip:IsOwned(current.owner) then return end

    local boxes = {}
    -- ShoppingTooltip1/2 contain the equipped items on both clients.
    for _, frame in ipairs(GameTooltip.shoppingTooltips) do
        if not frame:IsForbidden() and frame:IsShown() and frame:IsOwned(GameTooltip) then
            local box = Measure(frame)
            if not box then return end
            boxes[#boxes + 1] = box
        end
    end
    if #boxes == 0 and not current.panel then return end
    local main = Measure(GameTooltip)
    if not main then return end
    boxes[#boxes + 1] = main
    current.fixed = PlaceRow(current, boxes)
    if current.fixed then BindRow(current) end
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
        BindRow(current)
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
            if not hover.fixed[frame] and not frame:IsForbidden() and frame:IsShown() and frame:IsOwned(GameTooltip) then
                hover.fixed = nil
                RestoreFrames()
                break
            end
        end
    end
    ShowRow(hover)
end

local function OnResize(frame)
    if hover and hover.fixed then
        if not GameTooltip:IsForbidden() and GameTooltip:IsOwned(hover.owner) then
            HoldPosition(hover, frame, false)
        end
        return
    end
    QueueLayout()
end

GameTooltip:HookScript("OnHide", function()
    -- Buttons rebuild the same item through temporary hides. Chat links and
    -- other owners lack a button leave event for each individual item.
    if hover and not hover.icon then Reset() end
end)
GameTooltip:HookScript("OnShow", function()
    if not hover or GameTooltip:IsForbidden() then return end
    if not GameTooltip:IsOwned(hover.owner) then Reset()
    elseif hover.fixed then OnResize(GameTooltip)
    else ShowRow(hover) end
end)
GameTooltip:HookScript("OnSizeChanged", OnResize)
for _, frame in ipairs(GameTooltip.shoppingTooltips) do
    frame:HookScript("OnShow", OnResize)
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
    if hover.fixed then
        HoldPosition(hover, GameTooltip, true)
    else
        PositionPanelTooltip(hover.x, hover.y, GameTooltip:GetEffectiveScale())
    end
    return GameTooltip
end

function style.ShowItemTooltip()
    GameTooltip:Show()
    if hover and hover.panel then
        hover.building = nil
        ShowRow(hover)
    end
end
