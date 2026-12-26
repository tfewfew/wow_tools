WoWTools.lueur.RegisterSource(function(...)
-- Lueur : les effets
-- Un effet est une façon de dessiner la lueur posée sur l'objet visé. Glow.lua fait vivre
-- l'état commun à tous (arrivée, à portée, indisponible, couleur) et le passe à chaque image
-- à l'effet choisi, qui ne fait que placer et teinter ses propres couches.
--
-- Un effet déclare :
--   Build(fx, Layer)  crée ses couches dans fx ; Layer(image, couche, sous-couche, mélange)
--   Update(fx, c)     les anime ; c décrit l'image en cours (voir Animate dans Glow.lua)
--   wave, flat        l'image de ses ondes et leur aplatissement ; sans wave, pas d'ondes
--   waveGain          leur intensité ; ping = false : pas d'onde régulière
--   band              l'image de sa dissipation, quand ce n'est pas une simple lueur
--   icon              son dessin sur son bouton du menu, couche par couche :
--                     { image, largeur, hauteur, x, y, opacité }, en fractions du côté du bouton ;
--                     une septième valeur vraie blanchit la couche, comme le cœur d'une lumière ;
--                     à sa place, une couleur « rrggbb » garde la teinte naturelle du motif ;
--                     une huitième donne son mélange, quand elle ne s'additionne pas ("BLEND")
--   tune              vrai : l'effet a des réglages à lui, lus par ns.Look(c.category, …), et un volet dans la fenêtre
-- Update peut laisser dans fx.waveSize, fx.waveY et fx.waveAngle la taille de référence des
-- ondes, leur hauteur et leur rotation.

local _, ns = ...

local sin, cos, min, max, sqrt, random, pi, floor = math.sin, math.cos, math.min, math.max, math.sqrt, math.random, math.pi, math.floor
local atan2, abs = math.atan2, math.abs
local TWO_PI = 2 * pi

local GROUND     = 0.36   -- aplatissement d'un cercle posé au sol, sous l'angle habituel de la caméra
local UPRIGHT    = sqrt(1 - GROUND * GROUND) -- ce qu'une hauteur garde à l'écran, sous le même angle
local RING_ORBIT = 0.37   -- rayon de l'anneau fin, en fraction de la largeur de son image
local FOOT       = -0.12  -- hauteur du sol sous le centre de l'objet, en fraction de la taille de l'effet

local function Lerp(a, b, t)
	return a + (b - a) * t
end

-- Une taille nulle rendrait à la couche les dimensions de son image
local function Sized(texture, width, height)
	texture:SetSize(max(width, 0.01), max(height or width, 0.01))
end

local function Tint(texture, r, g, b, a)
	texture:SetVertexColor(r, g, b, a <= 0 and 0 or a >= 1 and 1 or a)
end

local function Place(texture, frame, x, y)
	texture:SetPoint("CENTER", frame, "CENTER", x, y)
end

-- Voile sombre couché au sol, sous la lumière : sans lui, un effet additif s'efface sur la
-- neige ou le sable. Sa couche porte l'image "glow", dont la tache n'occupe que le centre.
local function GroundShade(texture, c, width, y)
	Sized(texture, width, width * GROUND * 1.3)
	Place(texture, c.frame, 0, y)
	Tint(texture, 0, 0, 0, c.alpha * 0.30)
end

ns.Lerp, ns.Sized, ns.Tint, ns.Place = Lerp, Sized, Tint, Place

local EFFECTS = {}
ns.EFFECTS = EFFECTS

-- Ordre du menu : ceux qui entourent l'objet, puis ceux qui se posent au sol ou s'élèvent
ns.EFFECT_ORDER = { "aura", "subtle", "sigil", "brackets", "vortex", "rift", "flame", "storm", "beam", "geyser", "beacon", "orbit", "spirit",
	"ripple", "pond", "sparkle" }

---------------------------------------------------------------------------
-- Tous les effets ordinaires peuvent accompagner le bassin, sauf l'étang lui-même.
ns.MARKER_ORDER, ns.MARKER_STYLES = {}, {}
for _, key in ipairs(ns.EFFECT_ORDER) do
	if key ~= "pond" then
		ns.MARKER_ORDER[#ns.MARKER_ORDER + 1] = key
		ns.MARKER_STYLES[key] = true
	end
end

-- Halos : une même construction, dont chaque variante pèse les couches à sa façon
---------------------------------------------------------------------------

local MOTE_COUNT = 3
local LICK_COUNT, EJECTA_COUNT = 7, 5  -- la couronne de l'aura : ses langues de feu, et les escarbilles qu'elle projette

-- Chaque effet a, en plus de sa forme, quelque chose qui vit : des particules qui naissent, courent et
-- s'éteignent, une danse qui ne se répète pas d'un instant à l'autre (demandé le 2026-11-09 : « plus de
-- folie, trop classique et sans âme »).
local function Halo(weight)
	return {
		band = "halo", wave = "ring", waveGain = weight.waves,

		Build = function(fx, Layer)
			fx.shade = Layer("halo", "BACKGROUND", -1, "BLEND")
			fx.band = Layer("halo", "BACKGROUND")
			fx.wisps = { Layer("wisp", "BACKGROUND", 1), Layer("wisp", "BACKGROUND", 1) }
			fx.ring = Layer("ring", "ARTWORK")
			fx.arcs = Layer("arcs", "ARTWORK", 1)
			fx.motes = {}
			for i = 1, MOTE_COUNT do fx.motes[i] = Layer("glow", "OVERLAY") end
			fx.flare = Layer("flare", "OVERLAY", 1)
			if weight.corona then
				fx.licks, fx.ejecta = {}, {}
				for i = 1, LICK_COUNT do fx.licks[i] = Layer("flame", "BACKGROUND", 2) end
				for i = 1, EJECTA_COUNT do fx.ejecta[i] = Layer("glow", "OVERLAY") end
			end
		end,

		Update = function(fx, c)
			local alpha, ready, locked, flash = c.alpha, c.ready, c.locked, c.flash
			local size = c.size * (1 + 0.45 * (1 - c.arrive))  -- le halo se resserre en arrivant
			fx.waveSize = size

			-- voile sombre sous la lumière : un halo additif s'efface sur la neige ou le sable
			Sized(fx.shade, size * 1.06)
			Tint(fx.shade, 0, 0, 0, alpha * weight.shade * 0.30)

			Sized(fx.band, size * (0.96 + 0.07 * c.breath))
			Tint(fx.band, c.r, c.g, c.b, alpha * weight.band * Lerp(0.50, 0.80, ready) * (0.8 + 0.2 * c.breath))

			-- volutes : deux nappes de filaments tournent en sens contraires dans la bande, qui en paraît vivante
			local wisps = alpha * weight.wisps * (Lerp(0.28, 0.42, ready) + 0.3 * flash) * (1 - 0.6 * locked)
			Sized(fx.wisps[1], size * 1.03)
			fx.wisps[1]:SetRotation(0.22 * c.spin)
			Tint(fx.wisps[1], c.hr, c.hg, c.hb, wisps)
			Sized(fx.wisps[2], size * 0.93)
			fx.wisps[2]:SetRotation(2.1 - 0.31 * c.spin)
			Tint(fx.wisps[2], c.hr, c.hg, c.hb, wisps * 0.8)

			Sized(fx.ring, size)
			Tint(fx.ring, c.hr, c.hg, c.hb, alpha * weight.ring * (Lerp(0.25, 0.75, ready) + 0.25 * flash))

			-- comètes : sens horaire, plus rapides à portée
			Sized(fx.arcs, size)
			fx.arcs:SetRotation(c.spin)
			Tint(fx.arcs, c.hr, c.hg, c.hb, alpha * weight.arcs * Lerp(0.45, 0.95, ready) * (1 - locked))

			Sized(fx.flare, size * (0.34 + 0.10 * ready + 0.04 * c.twinkle + 0.30 * flash + 0.50 * (1 - c.arrive)))
			fx.flare:SetRotation(0.10 * sin(c.phase * 0.5))
			Tint(fx.flare, c.wr, c.wg, c.wb,
				alpha * weight.flare * (Lerp(0.35, 0.90, ready) * (0.7 + 0.3 * c.twinkle) + 0.4 * flash) * (1 - locked))

			-- couronne : des langues de feu lèchent l'anneau vers l'extérieur, chacune à son rythme, et
			-- des escarbilles s'en échappent ; le tout s'embrase au passage à portée
			if fx.licks then
				local time = -c.spin
				for i, lick in ipairs(fx.licks) do
					local angle = 0.12 * c.spin + i * TWO_PI / LICK_COUNT + 0.25 * sin(time * 0.7 + i * 1.7)
					local dance = 0.5 + 0.5 * sin(time * (2.6 + 0.37 * i) + i * 2.1)
					local length = size * (0.20 + 0.16 * dance + 0.10 * ready + 0.30 * flash)
					local radius = size * 0.35 + length * 0.42
					Sized(lick, size * 0.22, length)
					Place(lick, c.frame, cos(angle) * radius, sin(angle) * radius)
					lick:SetRotation(angle - pi / 2)
					Tint(lick, c.r, c.g, c.b, alpha * weight.corona * (Lerp(0.35, 0.70, ready) + 0.3 * flash) * (0.7 + 0.3 * dance) * (1 - locked))
				end
				for i, spark in ipairs(fx.ejecta) do
					local cycle = time * 0.33 + i / EJECTA_COUNT
					local flight = cycle % 1
					local angle = i * 2.4 + floor(cycle) * 1.9 + 0.6 * flight
					local radius = size * (0.37 + 0.45 * flight)
					Place(spark, c.frame, cos(angle) * radius, sin(angle) * radius)
					Sized(spark, size * 0.10 * (1 - 0.6 * flight))
					Tint(spark, c.hr, c.hg, c.hb, alpha * weight.corona * sin(pi * flight) * Lerp(0.40, 1, ready) * (1 - locked))
				end
			end

			-- lucioles : en orbite sur l'anneau, à contresens des comètes, visibles à portée
			local orbit = size * RING_ORBIT
			for i, mote in ipairs(fx.motes) do
				local angle = -0.6 * c.spin + i * TWO_PI / MOTE_COUNT
				local glint = 0.5 + 0.5 * sin(c.phase * 3.1 + i * 2.1)
				Place(mote, c.frame, cos(angle) * orbit, sin(angle) * orbit)
				Sized(mote, size * (0.10 + 0.05 * glint))
				Tint(mote, c.hr, c.hg, c.hb, alpha * weight.motes * ready * (1 - locked) * (0.45 + 0.55 * glint))
			end
		end,
	}
end

EFFECTS.aura   = Halo({ corona = 1, shade = 1.0, band = 0.75, wisps = 1.0, ring = 0.85, arcs = 0.90, flare = 0.90, motes = 1, waves = 1.0 })
EFFECTS.subtle = Halo({ shade = 0.8, band = 0.75, wisps = 0.5, ring = 0.00, arcs = 0.00, flare = 0.45, motes = 0, waves = 0.4 })
EFFECTS.aura.icon = { { "halo", 1, 1, 0, 0, 0.45 }, { "wisp", 1, 1, 0, 0, 0.5 }, { "ring", 1, 1, 0, 0, 1 }, { "flare", 0.6, 0.6, 0, 0, 1, true } }
EFFECTS.subtle.icon = { { "halo", 1, 1, 0, 0, 0.9 }, { "flare", 0.36, 0.36, 0, 0, 0.6, true } }
-- Sert quand les images d'un effet sont introuvables (dossier Media incomplet, ou jeu pas
-- relancé après l'installation) : chaque couche porte alors une texture du jeu.
EFFECTS.fallback = Halo({ shade = 0.0, band = 1.00, wisps = 0.0, ring = 0.00, arcs = 0.00, flare = 1.00, motes = 0, waves = 0.0 })

---------------------------------------------------------------------------
-- Sceau : un cercle de runes et sa figure, qui tournent en sens contraires
---------------------------------------------------------------------------

EFFECTS.sigil = {
	band = "halo", wave = "ring",
	icon = { { "sigil", 1, 1, 0, 0, 1 }, { "glyph", 0.7, 0.7, 0, 0, 0.9, true } },

	Build = function(fx, Layer)
		fx.shade = Layer("halo", "BACKGROUND", -1, "BLEND")
		fx.band = Layer("halo", "BACKGROUND")
		fx.circle = Layer("sigil", "ARTWORK")
		fx.figure = Layer("glyph", "ARTWORK", 1)
		fx.flare = Layer("flare", "OVERLAY")
		fx.turn = 0
	end,

	Update = function(fx, c)
		local alpha, ready, locked, flash = c.alpha, c.ready, c.locked, c.flash
		local size = c.size * (1 + 0.30 * (1 - c.arrive))
		fx.waveSize = size
		-- le sceau s'emballe au passage à portée, et se fige sur un objet indisponible
		fx.turn = fx.turn + c.elapsed * (Lerp(0.22, 0.55, ready) + 2.5 * flash) * (1 - locked)

		Sized(fx.shade, size * 1.10)
		Tint(fx.shade, 0, 0, 0, alpha * 0.34)
		Sized(fx.band, size * (0.94 + 0.05 * c.breath))
		Tint(fx.band, c.r, c.g, c.b, alpha * Lerp(0.28, 0.48, ready) * (0.8 + 0.2 * c.breath))

		local circle = size * 0.94 * (1 + 0.06 * flash)
		Sized(fx.circle, circle)
		fx.circle:SetRotation(fx.turn)
		Tint(fx.circle, c.hr, c.hg, c.hb, alpha * (Lerp(0.55, 0.95, ready) + 0.25 * flash))

		-- les sommets de la figure courent sur le rang de tirets du cercle
		Sized(fx.figure, circle * 0.72)
		fx.figure:SetRotation(-1.6 * fx.turn)
		Tint(fx.figure, c.hr, c.hg, c.hb, alpha * Lerp(0.38, 0.85, ready) * (1 - 0.4 * locked))

		Sized(fx.flare, size * (0.26 + 0.08 * ready + 0.04 * c.twinkle + 0.30 * flash))
		Tint(fx.flare, c.wr, c.wg, c.wb,
			alpha * (Lerp(0.20, 0.80, ready) * (0.7 + 0.3 * c.twinkle) + 0.4 * flash) * (1 - locked))
	end,
}

---------------------------------------------------------------------------
-- Viseur : quatre coins en losange cherchent l'objet, puis se referment sur lui en cadre à portée
---------------------------------------------------------------------------

local BRACKET_CORNER = 0.37            -- place des angles dans brackets.tga, depuis le centre, en fraction de la largeur de l'image
local RUNNER_COUNT, RUNNER_TAIL = 4, 3 -- les éclats qui courent sur le cadre, et la longueur de leur traîne

-- Un point du pourtour d'un carré de demi-côté 1 : un côté par unité de p, dans le sens trigonométrique
local function Perimeter(p)
	local side, along = floor(p) % 4, 2 * (p % 1) - 1
	if side == 0 then return 1, along end
	if side == 1 then return -along, 1 end
	if side == 2 then return -1, -along end
	return along, -1
end

EFFECTS.brackets = {
	wave = "brackets", waveGain = 0.7,
	icon = { { "glow", 1, 1, 0, 0, 0.45 }, { "brackets", 0.94, 0.94, 0, 0, 1 }, { "ring", 0.62, 0.62, 0, 0, 0.55 },
		{ "flare", 0.4, 0.4, 0, 0, 0.9, true } },

	Build = function(fx, Layer)
		fx.shade = Layer("glow", "BACKGROUND", -1, "BLEND")
		fx.haze = Layer("glow", "BACKGROUND")
		fx.echoes = { { texture = Layer("brackets", "BORDER", 1), rate = 9 }, { texture = Layer("brackets", "BORDER", 1), rate = 4.5 } }
		fx.corners = Layer("brackets", "ARTWORK")
		fx.ring = Layer("ring", "ARTWORK", 1)
		fx.inner = Layer("brackets", "ARTWORK", 2)
		fx.runners = {}
		for i = 1, RUNNER_COUNT do
			local runner = {}
			for k = RUNNER_TAIL, 0, -1 do runner[k] = Layer("glow", "OVERLAY", k == 0 and 1 or 0) end
			fx.runners[i] = runner
		end
		fx.darts = {}
		for i = 1, 4 do fx.darts[i] = Layer("flare", "OVERLAY", 1) end
		fx.flare = Layer("flare", "OVERLAY", 2)
	end,

	Update = function(fx, c)
		local alpha, ready, locked, flash = c.alpha, c.ready, c.locked, c.flash
		local time = -c.spin
		-- l'accroche : les coins dépassent leur place d'un rien, puis y reviennent
		local back = ready - 1
		local lock = 1 + 2.70158 * back * back * back + 1.70158 * back * back
		-- hors de portée le cadre, en losange, cherche : il oscille et respire ; à portée il se pose en carré
		local seek = (0.10 * sin(time * 0.9) + 0.05 * sin(time * 2.3 + 1)) * (1 - ready) * (1 - locked)
		local angle = (1 - lock) * pi / 4 + seek
		local size = c.size * (Lerp(1.02, 0.94, lock) + 0.035 * c.breath * (1 - ready) + 0.40 * (1 - c.arrive))
		fx.waveSize, fx.waveAngle = size, angle

		Sized(fx.shade, size * 2.0)
		Tint(fx.shade, 0, 0, 0, alpha * 0.30)
		Sized(fx.haze, size * (1.5 + 0.1 * c.breath))
		Tint(fx.haze, c.r, c.g, c.b, alpha * Lerp(0.30, 0.50, ready))

		-- traînes : deux images du cadre le suivent avec retard, et ne se voient que pendant qu'il tourne ;
		-- sur une nouvelle cible elles repartent du cadre, et non de là où la précédente les avait laissées
		local fresh = c.arrive < (fx.arrive or 1)
		fx.arrive = c.arrive
		for _, echo in ipairs(fx.echoes) do
			if fresh then echo.angle, echo.size = nil, nil end
			local follow = min(c.elapsed * echo.rate, 1)
			echo.angle = Lerp(echo.angle or angle, angle, follow)
			echo.size = Lerp(echo.size or size, size, follow)
			Sized(echo.texture, echo.size)
			echo.texture:SetRotation(echo.angle)
			Tint(echo.texture, c.r, c.g, c.b, alpha * min(math.abs(angle - echo.angle) * 5, 1) * 0.35)
		end

		Sized(fx.corners, size)
		fx.corners:SetRotation(angle)
		Tint(fx.corners, c.hr, c.hg, c.hb, alpha * (Lerp(0.60, 0.95, ready) + 0.25 * flash))

		-- la mise au point : un anneau fin se resserre dans le cadre, et un second cadre, plus petit et presque
		-- blanc, tourne à contresens du premier : carré quand l'autre est losange, losange quand il est carré
		Sized(fx.ring, size * Lerp(1.20, 0.74, lock))
		Tint(fx.ring, c.hr, c.hg, c.hb, alpha * 0.55 * ready * (1 - locked))
		Sized(fx.inner, size * (Lerp(0.56, 0.44, lock) + 0.05 * flash))
		fx.inner:SetRotation(pi / 4 - angle)
		Tint(fx.inner, c.wr, c.wg, c.wb, alpha * (0.80 * ready + 0.2 * flash) * (1 - locked))

		-- des éclats courent sur le cadre, d'un coin à l'autre, chacun suivi de sa traîne ; pâles tant qu'il cherche
		local half = size * BRACKET_CORNER
		local across, up = cos(angle), sin(angle)
		for i, runner in ipairs(fx.runners) do
			for k = 0, RUNNER_TAIL do
				local x, y = Perimeter(time * 0.55 + i - k * 0.07)
				local texture = runner[k]
				Place(texture, c.frame, (x * across - y * up) * half, (x * up + y * across) * half)
				Sized(texture, size * (k == 0 and 0.13 or 0.11) * 0.85 ^ k)
				if k == 0 then
					Tint(texture, c.wr, c.wg, c.wb, alpha * Lerp(0.35, 1, ready) * (1 - locked))
				else
					Tint(texture, c.hr, c.hg, c.hb, alpha * Lerp(0.25, 0.80, ready) * 0.70 ^ k * (1 - locked))
				end
			end
		end

		-- au passage à portée, un éclat part de chaque coin vers le dehors
		for i, dart in ipairs(fx.darts) do
			local corner = angle + (i - 0.5) * pi / 2
			local reach = half * sqrt(2) * (1 + 0.9 * (1 - flash))
			Place(dart, c.frame, cos(corner) * reach, sin(corner) * reach)
			Sized(dart, size * (0.14 + 0.24 * flash))
			dart:SetRotation(corner)
			Tint(dart, c.wr, c.wg, c.wb, alpha * flash * (1 - locked))
		end

		Sized(fx.flare, size * (0.22 + 0.10 * ready + 0.04 * c.twinkle + 0.30 * flash))
		Tint(fx.flare, c.wr, c.wg, c.wb, alpha * (Lerp(0.12, 0.85, ready) * (0.7 + 0.3 * c.twinkle) + 0.4 * flash) * (1 - locked))
	end,
}

---------------------------------------------------------------------------
-- Tourbillon : des bras de lumière s'enroulent autour de l'objet, comme un portail qui s'ouvre
---------------------------------------------------------------------------

EFFECTS.vortex = {
	band = "halo", wave = "ring", waveGain = 0.7,
	icon = { { "halo", 1, 1, 0, 0, 0.4 }, { "swirl", 1.05, 1.05, 0, 0, 1 }, { "flare", 0.4, 0.4, 0, 0, 0.9, true } },

	Build = function(fx, Layer)
		fx.shade = Layer("halo", "BACKGROUND", -1, "BLEND")
		fx.band = Layer("halo", "BACKGROUND")
		fx.outer = Layer("swirl", "ARTWORK")
		fx.inner = Layer("swirl", "ARTWORK", 1)
		fx.motes = {}
		for i = 1, 7 do fx.motes[i] = { Layer("glow", "OVERLAY"), Layer("glow", "OVERLAY") } end
		fx.flare = Layer("flare", "OVERLAY")
		fx.turn = 0
	end,

	Update = function(fx, c)
		local alpha, ready, locked, flash = c.alpha, c.ready, c.locked, c.flash
		local size = c.size * (1 + 0.35 * (1 - c.arrive))
		fx.waveSize = size
		-- le tourbillon s'emballe au passage à portée, et s'arrête presque sur un objet indisponible
		fx.turn = fx.turn + c.elapsed * (Lerp(0.55, 1.15, ready) + 3.0 * flash) * (1 - 0.85 * locked)

		Sized(fx.shade, size * 1.10)
		Tint(fx.shade, 0, 0, 0, alpha * 0.32)
		Sized(fx.band, size * (0.98 + 0.05 * c.breath))
		Tint(fx.band, c.r, c.g, c.b, alpha * Lerp(0.30, 0.50, ready) * (0.8 + 0.2 * c.breath))

		-- deux nappes de bras, la plus petite plus vive : elles tournent dans le sens qui les fait
		-- paraître aspirées vers le centre
		Sized(fx.outer, size * (1.16 + 0.04 * c.breath))
		fx.outer:SetRotation(-fx.turn)
		Tint(fx.outer, c.r, c.g, c.b, alpha * (Lerp(0.60, 0.90, ready) + 0.2 * flash))
		Sized(fx.inner, size * (0.74 - 0.06 * ready))
		fx.inner:SetRotation(1.3 - 1.8 * fx.turn)
		Tint(fx.inner, c.hr, c.hg, c.hb, alpha * Lerp(0.45, 0.95, ready) * (1 - 0.5 * locked))

		-- des éclats sont pris dans le courant : plus ils sont près du centre, plus ils filent
		for i, mote in ipairs(fx.motes) do
			local radius = size * (0.20 + 0.055 * i)
			local angle = i * 1.7 - fx.turn * (3.4 - 0.28 * i)
			for k = 1, 2 do
				local texture, at = mote[k], angle + (k - 1) * 0.16
				Place(texture, c.frame, cos(at) * radius, sin(at) * radius)
				Sized(texture, size * (k == 1 and 0.10 or 0.07))
				Tint(texture, c.wr, c.wg, c.wb, alpha * Lerp(0.45, 1, ready) * (k == 1 and 1 or 0.5) * (1 - locked))
			end
		end

		Sized(fx.flare, size * (0.30 + 0.10 * ready + 0.04 * c.twinkle + 0.30 * flash))
		fx.flare:SetRotation(-0.5 * fx.turn)
		Tint(fx.flare, c.wr, c.wg, c.wb,
			alpha * (Lerp(0.30, 0.90, ready) * (0.7 + 0.3 * c.twinkle) + 0.4 * flash) * (1 - locked))
	end,
}

---------------------------------------------------------------------------
-- Flamme : des langues de feu montent de l'objet, dans sa couleur
---------------------------------------------------------------------------

-- Chaque langue : sa place (en fraction de la largeur du feu), sa hauteur, et de quoi la faire
-- danser à son propre rythme
local TONGUES = {
	{ -0.25, 0.60, 2.9, 0.0 }, { -0.12, 0.88, 3.7, 1.9 }, { 0.01, 1.12, 3.1, 4.1 }, { 0.14, 0.80, 4.3, 2.6 }, { 0.26, 0.54, 3.4, 5.3 },
}
local EMBER_COUNT = 8

EFFECTS.flame = {
	wave = "ring", flat = GROUND, waveGain = 0.6,
	icon = { { "glow", 1, 0.5, 0, -0.32, 0.9 }, { "flame", 0.5, 0.82, -0.17, -0.02, 0.9 }, { "flame", 0.46, 0.7, 0.19, -0.08, 0.9 },
		{ "flame", 0.56, 1, 0.02, 0.07, 1 }, { "flame", 0.3, 0.6, 0.02, -0.13, 1, true } },

	Build = function(fx, Layer)
		fx.shade = Layer("glow", "BACKGROUND", -1, "BLEND")
		fx.pool = Layer("glow", "BACKGROUND")
		fx.tongues = {}
		for i = 1, #TONGUES do fx.tongues[i] = { Layer("flame", "ARTWORK"), Layer("flame", "ARTWORK", 1) } end
		fx.embers = {}
		for i = 1, EMBER_COUNT do fx.embers[i] = Layer("glow", "OVERLAY") end
		fx.smoke = {}
		for i = 1, 3 do fx.smoke[i] = Layer("glow", "BACKGROUND", -1, "BLEND") end
		fx.flare = Layer("flare", "OVERLAY", 1)
	end,

	Update = function(fx, c)
		local size, alpha, ready, locked, flash = c.size, c.alpha, c.ready, c.locked, c.flash
		local foot = FOOT * size
		-- le feu prend à l'arrivée, monte à portée, et couve sur un objet indisponible
		local vigor = (0.80 + 0.30 * ready + 0.30 * flash) * (0.30 + 0.70 * c.arrive) * (1 - 0.50 * locked)
		local time = -c.spin
		fx.waveSize, fx.waveY = size * 0.95, foot

		-- voile sombre dressé derrière le feu
		Sized(fx.shade, size * 1.7, size * 1.9 * vigor)
		Place(fx.shade, c.frame, 0, foot + size * 0.55 * vigor)
		Tint(fx.shade, 0, 0, 0, alpha * 0.24)

		-- braise au pied
		local pool = size * (1.15 + 0.10 * c.breath)
		Sized(fx.pool, pool, pool * GROUND * 1.3)
		Place(fx.pool, c.frame, 0, foot)
		Tint(fx.pool, c.r, c.g, c.b, alpha * Lerp(0.55, 0.95, ready))

		for i, tongue in ipairs(fx.tongues) do
			local shape = TONGUES[i]
			local dance = 0.5 + 0.5 * sin(time * shape[3] + shape[4])
			local flick = 0.5 + 0.5 * sin(time * shape[3] * 2.7 + shape[4] * 1.7)
			local height = size * shape[2] * vigor * (0.74 + 0.20 * dance + 0.10 * flick)
			local width = size * 0.54 * (0.90 + 0.16 * (1 - dance))
			local x = shape[1] * size * 0.80 + sin(time * 1.3 + shape[4]) * size * 0.015
			-- les langues s'ouvrent en éventail, et chacune penche un peu d'un côté puis de l'autre ; une
			-- image tourne autour de son centre : sa base est remise à sa place
			local lean = -0.75 * shape[1] + 0.08 * sin(time * 1.9 + shape[4] * 2.3)
			local outer, core = tongue[1], tongue[2]
			Sized(outer, width, height)
			Place(outer, c.frame, x - sin(lean) * height * 0.46, foot + cos(lean) * height * 0.46)
			outer:SetRotation(lean)
			Tint(outer, c.r, c.g, c.b, alpha * Lerp(0.50, 0.80, ready) * (0.85 + 0.15 * flick))
			-- le cœur de la langue : plus court, plus étroit, presque blanc ; les langues du bord n'en ont guère
			local inner = 1 - 3 * math.abs(shape[1])
			Sized(core, width * 0.60, height * 0.66)
			Place(core, c.frame, x - sin(lean) * height * 0.30, foot + cos(lean) * height * 0.30)
			core:SetRotation(lean)
			Tint(core, c.wr, c.wg, c.wb, alpha * inner * (Lerp(0.35, 0.70, ready) + 0.3 * flash) * (1 - 0.8 * locked))
		end

		-- fumée : des bouffées sombres montent au-dessus du feu et s'y défont
		for i, puff in ipairs(fx.smoke) do
			local climb = (time * 0.16 + i / #fx.smoke) % 1
			Sized(puff, size * (0.55 + 0.60 * climb))
			Place(puff, c.frame, sin(time * 0.6 + i * 2.2) * size * 0.12, foot + size * (0.75 + 0.95 * climb) * vigor)
			Tint(puff, 0, 0, 0, alpha * 0.26 * sin(pi * climb))
		end

		-- escarbilles : elles s'échappent du feu en se balançant
		for i, ember in ipairs(fx.embers) do
			local climb = (time * 0.22 + i / EMBER_COUNT) % 1
			local glint = 0.5 + 0.5 * sin(c.phase * 3.1 + i * 2.1)
			Place(ember, c.frame, (i - 4.5) * size * 0.09 + sin(time * 1.1 + i * 1.9) * size * 0.09, foot + (0.35 + climb * 1.25) * size * vigor)
			Sized(ember, size * (0.10 + 0.04 * glint) * (1 - 0.5 * climb))
			Tint(ember, c.hr, c.hg, c.hb, alpha * sin(pi * climb) * Lerp(0.50, 1, ready) * (1 - locked))
		end

		Sized(fx.flare, size * (0.26 + 0.08 * ready + 0.04 * c.twinkle + 0.30 * flash))
		Place(fx.flare, c.frame, 0, foot + size * 0.05)
		Tint(fx.flare, c.wr, c.wg, c.wb,
			alpha * (Lerp(0.20, 0.70, ready) * (0.7 + 0.3 * c.twinkle) + 0.4 * flash) * (1 - locked))
	end,
}

---------------------------------------------------------------------------
-- Faisceau : une colonne de lumière qui s'élève de l'objet
---------------------------------------------------------------------------

local SPARK_COUNT, HELIX_COUNT = 4, 12

EFFECTS.beam = {
	wave = "ring", flat = GROUND,
	icon = { { "glow", 1, 0.46, 0, -0.3, 0.9 }, { "beam", 0.62, 0.96, 0, 0.02, 1 }, { "beam", 0.3, 0.9, 0, 0.02, 1, true } },

	Build = function(fx, Layer)
		fx.shade = Layer("glow", "BACKGROUND", -1, "BLEND")
		fx.pool = Layer("glow", "BACKGROUND")
		fx.shaft = Layer("beam", "ARTWORK")
		fx.core = Layer("beam", "ARTWORK", 1)
		fx.sparks = {}
		for i = 1, SPARK_COUNT do fx.sparks[i] = Layer("glow", "OVERLAY") end
		fx.helix = {}
		for i = 1, HELIX_COUNT do fx.helix[i] = Layer("glow", "OVERLAY") end
		fx.fan = Layer("flare", "BACKGROUND", 1)
		fx.flare = Layer("flare", "OVERLAY", 1)
	end,

	Update = function(fx, c)
		local size, alpha, ready, locked, flash = c.size, c.alpha, c.ready, c.locked, c.flash
		local foot = FOOT * size
		-- le faisceau jaillit du sol à l'arrivée, s'allonge à portée, retombe sur un objet indisponible
		local height = size * (1.75 + 0.45 * ready + 0.25 * flash) * (0.25 + 0.75 * c.arrive) * (1 - 0.40 * locked)
		local middle = foot + height / 2
		fx.waveSize, fx.waveY = size * 0.90, foot

		-- voile sombre dressé derrière la colonne, plus large qu'elle
		Sized(fx.shade, size * 1.5, height * 1.5)
		Place(fx.shade, c.frame, 0, middle - height * 0.12)
		Tint(fx.shade, 0, 0, 0, alpha * 0.22)

		-- flaque de lumière au pied
		local pool = size * (1.10 + 0.10 * c.breath)
		Sized(fx.pool, pool, pool * GROUND * 1.3)
		Place(fx.pool, c.frame, 0, foot)
		Tint(fx.pool, c.r, c.g, c.b, alpha * Lerp(0.55, 0.90, ready))

		Sized(fx.shaft, size * (0.66 + 0.06 * c.breath + 0.22 * flash), height)
		Place(fx.shaft, c.frame, 0, middle)
		Tint(fx.shaft, c.r, c.g, c.b, alpha * Lerp(0.50, 0.85, ready))

		Sized(fx.core, size * (0.30 + 0.03 * c.breath + 0.14 * flash), height * 0.94)
		Place(fx.core, c.frame, 0, foot + height * 0.47)
		Tint(fx.core, c.wr, c.wg, c.wb, alpha * (Lerp(0.50, 0.95, ready) + 0.3 * flash) * (1 - 0.6 * locked))

		-- étincelles : elles montent le long du faisceau en se balançant, plus vite à portée
		local travel = -c.spin
		for i, spark in ipairs(fx.sparks) do
			local climb = (travel * 0.30 + i / SPARK_COUNT) % 1
			local glint = 0.5 + 0.5 * sin(c.phase * 3.1 + i * 2.1)
			Place(spark, c.frame, sin(travel * 1.3 + i * 1.9) * size * 0.06, foot + climb * height * 0.80)
			Sized(spark, size * (0.13 + 0.05 * glint) * (1 - 0.5 * climb))
			Tint(spark, c.hr, c.hg, c.hb, alpha * sin(pi * climb) * Lerp(0.55, 1, ready) * (1 - locked))
		end

		-- deux brins de lumière s'enroulent autour de la colonne en montant, devant elle puis derrière
		for i, bead in ipairs(fx.helix) do
			local climb = (travel * 0.28 + floor((i + 1) / 2) / (HELIX_COUNT / 2)) % 1
			local angle = climb * TWO_PI * 2.0 + (i % 2) * pi + travel * 1.2
			local depth = sin(angle)
			Place(bead, c.frame, cos(angle) * size * 0.17 * (1 - 0.35 * climb), foot + climb * height * 0.82)
			Sized(bead, size * (0.11 + 0.035 * depth) * (1 - 0.4 * climb))
			Tint(bead, c.wr, c.wg, c.wb, alpha * sin(pi * climb) * (0.55 + 0.45 * depth) * Lerp(0.55, 1, ready) * (1 - locked))
		end
		-- au pied, un éventail de rayons couché sur le sol
		Sized(fx.fan, size * (1.9 + 0.2 * c.breath), size * 0.55)
		Place(fx.fan, c.frame, 0, foot)
		Tint(fx.fan, c.hr, c.hg, c.hb, alpha * Lerp(0.25, 0.60, ready) * (1 - locked))

		Sized(fx.flare, size * (0.30 + 0.08 * ready + 0.04 * c.twinkle + 0.30 * flash))
		Place(fx.flare, c.frame, 0, foot)
		Tint(fx.flare, c.wr, c.wg, c.wb,
			alpha * (Lerp(0.35, 0.90, ready) * (0.7 + 0.3 * c.twinkle) + 0.4 * flash) * (1 - locked))
	end,
}

---------------------------------------------------------------------------
-- Balise : un cristal qui flotte au-dessus de l'objet
---------------------------------------------------------------------------

EFFECTS.beacon = {
	wave = "ring", flat = GROUND,
	icon = { { "glow", 0.9, 0.4, 0, -0.33, 0.8 }, { "beam", 0.2, 0.44, 0, -0.15, 0.8 }, { "glow", 0.85, 0.85, 0, 0.15, 0.6 },
		{ "gem", 0.52, 0.52, 0, 0.15, 1, true } },

	Build = function(fx, Layer)
		fx.shade = Layer("glow", "BACKGROUND", -1, "BLEND")
		fx.pool = Layer("glow", "BACKGROUND")
		fx.thread = Layer("beam", "BACKGROUND", 1)
		fx.aura = Layer("glow", "ARTWORK")
		fx.gem = Layer("gem", "ARTWORK", 1, "BLEND")
		fx.glint = Layer("flare", "OVERLAY")
	end,

	Update = function(fx, c)
		local size, alpha, ready, locked, flash = c.size, c.alpha, c.ready, c.locked, c.flash
		local foot = FOOT * size
		-- le cristal descend se poser au-dessus de l'objet, y flotte, et s'en rapproche à portée
		local hover = size * (Lerp(0.78, 0.66, ready) + 0.55 * (1 - c.arrive) + 0.035 * sin(c.phase) * (1 - locked))
		local gem = size * (0.52 + 0.06 * flash)
		fx.waveSize, fx.waveY = size * 0.80, foot

		GroundShade(fx.shade, c, size * 1.7, foot)
		local pool = size * (0.95 + 0.10 * c.breath)
		Sized(fx.pool, pool, pool * GROUND * 1.3)
		Place(fx.pool, c.frame, 0, foot)
		Tint(fx.pool, c.r, c.g, c.b, alpha * Lerp(0.50, 0.85, ready))

		-- fil de lumière, du sol à la pointe du cristal
		local reach = max(hover - gem * 0.40 - foot, 0.01)
		Sized(fx.thread, size * 0.22, reach)
		Place(fx.thread, c.frame, 0, foot + reach / 2)
		Tint(fx.thread, c.hr, c.hg, c.hb, alpha * Lerp(0.40, 0.75, ready) * (1 - locked))

		Sized(fx.aura, gem * (2.0 + 0.3 * c.breath))
		Place(fx.aura, c.frame, 0, hover)
		Tint(fx.aura, c.r, c.g, c.b, alpha * Lerp(0.50, 0.90, ready))

		Sized(fx.gem, gem)
		Place(fx.gem, c.frame, 0, hover)
		Tint(fx.gem, Lerp(c.r, 1, 0.25), Lerp(c.g, 1, 0.25), Lerp(c.b, 1, 0.25), alpha * Lerp(0.85, 1, ready))

		-- reflet sur la facette la plus claire
		Sized(fx.glint, gem * (0.55 + 0.25 * c.twinkle + 0.60 * flash))
		Place(fx.glint, c.frame, -gem * 0.07, hover + gem * 0.17)
		Tint(fx.glint, c.wr, c.wg, c.wb, alpha * (Lerp(0.30, 0.85, ready) * c.twinkle + 0.5 * flash) * (1 - locked))
	end,
}

---------------------------------------------------------------------------
-- Orbite : trois feux follets tournent autour de l'objet, chacun sur son orbite, comme autour d'un noyau
---------------------------------------------------------------------------

-- Chaque orbite : son inclinaison, l'avance de son feu follet, sa vitesse
local ORBITS, TAIL_LENGTH = { { 0, 0.0, 1.00 }, { 1.05, 2.1, 0.86 }, { -1.05, 4.2, 1.14 } }, 8

EFFECTS.orbit = {
	wave = "ring", waveGain = 0.6,
	icon = { { "ring", 1, 0.46, 0, 0, 0.5 }, { "glow", 0.32, 0.32, -0.33, 0.03, 1, true }, { "glow", 0.3, 0.3, 0.3, -0.1, 1, true },
		{ "glow", 0.2, 0.2, 0.12, 0.14, 0.7 }, { "flare", 0.3, 0.3, 0, 0, 0.6, true } },

	Build = function(fx, Layer)
		fx.shade = Layer("glow", "BACKGROUND", -1, "BLEND")
		fx.core = Layer("glow", "BACKGROUND")
		fx.paths, fx.wisps = {}, {}
		for i = 1, #ORBITS do
			fx.paths[i] = Layer("ring", "BACKGROUND", 1)
			local wisp = {}
			for k = TAIL_LENGTH, 0, -1 do wisp[k] = Layer("glow", "OVERLAY", k == 0 and 1 or 0) end
			fx.wisps[i] = wisp
		end
		fx.flare = Layer("flare", "ARTWORK")
	end,

	Update = function(fx, c)
		local size, alpha, ready, locked = c.size, c.alpha, c.ready, c.locked
		-- les orbites se resserrent en arrivant, puis encore un peu à portée
		local radius = size * Lerp(0.52, 0.44, ready) * (1 + 0.6 * (1 - c.arrive))
		local travel = -2 * c.spin
		fx.waveSize = size

		Sized(fx.shade, size * 1.9)
		Tint(fx.shade, 0, 0, 0, alpha * 0.28)
		Sized(fx.core, size * (0.80 + 0.10 * c.breath))
		Tint(fx.core, c.r, c.g, c.b, alpha * Lerp(0.40, 0.65, ready))

		for i, wisp in ipairs(fx.wisps) do
			local orbit = ORBITS[i]
			-- l'orbite : une ellipse inclinée, qui oscille un peu
			local tilt = orbit[1] + 0.12 * sin(c.phase * 0.5 + i)
			local across, up = cos(tilt), sin(tilt)
			local path = fx.paths[i]
			Sized(path, radius / RING_ORBIT, radius / RING_ORBIT * GROUND)
			path:SetRotation(tilt)
			Tint(path, c.hr, c.hg, c.hb, alpha * Lerp(0.14, 0.30, ready))
			local head = travel * orbit[3] + orbit[2]
			for k = 0, TAIL_LENGTH do
				local angle = head - k * 0.08
				local x, y = cos(angle) * radius, sin(angle) * radius * GROUND
				local depth = -sin(angle)  -- 1 : devant l'objet, -1 : derrière lui, plus petit et plus pâle
				local texture = wisp[k]
				Place(texture, c.frame, x * across - y * up, x * up + y * across)
				Sized(texture, size * (k == 0 and 0.20 or 0.17) * (1 + 0.28 * depth) * 0.90 ^ k)
				if k == 0 then
					Tint(texture, c.wr, c.wg, c.wb, alpha * (0.66 + 0.34 * depth) * Lerp(0.70, 1, ready))
				else
					Tint(texture, c.hr, c.hg, c.hb, alpha * (0.66 + 0.34 * depth) * Lerp(0.50, 0.85, ready) * 0.78 ^ k * (1 - locked))
				end
			end
		end

		-- le noyau
		Sized(fx.flare, size * (0.30 + 0.10 * ready + 0.05 * c.twinkle + 0.30 * c.flash))
		fx.flare:SetRotation(0.2 * travel)
		Tint(fx.flare, c.wr, c.wg, c.wb,
			alpha * (Lerp(0.30, 0.85, ready) * (0.7 + 0.3 * c.twinkle) + 0.4 * c.flash) * (1 - locked))
	end,
}

---------------------------------------------------------------------------
-- Onde : des rides s'étalent sur le sol autour de l'objet
---------------------------------------------------------------------------

local RIPPLE_COUNT = 3

EFFECTS.ripple = {
	wave = "ring", flat = GROUND, ping = false,
	icon = { { "glow", 1, 0.5, 0, 0, 0.5 }, { "ring", 1, 0.44, 0, 0, 0.7 }, { "ring", 0.62, 0.27, 0, 0, 0.9 },
		{ "ring", 0.28, 0.12, 0, 0, 1, true } },

	Build = function(fx, Layer)
		fx.shade = Layer("glow", "BACKGROUND", -1, "BLEND")
		fx.pool = Layer("glow", "BACKGROUND")
		fx.rings = {}
		for i = 1, RIPPLE_COUNT do fx.rings[i] = Layer("ring", "ARTWORK") end
		fx.flare = Layer("flare", "OVERLAY")
	end,

	Update = function(fx, c)
		local size, alpha, ready, locked = c.size, c.alpha, c.ready, c.locked
		local foot = FOOT * size
		local travel = -c.spin
		fx.waveSize, fx.waveY = size * 1.10, foot

		GroundShade(fx.shade, c, size * 2.6, foot)
		local pool = size * (1.20 + 0.12 * c.breath)
		Sized(fx.pool, pool, pool * GROUND * 1.3)
		Place(fx.pool, c.frame, 0, foot)
		Tint(fx.pool, c.r, c.g, c.b, alpha * Lerp(0.55, 0.90, ready))

		-- chaque ride naît au centre, s'élargit en ralentissant et s'éteint
		for i, ring in ipairs(fx.rings) do
			local spread = (travel * 0.40 + i / RIPPLE_COUNT) % 1
			local width = size * Lerp(0.30, 1.70, 1 - (1 - spread) ^ 2) * (0.6 + 0.4 * c.arrive)
			Sized(ring, width, width * GROUND)
			Place(ring, c.frame, 0, foot)
			Tint(ring, c.hr, c.hg, c.hb, alpha * Lerp(0.60, 1, ready) * min(spread * 6, 1) * (1 - spread) ^ 1.3)
		end

		Sized(fx.flare, size * (0.26 + 0.08 * ready + 0.04 * c.twinkle + 0.30 * c.flash))
		Place(fx.flare, c.frame, 0, foot)
		Tint(fx.flare, c.wr, c.wg, c.wb,
			alpha * (Lerp(0.25, 0.80, ready) * (0.7 + 0.3 * c.twinkle) + 0.4 * c.flash) * (1 - locked))
	end,
}

---------------------------------------------------------------------------
-- Étincelles : des éclats naissent et s'éteignent autour de l'objet
---------------------------------------------------------------------------

local STAR_COUNT, DUST_COUNT = 6, 3

EFFECTS.sparkle = {
	icon = { { "glow", 1, 1, 0, 0, 0.45 }, { "flare", 0.64, 0.64, -0.12, 0.1, 1, true }, { "flare", 0.42, 0.42, 0.22, -0.2, 0.9, true },
		{ "flare", 0.3, 0.3, 0.2, 0.26, 0.8, true } },

	Build = function(fx, Layer)
		fx.shade = Layer("glow", "BACKGROUND", -1, "BLEND")
		fx.haze = Layer("glow", "BACKGROUND")
		fx.dust = {}
		for i = 1, DUST_COUNT do fx.dust[i] = Layer("glow", "ARTWORK") end
		fx.stars = {}
		for i = 1, STAR_COUNT do fx.stars[i] = { texture = Layer("flare", "OVERLAY"), age = 0, life = 0 } end
		fx.flash = 0
	end,

	Update = function(fx, c)
		local size, alpha, ready, locked = c.size, c.alpha, c.ready, c.locked

		Sized(fx.shade, size * 1.9)
		Tint(fx.shade, 0, 0, 0, alpha * 0.28)
		Sized(fx.haze, size * (1.55 + 0.12 * c.breath))
		Tint(fx.haze, c.r, c.g, c.b, alpha * Lerp(0.40, 0.62, ready) * (0.85 + 0.15 * c.breath))

		-- poussières : elles montent lentement à travers la lueur
		local travel = -c.spin
		for i, dust in ipairs(fx.dust) do
			local climb = (travel * 0.14 + i / DUST_COUNT) % 1
			Place(dust, c.frame, (i - 2) * size * 0.24 + sin(travel * 0.9 + i * 2.3) * size * 0.05, (climb - 0.45) * size * 0.8)
			Sized(dust, size * 0.11)
			Tint(dust, c.hr, c.hg, c.hb, alpha * sin(pi * climb) * 0.75 * (1 - locked))
		end

		-- éclats : chacun s'allume quelque part dans le disque, s'éteint, puis renaît ailleurs ;
		-- au passage à portée, tous repartent ensemble
		local burst = c.flash > fx.flash
		fx.flash = c.flash
		for _, star in ipairs(fx.stars) do
			star.age = star.age + c.elapsed * Lerp(1, 1.5, ready)
			if burst or star.age >= star.life then
				local angle, reach = random() * TWO_PI, sqrt(random())
				star.x, star.y = cos(angle) * reach, sin(angle) * reach
				star.life = 0.7 + 0.9 * random()
				star.scale = 0.55 + 0.75 * random()
				star.age = burst and 0 or -0.5 * random()  -- hors de ces départs groupés, un temps de noir
			end
			local shine = star.age > 0 and sin(pi * star.age / star.life) or 0
			Place(star.texture, c.frame, star.x * size * 0.40, star.y * size * 0.40)
			Sized(star.texture, size * 0.55 * star.scale * (0.4 + 0.6 * shine) * (1 + 0.25 * ready))
			Tint(star.texture, c.wr, c.wg, c.wb, alpha * shine * Lerp(0.70, 1, ready) * (1 - locked))
		end
	end,
}

---------------------------------------------------------------------------
-- Faille : un trou noir cerclé de lumière, qui aspire des éclats en spirale
---------------------------------------------------------------------------

local SHARD_COUNT = 10

EFFECTS.rift = {
	band = "halo", wave = "ring", waveGain = 0.8,

	Build = function(fx, Layer)
		fx.shade = Layer("halo", "BACKGROUND", -1, "BLEND")
		fx.disc = Layer("swirl", "BACKGROUND")
		fx.inner = Layer("swirl", "ARTWORK")
		fx.hole = Layer("glow", "ARTWORK", 1, "BLEND")
		fx.rim = Layer("ring", "ARTWORK", 2)
		fx.shards = {}
		for i = 1, SHARD_COUNT do
			fx.shards[i] = { head = Layer("flare", "OVERLAY"), tail = Layer("glow", "OVERLAY"), t = i / SHARD_COUNT, angle = i * 2.4 }
		end
		fx.glint = Layer("flare", "OVERLAY", 1)
		fx.turn = 0
	end,

	Update = function(fx, c)
		local alpha, ready, locked, flash = c.alpha, c.ready, c.locked, c.flash
		local size = c.size * (1 + 0.40 * (1 - c.arrive))
		local speed = (Lerp(0.9, 1.9, ready) + 4.0 * flash) * (1 - 0.9 * locked)
		fx.turn = fx.turn + c.elapsed * speed
		fx.waveSize = size

		Sized(fx.shade, size * 1.2)
		Tint(fx.shade, 0, 0, 0, alpha * 0.35)
		-- le disque : deux nappes de bras qui tournent vite, la plus petite presque blanche
		Sized(fx.disc, size * (1.28 + 0.05 * c.breath))
		fx.disc:SetRotation(-fx.turn)
		Tint(fx.disc, c.r, c.g, c.b, alpha * Lerp(0.55, 0.90, ready))
		Sized(fx.inner, size * 0.82)
		fx.inner:SetRotation(1.0 - 2.3 * fx.turn)
		Tint(fx.inner, c.hr, c.hg, c.hb, alpha * Lerp(0.50, 0.95, ready) * (1 - 0.5 * locked))
		-- le trou : un noir plein, qui se contracte au passage à portée, et son anneau de lumière
		local hole = size * (0.66 - 0.14 * flash + 0.03 * c.breath)
		Sized(fx.hole, hole)
		Tint(fx.hole, 0, 0, 0, alpha * 0.97)
		Sized(fx.rim, hole * 0.62 * (1 + 0.03 * c.twinkle))
		Tint(fx.rim, c.wr, c.wg, c.wb, alpha * (Lerp(0.55, 1, ready) + 0.4 * flash) * (1 - 0.7 * locked))

		-- éclats : chacun naît au bord, tombe en spirale vers le trou en accélérant, et y disparaît
		for _, shard in ipairs(fx.shards) do
			shard.t = shard.t + c.elapsed * speed * 0.38
			if shard.t >= 1 then
				shard.t = shard.t - 1
				shard.angle = random() * TWO_PI
			end
			local t = shard.t
			local fall = t * t
			local radius = size * (0.70 * (1 - fall) + 0.10)
			local angle = shard.angle - 5.0 * fall
			local shine = min(t * 6, 1) * (1 - fall) ^ 0.4 * (1 - locked)
			Place(shard.head, c.frame, cos(angle) * radius, sin(angle) * radius)
			Sized(shard.head, size * (0.26 - 0.14 * t))
			shard.head:SetRotation(angle)
			Tint(shard.head, c.wr, c.wg, c.wb, alpha * shine)
			Place(shard.tail, c.frame, cos(angle + 0.22) * radius * 1.04, sin(angle + 0.22) * radius * 1.04)
			Sized(shard.tail, size * (0.16 - 0.08 * t))
			Tint(shard.tail, c.hr, c.hg, c.hb, alpha * shine * 0.7)
		end

		Sized(fx.glint, size * (0.24 + 0.12 * c.twinkle + 0.40 * flash))
		Place(fx.glint, c.frame, -hole * 0.21, hole * 0.21)
		fx.glint:SetRotation(0.4)
		Tint(fx.glint, c.wr, c.wg, c.wb, alpha * (Lerp(0.30, 0.90, ready) * c.twinkle + 0.5 * flash) * (1 - locked))
	end,
}

---------------------------------------------------------------------------
-- Foudre : un nuage d'orage se forme au-dessus de l'objet, et la foudre en tombe sur lui
---------------------------------------------------------------------------

-- Le nuage : des masses sombres qui se chevauchent et dérivent ; pour chacune sa place (en fractions de
-- la taille de l'effet, autour du milieu du nuage), sa largeur, sa hauteur
local BOLT_COUNT = 3
local CLOUD = {
	{ -0.36, -0.02, 0.62, 0.36 }, { -0.12, 0.07, 0.74, 0.46 }, { 0.14, 0.04, 0.70, 0.42 }, { 0.38, -0.03, 0.58, 0.34 },
	{ 0.00, -0.08, 0.86, 0.34 },
}

EFFECTS.storm = {
	wave = "ring", flat = GROUND, waveGain = 0.8,

	Build = function(fx, Layer)
		fx.shade = Layer("glow", "BACKGROUND", -1, "BLEND")
		fx.pool = Layer("glow", "BACKGROUND")
		fx.core = Layer("glow", "ARTWORK")
		fx.bolts = {}
		for i = 1, BOLT_COUNT do
			fx.bolts[i] = { halo = Layer("bolt", "ARTWORK", 1), line = Layer("bolt", "ARTWORK", 2), age = 0, life = 0, pause = 0.6 + i * 0.9,
				from = 0, to = 0 }
		end
		-- le nuage passe devant le haut des éclairs, qui en sortent
		fx.cloud = {}
		for i = 1, #CLOUD do fx.cloud[i] = { dark = Layer("glow", "OVERLAY", 0, "BLEND"), lit = Layer("glow", "OVERLAY", 1) } end
		fx.flare = Layer("flare", "OVERLAY", 2)
		fx.flash = 0
	end,

	Update = function(fx, c)
		local size, alpha, ready, locked, flash = c.size, c.alpha, c.ready, c.locked, c.flash
		local foot = FOOT * size
		local time = -c.spin
		-- (le passage à portée : l'éclair remonte. Un seuil sur sa valeur se manquait quand l'image tardait.)
		local burst = flash > fx.flash
		fx.flash = flash
		-- le nuage descend se former au-dessus de l'objet
		local ceiling = foot + size * (1.25 + 0.5 * (1 - c.arrive) + 0.02 * sin(c.phase))
		fx.waveSize, fx.waveY = size * 1.0, foot

		-- la foudre : chaque éclair part d'un point du nuage et frappe près de l'objet, brille un instant,
		-- puis se tait un bon moment ; plus souvent à portée, et tous ensemble au passage à portée
		local strike = 0  -- l'éclat du plus vif des éclairs : le nuage, le sol et le cœur s'illuminent avec lui
		for _, bolt in ipairs(fx.bolts) do
			bolt.age = bolt.age + c.elapsed
			if bolt.age >= bolt.life + bolt.pause or burst then
				bolt.age = 0
				bolt.life = 0.16 + 0.14 * random()
				bolt.pause = Lerp(3.2, 1.6, ready) + random() * Lerp(4.0, 2.2, ready)
				bolt.from = (random() - 0.5) * size * 0.60
				bolt.to = (random() - 0.5) * size * 0.30
			end
			local shine = 0
			if bolt.age < bolt.life then
				shine = (1 - bolt.age / bolt.life) ^ 0.5 * (0.80 + 0.20 * random()) * c.arrive * (1 - locked)
			end
			strike = max(strike, shine)
			-- l'image de l'éclair va de son sommet à son pied : elle est tournée et étirée du nuage au sol
			local dx, dy = bolt.from - bolt.to, ceiling - foot
			local length = sqrt(dx * dx + dy * dy)
			local lean = atan2(dy, dx) - pi / 2
			local x, y = (bolt.from + bolt.to) / 2, (ceiling + foot) / 2
			Sized(bolt.halo, length * 0.62, length)
			Place(bolt.halo, c.frame, x, y)
			bolt.halo:SetRotation(lean)
			Tint(bolt.halo, c.r, c.g, c.b, alpha * shine)
			Sized(bolt.line, length * 0.50, length)
			Place(bolt.line, c.frame, x, y)
			bolt.line:SetRotation(lean)
			Tint(bolt.line, c.wr, c.wg, c.wb, alpha * shine)
		end

		-- le nuage : sombre, éclairé de l'intérieur dans la couleur de l'objet, et d'un coup à chaque éclair
		for i, puff in ipairs(fx.cloud) do
			local shape = CLOUD[i]
			local drift = sin(time * 0.35 + i * 1.9)
			local x, y = (shape[1] + 0.04 * drift) * size, ceiling + (shape[2] + 0.015 * sin(time * 0.5 + i)) * size
			-- (la tache de l'image n'en occupe que le centre : elle est donnée deux fois plus grande que la masse voulue)
			local width, height = shape[3] * size * (1.9 + 0.1 * drift), shape[4] * size * 1.9
			Sized(puff.dark, width, height)
			Place(puff.dark, c.frame, x, y)
			Tint(puff.dark, 0.05, 0.05, 0.07, alpha * 0.85 * (1 - 0.4 * locked))
			Sized(puff.lit, width * 0.80, height * 0.75)
			Place(puff.lit, c.frame, x, y - height * 0.05)
			Tint(puff.lit, c.r, c.g, c.b, alpha * (Lerp(0.16, 0.30, ready) * (0.8 + 0.2 * drift) + 0.75 * strike) * (1 - 0.7 * locked))
		end

		GroundShade(fx.shade, c, size * 2.4, foot)
		local pool = size * (1.10 + 0.10 * c.breath + 0.35 * strike)
		Sized(fx.pool, pool, pool * GROUND * 1.3)
		Place(fx.pool, c.frame, 0, foot)
		Tint(fx.pool, c.r, c.g, c.b, alpha * (Lerp(0.40, 0.65, ready) + 0.5 * strike))
		Sized(fx.core, size * (0.50 + 0.45 * strike))
		Place(fx.core, c.frame, 0, foot + size * 0.10)
		Tint(fx.core, c.hr, c.hg, c.hb, alpha * (Lerp(0.15, 0.30, ready) + 0.6 * strike) * (1 - 0.6 * locked))
		Sized(fx.flare, size * (0.20 + 0.55 * strike + 0.30 * flash))
		Place(fx.flare, c.frame, 0, foot + size * 0.04)
		Tint(fx.flare, c.wr, c.wg, c.wb, alpha * (0.20 * ready + strike + 0.4 * flash) * (1 - locked))
	end,
}

---------------------------------------------------------------------------
-- Geyser : une fontaine d'éclats jaillit de l'objet et retombe autour de lui
---------------------------------------------------------------------------

local DROP_COUNT = 18

EFFECTS.geyser = {
	wave = "ring", flat = GROUND, waveGain = 0.7,

	Build = function(fx, Layer)
		fx.shade = Layer("glow", "BACKGROUND", -1, "BLEND")
		fx.pool = Layer("glow", "BACKGROUND")
		fx.jet = Layer("beam", "ARTWORK")
		fx.core = Layer("beam", "ARTWORK", 1)
		fx.drops = {}
		for i = 1, DROP_COUNT do
			fx.drops[i] = { texture = Layer(i % 3 == 0 and "flare" or "glow", "OVERLAY"), t = i / DROP_COUNT,
				vx = (random() - 0.5) * 2.4, vy = 1.7 + 0.9 * random() }
		end
		fx.flare = Layer("flare", "OVERLAY", 1)
		fx.flash = 0
	end,

	Update = function(fx, c)
		local size, alpha, ready, locked, flash = c.size, c.alpha, c.ready, c.locked, c.flash
		local foot = FOOT * size
		local force = (0.80 + 0.30 * ready + 0.40 * flash) * (0.4 + 0.6 * c.arrive)
		fx.waveSize, fx.waveY = size * 1.0, foot

		GroundShade(fx.shade, c, size * 2.4, foot)
		local pool = size * (1.20 + 0.10 * c.breath)
		Sized(fx.pool, pool, pool * GROUND * 1.3)
		Place(fx.pool, c.frame, 0, foot)
		Tint(fx.pool, c.r, c.g, c.b, alpha * Lerp(0.55, 0.90, ready))

		-- le jet : une colonne courte, qui bat
		local height = size * (0.85 + 0.12 * c.twinkle) * force * (1 - 0.6 * locked)
		Sized(fx.jet, size * 0.75, height)
		Place(fx.jet, c.frame, 0, foot + height / 2)
		Tint(fx.jet, c.r, c.g, c.b, alpha * Lerp(0.55, 0.90, ready))
		Sized(fx.core, size * 0.34, height * 0.9)
		Place(fx.core, c.frame, 0, foot + height * 0.45)
		Tint(fx.core, c.wr, c.wg, c.wb, alpha * Lerp(0.50, 0.95, ready) * (1 - 0.6 * locked))

		-- gouttes de lumière : lancées du pied, elles montent, s'écartent et retombent ; au passage à
		-- portée, toutes repartent ensemble
		local burst = flash > fx.flash
		fx.flash = flash
		for index, drop in ipairs(fx.drops) do
			drop.t = drop.t + c.elapsed / 1.5 * Lerp(0.8, 1.25, ready) * (1 - 0.8 * locked)
			if burst then drop.t = 1 + index / DROP_COUNT * 0.12 end
			if drop.t >= 1 then
				drop.t = drop.t - 1
				drop.vx, drop.vy = (random() - 0.5) * 2.4, 1.7 + 1.0 * random()
			end
			local t = drop.t
			local rise = (drop.vy * t - 2.7 * t * t) * force
			local landed = rise < 0
			Place(drop.texture, c.frame, drop.vx * t * size * 0.95, foot + max(rise, 0) * size * 0.95)
			Sized(drop.texture, size * (index % 3 == 0 and 0.34 or 0.15) * (1 - 0.5 * t))
			-- (elle s'éteint en approchant du sol, au lieu d'y disparaître d'un coup)
			Tint(drop.texture, c.wr, c.wg, c.wb, alpha * (landed and 0 or min(t * 10, 1) * (1 - t) ^ 0.6 * min(rise * 9, 1)) * (1 - locked))
		end

		Sized(fx.flare, size * (0.30 + 0.08 * ready + 0.05 * c.twinkle + 0.40 * flash))
		Place(fx.flare, c.frame, 0, foot + size * 0.03)
		Tint(fx.flare, c.wr, c.wg, c.wb,
			alpha * (Lerp(0.35, 0.90, ready) * (0.7 + 0.3 * c.twinkle) + 0.4 * flash) * (1 - locked))
	end,
}

---------------------------------------------------------------------------
-- Esprit : deux feux follets dansent autour de l'objet en traînant un ruban de lumière
---------------------------------------------------------------------------

local SPIRITS, RIBBON = { { 0, 0.0, 1.00 }, { pi, 1.3, 0.72 } }, 24

EFFECTS.spirit = {
	band = "halo", wave = "ring", waveGain = 0.5,

	Build = function(fx, Layer)
		fx.shade = Layer("glow", "BACKGROUND", -1, "BLEND")
		fx.haze = Layer("glow", "BACKGROUND")
		fx.spirits = {}
		for i = 1, #SPIRITS do
			local spirit = { ribbon = {} }
			for k = RIBBON, 1, -1 do spirit.ribbon[k] = Layer("glow", "ARTWORK") end
			spirit.body = Layer("glow", "OVERLAY")
			spirit.star = Layer("flare", "OVERLAY", 1)
			fx.spirits[i] = spirit
		end
	end,

	Update = function(fx, c)
		local size, alpha, ready, locked = c.size, c.alpha, c.ready, c.locked
		local time = -c.spin * 1.5
		local reach = size * Lerp(0.66, 0.50, ready) * (1 + 0.6 * (1 - c.arrive)) * (1 - 0.35 * locked)
		fx.waveSize = size

		Sized(fx.shade, size * 2.0)
		Tint(fx.shade, 0, 0, 0, alpha * 0.26)
		Sized(fx.haze, size * (1.30 + 0.10 * c.breath))
		Tint(fx.haze, c.r, c.g, c.b, alpha * Lerp(0.30, 0.50, ready))

		-- chaque feu follet suit un huit couché autour de l'objet, passe devant lui puis derrière ; son
		-- ruban repasse par où il vient de passer
		for i, spirit in ipairs(fx.spirits) do
			local shape = SPIRITS[i]
			local function at(moment)
				local turn = moment + shape[1]
				local depth = cos(turn)
				return sin(turn) * reach * shape[3], (sin(2 * turn + shape[2]) * 0.42 + 0.10 * sin(moment * 0.7 + i)) * reach * shape[3], depth
			end
			local x, y, depth = at(time)
			local near = 1 + 0.25 * depth
			for k, texture in ipairs(spirit.ribbon) do
				local tx, ty, td = at(time - k * 0.04)
				Place(texture, c.frame, tx, ty)
				Sized(texture, size * 0.24 * shape[3] * (1 + 0.25 * td) * 0.95 ^ k)
				Tint(texture, c.hr, c.hg, c.hb, alpha * Lerp(0.50, 0.85, ready) * 0.90 ^ k * (1 - 0.5 * locked))
			end
			Place(spirit.body, c.frame, x, y)
			Sized(spirit.body, size * 0.34 * shape[3] * near)
			Tint(spirit.body, c.wr, c.wg, c.wb, alpha * Lerp(0.75, 1, ready))
			Place(spirit.star, c.frame, x, y)
			Sized(spirit.star, size * (0.46 + 0.14 * c.twinkle + 0.4 * c.flash) * shape[3] * near)
			spirit.star:SetRotation(time * 0.6 + i)
			Tint(spirit.star, c.wr, c.wg, c.wb, alpha * (Lerp(0.55, 1, ready) + 0.4 * c.flash) * (1 - 0.7 * locked))
		end
	end,
}

---------------------------------------------------------------------------
-- Étang : les poissons et les tortues partagent le bassin.
---------------------------------------------------------------------------

-- chaque place de la ronde : son rayon (en fraction de la taille de l'effet), son sens, sa vitesse (en
-- radians par seconde), la longueur de qui l'occupe, sa robe (vrai : celle de l'espèce, claire à taches de
-- couleur ; faux : inversée). Ces six trajectoires sont décalées pour les groupes suivants.
local SHOAL = { { 0.43, 1, 0.40, 1.00, true }, { 0.26, -1, 0.52, 0.74, false }, { 0.54, 1, 0.31, 0.86, true },
	{ 0.35, -1, 0.45, 0.80, true }, { 0.62, -1, 0.27, 0.90, false }, { 0.16, 1, 0.62, 0.62, true } }
-- Chaque morceau : image, cap, position longitudinale du pivot, demi-longueur, demi-largeur,
-- taches, décalage latéral. Les cinq premiers emplacements peuvent projeter une ombre.
-- Les images sont dessinées de dessous en dessus, aux cotes de gen_light.py.
-- Les nageoires suivent la tête (cap 1), la queue suit le tronc (2). Les pattes de la tortue
-- partent de la carapace. Les caps 4 à 7 sont ceux des membres, de chaque côté.
local function Fins(kind, shoulder, side, length)
	kind[6] = { "fin", 4, shoulder, length, length * 0.5, false, side }
	kind[7] = { "fin", 5, shoulder, length, length * 0.5, false, -side }
	return kind
end

-- Taille, allure, cadence, amplitudes, souplesse, hauteur de saut et force des accélérations.
-- Les trois couleurs naturelles sont la robe, les motifs et les extrémités
-- (nageoires ou peau de la tortue). Une robe personnalisée teinte tout le corps.
local FISH = {
	koi = Fins({ robe = "fff6e6", spots = "e63d19", fins = "f5e3c9",
		size = 1, pace = 1, beat = 0.94, sway = { 0.056, 0.17, 0.51 }, flex = 1, leaps = 1, burst = 0.32,
		{ "koitail", 3, -0.52, 0.64, 0.32 }, { "koibody", 2, 0, 0.82, 0.41 }, { "koihead", 1, 0, 0.82, 0.41 },
		{ "koibodyspots", 2, 0, 0.82, 0.41, true }, { "koiheadspots", 1, 0, 0.82, 0.41, true } }, 0.36, 0.105, 0.36),
	goldfish = Fins({ robe = "ff991b", spots = "e8490d", fins = "ffb74c",
		size = 0.88, pace = 0.8, beat = 1.15, sway = { 0.09, 0.19, 0.55 }, flex = 0.88, leaps = 0.8, burst = 0.42,
		{ "goldtail", 3, -0.36, 0.76, 0.76 }, { "goldbody", 2, 0, 0.72, 0.36 }, { "goldhead", 1, 0, 0.72, 0.36 },
		{ "goldbodyspots", 2, 0, 0.72, 0.36, true }, { "goldheadspots", 1, 0, 0.72, 0.36, true } }, 0.13, 0.155, 0.27),
	catfish = Fins({ robe = "948975", spots = "463e32", fins = "b19b7c",
		size = 1.05, pace = 0.7, beat = 0.78, sway = { 0.08, 0.24, 0.61 }, flex = 1, leaps = 0.7, burst = 0.26,
		{ "cattail", 3, -0.70, 0.56, 0.28 }, { "catbody", 2, 0, 0.80, 0.40 }, { "cathead", 1, 0, 0.80, 0.40 },
		{ "catbodyspots", 2, 0, 0.80, 0.40, true }, { "catheadspots", 1, 0, 0.80, 0.40, true } }, 0.18, 0.115, 0.30),
	trout = Fins({ robe = "b5b59a", spots = "492f25", fins = "bd8463",
		size = 0.95, pace = 1.35, beat = 1.3, sway = { 0.035, 0.12, 0.41 }, flex = 0.72, leaps = 1.25, burst = 0.62,
		{ "trouttail", 3, -0.55, 0.50, 0.25 }, { "troutbody", 2, 0, 0.82, 0.41 }, { "trouthead", 1, 0, 0.82, 0.41 },
		{ "troutbodyspots", 2, 0, 0.82, 0.41, true }, { "troutheadspots", 1, 0, 0.82, 0.41, true } }, 0.42, 0.078, 0.24),
	turtle = { robe = "53613a", spots = "ae984c", fins = "899359",
		size = 1.05, leaps = 0.62, pace = 0.54, beat = 0.48, burst = 0.46,
		{ "turtlehead", 1, 0.31, 0.46, 0.23 },
		{ "turtlefront", 4, 0.24, 0.52, 0.26, false, 0.16 }, { "turtlefront", 5, 0.24, 0.52, 0.26, false, -0.16 },
		{ "turtleshell", 2, 0, 0.78, 0.39 }, { "turtlescutes", 2, 0, 0.78, 0.39, true },
		{ "turtlerear", 6, -0.27, 0.39, 0.195, false, 0.169 }, { "turtlerear", 7, -0.27, 0.39, 0.195, false, -0.169 } },
}


ns.FISH, ns.FISH_ORDER = FISH, { "koi", "goldfish", "catfish", "trout", "turtle" }
local SPLASH_COUNT, SPRAY_COUNT, GLINT_COUNT = 12, 14, 3
local RISE_TIME = 0.32   -- élan avant de quitter l’eau
local DIVE_TIME = 1.3    -- après, elle plonge, puis revient
local SPRAY_FALL = 1.7   -- chute des gouttes, en tailles de l'effet par seconde au carré

-- La première particule libre d'une réserve, sinon la plus ancienne
local function Spare(reserve)
	local chosen
	for _, item in ipairs(reserve) do
		if not item.age then return item end
		if not chosen or item.age > chosen.age then chosen = item end
	end
	return chosen
end

-- Une ride part du point (x, y) de l'eau, en fractions de la taille de l'effet depuis son pied ; elle
-- atteint `scale`, dure `life` secondes, attend `delay` avant de naître
local function Splash(fx, x, y, scale, gain, life, delay)
	local splash = Spare(fx.splashes)
	splash.age, splash.x, splash.y = -(delay or 0) / life, x, y
	Tint(splash.texture, 1, 1, 1, 0)
	splash.scale, splash.gain, splash.life = scale, gain, life
end

-- Des gouttes sautent du point (x, y), en couronne ; `drift` les emporte de côté
local function Spray(fx, x, y, count, drift, power)
	for n = 1, count do
		local drop = Spare(fx.spray)
		drop.age, drop.x, drop.y = 0, x, y
		drop.vx = drift + (n % 2 == 0 and 1 or -1) * (0.10 + 0.34 * random())
		drop.vy, drop.size = power * (0.50 + 0.50 * random()), 0.045 + 0.05 * random()
	end
	local flash = Spare(fx.flashes)
	flash.age, flash.x, flash.y, flash.gain = 0, x, y, power
end

-- Couche une image sur un parallélogramme de l'écran : son centre en (x, y), (ux, uy) le demi-axe qui va
-- de son milieu au milieu de son bord droit, (vx, vy) celui qui va au milieu de son bord haut. La couche
-- prend le rectangle qui contient le parallélogramme, et les huit nombres de SetTexCoord disent où chacun
-- de ses coins tombe dans l'image (haut gauche, bas gauche, haut droit, bas droit) : hors de l'image, dont
-- le bord est transparent, rien ne se dessine. C'est ainsi qu'une image tourne et s'aplatit à la fois,
-- comme ce qui est couché au sol ; SetRotation seul la ferait tourner debout, face à l'écran.
-- (Drawcraft 1.0.0 plaque ainsi ses textures sur Forever, et note que le client refuse des coordonnées
-- démesurées, « TexCoord out of range » : la couche redevient alors un rectangle qui tourne, aux côtés du
-- parallélogramme. Il lui manque son biais, pas son raccourci.)
local stood = {} -- les couches que le client a refusé de coucher
local function Lay(texture, frame, x, y, ux, uy, vx, vy)
	local det = ux * vy - uy * vx
	local long, wide = sqrt(ux * ux + uy * uy), sqrt(vx * vx + vy * vy)
	if abs(det) <= 0.02 * long * wide then
		Sized(texture, 0.01) -- vue par la tranche : un fil
		return
	end
	local w, h = abs(ux) + abs(vx), abs(uy) + abs(vy)
	local a1, a2, b1, b2 = w * vy / det / 2, h * vx / det / 2, h * ux / det / 2, w * uy / det / 2
	Place(texture, frame, x, y)
	if not stood[texture] and pcall(texture.SetTexCoord, texture, 0.5 - a1 - a2, 0.5 - b1 - b2, 0.5 - a1 + a2, 0.5 + b1 - b2,
		0.5 + a1 - a2, 0.5 - b1 + b2, 0.5 + a1 + a2, 0.5 + b1 + b2) then
		Sized(texture, 2 * w, 2 * h)
		return
	end
	if not stood[texture] then
		stood[texture] = true
		texture:SetTexCoord(0, 1, 0, 1)
	end
	Sized(texture, 2 * long, 2 * wide)
	texture:SetRotation(atan2(uy, ux))
end

-- Les trois composantes d'une couleur écrite "rrggbb" ; rien pour tout autre texte
local function HexColor(text)
	local r, g, b = tostring(text):match("^(%x%x)(%x%x)(%x%x)$")
	if r then return tonumber(r, 16) / 255, tonumber(g, 16) / 255, tonumber(b, 16) / 255 end
end
ns.HexColor = HexColor

-- Une place n'est habillée qu'à son changement d'espèce. Si une image manque
-- après une mise à jour, seule cette place prend l'apparence d'une carpe.
local function Dress(fish, kind)
	if fish.kind == kind then return end
	local worn = kind
	for attempt = 1, 2 do
		local found = true
		for slot, part in ipairs(worn) do
			found = ns.SetImage(fish.parts[slot], part[1]) and found
			if slot <= 5 then
				if part[6] then
					Tint(fish.shadow[slot], 0, 0, 0, 0)
				else
					found = ns.SetImage(fish.shadow[slot], part[1]) and found
				end
			end
		end
		if found or worn == FISH.koi then break end
		worn = FISH.koi
	end
	fish.kind, fish.worn = kind, worn
end

-- Le premier groupe de six est toujours disponible. Au-delà, n'ouvrir une
-- place qu'au besoin et la réutiliser. Layer l'enregistre aussi pour la découpe.
local ORDER = { 6, 7, 1, 2, 3, 4, 5 }

-- Au-dessus des reflets et des autres habitants, seulement le temps du saut.
local function JumpLayer(fish, airborne)
	local level = airborne and 6 or fish.level
	for _, slot in ipairs(ORDER) do
		local part = fish.parts[slot]
		if part.SetDrawLayer then
			part:SetDrawLayer("OVERLAY", slot >= 4 and slot <= 5 and level + 1 or level)
		end
	end
end

local function NewSwimmer(fx)
	local Layer, i = fx.layer, #fx.shoal + 1
	local lane = (i - 1) % #SHOAL + 1
	local fish = { halo = Layer("glow", "ARTWORK", 2), shadow = {}, parts = {}, axes = {},
		trail = Layer("wake", "ARTWORK", 4), seed = i * 2.4, shape = SHOAL[lane],
		angle = (i - 1) * 2.4 + 0.61, beat = i * 1.7, wait = 1.5 + 2.2 * lane, wake = lane * 0.6,
		kind = FISH.koi, worn = FISH.koi, dive = 0 }
	local level = 2 * lane - 9
	fish.level = level
	for _, slot in ipairs(ORDER) do
		local image = FISH.koi[slot][1]
		if slot <= 5 then fish.shadow[slot] = Layer(image, "ARTWORK", 3, "BLEND") end
		fish.parts[slot] = Layer(image, "OVERLAY", slot >= 4 and slot <= 5 and level + 1 or level, "BLEND")
	end
	fx.shoal[i] = fish
	return fish
end

local function Vacate(fish)
	if fish.leap then JumpLayer(fish, false) end
	fish.key, fish.dive = nil, 0
	fish.leap, fish.rise = nil, nil
	Tint(fish.trail, 1, 1, 1, 0)
	Tint(fish.halo, 1, 1, 1, 0)
	for _, texture in ipairs(fish.shadow) do Tint(texture, 0, 0, 0, 0) end
	for _, texture in ipairs(fish.parts) do Tint(texture, 1, 1, 1, 0) end
end

-- Modifier une ligne ne déplace pas les autres espèces, même au milieu d'un saut.
-- Le menu et les commandes remplacent la composition entière à chaque retouche.
local function Populate(fx, category)
	local mix, solo = ns.Look(category, "pondMix"), ns.Look(category, "pondFish")
	local count, scale = ns.Look(category, "pondCount"), ns.Look(category, "pondScale")
	if mix == fx.mix and solo == fx.solo and count == fx.count and scale == fx.scale then return end
	fx.mix, fx.solo, fx.count, fx.scale = mix, solo, count, scale
	local needed, sizes, total = {}, {}, 0
	for _, key in ipairs(ns.FISH_ORDER) do
		local n, percent = ns.PondEntry(category, key)
		needed[key], sizes[key] = n, percent / 100
		total = total + n
	end
	for _, fish in ipairs(fx.shoal) do
		local key = fish.key
		if key and needed[key] > 0 then
			fish.scale = sizes[key]
			needed[key] = needed[key] - 1
		elseif key then
			Vacate(fish)
		end
	end
	-- Le dernier départ enlève aussi les rides et les gouttes résiduelles.
	if total == 0 then
		for _, reserve in ipairs({ fx.splashes, fx.spray, fx.flashes }) do
			for _, particle in ipairs(reserve) do
				particle.age = nil
				Tint(particle.texture, 1, 1, 1, 0)
			end
		end
	end
	local slot = 1
	for _, key in ipairs(ns.FISH_ORDER) do
		for n = 1, needed[key] do
			while fx.shoal[slot] and fx.shoal[slot].key do slot = slot + 1 end
			local fish = fx.shoal[slot] or NewSwimmer(fx)
			Dress(fish, FISH[key])
			fish.key, fish.scale = key, sizes[key]
		end
	end
end

-- Le rayon varie le long de la ronde. Sa dérivée donne le cap tangent, y compris
-- au retour d'un saut. Les hauteurs ne sont projetées qu'une fois, à l'affichage.
local function Course(fish, angle)
	local phase = 2 * angle + fish.seed
	local radius = 1 + 0.083 * sin(phase) + 0.047 * cos(angle - fish.seed)
	local slope = 0.166 * cos(phase) - 0.047 * sin(angle - fish.seed)
	return radius * cos(angle), radius * sin(angle), angle - atan2(slope, radius)
end

local function Heading(axes, joint, angle, side)
	local u, v = cos(angle), sin(angle)
	axes[joint], axes[joint + 1] = u, v * GROUND
	axes[joint + 2], axes[joint + 3] = -v * side, u * GROUND * side
end

-- Les pectorales s'ouvrent quand le poisson ralentit, puis se rabattent le long
-- du corps. Leurs pivots suivent le cou, même quand le poisson bascule en l'air.
local function Fan(axes, beat, effort, fold)
	local spread = 2.03 + 0.29 * effort + 0.56 * fold
	for side = -1, 1, 2 do
		local angle = spread + 0.22 * sin(beat * 0.63 + side * 0.48) * (1 - fold)
		local u, v = cos(angle), side * sin(angle)
		local j = side == 1 and 13 or 17
		axes[j], axes[j + 1] = axes[1] * u + axes[3] * v, axes[2] * u + axes[4] * v
		axes[j + 2], axes[j + 3] = side * (axes[3] * u - axes[1] * v), side * (axes[4] * u - axes[2] * v)
	end
end

local function Swim(fish, kind, course, curve, effort, hurry)
	local axes, beat = fish.axes, fish.beat
	if kind == FISH.turtle then
		-- Poussée brève, retour lent. Les pattes arrière gouvernent, en diagonale
		-- avec les pattes avant. La tête anticipe le virage, la carapace roule à peine.
		local shell = course + 0.048 * sin(beat - 0.8)
		Heading(axes, 5, shell, 1)
		Heading(axes, 1, shell + 0.22 * curve + 0.13 * sin(beat * 0.51), 1)
		for side = -1, 1, 2 do
			local phase = beat + side * pi * 0.5
			local stroke = sin(phase + 0.33 * sin(phase))
			Heading(axes, side == 1 and 13 or 17, shell + side * (1.43 + 0.76 * stroke), side)
			Heading(axes, side == 1 and 21 or 25, shell + side * (2.43 - 0.41 * sin(phase - 0.64)), side)
		end
	else
		local sway, bend = kind.sway, curve * kind.flex
		local strength = 0.52 + 0.52 * effort + 0.13 * hurry
		Heading(axes, 1, course + 0.18 * bend - strength * sway[1] * sin(beat), 1)
		Heading(axes, 5, course - 0.36 * bend + strength * sway[2] * sin(beat - 1.0), 1)
		Heading(axes, 9, course - 0.85 * bend + strength * sway[3] * sin(beat - 2.19), 1)
		Fan(axes, beat, effort, 0)
	end
end

local function EasePond(value)
	value = min(1, max(0, value))
	return value * value * (3 - 2 * value)
end

-- Le saut suit une corde courte de la ronde, dans le sens de nage. Attendre une
-- portion de profil : vu de face le poisson montait sur place, puis se retournait.
local function JumpScore(fish)
	local dir = fish.shape[2]
	local start = fish.angle + dir * RISE_TIME * 0.60
	local arc = 1.20 + 0.16 * sin(fish.seed + fish.angle)
	local ax, _, a = Course(fish, start)
	local bx, _, b = Course(fish, start + dir * arc)
	local dx = bx - ax
	if -dir * sin(a) * dx < 0.25 or -dir * sin(b) * dx < 0.25 then return 0 end
	return abs(dx) * fish.shape[1], arc
end

-- Un seul élan à la fois, même dans un étang très peuplé. Le passage à portée
-- avance le prochain départ, sans forcer une mauvaise orientation.
local function ChooseJumper(fx, pace, locked, eager)
	fx.pause = max(0, fx.pause - pace)
	if locked >= 0.5 then fx.eager = nil return end
	if eager then fx.eager = true end
	local best, score, arc
	for _, fish in ipairs(fx.shoal) do
		-- Un saut déjà en vol va jusqu'au contact, même si on le décoche.
		if fish.leap or fish.rise then return end
		if fish.key and fx.styles[fish.key].leap then
			fish.wait = max(0, fish.wait - pace)
			if fx.pause == 0 and fish.dive == 0 and (fx.eager or fish.wait == 0) then
				local span, travel = JumpScore(fish)
				if span > 0 and (not best or span > score) then best, score, arc = fish, span, travel end
			end
		end
	end
	if best then
		best.rise, best.arc, fx.eager = RISE_TIME, arc, nil
	end
end

-- Vue de profil, la pente de la trajectoire donne le cap de la tête. Le tronc
-- suit un peu après et la queue en dernier. Les trois axes reviennent à ceux
-- de la nage à chaque bout du saut, sans retournement ni mise à l'échelle brusque.
local function LeapPose(fish, kind, s, reach, unit, dir)
	local ax, ay, a = Course(fish, fish.from)
	local bx, by, b = Course(fish, fish.to)
	local dx, dy = (bx - ax) * reach, (by - ay) * reach * GROUND
	local height = abs(dx) * fish.lift
	if s <= 1 then
		local curve = dir * min(unit / reach, 0.9)
		Swim(fish, kind, Lerp(a, b, s) + dir * pi / 2, curve, fish.effort, 1 - s)
	end
	local axes = fish.axes
	local sign = dx < 0 and -1 or 1
	local rise = height * 4 * s * (1 - s)
	local x, y = ax * reach + dx * s, ay * reach * GROUND + dy * s + rise
	if kind == FISH.turtle then
		-- La carapace reste rigide. Les quatre pattes se replient pendant
		-- le bond et reprennent leur amplitude au retour dans l'eau.
		local out = EasePond(s / 0.24) * (1 - EasePond((s - 0.91) / 0.30))
		local tilt = sign * atan2(dy + 4 * height * (1 - 2 * min(s, 1)), abs(dx)) * 0.38 * out
		local u, v = cos(tilt), sin(tilt)
		for j = 1, 28, 2 do
			if j < 9 or j >= 13 then
				local length = j >= 13 and 1 - 0.18 * out or 1
				local a, b = axes[j] * length, axes[j + 1] * length
				axes[j], axes[j + 1] = a * u - b * v, a * v + b * u
			end
		end
		return x, y, rise
	end
	for j = 1, 9, 4 do
		-- Le nez passe sous la surface avant la queue. Ne redresser le corps
		-- qu'une fois immergé, sinon le nez rebondit juste avant l'impact.
		local lag = (j - 1) * 0.012
		local t = min(1, s - lag)
		local out = EasePond((s - 0.5 * lag) / 0.24) * (1 - EasePond((s - 0.91 - lag) / 0.30))
		local slope = dy + 4 * height * (1 - 2 * t)
		local flight = atan2(slope, abs(dx))
		local ux, uy = axes[j], axes[j + 1]
		local flat = sqrt(ux * ux + uy * uy)
		local heading = atan2(uy, sign * ux)
		local angle = Lerp(heading, flight, out)
		local u, v = sign * cos(angle), sin(angle)
		local long = Lerp(flat, 1, out)
		-- L'eau recouvre le flanc dès le contact, même si le nez plonge encore.
		local roll = out * EasePond((1 - s) / 0.18)
		local cross = Lerp(GROUND / long, 0.80, roll)
		local skew = (ux * axes[j + 2] + uy * axes[j + 3]) / flat * (1 - out)
		axes[j], axes[j + 1] = u * long, v * long
		axes[j + 2], axes[j + 3] = u * skew - v * cross, v * skew + u * cross
	end
	Fan(axes, fish.beat, fish.effort, EasePond(s / 0.24) * (1 - EasePond((s - 0.92) / 0.31)))
	return x, y, rise
end

-- Pose une pièce et son ombre. Le décalage d'une épaule se mesure sur le tronc
-- de la tortue ou la tête du poisson, jamais sur la nageoire qui tourne.
local function Pose(fish, kind, slot, frame, x, y, grow, sx, sy, cast, dark)
	local part, axes = kind[slot], fish.axes
	local j = part[2] * 4 - 3
	local anchor = part[7] and kind ~= FISH.turtle and 1 or 5
	local side = part[7] or 0
	local dx = axes[anchor] * part[3] + axes[anchor + 2] * side
	local dy = axes[anchor + 1] * part[3] + axes[anchor + 3] * side
	local ux, uy = axes[j] * part[4], axes[j + 1] * part[4]
	local vx, vy = axes[j + 2] * part[5], axes[j + 3] * part[5]
	Lay(fish.parts[slot], frame, x + dx * grow, y + dy * grow, ux * grow, uy * grow, vx * grow, vy * grow)
	if slot <= 5 and not part[6] then
		Lay(fish.shadow[slot], frame, sx + dx * cast, sy + dy * cast, ux * cast, uy * cast, vx * cast, vy * cast)
		Tint(fish.shadow[slot], 0.025, 0.057, 0.085, dark)
	end
end


-- Les reflets de l'eau suivent l'objet. Les pigments ne dépendent que de
-- l'espèce et de ses réglages, puis se grisent si l'objet est indisponible.
local function PondTint(tint, hex, locked)
	if tint.hex ~= hex then
		tint.hex = hex
		tint.r, tint.g, tint.b = HexColor(hex)
	end
	local grey = 0.75 * locked
	return Lerp(tint.r, 0.62, grey), Lerp(tint.g, 0.62, grey), Lerp(tint.b, 0.62, grey)
end

-- Le viseur d'origine reste lisible sur l'eau claire grâce à deux liserés
-- sombres. Les autres styles jouent la même animation que leur effet principal.
local function Reticle(layers, c)
	for i, layer in ipairs(layers) do
		Sized(layer, c.size + (i == 1 and 3 or i == 2 and -3 or 0))
	end
	Tint(layers[1], 0.04, 0.025, 0.012, c.alpha * 0.72)
	Tint(layers[2], 0.045, 0.025, 0.012, c.alpha)
	Tint(layers[3], c.r, c.g, c.b, c.alpha)
	Tint(layers[4], c.r, c.g, c.b, c.alpha * (0.18 + 0.32 * c.breath))
end

-- Ne pas partager les états d'animation des effets de la cible. Les textures
-- appartiennent à l'étang (découpe, masquage) et resservent d'un style à l'autre.
local function BuildMarker(fx, key)
	local count, missing = 0, false
	local function Layer(file, layer, sub, blend)
		count = count + 1
		local texture = fx.marker[count]
		if not texture then
			texture = fx.layer("glow", "OVERLAY", 7)
			fx.marker[count] = texture
		end
		if not ns.SetImage(texture, file) then missing = true end
		if texture.SetDrawLayer then texture:SetDrawLayer("OVERLAY", layer == "BACKGROUND" and 6 or 7) end
		texture:SetBlendMode(blend or "ADD")
		texture:SetRotation(0)
		Place(texture, fx.markerOrigin, 0, 0)
		return texture
	end

	local state = {}
	if key == "brackets" then
		for i = 1, 4 do state[i] = Layer("brackets", "OVERLAY", 7, i == 4 and "ADD" or "BLEND") end
		fx.markerUpdate = Reticle
	else
		EFFECTS[key].Build(state, Layer)
		fx.markerUpdate = EFFECTS[key].Update
		if missing then return BuildMarker(fx, "brackets") end
	end
	fx.markerState = state
end

local function BobberMarker(fx, c)
	local enabled = c.category == "bobber" and ns.Look("bobber", "pondMarker")
	local key = enabled and ns.Look("bobber", "markerStyle")
	if key ~= fx.marked then
		for _, layer in ipairs(fx.marker) do Tint(layer, 1, 1, 1, 0) end
		fx.marked = key
		if key then BuildMarker(fx, key) end
	end
	if not enabled then return end

	-- Le cadre de la lueur est déjà décalé sous la plaque. Compenser ce
	-- décalage pour ancrer le marqueur à sa propre hauteur, même en aperçu.
	local m = fx.markerContext
	local y = ns.Look("bobber", "markerOffset") - ns.Look("bobber", "offsetY")
	Place(fx.markerOrigin, c.frame, 0, y)
	m.frame, m.size = fx.markerOrigin, ns.Look("bobber", "markerSize")
	m.elapsed, m.arrive, m.alpha = c.elapsed, c.arrive, c.alpha
	m.ready, m.locked, m.flash = c.ready, c.locked, c.flash
	m.phase, m.spin, m.breath, m.twinkle = c.phase, c.spin, c.breath, c.twinkle
	local hex = ns.Look("bobber", "markerColor")
	m.r, m.g, m.b = PondTint(fx.markerTint, hex, c.locked)
	m.hr, m.hg, m.hb = Lerp(m.r, 1, 0.13), Lerp(m.g, 1, 0.13), Lerp(m.b, 1, 0.13)
	m.wr, m.wg, m.wb = Lerp(m.r, 1, 0.45), Lerp(m.g, 1, 0.45), Lerp(m.b, 1, 0.45)
	fx.markerUpdate(fx.markerState, m)
end

EFFECTS.pond = {
	wave = "ring", flat = GROUND, waveGain = 0.7, ping = false,
	tune = true, -- il a ses propres réglages (les pond… de Core.lua), que la fenêtre range dans un volet
	-- (son dessin : la carpe assemblée à plat au-dessus de l'eau, la queue à 0,52 du cou ; sept
	-- couches au plus, chacune prenant une sous-couche du bouton)
	icon = { { "water", 1.04, 0.44, 0, -0.27, 1 }, { "koitail", 0.672, 0.336, -0.223, 0.16, 1, FISH.koi.fins, "BLEND" },
		{ "koibody", 0.861, 0.43, 0.05, 0.16, 1, FISH.koi.robe, "BLEND" }, { "koibodyspots", 0.861, 0.43, 0.05, 0.16, 1, FISH.koi.spots, "BLEND" },
		{ "koihead", 0.861, 0.43, 0.05, 0.16, 1, FISH.koi.robe, "BLEND" }, { "koiheadspots", 0.861, 0.43, 0.05, 0.16, 1, FISH.koi.spots, "BLEND" },
		{ "glow", 0.13, 0.13, -0.34, -0.05, 1, true } },

	Build = function(fx, Layer)
		fx.shade = Layer("glow", "BACKGROUND", -1, "BLEND")
		fx.pool = Layer("glow", "BACKGROUND")
		fx.basin = Layer("basin", "BACKGROUND", -1, "BLEND")
		fx.water = { Layer("water", "BACKGROUND", 1), Layer("water", "BACKGROUND", 1) }
		fx.surface = Layer("surface", "OVERLAY", 5)
		fx.ripples = {}
		for i = 1, 2 do fx.ripples[i] = Layer("ripple", "ARTWORK") end
		fx.splashes = {}
		for i = 1, SPLASH_COUNT do fx.splashes[i] = { texture = Layer("ripple", "OVERLAY", 5) } end
		fx.flashes = {}
		for i = 1, 2 do fx.flashes[i] = { texture = Layer("glow", "ARTWORK", 1) } end
		fx.marker, fx.markerContext, fx.markerTint = {}, {}, {}
		fx.markerOrigin = Layer("glow", "OVERLAY", 7)
		Sized(fx.markerOrigin, 1)
		fx.styles = {}
		for key in pairs(FISH) do fx.styles[key] = { robe = {}, spots = {}, fins = {} } end
		fx.shoal, fx.layer = {}, Layer
		for i = 1, #SHOAL do NewSwimmer(fx) end
		fx.spray = {}
		for i = 1, SPRAY_COUNT do fx.spray[i] = { texture = Layer("glow", "OVERLAY", 5) } end
		fx.glints = {}
		for i = 1, GLINT_COUNT do fx.glints[i] = { texture = Layer("flare", "OVERLAY", 5), age = 0, life = 0 } end
		fx.clock, fx.flash, fx.arrive, fx.pause = 0, 0, 1, 0
	end,

	Update = function(fx, c)
		local size, alpha, ready, locked, flash = c.size, c.alpha, c.ready, c.locked, c.flash
		local foot = FOOT * size
		local pace = c.elapsed * (1 - 0.6 * locked) -- sur un objet indisponible, l'étang s'endort
		fx.clock = fx.clock + pace
		local clock = fx.clock
		fx.waveSize, fx.waveY = size * 1.10, foot

		-- Un creux bleu-vert sous la lumière de l'objet. La surface passe devant
		-- les nageurs, les deux réseaux de caustiques glissent sur le fond.
		fx.transparent = ns.Look(c.category, "pondTransparent")
		local waterAlpha = fx.transparent and 0 or alpha
		if fx.transparent then
			Tint(fx.shade, 0, 0, 0, 0)
		else
			GroundShade(fx.shade, c, size * 3.0, foot)
		end
		local shore = size * 1.90 * (0.6 + 0.4 * c.arrive)
		local drift = sin(clock * 0.43) * size * 0.042
		Sized(fx.basin, shore, shore * GROUND)
		Place(fx.basin, c.frame, 0, foot)
		Tint(fx.basin, 0.05 + 0.11 * c.r, 0.21 + 0.16 * c.g, 0.29 + 0.18 * c.b, waterAlpha * 0.95)
		local pool = size * (2.18 + 0.08 * c.breath)
		Sized(fx.pool, pool, pool * GROUND * 1.3)
		Place(fx.pool, c.frame, 0, foot)
		Tint(fx.pool, c.r, c.g, c.b, waterAlpha * (Lerp(0.20, 0.35, ready) + 0.24 * flash))
		Sized(fx.water[1], shore, shore * GROUND)
		Place(fx.water[1], c.frame, drift, foot)
		Tint(fx.water[1], c.r, c.g, c.b, waterAlpha * Lerp(0.30, 0.43, ready) * (0.74 + 0.26 * c.breath))
		local inner = shore * (0.87 + 0.05 * sin(clock * 0.61))
		Sized(fx.water[2], inner, inner * GROUND)
		Place(fx.water[2], c.frame, -drift * 1.2, foot + cos(clock * 0.57) * size * 0.017)
		Tint(fx.water[2], c.hr, c.hg, c.hb, waterAlpha * Lerp(0.16, 0.26, ready) * (1 - 0.4 * c.breath) * (1 - 0.5 * locked))
		local width = shore * (1 + 0.012 * sin(clock * 1.4))
		Sized(fx.surface, width, width * GROUND)
		Place(fx.surface, c.frame, 0, foot + 0.003 * size * sin(clock * 1.7))
		Tint(fx.surface, c.hr, c.hg, c.hb, waterAlpha * (0.39 + 0.12 * ready + 0.09 * c.breath) * (1 - 0.45 * locked))

		-- elle respire : deux rides lentes partent du centre, l'une après l'autre
		for i, ring in ipairs(fx.ripples) do
			local spread = (clock / 6 + i / 2) % 1
			local width = size * Lerp(0.25, 1.70, 1 - (1 - spread) ^ 2) * (0.6 + 0.4 * c.arrive)
			Sized(ring, width, width * GROUND)
			Place(ring, c.frame, 0, foot)
			Tint(ring, c.hr, c.hg, c.hb, waterAlpha * Lerp(0.22, 0.38, ready) * min(spread * 5, 1) * (1 - spread) ^ 1.4)
		end

		BobberMarker(fx, c)
		Populate(fx, c.category)
		for key, style in pairs(fx.styles) do
			local robe, spots, leap, custom = ns.PondStyle(c.category, key)
			local kind = FISH[key]
			style.leap = leap
			style.natural = robe == ""
			style.invert = not custom and robe ~= "" and spots ~= ""
			style.r1, style.g1, style.b1 = PondTint(style.robe, robe ~= "" and robe or kind.robe, locked)
			style.r2, style.g2, style.b2 = PondTint(style.spots, spots ~= "" and spots or kind.spots, locked)
			style.rf, style.gf, style.bf = PondTint(style.fins, kind.fins, locked)
		end

		local burst, fresh = flash > fx.flash, c.arrive < fx.arrive
		fx.flash, fx.arrive = flash, c.arrive
		if fresh then fx.pause = max(fx.pause, 0.38) end
		ChooseJumper(fx, pace, locked, burst or fresh)

		for i, fish in ipairs(fx.shoal) do
			if fish.key then
				local shape, kind, scale = fish.shape, fish.worn, fish.scale
				local style = fx.styles[fish.key]
				-- Les plus grands gardent assez de course pour prendre leur élan.
				local radius = shape[1] * max(0.65, 1 - max(0, scale - 1) * 0.26)
				local reach, dir = radius * size, shape[2]
				local unit = size * 0.26 * shape[4] * scale * kind.size
				local axes = fish.axes
				local x, y, out, surface, height = 0, 0, 0, 0, 0
				if not fish.leap then
					local hurry = 0
					if not style.leap or locked >= 0.5 then fish.rise = nil end
					if fish.rise then
						fish.rise = max(0, fish.rise - c.elapsed)
						hurry = EasePond(1 - fish.rise / RISE_TIME)
					end
					fish.dive = max(fish.dive - c.elapsed / DIVE_TIME, 0)
					local cycle = clock * (1.21 + 0.083 * i) * kind.pace + fish.seed
					local effort = kind == FISH.turtle and (0.5 + 0.5 * sin(2 * fish.beat - 0.65))
						or (0.5 + 0.5 * sin(cycle + 0.48 * sin(cycle * 0.63)))
					local speed = shape[3] * kind.pace * Lerp(1, 1.30, ready) * (1 + kind.burst * (2 * effort - 1))
					speed = Lerp(speed, 1.18, hurry)
					fish.angle = fish.angle + dir * speed * pace
					fish.beat = fish.beat + pace * (4.6 + 9 * min(speed, 0.78)) * kind.beat * (0.68 + 0.54 * effort)
					surface = hurry
					local angle = fish.angle
					local cx, cy, course = Course(fish, angle)
					x, y = cx * reach, cy * reach * GROUND
					Swim(fish, kind, course + dir * pi / 2, dir * min(unit / reach, 0.9), effort, hurry)
					if fish.dive > 0 then
						local since = (1 - fish.dive) * DIVE_TIME / fish.duration
						if since < 0.32 then LeapPose(fish, kind, 1 + since, reach, unit, dir) end
					end
					if fish.rise == 0 then
						JumpLayer(fish, true)
						fish.rise, fish.leap = nil, 0
						fish.from, fish.to, fish.effort = angle, angle + dir * fish.arc, effort
						local travel = (Course(fish, fish.to) - cx) * radius
						fish.lift = (0.39 + 0.06 * random()) * kind.leaps
						fish.duration = 0.47 + 0.52 * sqrt(abs(travel) * fish.lift)
						Splash(fx, x / size, y / size, 0.43, 0.76, 1.35)
						Spray(fx, x / size, y / size, 3, 0.40 * travel, 0.55)
					elseif fish.dive < 0.25 then
						fish.wake = fish.wake - pace
						if fish.wake <= 0 then
							fish.wake = 1.5 + 1.2 * random()
							Splash(fx, (x - axes[5] * unit * 0.64) / size, (y - axes[6] * unit * 0.64) / size, 0.34, 0.38, 1.85)
						end
					end
				else
					fish.leap = min(1, fish.leap + c.elapsed / fish.duration)
					local s = fish.leap
					out, surface = EasePond(min(s, 1 - s) / 0.26), 1
					fish.beat = fish.beat + c.elapsed * 6
					x, y, height = LeapPose(fish, kind, s, reach, unit, dir)
					if s == 1 then
						JumpLayer(fish, false)
						local px, py = x / size, y / size
						Splash(fx, px, py, 0.64, 0.94, 1.7)
						Splash(fx, px, py, 0.40, 0.7, 1.35, 0.16)
						Spray(fx, px, py, 6, (px - Course(fish, fish.from) * radius) * 0.32, 0.72)
						fish.leap, fish.angle, fish.dive = nil, fish.to, 1
						fish.wait, fx.pause = 6 + 4 * random(), 2.4 + 1.6 * random()
					end
				end

				-- L'ombre reste sur l'eau. Le poisson s'immerge progressivement à
				-- l'arrivée, puis remonte : aucune disparition au contact de l'eau.
				y = foot + y
				local grow = unit
				local sx, sy, cast = x + unit * 0.066, y - height - unit * 0.097, unit * (1 - 0.18 * out)
				local immersion = fish.leap and 0.48 * EasePond((fish.leap - 0.84) / 0.16)
					or (0.48 + 0.65 * EasePond((1 - fish.dive) * 9)) * fish.dive ^ 1.5
				local dark = alpha * (0.36 - 0.20 * out) * (1 - 0.78 * immersion) * (1 - 0.3 * locked)
				local driftDepth = 0.055 * sin(clock * 1.38 + fish.seed)
				local depth = Lerp(Lerp(0.80, 0.90, ready) + driftDepth, 0.98, surface) * (1 - 0.82 * immersion)
				local shown = alpha * Lerp(depth, 1, out) * (1 - 0.3 * locked)
				-- L'ancienne palette commune alterne les robes. Une couleur
				-- choisie pour l'espèce reste sur la même pièce à chaque place.
				local r1, g1, b1 = style.r1, style.g1, style.b1
				local r2, g2, b2 = style.r2, style.g2, style.b2
				if style.invert and not shape[5] then
					r1, g1, b1, r2, g2, b2 = r2, g2, b2, r1, g1, b1
				end
				for slot = 1, #kind do
					Pose(fish, kind, slot, c.frame, x, y, grow, sx, sy, cast, dark)
					if kind[slot][6] then
						Tint(fish.parts[slot], r2, g2, b2, shown)
					elseif style.natural and (kind[slot][7] or slot == 1) then
						Tint(fish.parts[slot], style.rf, style.gf, style.bf, shown)
					else
						Tint(fish.parts[slot], r1, g1, b1, shown)
					end
				end
				-- Sillage ouvert dans l'axe du tronc. Il s'efface au décollage et
				-- ne revient que lorsque le nageur remonte après sa plongée.
				local wake = alpha * (0.46 + 1.4 * driftDepth + 0.27 * surface) * (1 - fish.dive) * (1 - out) * (1 - locked)
				if wake > 0 then
					-- Le sillage des grands nageurs reste à l'échelle du bassin.
					local trail = min(unit, size * 0.37)
					Lay(fish.trail, c.frame, x - trail * axes[5] * 0.54, y - trail * axes[6] * 0.54,
						trail * axes[5] * 1.38, trail * axes[6] * 1.38, trail * axes[7] * 0.82, trail * axes[8] * 0.82)
				end
				Tint(fish.trail, c.hr, c.hg, c.hb, wake)
				Sized(fish.halo, unit * 2.6, unit * 2.6 * Lerp(GROUND * 1.3, 1, out))
				Place(fish.halo, c.frame, x, y)
				Tint(fish.halo, c.r, c.g, c.b, alpha * (0.16 * out + 0.16 * surface * (1 - out)))
			end
		end

		-- rides : chacune s'élargit en ralentissant et s'éteint
		for _, splash in ipairs(fx.splashes) do
			if splash.age then
				splash.age = splash.age + c.elapsed / splash.life
				local spread = splash.age
				if spread >= 1 then
					splash.age = nil
					Tint(splash.texture, 1, 1, 1, 0)
				elseif spread > 0 then
					local width = size * splash.scale * Lerp(0.12, 1, 1 - (1 - spread) ^ 2)
					Sized(splash.texture, width, width * GROUND)
					Place(splash.texture, c.frame, splash.x * size, foot + splash.y * size)
					Tint(splash.texture, c.hr, c.hg, c.hb, alpha * splash.gain * min(spread * 8, 1) * (1 - spread) ^ 1.5)
				end
			end
		end

		-- l'eau s'éclaire un instant là où la carpe la traverse
		for _, spot in ipairs(fx.flashes) do
			if spot.age then
				spot.age = spot.age + c.elapsed / 0.45
				if spot.age >= 1 then
					spot.age = nil
					Tint(spot.texture, 1, 1, 1, 0)
				else
					local width = size * Lerp(0.30, 0.75, spot.age)
					Sized(spot.texture, width, width * GROUND * 1.3)
					Place(spot.texture, c.frame, spot.x * size, foot + spot.y * size)
					Tint(spot.texture, c.wr, c.wg, c.wb, alpha * 0.7 * spot.gain * (1 - spot.age) ^ 2)
				end
			end
		end

		-- gouttes : elles montent, retombent et s'éteignent en touchant l'eau
		for _, drop in ipairs(fx.spray) do
			if drop.age then
				drop.age = drop.age + c.elapsed
				local t = drop.age
				local rise = drop.vy * t - SPRAY_FALL * t * t
				if rise < 0 then
					drop.age = nil
					Tint(drop.texture, 1, 1, 1, 0)
				else
					Place(drop.texture, c.frame, (drop.x + drop.vx * t) * size, foot + (drop.y + rise) * size)
					local stretch = 1 + 0.93 * abs(drop.vy - 2 * SPRAY_FALL * t)
					Sized(drop.texture, size * drop.size, size * drop.size * stretch)
					drop.texture:SetRotation(atan2(-drop.vx, drop.vy - 2 * SPRAY_FALL * t))
					Tint(drop.texture, c.wr, c.wg, c.wb, alpha * 0.9 * min(rise * 30, 1) * (1 - locked))
				end
			end
		end

		-- reflets : un éclat s'allume quelque part sur l'eau, s'éteint lentement, puis renaît ailleurs
		for _, glint in ipairs(fx.glints) do
			glint.age = glint.age + pace
			if glint.age >= glint.life then
				local angle, far = random() * TWO_PI, sqrt(random()) * 0.62
				glint.x, glint.y = cos(angle) * far, sin(angle) * far * GROUND
				glint.life, glint.age = 1.8 + 1.6 * random(), -1.2 * random()
			end
			local shine = glint.age > 0 and sin(pi * glint.age / glint.life) or 0
			Place(glint.texture, c.frame, glint.x * size, foot + glint.y * size)
			Sized(glint.texture, size * 0.22 * (0.5 + 0.5 * shine))
			Tint(glint.texture, c.wr, c.wg, c.wb, waterAlpha * shine * Lerp(0.40, 0.65, ready) * (1 - locked))
		end
	end,
}

EFFECTS.rift.icon = { { "swirl", 1.1, 1.1, 0, 0, 1 }, { "ring", 0.5, 0.5, 0, 0, 1, true }, { "flare", 0.3, 0.3, -0.3, 0.26, 0.9, true },
	{ "flare", 0.22, 0.22, 0.3, -0.22, 0.8, true } }
EFFECTS.storm.icon = { { "glow", 1, 0.5, 0, -0.34, 0.8 }, { "bolt", 0.44, 0.8, -0.06, -0.08, 1, true }, { "glow", 0.8, 0.5, -0.14, 0.3, 0.5 },
	{ "glow", 0.8, 0.5, 0.16, 0.32, 0.45 } }
EFFECTS.geyser.icon = { { "glow", 1, 0.5, 0, -0.32, 0.9 }, { "beam", 0.5, 0.7, 0, -0.1, 1 }, { "glow", 0.2, 0.2, -0.26, 0.2, 1, true },
	{ "glow", 0.18, 0.18, 0.28, 0.12, 1, true }, { "flare", 0.34, 0.34, 0.06, 0.3, 1, true }, { "glow", 0.14, 0.14, -0.36, -0.08, 0.8, true } }
EFFECTS.spirit.icon = { { "glow", 0.9, 0.9, 0, 0, 0.35 }, { "arcs", 0.95, 0.95, 0, 0, 1 }, { "flare", 0.42, 0.42, -0.41, 0.03, 1, true },
	{ "flare", 0.36, 0.36, 0.41, -0.03, 1, true } }
end)
