WoWTools.prr.RegisterSource(function(...)
local ADDON, ns = ...
ns.Components = ns.Components or {}

local Text = ns.Localization.Text
local ItemNames = ns.Dataflows.ItemNames
local Trainers = ns.Dataflows.Trainers
local WaylaidWrits = ns.Dataflows.WaylaidWrits
local WaylaidWritsTab = {}
ns.Components.WaylaidWritsTab = WaylaidWritsTab

local ROW_HEIGHT = 28
local ICON_SIZE = 22
local ITEM_ICON_GAP = 4
local SELECTION_COLUMN_WIDTH = 30
local SHOPPING_BUTTON_WIDTH = 180
local SHOPPING_BUTTON_HEIGHT = 22
local SHOPPING_BUTTON_GAP = 16
local SELECTION_SUMMARY_WIDTH = 400
local SELECTION_SUMMARY_HEIGHT = 30
local SELECTED_ROW_COLOR = { 1, 0.82, 0, 0.25 }
local tab

local function RefreshShoppingSelection()
    local count = 0
    local totalReputation = 0
    local totalCost = 0
    for _, entry in pairs(tab.selectedWrits) do
        count = count + 1
        totalReputation = totalReputation + entry.reputation
        totalCost = totalCost and entry.total and totalCost + entry.total
    end
    local hasSelection = count > 0
    tab.shoppingButton:SetEnabled(tab.hasAuctionator and hasSelection)
    tab.selectionSummary:SetShown(hasSelection)
    if hasSelection then
        local costText = ns.Components.PlannerWindow.MoneyText(totalCost)
        tab.selectionSummary.details:SetText(Text("waylaid_writs.shopping_summary", count, totalReputation, costText))
    end
end

local function SendToShoppingList()
    if not tab.hasAuctionator then return end
    local quantities = {}
    for writID, entry in pairs(tab.selectedWrits) do
        quantities[writID] = (quantities[writID] or 0) + 1
        quantities[entry.itemID] = (quantities[entry.itemID] or 0) + entry.count
    end
    if not next(quantities) then return end

    local itemIDs = {}
    for itemID in pairs(quantities) do
        itemIDs[#itemIDs + 1] = itemID
    end
    table.sort(itemIDs)

    local entries = {}
    for _, itemID in ipairs(itemIDs) do
        local name = ItemNames.ItemPlainName(itemID)
        if not name then
            ns.Utilities.Print(Text("window.shopping_names_loading"))
            return
        end
        entries[#entries + 1] = { name = name, quantity = quantities[itemID] }
    end
    local listName = Text("waylaid_writs.shopping_list_name", ns.Constants.ADDON_SHORT_TITLE)
    if ns.Utilities.CreateAuctionatorShoppingList(listName, entries) then
        ns.Utilities.Print(Text("waylaid_writs.shopping_done", listName))
    else
        ns.Utilities.Print(Text("planner.shopping_list_failed"))
    end
end

local function CreateShoppingButton(parent, anchor)
    local button = ns.UI.Button(parent, {
        text = Text("waylaid_writs.shopping"),
        width = SHOPPING_BUTTON_WIDTH,
        height = SHOPPING_BUTTON_HEIGHT,
        onClick = SendToShoppingList,
    })
    button:SetPoint("LEFT", anchor, "RIGHT", SHOPPING_BUTTON_GAP, 0)
    button:SetMotionScriptsWhileDisabled(true)
    button:SetScript("OnEnter", function(self)
        local hint = "waylaid_writs.shopping_requires_auctionator"
        if tab.hasAuctionator then
            hint = next(tab.selectedWrits) and "waylaid_writs.shopping_hint" or "waylaid_writs.shopping_select"
        end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(self:GetText())
        GameTooltip:AddLine(Text(hint), 1, 1, 1, true)
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)
    return button
end

local function CreateSelectionSummary(parent, anchor)
    local summary = CreateFrame("Frame", nil, parent)
    summary:SetSize(SELECTION_SUMMARY_WIDTH, SELECTION_SUMMARY_HEIGHT)
    summary:SetPoint("LEFT", anchor, "RIGHT", SHOPPING_BUTTON_GAP, 0)

    local title = summary:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    title:SetPoint("TOPLEFT")
    title:SetText(Text("waylaid_writs.shopping_selection_title"))
    summary.details = summary:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    summary.details:SetPoint("BOTTOMLEFT")
    summary.details:SetPoint("BOTTOMRIGHT")
    summary.details:SetJustifyH("LEFT")
    summary.details:SetWordWrap(false)
    return summary
end

local function RefreshRowSelection(row)
    local selected = tab.selectedWrits[row.icon.itemID] ~= nil
    row.selectionCheckbox:SetChecked(selected)
    row.selectionHighlight:SetShown(selected)
end

local function SetRowSelected(row, selected)
    tab.selectedWrits[row.icon.itemID] = selected and row.entry or nil
    RefreshRowSelection(row)
    RefreshShoppingSelection()
end

local function ToggleRowSelection(row, mouseButton)
    if mouseButton == "LeftButton" then
        SetRowSelected(row, not tab.selectedWrits[row.icon.itemID])
    end
end

local function CreateRowSelection(row)
    local highlight = row:CreateTexture(nil, "BACKGROUND", nil, 1)
    highlight:SetAllPoints()
    highlight:SetColorTexture(unpack(SELECTED_ROW_COLOR))
    highlight:Hide()
    row.selectionHighlight = highlight

    local checkbox = ns.UI.Checkbox(row, {
        onChange = function(checked)
            SetRowSelected(row, checked)
        end,
    })
    checkbox:SetPoint("CENTER", row, "LEFT", SELECTION_COLUMN_WIDTH / 2, 0)
    row.selectionCheckbox = checkbox
end

local function OpenItem(button)
    local planner = ns.Components.PlannerWindow
    planner.OpenOrSearchItem(button)
end

local function CreateRequiredItemButton(row)
    local button = CreateFrame("Button", nil, row)
    local cell = row.cells[2]
    button:SetPoint("LEFT", cell, "LEFT")
    button:SetPoint("RIGHT", cell, "RIGHT")
    button:SetHeight(ROW_HEIGHT)
    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetItemByID(self.itemID)
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)
    button:SetScript("OnClick", function(self)
        if not ns.Utilities.InsertChatLink("item", self.itemID) then OpenItem(self) end
    end)
    button.icon = ns.UI.IconButton(button, { size = ICON_SIZE, onClick = OpenItem })
    button.icon:SetPoint("LEFT")
    button.label = button:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    button.label:SetPoint("LEFT", button.icon, "RIGHT", ITEM_ICON_GAP, 0)
    button.label:SetPoint("RIGHT")
    button.label:SetJustifyH("LEFT")
    button.label:SetWordWrap(false)
    row.requiredItem = button
end

local function CreateDestinationButton(row)
    local button = CreateFrame("Button", nil, row)
    local cell = row.cells[8]
    button:SetPoint("LEFT", cell, "LEFT")
    button:SetPoint("RIGHT", cell, "RIGHT")
    button:SetHeight(ROW_HEIGHT)
    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(self.entry.destination)
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)
    button:SetScript("OnClick", function(self)
        local entry = self.entry
        local waypoint = {
            map = entry.map,
            x = entry.x,
            y = entry.y,
            name = ItemNames.ItemPlainName(entry.writID) or entry.destination,
        }
        Trainers.OpenMap(waypoint)
        if not Trainers.PutTomTomArrow(waypoint) then
            Trainers.PutPin(waypoint)
        end
    end)
    row.destinationButton = button
end

local function FillRow(row, entry, bestRate)
    local money = ns.Components.PlannerWindow.MoneyText
    row.icon:SetItem(entry.writID)
    if tab.hasAuctionator then
        row.entry = entry
        RefreshRowSelection(row)
    end
    row.name:SetText(ItemNames.ItemName(entry.writID) or "...")
    row.cells[1]:SetText(money(entry.writPrice))

    local item = row.requiredItem
    item.itemID = entry.itemID
    item.icon:SetItem(entry.itemID)
    local name = ItemNames.ItemName(entry.itemID) or "..."
    item.label:SetText(entry.count > 1 and Text("tooltip.reagent", entry.count, name) or name)
    row.cells[3]:SetText(money(entry.itemPrice))
    row.cells[4]:SetText(money(entry.total))
    row.cells[5]:SetText(entry.reputation)
    local rate = entry.reputationPerGold
    local formatted = rate and (rate < 0.01 and "<0.01" or string.format("%.2f", rate)) or money(nil)
    if rate and rate == bestRate then
        formatted = ns.Config.COLOR_PROFIT .. formatted .. "|r"
    end
    row.cells[6]:SetText(formatted)
    local status = ""
    if entry.isCompleted then
        status = ns.Config.COLOR_HINT .. Text("waylaid_writs.completed") .. "|r"
    elseif entry.isActive then
        status = ns.Config.COLOR_PROFIT .. Text("waylaid_writs.active") .. "|r"
    end
    row.cells[7]:SetText(status)
    row.cells[8]:SetText(entry.destination or "—")
    local canNavigate = entry.map ~= nil and entry.destination ~= nil
    row.cells[8]:SetTextColor(1, canNavigate and 0.82 or 1, canNavigate and 0 or 1)
    row.destinationButton.entry = entry
    row.destinationButton:SetShown(canNavigate)
end

function WaylaidWritsTab.Refresh(keepPosition)
    if not tab or not tab:IsVisible() then return end
    local entries, bestRate = WaylaidWrits.Rows(tab.sort.key, tab.sort.ascending)
    if next(tab.selectedWrits) then
        for _, entry in ipairs(entries) do
            if tab.selectedWrits[entry.writID] then
                tab.selectedWrits[entry.writID] = entry
            end
        end
        RefreshShoppingSelection()
    end
    tab.list:Fill(#entries, function(row, index)
        FillRow(row, entries[index], bestRate)
    end, keepPosition)
end

function WaylaidWritsTab.Create(parent, shoppingAnchor)
    tab = CreateFrame("Frame", nil, parent)
    tab:SetAllPoints()
    tab.sort = { key = "reputationPerGold", ascending = false }
    tab.selectedWrits = {}
    tab.hasAuctionator = ns.Utilities.HasAuctionatorShoppingLists()
    tab.shoppingButton = CreateShoppingButton(tab, shoppingAnchor)
    tab.selectionSummary = CreateSelectionSummary(tab, tab.shoppingButton)
    RefreshShoppingSelection()
    tab.list = ns.UI.ColumnList(tab, {
        title = Text("waylaid_writs.writ"),
        titleKey = "name",
        leadingWidth = tab.hasAuctionator and SELECTION_COLUMN_WIDTH or nil,
        columns = {
            { title = Text("waylaid_writs.writ_price"), width = 85, key = "writPrice" },
            { title = Text("waylaid_writs.required_item"), width = 207 },
            { title = Text("waylaid_writs.item_price"), width = 104 },
            { title = Text("waylaid_crates.total"), width = 96, key = "total" },
            { title = Text("waylaid_writs.reputation"), width = 52, key = "reputation" },
            { title = Text("waylaid_writs.per_gold"), width = 100, key = "reputationPerGold",
                tooltip = Text("waylaid_writs.per_gold_hint") },
            { title = Text("waylaid_writs.status"), width = 76, key = "statusOrder" },
            { title = Text("waylaid_writs.destination"), width = 218, key = "destinationOrder" },
        },
        sort = {
            descendingFirst = { reputation = true, reputationPerGold = true, statusOrder = true },
            state = function()
                return tab.sort
            end,
            onSort = function(key, ascending)
                tab.sort = { key = key, ascending = ascending }
                WaylaidWritsTab.Refresh(false)
            end,
        },
        rowHeight = ROW_HEIGHT,
        iconSize = ICON_SIZE,
        itemNameTooltip = true,
        itemNameLink = true,
        onIconClick = OpenItem,
        onClick = tab.hasAuctionator and ToggleRowSelection or nil,
        onCreateRow = function(row)
            if tab.hasAuctionator then
                CreateRowSelection(row)
            end
            CreateRequiredItemButton(row)
            CreateDestinationButton(row)
        end,
    })
    tab.list:SetAllPoints()
    return tab
end
end)
