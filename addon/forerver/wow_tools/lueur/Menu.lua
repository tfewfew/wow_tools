WoWTools.lueur.RegisterSource(function(...)
-- Lueur : menu des réglages et bouton de la minimap
-- Le menu ne fait qu'afficher les réglages et demander leur changement : tout passe par les
-- fonctions que Settings.lua expose dans la table de l'addon, comme pour les commandes /lueur.
-- Un contrôle ne garde pas son texte mais le nom de ce texte : "SIZE" pour son libellé, et
-- d'office "SIZE_TIP" pour son infobulle. La fenêtre change ainsi de langue sans se refaire.
--
-- La fenêtre a l'allure de celle des métiers (Skin.lua) et deux pages, que choisissent les
-- onglets de son bord droit. La première est une cabine d'essayage : en haut les objets que Lueur
-- met en lumière, chacun avec son icône, sa case et sa couleur ; dessous, à gauche l'aperçu de
-- ceux que l'on y choisit (Preview.lua), à droite leur apparence. La seconde réunit le reste :
-- réglages généraux, détection, masquage ; alternance des pistages, découpe, dépannage, profil.

local _, ns = ...
local L = ns.L
local Skin = ns.Skin
local MEDIA = ns.media
local ICONS = "Interface\\Icons\\"
local FALLBACK_ICON = "Interface\\Cooldown\\star4"

local WIDTH, HEIGHT = 800, 698
local EDGE = 12               -- marge entre le cadre de la fenêtre et ses panneaux
local TOP, FOOT = 62, 42      -- ce que la fenêtre garde au-dessus des panneaux (son portrait) et dessous (ses boutons)
local GAP = 6                 -- espace entre deux panneaux
local PAD = 16                -- marge intérieure d'un panneau
local STRIP = 76              -- hauteur du bandeau des objets, en haut de leur page
local VIEW = 300              -- largeur du panneau de l'aperçu, sous lui
local SLOT = 40               -- côté d'un bouton d'icône : celui des boutons de sort du jeu, dont il porte le liseré
local ROW = 30                -- hauteur d'une ligne de case à cocher (la case en fait 29)
local RADIO_ROW = 22          -- hauteur d'une ligne de boutons radio
local PER_ROW = 6             -- effets par ligne
local VALUE = 46              -- place de la valeur d'un curseur, à sa droite
local CARD_FOOT = 10          -- ce qu'un panneau garde sous son dernier contrôle
local SUB = 22                -- retrait d'un réglage qui dépend de celui du dessus
local CONFIRM_TIME = 4        -- secondes laissées pour confirmer la remise à zéro
local BUTTON_RADIUS = 5       -- écart entre le bord de la minimap et le centre du bouton, comme les autres addons

-- Icône de chaque catégorie dans la liste des objets : des icônes de métier et d'objet du jeu
local CATEGORY_ICONS = {
	ore = "Trade_Mining", herb = "Trade_Herbalism", quest = "INV_Misc_Note_01", chest = "INV_Box_01",
	bobber = "Trade_Fishing", other = "INV_Misc_Gear_01",
}
local SETTINGS_ICON = "Trade_Engineering"
-- Titre de chaque page sous la barre de titre ; celle des objets compose le sien (LookTitle)
local PAGE_TITLES = { settings = "SETTINGS" }

-- Choix d'un réglage : { valeur, nom du texte } ; ou { valeur, nil, libellé } quand le libellé
-- ne se traduit pas
local ARC_CHOICES = { { 0, "ARC_0" }, { 1, "ARC_1" }, { 2, "ARC_2" } }

local menu                    -- fenêtre des réglages, créée à sa première ouverture
local minimapButton
local pages = {}              -- nom d'une page ("look", "settings") -> son cadre
local refreshers = {}         -- une fonction par contrôle, qui le remet en accord avec les réglages
local captions = {}           -- une fonction par texte fixe de la fenêtre, qui le pose dans la langue courante
local refreshing = false      -- pendant ce temps, un curseur qui bouge ne doit rien régler

local blockClick = 0          -- frames pendant lesquelles les clics sur le bouton de touche sont ignorés
local keybindButton           -- référence au bouton de key binding
local openPage = "look"       -- page montrée : "look" (les objets et leur apparence) ou "settings"
local effectScope = "all"     -- catégorie dont la page règle l'effet et l'apparence, ou "all" pour tous les objets
local tuning = false          -- volet ouvert à la place de l'apparence : "pond" ou "marker"

-- La catégorie que le menu personnalise ; nil : tous les objets
local function ScopeCategory()
	return effectScope ~= "all" and effectScope or nil
end

-- La lumière seule (Plumber, ou le réglage) : Lueur n'écrit ni nom ni icône
local function Bare()
	return ns.GlowBare ~= nil and ns.GlowBare() == true
end

-- Couleur des dessins d'effet : celle de la catégorie que la page règle, l'or des titres du
-- jeu quand elle règle tous les objets
local function LookColor()
	local category = ScopeCategory()
	if category then return ns.GetColor(category) end
	return 1, 0.82, 0
end

---------------------------------------------------------------------------
-- Contrôles
---------------------------------------------------------------------------

-- Donne à une région le texte de ce nom, maintenant et à chaque changement de langue.
-- `after` est appelée ensuite, pour ce qui dépend de la place que prend le texte.
local function Caption(region, name, after)
	local function Apply()
		region:SetText(L[name])
		if after then after() end
	end
	captions[#captions + 1] = Apply
	Apply()
end

-- Infobulle d'un contrôle : le texte de ce nom et, dessous, son explication, relus à chaque
-- survol. Un titre donné tel quel, parce qu'il ne se traduit pas, vient sans explication.
local function SetTooltip(frame, name, title)
	frame:HookScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip_SetTitle(GameTooltip, title or L[name])
		if not title then GameTooltip_AddNormalLine(GameTooltip, L[name .. "_TIP"]) end
		GameTooltip:Show()
	end)
	frame:HookScript("OnLeave", function()
		GameTooltip:Hide()
	end)
end

local function Dim(fontString, available, r, g, b)
	if available then fontString:SetTextColor(r, g, b) else fontString:SetTextColor(0.5, 0.5, 0.5) end
end

-- Lecture et écriture d'un réglage de Lueur, pour un contrôle
local function Getter(key)
	return function() return ns.GetOption(key) end
end

local function Setter(key)
	return function(value) ns.SetOption(key, value) end
end

-- Les mêmes pour un réglage de personnalisation : il se lit et se change pour les objets que
-- désigne le menu, tous ou une catégorie
local function ScopedGetter(key)
	return function() return ns.GetOption(key, ScopeCategory()) end
end

local function ScopedSetter(key)
	return function(value) ns.SetOption(key, value, ScopeCategory()) end
end

-- Pose un panneau sur une page. Renvoie la colonne où se rangent ses contrôles : chacun se
-- pose en `y`, puis l'abaisse. `name` nomme le titre du panneau, s'il en a un.
local function NewCard(page, x, y, width, height, name)
	local card = Skin.Card(page, width, height)
	card:SetPoint("TOPLEFT", x, y)
	local column = { parent = card, x = PAD, width = width - 2 * PAD, y = -14 }
	if name then
		local title = card:CreateFontString(nil, "ARTWORK", "GameFontNormal")
		title:SetPoint("TOPLEFT", column.x, column.y)
		Caption(title, name)
		column.y = column.y - 26
	end
	return column
end

-- Met en retrait ce qui se pose ensuite dans la colonne : les réglages qui dépendent de celui du
-- dessus. L'appel inverse la remet en place.
local function Indent(column, by)
	column.x, column.width = column.x + by, column.width - by
end

-- Case à cocher, suivie de son nom, qui se clique aussi
local function AddCheckbox(column, name, get, set)
	local check = CreateFrame("CheckButton", nil, column.parent, "MinimalCheckboxTemplate")
	check:SetPoint("TOPLEFT", column.x - 3, column.y + 1)
	check:SetMotionScriptsWhileDisabled(true) -- grisée, elle dit encore à son survol ce qu'elle règle
	column.y = column.y - ROW
	local label = check:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
	label:SetPoint("LEFT", check, "RIGHT", 1, 0)
	Caption(label, name, function()
		check:SetHitRectInsets(0, -(label:GetStringWidth() + 3), 0, 0)
	end)
	check:SetScript("OnClick", function(self)
		local checked = self:GetChecked()
		PlaySound(checked and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
		set(checked)
	end)
	SetTooltip(check, name)
	local available = true
	function check:SetAvailable(value)
		if value == available then return end
		available = value
		self:SetEnabled(value)
		Dim(label, available, 1, 1, 1)
	end
	refreshers[#refreshers + 1] = function() check:SetChecked(get()) end
	return check
end

-- Case à cocher d'un réglage oui/non de Lueur ; `scoped` : un réglage de personnalisation
local function AddOption(column, name, key, scoped)
	return AddCheckbox(column, name, (scoped and ScopedGetter or Getter)(key), (scoped and ScopedSetter or Setter)(key))
end

-- Curseur d'un réglage numérique : son nom et sa valeur sur une ligne, le curseur dessous ;
-- avec `inline`, largeur donnée au curseur, tout tient sur une ligne, le curseur entre le nom
-- et la valeur, et ces lignes se touchent dans un panneau `tight`. `pattern` nomme le format
-- de la valeur, qui dépend de la langue ; sans lui, le nombre seul. `scoped` : un réglage de
-- personnalisation.
local function AddSlider(column, name, key, pattern, scoped, inline)
	local limits = ns.LIMITS[key]
	local get, set = (scoped and ScopedGetter or Getter)(key), (scoped and ScopedSetter or Setter)(key)
	local function Format(number)
		return (pattern and L[pattern] or "%d"):format(number)
	end
	local row = CreateFrame("Frame", nil, column.parent)
	row:SetSize(column.width, inline and 28 or 40)
	row:SetPoint("TOPLEFT", column.x, column.y)
	row:EnableMouse(true)
	column.y = column.y - (inline and (column.tight and 28 or 32) or 44)
	local label = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
	local value = row:CreateFontString(nil, "ARTWORK", "GameFontNormal")
	local slider = CreateFrame("Frame", nil, row, "MinimalSliderWithSteppersTemplate")
	if inline then
		label:SetPoint("LEFT", 0, 0)
		value:SetPoint("RIGHT", 0, 0)
		slider:SetSize(inline, 20)
		slider:SetPoint("RIGHT", -VALUE, 0)
	else
		label:SetPoint("TOPLEFT", 0, -3)
		value:SetPoint("TOPRIGHT", 0, -3)
		slider:SetSize(column.width, 20)
		slider:SetPoint("BOTTOMLEFT", 0, 0)
	end
	Caption(label, name)
	slider:Init(get(), limits[1], limits[2], limits[2] - limits[1])
	slider:RegisterCallback(MinimalSliderWithSteppersMixin.Event.OnValueChanged, function(_, number)
		number = math.floor(number + 0.5)
		value:SetText(Format(number))
		if not refreshing and number ~= get() then set(number) end
	end, row)
	SetTooltip(row, name)
	SetTooltip(slider.Slider, name)
	row.slider = slider
	local wasAvailable
	function row:SetAvailable(available)
		if available == wasAvailable then return end -- ne pas toucher à un curseur en cours de glissement
		wasAvailable = available
		slider:SetEnabled(available)
		Dim(label, available, 1, 1, 1)
		Dim(value, available, 1, 0.82, 0)
	end
	refreshers[#refreshers + 1] = function()
		slider:SetValue(get())
		value:SetText(Format(get()))
	end
	return row
end

-- Police du nom des objets, une à la fois, entre les flèches d'un curseur du jeu dont la barre
-- est cachée : son nom s'y écrit dans la police même. Sur la ligne, comme un curseur `inline`.
local function AddFont(column, name, width)
	local get, set = ScopedGetter("textFont"), ScopedSetter("textFont")
	local row = CreateFrame("Frame", nil, column.parent)
	row:SetSize(column.width, 28)
	row:SetPoint("TOPLEFT", column.x, column.y)
	row:EnableMouse(true)
	column.y = column.y - (column.tight and 28 or 32)
	local label = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
	label:SetPoint("LEFT", 0, 0)
	Caption(label, name)
	local stepper = CreateFrame("Frame", nil, row, "MinimalSliderWithSteppersTemplate")
	stepper:SetSize(width, 20)
	stepper:SetPoint("RIGHT", -VALUE, 0)
	stepper.Slider:Hide()
	local text = stepper:CreateFontString(nil, "ARTWORK", "GameFontNormal")
	text:SetPoint("CENTER", stepper.Slider, "CENTER", 0, 0)
	local font, height, flags = text:GetFont()
	local list = ns.FontChoices()
	local function Show(key)
		text:SetText(ns.FontName(key) or L.FONT_GAME)
		local file, ok, done = ns.FontFile(key)
		if file then ok, done = pcall(text.SetFont, text, file, height, flags) end
		if not (ok and done ~= false) and font then text:SetFont(font, height, flags) end
	end
	-- un client qui n'a que la police du jeu garde deux crans, et la ligne grisée
	stepper:Init(1, 1, math.max(#list, 2), math.max(#list, 2) - 1)
	stepper:RegisterCallback(MinimalSliderWithSteppersMixin.Event.OnValueChanged, function(_, number)
		local key = list[math.floor(number + 0.5)]
		if not key then return end
		Show(key)
		if not refreshing and key ~= get() then set(key) end
	end, row)
	SetTooltip(row, name)
	row.slider = stepper
	local wasAvailable
	function row:SetAvailable(available)
		if available == wasAvailable then return end
		wasAvailable = available
		stepper:SetEnabled(available)
		Dim(label, available, 1, 1, 1)
		Dim(text, available, 1, 0.82, 0)
	end
	refreshers[#refreshers + 1] = function()
		local key = get()
		for index, choice in ipairs(list) do
			if choice == key then stepper:SetValue(index) end
		end
		Show(key)
		row:SetAvailable(#list > 1 and ns.GetOption("showName", ScopeCategory()) and not Bare())
	end
	return row
end

-- Choix d'une valeur parmi celles de `list`, une à la fois entre les flèches d'un curseur du jeu dont la
-- barre est cachée, comme la police. `text(valeur)` donne ce qui s'écrit entre les flèches ; `picked`,
-- s'il y en a un, est appelé avec la valeur que le joueur vient de choisir. Sur la ligne, comme un
-- curseur `inline` : les flèches s'arrêtent à `inset` du bord droit (la place de la valeur d'un curseur,
-- faute de le dire).
local function AddStepper(column, name, width, list, get, set, text, picked, inset)
	local row = CreateFrame("Frame", nil, column.parent)
	row:SetSize(column.width, 28)
	row:SetPoint("TOPLEFT", column.x, column.y)
	row:EnableMouse(true)
	column.y = column.y - (column.tight and 28 or 32)
	local label = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
	label:SetPoint("LEFT", 0, 0)
	Caption(label, name)
	local stepper = CreateFrame("Frame", nil, row, "MinimalSliderWithSteppersTemplate")
	stepper:SetSize(width, 20)
	stepper:SetPoint("RIGHT", -(inset or VALUE), 0)
	stepper.Slider:Hide()
	local shown = stepper:CreateFontString(nil, "ARTWORK", "GameFontNormal")
	shown:SetPoint("CENTER", stepper.Slider, "CENTER", 0, 0)
	local function Show(key)
		shown:SetText(text(key))
	end
	stepper:Init(1, 1, #list, #list - 1)
	stepper:RegisterCallback(MinimalSliderWithSteppersMixin.Event.OnValueChanged, function(_, number)
		local key = list[math.floor(number + 0.5)]
		if not key then return end
		Show(key)
		if not refreshing and key ~= get() then
			set(key)
			if picked then picked(key) end
		end
	end, row)
	SetTooltip(row, name)
	row.slider = stepper
	captions[#captions + 1] = function() Show(get()) end
	refreshers[#refreshers + 1] = function()
		local key = get()
		for index, choice in ipairs(list) do
			if choice == key then stepper:SetValue(index) end
		end
		Show(key)
	end
	return row
end

-- Son d'un objet qui s'allume (Core.lua, SOUNDS). Choisi, il se joue une fois.
local function AddSound(column, name, width)
	return AddStepper(column, name, width, ns.SOUND_ORDER, ScopedGetter("sound"), ScopedSetter("sound"), function(key)
		return L["SOUND_" .. key:upper()]
	end, ns.PreviewSound)
end

-- Langue des textes de Lueur : celle du jeu, ou l'une de celles que ce client sait écrire (Locales.lua).
-- Chacune se présente sous le nom qu'elle se donne, pour rester reconnaissable depuis n'importe quelle autre.
local function AddLanguage(column, name, width)
	local list = { "auto" }
	for _, code in ipairs(ns.LanguageChoices()) do list[#list + 1] = code end
	return AddStepper(column, name, width, list, Getter("language"), Setter("language"), function(code)
		return ns.LOCALES[code] and ns.LOCALES[code].LANGUAGE_NAME or L.LANGUAGE_AUTO
	end, nil, 0)
end

-- Choix entre quelques valeurs, par des boutons radio rangés `perRow` par ligne sous le nom
-- du choix ; `get` donne la valeur en place, `set` reçoit celle qui est choisie
local function AddChoice(column, name, choices, get, set, perRow)
	local top = 22
	local height = top + math.ceil(#choices / perRow) * RADIO_ROW
	local row = CreateFrame("Frame", nil, column.parent)
	row:SetSize(column.width, height - 4)
	row:SetPoint("TOPLEFT", column.x, column.y)
	row:EnableMouse(true)
	column.y = column.y - height
	local label = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
	label:SetPoint("TOPLEFT", 0, -3)
	Caption(label, name)
	SetTooltip(row, name)
	local radios = {}
	for index, choice in ipairs(choices) do
		local radio = CreateFrame("CheckButton", nil, row, "UIRadioButtonTemplate")
		radio:SetPoint("TOPLEFT", (index - 1) % perRow * column.width / perRow + 2, -top - math.floor((index - 1) / perRow) * RADIO_ROW)
		radio.text:SetFontObject(GameFontHighlight)
		local function Fit()
			radio:SetHitRectInsets(0, -(radio.text:GetStringWidth() + 5), 0, 0) -- le texte se clique aussi
		end
		if choice[2] then
			Caption(radio.text, choice[2], Fit)
			SetTooltip(radio, choice[2])
		else
			radio.text:SetText(choice[3])
			Fit()
			SetTooltip(radio, nil, choice[3])
		end
		radio:SetScript("OnClick", function()
			PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
			set(choice[1]) -- le rafraîchissement qui suit coche le bon bouton
		end)
		radios[index] = radio
	end
	refreshers[#refreshers + 1] = function()
		local current = get()
		for index, choice in ipairs(choices) do radios[index]:SetChecked(current == choice[1]) end
	end
	return row
end

-- Choix de l'effet : un bouton d'icône par effet, qui en porte le dessin (`icon`, dans
-- Effects.lua) dans la couleur des objets que la page règle, et son nom dessous
local function AddEffects(column, marker)
	local order = marker and ns.MARKER_ORDER or ns.EFFECT_ORDER
	local perRow = marker and 5 or PER_ROW
	local cell = column.width / perRow
	local lines = math.ceil(#order / perRow)
	local top, pitch = 24, SLOT + (marker and 26 or 18)
	local row = CreateFrame("Frame", nil, column.parent)
	row:SetSize(column.width, top + lines * pitch - 4)
	row:SetPoint("TOPLEFT", column.x, column.y)
	row:EnableMouse(true)
	column.y = column.y - top - lines * pitch
	local label = row:CreateFontString(nil, "ARTWORK", "GameFontNormal")
	label:SetPoint("TOPLEFT", 0, -2)
	local title = marker and "MARKER_STYLE" or "EFFECT"
	Caption(label, title)
	SetTooltip(row, title)
	local option = marker and "markerStyle" or "effect"
	local get, set = ScopedGetter(option), ScopedSetter(option)
	local tune
	if not marker then
		tune = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
		tune:SetSize(170, 22)
		tune:SetPoint("TOPRIGHT", 0, 3)
		Caption(tune, "POND_OPTIONS")
		SetTooltip(tune, "POND_OPTIONS")
		tune:SetScript("OnClick", function()
			PlaySound(SOUNDKIT.IG_MAINMENU_OPTION)
			tuning = "pond"
			ns.Refresh()
		end)
	end
	local buttons, layers = {}, {}
	for index, key in ipairs(order) do
		local name = "EFFECT_" .. key:upper()
		local button = Skin.IconButton(row, SLOT)
		button:SetPoint("TOP", row, "TOPLEFT", ((index - 1) % perRow + 0.5) * cell, -top - math.floor((index - 1) / perRow) * pitch)
		if marker then button.markerStyle = key else button.effect = key end
		local side = SLOT - 8 -- le dessin tient dans l'emplacement, à l'écart de son liseré
		for depth, layer in ipairs(ns.EFFECTS[key].icon or {}) do
			local texture = button:CreateTexture(nil, "ARTWORK", nil, depth)
			if texture:SetTexture(MEDIA .. layer[1] .. ".tga") == false then texture:Hide() end
			texture:SetBlendMode(layer[8] or "ADD")
			texture:SetSize(layer[2] * side, layer[3] * side)
			texture:SetPoint("CENTER", layer[4] * side, layer[5] * side)
			if type(layer[7]) == "string" then
				local r, g, b = ns.HexColor(layer[7])
				texture:SetVertexColor(r, g, b, layer[6])
			else
				layers[#layers + 1] = { texture = texture, alpha = layer[6], hot = layer[7] }
			end
		end
		local title = button:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
		title:SetPoint("TOP", button, "BOTTOM", 0, 0)
		Caption(title, name)
		button:SetScript("OnClick", function()
			PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
			set(key) -- le rafraîchissement qui suit coche le bon bouton
		end)
		SetTooltip(button, name)
		buttons[key] = button
	end
	refreshers[#refreshers + 1] = function()
		local current = get()
		for key, button in pairs(buttons) do button:SetChecked(key == current) end
		if tune then tune:SetShown(ns.EFFECTS[current].tune == true) end
		local r, g, b = LookColor()
		if marker then r, g, b = ns.HexColor(ns.GetOption("markerColor", "bobber")) end
		for _, layer in ipairs(layers) do
			if layer.hot then
				layer.texture:SetVertexColor(0.5 + 0.5 * r, 0.5 + 0.5 * g, 0.5 + 0.5 * b, layer.alpha)
			else
				layer.texture:SetVertexColor(r, g, b, layer.alpha)
			end
		end
	end
end

-- Filet entre deux groupes de contrôles d'un panneau : celui des infobulles du jeu
local function AddDivider(column)
	local line = column.parent:CreateTexture(nil, "ARTWORK")
	line:SetTexture("Interface\\Common\\UI-TooltipDivider-Transparent")
	line:SetSize(column.width, 8)
	line:SetPoint("TOPLEFT", column.x, column.y)
	line:SetAlpha(0.7)
	column.y = column.y - 8
end

-- Les pastilles gardent la catégorie qui était sélectionnée à l'ouverture du sélecteur.
local function AddTint(row, species, field, name, x)
	local key = species and ns.POND_KEYS[species][field] or "markerColor"
	local swatch = CreateFrame("Button", nil, row)
	swatch:SetSize(18, 18)
	swatch:SetPoint("LEFT", x, species and -14 or 0)
	local label = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
	label:SetPoint("LEFT", swatch, "RIGHT", 6, 0)
	Caption(label, name)
	swatch:RegisterForClicks("AnyUp")
	local border = swatch:CreateTexture(nil, "BACKGROUND")
	border:SetAllPoints()
	border:SetColorTexture(0.62, 0.56, 0.46, 1)
	local groove = swatch:CreateTexture(nil, "BORDER")
	groove:SetPoint("TOPLEFT", 1, -1)
	groove:SetSize(16, 16)
	groove:SetColorTexture(0, 0, 0, 1)
	local fill = swatch:CreateTexture(nil, "ARTWORK")
	fill:SetPoint("TOPLEFT", 2, -2)
	fill:SetSize(14, 14)
	swatch.fill = fill
	swatch:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
	local function Shown()
		if not species then return ns.HexColor(ns.GetOption(key, "bobber")) end
		local robe, spots = ns.PondStyle(ScopeCategory(), species)
		local hex = field == "robe" and robe or spots
		return ns.HexColor(hex ~= "" and hex or ns.FISH[species][field])
	end
	local function Hex(r, g, b)
		return ("%02x%02x%02x"):format(math.floor(r * 255 + 0.5), math.floor(g * 255 + 0.5), math.floor(b * 255 + 0.5))
	end
	swatch:SetScript("OnClick", function(_, mouseButton)
		PlaySound(SOUNDKIT.IG_MAINMENU_OPTION)
		local category = ScopeCategory()
		if not species then category = "bobber" end
		local function set(value) ns.SetOption(key, value, category) end
		if mouseButton == "RightButton" then
			set(species and "" or ns.DEFAULTS.markerColor)
		elseif not (ColorPickerFrame and ColorPickerFrame.SetupColorPickerAndShow) then
			ns.Print(L.MSG_NO_PICKER)
		else
			local before = ns.GetOption(key, category)
			local saved = {}
			if not category then
				for _, id in ipairs(ns.CATEGORY_ORDER) do saved[id] = ns.GetOption(key, id) end
			end
			local r, g, b = Shown()
			ColorPickerFrame:SetupColorPickerAndShow({
				r = r, g = g, b = b, hasOpacity = false,
				swatchFunc = function() set(Hex(ColorPickerFrame:GetColorRGB())) end,
				cancelFunc = function()
					set(before)
					for id, value in pairs(saved) do
						if value ~= before then ns.SetOption(key, value, id) end
					end
				end,
			})
		end
	end)
	swatch:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip_SetTitle(GameTooltip, L[name])
		GameTooltip_AddNormalLine(GameTooltip, L[name .. "_TIP"])
		GameTooltip_AddInstructionLine(GameTooltip, L.TIP_COLOR_SET)
		GameTooltip_AddInstructionLine(GameTooltip, species and L.TIP_COLOR_AUTO or L.TIP_COLOR_RESET)
		GameTooltip:Show()
	end)
	swatch:SetScript("OnLeave", function() GameTooltip:Hide() end)
	refreshers[#refreshers + 1] = function() fill:SetColorTexture(Shown()) end
	return swatch
end

-- Les cinq espèces restent visibles pendant la composition. Les deux curseurs
-- d'une ligne ont chacun leur valeur et leur infobulle, y compris à zéro.
local function AddPopulation(column)
	local parent, x = column.parent, column.x
	local function Header(name, offset)
		local label = parent:CreateFontString(nil, "ARTWORK", "GameFontNormal")
		label:SetPoint("TOPLEFT", x + offset, column.y)
		Caption(label, name)
	end
	Header("POND_FISH", 0)
	Header("POND_COUNT", 156)
	Header("POND_SCALE", 284)
	column.y = column.y - 20
	AddDivider(column)

	local function Control(row, key, amount)
		local name = amount and "POND_COUNT" or "POND_SCALE"
		local limits = ns.LIMITS[amount and "pondCount" or "pondScale"]
		local slider = CreateFrame("Frame", nil, row, "MinimalSliderWithSteppersTemplate")
		slider:SetSize(amount and 82 or 112, 20)
		slider:SetPoint("LEFT", amount and 152 or 280, 15)
		local value = row:CreateFontString(nil, "ARTWORK", "GameFontNormal")
		value:SetPoint("RIGHT", amount and -182 or 0, 15)
		local function Read()
			local n, scale = ns.PondEntry(ScopeCategory(), key)
			return amount and n or scale
		end
		local function Show(number)
			value:SetText(amount and tostring(number) or L.FORMAT_PERCENT:format(number))
		end
		slider:Init(Read(), limits[1], limits[2], limits[2] - limits[1])
		slider:RegisterCallback(MinimalSliderWithSteppersMixin.Event.OnValueChanged, function(_, number)
			number = math.floor(number + 0.5)
			Show(number)
			if not refreshing and number ~= Read() then
				ns.SetPondEntry(ScopeCategory(), key, amount and number or nil, not amount and number or nil)
			end
		end, row)
		SetTooltip(slider.Slider, name)
		SetTooltip(slider, name)
		refreshers[#refreshers + 1] = function()
			slider:SetValue(Read())
			Show(Read())
		end
		return slider
	end
	local function Species(key)
		local row = CreateFrame("Frame", nil, parent)
		row:SetSize(column.width, 64)
		row:SetPoint("TOPLEFT", x, column.y)
		row:EnableMouse(true)
		SetTooltip(row, "POND_FISH")
		local label = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
		label:SetPoint("LEFT", 0, 15)
		Caption(label, "FISH_" .. key:upper())
		row.count, row.scale = Control(row, key, true), Control(row, key, false)
		refreshers[#refreshers + 1] = function()
			Dim(label, ns.PondEntry(ScopeCategory(), key) > 0, 1, 1, 1)
		end
		row.robe = AddTint(row, key, "robe", "POND_ROBE", 0)
		row.spots = AddTint(row, key, "spots", "POND_SPOTS", 156)
		row.leap = AddCheckbox({ parent = row, x = 284, y = -34 }, "POND_LEAP", function()
			local _, _, enabled = ns.PondStyle(ScopeCategory(), key)
			return enabled
		end, function(enabled)
			ns.SetOption(ns.POND_KEYS[key].leap, enabled and "on" or "off", ScopeCategory())
		end)
		column.y = column.y - 64
		AddDivider(column)
	end
	for _, key in ipairs(ns.FISH_ORDER) do Species(key) end
	column.y = column.y - 8
end

local function AddButton(parent, name, onClick, width)
	local button = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
	button:SetSize(width or 130, 22)
	Caption(button, name)
	button:SetScript("OnClick", function()
		PlaySound(SOUNDKIT.IG_MAINMENU_OPTION)
		onClick()
	end)
	SetTooltip(button, name)
	return button
end


-- Change le texte d'un bouton, sans y toucher quand il est déjà le bon
local function SetLabel(button, text)
	if button:GetText() ~= text then button:SetText(text) end
end

-- Ouvre le sélecteur de couleur du jeu sur la couleur d'une catégorie, ou sur sa seconde couleur
-- (`second`) : elle suit le sélecteur en direct, et lui revient s'il est annulé
local function PickColor(key, second)
	local get, set = second and ns.GetColor2 or ns.GetColor, second and ns.SetColor2 or ns.SetColor
	if not (ColorPickerFrame and ColorPickerFrame.SetupColorPickerAndShow) then
		ns.Print(L.MSG_NO_PICKER)
		return
	end
	local r, g, b, own = get(key)
	ColorPickerFrame:SetupColorPickerAndShow({
		r = r, g = g, b = b, hasOpacity = false,
		swatchFunc = function() set(key, ColorPickerFrame:GetColorRGB()) end,
		cancelFunc = function(previous)
			-- (une seconde couleur qui n'existait pas avant le sélecteur n'existe pas davantage après)
			if second and not own then set(key) else set(key, previous.r, previous.g, previous.b) end
		end,
	})
end

-- Pastille de la couleur d'une catégorie, ou de sa seconde couleur (`second`), celle des traits fins
-- et des éclats. Un clic gauche ouvre le sélecteur de couleur ; un clic droit rend la couleur
-- d'origine, ou retire la seconde, qui redevient la première ; Maj-clic échange les deux.
-- `swatch.fill` est son aplat.
local function AddSwatch(parent, key, second)
	local swatch = CreateFrame("Button", nil, parent)
	swatch:SetSize(18, 18)
	swatch:RegisterForClicks("AnyUp")
	-- un liseré de bronze, un filet noir, puis l'aplat : comme sertie
	local border = swatch:CreateTexture(nil, "BACKGROUND")
	border:SetAllPoints()
	border:SetColorTexture(0.62, 0.56, 0.46, 1)
	local groove = swatch:CreateTexture(nil, "BORDER")
	groove:SetPoint("TOPLEFT", 1, -1)
	groove:SetSize(16, 16)
	groove:SetColorTexture(0, 0, 0, 1)
	local fill = swatch:CreateTexture(nil, "ARTWORK")
	fill:SetPoint("TOPLEFT", 2, -2)
	fill:SetSize(14, 14)
	swatch.fill = fill
	swatch:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
	swatch:SetScript("OnClick", function(_, mouseButton)
		PlaySound(SOUNDKIT.IG_MAINMENU_OPTION)
		if IsShiftKeyDown() then
			ns.SwapColors(key)
		elseif mouseButton == "RightButton" then
			(second and ns.SetColor2 or ns.SetColor)(key)
		else
			PickColor(key, second)
		end
	end)
	swatch:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip_SetTitle(GameTooltip, second and L.COLOR_SECOND or L.COLOR)
		GameTooltip_AddNormalLine(GameTooltip, second and L.COLOR_SECOND_TIP or L.COLOR_TIP)
		GameTooltip_AddInstructionLine(GameTooltip, L.TIP_COLOR_SET)
		GameTooltip_AddInstructionLine(GameTooltip, second and L.TIP_COLOR_SAME or L.TIP_COLOR_RESET)
		GameTooltip_AddInstructionLine(GameTooltip, L.TIP_COLOR_SWAP)
		GameTooltip:Show()
	end)
	swatch:SetScript("OnLeave", function() GameTooltip:Hide() end)
	refreshers[#refreshers + 1] = function()
		local r, g, b = (second and ns.GetColor2 or ns.GetColor)(key)
		fill:SetColorTexture(r, g, b)
	end
	return swatch
end

-- Objets écartés par leur nom : leur nombre à gauche et, à son survol, leurs noms ; à droite, le
-- bouton qui écarte l'objet visé en ce moment, ou cesse de l'écarter
local function AddIgnore(column)
	local row = CreateFrame("Frame", nil, column.parent)
	row:SetSize(column.width, 26)
	row:SetPoint("TOPLEFT", column.x, column.y)
	row:EnableMouse(true)
	column.y = column.y - ROW
	local label = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
	label:SetPoint("LEFT", 0, 0)
	row:SetScript("OnEnter", function(self)
		local names = ns.IgnoredNames()
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip_SetTitle(GameTooltip, L.IGNORED:format(#names))
		GameTooltip_AddNormalLine(GameTooltip, L.IGNORED_TIP)
		for index = 1, math.min(#names, 12) do GameTooltip_AddInstructionLine(GameTooltip, names[index]) end
		GameTooltip:Show()
	end)
	row:SetScript("OnLeave", function() GameTooltip:Hide() end)
	local button = AddButton(row, "IGNORE_TARGET", ns.IgnoreTarget, 170)
	button:SetPoint("RIGHT", 0, 0)
	refreshers[#refreshers + 1] = function() label:SetText(L.IGNORED:format(#ns.IgnoredNames())) end
end

-- Touches qui ne font pas un raccourci à elles seules
local MODIFIER_KEYS = {
	LALT = true, RALT = true, ALT = true, LCTRL = true, RCTRL = true, CTRL = true, LSHIFT = true, RSHIFT = true, SHIFT = true,
	LMETA = true, RMETA = true, META = true, UNKNOWN = true,
}

-- Renvoie la touche précédée des touches de modification tenues ("SHIFT-E"), dans l'ordre
-- qu'attend le jeu ; nil pour une touche de modification seule
local function KeyChord(key)
	if MODIFIER_KEYS[key] then return nil end
	local chord = ""
	if IsAltKeyDown() then chord = chord .. "ALT-" end
	if IsControlKeyDown() then chord = chord .. "CTRL-" end
	if IsShiftKeyDown() then chord = chord .. "SHIFT-" end
	if IsMetaKeyDown and IsMetaKeyDown() then chord = chord .. "META-" end
	return chord .. key
end

-- Renvoie le nom que porte dans un raccourci un bouton de souris reçu par OnClick, hors
-- boutons gauche et droit, qui ne s'assignent pas
local function MouseKey(mouseButton)
	if mouseButton == "MiddleButton" then return "BUTTON3" end
	local number = mouseButton:match("^Button(%d+)$")
	return number and "BUTTON" .. number
end

-- Touche d'interaction : son nom à gauche, à droite un bouton qui l'affiche. Un clic gauche
-- sur le bouton attend la prochaine touche (ou bouton de souris, ou cran de molette), Échap
-- annule ; un clic droit retire la touche. Une touche qui sert déjà à un autre raccourci du
-- jeu doit être pressée une seconde fois pour lui être prise. Renvoie de quoi interrompre
-- l'attente d'une touche.
local function AddKeybind(column, name)
	local row = CreateFrame("Frame", nil, column.parent)
	row:SetSize(column.width, 26)
	row:SetPoint("TOPLEFT", column.x, column.y)
	row:EnableMouse(true)
	column.y = column.y - ROW
	local label = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
	label:SetPoint("LEFT", 0, 0)
	Caption(label, name)
	SetTooltip(row, name)

	local button = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
	button:SetSize(170, 22)
	button:SetPoint("RIGHT", 0, 0)
	button:RegisterForClicks("AnyUp")
	button:EnableKeyboard(false) -- ne pas capter de touches tant qu'on n'écoute pas
	keybindButton = button
	local listening = false  -- le bouton attend une touche
	local contested          -- touche qui sert déjà ailleurs, en attente d'une seconde pression

	local function ShowTooltip()
		GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
		GameTooltip_SetTitle(GameTooltip, L[name])
		if contested then
			GameTooltip_AddNormalLine(GameTooltip, L.KEY_TAKEN:format(ns.KeyText(contested), ns.KeyOwner(contested) or "?"))
		elseif listening then
			GameTooltip_AddNormalLine(GameTooltip, L.KEY_LISTEN_TIP)
		else
			GameTooltip_AddNormalLine(GameTooltip, L[name .. "_TIP"])
			GameTooltip_AddInstructionLine(GameTooltip, L.TIP_KEY_SET)
			GameTooltip_AddInstructionLine(GameTooltip, L.TIP_KEY_CLEAR)
		end
		GameTooltip:Show()
	end

	local function Update()
		local key = ns.GetInteractKey()
		SetLabel(button, contested and L.CONFIRM or listening and L.KEY_LISTEN or key and ns.KeyText(key) or L.KEY_NONE)
		if button:IsMouseOver() then ShowTooltip() end
	end

	-- Tant qu'il attend une touche, le bouton garde pour lui le clavier et la molette
	local function Listen(on)
		listening, contested = on, nil
		button:EnableKeyboard(on)
		button:EnableMouseWheel(on)
		Update()
	end

	local function Assign(key)
		local owner = key and ns.KeyOwner(key)
		local changed, reason = ns.SetInteractKey(key)
		if not changed then
			ns.Print(reason)
		elseif owner then
			ns.Print(L.MSG_KEY_REPLACED:format(ns.KeyText(key), owner))
		end
	end

	local function Press(key)
		if key == "ESCAPE" then Listen(false) return end
		local chord = KeyChord(key)
		if not chord then return end
		if chord ~= contested and ns.KeyOwner(chord) then
			contested = chord
			ns.Print(L.KEY_TAKEN:format(ns.KeyText(chord), ns.KeyOwner(chord)))
			Update()
			return
		end
		Listen(false)
		Assign(chord)
	end

	button:SetScript("OnKeyDown", function(_, key) Press(key) end)
	button:SetScript("OnMouseWheel", function(_, delta) Press(delta > 0 and "MOUSEWHEELUP" or "MOUSEWHEELDOWN") end)
	button:SetScript("OnClick", function(self, mouseButton)
		if blockClick > 0 or not self:IsMouseOver() then return end
		PlaySound(SOUNDKIT.IG_MAINMENU_OPTION)
		local mouseKey = MouseKey(mouseButton)
		if listening then
			if mouseKey then Press(mouseKey) else Listen(false) end
		elseif mouseButton == "RightButton" then
			Assign(nil)
		elseif mouseButton == "LeftButton" then
			if InCombatLockdown() then ns.Print(L.MSG_KEY_COMBAT) else Listen(true) end
		end
	end)
	button:SetScript("OnEnter", ShowTooltip)
	button:SetScript("OnLeave", function() GameTooltip:Hide() end)
	button:SetScript("OnEvent", Update) -- raccourcis changés ailleurs, dans les options du jeu par exemple
	button:RegisterEvent("UPDATE_BINDINGS")
	refreshers[#refreshers + 1] = Update
	-- pour la fermeture de la fenêtre : rend le clavier si le bouton attendait une touche
	return function()
		if listening then Listen(false) end
	end
end

---------------------------------------------------------------------------
-- Fenêtre
---------------------------------------------------------------------------

local function RefreshMenu()
	refreshing = true
	for _, refresh in ipairs(refreshers) do refresh() end
	refreshing = false
end

-- Montre une page : "settings", ou "look", avec les objets dont elle règle l'apparence
-- s'ils sont donnés ("all", ou une catégorie, que l'aperçu montre alors)
local function Open(name, scope)
	openPage, effectScope = name, scope or effectScope
	for key, page in pairs(pages) do page:SetShown(key == name) end
	RefreshMenu()
	if scope and scope ~= "all" and ns.ShowPreviewCategory then ns.ShowPreviewCategory(scope) end
end

-- Titre de la page des objets : il dit pour lesquels elle règle l'apparence
local function LookTitle()
	local category = ScopeCategory()
	return category and L.LOOK_OF:format(L["CATEGORY_" .. category:upper()]) or L.LOOK_OF_ALL
end

-- Case du bandeau des objets, à `x` et large de `width` : une icône et, dessous, un nom. La cliquer
-- règle la page sur ces objets, et l'aperçu les montre. Pour une catégorie (`key`), elle porte aussi,
-- à droite de l'icône, la case qui la met ou non en lumière et ses deux couleurs, l'une sous l'autre. Son infobulle dit ce
-- qu'il advient des autres objets quand on règle ceux-là.
local function AddEntry(parent, x, width, name, icon, key)
	local scope = key or "all"
	local row = CreateFrame("CheckButton", nil, parent)
	row:SetSize(width - 2, STRIP - 10)
	row:SetPoint("TOPLEFT", x, -5)
	row.scope = scope
	row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
	-- l'icône, la case et la pastille tiennent ensemble au milieu de la case
	local content = SLOT + (key and 52 or 0)
	local image, slot = Skin.Slot(row, SLOT, "TOPLEFT", (width - 2 - content) / 2 + 3, -6)
	Skin.SetIcon(image, icon)
	-- la case choisie : une lueur dorée derrière son icône (vu en jeu le 2026-11-09, un aplat sur toute
	-- la case faisait un pavé terne) ; sans l'image de Lueur, le surlignage des listes du jeu
	local chosen = row:CreateTexture(nil, "BACKGROUND")
	chosen:SetBlendMode("ADD")
	if chosen:SetTexture(MEDIA .. "glow.tga") == false then
		chosen:SetTexture("Interface\\QuestFrame\\UI-QuestLogTitleHighlight")
		chosen:SetAllPoints()
		chosen:SetVertexColor(1, 0.82, 0, 0.45)
	else
		chosen:SetSize(SLOT * 3.2, SLOT * 2.3)
		chosen:SetPoint("CENTER", slot, "CENTER", 0, -4)
		chosen:SetVertexColor(1, 0.74, 0.2, 0.85)
	end
	local ring = row:CreateTexture(nil, "OVERLAY", nil, 1)
	ring:SetTexture("Interface\\Buttons\\CheckButtonHilight")
	ring:SetBlendMode("ADD")
	ring:SetSize(SLOT, SLOT)
	ring:SetPoint("CENTER", slot, "CENTER", 0, 0)
	local title = row:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
	title:SetPoint("BOTTOM", row, "BOTTOM", 0, 4)
	Caption(title, name)
	row:SetScript("OnClick", function()
		PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
		Open("look", scope)
	end)
	row:HookScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip_SetTitle(GameTooltip, L[name])
		GameTooltip_AddNormalLine(GameTooltip, key and L.SCOPE_ONE_TIP or L.SCOPE_ALL_TIP)
		GameTooltip:Show()
	end)
	row:HookScript("OnLeave", function() GameTooltip:Hide() end)

	if key then
		local toggle = CreateFrame("CheckButton", nil, row, "MinimalCheckboxTemplate")
		toggle:SetPoint("LEFT", slot, "RIGHT", 5, 0)
		toggle:SetScript("OnClick", function(self)
			local checked = self:GetChecked()
			PlaySound(checked and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
			ns.SetCategory(key, checked)
		end)
		SetTooltip(toggle, name)
		local swatch = AddSwatch(row, key)
		swatch:SetPoint("LEFT", toggle, "RIGHT", 1, 10)
		-- sous elle, la seconde couleur
		local swatch2 = AddSwatch(row, key, true)
		swatch2:SetPoint("TOP", swatch, "BOTTOM", 0, -2)
		row.toggle, row.swatch, row.swatch2 = toggle, swatch, swatch2
	end
	refreshers[#refreshers + 1] = function()
		local selected = effectScope == scope
		local shown = not key or ns.IsCategoryShown(key) and true or false
		row:SetChecked(selected)
		chosen:SetShown(selected)
		ring:SetShown(selected)
		image:SetDesaturated(not shown)
		Dim(title, shown, 1, 0.82, 0)
		if key then row.toggle:SetChecked(shown) end
	end
	return row
end

-- Le profil du personnage : son nom entre deux flèches, comme la police ; dessous, de quoi en créer un
-- (réglages d'origine), doubler celui-ci, le renommer, le supprimer. Un nom se tape à la place du
-- choix, et se valide par Entrée ou OK ; supprimer se confirme par un second clic, comme la remise à zéro.
local function AddProfile(column)
	local naming       -- nil, ou ce à quoi servira le nom tapé : "new", "copy", "rename"
	local confirmLeft  -- secondes qui restent pour confirmer la suppression
	local list, steps = {}, 0
	local parent, top = column.parent, column.y

	local row = CreateFrame("Frame", nil, parent)
	row:SetSize(column.width, 28)
	row:SetPoint("TOPLEFT", column.x, top)
	row:EnableMouse(true)
	local stepper = CreateFrame("Frame", nil, row, "MinimalSliderWithSteppersTemplate")
	stepper:SetSize(column.width, 20)
	stepper:SetPoint("CENTER", 0, 0)
	stepper.Slider:Hide()
	local text = stepper:CreateFontString(nil, "ARTWORK", "GameFontNormal")
	text:SetPoint("CENTER", stepper.Slider, "CENTER", 0, 0)
	stepper:RegisterCallback(MinimalSliderWithSteppersMixin.Event.OnValueChanged, function(_, number)
		local chosen = list[math.floor(number + 0.5)]
		if chosen and not refreshing and chosen.id ~= ns.ActiveProfile() then ns.UseProfile(chosen.id) end
	end, row)
	SetTooltip(row, "HEADER_PROFILE")

	local entry = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
	entry:SetSize(column.width - 10, 22)
	entry:SetPoint("TOPLEFT", column.x + 7, top - 3)
	entry:SetAutoFocus(false)
	entry:SetMaxLetters(24)
	entry:Hide()

	local gap = 4
	local width = (column.width - 3 * gap) / 4
	local buttons = {}
	local function Ask(kind)
		return function()
			naming, confirmLeft = kind, nil
			entry:SetText(kind == "new" and "" or ns.ProfileName(ns.ActiveProfile()))
			ns.Refresh()
			entry:SetFocus()
			entry:HighlightText()
		end
	end
	buttons[1] = AddButton(parent, "PROFILE_NEW", Ask("new"), width)
	buttons[2] = AddButton(parent, "PROFILE_COPY", Ask("copy"), width)
	buttons[3] = AddButton(parent, "PROFILE_RENAME", Ask("rename"), width)
	local delete = AddButton(parent, "PROFILE_DELETE", function()
		if confirmLeft then
			confirmLeft = nil
			ns.DeleteProfile()
		else
			confirmLeft = CONFIRM_TIME
		end
	end, width)
	buttons[4] = delete
	for index, button in ipairs(buttons) do
		button:SetPoint("TOPLEFT", column.x + (index - 1) * (width + gap), top - 36)
	end
	delete:SetScript("OnUpdate", function(self, elapsed)
		if confirmLeft then
			confirmLeft = confirmLeft - elapsed
			if confirmLeft <= 0 then confirmLeft = nil end
		end
		SetLabel(self, confirmLeft and L.CONFIRM or L.PROFILE_DELETE)
	end)

	local function Close()
		naming = nil
		entry:ClearFocus()
		ns.Refresh()
	end
	local function Accept()
		local done, reason
		if naming == "rename" then
			done, reason = ns.RenameProfile(entry:GetText())
		else
			done, reason = ns.NewProfile(entry:GetText(), naming == "copy")
		end
		-- (un nom qui ne convient pas : la raison dans la discussion, et la saisie reste ouverte)
		if done then Close() elseif reason then ns.Print(reason) end
	end
	entry:SetScript("OnEnterPressed", Accept)
	entry:SetScript("OnEscapePressed", Close)
	local function Plain(name, onClick)
		local button = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
		button:SetSize(width, 22)
		Caption(button, name)
		button:SetScript("OnClick", function()
			PlaySound(SOUNDKIT.IG_MAINMENU_OPTION)
			onClick()
		end)
		return button
	end
	local cancel = Plain("PROFILE_CANCEL", Close)
	cancel:SetPoint("TOPRIGHT", parent, "TOPLEFT", column.x + column.width, top - 36)
	local accept = Plain("PROFILE_OK", Accept)
	accept:SetPoint("RIGHT", cancel, "LEFT", -gap, 0)

	refreshers[#refreshers + 1] = function()
		list = ns.Profiles()
		local active, index = ns.ActiveProfile(), 1
		for position, profile in ipairs(list) do
			if profile.id == active then index = position end
		end
		-- (un seul profil : deux crans, et les flèches grisées)
		local count = math.max(#list, 2)
		if count ~= steps then
			steps = count
			stepper:Init(index, 1, count, count - 1)
		end
		stepper:SetValue(index)
		stepper:SetEnabled(#list > 1)
		text:SetText(list[index].name)
		row:SetShown(not naming)
		entry:SetShown(naming ~= nil)
		for _, button in ipairs(buttons) do button:SetShown(not naming) end
		delete:SetEnabled(#list > 1)
		cancel:SetShown(naming ~= nil)
		accept:SetShown(naming ~= nil)
	end
	-- la fenêtre refermée en pleine saisie : elle se rouvre sur le choix du profil
	parent:HookScript("OnHide", function() naming, confirmLeft = nil, nil end)
	column.y = top - 60
end

-- Range des panneaux en colonne sur une page, du haut jusqu'au pied : `cards` donne pour chacun le nom
-- de son titre et la fonction qui le remplit. Chacun prend la hauteur de ce qu'il contient, et ils se
-- partagent ce qui reste de `height`, pour que deux colonnes voisines finissent ensemble.
local function Pile(page, x, width, height, cards)
	local columns, used = {}, (#cards - 1) * GAP
	for index, card in ipairs(cards) do
		local column = NewCard(page, x, 0, width, 100, card[1])
		card[2](column)
		column.height = CARD_FOOT - column.y
		used = used + column.height
		columns[index] = column
	end
	local spare, y = math.max(0, math.floor((height - used) / #cards)), 0
	for index, column in ipairs(columns) do
		local tall = index == #columns and height + y or column.height + spare
		column.parent:SetHeight(tall)
		column.parent:ClearAllPoints()
		column.parent:SetPoint("TOPLEFT", x, y)
		y = y - tall - GAP
	end
end

local function CreateMenu()
	local frame = Skin.Window("LueurMenu", WIDTH, HEIGHT)
	menu = frame
	frame.title:SetText("Lueur")
	-- La place de la fenêtre se note quand on la lâche, et encore quand elle se ferme (voir OnHide) : Drawcraft
	-- 1.0.0 relève que OnDragStop ne lui est pas toujours parvenu en jeu, sur Forever
	frame.KeepPlace = function(self)
		self:StopMovingOrSizing()
		local point, _, relativePoint, x, y = self:GetPoint(1)
		if not (point and x and y) then return end
		-- "+ 0" : pas de -0 dans les réglages sauvegardés, Lua 5.1 y relirait tous les zéros en -0
		ns.db.menuPoint = { point, relativePoint, x + 0, y + 0 }
	end
	frame:SetScript("OnDragStop", frame.KeepPlace)
	local saved = ns.db.menuPoint
	frame:ClearAllPoints()
	if saved then
		frame:SetPoint(saved[1], UIParent, saved[2], saved[3], saved[4])
	else
		frame:SetPoint("LEFT", UIParent, "LEFT", 30, 20) -- à gauche : le personnage reste visible
	end

	-- Sous la barre de titre, à droite du portrait : le nom de la page
	local heading = frame:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
	heading:SetPoint("TOPLEFT", 68, -33)
	refreshers[#refreshers + 1] = function()
		heading:SetText(openPage == "look" and LookTitle() or L[PAGE_TITLES[openPage]])
	end

	-- Les onglets du bord droit : un par page
	local list = { { "look", Skin.PORTRAIT, "HEADER_OBJECTS" }, { "settings", ICONS .. SETTINGS_ICON, "SETTINGS" } }
	frame.tabs = {}
	local previous
	for _, tab in ipairs(list) do
		local name, text = tab[1], tab[3]
		local button = Skin.SideTab(frame, previous, tab[2], function() Open(name) end)
		captions[#captions + 1] = function() button.tooltipText = L[text] end
		button.tooltipText = L[text]
		refreshers[#refreshers + 1] = function() button:SetChecked(openPage == name) end
		frame.tabs[name], previous = button, button
	end

	local height = HEIGHT - TOP - FOOT
	for _, tab in ipairs(list) do
		local page = CreateFrame("Frame", nil, frame)
		page:SetSize(WIDTH - 2 * EDGE, height)
		page:SetPoint("TOPLEFT", EDGE, -TOP)
		pages[tab[1]] = page
	end

	-- Page des objets. En haut leur bandeau : tous, puis chaque catégorie.
	local page = pages.look
	local strip = Skin.Card(page, page:GetWidth(), STRIP)
	strip:SetPoint("TOPLEFT", 0, 0)
	local cell = (page:GetWidth() - 12) / (#ns.CATEGORY_ORDER + 1)
	AddEntry(strip, 6, cell, "SCOPE_ALL", Skin.PORTRAIT)
	for index, key in ipairs(ns.CATEGORY_ORDER) do
		AddEntry(strip, 6 + index * cell, cell, "CATEGORY_" .. key:upper(), ICONS .. (CATEGORY_ICONS[key] or "INV_Misc_QuestionMark"), key)
	end

	-- Dessous, à gauche : l'aperçu, sur le modèle d'un objet de la catégorie choisie (Preview.lua)
	local lower = height - STRIP - GAP
	local stage = Skin.Card(page, VIEW, lower)
	stage:SetPoint("TOPLEFT", 0, -STRIP - GAP)
	if ns.PreviewPane then ns.PreviewPane(stage, VIEW - 12, lower - 44):SetPoint("TOPLEFT", 6, -6) end

	-- À droite, leur apparence : l'effet et ses réglages. Tout s'applique aussitôt à la lueur en
	-- cours, celle de l'aperçu ou celle de l'objet que le jeu désigne.
	local column = NewCard(page, VIEW + GAP, -STRIP - GAP, page:GetWidth() - VIEW - GAP, lower)
	column.tight = true
	local shared = AddButton(frame, "SHARED", function() ns.ClearOwnSettings(ScopeCategory()) end, 190)
	shared:SetPoint("TOPRIGHT", -EDGE - 2, -30)
	refreshers[#refreshers + 1] = function()
		local category = ScopeCategory()
		-- le bouton n'a de sens que pour une catégorie qui a des réglages à elle
		local own = openPage == "look" and category ~= nil and ns.HasOwnSettings(category)
		shared:SetEnabled(own)
		shared:SetShown(own)
	end
	AddEffects(column)
	AddDivider(column)
	AddSlider(column, "SIZE", "size", nil, true, 200)
	AddSlider(column, "INTENSITY", "intensity", "FORMAT_PERCENT", true, 200)
	AddSlider(column, "OFFSET", "offsetY", nil, true, 200)
	AddDivider(column)
	-- les deux cases de la lueur l'une sous l'autre : leurs noms sont longs, et côte à côte le premier
	-- passait sous la seconde case (vu en jeu le 2026-11-09) ; celles du nom et de l'icône, courtes, côte à côte
	AddCheckbox(column, "SILHOUETTE", ScopedGetter("silhouette"), function(checked)
		ns.SetOption("silhouette", checked, ScopeCategory())
		local failure = ns.SilhouetteFailure()
		if checked and failure then ns.Print(L.MSG_CUTOUT_UNAVAILABLE:format(failure)) end
	end)
	AddOption(column, "FADE", "followAlpha", true)
	local left = column.x
	local showName = AddOption(column, "SHOW_NAME", "showName", true)
	column.x, column.y = left + column.width / 2, column.y + ROW
	local showIcon = AddOption(column, "SHOW_ICON", "showIcon", true)
	column.x = left
	local textSize = AddSlider(column, "TEXT_SIZE", "textSize", "FORMAT_PERCENT", true, 200)
	-- (la lumière seule, avec Plumber ou par le réglage : Lueur n'écrit ni nom ni icône)
	refreshers[#refreshers + 1] = function()
		local bare = Bare()
		showName:SetAvailable(not bare)
		showIcon:SetAvailable(not bare)
		textSize:SetAvailable(not bare and ns.GetOption("showName", ScopeCategory()))
	end
	AddFont(column, "FONT", 200)
	AddSound(column, "SOUND", 200)

	-- Le volet des réglages propres à l'effet (l'Étang) : il prend la place du panneau de l'apparence, le temps
	-- de les faire, l'aperçu restant à côté. Comme l'apparence, ils valent pour les objets que règle la page.
	local pond = NewCard(page, VIEW + GAP, -STRIP - GAP, page:GetWidth() - VIEW - GAP, lower, "EFFECT_POND")
	pond.tight = true
	local back = AddButton(pond.parent, "BACK", function()
		tuning = false
		ns.Refresh()
	end, 110)
	back:SetPoint("TOPRIGHT", -PAD, -8)
	pond.y = pond.y - 12
	AddPopulation(pond)
	AddOption(pond, "POND_TRANSPARENT", "pondTransparent", true)
	-- La case de « Tous » et celle du flotteur règlent le même viseur.
	local marker = AddCheckbox(pond, "POND_MARKER", function()
		return ns.GetOption("pondMarker", "bobber")
	end, function(enabled)
		ns.SetOption("pondMarker", enabled, "bobber")
	end)
	local returnScope
	local editMarker = AddButton(pond.parent, "MARKER_OPTIONS", function()
		returnScope = effectScope
		tuning = "marker"
		Open("look", "bobber")
	end, 176)
	editMarker:SetPoint("TOPRIGHT", -PAD, pond.y + ROW - 3)

	-- Un volet à part pour garder l'aperçu du flotteur à côté des quinze styles.
	local settings = NewCard(page, VIEW + GAP, -STRIP - GAP, page:GetWidth() - VIEW - GAP, lower, "POND_MARKER")
	local done = AddButton(settings.parent, "MARKER_BACK", function()
		tuning = "pond"
		Open("look", returnScope)
	end, 120)
	done:SetPoint("TOPRIGHT", -PAD, -8)
	AddOption(settings, "MARKER_ENABLED", "pondMarker", true)
	AddDivider(settings)
	settings.y = settings.y - 6
	AddEffects(settings, true)
	AddDivider(settings)
	settings.y = settings.y - 8
	AddSlider(settings, "MARKER_SIZE", "markerSize", nil, true)
	settings.y = settings.y - 8
	AddSlider(settings, "MARKER_OFFSET", "markerOffset", nil, true)
	settings.y = settings.y - 8
	local tint = CreateFrame("Frame", nil, settings.parent)
	tint:SetSize(settings.width, 28)
	tint:SetPoint("TOPLEFT", settings.x, settings.y)
	tint.swatch = AddTint(tint, nil, nil, "MARKER_COLOR", 0)
	local reset = AddButton(tint, "MARKER_RESET", ns.ResetMarker, 196)
	reset:SetPoint("RIGHT", 0, 0)
	refreshers[#refreshers + 1] = function()
		local category = ScopeCategory()
		local available = (not category or category == "bobber") and ns.GetOption("effect", "bobber") == "pond"
		marker:SetAvailable(available)
		editMarker:SetEnabled(available)
		if tuning == "marker" and category ~= "bobber" then tuning = "pond" end
		if not ns.EFFECTS[ns.GetOption("effect", category)].tune then tuning = false end
		column.parent:SetShown(not tuning)
		pond.parent:SetShown(tuning == "pond")
		settings.parent:SetShown(tuning == "marker")
	end

	-- Page des réglages : deux colonnes de panneaux, qui valent pour tous les objets. À gauche ce que
	-- chacun règle : Lueur allumé ou non et sa touche, où le jeu cherche, quand la lumière se tait. À
	-- droite ce qui ne sert qu'à certains : l'alternance des deux pistages, la découpe à la taille du
	-- personnage, les réglages de dépannage, le profil.
	page = pages.settings
	local half = (page:GetWidth() - GAP) / 2
	local stopListening
	Pile(page, 0, half, height, {
		{ "HEADER_GENERAL", function(column)
			AddOption(column, "ENABLE", "enabled")
			AddCheckbox(column, "MINIMAP", function() return not ns.db.minimap.hide end, ns.ShowMinimapButton)
			stopListening = AddKeybind(column, "KEY")
			AddLanguage(column, "LANGUAGE", 170)
		end },
		-- jusqu'où et de quel côté le jeu cherche, puis ce qu'il trouve et qui ne s'allume pas : les
		-- deux catégories qui se restreignent (grisées quand elles ne sont pas montrées) et les objets
		-- écartés par leur nom
		{ "HEADER_DETECTION", function(column)
			AddSlider(column, "RANGE", "range", "FORMAT_RANGE", false, 170)
			AddChoice(column, "DIRECTION", ARC_CHOICES, Getter("arc"), Setter("arc"), 3)
			column.y = column.y - 4
			AddDivider(column)
			local trained = AddOption(column, "HIDE_UNTRAINED", "hideUntrained")
			local readables = AddOption(column, "OTHER_READABLES", "otherReadables")
			AddIgnore(column)
			refreshers[#refreshers + 1] = function()
				trained:SetAvailable((ns.IsCategoryShown("ore") or ns.IsCategoryShown("herb")) and true or false)
				readables:SetAvailable(ns.IsCategoryShown("other") and true or false)
			end
		end },
		{ "HEADER_HIDE", function(column)
			AddOption(column, "HIDE_COMBAT", "hideInCombat")
			AddOption(column, "HIDE_INSTANCE", "hideInInstance")
			AddOption(column, "HIDE_LOCKED", "hideLocked")
		end },
	})
	Pile(page, half + GAP, half, height, {
		-- l'alternance des deux pistages, pour qui a les deux métiers de récolte (Tracking.lua, qu'une
		-- mise à jour faite pendant que le jeu tourne n'a pas encore chargé : grisée d'ici là, comme sur
		-- un client qui ne donne pas la liste de ses pistages)
		{ "HEADER_SWITCH", function(column)
			local switch = AddOption(column, "NODE_SWITCH", "nodeSwitch")
			-- (en retrait et grisés tant que l'alternance est arrêtée : ils ne règlent qu'elle)
			Indent(column, SUB)
			local yards = AddSlider(column, "NODE_SWITCH_YARDS", "nodeSwitchYards", "FORMAT_RANGE", false, 150)
			local rest = AddOption(column, "NODE_SWITCH_REST", "nodeSwitchRest")
			Indent(column, -SUB)
			refreshers[#refreshers + 1] = function()
				local available = ns.CanSwitch ~= nil and ns.CanSwitch() and true or false
				local running = available and ns.GetOption("nodeSwitch") and true or false
				switch:SetAvailable(available)
				yards:SetAvailable(running)
				rest:SetAvailable(running)
			end
		end },
		{ "HEADER_SILHOUETTE", function(column)
			local zoneScale = AddSlider(column, "ZONE_SIZE", "bodyScale", "FORMAT_PERCENT", false, 170)
			local zoneShift = AddSlider(column, "ZONE_HEIGHT", "bodyShift", "FORMAT_PERCENT", false, 170)
			local zoneShown = AddCheckbox(column, "ZONE_SHOW", ns.IsZoneShown, ns.ShowZone)
			refreshers[#refreshers + 1] = function()
				-- sur un client qui ne sait pas découper, il n'y a rien à régler
				local available = not ns.SilhouetteFailure()
				zoneScale:SetAvailable(available)
				zoneShift:SetAvailable(available)
				zoneShown:SetAvailable(available)
			end
		end },
		-- ce à quoi l'on ne touche que lorsque quelque chose cloche : un autre addon sur la nameplate,
		-- un objet mal reconnu
		{ "HEADER_ADVANCED", function(column)
			AddOption(column, "GLOW_ONLY", "glowOnly")
			AddOption(column, "DEBUG", "debug")
		end },
		-- le profil du personnage (Settings.lua)
		{ "HEADER_PROFILE", AddProfile },
	})

	for name, shown in pairs(pages) do shown:SetShown(name == openPage) end

	-- Au pied de la fenêtre : la version, et la remise à zéro
	local confirmLeft -- secondes qui restent pour confirmer la remise à zéro, nil hors confirmation
	local reset = AddButton(frame, "DEFAULTS", function()
		if confirmLeft then
			confirmLeft = nil
			ns.ResetOptions()
		else
			confirmLeft = CONFIRM_TIME
		end
	end)
	reset:SetPoint("BOTTOMRIGHT", -EDGE, 12)

	local version = frame:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
	version:SetPoint("BOTTOMLEFT", EDGE + 4, 17)
	local function Sign()
		version:SetText(L.FOOTER:format(ns.sourceVersion))
	end
	captions[#captions + 1] = Sign
	Sign()

	frame:SetScript("OnShow", function()
		PlaySound(SOUNDKIT.IG_MAINMENU_OPEN)
		RefreshMenu()
	end)
	frame:SetScript("OnHide", function(self)
		self:KeepPlace()
		tuning = false
		PlaySound(SOUNDKIT.IG_MAINMENU_CLOSE)
		confirmLeft = nil
		if ns.IsZoneShown() then ns.ShowZone(false) end
		stopListening()
	end)
	frame:SetScript("OnUpdate", function(_, elapsed)
		if blockClick > 0 then blockClick = blockClick - 1 end
		if confirmLeft then
			confirmLeft = confirmLeft - elapsed
			if confirmLeft <= 0 then confirmLeft = nil end
		end
		SetLabel(reset, confirmLeft and L.CONFIRM or L.DEFAULTS)
	end)
	return frame
end

function ns.ToggleMenu()
	local frame = menu or CreateMenu()
	if not frame:IsShown() then
		blockClick = 4
		if keybindButton then keybindButton:EnableKeyboard(false) end
	end
	frame:SetShown(not frame:IsShown())
end

-- /lueur preview : la fenêtre s'ouvre sur la page des objets, où se tient l'aperçu ; elle s'y
-- trouvait déjà : elle se ferme. Renvoie true si l'aperçu est désormais montré.
function ns.TogglePreview()
	if menu and menu:IsShown() and openPage == "look" then
		menu:Hide()
		return false
	end
	if not (menu and menu:IsShown()) then ns.ToggleMenu() end
	Open("look")
	return true
end

---------------------------------------------------------------------------
-- Bouton de la minimap
---------------------------------------------------------------------------

local function PlaceMinimapButton()
	local angle = math.rad(ns.db.minimap.angle)
	local radius = Minimap:GetWidth() / 2 + BUTTON_RADIUS
	minimapButton:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * radius, math.sin(angle) * radius)
end

-- Pendant qu'on le fait glisser, le bouton suit le curseur autour de la minimap
local function DragMinimapButton()
	local centerX, centerY = Minimap:GetCenter()
	local cursorX, cursorY = GetCursorPosition()
	local scale = Minimap:GetEffectiveScale()
	ns.db.minimap.angle = math.deg(math.atan2(cursorY / scale - centerY, cursorX / scale - centerX)) % 360
	PlaceMinimapButton()
end

local function ShowMinimapTooltip(self)
	GameTooltip:SetOwner(self, "ANCHOR_LEFT")
	GameTooltip_SetTitle(GameTooltip, "Lueur")
	GameTooltip_AddNormalLine(GameTooltip, ns.db.enabled and L.TIP_ENABLED or L.TIP_DISABLED)
	GameTooltip_AddInstructionLine(GameTooltip, L.TIP_LEFT_CLICK)
	GameTooltip_AddInstructionLine(GameTooltip, L.TIP_RIGHT_CLICK)
	GameTooltip_AddInstructionLine(GameTooltip, L.TIP_DRAG)
	GameTooltip:Show()
end

-- Mêmes textures et mêmes cotes que les boutons des autres addons, pour s'aligner sur eux
local function CreateMinimapButton()
	local button = CreateFrame("Button", "LueurMinimapButton", Minimap)
	minimapButton = button
	button:SetSize(31, 31)
	button:SetFrameStrata("MEDIUM")
	button:SetFixedFrameStrata(true)
	button:SetFrameLevel(8)
	button:SetFixedFrameLevel(true)
	button:RegisterForClicks("AnyUp")
	button:RegisterForDrag("LeftButton")
	button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

	local background = button:CreateTexture(nil, "BACKGROUND")
	background:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
	background:SetSize(20, 20)
	background:SetPoint("TOPLEFT", 7, -5)
	local icon = button:CreateTexture(nil, "ARTWORK")
	if icon:SetTexture(MEDIA .. "icon.tga") == false then icon:SetTexture(FALLBACK_ICON) end
	icon:SetSize(17, 17)
	icon:SetPoint("TOPLEFT", 7, -6)
	button.icon = icon
	local border = button:CreateTexture(nil, "OVERLAY")
	border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
	border:SetSize(53, 53)
	border:SetPoint("TOPLEFT")

	button:SetScript("OnClick", function(self, mouseButton)
		if mouseButton == "RightButton" then
			ns.Toggle(not ns.db.enabled)
			if self:IsMouseOver() then ShowMinimapTooltip(self) end
		else
			ns.ToggleMenu()
		end
	end)
	button:SetScript("OnEnter", ShowMinimapTooltip)
	button:SetScript("OnLeave", function() GameTooltip:Hide() end)
	button:SetScript("OnDragStart", function(self)
		GameTooltip:Hide()
		self:LockHighlight()
		self:SetScript("OnUpdate", DragMinimapButton)
	end)
	button:SetScript("OnDragStop", function(self)
		self:SetScript("OnUpdate", nil)
		self:UnlockHighlight()
	end)
	PlaceMinimapButton()
end

-- LibDataBroker-1.1 et LibDBIcon-1.0 : ce que connaissent les addons qui rangent les boutons de la
-- minimap et les barres de données. Lueur ne les embarque pas (LibDBIcon se déclare « All Rights
-- Reserved », LibDataBroker n'a pas de licence ; lu le 2026-11-17) : il s'en sert quand un autre
-- addon les a chargées, ce qui est le cas chez la plupart des joueurs. Avec LibDataBroker, Lueur
-- s'annonce aux barres de données ; avec LibDBIcon en plus, c'est elle qui fait le bouton de la
-- minimap, et celui de Lueur n'est pas créé. `broker` : data (l'objet annoncé), icons (LibDBIcon).
local broker = {}
local BROKER_NAME = "Lueur"

-- LibDBIcon garde l'angle et le masquage sous d'autres noms (minimapPos, hide) dans la table qu'on lui
-- donne : celle-ci les lit et les écrit dans les réglages de Lueur, qui gardent leur forme
broker.settings = setmetatable({}, {
	__index = function(_, key)
		if key == "minimapPos" then return ns.db.minimap.angle end
		if key == "hide" then return ns.db.minimap.hide end
	end,
	__newindex = function(self, key, value)
		if key == "minimapPos" then
			if type(value) == "number" then ns.db.minimap.angle = value + 0 end
		elseif key == "hide" then
			ns.db.minimap.hide = value and true or false
		else
			rawset(self, key, value)
		end
	end,
})

local function BrokerLibrary(name)
	local stub = LibStub
	if type(stub) ~= "table" or type(stub.GetLibrary) ~= "function" then return nil end
	local ok, library = pcall(stub.GetLibrary, stub, name, true)
	return ok and type(library) == "table" and library or nil
end

-- S'annonce aux bibliothèques présentes. Renvoie true quand LibDBIcon tient le bouton de la minimap.
local function UseBroker()
	local data = BrokerLibrary("LibDataBroker-1.1")
	if not data or type(data.NewDataObject) ~= "function" then return false end
	if not broker.data then
		local ok, object = pcall(data.NewDataObject, data, BROKER_NAME, {
			type = "launcher",
			label = "Lueur",
			icon = MEDIA .. "icon.tga",
			OnClick = function(_, mouseButton)
				if mouseButton == "RightButton" then ns.Toggle(not ns.db.enabled) else ns.ToggleMenu() end
			end,
			OnTooltipShow = function(tooltip)
				tooltip:AddLine("Lueur", 1, 1, 1)
				tooltip:AddLine(ns.db.enabled and L.TIP_ENABLED or L.TIP_DISABLED, 1, 0.82, 0)
				tooltip:AddLine(L.TIP_LEFT_CLICK, 0.1, 1, 0.1)
				tooltip:AddLine(L.TIP_RIGHT_CLICK, 0.1, 1, 0.1)
			end,
		})
		if not ok or type(object) ~= "table" then return false end
		broker.data = object
	end
	local icons = BrokerLibrary("LibDBIcon-1.0")
	if not icons or type(icons.Register) ~= "function" or type(icons.GetMinimapButton) ~= "function" then return false end
	if not broker.icons then
		if not pcall(icons.Register, icons, BROKER_NAME, broker.data, broker.settings) then return false end
		broker.icons = icons
	end
	return true
end

-- Appelée par Lueur.lua à la connexion, tous les addons chargés : le bouton de LibDBIcon, sinon
-- celui de Lueur
function ns.SetupMinimapButton()
	if not UseBroker() and not minimapButton then CreateMinimapButton() end
	ns.Refresh()
end

---------------------------------------------------------------------------
-- Liens avec le cœur de l'addon et avec le jeu
---------------------------------------------------------------------------

-- Appelée par Settings.lua à chaque changement de réglage, d'où qu'il vienne
function ns.Refresh()
	if minimapButton then
		minimapButton:SetShown(not ns.db.minimap.hide)
		minimapButton.icon:SetDesaturated(not ns.db.enabled) -- gris quand Lueur est désactivé
	end
	if broker.icons then
		-- (LibDBIcon relit dans les réglages si son bouton se montre, et où)
		pcall(broker.icons.Refresh, broker.icons, BROKER_NAME)
		local ok, button = pcall(broker.icons.GetMinimapButton, broker.icons, BROKER_NAME)
		if ok and type(button) == "table" and button.icon and button.icon.SetDesaturated then
			button.icon:SetDesaturated(not ns.db.enabled)
		end
	end
	if menu and menu:IsShown() then RefreshMenu() end
end

-- Appelée par Settings.lua quand la langue change : repose les textes fixes de la fenêtre. Les
-- valeurs suivent avec le rafraîchissement qui accompagne tout changement de réglage.
function ns.Retext()
	for _, apply in ipairs(captions) do apply() end
end


-- Affiche ou masque le bouton de la minimap (case du menu, /lueur minimap)
function ns.ShowMinimapButton(shown)
	ns.db.minimap.hide = not shown
	ns.Refresh()
end

function ns.OpenMenu()
	if not (menu and menu:IsShown()) then ns.ToggleMenu() end
end
end)
