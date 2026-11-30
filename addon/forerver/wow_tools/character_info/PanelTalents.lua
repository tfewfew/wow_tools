local module = WoWTools.modules.character_info
local style = module.panelStyle

-- Each value is the bottom-left FileDataID of one Blizzard talent-tree background.
local backgrounds = {
    DEATHKNIGHT={136864,136868,136872}, DRUID={136876,136880,136884}, HUNTER={136888,136892,136896},
    MAGE={136900,136904,136908}, PALADIN={136916,136920,136912}, PRIEST={136924,136928,136932},
    ROGUE={136936,136940,136944}, SHAMAN={136948,136952,136956}, WARLOCK={136965,136973,136969},
    WARRIOR={136981,136985,136989},
}
local traitBackgrounds = {
    DEATHKNIGHT={"blood", "frost", "unholy"}, DRUID={"balance", "feral", "restoration"},
    HUNTER={"beastmastery", "marksmanship", "survival"}, MAGE={"arcane", "fire", "frost"},
    PALADIN={"holy", "protection", "retribution"}, PRIEST={"discipline", "holy", "shadow"},
    ROGUE={"assassination", "outlaw", "subtlety"}, SHAMAN={"elemental", "enhancement", "restoration"},
    WARLOCK={"affliction", "demonology", "destruction"}, WARRIOR={"arms", "fury", "protection"},
}
local tileNames = {"BottomLeft", "BottomRight", "TopLeft", "TopRight"}
local classicOrigins = {20, 236, 444}
local glyphRows = {
    {title=MAJOR_GLYPH or "大型雕文", slots={2,4,6}},
    {title=MINOR_GLYPH or "小型雕文", slots={1,3,5}},
}

local function SpellIcon(spell)
    if not spell or spell <= 0 then return nil end
    local getIcon = C_Spell and C_Spell.GetSpellTexture or GetSpellTexture
    return getIcon and getIcon(spell)
end

local function SpellLink(spell)
    if spell and spell > 0 then return "spell:" .. spell end
end

local function HideTooltip(owner)
    if GameTooltip:IsOwned(owner) then GameTooltip:Hide() end
end

local function HoverTalent(owner)
    local entry = owner.entry
    if not entry or not entry.name then return end
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    local link = entry.link or SpellLink(entry.spell)
    if not link or not pcall(GameTooltip.SetHyperlink, GameTooltip, link) then GameTooltip:SetText(entry.name) end
    if entry.rank then
        GameTooltip:AddLine(("%s %d/%d"):format(RANK or "等级", entry.rank, entry.maximum or entry.rank))
    end
    if entry.choices then
        for _, option in ipairs(entry.choices) do
            if option.name ~= entry.name then GameTooltip:AddLine(option.name, 0.8, 0.8, 0.8) end
        end
    end
    GameTooltip:Show()
end

local function IconButton(parent, size)
    local button = CreateFrame("Button", nil, parent)
    button:SetSize(size, size)
    button:SetHighlightTexture(130718)
    button.icon = button:CreateTexture(nil, "ARTWORK")
    button.icon:SetAllPoints()
    button:SetScript("OnEnter", HoverTalent)
    button:SetScript("OnLeave", HideTooltip)
    button:SetScript("OnHide", HideTooltip)
    button:SetScript("OnClick", function(self)
        local entry = self.entry
        local link = entry and (entry.link or SpellLink(entry.spell))
        local insert = ChatFrameUtil and ChatFrameUtil.InsertLink or ChatEdit_InsertLink
        if link and insert and IsShiftKeyDown() then insert(link) end
    end)
    return button
end

