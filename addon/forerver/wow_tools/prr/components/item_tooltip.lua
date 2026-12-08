WoWTools.prr.RegisterSource(function(...)
-- item_tooltip.lua -- the lines this addon adds to an item tooltip:
--
--   Crafted by Leatherworking [75][105][125][145]
--     2 x Light Leather, 1 x Coarse Thread
--   Reagent for:
--     Leatherworking: Light Armor Kit, Handstitched Leather Boots and 9 more
--
--   Skill levels: [190][225][245][265]               PRR   (a pattern / formula:
--                                       what it teaches and the reagents the game shows itself)
--
--   Disenchant                                   PRR
--     Strange Dust                     80%  x1-2  1s 00c
--     Lesser Magic Essence             20%  x1-2  5s 00c
--     Average                          12s 50c
--
--   Auction(PRR)[12.10 14:30]          4s 00c
--
-- Lists are cut to Config limits; with Shift held -- everything.

local ADDON, ns = ...
ns.Components = ns.Components or {}

local Config = ns.Config
local GameData = ns.GameData
local ItemNames = ns.Dataflows.ItemNames
local RecipeIndex = ns.Dataflows.RecipeIndex
local CraftPlanner = ns.Dataflows.CraftPlanner
local WaylaidCrates = ns.Dataflows.WaylaidCrates
local Text = ns.Localization.Text

local ItemTooltip = {}
ns.Components.ItemTooltip = ItemTooltip

local LOADING_NAME = "..."
local INDENT = "  "
local ADDON_MARK = Config.COLOR_ADDON_MARK .. ns.Constants.ADDON_SHORT_TITLE .. "|r"
local RECIPE_COST_SPACER_FONT_SIZE = 1   -- with the normal line spacing, a 3 px gap

-- The profession with the skill levels of the recipe: [learn][yellow][green][gray].
local function ProfessionTitle(recipe)
    local title = Config.COLOR_PROFESSION .. GameData.ProfessionName(recipe.profession) .. "|r"
    local levels = ns.db.settings.showSkillLevels and ns.SkillRange.Text(recipe)
    if levels then
        title = title .. " " .. levels
    end
    return title
end

local function ReagentsText(recipe)
    if not recipe.reagents then
        return Config.COLOR_HINT .. Text("tooltip.reagents_unknown") .. "|r"
    end
    local parts = {}
    for _, reagent in ipairs(recipe.reagents) do
        local name = ItemNames.ItemName(reagent[1]) or LOADING_NAME
        table.insert(parts, Text("tooltip.reagent", reagent[2], name))
    end
    return Config.COLOR_TEXT .. table.concat(parts, ", ") .. "|r"
end

-- A recipe item's native tooltip already shows what it teaches. Append PRR's
-- skill thresholds and the integrated Forever learning sources.
local function AddTeaches(tooltip, recipes, showLevels)
    for _, recipe in ipairs(recipes) do
        local levels = showLevels and ns.SkillRange.Text(recipe)
        if levels then
            tooltip:AddDoubleLine(Config.COLOR_HEADER .. Text("tooltip.skill_levels") .. "|r " .. levels,
                Config.COLOR_ADDON_MARK .. ns.Constants.ADDON_SHORT_TITLE .. "|r")
        end
        ns.RecipeSources.AddTooltip(tooltip, recipe)
    end
end

local function RecipeCostText(recipe, requirePrice)
    local settings = ns.db.settings
    if not settings.showRecipeCost or not recipe or not recipe.reagents or #recipe.reagents == 0 then return nil end
    if settings.recipeCostHiddenProfessions[recipe.profession] then return nil end

    local evaluation = CraftPlanner.Evaluate(recipe, ns.Dataflows.AuctionPrices.GetLatest)
    if requirePrice and evaluation.missing == #recipe.reagents then return nil end
    local cost = ns.Components.SkillZones.CostValueText(evaluation, false)
    return Config.COLOR_HEADER .. Text("tooltip.recipe_reagents") .. "|r " .. cost
end

local AddRecipeCostLine
local function AddCraftedBy(tooltip, recipes, showAll)
    local shown = #recipes
    if not showAll then
        shown = math.min(shown, Config.TOOLTIP_CRAFTED_RECIPES)
    end
    for i = 1, shown do
        local recipe = recipes[i]
        local title = Config.COLOR_HEADER .. Text("tooltip.crafted_by") .. "|r "
            .. ProfessionTitle(recipe)
        if recipe.count > 1 then
            title = title .. Config.COLOR_TEXT .. " " .. Text("tooltip.created_count", recipe.count) .. "|r"
        end
        tooltip:AddDoubleLine(title, ADDON_MARK)
        tooltip:AddLine(INDENT .. ReagentsText(recipe), 1, 1, 1, true)
        ns.RecipeSources.AddTooltip(tooltip, recipe)
        local costText = RecipeCostText(recipe, true)
        if costText then
            AddRecipeCostLine(tooltip, costText)
        end
    end
    if shown < #recipes then
        tooltip:AddLine(INDENT .. Config.COLOR_HINT .. Text("tooltip.more_shift", #recipes - shown) .. "|r")
    end
end

local function AddReagentFor(tooltip, recipes, showAll)
    tooltip:AddLine(Config.COLOR_HEADER .. Text("tooltip.reagent_for") .. "|r")
    for _, group in ipairs(RecipeIndex.GroupByProfession(recipes)) do
        local shown = #group.recipes
        if not showAll then
            shown = math.min(shown, Config.TOOLTIP_RECIPES_PER_PROFESSION)
        end

        local names = {}
        for i = 1, shown do
            table.insert(names, ItemNames.RecipeName(group.recipes[i]) or LOADING_NAME)
        end
        local line = INDENT .. Config.COLOR_PROFESSION .. group.name .. "|r"
            .. Config.COLOR_TEXT .. ": " .. table.concat(names, ", ") .. "|r"
        if shown < #group.recipes then
            line = line .. Config.COLOR_HINT .. " " .. Text("tooltip.more_shift", #group.recipes - shown) .. "|r"
        end
        tooltip:AddLine(line, 1, 1, 1, true)
    end
end

-- an empty gap at the end of the price: the price stands 2 pixels left, even
-- with the prices of the other addons (Vendor, Auction) above it -- a 2x1
-- corner of the copper coin, empty (the coin is round)
local PRICE_END_GAP = "|TInterface\\MoneyFrame\\UI-CopperIcon:1:2:0:0:16:16:0:1:0:1|t"

-- "Auction(PRR)[12.10 14:30]   4s 00c" -- the lowest buyout per item seen by
-- the planner's scan (dataflows/auction_prices.lua), with every coin down to
-- copper; nothing for an item never seen on sale.
local function AddAuctionPrice(tooltip, itemID)
    local price = ns.Dataflows.AuctionPrices.Get(itemID)
    if not price then return false end
    local seenAt = ns.Dataflows.AuctionPrices.SeenAt(itemID)
    local title = Config.COLOR_HEADER .. Text("tooltip.auction_price") .. "|r"
    if seenAt then
        title = title .. Config.COLOR_HINT .. "[" .. date(Config.PLANNER_DATE_FORMAT, seenAt) .. "]|r"
    end
    -- the right side is yellow by default: the price in white
    tooltip:AddDoubleLine(title, ns.Utilities.Money(price) .. PRICE_END_GAP, 1, 1, 1, 1, 1, 1)
    return true
end

local function ChanceText(result)
    local amount = result[3] == result[4] and ("x" .. result[3]) or ("x" .. result[3] .. "-" .. result[4])
    return string.format("%g%%  %s", result[2], amount)
end

-- "Disenchant" (with a dim "PRR" at the right: whose lines these are) -- the
-- materials with their chances and amounts (dataflows/disenchant.lua); with
-- showPrice -- the auction price of one material at the end of its line and
-- the average worth of a disenchant.
local function AddDisenchant(tooltip, results, showPrice)
    tooltip:AddDoubleLine(Config.COLOR_HEADER .. Text("tooltip.disenchant") .. "|r",
        ADDON_MARK)
    for _, result in ipairs(results) do
        local itemID = result[1]
        local icon = C_Item.GetItemIconByID and C_Item.GetItemIconByID(itemID)
        local iconText = icon and ("|T" .. icon .. ":0|t ") or ""
        local name = ItemNames.ItemName(itemID) or LOADING_NAME
        local right = ChanceText(result)
        local price = showPrice and ns.Dataflows.AuctionPrices.Get(itemID)
        if price then
            right = right .. "  " .. ns.Utilities.Money(price) .. PRICE_END_GAP
        end
        tooltip:AddDoubleLine(INDENT .. iconText .. name, right, 1, 1, 1, 1, 1, 1)
    end
    local average = showPrice and ns.Dataflows.Disenchant.AverageValue(results)
    if average then
        tooltip:AddDoubleLine(INDENT .. Config.COLOR_TEXT .. Text("tooltip.disenchant_average") .. "|r",
            ns.Utilities.Money(average) .. PRICE_END_GAP, 1, 1, 1, 1, 1, 1)
    end
end

local function CratePriceText(cost)
    if cost then
        return ns.Utilities.Money(cost) .. PRICE_END_GAP
    end
    return Config.COLOR_HINT .. Text("skill_zones.no_price") .. "|r"
end

function ItemTooltip.AddWaylaidCrate(tooltip, crate)
    tooltip:AddDoubleLine(Config.COLOR_HEADER .. Text("waylaid_crates.bundle_options") .. "|r", ADDON_MARK)
    for _, bundle in ipairs(crate.bundles) do
        local name = ItemNames.ItemName(bundle.itemID) or LOADING_NAME
        local label = INDENT .. Text("tooltip.reagent", bundle.count, name)
        local price = CratePriceText(bundle.cost)
        if bundle == crate.cheapest then
            price = Config.COLOR_PROFIT .. price .. "|r"
        end
        tooltip:AddDoubleLine(label, price, 1, 1, 1, 1, 1, 1)
    end
    tooltip:AddDoubleLine(Text("waylaid_crates.favor_hint"), tostring(crate.favor), 1, 1, 1, 1, 1, 1)
    tooltip:AddDoubleLine(Text("waylaid_crates.per_favor"), CratePriceText(crate.costPerFavor), 1, 1, 1, 1, 1, 1)
end

-- The recipes of the professions turned on in the settings; nil when none is left.
local function ShownRecipes(recipes)
    if not recipes then return nil end
    local hidden = ns.db.settings.tooltipHiddenProfessions
    if not next(hidden) then return recipes end
    local shown = {}
    for _, recipe in ipairs(recipes) do
        if not hidden[recipe.profession] then
            table.insert(shown, recipe)
        end
    end
    if #shown == 0 then return nil end
    return shown
end

-- A line of space in a tiny font. The tooltip reuses its font strings, so
-- restore their fonts when the tooltip is cleared.
local spacerFonts = {}
local shrunkLines = {}       -- [tooltip][font string] = its font object before
local hookedTooltips = {}

local function SpacerFont(fontSize)
    local font = spacerFonts[fontSize]
    if not font and CreateFont then
        local name = fontSize == Config.TOOLTIP_SPACER_FONT_SIZE and "WoWToolsPRRTooltipSpacerFont"
            or "WoWToolsPRRTooltipSpacerFont" .. fontSize
        font = CreateFont(name)
        local path = GameTooltipText and GameTooltipText:GetFont()
        font:SetFont(path or "Fonts\\FRIZQT__.TTF", fontSize, "")
        spacerFonts[fontSize] = font
    end
    return font
end

local function RestoreLines(tooltip)
    local lines = shrunkLines[tooltip]
    if not lines then return end
    for line, fontObject in pairs(lines) do
        line:SetFontObject(fontObject)
    end
    shrunkLines[tooltip] = nil
end

local function ShrinkSpacerLine(tooltip, index, fontSize)
    if not index then return end
    local font = SpacerFont(fontSize)
    if not font then return end
    local line = tooltip.GetLeftLine and tooltip:GetLeftLine(index)
    if not line then
        local name = tooltip.GetName and tooltip:GetName()
        line = name and _G[name .. "TextLeft" .. index]
    end
    if not line then return end
    local lines = shrunkLines[tooltip] or {}
    shrunkLines[tooltip] = lines
    lines[line] = lines[line] or line:GetFontObject() or GameTooltipText
    line:SetFontObject(font)
    if not hookedTooltips[tooltip] then
        hookedTooltips[tooltip] = true
        tooltip:HookScript("OnTooltipCleared", RestoreLines)
    end
end

local function AddSpacer(tooltip)
    tooltip:AddLine(" ")
    local index = tooltip.NumLines and tooltip:NumLines()
    ShrinkSpacerLine(tooltip, index, Config.TOOLTIP_SPACER_FONT_SIZE)
end
ItemTooltip.AddSpacer = AddSpacer   -- the gathering lines end the same way

function AddRecipeCostLine(tooltip, costText)
    tooltip:AddLine(" ")
    local index = tooltip.NumLines and tooltip:NumLines()
    tooltip:AddDoubleLine(costText, ADDON_MARK, 1, 1, 1)
    ShrinkSpacerLine(tooltip, index, RECIPE_COST_SPACER_FONT_SIZE)
end

function ItemTooltip.AddRecipeCost(tooltip, recipe)
    local costText = RecipeCostText(recipe)
    if not costText then return false end
    AddRecipeCostLine(tooltip, costText)
    return true
end

function ItemTooltip.Fill(tooltip, itemID)
    local settings = ns.db.settings
    if not settings.showTooltip or not ns.Utilities.TooltipModeAllows(settings.itemTooltipVisibility) then return end
    local hasPrice = settings.showAuctionPrice and AddAuctionPrice(tooltip, itemID)
    local craftedRecipes = (settings.showCraftedBy or settings.showRecipeCost) and RecipeIndex.CraftedBy(itemID)
    local craftedBy = settings.showCraftedBy and ShownRecipes(craftedRecipes)
    local reagentFor = settings.showReagentFor and ShownRecipes(RecipeIndex.ReagentFor(itemID))
    local taughtRecipes = RecipeIndex.TaughtBy(itemID)
    local teaches = (settings.showSkillLevels or settings.showCraftedBy) and ShownRecipes(taughtRecipes)
    local disenchant = settings.showDisenchant and ns.Dataflows.Disenchant.Results(itemID)
    local crate = WaylaidCrates.ForItem(itemID)
    local hasDetails = craftedBy or reagentFor or teaches or disenchant or crate
    local showAll = IsShiftKeyDown()

    if hasDetails then
        tooltip:AddLine(" ")
    end
    if teaches then
        AddTeaches(tooltip, teaches, settings.showSkillLevels)
    end
    if craftedBy then
        AddCraftedBy(tooltip, craftedBy, showAll)
    end
    if reagentFor then
        AddReagentFor(tooltip, reagentFor, showAll)
    end
    if disenchant then
        AddDisenchant(tooltip, disenchant, settings.showDisenchantPrice)
    end
    if crate then
        ItemTooltip.AddWaylaidCrate(tooltip, crate)
    end
    -- Visible Crafted by entries already include their costs.
    if settings.showRecipeCost and craftedRecipes then
        local remaining = showAll and #craftedRecipes or Config.TOOLTIP_CRAFTED_RECIPES
        for _, recipe in ipairs(craftedRecipes) do
            if not settings.showCraftedBy or settings.tooltipHiddenProfessions[recipe.profession] then
                local costText = RecipeCostText(recipe, true)
                if costText then
                    AddRecipeCostLine(tooltip, costText)
                    hasDetails = true
                    remaining = remaining - 1
                    if remaining == 0 then break end
                end
            end
        end
    end
    for _, recipe in ipairs(taughtRecipes or {}) do
        if ItemTooltip.AddRecipeCost(tooltip, recipe) then
            hasDetails = true
        end
    end
    if hasDetails then
        AddSpacer(tooltip)
    end
    if hasDetails or hasPrice then
        tooltip:Show()
    end
end
end)
