local root = TEST_ROOT or "."
local flavor = TEST_FLAVOR or "forerver"
local directory = root .. "/addon/" .. flavor .. "/wow_tools/ls_toasts/"
local bagUpdate
local addon = {C = {}, D = {}, L = {}, E = {}}
function addon.E:RegisterEvent(event, handler)
    assert(event == "BAG_UPDATE_DELAYED" and type(handler) == "function")
    bagUpdate = handler
end
local frame = {}
local expectedLink = "item:123:0:0:0:0:0:456:0:60:0:0:0:0:0:0"
local otherLink = "item:123:0:0:0:0:0:789:0:60:0:0:0:0:0:0"
local targetBag = flavor == "forerver" and 5 or 4
local bagCalls, linkCalls, anchorCalls, comparisonCalls = 0, 0, 0, 0
local fallbackAnchorCalls, showCalls = 0, 0
local slotCountCalls = 0
local hasItem = true
local hasBagTooltip = true
local lines = 0

function addon.E:GetScreenQuadrant(owner)
    assert(owner == frame)
    return "BOTTOMRIGHT"
end

NUM_BAG_SLOTS = 4
NUM_TOTAL_EQUIPPED_BAG_SLOTS = flavor == "forerver" and 5 or nil
C_Container = {
    GetContainerNumSlots = function(bag)
        assert(type(bag) == "number" and bag >= 0 and bag <= targetBag)
        slotCountCalls = slotCountCalls + 1
        return bag == targetBag and 2 or 0
    end,
    GetContainerItemLink = function(bag, slot)
        assert(bag == targetBag and type(slot) == "number")
        return "|cffffffff|H" .. (hasItem and slot == 2 and expectedLink or otherLink) .. "|h[Item]|h|r"
    end,
}
GameTooltip = {
    SetOwner = function(self, owner, anchor)
        assert(self == GameTooltip and owner == frame and anchor == "ANCHOR_NONE")
        lines = 0
    end,
    ClearAllPoints = function(self) assert(self == GameTooltip) end,
    Hide = function(self) assert(self == GameTooltip) end,
    SetPoint = function(self, point, owner, relativePoint, x, y)
        assert(self == GameTooltip and owner == frame)
        assert(point == "BOTTOMRIGHT" and relativePoint == "TOPLEFT" and x == 2 and y == -2)
        fallbackAnchorCalls = fallbackAnchorCalls + 1
    end,
    SetBagItem = function(self, bag, slot)
        assert(self == GameTooltip and bag == targetBag and slot == 2,
            "Bag tooltip must receive the matching full-link variant and native slot arguments")
        bagCalls = bagCalls + 1
        lines = hasBagTooltip and 1 or 0
    end,
    SetHyperlink = function(self, link)
        assert(self == GameTooltip and link == expectedLink)
        linkCalls = linkCalls + 1
        lines = 1
    end,
    NumLines = function(self) assert(self == GameTooltip); return lines end,
    Show = function(self)
        assert(self == GameTooltip and lines > 0)
        showCalls = showCalls + 1
    end,
}
ContainerFrameItemButton_CalculateItemTooltipAnchors = function(owner, tooltip)
    assert(owner == frame and tooltip == GameTooltip)
    anchorCalls = anchorCalls + 1
end
GameTooltip_ShowCompareItem = function(tooltip)
    assert(tooltip == GameTooltip)
    comparisonCalls = comparisonCalls + 1
end
if flavor == "forerver" then
    TooltipUtil = {ShouldDoItemComparison = function(tooltip)
        assert(tooltip == GameTooltip)
        return true
    end}
    IsModifiedClick = function() error("Forever must use its native TooltipUtil comparison interface") end
else
    TooltipUtil = nil
    IsModifiedClick = function(action) assert(action == "COMPAREITEMS"); return false end
    GetCVarBool = function(name) assert(name == "alwaysCompareItems"); return true end
end

assert(loadfile(directory .. "core/components/tooltip.lua"))("wow_tools", addon)
assert(type(addon.Tooltip.ShowLootItem) == "function")
addon.Tooltip:ShowLootItem(frame, expectedLink)
local initialSlotCountCalls = slotCountCalls
addon.Tooltip:ShowLootItem(frame, expectedLink)
assert(slotCountCalls == initialSlotCountCalls, "Refresh must validate the cached slot directly")
hasItem = false
addon.Tooltip:ShowLootItem(frame, expectedLink)
hasItem = true
bagUpdate()
addon.Tooltip:ShowLootItem(frame, expectedLink)
assert(bagCalls == 3 and linkCalls == 1 and anchorCalls == 4 and comparisonCalls == 4,
    "Loot tooltip bag, hyperlink, anchor or client comparison interface was not bound")

hasBagTooltip = false
addon.Tooltip:ShowLootItem(frame, expectedLink)
assert(bagCalls == 4 and linkCalls == 2 and showCalls == 5,
    "An empty bag tooltip must display the original item hyperlink")

ContainerFrameItemButton_CalculateItemTooltipAnchors = nil
hasBagTooltip = true
addon.Tooltip:ShowLootItem(frame, expectedLink)
assert(fallbackAnchorCalls == 1 and bagCalls == 5 and showCalls == 6,
    "An unavailable container anchor must use the toast anchor and still show the item")
print("PASS: " .. flavor .. " toast item tooltip bag-slot, hyperlink, anchor and native comparison interfaces.")