local function ShowNode(parent, pool, index, entry, x, y, size)
    local node = pool[index]
    if not node then
        node = IconButton(parent, size)
        local border = node:CreateTexture(nil, "ARTWORK")
        border:SetTexture(130841)
        border:SetPoint("TOPLEFT", -10, 10)
        border:SetPoint("BOTTOMRIGHT", 10, -10)
        node.badge = node:CreateTexture(nil, "OVERLAY")
        node.badge:SetTexture("Interface/TalentFrame/TalentFrame-RankBorder.blp")
        node.badge:SetSize(size * 1.74, size)
        node.badge:SetPoint("BOTTOMRIGHT", 25, -14)
        node.rank = style.Font(node, 12)
        node.rank:SetDrawLayer("OVERLAY", 1)
        node.rank:SetPoint("CENTER", node.badge, "CENTER", 1, 1)
        pool[index] = node
    end
    node.entry = entry
    node:ClearAllPoints()
    node:SetPoint("TOPLEFT", x, -y)
    node.icon:SetTexture(entry.icon or SpellIcon(entry.spell) or 134400)
    local rank = entry.rank or 0
    local maximum = entry.maximum or rank
    node.icon:SetDesaturated(rank == 0)
    node.badge:SetShown(rank > 0)
    node.rank:SetShown(rank > 0)
    node.rank:SetText(rank .. "/" .. maximum)
    node.rank:SetTextColor(rank == maximum and 1 or 0, 1, 0)
    node:Show()
end

local function Trim(pool, used)
    for index = used + 1, #pool do pool[index]:Hide() end
end

local function DrawEdge(parent, pool, index, from, target, active)
    if not parent.CreateLine then return index end
    local line = pool[index] or parent:CreateLine(nil, "ARTWORK", nil, -1)
    pool[index] = line
    line:SetStartPoint("TOPLEFT", parent, from.x, -from.y)
    line:SetEndPoint("TOPLEFT", parent, target.x, -target.y)
    line:SetThickness(2)
    if active then line:SetColorTexture(0.7, 0.75, 0.22, 0.9)
    else line:SetColorTexture(0.47, 0.41, 0.32, 0.65) end
    line:Show()
    return index + 1
end

local function AddPointLabel(parent)
    local label = style.Font(parent)
    label:SetPoint("TOP", 0, -6)
    return label
end

local function ShowPoints(label, spent, available)
    label:SetText(available and ("当前可用点数%d (已分配%d)"):format(available, spent)
        or ("已分配%d点"):format(spent))
end

local function BuildGlyphs(board)
    local glyphPane = style.Frame(board, 1)
    glyphPane:SetPoint("TOPLEFT", board, "TOPRIGHT")
    glyphPane:SetPoint("BOTTOMLEFT", board, "BOTTOMRIGHT")
    glyphPane:SetWidth(190)
    local slots = {}
    for index, group in ipairs(glyphRows) do
        local title = style.Font(glyphPane)
        title:SetText(group.title)
        local y = -6 - (index - 1) * 270
        title:SetPoint("TOPLEFT", 8, y)
        for row, slot in ipairs(group.slots) do
            local button = IconButton(glyphPane, 20)
            button:SetPoint("TOPLEFT", 12, y - 22 - (row - 1) * 40)
            button:SetHitRectInsets(0, -141, 0, 0)
            local name = style.Font(button, 14, false, true)
            name:SetPoint("LEFT", button, "RIGHT")
            name:SetWidth(153)
            name:SetJustifyH("LEFT")
            name:SetWordWrap(false)
            slots[slot] = {button=button, name=name}
        end
    end
    return function(glyphs)
        glyphPane:SetShown(glyphs ~= nil)
        local bySlot = {}
        for _, glyph in ipairs(glyphs or {}) do bySlot[glyph.slot] = glyph end
        for slot, row in pairs(slots) do
            local glyph = bySlot[slot]
            local spell = glyph and glyph.spell
            local getSpellName = C_Spell and C_Spell.GetSpellName or GetSpellInfo
            local name = spell and getSpellName and getSpellName(spell)
            row.button.entry = glyph and {name=name or "雕文", link=glyph.link, spell=spell}
            row.button.icon:SetTexture(glyph and (glyph.icon or SpellIcon(spell) or 136260))
            row.name:SetText(name or (NONE or "无"))
            row.name:SetTextColor(glyph and 1 or 0.5, glyph and 1 or 0.5, glyph and 1 or 0.5)
        end
    end
end

