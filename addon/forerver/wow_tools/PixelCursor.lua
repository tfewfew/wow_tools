local HARDWARE_CURSOR = "HardwareCursor"
local CURSOR_SIZE = "cursorSizePreferred"
local SIZES = { [0] = 32, 48, 64, 96, 128 }
-- Glint hides the software cursor with a transparent texture from the client data.
local BLANK_CURSORS = {
    "Interface\\WorldMap\\Talador\\Gulrok4",
    "Interface\\AdventureMap\\Shadowlands\\Torghast\\TG93_Floor_MM\\C30",
}

local driver, picture, texture
local active, nativeHidden, changingCursor
local blankIndex = 1
local hardwareBefore, drawnSize, spriteSize
local externalCursor, externalFocus, worldTooltip
local hooksInstalled, fishingPole

local function IsSecret(value)
    return issecretvalue and issecretvalue(value)
end

local function GetFocus()
    local focus = GetMouseFoci()[1]
    if IsSecret(focus) then return nil end
    return focus or WorldFrame
end

local function GiveBackCursor()
    picture:Hide()
    if not nativeHidden then return end

    nativeHidden = false
    changingCursor = true
    ResetCursor()
    changingCursor = false
end

local function RememberExternalCursor(requested, setter, ...)
    if not active or changingCursor then return end
    externalCursor = requested
    externalFocus = requested and GetFocus() or nil
    local wasHidden = nativeHidden
    nativeHidden = false
    picture:Hide()
    if not wasHidden then return end

    -- CURSOR_CHANGED can run before this post-hook. Restore the caller's cursor
    -- in case that event reapplied the blank texture during the original call.
    changingCursor = true
    local ok, result = pcall(setter, ...)
    if not ok or result == false then ResetCursor() end
    changingCursor = false
end

local function InstallHooks()
    if hooksInstalled then return end
    hooksecurefunc("SetCursor", function(name)
        RememberExternalCursor(IsSecret(name) or name ~= nil, SetCursor, name)
    end)
    hooksecurefunc("SetCursorByMode", function(mode)
        RememberExternalCursor(IsSecret(mode) or mode ~= Enum.Cursormode.PointCursor, SetCursorByMode, mode)
    end)
    hooksecurefunc("ResetCursor", function()
        RememberExternalCursor(false, ResetCursor)
    end)
    UIParent:HookScript("OnHide", function()
        if active then GiveBackCursor() end
    end)
    hooksInstalled = true
end

local function SetSprite()
    local size = SIZES[tonumber(C_CVar.GetCVar(CURSOR_SIZE))]
    if not size then
        return false, "自动光标尺寸未向插件提供像素值。请先在游戏设置中选择明确的光标尺寸。"
    end
    local atlas = "Cursor_Point_" .. size
    if not C_Texture.GetAtlasInfo(atlas) then
        return false, "当前光标尺寸没有可用的像素图。"
    end

    texture:SetAtlas(atlas)
    spriteSize = size
    drawnSize = nil
    return true
end

local function ReadFishingEquipment()
    fishingPole = false
    local item = GetInventoryItemID("player", 16)
    if IsSecret(item) then
        fishingPole = true
        return
    end
    if not item or not (C_Item and C_Item.GetItemInfoInstant
            and Enum.ItemClass and Enum.ItemWeaponSubclass) then return end

    local _, _, _, _, _, class, subclass = C_Item.GetItemInfoInstant(item)
    fishingPole = class == Enum.ItemClass.Weapon and subclass == Enum.ItemWeaponSubclass.Fishingpole
end

local function UseNativeCursor(focus)
    if externalCursor and focus ~= externalFocus then
        externalCursor, externalFocus = false, nil
    end
    if not focus or not UIParent:IsVisible() or externalCursor
            or InCombatLockdown() or SpellIsTargeting() or InRepairMode()
            or IsUsingGamepad() or IsMouseButtonDown("LeftButton")
            or IsMouseButtonDown("RightButton")
            or (MerchantFrame and MerchantFrame:IsShown())
            or (IsMouselooking and IsMouselooking())
            or C_CVar.GetCVar(HARDWARE_CURSOR) ~= "0"
            or (not nativeHidden and not IsCursorVisible()) then
        return true
    end

    local held = GetCursorInfo()
    if IsSecret(held) or held ~= nil then return true end
    if focus ~= WorldFrame then return false end
    if worldTooltip or fishingPole then return true end

    local mouseover = UnitExists("mouseover")
    if IsSecret(mouseover) or mouseover then return true end
    -- Some interactable scenery uses a game-object token rather than a unit.
    if UnitIsGameObject then
        local okMouse, object = pcall(UnitIsGameObject, "mouseover")
        local okSoft, softObject = pcall(UnitIsGameObject, "softinteract")
        return not okMouse or not okSoft or IsSecret(object) or IsSecret(softObject) or object or softObject
    end
    return false
end

local function HideNativeCursor()
    changingCursor = true
    local ok, result = pcall(SetCursor, BLANK_CURSORS[blankIndex])
    if not ok or result ~= true then
        local other = 3 - blankIndex
        ok, result = pcall(SetCursor, BLANK_CURSORS[other])
        if ok and result == true then blankIndex = other end
    end
    changingCursor = false
    if not ok or result ~= true then return false end
    nativeHidden = true
    return true
end

