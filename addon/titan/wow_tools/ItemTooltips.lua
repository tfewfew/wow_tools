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

local function ReserveComparisonSide(needed, scale, screen)
    local margin = screen.margin
    local left, edge = ReadNumber(GameTooltip:GetLeft()), ReadNumber(GameTooltip:GetRight())
    if not left or not edge then return end
    local roomLeft, roomRight = left * scale - margin, screen.width - edge * scale - margin
    local anchor = GameTooltip:GetAnchorType() or ""
    local right
    if anchor:find("RIGHT", 1, true) and needed <= roomRight then
        right = true
    elseif anchor:find("LEFT", 1, true) and needed <= roomLeft then
        right = false
    else
        right = roomRight >= roomLeft
    end

    -- Reserve room at the chosen edge so screen clamping cannot push a comparison
    -- back over the item. The native anchor still follows the owner or cursor.
    savedInsets = savedInsets or {GameTooltip:GetClampRectInsets()}
    local inset = (needed + margin) / scale
    local l, r, top, bottom = unpack(savedInsets)
    if right then r = math.max(r, inset) else l = math.min(l, -inset) end
    GameTooltip:SetClampRectInsets(l, r, top, bottom)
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

local function Layout(current)
    if not current or GameTooltip:IsForbidden() or not GameTooltip:IsShown() then return end
    if not GameTooltip:IsOwned(current.owner) then Reset(); return end

    local main = Measure(GameTooltip)
    if not main then return end
    local boxes, total = {}, 0
    for _, frame in ipairs(GameTooltip.shoppingTooltips) do
        if not frame:IsForbidden() and frame:IsShown() and frame:IsOwned(GameTooltip) then
            local box = Measure(frame)
            if not box then return end
            boxes[#boxes + 1] = box
            total = total + box.width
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
        right = ReserveComparisonSide(needed, main.scale, screen)
        if right == nil then return end
    end

    -- Anchor both directly to the item. Cycling slots may change their order.
    local distance = screen.gap
    for i = 1, #boxes do
        -- Native dual-slot comparisons keep the primary item on the left.
        local box = boxes[right and not current.x and #boxes + 1 - i or i]
        local frame = box.frame
        if factor < 1 then
            savedScales[frame] = box.original
            frame:SetScale(box.original * factor)
        else
            RestoreScale(frame)
        end
        local offset = distance / (box.scale * factor)
        frame:ClearAllPoints()
        if right then
            frame:SetPoint("TOPLEFT", GameTooltip, "TOPRIGHT", offset, 0)
        else
            frame:SetPoint("TOPRIGHT", GameTooltip, "TOPLEFT", -offset, 0)
        end
        distance = distance + box.width * factor + screen.gap
    end
end

local function QueueLayout()
    local current = hover
    if not current or current.pending then return end
    -- Several addons append lines after the native comparison has been anchored.
    current.pending = true
    C_Timer.After(0, function()
        if hover ~= current then return end
        Layout(current)
        current.pending = false
    end)
end

local function OnComparison()
    if GameTooltip:IsForbidden() then return end
    local owner = GameTooltip:GetOwner()
    if (issecretvalue and issecretvalue(owner)) or not owner then return end
    if hover and hover.owner ~= owner then Reset() end
    -- OnShow handlers can queue their own anchors. Supersede any earlier size callback
    -- so the final pass runs after those handlers, including TitanBistooltip's.
    hover = {owner=owner, x=hover and hover.x, y=hover and hover.y}
    Layout(hover)
    QueueLayout()
end

GameTooltip:HookScript("OnHide", Reset)
GameTooltip:HookScript("OnSizeChanged", QueueLayout)
for _, frame in ipairs(GameTooltip.shoppingTooltips) do
    frame:HookScript("OnShow", QueueLayout)
    frame:HookScript("OnSizeChanged", QueueLayout)
    frame:HookScript("OnHide", function(self)
        RestoreScale(self)
        RestoreInsets()
        QueueLayout()
    end)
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
