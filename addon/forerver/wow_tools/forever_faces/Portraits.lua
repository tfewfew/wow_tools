local ns = WoWTools.foreverFaces

-- The game draws a portrait by handing a texture and a unit to
-- SetPortraitTexture. That call is hooked: each portrait texture gets one
-- PlayerModel of its own, laid over the texture, and the flat picture is made
-- invisible while the model shows.
--
-- On Forever every portrait that matters is round: the unit frames, the party
-- frames and the portrait of a quest, gossip, merchant or trainer window are
-- all masked to a circle and framed by ring art (the trade window's other
-- player has a square texture, but the game's picture in it is round too,
-- so it gets the same circle). Models can't be masked: a
-- model is a square and would show a straight edge across the circle. So the
-- model gets a dark disc behind it and a soft dark fade over its edges
-- (textures, which can be masked to the circle). On a unit frame it is also
-- slid under the ring art (see Levels); in a window it stays small enough for
-- its corners to stay inside the circle.
--
-- The flat picture comes back whenever the model can't be shown: the unit is
-- gone or out of sight, the model has not loaded, the game put a plain
-- picture on the texture (book icon, class icon), or the part is switched off.
-- State is kept in local tables keyed by texture, nothing is written onto
-- Blizzard frames.

local MIN_SIZE = 30     -- smaller portraits stay flat
local SIZE_MIN, SIZE_MAX, SIZE_DEFAULT = 0.70, 0.85, 80 -- size of the face in a round portrait
-- A model is a square that can't be cut round: at this size (of the circle's
-- width) its corners reach just under the ring art around the circle, not past
-- it, and the dark edge between the model and the ring stays thin. A bigger
-- face is shown by bringing the camera closer, not by a bigger square. On a
-- window's portrait, which has no ring over it, the square stays at SIZE_MIN.
-- The model square on a unit frame, whatever the face size. Its corners must
-- end under the ring: on the target frame the ring's outer edge lies at about
-- 0.57 of the portrait's width from the centre (measured on a screenshot), a
-- corner of this square at 0.57. At 0.85 the corner came out past the ring
-- wherever the model filled it (a wing, a crest of a big head).
local SQUARE = 0.80
-- Where the dark edge over the model starts on a unit frame. It is not tied to
-- the square: a dark edge starting at the smaller square's sides is a thick
-- inner frame (0.77 with the edge on it was too thick for the player). Between
-- the square's side and this edge lies under a pixel of the model's cut, in
-- the soft part of the fade.
local EDGE = 0.85
local FADE_EDGE = 0.70  -- media/fade.tga is fully opaque from this share of its radius out
local CIRCLE = "Interface\\CharacterFrame\\TempPortraitAlphaMask"
local FADE = "Interface\\AddOns\\wow_tools\\forever_faces\\media\\fade"
local DARK = { 0.04, 0.04, 0.06, 1 }
local TINT_SHARE = 0.40 -- how much of the unit's colour the background takes (the rest stays DARK)
local LOAD_CHECK = 0.25 -- seconds; a cached model may never fire OnModelLoaded
local RETRIES = 3        -- load checks, and retries of a failed load out of combat
local RETRY_DELAY = 1    -- seconds between those retries
local RECHECK = 0.5      -- seconds between looks at the portraits that stayed flat
local RETRY_FLAT = 5     -- seconds between tries for one of them
local REPAIRS = 3        -- reloads of a model that shows nothing, for one unit

local entries = {} -- [texture] = { unit, guid, alpha, round, framed, model, back, cover, fade, shade, tint, ring, desat, r, g, b, dirty, loaded, checking, loadTime, shown, hiding, tinted, blocked, w, h }
local Swapped -- defined with the events below
local Reload -- loads a portrait's unit again, defined after Refresh
local pending = {} -- [texture] = true, waiting for combat to end
local hooked = {}
-- Session-only counts for the last combat with a target change. Do not
-- retain identities, or query protected UI state after combat to infer them.
local nativeTarget, sampledTarget, combatCounts, lastCombatCounts
local function FinishTargetSample()
	local e = sampledTarget
	if not e then return end
	sampledTarget = nil
	local result = e.sampleShown and "shown" or e.identityBlocked and "restricted"
		or not e.model and "unprepared" or e.modelError and "failed"
		or e.loadedAt and not e.dirty and "loading" or "skipped"
	combatCounts[result] = (combatCounts[result] or 0) + 1
	e.sampleShown = nil
end

local function DB() return ns.DB() end

local function Secret(v)
	return issecretvalue and issecretvalue(v)
end

local function ReadFlag(fn, unit)
	if not fn then return false end
	local v = fn(unit)
	if Secret(v) then return end
	return v and true or false
end

local function Is(fn, unit)
	return ReadFlag(fn, unit) == true
end

local function Unavailable(frame)
	return Secret(frame) or not frame or ReadFlag(frame.IsForbidden, frame) ~= false
end

-- States the model is shown grey for, like the game's own picture (dead,
-- ghost, tapped, offline); a dead mob's picture the game leaves untinted.
local function Tinted(unit)
	return Is(UnitIsDeadOrGhost, unit) or Is(UnitIsTapDenied, unit)
		or (Is(UnitIsPlayer, unit) and UnitIsConnected and not Is(UnitIsConnected, unit))
end

local function Category(unit)
	unit = unit:lower()
	if unit == "npc" or unit == "questnpc" then return "npc" end
	-- by the token's number: a player's name (the ready check passes one) can start with "party" or "raid" too
	if unit:find("^party%d") or unit:find("^partypet%d") or unit:find("^raid%d") or unit:find("^raidpet%d") then return "party" end
	return "units"
end

-- the saved portrait size, kept inside the range that looks right
function ns.Size()
	local size = tonumber(DB().size) or SIZE_DEFAULT
	return math.min(SIZE_MAX * 100, math.max(SIZE_MIN * 100, size))
end

local sizeRetryAt = setmetatable({}, { __mode = "k" })
local layoutSizes = {}
local function PortraitSize(texture, e)
	if e and not e.sizeDirty then return e.lastWidth, e.lastHeight end
	local retryAt = sizeRetryAt[texture]
	if retryAt and GetTime() < retryAt then
		if e then return e.lastWidth, e.lastHeight end
		return
	end
	local w, h = texture:GetSize()
	if Secret(w) or Secret(h) or type(w) ~= "number" or type(h) ~= "number" or w <= 0 or h <= 0 then
		sizeRetryAt[texture] = GetTime() + RETRY_FLAT
		if e then return e.lastWidth, e.lastHeight end
		return
	end
	sizeRetryAt[texture] = nil
	if e then
		if e.sizeLayout and (w ~= e.lastWidth or h ~= e.lastHeight) then
			-- This layout has a size override. Measure new members individually.
			layoutSizes[e.sizeLayout] = false
			e.sizeLayout = nil
		end
		e.lastWidth, e.lastHeight, e.sizeDirty = w, h, nil
	end
	return w, h
end

local function UsablePortraitSize(texture, e)
	local w, h = PortraitSize(texture, e)
	if not w then return end
	if w < MIN_SIZE or h < MIN_SIZE then return false end
	return w, h
end

