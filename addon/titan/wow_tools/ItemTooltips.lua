-- Item buttons keep one placement per hover. Other owners retain their native anchors.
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
    top, bottom = top or t, bottom or b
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

local function Reset()
    hover = nil
    for frame in pairs(savedInsets) do RestoreInsets(frame) end
    for frame in pairs(savedScales) do RestoreScale(frame) end
end

local function PositionPanelTooltip(x, y, scale)
    GameTooltip:ClearAllPoints()
    GameTooltip:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x / scale, y / scale)
end

local function RowTop(preferred, main, boxes, factor, screen)
    local scale, margin = main.scale, screen.margin
    local tallest = GameTooltip:GetHeight() * scale
    local header = math.max(margin, select(3, GameTooltip:GetClampRectInsets()) * scale)
    for _, box in ipairs(boxes) do
        local label = box.frame.CompareHeader
        tallest = math.max(tallest, box.frame:GetHeight() * box.scale * factor)
        header = math.max(header, select(3, box.frame:GetClampRectInsets()) * box.scale * factor)
        if label and label:IsShown() then
            header = math.max(header, margin + label:GetHeight() * label:GetEffectiveScale())
        end
    end
    return math.min(screen.height - header, math.max(margin + tallest, preferred))
end

local function PositionPanel(current, main, needed, screen)
    local row = main.width + needed
    local margin, gap = screen.margin, screen.gap
    local roomRight, roomLeft = screen.width - margin - current.x - gap, current.x - margin - gap
    local right = row <= roomRight or (row > roomLeft and roomRight >= roomLeft)
    local left = right and current.x + gap or current.x - gap - row
    left = math.max(margin, math.min(screen.width - margin - row, left))
    return right, right and left or left + needed, current.y - gap
end

local function ReserveComparisonSide(current, needed, scale, screen)
    local margin = screen.margin
    local left, edge = ReadNumber(GameTooltip:GetLeft()), ReadNumber(GameTooltip:GetRight())
    if not left or not edge then return end
    local roomLeft, roomRight = left * scale - margin, screen.width - edge * scale - margin
    local anchor = GameTooltip:GetAnchorType() or ""
    -- Keep a fitting side through native refreshes, including subpixel rounding at the edge.
    local right = current.right
    if right == nil then
        if anchor:find("RIGHT", 1, true) then right = true
        elseif anchor:find("LEFT", 1, true) then right = false
        else right = roomRight >= roomLeft end
    end
    local room = right and roomRight or roomLeft
    local other = right and roomLeft or roomRight
    if needed > room + 1 and other > room + 1 then right = not right end

    if savedInsets[GameTooltip] or needed > math.max(roomLeft, roomRight) then
        local insets = savedInsets[GameTooltip] or {GameTooltip:GetClampRectInsets()}
        local inset = (needed + margin) / scale
        Clamp(GameTooltip, right and insets[1] or math.min(insets[1], -inset),
            right and math.max(insets[2], inset) or insets[2])
    end
    return right
end

-- Use physical pixels throughout. A previous pass may already have shrunk this comparison.
local function Measure(frame)
    local scale, width = ReadNumber(frame:GetEffectiveScale()), ReadNumber(frame:GetWidth())
    if not scale or scale <= 0 or not width or width <= 0 then return end
    local actual = ReadNumber(frame:GetScale())
    if not actual or actual <= 0 then return end
    local original = savedScales[frame] or actual
    scale = scale * original / actual
    return {frame=frame, scale=scale, original=original, width=width * scale}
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

-- Read the origin once. QuestInfo's ANCHOR_RIGHT may already have been
-- displaced by the native comparison, so use the reward button itself.
local function PositionIcon(current, main, needed, screen)
    if current.x then return PositionPanel(current, main, needed, screen) end
    local owner = current.owner
    if owner.IsForbidden and owner:IsForbidden() then return end
    local x, scale
    if current.reward then
        x, scale = ReadNumber(owner:GetRight()), ReadNumber(owner:GetEffectiveScale())
    else
        x, scale = ReadNumber(GameTooltip:GetLeft()), main.scale
    end
    local top = ReadNumber(GameTooltip:GetTop())
    if not x or not scale or not top then return end
    local margin, limit = screen.margin, screen.width - screen.margin - main.width
    x = math.max(margin, math.min(math.floor(x * scale + 0.5), limit))
    local roomLeft, roomRight = x - margin, limit - x
    local anchor = GameTooltip:GetAnchorType() or ""
    local right = current.reward or not anchor:find("LEFT", 1, true)
    if needed > (right and roomRight or roomLeft) then right = roomRight >= roomLeft end
    x = right and math.min(x, limit - needed) or math.max(x, margin + needed)
    return right, x, top * main.scale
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
    local limit = math.min(pos.room / w, (pos.y - fixed.margin) / h, pos.limit or scale)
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
    if bind and (frame ~= GameTooltip or current.x) then
        ApplyAnchor(frame, {point="TOPLEFT", relative=UIParent, target="BOTTOMLEFT", x=x, y=y})
    end
end

