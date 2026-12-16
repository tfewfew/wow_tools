local module = WoWTools.modules.character_info

local collect = {}
local currentKey, changed, bankOpen, mailboxOpen, auctionOpen, inWorld
local pending = {}
local lastRestSample
local boostedRestRecord, boostedRestExpires
local boostedRestSpellID = 1229451
local dedicatedStudySpellID = 1225469
local dedicatedStudyName = "潜心研究"
local dedicatedStudyCategory = 2615
local dedicatedStudyNode = 110284
local dedicatedStudyEntry = 136844
local dedicatedStudyDuration = 23 * 60 * 60
module.dedicatedStudySpellID = dedicatedStudySpellID
local queued, scanningRecipes
local saltSpellID, saltItemID = 19566, 15846
local cooldownClockPeriod = 2^32 / 1000
local trackedCooldowns = {
    [17187] = {name="奥金锭", profession="炼金术"},
    [18560] = {name="月布", profession="裁缝"},
}
local mailDraft, sentMail, pendingReceived, tradeDraft
local sources = {"背包", "银行", "邮箱"}
module.inventorySources = sources

local function Plain(value)
    return not (issecretvalue and issecretvalue(value))
end

local function Safe(func, ...)
    if type(func) ~= "function" then return nil end
    local ok, value = pcall(func, ...)
    if ok and Plain(value) then return value end
end

local function Number(value)
    if Plain(value) and type(value) == "number" and value >= 0 and value < math.huge then return value end
end

local function Text(value)
    if Plain(value) and type(value) == "string" and value ~= "" then return value end
end

local function Now()
    return Safe(GetServerTime) or time()
end

local function Database()
    if type(wowToolsCharacterInfoDB) ~= "table" then
        wowToolsCharacterInfoDB = {}
    end
    local db = wowToolsCharacterInfoDB
    db.characters = db.characters or {}
    db.tokenPrices = db.tokenPrices or {}
    db.auctionPrices = db.auctionPrices or {}
    return db
end
module.Database = Database

local function RoleKey(name, realm)
    return name .. "@" .. realm:gsub("%s", "")
end

local function Character(name, realm)
    local db = Database()
    local key = RoleKey(name, realm)
    local record = db.characters[key]
    if not record then
        record = {name=name, realm=realm}
        db.characters[key] = record
    end
    return record, key
end

local function RemoveUnlearnedProfessions(record, previous, current)
    if not record.recipes or not current or current == "?" or current == previous then return end
    local known = {}
    for _, skill in ipairs(module.ProfessionEntries(current)) do known[skill.id] = true end
    for _, skill in ipairs(module.ProfessionEntries(previous)) do
        if not known[skill.id] then record.recipes[skill.id] = nil end
    end
end

function module.RecordProfile(profile, recordedAt)
    local record = Character(profile.name, profile.realm)
    RemoveUnlearnedProfessions(record, record.professions, profile.professions)
    RemoveUnlearnedProfessions(record, record.secondarySkills, profile.secondarySkills)
    record.level = profile.level or record.level
    record.classId = profile.classId or record.classId
    record.professions = profile.professions or record.professions
    record.secondarySkills = profile.secondarySkills or record.secondarySkills
    record.bindLocation = profile.bindLocation or record.bindLocation
    if recordedAt then
        record.recordedAt = recordedAt
        record.freeBagSlots = profile.freeBagSlots
        if profile.realmLevel then
            local db = Database()
            db.realmLevels = db.realmLevels or {}
            db.realmLevels[profile.realm] = profile.realmLevel
        end
    elseif profile.freeBagSlots ~= nil then
        record.freeBagSlots = profile.freeBagSlots
    end
    changed = true
end

local function SetIdentity()
    local name, realm = module.PlayerIdentity()
    if not Text(name) or not Text(realm) then return nil end
    local record, key = Character(name, realm)
    currentKey, changed = key, true

    local classOK, _, classFile = pcall(UnitClass, "player")
    if classOK then record.classFile = Text(classFile) or record.classFile end
    local raceOK, race, raceFile, raceId = pcall(UnitRace, "player")
    if raceOK then
        record.race, record.raceFile = Text(race) or record.race, Text(raceFile) or record.raceFile
        record.raceId = Number(raceId) or record.raceId
    end
    local level = Number(Safe(UnitLevel, "player"))
    if level and level > 0 then record.level = level end
    record.faction = Text(Safe(UnitFactionGroup, "player")) or record.faction
    record.sex = Number(Safe(UnitSex, "player")) or record.sex
    return record
end

local function Current()
    return currentKey and Database().characters[currentKey]
end
function module.CurrentKey() return currentKey end

local function Item(id, link, count)
    id, link = Number(id), Text(link)
    id = id or (link and tonumber(link:match("item:(%d+)")))
    if not id or id <= 0 then return nil end
    return {id=id, link=link, count=Number(count) or 1}
end

function module.GetItems(record, source)
    if source == "战团银行" then return Database().sharedBank end
    return record and record.inventory and record.inventory[source]
end

local function SaveItems(record, source, items, extra)
    record.inventory = record.inventory or {}
    record.inventory[source] = {items=items, at=Now(), details=extra}
    changed = true
end

