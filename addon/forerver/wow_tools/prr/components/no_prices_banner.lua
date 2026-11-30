WoWTools.prr.RegisterSource(function(...)
-- no_prices_banner.lua -- over the leveling plan while no auction price is saved
-- (never scanned, or the prices deleted in the settings): the plan picks recipes
-- and counts the cost by those prices, so it says how to get them -- a scan from
-- the PRR panel by the auction house or from the Prices tab.
--
--   the plan dimmed, in its middle a card: a coin icon, the title, the text and
--   "Got it" (hides it while the page stays open; every new opening of the page
--   shows it again until a scan brings prices); with Auctionator that has prices
--   of the planner's items from its own scans -- "Load from Auctionator (N)" too:
--   it loads them and turns settings.useAuctionatorPrices on, so every opening of
--   the planner loads them again (NoPricesBanner.LoadAuctionator).
--
-- NoPricesBanner.Create(parent) once (components/leveling_tab.lua), Refresh()
-- whenever the prices may have changed (the plan redrawn, a scan finished, the
-- prices deleted).

local ADDON, ns = ...
ns.Components = ns.Components or {}

local Text = ns.Localization.Text

local NoPricesBanner = {}
ns.Components.NoPricesBanner = NoPricesBanner

local CARD_WIDTH = 480
local CARD_HEIGHT = 196
local PADDING = 16
local ICON_SIZE = 40
local ICON = "Interface\\Icons\\INV_Misc_Coin_01"
local EDGE = "Interface\\Buttons\\WHITE8X8"
local EDGE_COLOR = { 0.5, 0.4, 0.2, 0.9 }        -- muted bronze, as the Current step card
local FILL_COLOR = { 0.09, 0.07, 0.03, 0.97 }
local ACCENT_COLOR = { 1, 0.82, 0, 0.95 }        -- gold stripe at the left edge
local ACCENT_WIDTH = 3
local DIM_COLOR = { 0, 0, 0, 0.6 }               -- over the plan
local LEVEL_ABOVE = 30                           -- above the tables and the card of the plan
local BUTTON_WIDTH = 110
local BUTTON_HEIGHT = 22
local BUTTON_GAP = 8
local IMPORT_BUTTON_PADDING = 30   -- around the text of the Auctionator button

local banner = nil
local isDismissed = false   -- "Got it": not again until the page is opened anew

local function CreateCard(parent)
    local card = CreateFrame("Frame", nil, parent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    card:SetSize(CARD_WIDTH, CARD_HEIGHT)
    card:SetPoint("CENTER")
    card:EnableMouse(true)
    if card.SetBackdrop then
        card:SetBackdrop({ bgFile = EDGE, edgeFile = EDGE, edgeSize = 1 })
        card:SetBackdropColor(unpack(FILL_COLOR))
        card:SetBackdropBorderColor(unpack(EDGE_COLOR))
    end
    local accent = card:CreateTexture(nil, "BORDER")
    accent:SetPoint("TOPLEFT", 1, -1)
    accent:SetPoint("BOTTOMLEFT", 1, 1)
    accent:SetWidth(ACCENT_WIDTH)
    accent:SetColorTexture(unpack(ACCENT_COLOR))
    local icon = card:CreateTexture(nil, "ARTWORK")
    icon:SetSize(ICON_SIZE, ICON_SIZE)
    icon:SetPoint("TOPLEFT", PADDING + ACCENT_WIDTH, -PADDING)
    icon:SetTexture(ICON)
    card.title = card:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    card.title:SetPoint("TOPLEFT", icon, "TOPRIGHT", PADDING - 4, -2)
    card.title:SetPoint("RIGHT", -PADDING, 0)
    card.title:SetJustifyH("LEFT")
    card.title:SetText(Text("planner.no_prices_title"))
    card.text = card:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    card.text:SetPoint("TOPLEFT", card.title, "BOTTOMLEFT", 0, -6)
    card.text:SetPoint("RIGHT", -PADDING, 0)
    card.text:SetJustifyH("LEFT")
    card.text:SetJustifyV("TOP")
    card.text:SetText(Text("planner.no_prices_text"))
    card.button = ns.UI.Button(card, {
        text = Text("planner.no_prices_close"),
        width = BUTTON_WIDTH,
        height = BUTTON_HEIGHT,
        onClick = function()
            isDismissed = true
            NoPricesBanner.Refresh()
        end,
    })
    card.button:SetPoint("BOTTOMRIGHT", -PADDING, PADDING - 4)
    -- Auctionator has prices of our items: take them (Refresh shows it, with the count)
    card.importButton = ns.UI.Button(card, {
        height = BUTTON_HEIGHT,
        onClick = function()
            NoPricesBanner.ImportAuctionator()
        end,
    })
    card.importButton:SetPoint("RIGHT", card.button, "LEFT", -BUTTON_GAP, 0)
    card.importButton:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(Text("planner.no_prices_auctionator_title"))
        GameTooltip:AddLine(Text("planner.no_prices_auctionator_hint", self.count or 0), 1, 1, 1, true)
        if self.newest then
            local age = self.newest < 1 and Text("planner.auctionator_age_today")
                or Text("planner.auctionator_age_days", math.floor(self.newest))
            GameTooltip:AddLine(age, 0.4, 1, 0.4, true)
        end
        GameTooltip:Show()
    end)
    card.importButton:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)
    card.importButton:Hide()
    return card
