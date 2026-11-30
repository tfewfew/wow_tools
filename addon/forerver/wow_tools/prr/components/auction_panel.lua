WoWTools.prr.RegisterSource(function(...)
-- auction_panel.lua -- a small panel by the auction house while it is open:
-- the price scan of the craft planner without opening the planner.
--
--   PRR: Auction prices          [?][o][_][x]
--   [Scan missing]  [Scan]
--   [$][=========  87% (650 of 747 checked)  ]
--   Last scan: 12.10 14:30
--
-- The scan, its bar and its texts are the ones of the Prices tab
-- (components/prices_tab.lua: StartScan, ShowScanProgress, ShowCoverage,
-- StatusText). Where it stands: one of POSITIONS around the auction house, a
-- gap away from it (at its right side, bottom aligned, by default), or unlocked --
-- dragged anywhere ("free", the point saved); [o] opens the menu of that.
-- [?]: a tooltip of what the scan is and where its prices are used.
-- [_] collapses the panel into an icon in the same place (a click on it opens
-- it again), [x] hides it until the auction house opens next time. "Hide
-- completely" in the menu turns settings.showAuctionPanel off (Options -> Craft
-- Planner turns it on again).
-- settings.auctionPanel = { collapsed, position, isUnlocked, point }.

local ADDON, ns = ...
ns.Components = ns.Components or {}

local Config = ns.Config
local Constants = ns.Constants
local AuctionScan = ns.Services.AuctionScan
local CraftPlanner = ns.Dataflows.CraftPlanner
local Text = ns.Localization.Text

local AuctionPanel = {}
ns.Components.AuctionPanel = AuctionPanel

local PANEL_WIDTH = 300
local PANEL_HEIGHT = 112
local GAP = 8                    -- between the auction house and the panel
local CONTENT_LEFT = 12
local CONTENT_RIGHT = -12
local BUTTONS_TOP = -32
local BUTTON_HEIGHT = 22
local BUTTON_GAP = 8
local BAR_TOP = -64
local BAR_HEIGHT = 17
local BAR_ICON_SIZE = 22
local BAR_LEFT = CONTENT_LEFT + BAR_ICON_SIZE + 8   -- the icon sticks out on the left of the bar
local STATUS_TOP = -88
local ICON_SIZE = 36             -- the collapsed panel
local HEADER_BUTTON_SIZE = 24
local GEAR_SIZE = 14
local GEAR_COLOR = { 1, 0.82, 0 }   -- the yellow of the game's titles (NORMAL_FONT_COLOR)
local HELP_LINES = { "what", "used", "missing", "saved" }   -- the paragraphs of the [?] tooltip
local MINIMIZE_TEXTURE = "Interface\\Buttons\\UI-Panel-SmallerButton-"
local HIGHLIGHT_TEXTURE = "Interface\\Buttons\\UI-Panel-MinimizeButton-Highlight"
local ADDON_ICON = "Interface\\Icons\\INV_Misc_Bag_10"   -- the icon of the addon list (PRR.toc)
local CHECK_MARK = "|TInterface\\Buttons\\UI-CheckBox-Check:16:16|t "
local NO_CHECK_MARK = "|TInterface\\Buttons\\UI-CheckBox-Check:16:16:0:0:16:16:0:0:0:0|t "   -- the same room, empty
local DEFAULT_POSITION = "right_bottom"

-- the places by the auction house: the point of the panel, the point of the
-- auction house it sticks to, the gap
local POSITIONS = {
    { key = "above_left", point = "BOTTOMLEFT", to = "TOPLEFT", x = 0, y = GAP },
    { key = "above_right", point = "BOTTOMRIGHT", to = "TOPRIGHT", x = 0, y = GAP },
    { key = "below_left", point = "TOPLEFT", to = "BOTTOMLEFT", x = 0, y = -GAP },
    { key = "below_right", point = "TOPRIGHT", to = "BOTTOMRIGHT", x = 0, y = -GAP },
    { key = "left_top", point = "TOPRIGHT", to = "TOPLEFT", x = -GAP, y = 0 },
    { key = "left_bottom", point = "BOTTOMRIGHT", to = "BOTTOMLEFT", x = -GAP, y = 0 },
    { key = "right_top", point = "TOPLEFT", to = "TOPRIGHT", x = GAP, y = 0 },
    { key = "right_bottom", point = "BOTTOMLEFT", to = "BOTTOMRIGHT", x = GAP, y = 0 },
}
local POSITION_BY_KEY = {}
for _, position in ipairs(POSITIONS) do
    POSITION_BY_KEY[position.key] = position
