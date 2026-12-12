local module = {}
WoWTools.modules.macro_generator = module

local macroPrefix = "#showtooltip\n/cast [@mouseover,exists][@target,exists][@focus,exists][@player,exists] "
local weaponMacroFormat = "#showtooltip [mod:alt] %s; %s\n"
    .. "/use [mod:alt] %s; %s\n"
    .. "/use [btn:1] 16; [btn:2] 17"
local questionMarkIcon = 134400
local maxNameBytes = 16
local maxBodyBytes = 255
local weaponGroupWidth = 456

local function GetSpellName(slot, bookType, spellID)
    if spellID and spellID > 0 then
        return C_Spell.GetSpellName(spellID)
    end
    local banks = Enum.SpellBookSpellBank
    local bank = type(bookType) == "number" and bookType
        or bookType == "spell" and banks.Player
        or bookType == "pet" and banks.Pet
    if slot and bank then
        return C_SpellBook.GetSpellBookItemName(slot, bank)
    end
end

local function GetMacroLimits()
    local limits = Constants.MacroConsts
    return limits.MAX_ACCOUNT_MACROS, limits.MAX_CHARACTER_MACROS
end

local function TrimName(name, limit)
    local length = math.min(#name, limit)
    -- Do not leave an incomplete UTF-8 character at the name limit.
    local nextByte = name:byte(length + 1)
    while nextByte and nextByte >= 128 and nextByte < 192 do
        length = length - 1
        nextByte = name:byte(length + 1)
    end
    return name:sub(1, length)
end

local function FindOrCreateMacro(baseName, body)
    if #body > maxBodyBytes then
        return nil, "宏文本超过长度上限。"
    end

    local accountLimit, characterLimit = GetMacroLimits()
    local _, characterCount = GetNumMacros()
    for index = accountLimit + 1, accountLimit + characterCount do
        local _, _, existingBody = GetMacroInfo(index)
        if existingBody == body then
            return index
        end
    end
    if characterCount >= characterLimit then
        return nil, "角色专用宏已满，请腾出一个位置后再试。"
    end

    local name = TrimName(baseName, maxNameBytes)
    local number = 2
    while GetMacroIndexByName(name) > 0 do
        local suffix = " " .. number
        name = TrimName(baseName, maxNameBytes - #suffix) .. suffix
        number = number + 1
    end

    local ok, index = pcall(CreateMacro, name, questionMarkIcon, body, true)
    if not ok or type(index) ~= "number" or index <= accountLimit then
        return nil, "创建角色专用宏失败。"
    end
    return index
end

local function OfferMacro(index, label, status)
    local ok = pcall(PickupMacro, index)
    if ok and GetCursorInfo() == "macro" then
        status:SetText(label .. "已在鼠标上，点击动作条空位放置。")
    else
        status:SetText(label .. "已保存，请从角色专用宏列表拖到动作条。")
    end
end

local function CreateItemDrop(parent, label, status)
    local slot = CreateFrame("Button", nil, parent)
    slot:SetSize(52, 52)
    slot:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")

    local background = slot:CreateTexture(nil, "BACKGROUND")
    background:SetAllPoints()
    background:SetTexture("Interface\\PaperDoll\\UI-Backpack-EmptySlot")

    local icon = slot:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("TOPLEFT", 3, -3)
    icon:SetPoint("BOTTOMRIGHT", -3, 3)

    local prompt = slot:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    prompt:SetPoint("CENTER")
    prompt:SetText("拖入\n道具")

    local caption = slot:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    caption:SetPoint("TOP", slot, "BOTTOM", 0, -5)
    caption:SetText(label)

    local function ReceiveItem(self)
        local kind, itemID = GetCursorInfo()
        if kind ~= "item" or type(itemID) ~= "number" then
            status:SetText("请从背包拖入一个道具。")
            return
        end

        local name = C_Item.GetItemInfo(itemID)
        if not name or name == "" then
            status:SetText("道具信息尚未加载，请稍后再试。")
            return
        end

        self.itemID, self.itemName = itemID, name
        icon:SetTexture(C_Item.GetItemIconByID(itemID) or questionMarkIcon)
        prompt:Hide()
        status:SetText("")
        ClearCursor()
    end
    slot:SetScript("OnReceiveDrag", ReceiveItem)
    slot:SetScript("OnClick", ReceiveItem)
    slot:SetScript("OnEnter", function(self)
        if self.itemID then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetItemByID(self.itemID)
            GameTooltip:Show()
        end
    end)
    slot:SetScript("OnLeave", function(self)
        if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
    end)
    return slot
end

local function BuildWeaponMacroGroup(page, anchor)
    local group = CreateFrame("Frame", nil, page, "BackdropTemplate")
    group:SetSize(weaponGroupWidth, 144)
    group:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -44)
    group:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Buttons\\WHITE8X8",
        edgeSize = 1,
    })
    group:SetBackdropColor(0, 0, 0, 0.25)
    group:SetBackdropBorderColor(0.48, 0.51, 0.56, 1)

    local title = group:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    title:SetPoint("TOPLEFT", 12, -10)
    title:SetText("武器道具宏（左键主手，右键副手）")

    local status = group:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    status:SetPoint("TOPLEFT", group, "TOPLEFT", 12, -120)
    status:SetPoint("TOPRIGHT", group, "TOPRIGHT", -12, -120)
    status:SetJustifyH("LEFT")

    local normal = CreateItemDrop(group, "默认道具", status)
    normal:SetPoint("TOPLEFT", 52, -34)
    local alt = CreateItemDrop(group, "按住 Alt 时的道具", status)
    alt:SetPoint("LEFT", normal, "RIGHT", 80, 0)

    local generate = CreateFrame("Button", nil, group, "UIPanelButtonTemplate")
    generate:SetSize(100, 32)
    generate:SetPoint("LEFT", alt, "RIGHT", 68, 0)
    generate:SetText("生成宏")
    generate:SetScript("OnClick", function()
        if InCombatLockdown() then
            status:SetText("脱离战斗后再生成宏。")
            return
        end
        if GetCursorInfo() then
            status:SetText("请先放下鼠标上的物品或宏。")
            return
        end
        if not normal.itemName or not alt.itemName then
            status:SetText("请分别拖入默认道具和 Alt 道具。")
            return
        end

        local body = weaponMacroFormat:format(alt.itemName, normal.itemName, alt.itemName, normal.itemName)
        local index, message = FindOrCreateMacro("武器道具", body)
        if index then
            OfferMacro(index, "武器道具宏", status)
        else
            status:SetText(message)
        end
    end)
