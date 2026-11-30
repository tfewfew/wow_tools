-- Forever 16001: append optional XP details through each native experience bar's text setter.
local module = {}
WoWTools.experienceText = module

-- Total column in GameTables/xp.txt (file 1391661), client 1.60.1.71139.
-- https://wago.tools/api/casc/1391661?download&version=1.60.1.71139
-- Each entry is the XP required to advance from that level to the next.
local levelXP = {
    400, 900, 1400, 2100, 2800, 3600, 4500, 5400, 6500, 7600, 8800, 10100, 11400, 12900, 14400,
    16000, 17700, 19400, 21300, 23200, 25200, 27300, 29400, 31700, 34000, 36400, 38900, 41400,
    44300, 47400, 50800, 54500, 58600, 62800, 67100, 71600, 76100, 80800, 85700, 90700, 95800,
    101000, 106300, 111800, 117500, 123200, 129100, 135100, 141200, 147500, 153900, 160400,
    167100, 173900, 180800, 187900, 195000, 202300, 209800,
}
local goalLevel = 60
local cumulativeXP = {0}
for level, required in ipairs(levelXP) do
    cumulativeXP[level + 1] = cumulativeXP[level] + required
end

local bars = {}
local events = CreateFrame("Frame")
local refreshEvents = {
    "PLAYER_ENTERING_WORLD", "ADDON_LOADED", "PLAYER_XP_UPDATE",
    "UPDATE_EXHAUSTION", "PLAYER_LEVEL_UP", "PLAYER_UPDATE_RESTING",
}

function module.IsEnabled()
    local config = wowDetectorDB and wowDetectorDB.displayFonts
    return type(config) == "table" and config.showRestedXP == true
end

function module.IsPercentEnabled()
    local config = wowDetectorDB and wowDetectorDB.displayFonts
    return type(config) == "table" and config.showXPPercent == true
end

function module.IsJourneyEnabled()
    local config = wowDetectorDB and wowDetectorDB.displayFonts
    return type(config) == "table" and config.showXPJourney == true
end

local function IsActive()
    return module.IsEnabled() or module.IsPercentEnabled() or module.IsJourneyEnabled()
end

local function RequiredXP()
    if type(UnitXPMax) ~= "function" then return nil end
    local ok, maximum = pcall(UnitXPMax, "player")
    if not ok or (issecretvalue and issecretvalue(maximum)) then return nil end
    if type(maximum) ~= "number" or maximum ~= maximum or maximum <= 0 or maximum >= math.huge then
        return nil
    end
    return maximum
end

local function RemainingXP(maximum)
    if type(GetXPExhaustion) ~= "function" then return nil end
    local ok, amount = pcall(GetXPExhaustion)
    if not ok or (issecretvalue and issecretvalue(amount)) then return nil end
    -- Blizzard returns nil when the character has no rested XP left.
    if amount == nil then amount = 0 end
    if type(amount) ~= "number" or amount ~= amount or amount < 0 or amount >= math.huge then
        return nil
    end
    local text = string.format("%.0f", math.floor(amount))
    if maximum then text = text .. "-" .. string.format("%.1f%%", amount / maximum * 100) end
    return text
end

local function CurrentXP(maximum)
    if not maximum or type(UnitXP) ~= "function" then return nil end
    local currentOK, current = pcall(UnitXP, "player")
    if not currentOK or (issecretvalue and issecretvalue(current)) then return nil end
    if type(current) ~= "number" or current ~= current or current < 0 or current >= math.huge
        or current > maximum then return nil end
    return current
end

local function JourneyProgress(current)
    if type(UnitLevel) ~= "function" then return nil end
    local ok, level = pcall(UnitLevel, "player")
    if not ok or (issecretvalue and issecretvalue(level)) then return nil end
    if type(level) ~= "number" or level < 1 or level >= math.huge
        or level ~= math.floor(level) then return nil end

    local total = cumulativeXP[goalLevel]
    local earned = total
    if level < goalLevel then
        if not current then return nil end
        earned = cumulativeXP[level] + current
    end
    return string.format("%.0f/%.0f(%.2f%%)", earned, total, earned / total * 100)