-- Windows that draw a 3D scene of their own (the transmogrifier's preview of
-- your character and the like). A unit frame's model lying under such a
-- window shows through its scene as a black shape of the model's head,
-- although the window is drawn above it. So while one of these windows lies
-- over a unit frame's portrait the model is put away; the flat picture takes
-- its place, out of sight under the window.
local SCENES = { "TransmogFrame", "DressUpFrame", "SideDressUpFrame", "CharacterFrame", "InspectFrame",
	"CollectionsJournal", "WardrobeFrame" }

-- left, bottom, right, top on the screen; nothing when the game keeps them back
local function Box(region)
	local left, bottom, width, height
	if region.GetScaledRect then
		left, bottom, width, height = region:GetScaledRect()
	elseif region.GetRect and region.GetEffectiveScale then
		left, bottom, width, height = region:GetRect()
		local scale = region:GetEffectiveScale()
		if Secret(left) or Secret(bottom) or Secret(width) or Secret(height) or Secret(scale) then return end
		if not (left and bottom and width and height and scale) then return end
		left, bottom, width, height = left * scale, bottom * scale, width * scale, height * scale
	end
	if Secret(left) or Secret(bottom) or Secret(width) or Secret(height) then return end
	if not (left and bottom and width and height) then return end
	return left, bottom, left + width, bottom + height
end

local function Covered(texture)
	local l, b, r, t
	for _, name in ipairs(SCENES) do
		local window = _G[name]
		if window and not Unavailable(window) and Is(window.IsVisible, window) then
			if not l then
				l, b, r, t = Box(texture)
				if not l then return false end
			end
			local wl, wb, wr, wt = Box(window)
			if wl and l < wr and r > wl and b < wt and t > wb then return true end
		end
	end
	return false
end

-- False means the model should be hidden. Nil leaves its current state alone.
local function Wanted(texture, e)
	local db = DB()
	if not db or not db.enabled or not e.unit then return false end
	if not db[Category(e.unit)] then return false end
	local shown = ReadFlag(texture.IsShown, texture)
	if shown ~= nil then
		e.textureShown = shown
	elseif e.nativeUnit then
		-- The texture belongs to the frame, not to the previous unit. Its
		-- last public show state is still valid after a target switch.
		shown = e.textureShown
	end
	if shown == false then return false end
	local w, h = UsablePortraitSize(texture, e)
	if w == false then return false end
	local exists = ReadFlag(UnitExists, e.unit)
	if exists == false then return false end
	local visible = ReadFlag(UnitIsVisible, e.unit)
	if visible == false then return false end
	-- Scenes already watches shown models for window movement and visibility.
	if e.framed and not e.shown and Covered(texture) then
		e.covered = true
		return false
	end
	-- For a fixed target slot, the public identity confirms a real unit.
	-- A restricted flag must not veto binding it. Explicit negatives above
	-- still win, and SetUnit always has its own identity check.
	if not (shown and exists and visible) and not (e.keepShown and e.guid) then return end
	return w, h
end

-- The native target frame already controls visibility through its parent.
-- Its model and layers stay shown with zero alpha until a binding is ready.
local function SetLayerVisible(e, frame, visible)
	if e.keepShown then
		frame:SetAlpha(visible and 1 or 0)
	else
		frame:SetShown(visible)
	end
end

-- The game's tint on the picture (grey dead, blue ghost, red low health,
-- desaturated offline) goes onto the model: grey as the model's desaturation,
-- a colour multiplied over it.
local function ApplyTint(e)
	if not e.model then return end
	e.tinted = e.desat or (e.unit and Tinted(e.unit)) or false
	if e.model.SetDesaturation then e.model:SetDesaturation(e.tinted and 1 or 0) end
	local r, g, b = e.r or 1, e.g or 1, e.b or 1
	local lo, hi = math.min(r, g, b), math.max(r, g, b)
	local colored = lo < 0.99
	-- A multiplied (MOD) texture ignores its mask and would darken the whole
	-- square behind the ring; a plain overlay keeps to the circle. Grey is
	-- exact as black over the model, a colour is laid over it half-way.
	if colored then
		if hi - lo < 0.01 then
			e.tint:SetColorTexture(0, 0, 0, 1 - lo)
		else
			e.tint:SetColorTexture(r, g, b, 0.55)
		end
	end
	SetLayerVisible(e, e.shade, colored and e.shown)
end

-- The background's colour: dark, or (when the player asks for it) a dark shade
-- of the unit's colour: a player's class colour, an NPC's the colour the game
-- gives its name (red hostile, yellow neutral, green friendly). A secret
-- answer stays dark.
local function BackColor(unit)
	local r, g, b = DARK[1], DARK[2], DARK[3]
	if not (DB().classColor and unit) then return r, g, b end
	local cr, cg, cb
	if Is(UnitIsPlayer, unit) then
		local class = UnitClassBase and UnitClassBase(unit)
		-- a secret is checked before any test on it: testing one is an error
		if Secret(class) then class = nil end
		local color = class and (C_ClassColor and C_ClassColor.GetClassColor(class) or RAID_CLASS_COLORS[class])
		if color then cr, cg, cb = color.r, color.g, color.b end
	elseif UnitSelectionColor then
		cr, cg, cb = UnitSelectionColor(unit)
	end
	if Secret(cr) or Secret(cg) or Secret(cb) or not (cr and cg and cb) then return r, g, b end
	local s = TINT_SHARE
	return r + (cr - r) * s, g + (cg - g) * s, b + (cb - b) * s
end

-- The game keeps some units' identity from addons (SetUnit then fails); a
-- secret answer counts as hidden.
local function Hidden(unit)
	local fn = C_Secrets and C_Secrets.ShouldUnitIdentityBeSecret
	if not fn then return false end
	local v = fn(unit)
	if Secret(v) then return true end
	return v and true or false
end

-- A unit frame (player, target, focus, pet, party ...) is a secure unit button
-- that carries a "unit" attribute; its portrait sits one or two frames below
-- it. Windows that also draw a unit's portrait (character, talents, inspect,
-- NPC dialogues) have no such attribute.
local function OnUnitFrame(texture)
	local frame = texture:GetParent()
	for _ = 1, 3 do
		if Unavailable(frame) then return false end
		local unit = frame.GetAttribute and frame:GetAttribute("unit")
		if not Secret(unit) and unit then return true end
		frame = frame:GetParent()
	end
	return false
end

local function IsTargetOfTarget(unit)
	return unit == "targettarget" or unit == "focustarget"
end

local function IsFramePortrait(frame, texture)
	return frame and (frame.portrait == texture or frame.Portrait == texture)
end

local function IsNativeTargetChainPortrait(texture, unit)
	local frame
	if unit == "targettarget" then frame = TargetFrameToT end
	if unit == "focustarget" then frame = FocusFrameToT end
	return IsFramePortrait(frame, texture)
end

local function PortraitLayout(texture, unit, host)
	if IsNativeTargetChainPortrait(texture, unit) then return "targetChain" end
	if (unit == "target" and IsFramePortrait(TargetFrame, texture))
		or (unit == "focus" and IsFramePortrait(FocusFrame, texture)) then return "target" end
	if unit:match("^party[1-4]$") and PartyFrame and IsFramePortrait(host, texture) then
		local parent = host:GetParent()
		if not Secret(parent) and parent == PartyFrame then return "party" end
	end
	local boss = unit:match("^boss(%d+)$")
	if boss and IsFramePortrait(_G["Boss" .. boss .. "TargetFrame"], texture) then return "boss" end
end

