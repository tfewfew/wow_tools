WoWTools.prr.RegisterSource(function(...)
local ADDON, ns = ...
ns.Components = ns.Components or {}

local Text = ns.Localization.Text
local WaylaidWrits = ns.Dataflows.WaylaidWrits
local HEADER_HEIGHT = 50
local TAB_WIDTH = 82
local TAB_HEIGHT = 26
local TAB_GAP = 4
local ACTIVE_LINE_HEIGHT = 2
local STATUS_GAP = 16
local STATUS_WIDTH = 404
local BALANCE_WIDTH = 126
local REPUTATION_ROW_HEIGHT = 42
local REPUTATION_BAR_HEIGHT = 24
local EXALTED = 8
local FAVOR_ID = ns.Constants.MERCHANT_FAVOR_CURRENCY_ID
local FAVOR_ICON = 135725
local TRADE_FACTIONS = {
    Alliance = { id = 2586, nameKey = "waylaid.azeroth_commerce" },
    Horde = { id = 2587, nameKey = "waylaid.durotar_supply" },
}
local WaylaidTab = {}
ns.Components.WaylaidTab = WaylaidTab

local tab
local views = {
    { id = "crates", title = "waylaid.crates", component = ns.Components.WaylaidCratesTab },
    { id = "recipes", title = "waylaid.recipes", component = ns.Components.WaylaidRecipesTab },
    { id = "writs", title = "waylaid_writs.tab", component = ns.Components.WaylaidWritsTab },
}

local function CreateBalance(parent)
    local frame = CreateFrame("Button", nil, parent)
    frame:SetSize(BALANCE_WIDTH, TAB_HEIGHT)
    frame:SetPoint("RIGHT")
    frame.label = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    frame.label:SetPoint("TOPLEFT")
    frame.label:SetPoint("TOPRIGHT")
    frame.label:SetJustifyH("LEFT")
    frame.label:SetWordWrap(false)
    frame.value = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    frame.value:SetPoint("BOTTOMLEFT")
    frame.value:SetPoint("BOTTOMRIGHT")
    frame.value:SetJustifyH("LEFT")
    frame.value:SetWordWrap(false)
    frame:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:SetCurrencyByID(FAVOR_ID)
        GameTooltip:Show()
    end)
    frame:SetScript("OnLeave", function() GameTooltip:Hide() end)
    frame:SetScript("OnClick", function()
        ns.Utilities.InsertChatLink("currency", FAVOR_ID)
    end)
    return frame
end

local function CreateReputationRow(parent)
    local row = CreateFrame("Frame", nil, parent)
    row:SetHeight(REPUTATION_ROW_HEIGHT)
    row:EnableMouse(true)
    local bar = CreateFrame("Frame", nil, row, "ColoredProgressBarTemplate")
    bar:SetHeight(REPUTATION_BAR_HEIGHT)
    bar:SetPoint("BOTTOMLEFT")
    bar:SetPoint("BOTTOMRIGHT")
    bar.Text:SetFontObject(GameFontHighlightSmall)
    bar.Fill:SetHeight(REPUTATION_BAR_HEIGHT - 5)
    row.bar = bar

    row.label = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.label:SetPoint("TOPLEFT")
    row.label:SetPoint("TOPRIGHT")
    row.label:SetJustifyH("LEFT")
    row.label:SetWordWrap(false)
    row:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:SetText(self.label:GetText())
        GameTooltip:AddLine(self.progressText)
        if self.pendingText then
            GameTooltip:AddLine(self.pendingText)
        end
        GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return row
end

local function CreateStatus(header)
    local status = CreateFrame("Frame", nil, header)
    status:SetSize(STATUS_WIDTH, REPUTATION_ROW_HEIGHT)
    status:SetPoint("RIGHT", header, "RIGHT", -STATUS_GAP, 0)

    status.balance = CreateBalance(status)
    status.reputation = CreateReputationRow(status)
    status.reputation:SetPoint("LEFT")
    status.reputation:SetPoint("RIGHT", status.balance, "LEFT", -STATUS_GAP, 0)
    return status
end