local function ClassFile(role)
    if role.classFile then return role.classFile end
    if not role.classId then return nil end
    local classInfo = C_CreatureInfo and C_CreatureInfo.GetClassInfo and C_CreatureInfo.GetClassInfo(role.classId)
    if classInfo and classInfo.classFile then return classInfo.classFile end
    if GetClassInfo then
        local _, token = GetClassInfo(role.classId)
        return token
    end
end

local function BackgroundForTree(classFile, index, treeCount)
    local images = backgrounds[classFile]
    if not images then return nil end
    if classFile == "DRUID" and treeCount == 4 then
        local druidOrder = {1, 2, 2, 3}
        return images[druidOrder[index]]
    end
    return images[index]
end

local function TalentBackgroundAtlas(classFile, index, treeCount)
    local choices = traitBackgrounds[classFile]
    if not choices then return end
    if classFile == "DRUID" and treeCount == 4 then choices = {"balance", "feral", "guardian", "restoration"} end
    local spec = choices[index]
    local atlas = spec and ("talents-background-" .. classFile:lower() .. "-" .. spec)
    if atlas and C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(atlas) then return atlas end
end

local function DrawTraitBackground(board, pool, index, atlas, fileID, left, right, height)
    local tiles = pool[index]
    if right <= left or height <= 0 then atlas, fileID = nil, nil end
    if not tiles then
        if not atlas and not fileID then return end
        tiles = {}
        for piece = 1, 5 do
            local tile = board:CreateTexture(nil, "ARTWORK", nil, -2)
            tiles[piece] = tile
        end
        pool[index] = tiles
    end
    local background = tiles[5]
    background:SetShown(atlas ~= nil)
    local width = right - left
    if atlas then
        background:SetAtlas(atlas)
        background:ClearAllPoints()
        background:SetPoint("TOPLEFT", board, "TOPLEFT", left, -43)
        background:SetSize(width, height)
    end
    local showTiles = atlas == nil and fileID ~= nil
    local mainWidth, mainHeight = width * 0.85, height * 0.86
    for piece = 1, 4 do
        local tile = tiles[piece]
        tile:SetShown(showTiles)
        if showTiles then
            local isLeft = piece == 1 or piece == 3
            local isTop = piece > 2
            tile:ClearAllPoints()
            tile:SetPoint("TOPLEFT", board, "TOPLEFT", left + (isLeft and 0 or mainWidth),
                -43 - (isTop and 0 or mainHeight))
            tile:SetSize(isLeft and mainWidth or (width - mainWidth), isTop and mainHeight or (height - mainHeight))
            tile:SetTexCoord(0, isLeft and 1 or 0.6875, 0, isTop and 1 or 0.5859375)
            tile:SetTexture(fileID + piece - 1)
        end
    end
end