-- nil means the client did not expose a readable status for this ID.
local function HasModelID(model, getter)
	if not getter then return end
	local id = getter(model)
	if Secret(id) or type(id) ~= "number" then return end
	return id > 0
end

local function ModelLoadSignal(e)
	local getFile = e.model.GetModelFileID
	local getDisplay = e.checkDisplayID and e.model.GetDisplayInfo
	local file = HasModelID(e.model, getFile)
	if file then return "GetModelFileID" end
	local display = HasModelID(e.model, getDisplay)
	if display then return "GetDisplayInfo" end
	local empty = (getFile or getDisplay) and (not getFile or file == false) and (not getDisplay or display == false)
	return nil, empty
end

local function LostTargetModel(e)
	if ReadFlag(e.model.IsShown, e.model) == false then return true end
	local signal, empty = ModelLoadSignal(e)
	if signal then e.hadModelID = true end
	return e.hadModelID and empty
end

-- When the target-chain unit is the player, bind the stable player token.
-- Compare public GUIDs so a hidden or unmatched unit keeps its own token.
local function PublicGUID(unit)
	local guid = UnitGUID(unit)
	if not Secret(guid) and type(guid) == "string" then return guid end
end

local function PortraitModelUnit(e)
	if e.guid then
		if PublicGUID("player") == e.guid and not Hidden("player") then
			return "player"
		end
	end
	return e.unit
end

local function SetPortraitCamera(e)
	e.model:SetPortraitZoom(1)
	e.model:SetCamDistanceScale(e.camScale or 1)
	e.model:SetPosition(0, 0, 0)
end

local function ModelLoaded(e, signal)
	e.loadSignal = signal
	if IsTargetOfTarget(e.unit) then
		-- An assembled unit can report that it loaded without exposing a file ID.
		e.hadModelID = e.hadModelID or ModelLoadSignal(e) ~= nil
		if e.model.SetModelAlpha then e.model:SetModelAlpha(1) end
		SetPortraitCamera(e)
	end
	e.loaded = true
	ns.style.Animate(e)
end

-- For the load check and the look at shown models below: the model is cleared
-- before a new unit, so a file ID is the new unit's. A secret one can't be
-- tested and counts as loaded.
local function Loaded(model)
	if not model.GetModelFileID then return true end
	local id = model:GetModelFileID()
	if Secret(id) then return true end
	return id ~= nil and id ~= 0
end

-- the background and the soft edge over the model in the unit's colour (see BackColor)
local function Paint(e)
	local r, g, b = BackColor(e.unit)
	e.disc:SetColorTexture(r, g, b, 1)
	e.fade:SetVertexColor(r, g, b, 1)
end

-- Showing --------------------------------------------------------------------------

local function Flat(texture)
	local e = entries[texture]
	if not e then return end
	-- already flat: the game redraws some portraits every frame
	if not e.shown and (e.keepShown or not (e.model and Is(e.model.IsShown, e.model))) then return end
	e.shown = false
	e.away = nil
	if e.model then
		e.model:SetAlpha(0)
		if not e.keepShown then e.model:Hide() end
		SetLayerVisible(e, e.back, false)
		SetLayerVisible(e, e.cover, false)
		SetLayerVisible(e, e.shade, false)
		if e.ring then e.ring:Hide() end
	end
	e.hiding = true
	texture:SetAlpha(e.alpha)
	e.hiding = false
end

local function Show3D(texture)
	local e = entries[texture]
	if e.showing then return end
	-- showing a model can fire its OnModelLoaded at once, which comes back here
	e.showing = true
	if not e.keepShown and not Is(e.model.IsShown, e.model) then e.model:Show() end
	e.showing = false
	e.model:SetAlpha(1)
	SetLayerVisible(e, e.back, DB().background)
	Paint(e)
	SetLayerVisible(e, e.cover, e.round and DB().background)
	-- the copied ring is for a window; a unit frame's own ring is already over the model
	if e.ring then e.ring:SetShown(not e.framed) end
	e.shown, e.covered = true, nil
	if e == sampledTarget then e.sampleShown = true end
	ApplyTint(e)
	e.hiding = true
	texture:SetAlpha(0)
	e.hiding = false
end

-- The portrait's own frame holds the ring art, and on a unit frame the level
-- badge and the bars sit in sibling frames. Our frames go under all of that,
-- so the ring and the badge are drawn over the model:
--   back (dark disc) < model < cover (soft fade) < the unit frame's parts.
-- A unit frame lives in its own strata (LOW); one strata down is under every
-- part of it whatever their levels are (the player frame sits at level 1-2,
-- with no room below). A window (character, talents, NPC dialogues) keeps our
-- frames on top of its portrait: one strata down would put them under the
-- window's own background.
local STRATA_BELOW = {
	LOW = "BACKGROUND", MEDIUM = "LOW", HIGH = "MEDIUM", DIALOG = "HIGH",
	FULLSCREEN = "DIALOG", FULLSCREEN_DIALOG = "FULLSCREEN", TOOLTIP = "FULLSCREEN_DIALOG",
}

local function Levels(texture, e)
	local host = texture:GetParent()
	local level = host:GetFrameLevel()
	local strata = host:GetFrameStrata()
	local below = not Secret(strata) and STRATA_BELOW[strata]
	if below and e.framed then
		e.back:SetFrameStrata(below)
		e.model:SetFrameStrata(below)
		e.cover:SetFrameStrata(below)
		e.shade:SetFrameStrata(below)
		e.back:SetFrameLevel(1)
		e.model:SetFrameLevel(2)
		e.cover:SetFrameLevel(3)
		e.shade:SetFrameLevel(4)
		return
	end
	if Secret(level) or type(level) ~= "number" then return end
	e.back:SetFrameLevel(level + 1)
	e.model:SetFrameLevel(level + 2)
	e.cover:SetFrameLevel(level + 3)
	e.shade:SetFrameLevel(level + 4)
	if e.ring then e.ring:SetFrameLevel(level + 5) end
end

local function Layout(texture, e, w, h)
	local model = e.model
	model:ClearAllPoints()
	if e.round then
		local d = math.min(w, h)
		local fill = ns.Size() / 100
		-- on top of a window's ring the model's corners must stay inside the circle
		if not e.framed then fill = SIZE_MIN end
		-- the square stays inside the circle; the camera comes closer for a bigger face
		local square = e.framed and SQUARE or SIZE_MIN
		e.camScale = square / fill
		model:SetPoint("CENTER", texture, "CENTER")
		model:SetSize(d * square, d * square)
		model:SetCamDistanceScale(e.camScale)
		-- The fade picture is opaque from FADE_EDGE of its radius out. It stays the
		-- size of the portrait (a bigger picture runs past the game's mask, whose
		-- edge pixels then smear outward as dark streaks) and is zoomed with
		-- texture coordinates so its opaque edge lands on the model's edge in a
		-- window, on EDGE on a unit frame.
		local half = 0.5 * FADE_EDGE / (e.framed and EDGE or square)
		e.fade:SetTexCoord(0.5 - half, 0.5 + half, 0.5 - half, 0.5 + half)
	else
		model:SetAllPoints(texture)
	end
	Levels(texture, e)
end