end

-- The banner over parent (the plan), hidden until Refresh finds no prices.
function NoPricesBanner.Create(parent)
    banner = CreateFrame("Frame", nil, parent)
    banner:SetAllPoints()
    banner:SetFrameLevel((parent:GetFrameLevel() or 0) + LEVEL_ABOVE)
    banner:EnableMouse(true)   -- the dimmed plan under it is not clicked through
    local dim = banner:CreateTexture(nil, "BACKGROUND")
    dim:SetAllPoints()
    dim:SetColorTexture(unpack(DIM_COLOR))
    banner.card = CreateCard(banner)
    banner:Hide()
    -- every opening of the page: shown again, "Got it" or not
    parent:HookScript("OnShow", function()
        isDismissed = false
        NoPricesBanner.Refresh()
    end)
    return banner
end

-- The items the planner prices: the ones of the scan.
local function PlannerItems()
    return ns.Dataflows.CraftPlanner.ItemsToScan(nil)
end

-- The Auctionator button: only when Auctionator has prices of our items, with their count.
local function RefreshImportButton()
    local button = banner.card.importButton
    local _, count, newest = ns.Dataflows.AuctionPrices.ReadAuctionator(PlannerItems())
    button.count, button.newest = count, newest
    button:SetShown(count > 0)
    if count == 0 then return end
    button:SetText(Text("planner.no_prices_auctionator", count))
    local textWidth = button.GetTextWidth and button:GetTextWidth() or 0
    button:SetWidth(math.max(textWidth + IMPORT_BUTTON_PADDING, BUTTON_WIDTH))
end

-- Shown while no price is saved and it was not dismissed.
function NoPricesBanner.Refresh()
    if not banner then return end
    local hasNone = ns.Dataflows.AuctionPrices.Count() == 0
    if not hasNone then
        isDismissed = false   -- deleted again later: shown again
    end
    local isShown = hasNone and not isDismissed
    banner:SetShown(isShown)
    if isShown then
        RefreshImportButton()
    end
end

-- The prices of Auctionator into ours (a newer price of ours stays), every
-- window that shows them redrawn when some came. isAnnounced -- the count in the
-- chat even when none came (a click); quiet otherwise unless some came.
function NoPricesBanner.LoadAuctionator(isAnnounced)
    local AuctionPrices = ns.Dataflows.AuctionPrices
    if not AuctionPrices.HasAuctionator() then return 0 end
    local taken = AuctionPrices.ImportAuctionator(PlannerItems())
    if taken > 0 or isAnnounced then
        ns.Utilities.Print(Text("planner.auctionator_imported", taken))
    end
    if taken > 0 then
        ns.Components.PlannerWindow.Refresh()
        ns.Components.LevelingTab.Refresh()
        ns.Components.AuctionPanel.Refresh()
    end
    NoPricesBanner.Refresh()
    return taken
end

-- "Load from Auctionator": its prices now, and on every opening of the planner
-- from now on (the checkbox in the settings turns it off).
function NoPricesBanner.ImportAuctionator()
    ns.db.settings.useAuctionatorPrices = true
    NoPricesBanner.LoadAuctionator(true)
    ns.Utilities.Print(Text("planner.auctionator_auto_on"))
end

-- The planner opened: the prices of Auctionator again, when that is on.
function NoPricesBanner.OnPlannerOpened()
    if ns.db.settings.useAuctionatorPrices then
        NoPricesBanner.LoadAuctionator(false)
    end
end

-- For the tests.
function NoPricesBanner.Frame()
    return banner
end
end)