end

local frame = nil
local icon = nil
local isClosed = false           -- [x]: hidden until the auction house opens again

local function Saved()
    local settings = ns.db.settings
    settings.auctionPanel = settings.auctionPanel or {}
    local saved = settings.auctionPanel
    if saved.position ~= "free" and not POSITION_BY_KEY[saved.position] then
        saved.position = DEFAULT_POSITION
    end
    return saved
end

-- The frame of the auction house: the modern one, or the old one.
local function AuctionFrame()
    return rawget(_G, "AuctionHouseFrame") or rawget(_G, "AuctionFrame")
end

local function LastScanText()
    local lastScan = CraftPlanner.LastScanTime(nil)
    if not lastScan then
        return Config.COLOR_HINT .. Text("auction_panel.never") .. "|r"
    end
    return Config.COLOR_HINT .. Text("planner.last_scan", date(Config.PLANNER_DATE_FORMAT, lastScan)) .. "|r"
end

-- What the panel says under the bar: the scan going, else the date of the last one.
local function StatusLine()
    if AuctionScan.IsRunning() then
        return ns.Components.PricesTab.StatusText()
    end
    return LastScanText()
end

local function SetTooltip(button, text)
    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(text)
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)
end

-- The panel where the settings put it; the icon of the collapsed panel in its corner.
local function Anchor(auctionFrame)
    local saved = Saved()
    frame:ClearAllPoints()
    icon:ClearAllPoints()
    if saved.position == "free" and saved.point then
        local point = saved.point
        frame:SetPoint(point[1], UIParent, point[2], point[3], point[4])
        icon:SetPoint("TOPRIGHT", frame, "TOPRIGHT")
    else
        local position = POSITION_BY_KEY[saved.position] or POSITION_BY_KEY[DEFAULT_POSITION]
        frame:SetPoint(position.point, auctionFrame, position.to, position.x, position.y)
        icon:SetPoint(position.point, auctionFrame, position.to, position.x, position.y)
    end
    frame.placedAt = saved.position
    frame:SetMovable(saved.isUnlocked == true)
end

-- Where the panel stands now, by UIParent (after a drag, or to unlock it in place).
local function SaveFreePoint()
    local point, _, relativePoint, x, y = frame:GetPoint(1)
    local left, top = frame:GetLeft(), frame:GetTop()
    if left and top then
        point, relativePoint, x, y = "TOPLEFT", "BOTTOMLEFT", left, top
    end
    Saved().point = { point, relativePoint, x, y }
    Saved().position = "free"
end

-- A place by the auction house: locked there.
function AuctionPanel.SetPosition(key)
    local saved = Saved()
    saved.position = POSITION_BY_KEY[key] and key or DEFAULT_POSITION
    saved.isUnlocked = false
    AuctionPanel.Place()
end

-- Unlocked: the panel is dragged anywhere and stays there; locked again -- where it is.
function AuctionPanel.SetUnlocked(isUnlocked)
    local saved = Saved()
    if isUnlocked and frame then
        SaveFreePoint()
    end
    saved.isUnlocked = isUnlocked
    AuctionPanel.Place()
end

local function ShowPositionMenu(owner)
    local saved = Saved()
    local items = {}
    for _, position in ipairs(POSITIONS) do
        local isCurrent = saved.position == position.key
        table.insert(items, {
            text = (isCurrent and CHECK_MARK or NO_CHECK_MARK) .. Text("auction_panel.positions." .. position.key),
            onClick = function()
                AuctionPanel.SetPosition(position.key)
            end,
        })
    end
    table.insert(items, { separator = true })
    table.insert(items, { text = Text("auction_panel.hide"), onClick = AuctionPanel.HideCompletely })
    if saved.isUnlocked then
        table.insert(items, { text = Text("auction_panel.lock"), onClick = function() AuctionPanel.SetUnlocked(false) end })
    else
        table.insert(items, { text = Text("auction_panel.unlock"), onClick = function() AuctionPanel.SetUnlocked(true) end })
    end
    ns.UI.ShowMenu(owner, Text("auction_panel.position"), items)
