-- Character panels choose a cursor position. Native hovers keep their owner and anchor.
local style = WoWTools.modules.character_info.panelStyle
local hover, savedInsets
local savedScales = {}

local function ReadNumber(value)
    if not (issecretvalue and issecretvalue(value)) and type(value) == "number" then return value end
end

local function RestoreInsets()
    if not savedInsets then return end
    if not GameTooltip:IsForbidden() then GameTooltip:SetClampRectInsets(unpack(savedInsets)) end
    savedInsets = nil
end

local function RestoreScale(frame)
    if savedScales[frame] then
        if not frame:IsForbidden() then frame:SetScale(savedScales[frame]) end
        savedScales[frame] = nil
    end
end

local function Reset()
    hover = nil
    RestoreInsets()
    for frame in pairs(savedScales) do RestoreScale(frame) end
end

local function PositionPanelTooltip(x, y, scale)
    GameTooltip:ClearAllPoints()
    GameTooltip:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x / scale, y / scale)
end

local function PositionPanel(current, boxes, factor, main, needed, screen)
    local width, scale = main.width, main.scale
    local margin, gap = screen.margin, screen.gap
    local row = width + needed
    local roomRight, roomLeft = screen.width - margin - current.x - gap, current.x - margin - gap
    local right = row <= roomRight or (row > roomLeft and roomRight >= roomLeft)
    local left = right and current.x + gap or current.x - gap - row
    left = math.max(margin, math.min(screen.width - margin - row, left))
    local tallest, header = GameTooltip:GetHeight() * scale, 0
    for _, box in ipairs(boxes) do
        local label = box.frame.CompareHeader
        tallest = math.max(tallest, box.frame:GetHeight() * box.scale * factor)
        if label and label:IsShown() then
            header = math.max(header, label:GetHeight() * label:GetEffectiveScale())
        end
    end
    local top = math.min(screen.height - margin - header, math.max(margin + tallest, current.y - gap))
    PositionPanelTooltip(right and left or left + needed, top, scale)
    return right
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

    -- Do not change the main tooltip's clamp rectangle if either side already fits.
    -- Once reserved, retain the inset across SetOwner/OnHide within this hover.
    if savedInsets or needed > math.max(roomLeft, roomRight) then
        local l, r, top, bottom = GameTooltip:GetClampRectInsets()
        savedInsets = savedInsets or {l, r, top, bottom}
        local inset = (needed + margin) / scale
        local newLeft, newRight = savedInsets[1], savedInsets[2]
        if right then newRight = math.max(newRight, inset) else newLeft = math.min(newLeft, -inset) end
        if math.abs(newLeft - l) > 0.01 or math.abs(newRight - r) > 0.01 then
            GameTooltip:SetClampRectInsets(newLeft, newRight, top, bottom)
        end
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

-- Reward buttons rebuild GameTooltip from OnEnter on each native UpdateTooltip.
-- Keep comparisons independent of the item's changing bounds until its lines settle.
local function RewardEdge(current, right, scale, needed, screen)
    local owner = current.owner
    if current.x or (owner.IsForbidden and owner:IsForbidden()) then return end
    if issecretvalue and (issecretvalue(owner.objectType) or issecretvalue(owner.type)) then return end
    if owner.objectType ~= "item" or (owner.type ~= "reward" and owner.type ~= "choice") then return end
    local edge
    if right then edge = ReadNumber(GameTooltip:GetRight()) else edge = ReadNumber(GameTooltip:GetLeft()) end
    local top = ReadNumber(GameTooltip:GetTop())
    if not edge or not top then return end
    edge, top = edge * scale, top * scale

    -- A line supplied asynchronously can disappear during every rebuild. For a
    -- stationary reward, expand once to clear it instead of following it back in.
    local x, y = ReadNumber(owner:GetRight()), ReadNumber(owner:GetTop())
    local last = current.reward
    if last and x and y and x == last.x and y == last.y and right == last.right
        and screen.width == last.width and screen.height == last.height then
        local space = right and screen.width - last.edge or last.edge
        if needed <= space - screen.margin then
            edge = right and math.max(edge, last.edge) or math.min(edge, last.edge)
        end
        top = math.max(top, last.top)
    end
    current.reward = {x=x, y=y, right=right, edge=edge, top=top, width=screen.width, height=screen.height}
    return edge, top
end

local function Layout(current)
    if not current then return end
    if GameTooltip:IsForbidden() or not GameTooltip:IsShown() or not GameTooltip:IsOwned(current.owner) then
        Reset()
        return
    end

    local main = Measure(GameTooltip)
    if not main then return end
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
    if #boxes == 0 and not current.x then Reset(); return end

    local uiScale = UIParent:GetEffectiveScale()
    local screen = {
        width=UIParent:GetWidth() * uiScale, height=UIParent:GetHeight() * uiScale,
        margin=8 * uiScale, gap=(current.x and 14 or 8) * uiScale,
    }
    -- Only reduce comparisons when the entire row exceeds the screen, even after shifting.
    local available = screen.width - 2 * screen.margin - main.width - #boxes * screen.gap
    if available <= 0 then return end
    local factor = total > available and available / total or 1
    local needed = total * factor + #boxes * screen.gap
    local right
    if current.x then
        right = PositionPanel(current, boxes, factor, main, needed, screen)
    else
        right = ReserveComparisonSide(current, needed, main.scale, screen)
        if right == nil then return end
    end

    current.right = right
    current.anchors = {}
    local edge, top = RewardEdge(current, right, main.scale, needed, screen)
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
        local anchor = {
            point=right and "TOPLEFT" or "TOPRIGHT",
            relative=edge and UIParent or GameTooltip,
            target=edge and "BOTTOMLEFT" or (right and "TOPRIGHT" or "TOPLEFT"),
            x=((edge or 0) + (right and distance or -distance)) / scale,
            y=(top or 0) / scale,
        }
        current.anchors[frame] = anchor
        ApplyAnchor(frame, anchor)
        distance = distance + box.width * factor + screen.gap
    end
end

local function QueueLayout(afterComparison)
    local current = hover
    if not current or (current.pending and afterComparison ~= true) then return end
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
    hover = hover or {owner=owner}
    if hover.anchors then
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

-- A transient hide while rebuilding the same reward must not release its reserved space.
GameTooltip:HookScript("OnHide", QueueLayout)
GameTooltip:HookScript("OnShow", function()
    if hover and not GameTooltip:IsForbidden() and not GameTooltip:IsOwned(hover.owner) then Reset() end
end)
GameTooltip:HookScript("OnSizeChanged", QueueLayout)
for _, frame in ipairs(GameTooltip.shoppingTooltips) do
    frame:HookScript("OnShow", QueueLayout)
    frame:HookScript("OnSizeChanged", QueueLayout)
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
    Reset()
    GameTooltip:SetOwner(owner, "ANCHOR_NONE")
    local x, y = GetCursorPosition()
    hover = {owner=owner, x=x, y=y}
    PositionPanelTooltip(x, y, GameTooltip:GetEffectiveScale())
    return GameTooltip
end

function style.ShowItemTooltip()
    GameTooltip:Show()
    Layout(hover)
    QueueLayout()
end
