local module = {}
WoWTools.modules.macro_generator = module

local macroPrefix = "#showtooltip\n/cast [@mouseover,exists][@target,exists][@focus,exists][@player,exists] "
local weaponMacroFormat = "#showtooltip [mod:alt] %s; %s\n"
    .. "/use [mod:alt] %s; %s\n"
    .. "/use [btn:1] 16; [btn:2] 17"
local questionMarkIcon = 134400
local maxNameBytes = 16
local maxBodyBytes = 255
local groupWidth = 456
local sequenceSlotCount = 5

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

local function GetCursorSpell()
    local kind, slot, bookType, spellID = GetCursorInfo()
    if kind ~= "spell" then return end
    local name = GetSpellName(slot, bookType, spellID)
    if name and name ~= "" then
        return name, spellID and spellID > 0 and spellID or name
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

local function CreateDropSlot(parent, promptText)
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
    prompt:SetText(promptText)
    slot:SetScript("OnLeave", function(self)
        if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
    end)
    return slot, icon, prompt
end

local function CreateItemDrop(parent, label, status)
    local slot, icon, prompt = CreateDropSlot(parent, "拖入\n道具")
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
    return slot
end

local function CreateMacroGroup(page, anchor, gap, height, label)
    local group = CreateFrame("Frame", nil, page, "BackdropTemplate")
    group:SetSize(groupWidth, height)
    group:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -gap)
    group:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Buttons\\WHITE8X8",
        edgeSize = 1,
    })
    group:SetBackdropColor(0, 0, 0, 0.25)
    group:SetBackdropBorderColor(0.48, 0.51, 0.56, 1)

    local title = group:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    title:SetPoint("TOPLEFT", 12, -10)
    title:SetText(label)

    local status = group:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    status:SetPoint("TOPLEFT", group, "BOTTOMLEFT", 12, 24)
    status:SetPoint("TOPRIGHT", group, "BOTTOMRIGHT", -12, 24)
    status:SetJustifyH("LEFT")
    return group, status
end

local function CreateGenerateButton(group, status, name, buildBody)
    local generate = CreateFrame("Button", nil, group, "UIPanelButtonTemplate")
    generate:SetSize(100, 32)
    generate:SetText("生成宏")
    generate:SetScript("OnClick", function()
        if InCombatLockdown() then
            status:SetText("脱离战斗后再生成宏。")
            return
        end
        if GetCursorInfo() then
            status:SetText("请先放下鼠标上的技能、物品或宏。")
            return
        end
        local body, message = buildBody()
        if not body then
            status:SetText(message)
            return
        end

        local index, errorMessage = FindOrCreateMacro(name, body)
        if index then
            OfferMacro(index, name .. "宏", status)
        else
            status:SetText(errorMessage)
        end
    end)
    return generate
end

local function BuildWeaponMacroGroup(page, anchor)
    local group, status = CreateMacroGroup(page, anchor, 44, 144, "武器道具宏（左键主手，右键副手）")
    local normal = CreateItemDrop(group, "默认道具", status)
    normal:SetPoint("TOPLEFT", 52, -34)
    local alt = CreateItemDrop(group, "按住 Alt 时的道具", status)
    alt:SetPoint("LEFT", normal, "RIGHT", 80, 0)

    local generate = CreateGenerateButton(group, status, "武器道具", function()
        if not normal.itemName or not alt.itemName then
            return nil, "请分别拖入默认道具和 Alt 道具。"
        end
        return weaponMacroFormat:format(alt.itemName, normal.itemName, alt.itemName, normal.itemName)
    end)
    generate:SetPoint("LEFT", alt, "RIGHT", 68, 0)
    return group
end

local function CreateSpellDrop(group, index, status)
    local slot, icon, prompt = CreateDropSlot(group, "技能 " .. index)
    slot:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    local function ReceiveSpell(self, button)
        if button == "RightButton" then
            self.spellName = nil
            icon:SetTexture(nil)
            prompt:Show()
        else
            local name, spell = GetCursorSpell()
            if not name then
                status:SetText("请从法术书拖入一个技能。")
                return
            end
            self.spellName = name
            icon:SetTexture(C_Spell.GetSpellTexture(spell) or questionMarkIcon)
            prompt:Hide()
            ClearCursor()
        end
        if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
        status:SetText("")
    end
    slot:SetScript("OnReceiveDrag", ReceiveSpell)
    slot:SetScript("OnClick", ReceiveSpell)
    slot:SetScript("OnEnter", function(self)
        if self.spellName then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(self.spellName)
            GameTooltip:Show()
        end
    end)
    return slot