end

-- Off until it is turned on in the options; the chat says where.
function AuctionPanel.HideCompletely()
    ns.db.settings.showAuctionPanel = false
    AuctionPanel.Place()
    ns.Utilities.Print(Text("auction_panel.hidden", Text("options.pages.planner")))
end

local function ShowIconTooltip(owner)
    GameTooltip:SetOwner(owner, "ANCHOR_LEFT")
    GameTooltip:SetText(Constants.ADDON_SHORT_TITLE .. ": " .. Text("auction_panel.title"))
    GameTooltip:AddLine(StatusLine(), 1, 1, 1, true)
    GameTooltip:AddLine(Text("auction_panel.expand"), 0.6, 0.6, 0.6, true)
    GameTooltip:Show()
end

local function CreateIcon()
    icon = ns.UI.IconToolButton(UIParent, {
        size = ICON_SIZE,
        icon = ADDON_ICON,
        tooltip = "",
        onClick = function()
            Saved().collapsed = false
            AuctionPanel.Place()
        end,
    })
    icon:SetFrameStrata("MEDIUM")
    icon:SetScript("OnEnter", ShowIconTooltip)
    icon:Hide()
end

local function CreateHeaderButtons()
    local band = frame.closeButton:GetParent()

    local minimize = CreateFrame("Button", nil, band)
    minimize:SetSize(HEADER_BUTTON_SIZE, HEADER_BUTTON_SIZE)
    minimize:SetPoint("RIGHT", frame.closeButton, "LEFT", 4, 0)
    minimize:SetNormalTexture(MINIMIZE_TEXTURE .. "Up")
    minimize:SetPushedTexture(MINIMIZE_TEXTURE .. "Down")
    minimize:SetHighlightTexture(HIGHLIGHT_TEXTURE, "ADD")
    minimize:SetScript("OnClick", function()
        Saved().collapsed = true
        AuctionPanel.Place()
    end)
    SetTooltip(minimize, Text("auction_panel.collapse"))
    frame.minimizeButton = minimize

    -- the gear: where the panel stands, unlock / lock
    local gear = CreateFrame("Button", nil, band)
    gear:SetSize(HEADER_BUTTON_SIZE, HEADER_BUTTON_SIZE)
    gear:SetPoint("RIGHT", minimize, "LEFT", 2, 0)
    local gearIcon = gear:CreateTexture(nil, "ARTWORK")
    gearIcon:SetSize(GEAR_SIZE, GEAR_SIZE)
    gearIcon:SetPoint("CENTER")
    gearIcon:SetTexture(Constants.SETTINGS_ICON)
    gearIcon:SetVertexColor(GEAR_COLOR[1], GEAR_COLOR[2], GEAR_COLOR[3])
    gear:SetHighlightTexture(HIGHLIGHT_TEXTURE, "ADD")
    gear:SetScript("OnClick", ShowPositionMenu)
    SetTooltip(gear, Text("auction_panel.position"))
    frame.positionButton = gear

    -- the question mark: what the scan is for
    local help = CreateFrame("Button", nil, band)
    help:SetSize(HEADER_BUTTON_SIZE, HEADER_BUTTON_SIZE)
    help:SetPoint("RIGHT", gear, "LEFT", 2, 0)
    local mark = help:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    mark:SetPoint("CENTER", 0, 0)
    mark:SetText("?")
    mark:SetTextColor(GEAR_COLOR[1], GEAR_COLOR[2], GEAR_COLOR[3])
    help:SetHighlightTexture(HIGHLIGHT_TEXTURE, "ADD")
    help:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(Text("auction_panel.help.title"))
        for _, key in ipairs(HELP_LINES) do
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine(Text("auction_panel.help." .. key), 1, 1, 1, true)
        end
        GameTooltip:Show()
    end)
    help:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)
    frame.helpButton = help

    frame.title:SetPoint("RIGHT", help, "LEFT", -2, 0)
end

