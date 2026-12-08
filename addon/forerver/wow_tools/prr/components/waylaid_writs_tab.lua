WoWTools.prr.RegisterSource(function(...)
local ADDON, ns = ...
ns.Components = ns.Components or {}

local Text = ns.Localization.Text
local ItemNames = ns.Dataflows.ItemNames
local WaylaidWrits = ns.Dataflows.WaylaidWrits
local WaylaidWritsTab = {}
ns.Components.WaylaidWritsTab = WaylaidWritsTab

local ROW_HEIGHT = 28
local ICON_SIZE = 22
local ITEM_ICON_GAP = 4
local tab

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

local function FillRow(row, entry, bestRate)
    local money = ns.Components.PlannerWindow.MoneyText
    row.icon:SetItem(entry.writID)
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
    row.cells[7]:SetText(entry.isActive and ns.Config.COLOR_PROFIT .. Text("waylaid_writs.active") .. "|r" or "")
end

function WaylaidWritsTab.Refresh()
    if not tab or not tab:IsVisible() then return end
    local entries, bestRate = WaylaidWrits.Rows()
    tab.list:Fill(#entries, function(row, index)
        FillRow(row, entries[index], bestRate)
    end)
end

function WaylaidWritsTab.Create(parent)
    tab = CreateFrame("Frame", nil, parent)
    tab:SetAllPoints()
    tab.list = ns.UI.ColumnList(tab, {
        title = Text("waylaid_writs.writ"),
        columns = {
            { title = Text("waylaid_writs.writ_price"), width = 90 },
            { title = Text("waylaid_writs.required_item"), width = 212 },
            { title = Text("waylaid_writs.item_price"), width = 104 },
            { title = Text("waylaid_crates.total"), width = 96 },
            { title = Text("waylaid_writs.reputation"), width = 57 },
            { title = Text("waylaid_writs.per_gold"), width = 100, tooltip = Text("waylaid_writs.per_gold_hint") },
            { title = Text("waylaid_writs.status"), width = 76 },
        },
        rowHeight = ROW_HEIGHT,
        iconSize = ICON_SIZE,
        itemNameTooltip = true,
        itemNameLink = true,
        onIconClick = OpenItem,
        onCreateRow = CreateRequiredItemButton,
    })
    tab.list:SetAllPoints()
    return tab
end
end)