end

local function AppendExperienceInfo(bar, nativeText)
    local record = bars[bar]
    record.nativeText, record.decoratedText = nativeText, nil
    if not IsActive() or (issecretvalue and issecretvalue(nativeText)) then return end
    if type(nativeText) ~= "string" or nativeText == "" then return end
    local maximum = RequiredXP()
    local suffix = module.IsEnabled() and RemainingXP(maximum) or nil
    local showPercent = module.IsPercentEnabled()
    local showJourney = module.IsJourneyEnabled()
    local current = (showPercent or showJourney) and CurrentXP(maximum) or nil
    local percent = showPercent and current and string.format("%.1f%%", current / maximum * 100) or nil
    local journey = showJourney and JourneyProgress(current) or nil
    if suffix or percent or journey then
        local decoratedText = nativeText
        if percent then decoratedText = decoratedText .. "-" .. percent end
        if suffix then decoratedText = decoratedText .. "（" .. suffix .. "）" end
        if journey then decoratedText = decoratedText .. "    " .. journey end
        record.decoratedText = decoratedText
        bar.OverlayFrame.Text:SetText(record.decoratedText)
    end
end

local function Refresh()
    if IsActive() then
        local experience = StatusTrackingBarInfo and StatusTrackingBarInfo.BarsEnum
            and StatusTrackingBarInfo.BarsEnum.Experience
        for _, container in pairs(StatusTrackingBarManager and StatusTrackingBarManager.barContainers or {}) do
            local bar = container.bars and container.bars[experience]
            local text = bar and bar.OverlayFrame and bar.OverlayFrame.Text
            if text and type(text.SetText) == "function" and type(bar.SetBarText) == "function"
                and type(bar.UpdateCurrentText) == "function" and not bars[bar] then
                bars[bar] = {}
                hooksecurefunc(bar, "SetBarText", AppendExperienceInfo)
            end
        end
    end
    -- Rebuild from native data both on refresh and when removing our suffix.
    for bar, record in pairs(bars) do
        if record.decoratedText then
            local text = bar.OverlayFrame.Text
            local current = text:GetText()
            if not (issecretvalue and issecretvalue(current)) and current == record.decoratedText then
                text:SetText(record.nativeText)
            end
            record.decoratedText = nil
        end
        bar:UpdateCurrentText()
        if IsActive() and not record.decoratedText then
            AppendExperienceInfo(bar, bar.OverlayFrame.Text:GetText())
        end
    end
end

local function UpdateEvents()
    local enabled = IsActive()
    for _, event in ipairs(refreshEvents) do
        if enabled then events:RegisterEvent(event)
        else events:UnregisterEvent(event) end
    end
end

local function SetOption(key, enabled)
    if type(wowDetectorDB) ~= "table" then return false, "插件尚未初始化。" end
    if type(wowDetectorDB.displayFonts) ~= "table" then wowDetectorDB.displayFonts = {} end
    wowDetectorDB.displayFonts[key] = enabled == true
    UpdateEvents()
    Refresh()
    return true, enabled and "已开启并自动保存。" or "已关闭并自动保存。"
end

function module.SetEnabled(enabled)
    return SetOption("showRestedXP", enabled)
end

function module.SetPercentEnabled(enabled)
    return SetOption("showXPPercent", enabled)
end

function module.SetJourneyEnabled(enabled)
    return SetOption("showXPJourney", enabled)
end

events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:SetScript("OnEvent", function(_, event, unit)
    if event == "PLAYER_XP_UPDATE" and ((issecretvalue and issecretvalue(unit)) or unit ~= "player") then return end
    if event == "PLAYER_ENTERING_WORLD" then UpdateEvents() end
    Refresh()
    if event == "PLAYER_LEVEL_UP" then
        -- Read the new level's XP requirement again after the level-up event finishes.
        C_Timer.After(0, function()
            if IsActive() then Refresh() end
        end)
    end
end)