local function Build(texture, e)
	local host = texture:GetParent()

	local back = CreateFrame("Frame", nil, host)
	back:SetAllPoints(texture)
	local disc = back:CreateTexture(nil, "BACKGROUND")
	disc:SetAllPoints()
	disc:SetColorTexture(DARK[1], DARK[2], DARK[3], DARK[4])
	SetLayerVisible(e, back, false)

	local model = CreateFrame("PlayerModel", nil, host)
	model:SetAlpha(0)
	if not e.keepShown then model:Hide() end
	model:SetScript("OnModelLoaded", function()
		local entry = entries[texture]
		if not entry or not entry.unit or entry.dirty then return end
		ModelLoaded(entry, "OnModelLoaded")
		if Wanted(texture, entry) then Show3D(texture) end
	end)
	-- Hidden with its frame (a party frame put away, the interface hidden) the
	-- model stays loaded, so nothing comes back empty. Once it is on screen
	-- again its unit is loaded anew, the way a new target's is: a model kept
	-- through a hide is not known to go on moving.
	if model.SetKeepModelOnHide then model:SetKeepModelOnHide(true) end
	model:SetScript("OnHide", function()
		local entry = entries[texture]
		-- Flat hides it too, with shown already off
		if entry and entry.shown then entry.away = true end
	end)
	model:SetScript("OnShow", function()
		local entry = entries[texture]
		if not (entry and entry.away) then return end
		entry.away = nil
		-- not if the game loads a unit into it in the meantime (a new target)
		local loads = entry.loads
		C_Timer.After(0, function()
			local now = entries[texture]
			if now and now.loads == loads then Reload(texture) end
		end)
	end)

	-- above the model: fades its square edges into the dark disc
	local cover = CreateFrame("Frame", nil, host)
	cover:SetAllPoints(texture)
	local fade = cover:CreateTexture(nil, "OVERLAY")
	fade:SetAllPoints(texture)
	fade:SetTexture(FADE)
	fade:SetVertexColor(DARK[1], DARK[2], DARK[3], DARK[4])
	SetLayerVisible(e, cover, false)

	-- on top: the game's colour tint (grey tapped, red low health, blue ghost)
	-- laid over the model (see ApplyTint)
	local shade = CreateFrame("Frame", nil, host)
	shade:SetAllPoints(texture)
	local tint = shade:CreateTexture(nil, "OVERLAY")
	tint:SetAllPoints(texture)
	tint:SetColorTexture(0, 0, 0, 0)
	SetLayerVisible(e, shade, false)

	-- A window can keep its ring art in the portrait's own frame (the trade
	-- window's other player): our frames, children of that frame, would cover
	-- it. A copy of that ring goes on top of the model.
	local ring
	if not e.framed then
		local RANK = { BACKGROUND = 1, BORDER = 2, ARTWORK = 3, OVERLAY = 4, HIGHLIGHT = 5 }
		local layer, sub = texture:GetDrawLayer()
		local rank = (RANK[layer] or 0) * 100 + (sub or 0)
		for _, r in ipairs({ host:GetRegions() }) do
			if r ~= texture and r.IsObjectType and r:IsObjectType("Texture") and r.GetAtlas then
				local atlas = r:GetAtlas()
				local rl, rs = r:GetDrawLayer()
				if atlas and atlas:find("Portrait") and (RANK[rl] or 0) * 100 + (rs or 0) > rank then
					ring = ring or CreateFrame("Frame", nil, host)
					local copy = ring:CreateTexture(nil, "OVERLAY")
					copy:SetAtlas(atlas)
					for i = 1, r:GetNumPoints() do copy:SetPoint(r:GetPoint(i)) end
					copy:SetSize(r:GetSize())
				end
			end
		end
		if ring then ring:Hide() end
	end

	-- the same shape the game cuts the portrait with: its own mask, copied
	if e.round then
		local own = texture.GetMaskTexture and texture:GetMaskTexture(1)
		for _, region in ipairs({ disc, fade, tint }) do
			local mask = region:GetParent():CreateMaskTexture()
			local atlas = own and own.GetAtlas and own:GetAtlas()
			if atlas then
				mask:SetAtlas(atlas)
			else
				mask:SetTexture(CIRCLE, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
			end
			if own and own:GetNumPoints() > 0 then
				for i = 1, own:GetNumPoints() do mask:SetPoint(own:GetPoint(i)) end
				mask:SetSize(own:GetSize())
			else
				mask:SetAllPoints(texture)
			end
			region:AddMaskTexture(mask)
		end
	end

	e.model, e.back, e.cover, e.fade, e.shade, e.tint, e.ring, e.disc = model, back, cover, fade, shade, tint, ring, disc
end

local function PrepareModel(texture, e)
	local host = texture:GetParent()
	if Unavailable(host) or (InCombatLockdown() and ReadFlag(host.IsProtected, host) ~= false) then
		pending[texture] = true
		return false
	end
	pending[texture] = nil
	Build(texture, e)
	e.dirty = true
	return true
end

local function Refresh(texture, force)
	local e = entries[texture]
	if not e then return end
	local db = DB()
	-- Prepare the fixed unit frames before combat, even with no current unit.
	-- A switch then only needs to bind a model to the existing anchors.
	if e.nativeUnit and not e.model and db and db.enabled and db[Category(e.unit)] then
		local w, h = PortraitSize(texture, e)
		if not w then return end
		if not PrepareModel(texture, e) then return end
		e.styleConfig = ns.style.Config()
		e.w, e.h = w, h
		Layout(texture, e, w, h)
	end
	local w, h = Wanted(texture, e)
	if not w then
		if w == false then Flat(texture) end
		return
	end
	local config = ns.style.Config()
	local styleChanged = e.styleConfig ~= config
	if (styleChanged or e.styleDeferred) and e.model and InCombatLockdown() then
		e.styleDeferred = true
		pending[texture] = true
		return
	end
	e.styleDeferred = nil
	e.styleConfig = config
	local modelKey = ns.style.ModelKey(e.unit)
	if e.styleModelKey ~= modelKey then
		Flat(texture)
		e.styleModelKey = modelKey
		e.dirty, e.blocked, e.retries = true, nil, nil
	end

	if not e.model and not PrepareModel(texture, e) then
		Flat(texture)
		return
	end

	-- the target of target is redrawn every frame: nothing new, nothing to do
	local resized = w ~= e.w or h ~= e.h
	local deferLayout = (force or resized) and e.nativeUnit and InCombatLockdown()
	if deferLayout then pending[texture] = true end
	if e.shown and not e.dirty and (deferLayout or not (force or resized or styleChanged)) then return end

	local targetChain = IsTargetOfTarget(e.unit)
	-- Wait for a readable identity before trying a rebind.
	if e.dirty and not e.blocked then e.identityBlocked = Hidden(e.unit) end
	if e.dirty and (e.blocked or e.identityBlocked) then
		pending[texture] = true
		if not e.shown then Flat(texture) end
		-- out of combat a failed load may just have come too early: try again
		if e.blocked and not InCombatLockdown() and not e.retrying and (e.retries or 0) < RETRIES then
			e.retries = (e.retries or 0) + 1
			local function RetryBlocked()
				local entry = entries[texture]
				if not entry or entry.retrying ~= RetryBlocked then return end
				entry.retrying = nil
				if entry.blocked and not InCombatLockdown() then
					entry.blocked = nil
					pending[texture] = nil
					Refresh(texture)
				end
			end
			e.retrying = RetryBlocked
			C_Timer.After(RETRY_DELAY, RetryBlocked)
		end
		return
	end

	local loadingUnit = e.dirty and (targetChain or e.nativeUnit) and ns.style.Source(e.unit) == "unit"
	if loadingUnit and e.unitRetry then return end

	-- SetUnit can discard the previous model once a rebind actually starts.
	if targetChain and e.dirty then Flat(texture) end

	if not deferLayout then
		pending[texture] = nil
		if force or resized or styleChanged then
			e.w, e.h = w, h
			Layout(texture, e, w, h)
		end
	end
	local model = e.model
	-- Drop stale files before loading while the native picture is visible.
	-- Keep the load marked dirty through ClearModel and Show.
	local fresh = e.dirty and not e.shown
	if fresh then model:ClearModel() end
	if not e.keepShown and not Is(model.IsShown, model) then model:Show() end
	if e.dirty then
		e.dirty, e.loaded = false, false
		e.checking, e.loadSignal, e.hadModelID = nil, nil, nil
		-- A cached unit may have a DisplayID but no FileID or callback.
		-- Only count a DisplayID if ClearModel proved it wasn't left over.
		e.checkDisplayID = fresh and loadingUnit and HasModelID(model, model.GetDisplayInfo) == false
		e.modelUnit = targetChain and loadingUnit and PortraitModelUnit(e) or nil
		local ok, set = ns.style.Load(model, e.unit, e.modelUnit)
		if not ok or (not Secret(set) and set == false) then
			e.modelError = not ok and tostring(set) or "客户端拒绝加载该单位模型"
			e.dirty = true
			if loadingUnit and ok and (e.unitAttempts or 0) < RETRIES then
				-- A new token can exist before SetUnit is ready. Retry only a
				-- normal false return, never an API error or a hidden identity.
				Flat(texture)
				e.unitAttempts = (e.unitAttempts or 0) + 1
				local function RetryUnit()
					if e.unitRetry ~= RetryUnit then return end
					e.unitRetry = nil
					if e.dirty and e.unit then Refresh(texture) end
				end
				e.unitRetry = RetryUnit
				C_Timer.After(LOAD_CHECK * e.unitAttempts, RetryUnit)
				return
			end
			e.blocked = true
			model:ClearModel()
			pending[texture] = true
			Flat(texture)
			return
		end
		e.modelError, e.unitAttempts = nil, nil
		-- the game's update and our event may both ask for the same new unit
		if fresh then e.loadTime = GetTime() end
		e.loads, e.loadedAt = (e.loads or 0) + 1, GetTime()
		-- a load under way is given its time before Recheck tries again
		e.tried = e.loadedAt
		SetPortraitCamera(e)
		-- A cached unit may already be ready on return. Never accept an ID
		-- from the previous binding or rely only on SetUnit's return value.
		if fresh and loadingUnit and not e.loaded then
			local signal = ModelLoadSignal(e)
			if signal then ModelLoaded(e, signal) end
		end
	end

	if e.loaded or e.shown then Show3D(texture) end
	if not e.loaded and not e.checking and not e.shown then
		-- A cached model can skip OnModelLoaded.
		local tries = 0
		local function Check()
			local entry = entries[texture]
			if not entry or entry.checking ~= Check then return end
			tries = tries + 1
			if entry.unit and not entry.loaded and not entry.dirty then
				local signal = ModelLoadSignal(entry)
				if signal then ModelLoaded(entry, signal) end
			end
			if not entry.loaded and not entry.dirty and tries < RETRIES then
				C_Timer.After(LOAD_CHECK * tries * 2, Check)
				return
			end
			entry.checking = nil
			if entry.loaded and Wanted(texture, entry) then Show3D(texture) end
		end
		e.checking = Check
		C_Timer.After(LOAD_CHECK, Check)
	end
end

Reload = function(texture)
	local e = entries[texture]
	if not e or not e.unit then return end
	-- a hidden identity can't be loaded again: the model on screen stays
	if e.shown and Hidden(e.unit) then return end
	e.dirty = true
	if Is(texture.IsVisible, texture) then Refresh(texture) end
end

-- A window with a 3D scene came, went or moved (see SCENES): the models under
-- it are put away, the ones it no longer covers are loaded again.
local function Scenes()
	for texture, e in pairs(entries) do
		if e.framed and e.unit then
			if e.shown then
				if Covered(texture) then
					e.covered = true
					Flat(texture)
				end
			elseif e.covered and Is(texture.IsVisible, texture) and not Covered(texture) then
				e.covered = nil
				e.dirty = true
				Refresh(texture)
			end
		end
	end
end

-- Some of these windows are loaded on demand: each is hooked once it exists.
local sceneHooked = {}
local function HookScenes()
	for _, name in ipairs(SCENES) do
		local window = _G[name]
		if window and not sceneHooked[name] and window.HookScript and not Unavailable(window) then
			sceneHooked[name] = true
			-- now, and once more when the game has placed the window
			window:HookScript("OnShow", function()
				Scenes()
				C_Timer.After(0, Scenes)
			end)
			window:HookScript("OnHide", Scenes)
		end
	end
end

-- A target is loaded afresh with every new target, so nothing wrong lasts on
-- it. A party member's portrait lasts for hours: whatever left it flat (the
-- member out of sight when the group formed, a load that failed or never
-- reported) would stay, and the game redraws nothing when the member comes
-- back into sight. So a portrait that should show a model and doesn't is
-- tried again, on a unit frame and in a window.
local function Recheck()
	local now = GetTime()
	local combat = InCombatLockdown()
	for texture, e in pairs(entries) do
		local visible = ReadFlag(texture.IsVisible, texture)
		if visible == nil and e.nativeUnit then visible = e.textureShown end
		if visible and e.shown and e.sizeDirty and now >= (sizeRetryAt[texture] or 0) then Refresh(texture) end
		if e.shown and IsTargetOfTarget(e.unit) and visible and LostTargetModel(e) then
			Flat(texture)
			e.dirty, e.loaded, e.loadSignal = true, false, nil
		end
		-- under a model the flat picture stays hidden, whatever gave it its alpha back
		if e.shown then
			local alpha = texture:GetAlpha()
			if Secret(alpha) or alpha > 0 then
				e.hiding = true
				texture:SetAlpha(0)
				e.hiding = false
			end
			if visible and e.unit and e.model then
				-- a portrait the game colours every frame (the target of target) is
				-- tinted only when the colour changes; the unit's own state is looked at here
				if (e.desat or Tinted(e.unit)) ~= e.tinted then ApplyTint(e) end
				-- a model that counts as shown but holds nothing (an empty circle):
				-- its unit is loaded again, a few times for one unit at most
				if not IsTargetOfTarget(e.unit) and not e.checking
					and now - math.max(e.tried or 0, e.looked or 0) >= RETRY_FLAT then
					e.looked = now
					if Loaded(e.model) or (e.checkDisplayID and HasModelID(e.model, e.model.GetDisplayInfo)) then
						e.repairs = nil
					elseif (e.repairs or 0) < REPAIRS then
						e.repairs = (e.repairs or 0) + 1
						e.tried = now
						Reload(texture)
					end
				end
			end
		end
		-- a window's portrait too (a merchant whose model was slow to load)
		if e.unit and not e.shown and not e.checking and not e.retrying and not e.unitRetry
			and now - (e.tried or 0) >= RETRY_FLAT and visible and Wanted(texture, e) then
			-- A prepared frame can bind as soon as its identity becomes public.
			-- Allocation, style changes and hard failures still wait for combat end.
			if not (combat and (e.blocked or e.styleDeferred or (pending[texture] and not e.model)))
				and not Hidden(e.unit) then
				e.tried = now
				if not combat then e.blocked, e.retries = nil, nil end
				e.dirty = true
				Refresh(texture)
			end
		end
	end
	-- a window with a 3D scene dragged over a unit frame, or off it
	Scenes()
