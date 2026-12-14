-- Character panels choose a cursor position. Native hovers keep their owner and anchor.
local style = WoWTools.modules.character_info.panelStyle
local hover
local savedInsets, savedScales = {}, {}
local rewardButtons = setmetatable({}, {__mode="k"})

local function ReadNumber(value)
    if not (issecretvalue and issecretvalue(value)) and type(value) == "number" then return value end
end

local function RestoreInsets(frame)
    local original = savedInsets[frame]
    if not original then return end
    if not frame:IsForbidden() then frame:SetClampRectInsets(unpack(original)) end
    savedInsets[frame] = nil
end

local function ClampHorizontal(frame, left, right)
    local l, r, top, bottom = frame:GetClampRectInsets()
    if math.abs(left - l) > 0.01 or math.abs(right - r) > 0.01 then
        savedInsets[frame] = savedInsets[frame] or {l, r, top, bottom}
        frame:SetClampRectInsets(left, right, top, bottom)
    end
end

-- Both clients clamp these tooltips to the screen. Limit each to its own
-- horizontal position, even while native code is changing its anchor.
local function PinColumn(reward, frame, x)
    local scale, width = ReadNumber(frame:GetEffectiveScale()), ReadNumber(frame:GetWidth())
    if not scale or scale <= 0 or not width or width <= 0 then return end
    reward.columns[frame] = x
    ClampHorizontal(frame, -x / scale, (reward.width - x) / scale - width)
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

    if savedInsets[GameTooltip] or needed > math.max(roomLeft, roomRight) then
        local insets = savedInsets[GameTooltip] or {GameTooltip:GetClampRectInsets()}
        local inset = (needed + margin) / scale
        ClampHorizontal(GameTooltip, right and insets[1] or math.min(insets[1], -inset),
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

local function EndReward(owner)
    if hover and hover.owner == owner then Reset() end
end

local function IsReward(owner)
    if owner.IsForbidden and owner:IsForbidden() then return false end
    if issecretvalue and (issecretvalue(owner.objectType) or issecretvalue(owner.type)) then return false end
    return owner.objectType == "item" and (owner.type == "reward" or owner.type == "choice")
end

-- QuestInfo repeats OnEnter from UpdateTooltip. Native SetAnchorType may
-- slide the main tooltip, so use the button's right edge as the only origin.
local function MeasureReward(current, main, screen)
    local owner = current.owner
    if owner.IsForbidden and owner:IsForbidden() then return end
    local x, y = ReadNumber(owner:GetRight()), ReadNumber(owner:GetTop())
    local scale, top = ReadNumber(owner:GetEffectiveScale()), ReadNumber(GameTooltip:GetTop())
    if not x or not y or not scale or not top then return end
    x, y = math.floor(x * scale + 0.5), math.floor(y * scale + 0.5)
    local reward = current.reward
    if reward.x ~= x or reward.width ~= screen.width or reward.height ~= screen.height
        or reward.margin ~= screen.margin then
        reward = {x=x, width=screen.width, height=screen.height, margin=screen.margin, widths={}, columns={}}
        current.reward = reward
    end
    -- Lines appended by other addons can be missing during each rebuild.
    -- Retain the space they occupied, including the outer comparison column.
    reward.top = math.max(reward.y == y and reward.top or 0, top * main.scale)
    reward.y = y
    reward.mainWidth = math.max(reward.mainWidth or 0, main.width)
    main.width = reward.mainWidth
    return reward
end

local function PositionReward(reward, main, needed, screen)
    local margin, limit = screen.margin, screen.width - screen.margin - main.width
    local x = math.max(margin, math.min(reward.x, limit))
    local roomLeft, roomRight = x - margin, limit - x
    if reward.right == nil then
        reward.right = needed <= roomRight or (needed > roomLeft and roomRight >= roomLeft)
    elseif reward.right and needed > roomRight + 1 and roomLeft > roomRight + 1 then
        -- Allow one correction for late lines. Never jump back on a partial refresh.
        reward.right = false
    end
    -- If neither side fits, shift the row just enough to clear the screen edge.
    x = reward.right and math.min(x, limit - needed) or math.max(x, margin + needed)
    PinColumn(reward, GameTooltip, x)
    return reward.right, reward.right and x + main.width or x, reward.top
end

local function Layout(current)
    if not current then return end
    -- Temporary hides are part of a native reward refresh. The button's
    -- OnLeave/OnHide or a new tooltip owner ends that hover.
    if current.reward and not GameTooltip:IsForbidden() and not GameTooltip:IsShown() then return end
    if GameTooltip:IsForbidden() or not GameTooltip:IsShown() or not GameTooltip:IsOwned(current.owner) then
        Reset()
        return
    end

    local main = Measure(GameTooltip)
    if not main then return end
    local uiScale = UIParent:GetEffectiveScale()
    local screen = {
        width=UIParent:GetWidth() * uiScale, height=UIParent:GetHeight() * uiScale,
        margin=8 * uiScale, gap=(current.x and 14 or 8) * uiScale,
    }
    local reward = current.reward and MeasureReward(current, main, screen)
    if current.reward and not reward then return end
    local boxes, total, count = {}, 0, 0
    for _, frame in ipairs(GameTooltip.shoppingTooltips) do
        local box
        if not frame:IsForbidden() and frame:IsShown() and frame:IsOwned(GameTooltip) then
            box = Measure(frame)
            if not box then return end
            if reward then
                box.width = math.max(reward.widths[frame] or 0, box.width)
                reward.widths[frame] = box.width
            end
            boxes[#boxes + 1] = box
        elseif not reward or (not frame:IsForbidden() and not frame:IsOwned(GameTooltip)) then
            RestoreInsets(frame)
            RestoreScale(frame)
        end
        -- Keep the second slot reserved while the client rebuilds its contents.
        local width = box and box.width or reward and reward.widths[frame]
        if width then total, count = total + width, count + 1 end
    end
    if #boxes == 0 and not current.x then
        if not reward then Reset() end
        return
    end
    -- Only reduce comparisons when the entire row exceeds the screen, even after shifting.
    local available = screen.width - 2 * screen.margin - main.width - count * screen.gap
    if available <= 0 then return end
    local factor = total > available and available / total or 1
    local needed = total * factor + count * screen.gap
    local right, edge, top
    if current.x then
        right = PositionPanel(current, boxes, factor, main, needed, screen)
    elseif reward then
        right, edge, top = PositionReward(reward, main, needed, screen)
    else
        right = ReserveComparisonSide(current, needed, main.scale, screen)
        if right == nil then return end
    end

    current.right = right
    if not reward then current.anchors = {} end
    local distance = screen.gap
    if reward and right and #boxes < count then
        distance = needed - boxes[1].width * factor
    end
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
        local anchor
        if reward then
            -- Pin the text's left edge even for a comparison on the left.
            local x = right and edge + distance or edge - distance - box.width * factor
            PinColumn(reward, frame, x)
            anchor = {point="TOPLEFT", relative=UIParent, target="BOTTOMLEFT", x=x / scale, y=top / scale}
        else
            anchor = {
                point=right and "TOPLEFT" or "TOPRIGHT", relative=GameTooltip,
                target=right and "TOPRIGHT" or "TOPLEFT", x=(right and distance or -distance) / scale, y=0,
            }
        end
        if not reward then current.anchors[frame] = anchor end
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
    if not hover then
        hover = {owner=owner}
        if IsReward(owner) then
            hover.reward = {}
            if not rewardButtons[owner] then
                owner:HookScript("OnLeave", EndReward)
                owner:HookScript("OnHide", EndReward)
                rewardButtons[owner] = true
            end
        end
    end
    if hover.reward then
        Layout(hover)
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

-- A changing width would let the native anchor slide inside the old limits
-- for one frame. Adjust the limits immediately, without choosing a side again.
local function OnSizeChanged(frame)
    local reward = hover and hover.reward
    local x = reward and reward.columns and reward.columns[frame]
    if x and not frame:IsForbidden() and not GameTooltip:IsForbidden() and GameTooltip:IsOwned(hover.owner)
        and (frame == GameTooltip or frame:IsOwned(GameTooltip)) then
        PinColumn(reward, frame, x)
    end
    QueueLayout()
end

GameTooltip:HookScript("OnHide", QueueLayout)
GameTooltip:HookScript("OnShow", function()
    if not hover or GameTooltip:IsForbidden() then return end
    if not GameTooltip:IsOwned(hover.owner) then Reset()
    elseif hover.reward then Layout(hover) end
end)
GameTooltip:HookScript("OnSizeChanged", OnSizeChanged)
for _, frame in ipairs(GameTooltip.shoppingTooltips) do
    frame:HookScript("OnShow", QueueLayout)
    frame:HookScript("OnSizeChanged", OnSizeChanged)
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
