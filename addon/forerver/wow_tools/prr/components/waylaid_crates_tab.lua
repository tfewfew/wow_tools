WoWTools.prr.RegisterSource(function(...)
local ADDON, ns = ...
ns.Components = ns.Components or {}

local ItemNames = ns.Dataflows.ItemNames
local WaylaidCrates = ns.Dataflows.WaylaidCrates
local Text = ns.Localization.Text

local WaylaidCratesTab = {}
ns.Components.WaylaidCratesTab = WaylaidCratesTab

local ROW_HEIGHT = 28
local ICON_SIZE = 24
local BUNDLE_ICON_SIZE = 20
local SHOPPING_COLUMN_WIDTH = 104
local SHOPPING_BUTTON_SIZE = 18
local SHOPPING_COUNT_WIDTH = 34
local SHOPPING_COUNT_HEIGHT = 20
local SHOPPING_COUNT_DIGITS = 4
local DEFAULT_CRATE_COUNT = 1
local LIST_TOP = -24
local LOADING_NAME = "..."

local tab
local shoppingCounts = {}

local function OpenOrSearchItem(button)
    ns.Components.PlannerWindow.OpenOrSearchItem(button)
end

local function LinkOrOpenItem(button)
    if not ns.Utilities.InsertChatLink("item", button.itemID) then
        OpenOrSearchItem(button)
    end
end

local function BundleName(bundle)
    local name = ItemNames.ItemName(bundle.itemID) or LOADING_NAME
    return Text("tooltip.reagent", bundle.count, name)
end

local function ShowBundles(row)
    local entry = row.entry
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    GameTooltip:SetText(ItemNames.ItemName(entry.itemID) or LOADING_NAME)
    ns.Components.ItemTooltip.AddWaylaidCrate(GameTooltip, entry)
    GameTooltip:Show()
end

local function SaveCrateCount(input)
    local count = math.max(input:GetNumber(), DEFAULT_CRATE_COUNT)
    shoppingCounts[input.row.entry.itemID] = count
    input:SetNumber(count)
    input:SetCursorPosition(0)
    return count
end

local function SendToShoppingList(row)
    local entry = row.entry
    local bundle = entry.cheapest
    if not bundle then return end

    local count = SaveCrateCount(row.shoppingInput)
    row.shoppingInput:ClearFocus()
    local crateName = ItemNames.ItemPlainName(entry.itemID)
    local materialName = ItemNames.ItemPlainName(bundle.itemID)
    if not (crateName and materialName) then
        ns.Utilities.Print(Text("window.shopping_names_loading"))
        return
    end

    local listName = ns.Constants.ADDON_SHORT_TITLE .. ": " .. crateName
    local entries = {
        { name = crateName, quantity = count },
        { name = materialName, quantity = count * bundle.count },
    }
    if ns.Utilities.CreateAuctionatorShoppingList(listName, entries) then
        ns.Utilities.Print(Text("planner.shopping_list_done", listName, #entries))
    else
        ns.Utilities.Print(Text("planner.shopping_list_failed"))
    end
end

local function CreateShoppingControls(row)
    local cell = row.cells[7]
    local multiplier = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    multiplier:SetPoint("LEFT", cell, "LEFT", 10, 0)
    multiplier:SetText("x")

    local input = CreateFrame("EditBox", nil, row, "InputBoxTemplate")
    row.shoppingInput = input
    input.row = row
    input:SetSize(SHOPPING_COUNT_WIDTH, SHOPPING_COUNT_HEIGHT)
    input:SetPoint("LEFT", multiplier, "RIGHT", 12, 0)
    input:SetAutoFocus(false)
    input:SetFontObject("GameFontHighlight")
    input:SetJustifyH("CENTER")
    input:SetTextInsets(2, 2, 0, 0)
    input:SetNumeric(true)
    input:SetMaxLetters(SHOPPING_COUNT_DIGITS)
    input:HookScript("OnEnterPressed", input.ClearFocus)
    input:HookScript("OnEscapePressed", input.ClearFocus)
    input:HookScript("OnEditFocusLost", SaveCrateCount)
    input:HookScript("OnHide", input.ClearFocus)

    row.shoppingButton = ns.UI.IconToolButton(row, {
        size = SHOPPING_BUTTON_SIZE,
        icon = ns.Constants.SHOPPING_ICON,
        tooltip = Text("waylaid_crates.shopping_create"),
        onClick = function()
            SendToShoppingList(row)
        end,
    })
    row.shoppingButton:SetPoint("LEFT", input, "RIGHT", 7, 0)
end

local function CreateBundleButton(row)
    local button = CreateFrame("Button", nil, row)
    row.bundleButton = button
    button:SetPoint("LEFT", row.cells[2], "LEFT", 0, 0)
    button:SetPoint("RIGHT", row.cells[2], "RIGHT", 0, 0)
    button:SetHeight(ROW_HEIGHT)
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button:SetScript("OnClick", LinkOrOpenItem)
    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetItemByID(self.itemID)
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    local icon = ns.UI.IconButton(button, { size = BUNDLE_ICON_SIZE, onClick = OpenOrSearchItem })
    button.icon = icon
    icon:SetPoint("LEFT")

    local label = button:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    button.label = label
    label:SetPoint("LEFT", icon, "RIGHT", 4, 0)
    label:SetPoint("RIGHT")
    label:SetJustifyH("LEFT")
    label:SetWordWrap(false)
end

local function FillRow(row, entry, bestCost, hasShopping)
    local money = ns.Components.PlannerWindow.MoneyText
    if hasShopping and (not row.entry or row.entry.itemID ~= entry.itemID) then
        local input = row.shoppingInput
        input:ClearFocus()
        input:SetNumber(shoppingCounts[entry.itemID] or DEFAULT_CRATE_COUNT)
        input:SetCursorPosition(0)
    end
    row.entry = entry
    row.icon:SetItem(entry.itemID)
    row.name:SetText(ItemNames.ItemName(entry.itemID) or LOADING_NAME)
    row.cells[1]:SetText(money(entry.cratePrice))
    local bundle = entry.cheapest
    row.bundleButton:SetShown(bundle ~= nil)
    row.cells[2]:SetText(bundle and "" or money(nil))
    if bundle then
        row.bundleButton.itemID = bundle.itemID
        row.bundleButton.icon:SetItem(bundle.itemID)
        row.bundleButton.label:SetText(BundleName(bundle))
    end
    row.cells[3]:SetText(money(bundle and bundle.cost))
    row.cells[4]:SetText(money(entry.total))
    row.cells[5]:SetText(entry.favor)

    local costPerFavor = money(entry.costPerFavor)
    if bestCost and entry.costPerFavor == bestCost then
        costPerFavor = ns.Config.COLOR_PROFIT .. costPerFavor .. "|r"
    end
    row.cells[6]:SetText(costPerFavor)
    if hasShopping then
        row.shoppingButton:SetEnabled(bundle ~= nil)
        row.shoppingButton.icon:SetDesaturated(bundle == nil)
    end
end

local function CreateList(hasShopping)
    local columns = {
        { title = Text("waylaid_crates.crate_price"), width = 78 },
        { title = Text("waylaid_crates.bundle"), width = 174 },
        { title = Text("waylaid_crates.bundle_price"), width = 87 },
        { title = Text("waylaid_crates.total"), width = 78 },
        { title = Text("waylaid_crates.favor"), width = 52, tooltip = Text("waylaid_crates.favor_hint") },
        { title = Text("waylaid_crates.per_favor"), width = 96, tooltip = Text("waylaid_crates.per_favor_hint") },
    }
    if hasShopping then
        table.insert(columns, { title = Text("waylaid_crates.shopping"), width = SHOPPING_COLUMN_WIDTH })
    end
    local list = ns.UI.ColumnList(tab, {
        title = Text("waylaid_crates.crate"),
        columns = columns,
        rowHeight = ROW_HEIGHT,
        iconSize = ICON_SIZE,
        onEnter = ShowBundles,
        onIconClick = OpenOrSearchItem,
        onClick = function(row)
            if IsModifiedClick("CHATLINK") then
                LinkOrOpenItem(row.icon)
            end
        end,
        onCreateRow = function(row)
            row.entry = false
            CreateBundleButton(row)
            if hasShopping then
                CreateShoppingControls(row)
            end
        end,
    })
    list:SetPoint("TOPLEFT", 0, LIST_TOP)
    list:SetPoint("BOTTOMRIGHT")
    return list
end

function WaylaidCratesTab.Refresh()
    if not tab or not tab:IsVisible() then return end
    local hasShopping = ns.Utilities.HasAuctionatorShoppingLists()
    local list = tab.lists[hasShopping]
    if not list then
        list = CreateList(hasShopping)
        tab.lists[hasShopping] = list
    end
    if tab.list and tab.list ~= list then
        tab.list:Hide()
    end
    tab.list = list
    list:Show()
    local entries = WaylaidCrates.Rows()
    local bestCost = entries[1] and entries[1].costPerFavor
    list:Fill(#entries, function(row, index)
        FillRow(row, entries[index], bestCost, hasShopping)
    end)
end

function WaylaidCratesTab.Create(parent)
    tab = CreateFrame("Frame", nil, parent)
    tab:SetAllPoints()
    tab.list = false
    tab.lists = {}

    local hint = tab:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    hint:SetPoint("TOPLEFT", 0, -4)
    hint:SetPoint("TOPRIGHT", 0, -4)
    hint:SetJustifyH("LEFT")
    hint:SetText(Text("waylaid_crates.hint"))
    return tab
end
end)