end

-- Hooks ---------------------------------------------------------------------------------

local function Hook(texture)
	if hooked[texture] then return end
	hooked[texture] = true

	-- A book or buyback icon replaces a window portrait. A native unit
	-- frame keeps its unit token when the game or EasyFrames redraws its icon.
	local function Picture()
		local e = entries[texture]
		if e and not e.nativeUnit then
			e.unit = nil
			Flat(texture)
		end
	end
	hooksecurefunc(texture, "SetTexture", Picture)
	hooksecurefunc(texture, "SetAtlas", Picture)

	-- the game sets the portrait's alpha now and then; the flat picture gets it
	-- back later, under a model the texture stays hidden
	hooksecurefunc(texture, "SetAlpha", function(_, alpha)
		local e = entries[texture]
		if not e or e.hiding then return end
		if not Secret(alpha) and type(alpha) == "number" then e.alpha = alpha end
		if e.shown then
			e.hiding = true
			texture:SetAlpha(0)
			e.hiding = false
		end
	end)

	-- the game tints the picture to show a state; the model is tinted the same
	local function Tint()
		local e = entries[texture]
		-- only unit frames tint their portrait to show a state
		if not e or not e.framed then return end
		local desat = false
		if texture.IsDesaturated then
			local d = texture:IsDesaturated()
			if not Secret(d) and d then desat = true end
		end
		local r, g, b = 1, 1, 1
		if texture.GetVertexColor then
			local vr, vg, vb = texture:GetVertexColor()
			if not (Secret(vr) or Secret(vg) or Secret(vb)) and vr and vg and vb then
				r, g, b = vr, vg, vb
			end
		end
		-- the target of target is coloured anew every frame: the same colour, nothing to do
		if desat == e.desat and r == e.r and g == e.g and b == e.b then return end
		e.desat, e.r, e.g, e.b = desat, r, g, b
		ApplyTint(e)
	end
	-- A colour can come with an alpha: the party frame resets its portrait with
	-- SetVertexColor(1, 1, 1, 1) at every change of the member's health, which
	-- shows the flat picture again, over the model (the target frame passes no
	-- alpha). It is taken as the picture's alpha, and the picture hidden again.
	hooksecurefunc(texture, "SetVertexColor", function(_, _, _, _, alpha)
		Tint()
		local e = entries[texture]
		if not e or e.hiding then return end
		-- a secret is checked before any test on it
		if not Secret(alpha) then
			if type(alpha) ~= "number" then return end
			e.alpha = alpha
		end
		if e.shown then
			e.hiding = true
			texture:SetAlpha(0)
			e.hiding = false
		end
	end)
	if texture.SetDesaturated then hooksecurefunc(texture, "SetDesaturated", Tint) end
	if texture.SetDesaturation then hooksecurefunc(texture, "SetDesaturation", Tint) end

	local function Sync(_, shown)
		if not Secret(shown) and type(shown) == "boolean" then entries[texture].textureShown = shown end
		Refresh(texture)
	end
	hooksecurefunc(texture, "Show", function(self) Sync(self, true) end)
	hooksecurefunc(texture, "Hide", function(self) Sync(self, false) end)
	hooksecurefunc(texture, "SetShown", Sync)

	-- Redrawing a portrait can happen every frame without changing its size.
	local function SizeChanged()
		local e = entries[texture]
		if e then e.sizeDirty = true end
	end
	if texture.HookScript and texture.HasScript and texture:HasScript("OnSizeChanged") then
		texture:HookScript("OnSizeChanged", SizeChanged)
	else
		local host = texture:GetParent()
		if host and host.HookScript then host:HookScript("OnSizeChanged", SizeChanged) end
		local function SizeSet(_, w, h)
			local e = entries[texture]
			if e and (Secret(w) or Secret(h) or (w ~= nil and w ~= e.lastWidth) or (h ~= nil and h ~= e.lastHeight)) then
				e.sizeDirty = true
			end
		end
		if type(texture.SetSize) == "function" then hooksecurefunc(texture, "SetSize", SizeSet) end
		if type(texture.SetWidth) == "function" then hooksecurefunc(texture, "SetWidth", SizeSet) end
		if type(texture.SetHeight) == "function" then
			hooksecurefunc(texture, "SetHeight", function(self, h) SizeSet(self, nil, h) end)
		end
	end
