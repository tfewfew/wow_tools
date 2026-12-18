-- Blizzard_GroupFinder_VanillaStyle, Forever 1.60.1.71542. Leave searches and invites to Blizzard.
local SEARCH_TIMEOUT = 8
local pending

local function MatchesSelection(frame, info)
    local dropdown = frame.ActivityDropdown
    for _, id in ipairs(info.activityIDs) do
        if #dropdown.selectedValues > 0 then
            if dropdown:ValueIsSelected(id) then return true end
        else
            local activity = C_LFGList.GetActivityInfoTable(id)
            if activity and activity.categoryID == frame.CategoryDropdown:GetValue() then return true end
        end
    end
    return false
end

-- GetSearchResultInfo can return nothing between receiving IDs and sorting them.
-- Skip vanished entries and let the native tree list renderer build its own rows.
local function RestoreResults(frame, previous)
    if C_ChatInfo.InChatMessagingLockdown() then return false end
    local _, ids = C_LFGList.GetFilteredSearchResults()
    local results, fresh = {}, false
    for _, id in ipairs(ids) do
        local info = C_LFGList.GetSearchResultInfo(id)
        if info and not info.isDelisted and MatchesSelection(frame, info) then
            results[#results + 1] = id
            if not previous[id] then fresh = true end
        end
    end
    -- Without a completion event the API may still hold the previous search.
    if #results == 0 or (frame.searching and not fresh) then return false end
    -- Keep the original ID order available if the native comparator fails.
    local sorted = {unpack(results)}
    if pcall(LFGBrowseUtil_SortSearchResults, sorted) then results = sorted end
    frame.searching = false
    frame.results, frame.totalResults = results, #results
    frame:UpdateResults()
    return true
end

local function Recover(frame, request)
    if request ~= pending then return end
    pending = nil
    if frame ~= LFGBrowseFrame or frame:IsForbidden() then return end
    local message = LFG_LIST_SEARCH_FAILED
    if not frame.searchFailed then
        message = frame.searching and "搜索超时，请点击右上角刷新重试。" or "队伍列表加载失败，请点击刷新重试。"
        local ok, restored = pcall(RestoreResults, frame, request)
        if ok and restored then return end
    end

    -- Clear the native re-entry guard as well as the spinner. Late replies still
    -- run the original event handler and replace this message.
    frame.searching, frame.searchFailed = false, true
    frame.SearchingSpinner:Hide()
    frame.RefreshButton:SetEnabled(true)
    frame.NoResultsFound:SetText(message)
    frame.NoResultsFound:Show()
    -- Discard any partially built rows left by an interrupted update.
    if frame.ScrollBox:GetDataProvider() then frame.ScrollBox:RemoveDataProvider() end
end

local function OnResultsUpdated(frame)
    if frame:IsForbidden() or not frame.searching then
        pending = nil
        return
    end
    frame.NoResultsFound:Hide()
    if pending then return end -- Reopening the tab redraws the same request.
    local request = {}
    for _, id in ipairs(frame.results) do request[id] = true end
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
