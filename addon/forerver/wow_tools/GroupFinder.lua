-- Blizzard_GroupFinder_VanillaStyle, Forever 1.60.1.71619. Leave searches and invites to Blizzard.
local SEARCH_TIMEOUT = 8
local pending

local function Recover(frame, request)
    if request ~= pending then return end
    pending = nil
    if frame ~= LFGBrowseFrame or frame:IsForbidden() then return end
    local message = LFG_LIST_SEARCH_FAILED
    if not frame.searchFailed then
        message = frame.searching and "搜索超时，请点击右上角刷新重试。" or "队伍列表加载失败，请点击刷新重试。"
    end

    -- Clear the native re-entry guard as well as the spinner. Late replies still
    -- run the original event handler and replace this message.
    if frame.searching then frame.searching = false end
    frame.SearchingSpinner:Hide()
    frame.RefreshButton:SetEnabled(true)
    frame.NoResultsFound:SetText(message)
    frame.NoResultsFound:Show()
end

local function OnResultsUpdated(frame)
    if frame:IsForbidden() or not frame.searching then
        pending = nil
        return
    end
    frame.NoResultsFound:Hide()
    if pending then return end -- Reopening the tab redraws the same request.
    local request = {}
    -- Forever tree rows may contain secret member counts. Leave the provider,
    -- search results and any redraw entirely to the native event handler.
    pending = request
    C_Timer.After(SEARCH_TIMEOUT, function() Recover(frame, request) end)
end

local function Install()
    local frame = LFGBrowseFrame
    if not frame or frame:IsForbidden() or type(frame.UpdateResults) ~= "function" then return end
    hooksecurefunc(frame, "UpdateResults", OnResultsUpdated)
    -- OnLoad may already have started a search for the player's listing.
    OnResultsUpdated(frame)
    local events = CreateFrame("Frame")
    events:RegisterEvent("LFG_LIST_SEARCH_RESULTS_RECEIVED")
    events:RegisterEvent("LFG_LIST_SEARCH_FAILED")
    events:SetScript("OnEvent", function()
        local request = pending
        if not request then return end
        -- Normal rendering clears pending. Recover only if native sorting or
        -- drawing stopped after the event cleared the searching flag.
        C_Timer.After(0, function()
            if not frame.searching then Recover(frame, request) end
        end)
    end)
end

EventUtil.ContinueOnAddOnLoaded("Blizzard_GroupFinder_VanillaStyle", Install)