end

function module.BuildSettings(parent)
    local page = CreateFrame("Frame", nil, parent)
    page:SetAllPoints(parent)

    local hint = page:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    hint:SetPoint("TOPLEFT", 20, -16)
    hint:SetText("从法术书拖入法术。鼠标指向 → 当前目标 → 焦点 → 自己")

    local drop = CreateFrame("Button", nil, page, "UIPanelButtonTemplate")
    drop:SetSize(220, 48)
    drop:SetPoint("TOPLEFT", hint, "BOTTOMLEFT", 0, -16)
    drop:SetText("拖放生成指向宏")

    local open = CreateFrame("Button", nil, page, "UIPanelButtonTemplate")
    open:SetSize(132, 32)
    open:SetPoint("LEFT", drop, "RIGHT", 12, 0)
    open:SetText("打开宏面板")
    open:SetScript("OnClick", function()
        ShowMacroFrame()
        if MacroFrame and MacroFrame:IsShown() then
            WoWTools.settings.window:Hide()
            if SettingsPanel and SettingsPanel:IsShown() then
                HideUIPanel(SettingsPanel)
            end
        end
    end)

    local status = page:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    status:SetPoint("TOPLEFT", drop, "BOTTOMLEFT", 0, -12)
    status:SetWidth(weaponGroupWidth)
    status:SetJustifyH("LEFT")
    status:SetWordWrap(true)

    drop:SetScript("OnReceiveDrag", function()
        if InCombatLockdown() then
            status:SetText("脱离战斗后再拖入法术。")
            return
        end

        local kind, slot, bookType, spellID = GetCursorInfo()
        local name = kind == "spell" and GetSpellName(slot, bookType, spellID)
        if not name or name == "" then
            status:SetText("请从法术书拖入一个法术。")
            return
        end

        local index, message = FindOrCreateMacro(name, macroPrefix .. name)
        if not index then
            status:SetText(message)
            return
        end

        ClearCursor()
        OfferMacro(index, name .. "的宏", status)
    end)
    BuildWeaponMacroGroup(page, drop)
    return page
end
