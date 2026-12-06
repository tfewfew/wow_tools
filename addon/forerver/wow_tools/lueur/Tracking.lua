WoWTools.lueur.RegisterSource(function(...)
-- Lueur : alternance des deux pistages de récolte
-- Un personnage qui a les deux métiers de récolte ne voit sur la minimap que les points d'un pistage
-- à la fois (Découverte d'herbes, Découverte de gisements). Avec le réglage nodeSwitch, Lueur allume
-- l'autre chaque fois que le joueur a parcouru assez de chemin depuis la dernière bascule.
--
-- Changer de pistage lance un sort, qui déclenche le temps de recharge global : demandé par des joueurs
-- (2026-11-22, 2026-11-26, 2026-12-03), l'alternance ne compte que le chemin que le joueur fait lui-même,
-- ni en vol avec un maître de vol, ni debout sur un bateau, et attend hors des villes et des auberges
-- (réglage nodeSwitchRest), devant une cible hostile, pendant le temps de recharge global et juste
-- après un sort du joueur. (NodeSight 3.2.3, Switch.lua, fait de même : IsPlayerMoving, UnitOnTaxi.)
--
-- Ce fichier a son propre cadre et ses propres événements. Il lit les réglages par ns.GetOption
-- et n'est connu du cœur de l'addon que par des crochets gardés : ns.UpdateTracking, ns.CanSwitch.
-- (Jusqu'à la 1.7.0 ce code vivait dans NodeScan.lua, avec les icônes de la minimap, retirées le
-- 2026-11-16 : le jeu avait fermé toutes les façons de lire ses points.)

local _, ns = ...
local SafeCall, IsSecret = ns.SafeCall, ns.IsSecret

local SWITCH_RETRY = 1.5  -- secondes au bout desquelles une bascule que le jeu n'a pas faite est redemandée
local SWITCH_TRIES = 3    -- demandes d'une même bascule, la première comprise
local SWITCH_POLL = 0.5   -- entre deux regards sur l'alternance des pistages

-- Sorts de pistage, d'après Blizzard_Minimap\Mainline\Minimap.lua (build 1.60.1.70245)
local FINDERS = { [2383] = "herb", [8387] = "herb", [2580] = "ore", [8388] = "ore" }

-- Le jeu joue un clic d'interface quand un pistage change (uchatscrollbutton.ogg, 567407, d'après
-- NodeSight 1.8.1). Ce son sert à la plupart des boutons : il n'est coupé que le temps de la bascule,
-- SWITCH_MUTE secondes. (Demandé le 2026-11-09 : « retire le son du changement de découverte lors de
-- l'alternance ».)
local SWITCH_SOUND, SWITCH_MUTE = 567407, 0.6

local CAST_PAUSE = 1.5    -- secondes sans bascule après un sort du joueur
local GCD_SPELL = 61304   -- le sort qui porte le temps de recharge global

-- dernière place vue (map, x, y) et chemin fait depuis la dernière bascule (walked, mètres) ; la
-- bascule demandée au jeu tant qu'il ne l'a pas faite : le métier voulu (want), quand (at), combien de
-- fois (tries) ; jusqu'à quand le clic est coupé (muted) ; le dernier sort du joueur (castAt)
local turn = { elapsed = 0, walked = 0 }
local looting = false

-- L'alternance ne demande que la liste des pistages du jeu
function ns.CanSwitch()
	return C_Minimap ~= nil and C_Minimap.SetTracking ~= nil and C_Minimap.GetNumTrackingTypes ~= nil
		and C_Minimap.GetTrackingInfo ~= nil
end


-- Les métiers dont le pistage est actif, et la place de chaque pistage de récolte dans la liste
-- du jeu ; nil si le jeu ne le dit pas
local function Finders()
	local count = SafeCall(C_Minimap.GetNumTrackingTypes)
	if type(count) ~= "number" then return nil end
	local on, listed = {}, {}
	for index = 1, count do
		local info = SafeCall(C_Minimap.GetTrackingInfo, index)
		if type(info) == "table" then
			local spell, active = info.spellID, info.active
			if IsSecret(spell) or IsSecret(active) then return nil end
			local kind = spell and FINDERS[spell]
			if kind then
				listed[kind] = index
				if active then on[kind] = true end
			end
		end
	end
	return on, listed
end

local function Casting(read)
	if not read then return false end
	local ok, name = pcall(read, "player")
	return ok and (IsSecret(name) or name ~= nil)
end

-- Le temps de recharge global court-il ? false quand le jeu ne le dit pas (valeur secrète)
local function OnCooldown()
	if not (C_Spell and C_Spell.GetSpellCooldown) then return false end
	local info = SafeCall(C_Spell.GetSpellCooldown, GCD_SPELL)
	if type(info) ~= "table" then return false end
	local start, duration = info.startTime, info.duration
	if IsSecret(start) or IsSecret(duration) or type(start) ~= "number" or type(duration) ~= "number" then return false end
	return duration > 0 and start + duration > GetTime()
end

-- Le joueur a-t-il une cible hostile en vie ? Un combat s'annonce.
local function Facing()
	if SafeCall(UnitExists, "target") ~= true or SafeCall(UnitIsDead, "target") == true then return false end
	return SafeCall(UnitCanAttack, "player", "target") == true
end

-- Changer de pistage lance un sort : pas pendant que le joueur récolte, incante ou fouille, ni dans
-- ce qui précède un combat ou en est le cœur, ni en ville si le joueur le demande
local function Busy()
	-- (ni en combat : les pistages n'y changent pas)
	if looting or InCombatLockdown() or Casting(UnitCastingInfo) or Casting(UnitChannelInfo) then return true end
	if turn.castAt and GetTime() - turn.castAt < CAST_PAUSE then return true end
	if ns.GetOption("nodeSwitchRest") and SafeCall(IsResting) == true then return true end
	return Facing() or OnCooldown()
end

-- Compte le chemin fait depuis le dernier regard : seulement celui que le joueur fait lui-même. En vol
-- avec un maître de vol, le jeu le déplace ; sur un bateau, le joueur qui ne bouge pas ne marche pas.
-- Une autre carte, ou aucune (instance) : le compte reprend de là où il en était.
local function Walk()
	local map, x, y, wide, tall = ns.MapPosition()
	if not map then turn.map = nil return end
	local carried = SafeCall(UnitOnTaxi, "player") == true or (IsPlayerMoving ~= nil and SafeCall(IsPlayerMoving) == false)
	if map == turn.map and not carried then
		local east, north = (x - turn.x) * wide, (y - turn.y) * tall
		turn.walked = turn.walked + math.sqrt(east * east + north * north)
	end
	turn.map, turn.x, turn.y = map, x, y
end

local function Unmute()
	if turn.muted and UnmuteSoundFile then pcall(UnmuteSoundFile, SWITCH_SOUND) end
	turn.muted = nil
end

-- Demande au jeu d'allumer le pistage de ce métier (`index`, dans la liste du jeu). Le jeu lance
-- un sort : le pistage ne change qu'un instant plus tard (Blizzard_Minimap le dit de son propre
-- menu), et pas du tout si le sort n'était pas prêt. Renvoie true si la demande est partie.
local function Ask(kind, index)
	turn.want, turn.at, turn.tries = kind, GetTime(), (turn.tries or 0) + 1
	if MuteSoundFile and pcall(MuteSoundFile, SWITCH_SOUND) then turn.muted = GetTime() + SWITCH_MUTE end
	return (pcall(C_Minimap.SetTracking, index, true))
end

-- Allume l'autre pistage quand le joueur a fait assez de chemin depuis la dernière bascule.
-- Renvoie true s'il l'a demandé.
local function Switch(kind, index)
	if Busy() or turn.walked < ns.GetOption("nodeSwitchYards") then return false end
	turn.walked, turn.tries = 0, 0
	return Ask(kind, index)
end

local function Wanted()
	return ns.db.enabled and ns.GetOption("nodeSwitch") and ns.CanSwitch()
end

-- Renvoie true si une bascule vient d'être demandée
local function Tick()
	Walk()
	local on, listed = Finders()
	if not on then return false end
	local alternating = listed.herb and listed.ore
	if turn.want then
		if on[turn.want] or not alternating then
			turn.want = nil -- la bascule a eu lieu, ou n'a plus lieu d'être
		elseif GetTime() - turn.at >= SWITCH_RETRY then
			-- Le jeu n'a pas fait la bascule demandée : le sort n'était pas prêt. Elle est redemandée,
			-- quelques fois ; après quoi ce sera pour la prochaine.
			if turn.tries >= SWITCH_TRIES then
				turn.want = nil
			elseif not Busy() then
				return Ask(turn.want, listed[turn.want])
			end
		end
		if turn.want then return false end
	end
	if not alternating or (on.herb == true) == (on.ore == true) then return false end
	local other = on.herb and "ore" or "herb"
	return Switch(other, listed[other])
end

local frame = CreateFrame("Frame")

local function OnUpdate(_, elapsed)
	if turn.muted and GetTime() >= turn.muted then Unmute() end
	turn.elapsed = turn.elapsed + elapsed
	if turn.elapsed < SWITCH_POLL then return end
	turn.elapsed = 0
	Tick()
end

-- Appelée par Settings.lua quand un réglage de l'alternance change, et quand Lueur s'allume ou
-- s'éteint : lance ou arrête la surveillance des pistages
function ns.UpdateTracking()
	if not ns.db then return end
	turn.map, turn.want, turn.elapsed, turn.walked = nil, nil, 0, 0
	local switching = Wanted()
	if not switching then Unmute() end
	frame:SetScript("OnUpdate", switching and OnUpdate or nil)
end

local handlers = {}

function handlers.PLAYER_LOGIN()
	ns.UpdateTracking()
end

function handlers.PLAYER_LOGOUT()
	Unmute() -- (un son coupé le reste jusqu'à ce qu'on le rende, même d'une session à l'autre)
end

function handlers.LOOT_OPENED()
	looting = true
end

function handlers.LOOT_CLOSED()
	looting = false
end

function handlers.UNIT_SPELLCAST_SUCCEEDED(unit)
	if unit == "player" then turn.castAt = GetTime() end
end

frame:SetScript("OnEvent", function(_, event, ...)
	if ns.db then handlers[event](...) end
end)
for event in pairs(handlers) do
	if event == "UNIT_SPELLCAST_SUCCEEDED" and frame.RegisterUnitEvent then
		pcall(frame.RegisterUnitEvent, frame, event, "player") -- (les sorts des autres n'importent pas)
	else
		pcall(frame.RegisterEvent, frame, event)
	end
end
end)