local function DrawClassic(parent)
    local board = style.Frame(parent, 1)
    board:SetSize(640, 570)
    board:SetScale(0.86)
    board:SetPoint("TOPLEFT", 4, -30)
    local points = AddPointLabel(board)
    local glyphs = BuildGlyphs(board)
    local art, labels, nodes, edges = {}, {}, {}, {}
    for index, origin in ipairs(classicOrigins) do
        art[index] = {}
        local width = (classicOrigins[index + 1] or 654) - origin - 3
        local mainWidth = width * 0.85
        for piece = 1, 4 do
            local texture = board:CreateTexture(nil, "ARTWORK", nil, -2)
            local left = piece == 1 or piece == 3
            local top = piece > 2
            texture:SetTexCoord(0, left and 1 or 0.6875, 0, top and 1 or 0.5859375)
            texture:SetPoint("TOPLEFT", origin - 16 + (left and 0 or mainWidth), -(top and 24 or 490))
            texture:SetSize(left and mainWidth or (width - mainWidth), top and 466 or 76)
            art[index][piece] = texture
        end
        labels[index] = style.Font(board)
        labels[index]:SetPoint("TOPLEFT", origin + 64, -27)
    end
    return board, function(snapshot, role)
        local trees, total, used, edgeIndex = snapshot.trees or {}, 0, 0, 1
        local classFile = ClassFile(role)
        for index, origin in ipairs(classicOrigins) do
            local tree = trees[index]
            local base = tree and type(tree.background) == "string" and tree.background:match("^[%w_%-]+$")
            local groupArt = tree and BackgroundForTree(classFile, tree.index or index, #trees)
            for piece, texture in ipairs(art[index]) do
                local image = base and ("Interface/TalentFrame/" .. base .. "-" .. tileNames[piece])
                    or groupArt and (groupArt + piece - 1)
                texture:SetTexture(image)
                texture:SetShown(image ~= nil)
            end
            labels[index]:SetText(tree and (tree.name .. "(" .. (tree.spent or 0) .. ")") or "")
            if tree then
                total = total + (tree.spent or 0)
                local positions = {}
                for number, entry in ipairs(tree.entries or {}) do
                    local tier, column = entry.tier or math.floor((number - 1) / 4) + 1, entry.column or (number - 1) % 4 + 1
                    local x, y = origin + (column - 1) * 50, 46 + (tier - 1) * 48
                    positions[tier * 10 + column] = {x=x+15, y=y+15, entry=entry}
                    used = used + 1
                    ShowNode(board, nodes, used, entry, x, y, 30)
                end
                for _, target in pairs(positions) do
                    for _, prereq in ipairs(target.entry.prerequisites or {}) do
                        local from = positions[prereq.tier * 10 + prereq.column]
                        if from then edgeIndex = DrawEdge(board, edges, edgeIndex, from, target, (target.entry.rank or 0) > 0) end
                    end
                end
            end
        end
        local available = snapshot.available or (role.level and math.max(total, role.level - 9))
        ShowPoints(points, total, available)
        glyphs(snapshot.glyphs)
        Trim(nodes, used)
        Trim(edges, edgeIndex - 1)
    end
end

local function DrawTraits(parent)
    local board = style.Frame(parent, 0.9)
    board:SetPoint("TOPLEFT", 4, -30)
    board:SetPoint("BOTTOMRIGHT", -4, 4)
    local points = AddPointLabel(board)
    local glyphs, edges, nodes, labels, art = {}, {}, {}, {}, {}
    return board, function(snapshot, role)
        local choices = snapshot.nodes
        local left, top, right, bottom, total = math.huge, math.huge, -math.huge, -math.huge, 0
        for _, entry in ipairs(choices) do
            left, right = math.min(left, entry.x), math.max(right, entry.x)
            top, bottom = math.min(top, entry.y), math.max(bottom, entry.y)
            total = total + (entry.rank or 0)
        end
        ShowPoints(points, snapshot.spent and snapshot.spent > 0 and snapshot.spent or total, snapshot.available)
        local runes = role.runes or {}
        local width, height = board:GetWidth(), board:GetHeight()
        local scale = math.min((width - 64) / math.max(1, right-left), (height - (#runes > 0 and 98 or 64)) / math.max(1, bottom-top))
        local xInset = (width - (right-left)*scale - 24) / 2
        local positions, headings = {}, {}
        local edgeIndex = 1
        for index, entry in ipairs(choices) do
            local x, y = xInset + (entry.x - left) * scale, 50 + (entry.y - top) * scale
            positions[entry.id or index] = {x=x+12, y=y+12, entry=entry}
            if entry.group then
                local heading = headings[entry.group] or {low=x, high=x}
                heading.low, heading.high = math.min(heading.low, x), math.max(heading.high, x)
                headings[entry.group] = heading
            end
            ShowNode(board, nodes, index, entry, x, y, 24)
        end
        for _, from in pairs(positions) do
            for _, edge in ipairs(from.entry.edges or {}) do
                local target = positions[edge.target]
                if target then edgeIndex = DrawEdge(board, edges, edgeIndex, from, target, edge.active) end
            end
        end
        local trees = snapshot.trees or {}
        local centers = {}
        for index, group in ipairs(trees) do
            local label = labels[index] or style.Font(board)
            labels[index] = label
            local bounds = group.id and headings[group.id]
            local x = bounds and (bounds.low + bounds.high) / 2 + 12 or (index-0.5) * width / #trees
            centers[index] = {x=x, tree=index}
            label:ClearAllPoints()
            label:SetPoint("TOP", board, "TOPLEFT", x, -27)
            label:SetText(group.name .. " (" .. (group.spent or 0) .. ")")
            label:Show()
        end
        table.sort(centers, function(a, b) return a.x < b.x end)
        local classFile = ClassFile(role)
        local artHeight = height - (#runes > 0 and 76 or 50)
        for index, center in ipairs(centers) do
            local previous, following = centers[index - 1], centers[index + 1]
            local startX = previous and (previous.x + center.x) / 2 + 2 or 5
            local endX = following and (center.x + following.x) / 2 - 2 or width - 5
            local tree = trees[center.tree]
            local treeIndex = tree.order and tree.order + 1 or center.tree
            local atlas = TalentBackgroundAtlas(classFile, treeIndex, #trees)
            local fileID = BackgroundForTree(classFile, treeIndex, #trees)
            DrawTraitBackground(board, art, center.tree, atlas, fileID, startX, endX, artHeight)
        end
        for index, tiles in pairs(art) do
            if index > #trees then
                for _, tile in ipairs(tiles) do tile:Hide() end
            end
        end
        for index, rune in ipairs(runes) do
            local icon = glyphs[index] or IconButton(board, 22)
            glyphs[index] = icon
            icon.entry = rune
            icon.icon:SetTexture(rune.icon or 134400)
            icon:SetPoint("BOTTOMLEFT", 10 + (index - 1) * 27, 8)
            icon:Show()
        end
        Trim(nodes, #choices)
        Trim(edges, edgeIndex - 1)
        Trim(labels, #trees)
        Trim(glyphs, #runes)
    end
end

function module.BuildTalentPage(parent, context)
    local classic, drawClassic = DrawClassic(parent)
    local traits, drawTraits = DrawTraits(parent)
    local status = style.Font(parent, 14, false, true)
    status:SetPoint("CENTER")
    status:SetText("未采集天赋")
    local role, loadouts, selected, Refresh
    local switch = style.Button(classic, "", function()
        selected = selected % #loadouts + 1
        Refresh()
    end)
    switch:SetSize(80, 20)
    switch:SetPoint("TOPLEFT", 20, -2)
    local choose = style.Dropdown(traits, "", function(menu)
        for index, loadout in ipairs(loadouts) do
            local choice = index
            menu:CreateRadio(loadout.name, function() return selected == choice end, function()
                selected = choice
                Refresh()
            end)
        end
    end)
    choose:SetSize(153, 24)
    choose:SetPoint("TOPLEFT", 6, -3)
    for _, board in ipairs({classic, traits}) do
        local close = CreateFrame("Button", nil, board, "UIPanelCloseButton")
        close:SetSize(22, 22)
        close:SetPoint("TOPRIGHT", -1, -1)
        close:SetScript("OnClick", context.hideTalents)
    end

    Refresh = function()
        local snapshot = loadouts[selected]
        local modern = snapshot and snapshot.nodes and #snapshot.nodes > 0
        status:SetShown(not snapshot)
        classic:SetShown(snapshot ~= nil and not modern)
        traits:SetShown(modern == true)
        if modern then
            choose:SetDefaultText(snapshot.name)
            choose:SetShown(#loadouts > 1)
            drawTraits(snapshot, role)
        elseif snapshot then
            switch:SetShown(#loadouts > 1)
            switch:SetText(loadouts[selected % #loadouts + 1].name)
            drawClassic(snapshot, role)
        end
    end

    return function(character)
        local previous = role
        role = character
        loadouts = role and role.talentLoadouts or {}
        if #loadouts == 0 and role and (role.talents or role.traitNodes) then
            loadouts = {{name=TALENTS or "天赋", trees=role.talents, nodes=role.traitNodes, glyphs=role.glyphs}}
        end
        if role ~= previous or not selected or not loadouts[selected] then
            selected = 1
            for index, option in ipairs(loadouts) do
                if option.active then selected = index; break end
            end
        end
        Refresh()
    end
end