local function RefreshNativeCursor(event)
    if changingCursor or not nativeHidden then return end
    if UseNativeCursor(GetFocus()) then
        if event == "CURSOR_CHANGED" then nativeHidden = false end
        GiveBackCursor()
    elseif not HideNativeCursor() then
        GiveBackCursor()
    end
end

local function Update()
    if UseNativeCursor(GetFocus()) then
        GiveBackCursor()
        return
    end
    local x, y = GetCursorPosition()
    local scale = UIParent:GetEffectiveScale()
    if IsSecret(x) or IsSecret(y) or scale <= 0 then
        GiveBackCursor()
        return
    end

    local size = PixelUtil.ConvertPixelsToUIForRegion(spriteSize, picture)
    if drawnSize ~= size then
        picture:SetSize(size, size)
        drawnSize = size
    end
    picture:ClearAllPoints()
    picture:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x / scale, y / scale)
    if not HideNativeCursor() then
        GiveBackCursor()
        return
    end
    picture:Show()
end

local function Disable()
    if not active then return end
    active = false
    driver:SetScript("OnUpdate", nil)
    driver:UnregisterAllEvents()
    GiveBackCursor()
    if hardwareBefore == "1" and C_CVar.GetCVar(HARDWARE_CURSOR) == "0" then
        pcall(C_CVar.SetCVar, HARDWARE_CURSOR, hardwareBefore)
    end
    hardwareBefore = nil
end

local function OnEvent(_, event, value)
    if event == "PLAYER_LOGOUT" then
        Disable()
    elseif event == "PLAYER_EQUIPMENT_CHANGED" then
        if value == 16 then ReadFishingEquipment() end
    elseif event == "CURSOR_CHANGED" or event == "UPDATE_MOUSEOVER_UNIT" then
        RefreshNativeCursor(event)
    elseif event == "WORLD_CURSOR_TOOLTIP_UPDATE" then
        if IsSecret(value) then
            worldTooltip = true
        elseif value ~= Enum.WorldCursorAnchorType.Nameplate then
            worldTooltip = value ~= nil and value ~= Enum.WorldCursorAnchorType.None
        end
        RefreshNativeCursor(event)
    elseif event == "CVAR_UPDATE" and not IsSecret(value) and type(value) == "string" then
        local cvar = value:lower()
        if cvar == HARDWARE_CURSOR:lower() and C_CVar.GetCVar(HARDWARE_CURSOR) ~= "0" then
            Disable()
            print("像素光标试用已关闭。")
        elseif cvar == CURSOR_SIZE:lower() then
            local ok, message = SetSprite()
            if not ok then
                Disable()
                print(message)
            end
        end
    end
end

local function Enable()
    if active then return true end
    if InCombatLockdown() then
        print("请在脱离战斗后开启像素光标试用。")
        return false
    end
    if not (C_CVar and C_Texture and C_TooltipInfo and GetMouseFoci and IsCursorVisible
            and IsUsingGamepad and SetCursor and ResetCursor and SetCursorByMode
            and PixelUtil and PixelUtil.ConvertPixelsToUIForRegion
            and Enum and Enum.Cursormode and Enum.WorldCursorAnchorType) then
        print("当前客户端缺少像素光标试用所需的接口。")
        return false
    end
    if not picture then
        picture = CreateFrame("Frame", nil, UIParent)
        picture:SetFrameStrata("TOOLTIP")
        picture:EnableMouse(false)
        picture:Hide()
        texture = picture:CreateTexture(nil, "OVERLAY")
        texture:SetAllPoints()
        driver = CreateFrame("Frame")
        driver:SetScript("OnEvent", OnEvent)
    end
    local spriteReady, message = SetSprite()
    if not spriteReady then
        print(message)
        return false
    end

    InstallHooks()
    ReadFishingEquipment()
    local before = C_CVar.GetCVar(HARDWARE_CURSOR)
    if before == "1" then
        pcall(C_CVar.SetCVar, HARDWARE_CURSOR, "0")
    end
    if C_CVar.GetCVar(HARDWARE_CURSOR) ~= "0" then
        print("当前客户端无法切换到软件光标。")
        return false
    end
    hardwareBefore = before
    externalCursor, externalFocus = false, nil
    local ok, tooltip = pcall(C_TooltipInfo.GetWorldCursor)
    worldTooltip = not ok or IsSecret(tooltip) or tooltip ~= nil
    active = true
    driver:RegisterEvent("PLAYER_LOGOUT")
    driver:RegisterEvent("CVAR_UPDATE")
    driver:RegisterEvent("CURSOR_CHANGED")
    driver:RegisterEvent("UPDATE_MOUSEOVER_UNIT")
    driver:RegisterEvent("WORLD_CURSOR_TOOLTIP_UPDATE")
    driver:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
    driver:SetScript("OnUpdate", Update)
    return true
end

SLASH_WOWTOOLSPIXELCURSOR1 = "/pixelcursor"
SlashCmdList.WOWTOOLSPIXELCURSOR = function(message)
    local command = message:match("^%s*(%S*)"):lower()
    if command == "on" then
        if Enable() then
            print("像素光标试用已开启（" .. spriteSize .. " px）。输入 /pixelcursor off 关闭。")
        end
    elseif command == "off" then
        Disable()
        print("像素光标试用已关闭。")
    else
        print(active and "像素光标试用已开启。输入 /pixelcursor off 关闭。"
            or "像素光标试用已关闭。输入 /pixelcursor on 开启。")
    end
end