local function Layout(current)
    if not current or current.fixed then return end
    if GameTooltip:IsForbidden() or not GameTooltip:IsShown() or not GameTooltip:IsOwned(current.owner) then
        if not current.icon then Reset() end
        return
    end

    local main = Measure(GameTooltip)
    if not main then return end
    local uiScale = UIParent:GetEffectiveScale()
    local screen = {
        width=UIParent:GetWidth() * uiScale, height=UIParent:GetHeight() * uiScale,
        margin=8 * uiScale, gap=(current.x and 14 or 8) * uiScale,
    }
    local boxes, total = {}, 0
    for _, frame in ipairs(GameTooltip.shoppingTooltips) do
        if not frame:IsForbidden() and frame:IsShown() and frame:IsOwned(GameTooltip) then
            local box = Measure(frame)
            if not box then return end
            boxes[#boxes + 1] = box
            total = total + box.width
        else
            RestoreScale(frame)
        end
    end
    local count = #boxes
    if count == 0 and not current.x then
        if not current.icon then Reset() end
        return
    end
    -- Only reduce comparisons when the entire row exceeds the screen, even after shifting.
    local available = screen.width - 2 * screen.margin - main.width - count * screen.gap
    if available <= 0 then return end
    local factor = total > available and available / total or 1
    local needed = total * factor + count * screen.gap
    local right, x, top, edge
    if current.icon then
        right, x, top = PositionIcon(current, main, needed, screen)
        if right == nil then return end
        top = RowTop(top, main, boxes, factor, screen)
        edge = right and x + main.width or x
        local room = right and count > 0 and main.width or screen.width - screen.margin - x
        current.fixed = {width=screen.width, height=screen.height, margin=screen.margin,
            [GameTooltip]={x=x, y=top, room=room}}
        HoldPosition(current, GameTooltip, true)
    else
        right = ReserveComparisonSide(current, needed, main.scale, screen)
        if right == nil then return end
        current.anchors = {}
    end
    current.right = right
    local distance = screen.gap
    for i = 1, #boxes do
        -- Native dual-slot comparisons keep the primary item on the left.
        local box = boxes[right and not current.x and #boxes + 1 - i or i]
        local frame = box.frame
        if factor < 1 then
            savedScales[frame] = box.original
            local targetScale = box.original * factor
            if math.abs(frame:GetScale() - targetScale) > 0.0001 then frame:SetScale(targetScale) end
        else
            RestoreScale(frame)
        end
        local scale = box.scale * factor
        if current.fixed then
            local left = right and edge + distance or edge - distance - box.width * factor
            local room = right and i == count and screen.width - screen.margin - left or box.width * factor
            current.fixed[frame] = {x=left, y=top, room=room}
            HoldPosition(current, frame, true)
        else
            local anchor = {
                point=right and "TOPLEFT" or "TOPRIGHT", relative=GameTooltip,
                target=right and "TOPRIGHT" or "TOPLEFT", x=(right and distance or -distance) / scale, y=0,
            }
            current.anchors[frame] = anchor
            ApplyAnchor(frame, anchor)
        end
        distance = distance + box.width * factor + screen.gap
    end
end

local function QueueLayout(afterComparison)
    local current = hover
    if not current or current.fixed then return end
    if current.pending and (current.icon or afterComparison ~= true) then return end
    -- A native comparison runs after OnShow, which may enqueue other addons' anchors.
    -- Supersede the earlier size callback but keep the same hover and its last placement.
    local function settle()
        if hover ~= current or current.pending ~= settle then return end
        Layout(current)
        current.pending = nil
    end
    current.pending = settle
    C_Timer.After(0, settle)
end

local function OnComparison()
    if GameTooltip:IsForbidden() then return end
    local owner = GameTooltip:GetOwner()
    if (issecretvalue and issecretvalue(owner)) or not owner then return end
    if hover and hover.owner ~= owner then Reset() end
    if owner.IsForbidden and owner:IsForbidden() then return end
    if not hover or not hover.x then
        local reward = IsReward(owner)
        local button = reward or (owner.IsObjectType and owner:IsObjectType("Button"))
        local id = button and ItemID()
        -- Buttons can be reused for another item without an intervening leave.
        -- An empty tooltip during a rebuild is not a change of item.
        if hover and id and hover.id and hover.id ~= id then Reset() end
        hover = hover or {owner=owner, reward=reward}
        if id then hover.id = id end
        if not hover.icon and (reward or id) then WatchIcon(hover) end
    end
    if hover.fixed then
        HoldPosition(hover, GameTooltip, true)
        for _, frame in ipairs(GameTooltip.shoppingTooltips) do
            HoldPosition(hover, frame, true)
        end
        return
    elseif hover.icon then
        -- Allow the native tooltip and item post-calls to finish populating
        -- the row before taking its single measurement.
        QueueLayout()
        return
    elseif hover.anchors then
        -- Blizzard has just cleared and rebound the points. Restore the last settled
        -- position synchronously instead of selecting a side from incomplete data.
        for frame, anchor in pairs(hover.anchors) do
            if not frame:IsForbidden() and frame:IsShown() and frame:IsOwned(GameTooltip) then
                ApplyAnchor(frame, anchor)
            end
        end
    elseif GameTooltip:IsShown() then
        Layout(hover)
    end
    QueueLayout(true)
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

GameTooltip:HookScript("OnHide", QueueLayout)
GameTooltip:HookScript("OnShow", function()
    if not hover or GameTooltip:IsForbidden() then return end
    if not GameTooltip:IsOwned(hover.owner) then Reset()
    elseif hover.icon then OnResize(GameTooltip) end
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
    local sameIcon = hover and hover.x and hover.owner == owner and hover.key == key
    if sameIcon and GameTooltip:IsOwned(owner) then return GameTooltip end
    if not sameIcon then
        Reset()
        local x, y = GetCursorPosition()
        hover = {owner=owner, key=key, x=x, y=y}
        WatchIcon(hover)
    end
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
    if hover and hover.fixed then HoldPosition(hover, GameTooltip, true)
    else QueueLayout() end
end