local function UpdateReputation(row, entry, faction)
    local name = faction and faction.name or Text(entry.nameKey)
    local reaction = faction and faction.reaction
    local rankKey = reaction and "FACTION_STANDING_LABEL" .. reaction
    local rank = rankKey and ((GetText and UnitSex and GetText(rankKey, UnitSex("player"))) or _G[rankKey]) or "—"
    local percent = reaction == EXALTED and 1 or 0
    local barText = rank
    local progressText = rank
    if faction and reaction ~= EXALTED then
        local current, minimum, maximum = faction.currentStanding, faction.currentReactionThreshold,
            faction.nextReactionThreshold
        if current and minimum and maximum and maximum > minimum then
            local total = maximum - minimum
            local progress = math.max(0, math.min(current, maximum) - minimum)
            percent = progress / total
            barText = string.format("%d/%d", progress, total)
            progressText = string.format("%s  %s", rank, barText)
        end
    end
    local _, activeCount, pendingReputation = WaylaidWrits.ActiveQuests()
    row.pendingText = nil
    if pendingReputation > 0 then
        barText = string.format("%s  %s+%d|r", barText, ns.Config.COLOR_PROFIT, pendingReputation)
        row.pendingText = Text("waylaid_writs.active_summary", activeCount, pendingReputation)
    end
    local color = reaction and FACTION_BAR_COLORS and FACTION_BAR_COLORS[reaction]
    row.bar.Fill:SetVertexColor(color and color.r or 1, color and color.g or 1, color and color.b or 1)
    row.bar:SetFillPercent(percent)
    row.bar:SetText(barText)
    row.label:SetText(name)
    row.progressText = progressText
end

function WaylaidTab.RefreshStatus()
    local status = tab and tab.status
    if not status or not status:IsVisible() then return end

    local side = UnitFactionGroup and UnitFactionGroup("player")
    local entry = TRADE_FACTIONS[side]
    status.reputation:SetShown(entry ~= nil)
    if entry then
        local getFaction = C_Reputation and C_Reputation.GetFactionDataByID
        local faction = getFaction and getFaction(entry.id)
        UpdateReputation(status.reputation, entry, faction)
    end

    local currency = C_CurrencyInfo and C_CurrencyInfo.GetCurrencyInfo and C_CurrencyInfo.GetCurrencyInfo(FAVOR_ID)
    status.balance.label:SetText(currency and currency.name or Text("waylaid.favor_name"))
    local icon = currency and currency.iconFileID or FAVOR_ICON
    local amount = currency and currency.quantity or "—"
    status.balance.value:SetText(string.format("|T%s:14:14|t %s", icon, amount))
end

local function CreateTab(header, index, view)
    local button = CreateFrame("Button", "PRRWaylaidTab" .. index, header)
    button:SetSize(TAB_WIDTH, TAB_HEIGHT)
    button.label = button:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    button.label:SetPoint("CENTER")
    button.label:SetText(Text(view.title))

    button.activeFill = button:CreateTexture(nil, "BACKGROUND")
    button.activeFill:SetAllPoints()
    button.activeFill:SetColorTexture(1, 0.82, 0, 0.12)

    button.activeLine = button:CreateTexture(nil, "ARTWORK")
    button.activeLine:SetPoint("BOTTOMLEFT")
    button.activeLine:SetPoint("BOTTOMRIGHT")
    button.activeLine:SetHeight(ACTIVE_LINE_HEIGHT)
    button.activeLine:SetColorTexture(1, 0.82, 0, 0.85)

    local highlight = button:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetAllPoints()
    highlight:SetColorTexture(1, 1, 1, 0.10)
    button:SetHighlightTexture(highlight)

    button:SetScript("OnClick", function()
        ns.db.settings.planner.waylaidTab = view.id
        ns.Components.ItemWindow.ApplySize()
        WaylaidTab.Refresh()
    end)
    return button
end

function WaylaidTab.Refresh()
    if not tab then return end
    local selected = ns.db.settings.planner.waylaidTab
    for _, view in ipairs(views) do
        local isSelected = view.id == selected
        local button = tab.buttons[view.id]
        button.activeFill:SetShown(isSelected)
        button.activeLine:SetShown(isSelected)
        button.label:SetFontObject(isSelected and GameFontHighlightSmall or GameFontNormalSmall)
        tab.pages[view.id]:SetShown(isSelected)
        if isSelected then view.component.Refresh() end
    end
    WaylaidTab.RefreshStatus()
end

function WaylaidTab.Create(parent)
    tab = CreateFrame("Frame", nil, parent)
    tab:SetAllPoints()
    local header = CreateFrame("Frame", nil, tab)
    header:SetPoint("TOPLEFT")
    header:SetPoint("TOPRIGHT")
    header:SetHeight(HEADER_HEIGHT)

    local content = CreateFrame("Frame", nil, tab)
    content:SetPoint("TOPLEFT", header, "BOTTOMLEFT")
    content:SetPoint("BOTTOMRIGHT")

    local previous
    tab.buttons = {}
    tab.pages = {}
    for index, view in ipairs(views) do
        local button = CreateTab(header, index, view)
        if previous then
            button:SetPoint("LEFT", previous, "RIGHT", TAB_GAP, 0)
        else
            button:SetPoint("TOPLEFT", 0, -(HEADER_HEIGHT - TAB_HEIGHT) / 2)
        end
        tab.buttons[view.id] = button
        previous = button
    end
    for _, view in ipairs(views) do
        tab.pages[view.id] = view.component.Create(content, previous)
    end
    tab.status = CreateStatus(header)
    return tab
end
end)