local function CreatePanel()
    frame = ns.UI.Panel("PRRAuctionPanel", UIParent, {
        width = PANEL_WIDTH,
        height = PANEL_HEIGHT,
        title = Constants.ADDON_SHORT_TITLE .. ": " .. Text("auction_panel.title"),
        gameSkin = true,
        titleLeft = true,
        onClose = function()
            isClosed = true
            AuctionPanel.Place()
        end,
    })
    -- dragged only when unlocked
    frame:SetScript("OnDragStart", function(self)
        if Saved().isUnlocked then
            self:StartMoving()
        end
    end)
    frame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        if Saved().isUnlocked then
            SaveFreePoint()
        end
    end)
    CreateHeaderButtons()

    frame.scanButton = ns.UI.Button(frame, {
        width = 110,
        height = BUTTON_HEIGHT,
        onClick = function()
            if AuctionScan.IsRunning() then
                AuctionScan.Stop()
                return
            end
            ns.Components.PricesTab.StartScan(false)
        end,
    })
    frame.scanButton:SetPoint("TOPRIGHT", CONTENT_RIGHT, BUTTONS_TOP)

    frame.scanMissingButton = ns.UI.Button(frame, {
        text = Text("planner.scan_missing"),
        height = BUTTON_HEIGHT,
        onClick = function()
            ns.Components.PricesTab.StartScan(true)
        end,
    })
    frame.scanMissingButton:SetPoint("TOPLEFT", CONTENT_LEFT, BUTTONS_TOP)
    frame.scanMissingButton:SetPoint("RIGHT", frame.scanButton, "LEFT", -BUTTON_GAP, 0)

    frame.bar = ns.UI.ProgressBar(frame, {
        height = BAR_HEIGHT,
        iconSize = BAR_ICON_SIZE,
    })
    frame.bar:SetPoint("TOPLEFT", BAR_LEFT, BAR_TOP)
    frame.bar:SetPoint("RIGHT", CONTENT_RIGHT - 2, 0)

    frame.status = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    frame.status:SetPoint("TOPLEFT", CONTENT_LEFT, STATUS_TOP)
    frame.status:SetPoint("RIGHT", CONTENT_RIGHT, 0)
    frame.status:SetJustifyH("LEFT")
    frame.status:SetWordWrap(false)
    frame:Hide()
end

-- The buttons, the bar (the coverage of the prices when no scan goes) and the status line.
function AuctionPanel.Refresh()
    if not frame then return end
    local isRunning = AuctionScan.IsRunning()
    if isRunning then
        frame.scanButton:SetText(Text("planner.stop"))
    else
        frame.scanButton:SetText(Text("planner.scan"))
    end
    local canStart = AuctionScan.IsAuctionHouseOpen()
    frame.scanButton:SetEnabled(isRunning or canStart)
    frame.scanMissingButton:SetEnabled(canStart and not isRunning)
    frame.status:SetText(StatusLine())
    if not isRunning and not frame.bar:IsFinishing() then
        ns.Components.PricesTab.ShowCoverage(frame.bar)
    end
end

-- The panel or its icon by the auction house; neither while it is closed.
function AuctionPanel.Place()
    local auctionFrame = AuctionFrame()
    local isOpen = AuctionScan.IsAuctionHouseOpen() and auctionFrame ~= nil and not isClosed
        and ns.db.settings.showAuctionPanel ~= false
    if not isOpen and not frame then return end
    if not frame then
        CreatePanel()
        CreateIcon()
    end
    local isCollapsed = Saved().collapsed == true
    if isOpen then
        Anchor(auctionFrame)
    end
    frame:SetShown(isOpen and not isCollapsed)
    icon:SetShown(isOpen and isCollapsed)
    AuctionPanel.Refresh()
end

-- AUCTION_HOUSE_SHOW / AUCTION_HOUSE_CLOSED (events/auction_house.lua).
function AuctionPanel.OnAuctionHouseChanged(isOpen)
    if isOpen then
        isClosed = false
    end
    AuctionPanel.Place()
end

-- The scan went on (PricesTab: the scan is one for both).
function AuctionPanel.OnScanProgress(done, total, isFinished)
    if not frame then return end
    ns.Components.PricesTab.ShowScanProgress(frame.bar, done, total, isFinished, AuctionPanel.Refresh)
    AuctionPanel.Refresh()
end

-- for tests
function AuctionPanel.Frame()
    return frame, icon
end
end)
