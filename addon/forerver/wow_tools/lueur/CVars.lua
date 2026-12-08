WoWTools.lueur.RegisterSource(function(...)
-- Lueur : les CVars du jeu
-- La nameplate où s'accroche la lueur n'existe que si le soft targeting d'interaction est réglé
-- pour : Lueur écrit donc quelques CVars du jeu, garde les valeurs du joueur (db.savedCVars) et
-- les lui rend à /lueur off et à la déconnexion. Rien ne s'écrit en combat : ce qui est demandé
-- alors attend sa fin (S.pendingCVars).
--
-- D'autres addons écrivent les mêmes CVars, à la connexion (Plater les remet à sa façon) ou en cours
-- de jeu (des addons d'étincelles, de pêche, de caméra) : c'était, de novembre à décembre 2026, la
-- plainte la plus répandue (« Lueur s'arrête au hasard », « il faut le relancer à chaque connexion »).
-- Lueur note qui écrit chacune (WriterOf), la remet quand on la lui change (GuardCVars), et renonce
-- en le disant quand un autre addon la lui reprend sans cesse, plutôt que de se battre avec lui.

local ADDON_NAME, ns = ...
local L = ns.L
local S = ns.state
local SafeCall = ns.SafeCall
local max = math.max

local db
ns.OnSettings(function(account) db = account end)


-- Pêche : le flotteur tombe souvent au-delà des 15 m où s'arrête le réglage de portée. Jusqu'à la 2.2.0,
-- Lueur demandait au jeu de chercher jusqu'à 60 m tant que la ligne était à l'eau ; ce n'a jamais été vu
-- servir, et les addons de pêche (FishFry, Forever Fishing) demandent eux-mêmes 40 et 30 m le temps d'un
-- lancer : Lueur s'en tient à la portée du réglage depuis le 2026-12-06. La nameplate des objets reste
-- montrée jusqu'à PLATE_RANGE, pour un flotteur que le jeu désigne plus loin.
local PLATE_RANGE = 60 -- mètres

-- CVars que Lueur modifie (valeurs d'origine sauvegardées puis restaurées par /lueur off). Chacune
-- a été retirée une à une en jeu le 2026-11-30 (Forever 1.60.1, sur une herbe) : sans elle, plus de
-- lueur, ou plus au-delà de la portée de cueillette (SoftTargetInteractOnlyInRange), ou plus au-delà
-- de 10 m quand le joueur la règle à 10 (nameplateGameObjectMaxDistance).
local MANAGED_CVARS = {
	"SoftTargetInteractRange", "SoftTargetInteractArc", "SoftTargetInteractOnlyInRange",
	"SoftTargetIconGameObject", "nameplateGameObjectMaxDistance",
}
-- Celles que Lueur n'écrit plus : ce qu'elle en gardait est rendu une fois au joueur (ApplyCVars)
local RETIRED_CVARS = { "SoftTargetNameplateInteract", "SoftTargetIconInteract", "SoftTargetInteractRangeIsHard" }
-- CVars que Lueur lit sans y toucher : /lueur status les montre. La nameplate dépend peut-être de la
-- première ; les trois autres décident, d'après le client Classic 3.80.2 décompilé (ClassicAPI,
-- src/target/SoftUnit.cpp), si une cible normale efface la cible d'interaction ou la remplace.
-- The native Controls setting owns SoftTargetInteract.
local WATCHED_CVARS = { "SoftTargetInteract", "nameplateMaxDistance", "SoftTargetWithLocked", "SoftTargetMatchLocked", "SoftTargetFriend" }

-- Avec l'interface manette, Blizzard tient lui-même ces réglages par des valeurs temporaires
-- (C_CVar.SetTempCVar, Blizzard_Gamepad/Core.lua, build 1.60.1.71139) : interaction à la manette,
-- portée 20, angle 1, icône des objets. Lueur ne les y lit ni ne les y écrit, et ne garde pas comme
-- valeurs du joueur celles de la manette.
local GAMEPAD_HELD = { SoftTargetInteractRange = true, SoftTargetInteractArc = true,
	SoftTargetIconGameObject = true }

-- Une CVar qu'un autre addon remet plus de FIGHT_LIMIT fois en FIGHT_WINDOW secondes : Lueur cesse de
-- la lui reprendre, et le dit
local FIGHT_WINDOW, FIGHT_LIMIT = 60, 3

---------------------------------------------------------------------------
-- Lecture et écriture
---------------------------------------------------------------------------

local function GetCVarValue(name)
	local ok, value = pcall(C_CVar and C_CVar.GetCVar or GetCVar, name)
	if ok and not ns.IsSecret(value) then return value end
end

local writing = false -- Lueur écrit elle-même : ce n'est pas un autre addon

-- Ne touche qu'aux CVars que ce client connaît (la liste varie d'une version à l'autre)
local function SetCVarValue(name, value)
	if name == "SoftTargetInteract" or GetCVarValue(name) == nil then return end
	writing = true
	pcall(C_CVar and C_CVar.SetCVar or SetCVar, name, tostring(value))
	writing = false
end

-- Le jeu a-t-il fini de charger ses CVars ? Les valeurs du compte arrivent après le chargement des
-- addons : Sparklescope6000 a vu SoftTargetInteract éteinte au chargement, à 3 une seconde plus tard
-- (docs/design.md). Garder avant comme valeurs du joueur ce qui n'est qu'un défaut les lui ferait
-- perdre à la déconnexion. (C_CVar.AreCVarsLoaded, build 1.60.1.71139 ; absente : chargées.)
local function CVarsLoaded()
	if not (C_CVar and C_CVar.AreCVarsLoaded) then return true end
	return SafeCall(C_CVar.AreCVarsLoaded) ~= false
end

-- Le joueur est-il en interface manette ?
local function GamepadUI()
	if not (C_InputInterfaceStyle and C_InputInterfaceStyle.GetCurrentStyle and Enum and Enum.InputDeviceInterfaceType) then
		return false
	end
	local style = SafeCall(C_InputInterfaceStyle.GetCurrentStyle)
	return style ~= nil and style == Enum.InputDeviceInterfaceType.Gamepad
end

local function Held(name)
	return GAMEPAD_HELD[name] == true and GamepadUI()
end

---------------------------------------------------------------------------
-- Qui écrit
---------------------------------------------------------------------------

local MANAGED = {} -- nom en minuscules -> nom
for _, name in ipairs(MANAGED_CVARS) do MANAGED[name:lower()] = name end

local writers = {} -- CVar -> { by = addon qui l'a écrite en dernier ("?" : inconnu), at = GetTime(), value }

-- Le premier addon de la pile d'appels qui n'est pas Lueur, et s'il ne fait que relayer : les couches
-- de Blizzard qui ne font que transmettre une écriture (SetCVar, défini en Lua ; les curseurs et cases
-- du menu de Lueur) ne comptent que faute d'autre.
local function Caller()
	if not debugstack then return nil end
	local ok, stack = pcall(debugstack, 3)
	if not ok or type(stack) ~= "string" then return nil end
	-- (un addon qui passe par une fonction de Blizzard, ses réglages par exemple, est plus loin dans la
	-- pile que celle-ci : c'est lui qui compte)
	local blizzard, relay
	for addon in stack:gmatch("[Aa]dd[Oo]ns[/\\]([^/\\]+)[/\\]") do
		if addon ~= ADDON_NAME then
			if not addon:find("^Blizzard_") then return addon, false end
			if addon:find("^Blizzard_SharedXML") then relay = relay or addon else blizzard = blizzard or addon end
		end
	end
	if blizzard then return blizzard, false end
	return relay, relay ~= nil
end

-- Ce que le joueur choisit dans les options du jeu, ou à la console : l'interface de Blizzard, qui ne
-- fait pas que relayer, et pas une valeur temporaire (celles de la manette)
local function PlayerChoice(writer)
	return writer ~= nil and not writer.relay and not writer.temporary and writer.by:find("^Blizzard_") ~= nil
end

local function Noted(name, value, temporary)
	if type(name) ~= "string" then return end
	local managed = MANAGED[name:lower()]
	if not managed then return end
	local by, relay = Caller()
	-- pendant une écriture de Lueur, seul compte un autre addon qui écrit en même temps (depuis son
	-- CVAR_UPDATE, qui part aussitôt)
	if writing and (not by or relay or by:find("^Blizzard_")) then return end
	local writer = { by = by or "?", relay = relay, at = GetTime(), value = value ~= nil and tostring(value) or nil, temporary = temporary }
	writers[managed] = writer
	if not PlayerChoice(writer) or not (db and db.savedCVars) then return end
	if managed == "SoftTargetIconGameObject" and writer.value then
		-- L'icône des objets, que le joueur allume ou éteint dans les options du jeu (Accessibilité) :
		-- c'est désormais son choix, que Lueur respecte en masquant elle-même l'icône du jeu (Lueur.lua,
		-- PlayerHidesObjectIcons) ; elle la garde allumée pour avoir la nameplate des objets.
		db.savedCVars[managed] = writer.value
	end
end

-- Les écritures passent par ces quatre portes. (Plater, v664, accroche les mêmes, sauf la dernière.)
if hooksecurefunc then
	if C_CVar and C_CVar.SetCVar then hooksecurefunc(C_CVar, "SetCVar", function(name, value) Noted(name, value) end) end
	if C_CVar and C_CVar.SetTempCVar then hooksecurefunc(C_CVar, "SetTempCVar", function(name, value) Noted(name, value, true) end) end
	if SetCVar then hooksecurefunc("SetCVar", function(name, value) Noted(name, value) end) end
	if ConsoleExec then
		hooksecurefunc("ConsoleExec", function(line)
			if type(line) == "string" then
				local name, value = line:match("^%s*(%S+)%s*(%S*)")
				Noted(name, value)
			end
		end)
	end
end

-- Le jeu dit qu'une CVar a changé (CVAR_UPDATE) : sans écriture vue par les portes ci-dessus, c'est le
-- jeu lui-même, la console ou un addon chargé avant Lueur. Renvoie le nom de la CVar si Lueur la tient.
local function CVarChanged(name, value)
	if writing or type(name) ~= "string" then return nil end
	local managed = MANAGED[name:lower()]
	if not managed then return nil end
	local writer = writers[managed]
	if not writer or writer.at ~= GetTime() then
		writers[managed] = { by = "?", at = GetTime(), value = value ~= nil and tostring(value) or nil }
	end
	return managed
end

local function WriterOf(name)
	return writers[name]
end

---------------------------------------------------------------------------
-- Ce que Lueur veut
---------------------------------------------------------------------------

-- Lueur tient-elle les CVars du jeu en ce moment ? Ni désactivée, ni passée par la déconnexion, ni
-- pas encore passée par ApplyCVars.
local function Holding()
	return db.enabled and db.savedCVars ~= nil and not db.cvarsReturned
end

-- Portée à demander au jeu : celle du réglage
local function WantedRange()
	return db.range
end

-- Valeur que Lueur veut pour chaque CVar qu'elle écrit en ce moment
local accepted = {} -- CVar -> valeur que le client a gardée de la dernière écriture de Lueur (il peut la borner)

local function Wanted()
	local saved = db.savedCVars
	local wanted = {
		SoftTargetIconGameObject = 1,      -- sans elle, pas de nameplate sur les objets
		SoftTargetInteractRange = WantedRange(),
		SoftTargetInteractArc = db.arc,    -- angle de recherche autour du joueur
		SoftTargetInteractOnlyInRange = 0, -- détecter aussi hors de portée d'interaction
		-- la lueur s'accroche à la nameplate de l'objet : le jeu doit la montrer aussi loin qu'il le
		-- désigne, donc jusqu'au flotteur. Le joueur qui la montre plus loin encore garde sa valeur.
		nameplateGameObjectMaxDistance = max(tonumber(saved and saved.nameplateGameObjectMaxDistance) or 0, PLATE_RANGE),
	}
	if GamepadUI() then
		for name in pairs(GAMEPAD_HELD) do wanted[name] = nil end
	end
	return wanted
end

-- Le client porte-t-il les valeurs que Lueur applique ? C'est qu'elles ne lui ont pas été rendues.
local function CVarsLookApplied()
	local onlyInRange = GetCVarValue("SoftTargetInteractOnlyInRange")
	local range = tonumber(GetCVarValue("SoftTargetInteractRange"))
	return GetCVarValue("SoftTargetIconGameObject") == "1" and (onlyInRange == nil or onlyInRange == "0")
		and range ~= nil and range >= db.range
end

-- CVar -> addon -> moments où Lueur la lui a reprise ; CVar -> addon devant qui elle a renoncé
local fights, given = {}, {}

-- Cette CVar s'écarte-t-elle de ce que Lueur en veut ? Une valeur que le client a bornée à l'écriture
-- ne s'en écarte pas : c'est celle qu'il garde. Une portée plus grande non plus : un addon de pêche la
-- relève le temps d'un lancer, et la lueur n'y perd rien.
local function Differs(name, wanted)
	if wanted == nil then return false end
	local kept = accepted[name]
	if kept and kept.asked == wanted and kept.kept ~= nil then wanted = kept.kept end
	local value = tonumber(GetCVarValue(name))
	if value == nil then return false end
	if name == "SoftTargetInteractRange" then return value < wanted end
	return value ~= wanted
end

local function ApplyCVars()
	if InCombatLockdown() then S.pendingCVars = "apply" return end
	if not CVarsLoaded() then S.cvarsWaiting = true return end
	S.cvarsWaiting = nil
	if db.cvarsReturned then
		-- rendues au jeu à la dernière déconnexion : ce que le client porte maintenant, ce sont les
		-- valeurs du joueur, qu'il a pu changer depuis. On les relit, sauf si ce sont les nôtres.
		db.cvarsReturned = nil
		if not CVarsLookApplied() then db.savedCVars = nil end
	end
	db.savedCVars = db.savedCVars or {}
	-- celles que Lueur n'écrit plus : sa dernière valeur peut être restée (le jeu fermé sans
	-- déconnexion), le joueur retrouve la sienne
	for _, name in ipairs(RETIRED_CVARS) do
		local original = db.savedCVars[name]
		if original ~= nil and original ~= false then SetCVarValue(name, original) end
		db.savedCVars[name] = nil
	end
	for _, name in ipairs(MANAGED_CVARS) do
		if db.savedCVars[name] == nil and not Held(name) then
			db.savedCVars[name] = GetCVarValue(name) or false
		end
	end
	for name, value in pairs(Wanted()) do
		if not given[name] then
			SetCVarValue(name, value)
			accepted[name] = { asked = value, kept = tonumber(GetCVarValue(name)) }
		end
	end
	ns.Evaluate() -- (Lueur.lua, chargé après ce fichier)
end

-- Une CVar que Lueur tient et que quelque chose d'autre a changée depuis : la première trouvée, ou nil.
-- Plater (v664, Plater.lua : cvars_to_store, RestoreProfileCVars) note dans son profil la dernière
-- valeur écrite de SoftTargetInteract, SoftTargetIconGameObject et SoftTargetNameplateInteract, par
-- n'importe quel addon, et la remet à VARIABLES_LOADED + 0,2 s. La dernière qu'il voit est celle que
-- Lueur rend au joueur à la déconnexion (ReturnCVars) : à la connexion suivante, il défait ce que Lueur
-- vient d'appliquer. D'autres addons le font en cours de jeu (voir GuardCVars).
local function Drifted()
	if not Holding() then return nil end
	local all = Wanted()
	for _, name in ipairs(MANAGED_CVARS) do
		if not given[name] and Differs(name, all[name]) then return name end
	end
	return nil
end

-- Remet ce qui s'écarte de ce que Lueur veut, et rien d'autre : une portée qu'un addon de pêche a relevée
-- reste la sienne même quand une autre CVar est remise (relecture du 2026-12-06)
local function Reapply()
	local all = Wanted()
	for _, name in ipairs(MANAGED_CVARS) do
		if not given[name] and Differs(name, all[name]) then
			SetCVarValue(name, all[name])
			accepted[name] = { asked = all[name], kept = tonumber(GetCVarValue(name)) }
		end
	end
	ns.Evaluate()
end

-- Remet une CVar que quelque chose d'autre a changée. Renvoie ce qui s'est passé, pour que Lueur.lua le
-- dise : "back" (remise), "given" (un autre addon la reprend sans cesse : Lueur cesse, une fois pour
-- toutes jusqu'à /lueur on), "options" (le joueur a éteint la touche d'interaction dans les options du
-- jeu : Lueur ne la lui rallume pas), ou nil ; puis le nom de la CVar.
local function GuardCVars()
	if S.cvarsWaiting and CVarsLoaded() and db.enabled and not InCombatLockdown() then ApplyCVars() end
	if not Holding() or InCombatLockdown() or not CVarsLoaded() then return nil end
	local name = Drifted()
	if not name then return nil end
	-- les reprises se comptent par addon : celui que Lueur nomme en renonçant est celui qui revient sans
	-- cesse, pas le dernier venu (remarque de l'auteur de FishFry, 2026-12-06)
	local writer = writers[name]
	local by = writer and writer.by or "?"
	local now = GetTime()
	fights[name] = fights[name] or {}
	local list = fights[name][by] or {}
	fights[name][by] = list
	while list[1] and now - list[1] > FIGHT_WINDOW do table.remove(list, 1) end
	if #list >= FIGHT_LIMIT then
		given[name] = by
		return "given", name
	end
	list[#list + 1] = now
	Reapply()
	return "back", name
end

-- Le joueur rallume Lueur : elle reprend toutes ses CVars, même celles qu'elle avait cédées
local function ForgetFights()
	for name in pairs(fights) do fights[name] = nil end
	for name in pairs(given) do given[name] = nil end
end

local function GivenTo(name)
	return given[name]
end

---------------------------------------------------------------------------
-- Rendre
---------------------------------------------------------------------------

-- Rend au joueur ses valeurs, mais seulement celles que Lueur tient encore : une CVar qu'un autre addon
-- ou le joueur a changée depuis, ou que Lueur lui a cédée, garde ce changement plus récent (comme le
-- font FishFry et Forever Fishing).
-- (comparée à ce que Lueur y a écrit en dernier, et non à ce qu'elle en voudrait maintenant : un réglage
-- changé en combat n'a pas encore été écrit. Une valeur que la manette tient est rendue comme avant.)
local function StillOurs(name, fallback)
	if Held(name) then return true end
	local last = accepted[name]
	local target = last and (last.kept or last.asked) or fallback
	local value = tonumber(GetCVarValue(name))
	if target == nil or value == nil then return true end
	if name == "SoftTargetInteractRange" then return value >= target end
	return value == target
end

local function GiveBack()
	local all = Wanted()
	for name, value in pairs(db.savedCVars) do
		if value ~= false and not given[name] and StillOurs(name, all[name]) then SetCVarValue(name, value) end
	end
end

local function RestoreCVars()
	if InCombatLockdown() then S.pendingCVars = "restore" return end
	if not db.savedCVars then return end
	GiveBack()
	db.savedCVars = nil
end

-- À la déconnexion, le jeu retrouve ses valeurs d'origine : désactiver ou désinstaller Lueur
-- depuis la liste des addons ne laisse rien derrière lui. Elles restent en mémoire pour le
-- cas où le client ne les enregistrerait pas (fermeture brutale).
local function ReturnCVars()
	if not db.enabled or not db.savedCVars or InCombatLockdown() then return end
	GiveBack()
	db.cvarsReturned = true
end

-- Les versions 0.1.x pouvaient mémoriser comme valeurs d'origine celles que Lueur venait
-- lui-même d'appliquer : /lueur off ne rendait alors rien. Quand la sauvegarde porte cette
-- signature, on lui substitue les valeurs par défaut du client.
local function RepairSavedCVars()
	local saved = db.savedCVars
	if not saved or not (C_CVar and C_CVar.GetCVarDefault) then return end
	if saved.SoftTargetNameplateInteract ~= "1" or saved.SoftTargetInteractArc ~= "2"
		or (saved.SoftTargetInteractRange ~= "20" and saved.SoftTargetInteractRange ~= tostring(db.range)) then
		return
	end
	for _, name in ipairs({ "SoftTargetNameplateInteract", "SoftTargetInteractArc", "SoftTargetInteractRange" }) do
		local default = SafeCall(C_CVar.GetCVarDefault, name)
		if default ~= nil then saved[name] = default end
	end
end

-- Ce dont les fichiers suivants se servent
ns.MANAGED_CVARS, ns.WATCHED_CVARS = MANAGED_CVARS, WATCHED_CVARS
ns.GetCVarValue, ns.WantedRange, ns.CVarsDrifted, ns.GamepadUI = GetCVarValue, WantedRange, Drifted, GamepadUI
ns.ApplyCVars, ns.RestoreCVars, ns.ReturnCVars, ns.RepairSavedCVars = ApplyCVars, RestoreCVars, ReturnCVars, RepairSavedCVars
ns.GuardCVars, ns.CVarChanged, ns.CVarWriter, ns.CVarGivenTo, ns.ForgetFights = GuardCVars, CVarChanged, WriterOf, GivenTo, ForgetFights
end)