end

local function ChangeUnit(texture, e, unit, guid)
	if sampledTarget == e then FinishTargetSample() end
	Flat(texture)
	pending[texture] = nil
	e.unit, e.guid, e.events = unit, guid, nil
	e.modelUnit, e.unitRetry, e.unitAttempts, e.checking = nil, nil, nil, nil
	e.loaded, e.loadTime, e.tried, e.looked, e.retrying = false, nil, nil, nil, nil
	e.modelError, e.loadSignal, e.identityBlocked, e.loadedAt = nil, nil, nil, nil
	e.dirty, e.blocked, e.retries, e.repairs = true, nil, nil, nil
end

local function OnPortrait(texture, unit)
	if Secret(unit) or type(unit) ~= "string" or type(texture) ~= "table" or Unavailable(texture) then return end
	local e = entries[texture]
	if not e then
		-- Exclude menu, sidebar and gamepad button icons before tracking a texture.
		if not texture.GetObjectType or (CharacterMicroButton and texture == CharacterMicroButton.Portrait) then return end
		if PaperDollSidebarTab1 and texture == PaperDollSidebarTab1.Icon then return end
		local parent = texture:GetParent()
		if Unavailable(parent) or parent.InitializeIconAnchoring then return end
		if parent.IsObjectType and parent:IsObjectType("CheckButton") then return end
		local layout = PortraitLayout(texture, unit, parent)
		local keepShown = layout == "target" or layout == "targetChain"
		local native = layout ~= nil or IsFramePortrait(PlayerFrame, texture) or IsFramePortrait(PetFrame, texture)
		local cached = layout and layoutSizes[layout]
		if cached == false then layout = nil end
		local w, h
		if cached then
			w, h = cached.width, cached.height
		else
			w, h = UsablePortraitSize(texture)
			if w and layout then layoutSizes[layout] = { width = w, height = h } end
		end
		if not w then return end
		local alpha = texture:GetAlpha()
		e = {
			lastWidth = w, lastHeight = h, sizeLayout = layout,
			alpha = not Secret(alpha) and type(alpha) == "number" and alpha or 1,
			-- the game's picture is always round; a square texture with no mask of
			-- its own (the trade window's other player) gets the plain circle
			round = true,
			nativeUnit = native,
			keepShown = keepShown,
			framed = native or OnUnitFrame(texture),
		}
		entries[texture] = e
		if keepShown and unit == "target" then nativeTarget = e end
		Hook(texture)
	end
	-- the game redraws portraits all the time; load a model only for a new unit.
	-- Until the new one is there the game's fresh flat picture shows, not the
	-- previous unit's model.
	local guid = PublicGUID(unit)
	if e.unit ~= unit or (guid and e.guid ~= guid) then
		ChangeUnit(texture, e, unit, guid)
	end
	-- a party frame can draw its portrait before it is set up as a unit frame
	if not e.framed and OnUnitFrame(texture) then
		e.framed = true
		e.w = nil -- laid out again as a unit frame
	end
	Refresh(texture)
end
ns.OnPortrait = OnPortrait

-- UnitFramePortrait_Update can finish with a class atlas, including EasyFrames'
-- post-hook. Bind the unit frame after that update as well as the texture call.
local function OnUnitPortrait(frame)
	if Unavailable(frame) then return end
	local unit = frame.unit
	if Secret(unit) or type(unit) ~= "string" then return end
	local texture = frame.portrait or (IsTargetOfTarget(unit) and frame.Portrait)
	if texture then OnPortrait(texture, unit) end
end

local refreshQueued, refreshAll, refreshTarget, refreshFocus
local function QueueUnitPortraits(unit)
	if unit == "target" then refreshTarget = true
	elseif unit == "focus" then refreshFocus = true
	else refreshAll = true end
	if refreshQueued then return end
	refreshQueued = true
	C_Timer.After(0, function()
		local all, target, focus = refreshAll, refreshTarget, refreshFocus
		refreshQueued, refreshAll, refreshTarget, refreshFocus = false, false, false, false
		if all or target then
			OnUnitPortrait(TargetFrame)
			OnUnitPortrait(TargetFrameToT)
		end
		if all or focus then
			OnUnitPortrait(FocusFrame)
			OnUnitPortrait(FocusFrameToT)
		end
		if all then
			OnUnitPortrait(PlayerFrame)
			OnUnitPortrait(PetFrame)
			for i = 1, MAX_PARTY_MEMBERS or 4 do
				OnUnitPortrait(PartyFrame and PartyFrame["MemberFrame" .. i])
			end
			for i = 1, MAX_BOSS_FRAMES or 5 do OnUnitPortrait(_G["Boss" .. i .. "TargetFrame"]) end
		end
	end)
end

-- /ff debug: the real numbers of every portrait, so the look can be tuned to
-- the game's frames instead of guessed.
function ns.Debug()
	if InCombatLockdown() then
		-- No geometry or hierarchy reads from protected portraits in combat.
		for _, e in pairs(entries) do
			if e.nativeUnit and e.unit and Is(UnitExists, e.unit) then
				local status = e.shown and "3D" or Hidden(e.unit) and "单位身份受限"
					or not e.model and "模型尚未预建" or e.styleDeferred and "等待应用设置"
					or e.unitRetry and "等待重试" or e.modelError or e.checking and "模型加载中"
					or e.covered and "被窗口遮挡" or "原生头像"
				ns.Print(("%s  %s  %s"):format(e.unit, status, e.loadSignal or ""))
			end
		end
		return
	end
	local function name(f) return f and (f.GetDebugName and f:GetDebugName() or f:GetName()) or "-" end
	local function lvl(f) return f and (f:GetFrameStrata() .. " " .. f:GetFrameLevel()) or "-" end
	local count = 0
	for texture, e in pairs(entries) do
		if e.unit and Is(texture.IsVisible, texture) then
			count = count + 1
			local w, h = texture:GetSize()
			ns.Print(("%s [%s] %.1fx%.1f round=%s shown=%s"):format(name(texture), e.unit, w, h, tostring(e.round), tostring(e.shown)))
			local own = texture.GetMaskTexture and texture:GetMaskTexture(1)
			if own then
				local mw, mh = own:GetSize()
				ns.Print(("  mask %s %.1fx%.1f"):format(own.GetAtlas and own:GetAtlas() or "file", mw, mh))
			end
			local host = texture:GetParent()
			local unitFrame = host:GetParent()
			ns.Print(("  host %s %s, unit frame %s %s"):format(name(host), lvl(host), name(unitFrame), lvl(unitFrame)))
			if unitFrame then
				for _, child in ipairs({ unitFrame:GetChildren() }) do
					if not Unavailable(child) then
						ns.Print(("    sibling %s %s"):format(name(child), lvl(child)))
					end
				end
			end
			if e.model then
				local mw = e.model:GetWidth()
				ns.Print(("  ours: back %s, model %s (%.1f), cover %s"):format(lvl(e.back), lvl(e.model), mw, lvl(e.cover)))
				local file = e.model.GetModelFileID and e.model:GetModelFileID()
				if Secret(file) then file = "secret" end
				ns.Print(("  state: loaded=%s dirty=%s blocked=%s loads=%d, last %.0fs ago, file %s, in sight %s"):format(
					tostring(e.loaded), tostring(e.dirty), tostring(e.blocked), e.loads or 0,
					e.loadedAt and (GetTime() - e.loadedAt) or -1, tostring(file), tostring(Is(UnitIsVisible, e.unit))))
				if IsTargetOfTarget(e.unit) then
					local alpha = e.model.GetModelAlpha and e.model:GetModelAlpha()
					local display = e.model.GetDisplayInfo and e.model:GetDisplayInfo()
					if Secret(alpha) then alpha = "secret" end
					if Secret(display) then display = "secret" end
					ns.Print(("  model token=%s, unit model ready=%s, status=%s, confirmed by=%s"):format(
						e.modelUnit or "-", tostring(Is(IsUnitModelReadyForUI, e.modelUnit or e.unit)),
						e.modelError or "-", e.loadSignal or "-"))
					ns.Print(("  model visible=%s, model alpha=%s, display ID=%s"):format(
						tostring(e.model:IsVisible()), tostring(alpha), tostring(display)))
				end
			end
		end
	end
	if count == 0 then ns.Print("no 3D portraits on screen") end
	local stats = lastCombatCounts
	if stats then
		ns.Print(("上次战斗切换目标：3D %d，身份受限 %d，未预建 %d，绑定失败 %d，加载未确认 %d，其他 %d"):format(
			stats.shown or 0, stats.restricted or 0, stats.unprepared or 0, stats.failed or 0,
			stats.loading or 0, stats.skipped or 0))
	end
end

-- settings change the look; a part switched off and on again loads its models anew
function ns.ApplyAll()
	QueueUnitPortraits()
	for texture, e in pairs(entries) do
		e.w = nil -- laid out again
		local visible = ReadFlag(texture.IsVisible, texture)
		if visible then
			Refresh(texture, true)
		elseif visible == false then
			-- a closed window: the picture, and a new model once it is drawn again
			Flat(texture)
			e.dirty = true
		end
	end
end

function ns.ReloadPortraitModels()
	for texture, e in pairs(entries) do
		e.dirty, e.blocked, e.retries = true, nil, nil
		if InCombatLockdown() then
			e.styleDeferred = true
			pending[texture] = true
		else
			Flat(texture)
			Refresh(texture, true)
		end
	end
end

function ns.PortraitStyleStatus()
	local lines = {}
	for texture, e in pairs(entries) do
		if e.unit and Is(texture.IsVisible, texture) and ns.style.Applies(e.unit) then
			local state = e.modelError
			if e.styleDeferred then state = "等待脱战应用" end
			local id = e.model and e.model.GetModelFileID and e.model:GetModelFileID()
			local display = e.model and e.model.GetDisplayInfo and e.model:GetDisplayInfo()
			if Secret(id) then id = nil end
			if Secret(display) then display = nil end
			lines[#lines + 1] = string.format("%s  FileID %s / DisplayID %s\n%s", e.unit, tostring(id or "待加载"), tostring(display or "待加载"), state or (e.shown and "模型显示中" or "使用原生头像"))
		end
	end
	return #lines > 0 and table.concat(lines, "\n") or "当前没有可见的调试头像。"
end

local function Same(a, b)
	if a == b then return true end
	local same = UnitIsUnit(a, b)
	return not Secret(same) and same and true or false
end

-- Unit events come for each token of a unit (target, party1, nameplate3 ...),
-- so a portrait of such a token only needs its own; one with a token that
-- gets no events (target of target, an NPC window) is compared.
local EVENT_UNITS = { "^player$", "^target$", "^focus$", "^pet$", "^party%d$", "^partypet%d$", "^raid%d+$", "^boss%d$", "^arena%d$" }
local function GetsEvents(unit)
	for _, pattern in ipairs(EVENT_UNITS) do
		if unit:find(pattern) then return true end
	end
	return false
end
local function Concerns(e, unit)
	if e.unit == unit then return true end
	if e.events == nil then e.events = GetsEvents(e.unit) end
	return not e.events and Same(e.unit, unit)
end

-- new gear or shape: load the model again; a portrait update needs no reload

local function UnitChanged(unit, reload)
	if not unit then return end
	for texture, e in pairs(entries) do
		if e.unit and Concerns(e, unit) then
			if reload then e.dirty = true end
			-- a closed window loads it when it is drawn again
			if Is(texture.IsVisible, texture) then Refresh(texture) end
		end
	end
end

-- The change event is independent of the native portrait hook. In combat
-- that hook may not supply a readable frame.unit. Rebind the known token
-- directly, even when the new unit has a public GUID.
Swapped = function(pattern)
	local now = GetTime()
	for texture, e in pairs(entries) do
		if e.unit and e.unit:find(pattern) then
			local guid = PublicGUID(e.unit)
			if (guid and guid ~= e.guid) or (not guid and (e.guid or e.loadTime ~= now)) then
				ChangeUnit(texture, e, e.unit, guid)
				Refresh(texture)
			elseif e.keepShown and e.dirty and not e.unitRetry then
				Refresh(texture)
			end
		end
	end
end

-- Died, released, came back, went offline, got tapped: only a change of that
-- look retints the model (health events come often).
local function StateChanged(unit)
	if not unit then return end
	for texture, e in pairs(entries) do
		-- on screen first: Concerns can ask the game about the unit
		if e.unit and e.model and Is(texture.IsVisible, texture) and Concerns(e, unit) then
			if (e.desat or Tinted(e.unit)) ~= e.tinted then ApplyTint(e) end
		end
	end
end

-- A unit turned hostile or friendly while on a portrait: a background in the
-- unit's colour follows.
local function ColorChanged(unit)
	if not unit or not DB().classColor then return end
	for texture, e in pairs(entries) do
		if e.unit and e.shown and e.model and Is(texture.IsVisible, texture) and Concerns(e, unit) then Paint(e) end
	end
end

function ns.InitPortraits()
	hooksecurefunc("SetPortraitTexture", OnPortrait)
	hooksecurefunc("UnitFramePortrait_Update", OnUnitPortrait)
	QueueUnitPortraits()

	-- The Edit Mode party background sits at level 1 of the party frames'
	-- strata, where the models (one strata down) would be under it. It is a
	-- plain backdrop, so it moves to the bottom instead, after the game has
	-- placed it each time it shows.
	local bg = PartyFrame and PartyFrame.Background
	if bg and ReadFlag(bg.IsProtected, bg) == false then
		bg:HookScript("OnShow", function(self)
			self:SetFrameStrata("BACKGROUND")
			self:SetFrameLevel(0)
		end)
		if Is(bg.IsShown, bg) then
			bg:SetFrameStrata("BACKGROUND")
			bg:SetFrameLevel(0)
		end
	end

	local watcher = CreateFrame("Frame")
	watcher:RegisterEvent("UNIT_MODEL_CHANGED")
	watcher:RegisterEvent("UNIT_PORTRAIT_UPDATE")
	watcher:RegisterEvent("PLAYER_REGEN_ENABLED")
	watcher:RegisterEvent("PLAYER_ENTERING_WORLD")
	for _, event in ipairs({ "UNIT_HEALTH", "UNIT_FLAGS", "UNIT_CONNECTION", "UNIT_FACTION",
		"PLAYER_TARGET_CHANGED", "PLAYER_FOCUS_CHANGED", "UNIT_TARGET", "UNIT_PET", "GROUP_ROSTER_UPDATE",
		"PARTY_MEMBER_ENABLE" }) do
		watcher:RegisterEvent(event)
	end
	watcher:RegisterEvent("ADDON_LOADED")
	HookScenes()
	watcher:SetScript("OnEvent", function(_, event, unit)
		if Secret(unit) then return end
		if event == "ADDON_LOADED" then
			HookScenes()
		elseif event == "UNIT_HEALTH" or event == "UNIT_FLAGS" or event == "UNIT_CONNECTION" or event == "UNIT_FACTION" then
			StateChanged(unit)
			if event == "UNIT_FACTION" then ColorChanged(unit) end
		elseif event == "PLAYER_TARGET_CHANGED" then
			FinishTargetSample()
			Swapped("^target")
			local db = DB()
			if InCombatLockdown() and db and db.enabled and db.units and Is(UnitExists, "target") then
				combatCounts = combatCounts or {}
				if nativeTarget then
					sampledTarget = nativeTarget
					sampledTarget.sampleShown = nativeTarget.shown
					if not nativeTarget.guid then nativeTarget.identityBlocked = Hidden("target") end
				else
					combatCounts.unprepared = (combatCounts.unprepared or 0) + 1
				end
			end
			QueueUnitPortraits("target")
		elseif event == "PLAYER_FOCUS_CHANGED" then
			Swapped("^focus")
			QueueUnitPortraits("focus")
		elseif event == "PLAYER_ENTERING_WORLD" then
			QueueUnitPortraits()
		elseif event == "UNIT_TARGET" then
			if unit == "target" then Swapped("^targettarget$") end
			if unit == "focus" then Swapped("^focustarget$") end
		elseif event == "UNIT_PET" then
			if unit == "player" then Swapped("^pet$") end
		elseif event == "GROUP_ROSTER_UPDATE" then
			Swapped("^party")
		elseif event == "PARTY_MEMBER_ENABLE" then
			-- a party member is back: a flat portrait of theirs is tried at the next look
			for _, e in pairs(entries) do
				if e.unit and (not unit or Concerns(e, unit)) then e.tried = nil end
			end
		elseif event == "PLAYER_REGEN_ENABLED" then
			FinishTargetSample()
			if combatCounts then lastCombatCounts, combatCounts = combatCounts, nil end
			-- a refresh may put a texture back on the list
			local list = {}
			for texture in pairs(pending) do list[#list + 1] = texture end
			wipe(pending)
			for _, texture in ipairs(list) do
				local e = entries[texture]
				if e then e.blocked = nil end
				Refresh(texture, true)
			end
		else
			UnitChanged(unit, event == "UNIT_MODEL_CHANGED")
		end
	end)
	C_Timer.NewTicker(RECHECK, Recheck)
end
