WoWTools.prr.RegisterSource(function(...)
local ADDON, ns = ...
ns.Components = ns.Components or {}

local Text = ns.Localization.Text
local WaylaidRecipes = ns.Dataflows.WaylaidRecipes
local WaylaidRecipesTab = {}
ns.Components.WaylaidRecipesTab = WaylaidRecipesTab

local ALL_PROFESSIONS = 0
local FILTER_WIDTH = 220
local FILTER_GAP = 16
local CURRENCY_ICON_SIZE = 16
local FAVOR_ID = ns.Constants.MERCHANT_FAVOR_CURRENCY_ID
local tab

local function CostText(offer)
    local parts = {}
    local favorText
    if offer.copper > 0 then
        parts[#parts + 1] = ns.Utilities.Money(offer.copper)
    end
    for _, cost in ipairs(offer.costs) do
        local name = cost.itemID and ns.Dataflows.ItemNames.ItemPlainName(cost.itemID)
        local currencyID = WaylaidRecipes.CostCurrencyID(cost)
        local texture = cost.texture
        if currencyID and C_CurrencyInfo and C_CurrencyInfo.GetCurrencyInfo then
            local info = C_CurrencyInfo.GetCurrencyInfo(currencyID)
            name = info and info.name
            texture = (info and info.iconFileID) or texture
        end
        name = name or cost.name or (cost.texture and ("|T" .. cost.texture .. ":14|t")) or "?"
        if currencyID == FAVOR_ID then
            local icon = texture and string.format("|T%s:%d:%d|t ", texture, CURRENCY_ICON_SIZE, CURRENCY_ICON_SIZE) or ""
            favorText = string.format("%d %s%s", cost.amount, icon, name)
        else
            parts[#parts + 1] = Text("tooltip.reagent", cost.amount, name)
        end
    end
    if favorText then parts[#parts + 1] = favorText end
    return #parts > 0 and table.concat(parts, " + ") or Text("waylaid.free"), favorText
end

local function TextWidth(label)
    return math.max(1, math.min(label:GetStringWidth(), label:GetWidth()))
end

local function FillPrice(row, offer)
    local text, favorText = CostText(offer)
    local cell = row.cells[2]
    if favorText then
        cell:SetText(favorText)
        row.favorHit:SetWidth(TextWidth(cell))
    end
    row.favorHit:SetShown(favorText ~= nil)
    cell:SetText(text)
end

local function CreateFavorHit(row)
    local favorHit = CreateFrame("Button", nil, row)
    favorHit:SetHeight(ns.Config.PLANNER_ROW_HEIGHT)
    favorHit:SetPoint("RIGHT", row.cells[2], "RIGHT")
    favorHit:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetCurrencyByID(FAVOR_ID)
        ns.Wowhead.SetHovered("currency", FAVOR_ID)
        GameTooltip:Show()
    end)
    favorHit:SetScript("OnLeave", function()
        GameTooltip:Hide()
        ns.Wowhead.SetHovered(nil)
    end)
    favorHit:SetScript("OnClick", function()
        ns.Utilities.InsertChatLink("currency", FAVOR_ID)
    end)
    row.favorHit = favorHit
end

function WaylaidRecipesTab.Refresh(keepPosition)
    if not tab or not tab:IsVisible() then return end
    local offers = WaylaidRecipes.Rows()
    local choices = { { value = ALL_PROFESSIONS, text = Text("options.tooltip_professions.all") } }
    local seen = { [ALL_PROFESSIONS] = true }
    for _, offer in ipairs(offers) do
        local professionID = offer.professionID
        if professionID and not seen[professionID] then
            seen[professionID] = true
            choices[#choices + 1] = { value = professionID, text = offer.profession }
        end
    end
    tab.professionChoices = choices
    if not seen[tab.profession] then tab.profession = ALL_PROFESSIONS end
    tab.professionFilter:Refresh()

    local visibleOffers = {}
    for _, offer in ipairs(offers) do
        if tab.profession == ALL_PROFESSIONS or offer.professionID == tab.profession then
            visibleOffers[#visibleOffers + 1] = offer
        end
    end
    tab.empty:SetShown(#visibleOffers == 0)
    tab.list:Fill(#visibleOffers, function(row, index)
        local offer = visibleOffers[index]
        row.icon:SetItem(offer.itemID, offer.stackCount)
        row.name:SetText(offer.name)
        row.cells[1]:SetText(offer.profession or Text("waylaid.unknown_profession"))
        FillPrice(row, offer)
        row.cells[3]:SetText(offer.merchant)
        local reputation = offer.reputation
        local rankName = reputation and reputation.rank and _G["FACTION_STANDING_LABEL" .. reputation.rank]
        row.cells[4]:SetText(rankName or (reputation and reputation.text) or "—")
    end, keepPosition)
end

function WaylaidRecipesTab.Create(parent, filterAnchor)
    tab = CreateFrame("Frame", nil, parent)
    tab:SetAllPoints()

    tab.profession = ALL_PROFESSIONS
    tab.professionChoices = {}
    tab.professionFilter = ns.UI.Select(tab, {
        width = FILTER_WIDTH,
        emptyText = Text("options.tooltip_professions.all"),
        choices = function() return tab.professionChoices end,
        selected = function() return tab.profession end,
        onChange = function(profession)
            tab.profession = profession
            WaylaidRecipesTab.Refresh(false)
        end,
    })
    tab.professionFilter:SetPoint("LEFT", filterAnchor, "RIGHT", FILTER_GAP, 0)

    tab.list = ns.UI.ColumnList(tab, {
        title = Text("planner.recipe"),
        columns = {
            { title = Text("waylaid.profession"), width = 145 },
            { title = Text("waylaid.price"), width = 240 },
            { title = Text("waylaid.merchant"), width = 165 },
            { title = REPUTATION or Text("waylaid.reputation"), width = 115 },
        },
        rowHeight = ns.Config.PLANNER_ROW_HEIGHT,
        iconSize = ns.Config.PLANNER_ICON_SIZE,
        itemNameTooltip = true,
        onCreateRow = CreateFavorHit,
        onIconClick = function(button)
            ns.Components.PlannerWindow.OpenItem(button)
        end,
    })
    tab.list:SetAllPoints()

    tab.empty = tab.list:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    tab.empty:SetPoint("TOPLEFT", 12, -46)
    tab.empty:SetPoint("TOPRIGHT", -12, -46)
    tab.empty:SetJustifyH("CENTER")
    tab.empty:SetText(Text("waylaid.empty"))
    return tab
end
end)