local function CollectContainers(bags)
    if not bags then return nil end
    if not C_Container or not C_Container.GetContainerItemInfo then return nil end
    local rows = {}
    for _, bag in ipairs(bags) do
        local size = Number(Safe(C_Container.GetContainerNumSlots, bag))
        if not size or size > 300 then return nil end
        for slot = 1, size do
            local ok, info = pcall(C_Container.GetContainerItemInfo, bag, slot)
            if not ok or not Plain(info) then return nil end
            if info then
                local row = Item(info.itemID, info.hyperlink, info.stackCount)
                if not row then return nil end
                row.bag, row.slot = bag, slot
                if Plain(info.isBound) and type(info.isBound) == "boolean" then row.bound = info.isBound end
                rows[#rows + 1] = row
            end
        end
    end
    return rows
end

function collect.bags(record)
    if not C_Container then return end
    local count = Number(Safe(C_Container.GetContainerNumSlots, 0))
    if not count or count == 0 then return end
    local items = CollectContainers(module.client.CarriedBags())
    if items then SaveItems(record, "背包", items) end
end

function collect.bank(record)
    if not bankOpen then return end
    local playerBags, sharedBags = module.client.BankBags()
    local items = CollectContainers(playerBags)
    if items then SaveItems(record, "银行", items) end
    if sharedBags and #sharedBags > 0 then
        local shared = CollectContainers(sharedBags)
        if shared then
            Database().sharedBank = {items=shared, at=Now()}
            changed = true
        end
    end
end

function collect.equipment(record)
    if GetAverageItemLevel then
        local _, equipped = GetAverageItemLevel()
        record.itemLevel = Number(equipped) or record.itemLevel
    end
    local items = {}
    for slot = 1, 19 do
        local id, link = Safe(GetInventoryItemID, "player", slot), Safe(GetInventoryItemLink, "player", slot)
        local row = Item(id, link, 1)
        if row then row.slot = slot; items[#items + 1] = row end
    end
    SaveItems(record, "装备", items)
    local loadouts = Safe(module.client.TalentLoadouts)
    if loadouts then
        record.talentLoadouts = loadouts
        record.talents, record.glyphs, record.traitNodes = nil, nil, nil
    end
    if module.client.Runes then
        local runes = Safe(module.client.Runes)
        if runes then record.runes = runes end
    end
    changed = true
end

function collect.guildBank(record)
    if not GuildBankFrame or not GuildBankFrame:IsShown() then return end
    local active = Safe(GetCurrentGuildBankTab)
    if not active or active <= 0 then return end
    record.guildBankTabs = record.guildBankTabs or {}
    local items = {}
    for slot = 1, MAX_GUILDBANK_SLOTS_PER_TAB or 98 do
        local link = Safe(GetGuildBankItemLink, active, slot)
        if link then
            local _, count = GetGuildBankItemInfo(active, slot)
            local item = Item(nil, link, count)
            if item then
                item.bag, item.slot = active, slot
                items[#items + 1] = item
            end
        end
    end
    record.guildBankTabs[active] = items
    local all = {}
    for _, tabItems in pairs(record.guildBankTabs) do
        for _, item in ipairs(tabItems) do all[#all + 1] = item end
    end
    SaveItems(record, "公会银行", all)
end

function collect.mail(record)
    if not mailboxOpen then return end
    local count = Number(Safe(GetInboxNumItems))
    if count == nil then return end
    local items, envelopes = {}, {}
    for index = 1, count do
        local _, _, sender, subject, money, cod, days = GetInboxHeaderInfo(index)
        if not Plain(sender) or not Plain(subject) then return end
        local attachments = {}
        for slot = 1, ATTACHMENTS_MAX_RECEIVE or 16 do
            local _, id, _, quantity, _, _, isCurrency = GetInboxItem(index, slot)
            local item = not isCurrency and Item(id, Safe(GetInboxItemLink, index, slot), quantity)
            if item then
                item.cod, item.slot = (Number(cod) or 0) > 0, slot
                items[#items + 1], attachments[#attachments + 1] = item, item
            end
        end
        local remainingDays = Number(days)
        envelopes[#envelopes + 1] = {sender=Text(sender), subject=Text(subject), money=Number(money),
            cod=Number(cod), expires=remainingDays and Now() + math.floor(remainingDays * 86400),
            items=attachments}
    end
    SaveItems(record, "邮箱", items, envelopes)
end

local function Append(record, field, entry)
    local history = record[field] or {}
    record[field] = history
    history[#history + 1] = entry
    changed = true
end

local function CaptureMailDraft()
    if not mailboxOpen then return end
    mailDraft = {items={}, money=Number(Safe(GetSendMailMoney)), cod=Number(Safe(GetSendMailCOD))}
    for slot = 1, ATTACHMENTS_MAX_SEND or 12 do
        local _, id, _, count = GetSendMailItem(slot)
        local item = Item(id, Safe(GetSendMailItemLink, slot), count)
        if item then mailDraft.items[#mailDraft.items + 1] = item end
    end
end

local function TrackSendMail(recipient, subject)
    if not mailboxOpen or not Text(recipient) or module.Preferences().recordingPaused then return end
    sentMail = mailDraft or {items={}}
    sentMail.recipient, sentMail.subject, sentMail.at = recipient, Text(subject), Now()
end

local function TrackReceivedMail(index, slot, all, money)
    local record = Current()
    if not record or not mailboxOpen or module.Preferences().recordingPaused then return end
    local _, _, sender, subject, coins, cod = GetInboxHeaderInfo(index)
    local envelope = {at=Now(), sender=Text(sender), subject=Text(subject), cod=Number(cod),
        money=(all or money) and Number(coins), items={}}
    if all or slot then
        for attachment = slot or 1, slot or ATTACHMENTS_MAX_RECEIVE or 16 do
            local _, id, _, count, _, _, currency = GetInboxItem(index, attachment)
            local item = not currency and Item(id, Safe(GetInboxItemLink, index, attachment), count)
            if item then envelope.items[#envelope.items + 1] = item end
        end
    end
    if #envelope.items > 0 or (envelope.money or 0) > 0 then
        pendingReceived = pendingReceived or {}
        pendingReceived[#pendingReceived + 1] = envelope
    end
end

local function CaptureTrade()
    local recipient = Text(Safe(GetUnitName, "NPC", true)) or Text(Safe(UnitName, "NPC"))
    local target = TradeFrameRecipientNameText and Text(TradeFrameRecipientNameText:GetText()) or recipient
    if not target then return end
    tradeDraft = {at=Now(), partner=target, outgoing={}, incoming={}, location=Text(Safe(GetZoneText)),
        level=Number(Safe(UnitLevel, "NPC")), class=Text(Safe(UnitClass, "NPC")),
        recipient=recipient or target, guid=Text(Safe(UnitGUID, "NPC")),
        paid=Number(Safe(GetPlayerTradeMoney)), received=Number(Safe(GetTargetTradeMoney))}
    for slot = 1, MAX_TRADABLE_ITEMS or 6 do
        local _, _, outgoing = GetTradePlayerItemInfo(slot)
        local _, _, incoming = GetTradeTargetItemInfo(slot)
        local give = Item(nil, Safe(GetTradePlayerItemLink, slot), outgoing)
        local take = Item(nil, Safe(GetTradeTargetItemLink, slot), incoming)
        if give then tradeDraft.outgoing[#tradeDraft.outgoing + 1] = give end
        if take then tradeDraft.incoming[#tradeDraft.incoming + 1] = take end
    end
end

function module.BoostedRestRemaining(record, online)
    if not online then return Number(record.boostedRestSeconds) end
    if boostedRestRecord ~= record then return end
    local now = Number(Safe(GetTime))
    if now then return math.max(0, math.ceil(boostedRestExpires - now)) end
end

function collect.boostedRest(record)
    local lookup = C_UnitAuras and C_UnitAuras.GetUnitAuraBySpellID
    if type(lookup) ~= "function" then return end
    local ok, aura = pcall(lookup, "player", boostedRestSpellID)
    if not ok or not Plain(aura) or (aura ~= nil and type(aura) ~= "table") then return end
    local expires = aura and Number(aura.expirationTime)
    if aura and (not expires or expires == 0) then return end
    expires = expires or 0
    if boostedRestRecord == record and boostedRestExpires == expires then return end
    boostedRestRecord, boostedRestExpires = record, expires
    record.boostedRestSeconds = module.BoostedRestRemaining(record, true) or record.boostedRestSeconds
    changed = true
end

function collect.overview(record)
    local level = Number(Safe(UnitLevel, "player"))
    if level and level > 0 then record.level = level end
    local maximum = Number(Safe(UnitXPMax, "player"))
    if maximum and maximum > 0 and level and level > 0 then
        local xp = Number(Safe(UnitXP, "player"))
        if xp and xp <= maximum then record.xpMaximum, record.xp = maximum, xp end
        if xp and xp <= maximum and type(GetXPExhaustion) == "function" then
            local ok, amount = pcall(GetXPExhaustion)
            if ok and Plain(amount) then
                local rested = amount == nil and 0 or Number(amount)
                if rested ~= nil then
                    record.restedXP = rested
                    local resting = Safe(IsResting)
                    if type(resting) == "boolean" then
                        lastRestSample = {record=record, maximum=maximum, resting=resting, amount=rested}
                    end
                end
            end
        end
    elseif maximum == 0 and level and level > 0 then
        -- During world teardown UnitXPMax can return zero on an uncapped character.
        local cap = Number(Safe(GetEffectivePlayerMaxLevel)) or Number(Safe(GetMaxPlayerLevel))
            or Number(Safe(GetMaxLevelForLatestExpansion))
        if cap and cap > 0 and level >= cap then
            record.xpMaximum, record.xp, record.restedXP, lastRestSample = 0, nil, nil, nil
        end
    end
    local zone = Text(Safe(GetRealZoneText)) or Text(Safe(GetZoneText))
    local subzone = Text(Safe(GetSubZoneText))
    if zone then record.location = subzone and subzone ~= zone and (zone .. " · " .. subzone) or zone end
    changed = true
end

local function SaveCooldown(record, id, name, remaining, profession)
    local duration = Number(remaining)
    if not Number(id) or duration == nil then return end
    record.cooldowns = record.cooldowns or {}
    local existing = record.cooldowns[id]
    -- Preserve elapsed deadlines for login notices, but trust a ready Salt Shaker over a future deadline.
    if duration == 0 then
        if not name then return end
        if existing and existing.expires ~= nil and
            (id ~= saltSpellID or not Number(existing.expires) or existing.expires <= Now()) then return end
    end
    local expires = duration > 0 and Now() + math.ceil(duration) or 0
    if not existing or existing.expires ~= expires then
        record.cooldowns[id] = {name=name, expires=expires, profession=profession}
        changed = true
    end
end

local function NormalizeSavedCooldowns()
    for _, role in pairs(Database().characters) do
        for id, cooldown in pairs(role.cooldowns or {}) do
            if id == saltSpellID or trackedCooldowns[id] or id == dedicatedStudySpellID then
                -- These short profession timers used raw start times. Repair old records even for offline alts.
                local expires = Number(cooldown.expires)
                if expires and math.abs(expires - Now() - cooldownClockPeriod) < cooldownClockPeriod / 2 then
                    cooldown.expires = math.ceil(expires - cooldownClockPeriod)
                end
            elseif not module.client.recipeCooldownIDs[id] then
                role.cooldowns[id] = nil
            end
        end
    end
end

function module.CanDisplayCooldown(id, cooldown)
    return id ~= dedicatedStudySpellID or cooldown.learned == true
end

local function CooldownClassColor(role)
    local classFile = Text(role.classFile)
    if not classFile then
        local classId = Number(role.classId)
        local info = classId and Safe(C_CreatureInfo and C_CreatureInfo.GetClassInfo, classId)
        if type(info) == "table" then classFile = Text(info.classFile) end
    end
    return classFile and Safe(C_ClassColor and C_ClassColor.GetClassColor, classFile)
end

local function ShowCooldownLines(lines)
    local name = "WoWToolsCharacterCooldownNotice"
    local popup = CreateFrame("Frame", name, UIParent, "BackdropTemplate")
    popup:Hide()
    popup:SetPoint("TOP", UIParent, "TOP", 0, -135)
    popup:SetFrameStrata("DIALOG")
    popup:SetClampedToScreen(true)
    popup:EnableMouse(true)
    module.panelStyle.Backdrop(popup, 0.95)
    UISpecialFrames[#UISpecialFrames + 1] = name

    local label = popup:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    label:SetPoint("TOP", 0, -16)
    label:SetWordWrap(false)
    label:SetNonSpaceWrap(false)
    label:SetMaxLines(1)

    local button = CreateFrame("Button", nil, popup, "UIPanelButtonTemplate")
    button:SetSize(96, 22)
    button:SetPoint("BOTTOM", 0, 12)
    button:SetText(OKAY or "确定")
    button:SetScript("OnClick", function() popup:Hide() end)

    local index = 1
    local function ShowNext()
        local line = lines[index]
        index = index + 1
        local name = line.color and line.color:WrapTextInColorCode(line.name) or line.name
        local message = ("%s 的 %s CD 已经抵达"):format(name, line.cooldown)
        label:SetText((message:gsub("[\r\n]+", " "):gsub("|n", " ")))
        popup:SetSize(math.max(192, math.ceil(label:GetUnboundedStringWidth()) + 32),
            math.ceil(label:GetStringHeight()) + 58)
        popup:Show()
        Safe(PlaySound, SOUNDKIT and SOUNDKIT.IG_MAINMENU_OPEN)
    end

    popup:SetScript("OnHide", function(self)
        if self:IsShown() then return end
        Safe(PlaySound, SOUNDKIT and SOUNDKIT.IG_MAINMENU_CLOSE)
        if lines[index] then C_Timer.After(0, ShowNext) end
    end)
    ShowNext()
end

local function ShowCooldownNotice()
    local stamp = Now()
    local due, nameCounts = {}, {}
    for _, role in pairs(Database().characters) do
        local name = Text(role.name)
        if name then
            local cooldowns = {}
            for id, cooldown in pairs(role.cooldowns or {}) do
                local expires = Number(cooldown.expires)
                if expires and expires > 0 and expires <= stamp and module.CanDisplayCooldown(id, cooldown) then
                    cooldowns[#cooldowns + 1] = Text(cooldown.name) or "法术 #" .. id
                end
            end
            if #cooldowns > 0 then
                due[#due + 1] = {role=role, cooldowns=cooldowns}
                nameCounts[name] = (nameCounts[name] or 0) + 1
            end
        end
    end
    if #due == 0 then return end

    local lines = {}
    for _, entry in ipairs(due) do
        local role = entry.role
        local name, realm = role.name, Text(role.realm)
        if nameCounts[name] > 1 and realm then
            name = name .. "-" .. realm
        end
        local color = CooldownClassColor(role)
        for _, cooldown in ipairs(entry.cooldowns) do
            lines[#lines + 1] = {name=name, cooldown=cooldown, color=color}
        end
    end
    table.sort(lines, function(a, b)
        if a.name == b.name then return a.cooldown < b.cooldown end
        return a.name < b.name
    end)
    ShowCooldownLines(lines)
end

-- A cooldown started before boot can have a start time one unsigned millisecond cycle ahead.
local function CooldownRemaining(start, duration)
    if not Plain(start) or type(start) ~= "number" or not Number(duration) then return end
    if start == 0 and duration == 0 then return 0 end
    if duration <= 2 or duration >= cooldownClockPeriod / 2 then return end
    local elapsed = (GetTime() - start) % cooldownClockPeriod
    if elapsed < duration then return duration - elapsed end
end

local function SpellCooldownRemaining(id)
    local cooldown = Safe(C_Spell and C_Spell.GetSpellCooldown, id)
    if type(cooldown) ~= "table" or not Plain(cooldown.isEnabled) or cooldown.isEnabled == false then return end
    return CooldownRemaining(cooldown.startTime, cooldown.duration)
end

local function SaltItemRemaining()
    local getCooldown = C_Container and C_Container.GetItemCooldown
    if not getCooldown then return end
    local ok, start, duration, enabled = pcall(getCooldown, saltItemID)
    if not ok or not Plain(enabled) or enabled ~= 1 then return end
    local remaining = CooldownRemaining(start, duration)
    if remaining == 0 then
        local count = Number(Safe(C_Item and C_Item.GetItemCount or GetItemCount, saltItemID))
        if not count or count == 0 then return end
    end
    return remaining
end

function collect.salt(record)
    -- Only the carried item can confirm readiness. A spell lookup may report zero even during the item CD.
    local remaining = SaltItemRemaining()
    if remaining == nil then
        remaining = SpellCooldownRemaining(saltSpellID)
        if not remaining or remaining <= 0 then return end
    end
    SaveCooldown(record, saltSpellID, "筛盐", remaining, "制皮")
end

local function ReadCooldownDuration(duration)
    if type(duration) ~= "userdata" and type(duration) ~= "table" then return end
    if Safe(duration.HasSecretValues, duration) then return end
    return Number(Safe(duration.GetRemainingDuration, duration))
end

local function DedicatedStudyRemaining()
    local id = dedicatedStudySpellID
    local spell = C_Spell
    local duration = ReadCooldownDuration(Safe(spell and spell.GetSpellCooldownDuration, id, true))
    if duration and duration > 0 then return duration end

    local remaining = SpellCooldownRemaining(id)
    if remaining and remaining > 0 then return remaining end

    local actionBar = C_ActionBar
    local slots = Safe(actionBar and actionBar.FindSpellActionButtons, id)
    if type(slots) == "table" then
        for _, slot in ipairs(slots) do
            local actionDuration = ReadCooldownDuration(Safe(actionBar.GetActionCooldownDuration, slot, true))
            if actionDuration and actionDuration > 0 then return actionDuration end
        end
    end
    return duration or remaining
end

local function DedicatedStudyLearned()
    local traits = C_Traits
    local configID = Number(Safe(traits and traits.GetConfigIDByTreeID, 1187))
    local node = configID and configID > 0 and Safe(traits.GetNodeInfo, configID, dedicatedStudyNode)
    local entries = type(node) == "table" and node.entryIDsWithCommittedRanks
    local learned
    if Plain(entries) and type(entries) == "table" then
        learned = false
        for _, entryID in ipairs(entries) do
            if not Plain(entryID) then
                learned = nil
            elseif entryID == dedicatedStudyEntry then
                return true
            end
        end
    end
    -- Check the exact player spell when the Legacy tree has not reported the committed entry.
    if Safe(C_SpellBook and C_SpellBook.IsSpellKnown, dedicatedStudySpellID) == true then return true end
    return learned
end

local function SaveDedicatedStudyCooldown(record, remaining)
    local id = dedicatedStudySpellID
    SaveCooldown(record, id, dedicatedStudyName, remaining, "传承")
    record.cooldowns = record.cooldowns or {}
    local cooldown = record.cooldowns[id]
    if not cooldown then
        cooldown = {name=dedicatedStudyName, profession="传承"}
        record.cooldowns[id] = cooldown
    end
    if cooldown.learned ~= true then
        cooldown.learned = true
        changed = true
    end
end

function collect.studyCooldown(record)
    local learned = DedicatedStudyLearned()
    if learned then
        SaveDedicatedStudyCooldown(record, DedicatedStudyRemaining())
    elseif learned == false then
        local cooldown = record.cooldowns and record.cooldowns[dedicatedStudySpellID]
        if cooldown and cooldown.learned ~= false then
            cooldown.learned = false
            changed = true
        end
    end
end

function collect.cooldowns(record)
    collect.studyCooldown(record)
    for id, entry in pairs(trackedCooldowns) do
        local remaining = SpellCooldownRemaining(id)
        if remaining and remaining > 0 then SaveCooldown(record, id, entry.name, remaining, entry.profession) end
    end
    module.client.RecipeCooldowns(trackedCooldowns, function(id, name, remaining, profession)
        local entry = trackedCooldowns[id]
        local duration = Number(remaining)
        if duration and duration > 2 then
            SaveCooldown(record, id, entry and entry.name or name, duration, entry and entry.profession or profession)
        elseif entry and Plain(remaining) and (remaining == nil or duration == 0) then
            SaveCooldown(record, id, entry.name, 0, entry.profession)
        end
    end)
end

function collect.currency(record)
    record.money = Number(Safe(GetMoney)) or record.money
    local currency = Safe(module.client.Currencies)
    if currency then
        record.currency = record.currency or {}
        for name, value in pairs(currency) do record.currency[name] = value end
    end
    changed = true
end

function collect.instances(record)
    local count = Number(Safe(GetNumSavedInstances))
    if not count then return end
    local rows = {}
    for index = 1, count do
        local name, id, reset, _, locked, extended, _, isRaid, size, difficulty, bosses, progress = GetSavedInstanceInfo(index)
        if Text(name) and Number(reset) then
            local encounters = {}
            for boss = 1, Number(bosses) or 0 do
                local bossName, _, defeated = GetSavedInstanceEncounterInfo(index, boss)
                if Text(bossName) then encounters[#encounters + 1] = {name=bossName, defeated=defeated == true} end
            end
            rows[#rows + 1] = {name=name, id=Number(id), expires=Now() + reset, locked=locked == true,
                extended=extended == true, difficulty=Text(difficulty), size=Number(size), isRaid=isRaid == true,
                progress=Number(progress), bosses=Number(bosses), encounters=encounters}
        end
    end
    if GetNumSavedWorldBosses and GetSavedWorldBossInfo then
        for index = 1, GetNumSavedWorldBosses() do
            local name, id, reset = GetSavedWorldBossInfo(index)
            if Text(name) and Number(reset) then
                rows[#rows + 1] = {name=name, id=Number(id), expires=Now() + reset, progress=1, bosses=1}
            end
        end
    end
    record.instances, record.instancesAt, changed = rows, Now(), true
end

function collect.auctions(record)
    if not auctionOpen then return end
    local raw = Safe(C_AuctionHouse and C_AuctionHouse.GetOwnedAuctions)
    local rows = {}
    if type(raw) ~= "table" then
        local legacy = Safe(module.client.OwnedAuctions)
        if legacy then record.auctions, changed = legacy, true end
        return
    end
    for _, auction in ipairs(raw) do
        local row = Item(auction.itemKey and auction.itemKey.itemID, auction.itemLink, auction.quantity)
        if row then
            row.price, row.bid, row.status = Number(auction.buyoutAmount), Number(auction.bidAmount), Number(auction.status)
            row.seconds = Number(auction.timeLeftSeconds)
            rows[#rows + 1] = row
        end
    end
    record.auctions, changed = rows, true
end

local function SaveAuctionPrice(id, price, link)
    if not Number(id) or not Number(price) or price <= 0 then return end
    local db, stamp = Database(), Now()
    db.auctionPrices[id] = db.auctionPrices[id] or {}
    local entries = db.auctionPrices[id]
    local last = entries[#entries]
    if not last or price ~= last.price or stamp - last.at >= 3600 then
        entries[#entries + 1] = {at=stamp, price=math.floor(price), link=Text(link)}
        if #entries > 100 then table.remove(entries, 1) end
        changed = true
    end
end

local function SamplePrice(key, commodity)
    if not auctionOpen or not C_AuctionHouse or not Plain(key) then return end
    local api = C_AuctionHouse
    local id = Number(commodity and key or type(key) == "table" and key.itemID)
    if not id then return end
    local getCount = commodity and api.GetNumCommoditySearchResults or api.GetNumItemSearchResults
    local getResult = commodity and api.GetCommoditySearchResultInfo or api.GetItemSearchResultInfo
    local count = Number(Safe(getCount, key)) or 1
    local best, link
    for index = 1, count do
        local result = Safe(getResult, key, index)
        if type(result) == "table" then
            local total = Number(result.buyoutAmount)
            local price = Number(result.unitPrice) or total and total / math.max(1, Number(result.quantity) or 1)
            if price and price > 0 and (not best or price < best) then
                best, link = price, result.itemLink
                if commodity then break end
            end
        end
    end
    SaveAuctionPrice(id, best, link)
end

local function SampleLegacyPrices()
    if not auctionOpen or not module.client.AuctionPrices then return end
    local prices = Safe(module.client.AuctionPrices)
    for id, item in pairs(prices or {}) do SaveAuctionPrice(id, item.price, item.link) end
end

local function SampleToken()
    local value = Number(Safe(C_WowTokenPublic and C_WowTokenPublic.GetCurrentMarketPrice))
    if not value or value <= 0 then return end
    local prices, now = Database().tokenPrices, Now()
    local previous = prices[#prices]
    if not previous or previous.price ~= value then
        prices[#prices + 1] = {at=now, price=value}
        changed = true
    end
end

function collect.recipes(record)
    scanningRecipes = true
    local scan = Safe(module.client.KnownRecipes)
    scanningRecipes = nil
    if not scan then return end

    record.recipes = record.recipes or {}
    local profession = record.recipes[scan.key]
    if not profession then
        profession = {name=scan.name, recipes={}}
        record.recipes[scan.key] = profession
    end
    if profession.name ~= scan.name then profession.name, changed = scan.name, true end
    local recipes = profession.recipes
    if scan.complete then
        for id in pairs(recipes) do
            if scan.recipes[id] == nil then recipes[id], changed = nil, true end
        end
    end
    for id, recipe in pairs(scan.recipes) do
        local saved = recipes[id]
        if recipe == false then
            if saved then recipes[id], changed = nil, true end
        elseif not saved or saved.name ~= recipe.name or saved.link ~= recipe.link or saved.icon ~= recipe.icon then
            recipes[id], changed = recipe, true
        end
    end
end

function module.Request(section)
    if section == "游戏时间" then Safe(RequestTimePlayed)
    elseif section == "副本" then Safe(RequestRaidInfo)
    elseif section == "时光徽章" then Safe(C_WowTokenPublic and C_WowTokenPublic.UpdateMarketPrice) end
end

function module.ConsumeChanges()
    local value = changed
    changed = nil
    return value
end

local function Flush()
    local work = pending
    pending, queued = {}, nil
    if not inWorld or module.Preferences().recordingPaused then return end
    local record = Current()
    if work.identity or not record then record = SetIdentity() or record end
    if record then
        for key in pairs(work) do
            if key ~= "identity" then collect[key](record) end
        end
    end
end

local function Queue(...)
    for index = 1, select("#", ...) do pending[select(index, ...)] = true end
    if queued then return end
    queued = true
    C_Timer.After(0, Flush)
end

local function RequestSnapshots()
    Queue("identity", "bags", "equipment", "overview", "currency", "salt", "cooldowns", "recipes", "boostedRest")
    Safe(RequestRaidInfo)
    Safe(RequestTimePlayed)
end

function module.PauseRecording(paused)
    module.Preferences().recordingPaused = not not paused
    if paused then
        mailDraft, sentMail, pendingReceived, tradeDraft = nil, nil, nil, nil
    elseif inWorld then
        RequestSnapshots()
    end
end

local function TradeNotice(trade, reason)
    local prefs = module.Preferences()
    if not prefs.tradeNotice or reason and prefs.tradeSuccessOnly then return end
    if prefs.tradeSkipFriends and trade.guid and Safe(C_FriendList and C_FriendList.IsFriend, trade.guid) then return end
    local text = reason and ("交易取消 · %s · %s"):format(trade.partner, reason)
        or ("交易完成 · %s · 给出 %d 件 · 收到 %d 件"):format(trade.partner, #trade.outgoing, #trade.incoming)
    local channel = prefs.tradeChannel
    if channel == "WHISPER" or channel == "SAY"
        or channel == "PARTY" and Safe(IsInGroup) or channel == "RAID" and Safe(IsInRaid) then
        local send = C_ChatInfo and C_ChatInfo.SendChatMessage or SendChatMessage
        Safe(send, text, channel, nil, channel == "WHISPER" and trade.recipient or nil)
    elseif DEFAULT_CHAT_FRAME then
        DEFAULT_CHAT_FRAME:AddMessage(text)
    end
end

local handlers = {
    PLAYER_ENTERING_WORLD = function(_, initial, reload)
        inWorld = true
        if module.Preferences().recordingPaused then return end
        if initial or reload or not currentKey then
            lastRestSample = nil
            boostedRestRecord, boostedRestExpires = nil, nil
            local role = SetIdentity()
            if role then
                role.offlineRest = nil
                collect.overview(role)
                collect.boostedRest(role)
            end
            RequestSnapshots()
        else Queue("identity", "bags", "equipment", "overview", "currency", "salt", "cooldowns", "boostedRest") end
    end,
    PLAYER_LEAVING_WORLD = function()
        local role = Current()
        if inWorld and role and not module.Preferences().recordingPaused then collect.overview(role) end
        inWorld = false
    end,
    PLAYER_LOGOUT = function()
        local role = Current()
        if role then
            if inWorld then collect.overview(role) end
            if not module.Preferences().recordingPaused then
                role.boostedRestSeconds = module.BoostedRestRemaining(role, true) or role.boostedRestSeconds
            end
            local sample = lastRestSample
            if sample and sample.record == role and sample.maximum == role.xpMaximum then
                role.offlineRest = {at=Now(), maximum=sample.maximum, amount=sample.amount, resting=sample.resting}
            else
                role.offlineRest = nil
            end
        end
        Flush()
    end,
    PLAYER_LEVEL_UP = function(_, level)
        local record = Current()
        if record and Number(level) then record.level = level; changed = true end
        Queue("overview")
    end,
    BAG_UPDATE_DELAYED = function() Queue("bags"); if bankOpen then Queue("bank") end end,
    BAG_UPDATE_COOLDOWN = function() Queue("salt") end,
    BANKFRAME_OPENED = function() bankOpen = true; Queue("bank") end,
    BANKFRAME_CLOSED = function() bankOpen = false end,
    PLAYERBANKSLOTS_CHANGED = function() if bankOpen then Queue("bank") end end,
    GUILDBANKBAGSLOTS_CHANGED = function() Queue("guildBank") end,
    PLAYER_EQUIPMENT_CHANGED = function() Queue("equipment") end,
    PLAYER_TALENT_UPDATE = function() Queue("equipment") end,
    TRAIT_CONFIG_UPDATED = function() Queue("equipment", "studyCooldown") end,
    TRAIT_CONFIG_LIST_UPDATED = function() Queue("equipment", "studyCooldown") end,
    GLYPH_UPDATED = function() Queue("equipment") end,
    ACTIVE_TALENT_GROUP_CHANGED = function() Queue("equipment") end,
    RUNE_UPDATED = function() if module.client.Runes then Queue("equipment") end end,
    SKILL_LINES_CHANGED = function() Queue("cooldowns", "recipes") end,
    PLAYER_REGEN_ENABLED = function() Queue("studyCooldown") end,
    SPELLS_CHANGED = function() Queue("studyCooldown") end,
    SPELL_UPDATE_COOLDOWN = function(_, id, baseId, category)
        if (Plain(id) and (id == nil or id == dedicatedStudySpellID))
            or (Plain(baseId) and baseId == dedicatedStudySpellID)
            or (Plain(category) and category == dedicatedStudyCategory) then
            Queue("studyCooldown")
        end
    end,
    UNIT_SPELLCAST_SUCCEEDED = function(_, unit, _, id)
        if unit ~= "player" or not Plain(id) then return end
        if id == dedicatedStudySpellID then
            local record = inWorld and Current()
            if record and DedicatedStudyLearned() then
                -- 71139 starts this category's 23-hour cooldown on a successful cast.
                SaveDedicatedStudyCooldown(record, dedicatedStudyDuration)
            end
            Queue("studyCooldown")
        elseif id == saltSpellID or trackedCooldowns[id] or module.client.IsCraftingOpen() then
            Queue("salt", "cooldowns")
        end
    end,
    HEARTHSTONE_BOUND = function() Queue("overview") end,
    ZONE_CHANGED = function() Queue("overview") end,
    ZONE_CHANGED_INDOORS = function() Queue("overview") end,
    ZONE_CHANGED_NEW_AREA = function() Queue("overview") end,
    PLAYER_XP_UPDATE = function(_, unit) if not unit or unit == "player" then Queue("overview") end end,
    UPDATE_EXHAUSTION = function() Queue("overview") end,
    PLAYER_UPDATE_RESTING = function() Queue("overview") end,
    UNIT_AURA = function(_, unit)
        if unit ~= "player" or not inWorld then return end
        local role = Current()
        if role then collect.boostedRest(role) end
    end,
    MAIL_SHOW = function() mailboxOpen = true end,
    MAIL_CLOSED = function() mailboxOpen, mailDraft, pendingReceived = false, nil, nil end,
    MAIL_INBOX_UPDATE = function() if mailboxOpen then Queue("mail") end end,
    MAIL_SEND_INFO_UPDATE = CaptureMailDraft,
    SEND_MAIL_MONEY_CHANGED = CaptureMailDraft,
    SEND_MAIL_COD_CHANGED = CaptureMailDraft,
    MAIL_SEND_SUCCESS = function()
        local record = Current()
        if record and sentMail then Append(record, "sentMail", sentMail); sentMail = nil end
    end,
    MAIL_SUCCESS = function()
        local record = Current()
        if record and pendingReceived and #pendingReceived > 0 then
            local envelope = table.remove(pendingReceived, 1)
            if Now() - envelope.at <= 10 then Append(record, "receivedMail", envelope) end
        end
    end,
    MAIL_FAILED = function() sentMail, pendingReceived = nil, nil end,
    TRADE_SHOW = function()
        tradeDraft = nil
        CaptureTrade()
        local prefs = module.Preferences()
        if prefs.openTradeBags and not Safe(InCombatLockdown) and WoWTools.compat.HasCharacterBankTab() then
            Safe(OpenAllBags)
        end
        if prefs.tradePartnerInfo and tradeDraft and DEFAULT_CHAT_FRAME then
            local partner = tradeDraft.partner
            local summary = ("%s  %s  %s"):format(partner, tradeDraft.class or "", tradeDraft.level or "")
            DEFAULT_CHAT_FRAME:AddMessage(summary)
        end
    end,
    TRADE_ACCEPT_UPDATE = function() CaptureTrade() end,
    TRADE_PLAYER_ITEM_CHANGED = function() CaptureTrade() end,
    TRADE_TARGET_ITEM_CHANGED = function() CaptureTrade() end,
    TRADE_MONEY_CHANGED = function() CaptureTrade() end,
    TRADE_CLOSED = function()
        local draft = tradeDraft
        C_Timer.After(0, function() if tradeDraft == draft then tradeDraft = nil end end)
    end,
    UI_INFO_MESSAGE = function(_, _, text)
        local record = Current()
        if not record or not tradeDraft or not Text(text) then return end
        local trade = tradeDraft
        if text == ERR_TRADE_COMPLETE then
            tradeDraft = nil
            TradeNotice(trade)
            trade.at, trade.guid, trade.recipient = Now(), nil, nil
            Append(record, "trades", trade)
        elseif text == ERR_TRADE_CANCELLED then
            tradeDraft = nil
            TradeNotice(trade, text)
        end
    end,
    PLAYER_MONEY = function() Queue("currency") end,
    CURRENCY_DISPLAY_UPDATE = function() Queue("currency") end,
    UPDATE_INSTANCE_INFO = function() Queue("instances") end,
    AUCTION_HOUSE_SHOW = function() auctionOpen = true; Queue("auctions") end,
    AUCTION_HOUSE_CLOSED = function() auctionOpen = false end,
    AUCTION_OWNED_LIST_UPDATE = function() Queue("auctions") end,
    OWNED_AUCTIONS_UPDATED = function() Queue("auctions") end,
    AUCTION_ITEM_LIST_UPDATE = SampleLegacyPrices,
    COMMODITY_SEARCH_RESULTS_UPDATED = function(_, id) SamplePrice(id, true) end,
    ITEM_SEARCH_RESULTS_UPDATED = function(_, key) SamplePrice(key, false) end,
    TOKEN_MARKET_PRICE_UPDATED = SampleToken,
    TOKEN_DISTRIBUTIONS_UPDATED = SampleToken,
    TIME_PLAYED_MSG = function(_, total, level)
        local record = Current()
        if record and Number(total) and Number(level) then record.played = {total, level}; changed = true end
    end,
}
local sessionEvents = {
    PLAYER_ENTERING_WORLD=true, PLAYER_LEAVING_WORLD=true, BANKFRAME_OPENED=true, BANKFRAME_CLOSED=true,
    MAIL_SHOW=true, MAIL_CLOSED=true, AUCTION_HOUSE_SHOW=true, AUCTION_HOUSE_CLOSED=true,
}
local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:SetScript("OnEvent", function(self, event, addon, ...)
    if event == "ADDON_LOADED" then
        if addon ~= "wow_tools" then return end
        self:UnregisterEvent("ADDON_LOADED")
        self:RegisterEvent("LOADING_SCREEN_DISABLED")
        NormalizeSavedCooldowns()
        local preferences = module.Preferences()
        local oldSwitches = type(wowDetectorDB) == "table" and wowDetectorDB.thirdPartyAddons
        if preferences.recordingPaused == nil and type(oldSwitches) == "table" and oldSwitches.character_info == false then
            preferences.recordingPaused = true
        end
        for name in pairs(handlers) do pcall(self.RegisterEvent, self, name) end
        for _, name in ipairs(module.client.recipeEvents) do
            if pcall(self.RegisterEvent, self, name) then
                handlers[name] = function() if not scanningRecipes then Queue("cooldowns", "recipes") end end
            end
        end
        for _, name in ipairs(module.client.recipeCatalogEvents) do
            if pcall(self.RegisterEvent, self, name) then
                handlers[name] = function() if not scanningRecipes then Queue("recipes") end end
            end
        end
        for _, name in ipairs(module.client.recipeCloseEvents or {}) do
            if pcall(self.RegisterEvent, self, name) then
                handlers[name], sessionEvents[name] = module.client.ResetRecipeScan, true
            end
        end
        for _, name in ipairs(module.client.bankEvents or {}) do
            if pcall(self.RegisterEvent, self, name) then
                handlers[name] = function() if bankOpen then Queue("bank") end end
            end
        end
        if type(SendMail) == "function" then hooksecurefunc("SendMail", TrackSendMail) end
        if type(TakeInboxItem) == "function" then
            hooksecurefunc("TakeInboxItem", function(index, slot) TrackReceivedMail(index, slot or 1) end)
        end
        if type(TakeInboxMoney) == "function" then
            hooksecurefunc("TakeInboxMoney", function(index) TrackReceivedMail(index, nil, false, true) end)
        end
        if type(AutoLootMailItem) == "function" then
            hooksecurefunc("AutoLootMailItem", function(index) TrackReceivedMail(index, nil, true) end)
        end
        module.InstallInventoryTooltip()
    elseif event == "LOADING_SCREEN_DISABLED" then
        self:UnregisterEvent(event)
        if not module.Preferences().recordingPaused then
            local role = Current() or SetIdentity()
            if role then
                collect.salt(role)
                collect.cooldowns(role)
                pending.salt, pending.cooldowns = nil, nil
            end
        end
        ShowCooldownNotice()
    elseif handlers[event] and (sessionEvents[event] or not module.Preferences().recordingPaused) then
        handlers[event](self, addon, ...)
    end
end)
