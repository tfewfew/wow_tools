local module = {}
WoWTools.modules.macro_generator = module

local macroPrefix = "#showtooltip\n/cast [@mouseover,exists][@target,exists][@focus,exists][@player,exists] "
local questionMarkIcon = 134400
local maxNameBytes = 16
local maxBodyBytes = 255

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

local function FindOrCreateMacro(spellName)
    local body = macroPrefix .. spellName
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

    local name = TrimName(spellName, maxNameBytes)
    local number = 2
    while GetMacroIndexByName(name) > 0 do
        local suffix = " " .. number
        name = TrimName(spellName, maxNameBytes - #suffix) .. suffix
        number = number + 1
    end

    local ok, index = pcall(CreateMacro, name, questionMarkIcon, body, true)
    if not ok or type(index) ~= "number" or index <= accountLimit then
        return nil, "创建角色专用宏失败。"
    end
    return index
end

function module.BuildSettings(parent)
    local page = CreateFrame("Frame", nil, parent)
    page:SetAllPoints(parent)

    local tab = CreateFrame("Button", nil, page, "MinimalTabTemplate")
    tab:SetSize(104, 33)
    tab:SetPoint("TOPLEFT", 16, -8)
    tab.Text:SetText("指向宏")
    tab.Text:SetWordWrap(false)
    local tabs = CreateRadioButtonGroup()
    tabs:AddButton(tab)
    tabs:SelectAtIndex(1)

    local divider = page:CreateTexture(nil, "ARTWORK")
    divider:SetPoint("TOPLEFT", 16, -44)
    divider:SetPoint("TOPRIGHT", -16, -44)
    divider:SetHeight(1)
    divider:SetColorTexture(0.4, 0.4, 0.4, 1)

    local hint = page:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    hint:SetPoint("TOPLEFT", 20, -64)
    hint:SetText("从法术书拖入法术。鼠标指向 → 当前目标 → 焦点 → 自己")

    local drop = CreateFrame("Button", nil, page, "UIPanelButtonTemplate")
    drop:SetSize(220, 48)
    drop:SetPoint("TOPLEFT", hint, "BOTTOMLEFT", 0, -16)
    drop:SetText("拖入法术")

    local status = page:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    status:SetPoint("TOPLEFT", drop, "BOTTOMLEFT", 0, -12)
    status:SetPoint("RIGHT", page, "RIGHT", -16, 0)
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

        local index, message = FindOrCreateMacro(name)
        if not index then
            status:SetText(message)
            return
        end

        ClearCursor()
        local ok = pcall(PickupMacro, index)
        if ok and GetCursorInfo() == "macro" then
            status:SetText(name .. "的宏已在鼠标上，点击动作条空位放置。")
        else
            status:SetText(name .. "的宏已保存，请从角色专用宏列表拖到动作条。")
        end
    end)
    return page
end