end

local function SequenceBody(slots, resetTarget, resetCombat, seconds)
    local names, resets = {}, {}
    for _, slot in ipairs(slots) do
        if slot.spellName then names[#names + 1] = slot.spellName end
    end
    if #names == 0 then return nil, "请至少拖入一个技能。" end
    if seconds then
        local duration = seconds:match("^%d+$") and tonumber(seconds)
        if not duration or duration < 1 then
            return nil, "请填写重置时间，秒数必须为正整数。"
        end
        resets[#resets + 1] = duration
    end
    if resetTarget then resets[#resets + 1] = "target" end
    if resetCombat then resets[#resets + 1] = "combat" end
    local reset = #resets > 0 and "reset=" .. table.concat(resets, "/") .. " " or ""
    return "#showtooltip\n/castsequence " .. reset .. table.concat(names, ", ")
end

local function BuildSequenceMacroGroup(page, anchor)
    local group, status = CreateMacroGroup(page, anchor, 12, 158, "序列宏")
    local hint = group:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    hint:SetPoint("TOPRIGHT", -12, -12)
    hint:SetText("从法术书按顺序拖入技能，跳过空格，右键清空单格。")

    local slots = {}
    for index = 1, sequenceSlotCount do
        local slot = CreateSpellDrop(group, index, status)
        slot:SetPoint("TOPLEFT", 12 + (index - 1) * 64, -34)
        slots[index] = slot
    end

    local reset = group:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    reset:SetPoint("LEFT", group, "TOPLEFT", 12, -111)
    reset:SetText("重置条件")
    local function ResetCheck(label, x)
        local check = CreateFrame("CheckButton", nil, group, "UICheckButtonTemplate")
        check:SetSize(24, 24)
        check:SetPoint("LEFT", group, "TOPLEFT", x, -111)
        check.Text:SetText(label)
        check:SetHitRectInsets(0, -check.Text:GetStringWidth(), 0, 0)
        check:SetChecked(false)
        check:SetScript("OnClick", function() status:SetText("") end)
        return check
    end
    local target = ResetCheck("切换目标", 82)
    local combat = ResetCheck("脱离战斗", 184)
    local resetTime = ResetCheck("时间", 286)
    local seconds = CreateFrame("EditBox", nil, group, "InputBoxTemplate")
    seconds:SetSize(56, 24)
    seconds:SetPoint("LEFT", resetTime, "RIGHT", 48, 0)
    seconds:SetAutoFocus(false)
    seconds:SetNumeric(true)
    seconds:SetMaxLetters(6)
    seconds:SetScript("OnEnterPressed", seconds.ClearFocus)
    seconds:SetScript("OnEscapePressed", seconds.ClearFocus)
    seconds:SetScript("OnTextChanged", function() status:SetText("") end)
    local unit = group:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    unit:SetPoint("LEFT", seconds, "RIGHT", 6, 0)
    unit:SetText("秒")
    local function UpdateTimeInput()
        local enabled = resetTime:GetChecked()
        if enabled then
            status:SetText("从上次使用宏开始计时，达到设定秒数后重置。")
        else
            seconds:ClearFocus()
        end
        seconds:SetEnabled(enabled)
        seconds:SetAlpha(enabled and 1 or 0.5)
        unit:SetAlpha(enabled and 1 or 0.5)
    end
    resetTime:HookScript("OnClick", UpdateTimeInput)
    UpdateTimeInput()

    local generate = CreateGenerateButton(group, status, "序列", function()
        seconds:ClearFocus()
        local duration = resetTime:GetChecked() and seconds:GetText()
        return SequenceBody(slots, target:GetChecked(), combat:GetChecked(), duration)
    end)
    generate:SetPoint("RIGHT", group, "TOPRIGHT", -12, -60)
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
    status:SetWidth(groupWidth)
    status:SetJustifyH("LEFT")
    status:SetWordWrap(true)

    drop:SetScript("OnReceiveDrag", function()
        if InCombatLockdown() then
            status:SetText("脱离战斗后再拖入法术。")
            return
        end

        local name = GetCursorSpell()
        if not name then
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
    local weaponGroup = BuildWeaponMacroGroup(page, drop)
    BuildSequenceMacroGroup(page, weaponGroup)
    return page
end
