-- WackyBars: your keys as action bars placed like the keys on your keyboard and your Naga Pro, for WoW Forever.
-- The plain keys show; the Shift, Ctrl and Alt copies of each are bars you can switch on (off by default:
-- his plan of Nov 10 is married macros, [mod:shift] on the plain key, so those copies stay empty). The Hypershift side
-- buttons (they send Numpad) are their own bar. While WackyBars shows anything, the game's eight action bars are hidden.
--
-- Each button is a key and shows the action slot that key fires today, so nothing moves when it loads. It never writes your
-- saved key bindings (no SetBinding, no SaveBindings): the only keys it touches are override bindings, which the game
-- forgets the moment WackyBars is off. It adds them only for a key you change in quick edit, and for a free key (nothing
-- bound) that it gives a spare slot. A key you did not touch keeps going through the game's own bar button, so stealth,
-- vehicles and paging work as they always did, with that bar hidden. Fading, mouse over, fights, low health and click
-- through are QuietHUD's job: each bar sits in a holder frame of the game bar it follows (sortForQuietHUD), and QuietHUD
-- treats that holder like the game bar's own buttons. Input: a key you did not touch fires the game's own button, exactly as
-- without WackyBars; a key WackyBars binds presses its button the same way Bartender's do, on key down. Nothing is added in
-- between.
local ADDON, ns = ...
ns = ns or {} -- (the addon's table, shared with the feature files after this one in the TOC: ns.wb, end of file)
-- Action slots are read through C_ActionBar (ns.ab, for the feature files too): the bare HasAction, GetActionTexture and
-- GetActionText are only Blizzard's forwarders (Blizzard_DeprecatedActionBar, loaded while the CVar loadDeprecationFallbacks
-- is on; its TOC: "They will be removed at the next expansion"). The bare name stays as the fallback for an older client.
-- Looked up at each call, not kept, so the tests can swap them (Blizzard's own advice, RestrictedEnvironment.lua).
do
	local function pick(name)
		local AB = C_ActionBar
		return AB and AB[name] or _G[name]
	end
	ns.ab = {
		has = function(slot) local f = pick("HasAction") return f ~= nil and f(slot) and true or false end,
		texture = function(slot) local f = pick("GetActionTexture") if f then return f(slot) end end,
		text = function(slot) local f = pick("GetActionText") if f then return f(slot) end end,
	}
end
-- The buttons are Bartender4's (LibActionButton-1.0, in libs\): their secure state lives in attributes, so nothing the
-- game reads before a protected action is written by WackyBars' own code. The game's ActionBarButtonTemplate, used until
-- Nov 10, made every button "WackyBars' code" to the game (a right click got blocked; hovering in a fight, stance and
-- vehicle changes could too: the audit of Nov 10).
local LAB = LibStub("LibActionButton-1.0")
-- (QuietHUD's Tap Alt is told when a WackyBars button is used: its keys are override bindings it can't see)
local function tapUsed() if QuietHUD_TapKeyUsed then QuietHUD_TapKeyUsed() end end
-- Their settings: empty buttons show (WackyBars hides the ones it wants gone), keys bound by WackyBars press them the
-- way Bartender's do (key down casting works), the hotkey text is WackyBars' own (GetHotkey below).
local BUTTON_CONFIG = {
	showGrid = true,
	keyBoundClickButton = "Keybind",
	tooltip = "enabled",
	flyoutDirection = "UP",
	hideElements = { macro = false, hotkey = false, equipped = false },
}

local tint -- (the look, below)
local DB -- WackyBarsCharDB: keys = { [button id] = key or false }, spare = { [button id] = slot }, pos = { [bar id] = point },
-- off = { [bar id] = true }, hidden = { [button id] = true }, sizes = { [bar id] = n (nil: 1) }, stagger, mods (labels show
-- the modifier), noSnap, noEdges, noWheel, noCaps = { [layer id] = true }, told, v

-- The modifier copies: each set (keyboard, mouse) is drawn once per layer. short: the letter in front of a label when the
-- labels show their modifier (his "sQ, cQ, aQ", Nov 10; off by default: "i like the not showing the modifier key").
local LAYERS = {
	{ id = "Plain", mod = "", short = "" },
	{ id = "Shift", mod = "SHIFT-", short = "s" },
	{ id = "Ctrl", mod = "CTRL-", short = "c" },
	{ id = "Alt", mod = "ALT-", short = "a", follow = 1 },
}
-- follow: the game bar whose row on QuietHUD's Action bars page these bars always follow (the Alt keyboard: Action Bar 1; the
-- Alt mouse goes with the plain mouse bar, set where the bars are made; his asks
-- Nov 10), whatever their keys are bound to.

-- A spot: key, name (for frame names and ids), label (shown when the key is its own), x (straight rows), sx (the keyboard's
-- stagger), row (0 = top), wide (key widths), small (a smaller button, centred in its spot unless alignX = "right" puts it
-- against that side). only: the layers it is on (else all). fixedMod: its key already has its modifier (Shift + wheel), so
-- its label always shows it. No key: a blank button (a spare slot; give it a key in Edit keys). A keyboard key bound to moving (yours are E S D F, the game's default W A S D and Q E)
-- shows a faint arrow instead of a button: it follows the game's Key Bindings, so a different setup just works.
local KEYBOARD = {}
do
	local rows = { { "1", "2", "3", "4", "5", "6" }, { "Q", "W", "E", "R", "T", "Y" }, { "A", "S", "D", "F", "G", "H" },
		{ "Z", "X", "C", "V" } }
	local stagger = { 1, 1.5, 1.75, 2.25 }
	for r, row in ipairs(rows) do
		for i, k in ipairs(row) do
			KEYBOARD[#KEYBOARD + 1] = { key = k, name = k, label = k, x = i, sx = stagger[r] + i - 1, row = r - 1 }
		end
	end
	-- the two after V, squaring off the grid: on the plain bar Shift + wheel up and down (his ask, Nov 10: "lave them as the
	-- 2 buttons after v"; the plain wheel is the camera, so these are the Shift ones, your Spam); on the Shift and Ctrl
	-- copies two blank buttons in their place, no key (his ask, Nov 10: "BLANK B and N buttons on shift and ctrl. dont bind
	-- them as literally B and N").
	local PLAIN, SHIFT_CTRL = { Plain = true }, { Shift = true, Ctrl = true }
	KEYBOARD[#KEYBOARD + 1] = { key = "SHIFT-MOUSEWHEELUP", name = "WheelUp", label = "sWU", x = 5, sx = 6.25, row = 3,
		only = PLAIN, fixedMod = true }
	KEYBOARD[#KEYBOARD + 1] = { key = "SHIFT-MOUSEWHEELDOWN", name = "WheelDown", label = "sWD", x = 6, sx = 7.25, row = 3,
		only = PLAIN, fixedMod = true }
	KEYBOARD[#KEYBOARD + 1] = { name = "Blank1", label = "", x = 5, sx = 6.25, row = 3, only = SHIFT_CTRL }
	KEYBOARD[#KEYBOARD + 1] = { name = "Blank2", label = "", x = 6, sx = 7.25, row = 3, only = SHIFT_CTRL }
	-- the Alt bar, his utility keys, gets the real Alt + B, Alt + N and Alt + Space (his asks, Nov 24: "the alt menu should get
	-- a spacebar to maybe cause I use alt space for mounts", "you can add B and N on the alt wacky bar to"); Space under X to N
	local ALT = { Alt = true }
	KEYBOARD[#KEYBOARD + 1] = { key = "B", name = "B", label = "B", x = 5, sx = 6.25, row = 3, only = ALT }
	KEYBOARD[#KEYBOARD + 1] = { key = "N", name = "N", label = "N", x = 6, sx = 7.25, row = 3, only = ALT }
	KEYBOARD[#KEYBOARD + 1] = { key = "SPACE", name = "Space", label = "Space", x = 2, sx = 3.25, row = 4, wide = 4, only = ALT }
	-- Caps: two buttons wide, ending where A starts (his ask, Nov 10). On his Linux PC Caps types \ (a custom KDE keyboard
	-- option), so the game sees \, not CAPSLOCK: the button is that key (his ask, Nov 10).
	KEYBOARD[#KEYBOARD + 1] = { key = "\\", name = "Caps", label = "Caps", x = -1, sx = -0.25, row = 2, wide = 2 }
end
-- The Naga Pro in a `wow` profile: the side grid, 3 by 4, sends F1, F2, F3, Page Down, F5 to
-- F10, -, =; the two buttons left of left click (the edge buttons, Numpad * and /) stand in a column left of the grid, E1 on
-- top (his layout, Nov 10, kept: "E1 and E2 should stay vertical"); above side 2, full size, the wheel click, as on the
-- mouse. Shift and Ctrl + wheel click are on the Shift and Ctrl copies, where they belong (his ask, Nov 10, after a night
-- with them beside it on the plain bar).
local function sideGrid(keys, labels)
	local spots = {}
	for i, k in ipairs(keys) do
		local x, row = (i - 1) % 3, 1 + math.floor((i - 1) / 3)
		spots[#spots + 1] = { key = k, name = "Side" .. i, label = labels and labels[i] or tostring(i), x = x, sx = x, row = row }
	end
	return spots
end
-- E1, E2 and the wheel click around a side grid. (E1 and E2 are a little smaller than the grid, like on the mouse, and sit
-- tight against it, one gap away: his picks, Nov 10.) keys = nil: blank buttons.
local function aroundGrid(spots, e1, e2, m)
	spots[#spots + 1] = { key = e1, name = "Edge1", label = "E1", x = -1, sx = -1, row = 1, small = 0.75, alignX = "right" }
	spots[#spots + 1] = { key = e2, name = "Edge2", label = "E2", x = -1, sx = -1, row = 2, small = 0.75, alignX = "right" }
	spots[#spots + 1] = { key = m, name = "Wheel", label = "M", x = 1, sx = 1, row = 0 }
	return spots
end
local MOUSE = aroundGrid(sideGrid({ "F1", "F2", "F3", "PAGEDOWN", "F5", "F6", "F7", "F8", "F9", "F10", "-", "=" }),
	"NUMPADMULTIPLY", "NUMPADDIVIDE", "BUTTON3")
-- Hypershift + side button: the Naga sends Numpad 1 to 9, 0, -, + (your items, on the game's Action Bar 8). Labelled like
-- the side buttons, h in front when the labels show their modifier. Hypershift + E1, E2 and the wheel click send keys of
-- their own that nobody wrote down (Synapse has the edges set), so those three are blank: hover one in Edit keys and press
-- the real thing (his ask, Nov 10: "hyper shift should have different buttons for e1 and e2").
local HYPER = aroundGrid(sideGrid({ "NUMPAD1", "NUMPAD2", "NUMPAD3", "NUMPAD4", "NUMPAD5", "NUMPAD6", "NUMPAD7", "NUMPAD8",
	"NUMPAD9", "NUMPAD0", "NUMPADMINUS", "NUMPADPLUS" }))
-- home: the game bar its blank and free buttons follow in QuietHUD when none of its buttons show a game bar's slot.
local SETS = {
	{ id = "", name = "Keyboard", spots = KEYBOARD, staggers = true, arrows = true },
	{ id = "Mouse", name = "Mouse", spots = MOUSE },
	{ id = "MouseHyper", name = "Hypershift", spots = HYPER, plainOnly = true, home = 8, short = "h" },
}
-- The Caps bars (Hold.lua; his ask, Nov 26: "add a caps action bar to wbars? for keyboard and mouse?"): a second keyboard bar
-- and a second mouse bar for a held key. Their buttons have no key and no slot of their own: each is the twin of the plain
-- key in the same spot (twin: that bar's id) and shows what that key does, cast on your focus while you have one. held
-- marks them; they exist only with the box in /wbars ticked (barOn), off by default.
do
	local keys, grid = {}, {}
	for _, S in ipairs(KEYBOARD) do
		if S.key and not S.fixedMod and S.name ~= "Caps" and (not S.only or S.only.Plain) then
			keys[#keys + 1] = { name = S.name, label = S.label, x = S.x, sx = S.sx, row = S.row, wide = S.wide }
		end
	end
	for i = 1, 12 do
		local x = (i - 1) % 3
		grid[i] = { name = "Side" .. i, label = tostring(i), x = x, sx = x, row = 1 + math.floor((i - 1) / 3) }
	end
	SETS[#SETS + 1] = { id = "Caps", name = "Caps keyboard", spots = keys, plainOnly = true, staggers = true, arrows = true,
		held = true, twin = "Plain", short = "f" }
	SETS[#SETS + 1] = { id = "MouseCaps", name = "Caps mouse", spots = aroundGrid(grid), plainOnly = true, held = true,
		twin = "MousePlain", short = "f" }
end
-- The bars that show by default: the plain ones and Hypershift; the Shift, Ctrl and Alt copies are there to switch on.
local DEFAULT_ON = { Plain = true, MousePlain = true, MouseHyper = true }

-- The game's eight bars: the key command of their buttons, the page their slots are on (slot = (page - 1) * 12 + button),
-- their frame. Action Bar 1 pages (Rogue Stealth, vehicles), so a button showing one of its slots pages with it.
local BARS = {
	{ cmd = "ACTIONBUTTON", page = 1, frames = { "MainActionBar", "MainMenuBar" }, paged = true },
	{ cmd = "MULTIACTIONBAR1BUTTON", page = 6, frames = { "MultiBarBottomLeft" } },
	{ cmd = "MULTIACTIONBAR2BUTTON", page = 5, frames = { "MultiBarBottomRight" } },
	{ cmd = "MULTIACTIONBAR3BUTTON", page = 3, frames = { "MultiBarRight" } },
	{ cmd = "MULTIACTIONBAR4BUTTON", page = 4, frames = { "MultiBarLeft" } },
	{ cmd = "MULTIACTIONBAR5BUTTON", page = 13, frames = { "MultiBar5" } },
	{ cmd = "MULTIACTIONBAR6BUTTON", page = 14, frames = { "MultiBar6" } },
	{ cmd = "MULTIACTIONBAR7BUTTON", page = 15, frames = { "MultiBar7" } },
}
local BAR_BY_FRAME = {}
for i, bar in ipairs(BARS) do
	for _, n in ipairs(bar.frames) do BAR_BY_FRAME[n] = i end
end
-- Spare slots for free keys: Action Bar 1's second page (no page key is bound), then the stance pages no form of a Warlock,
-- Hunter, Paladin or Mage uses: 73 to 84 (Rogue Stealth, so not for Rogues) and 85 to 120. 121 and up are possess and
-- vehicle pages. Druids, Warriors and Priests (forms, stances, Shadowform) get page 2 only.
local function sparePool()
	local pool = {}
	for s = 13, 24 do pool[#pool + 1] = s end
	local _, class = UnitClass("player")
	if class ~= "DRUID" and class ~= "WARRIOR" and class ~= "PRIEST" then
		if class ~= "ROGUE" then
			for s = 73, 84 do pool[#pool + 1] = s end
		end
		for s = 85, 120 do pool[#pool + 1] = s end
	end
	return pool
end

local buttons, byCmd, wbBars = {}, {}, {}
local pending, applying, editing, moving, signature = false, false, false, false, nil

-- One frame holds every bar, as big as the screen, never takes the mouse (QuietHUD fades the holders inside the bars).
local container = CreateFrame("Frame", "WackyBars", UIParent)
container:SetAllPoints(UIParent)
container:EnableMouse(false)
local bindOwner = CreateFrame("Frame")
local noop = CreateFrame("Button", "WackyBarsNone", UIParent) -- a key you cleared is bound here: it does nothing
noop:Hide()
local hider = CreateFrame("Frame")
hider:Hide()
-- The buttons' secure header (they need one), and the pager of the buttons that show Action Bar 1's slots: Bartender's way
-- (its StateBar.lua). A vehicle, override, possess or temporary shapeshift bar first, then a page you picked (bar 2 to 6),
-- then a stance or stealth bar (only on page 1, as the game does), else page 1. Each paged button holds all the pages
-- (state n = page n) and is told the new one here.
local pager = CreateFrame("Frame", "WackyBarsPager", UIParent, "SecureHandlerStateTemplate")
pager:SetAttribute("_onstate-page", [[
	if newstate == "possess" then
		if HasVehicleActionBar() then
			newstate = GetVehicleBarIndex()
		elseif HasOverrideActionBar() then
			newstate = GetOverrideBarIndex()
		elseif HasTempShapeshiftActionBar() then
			newstate = GetTempShapeshiftBarIndex()
		elseif HasBonusActionBar() then
			newstate = GetBonusBarIndex()
		else
			newstate = 1
		end
	end
	newstate = tostring(newstate)
	self:SetAttribute("state", newstate)
	for i = 1, self:GetAttribute("count") or 0 do
		local b = self:GetFrameRef("b" .. i)
		if b then
			b:RunAttribute("UpdateState", newstate)
			b:CallMethod("UpdateAction")
		end
	end
]])
local PAGES = 18 -- (states 1 to 18: the six bar pages, the stance pages 7 to 10, possess 11, vehicle and override)

local ARROW_TURN = { up = -math.pi / 2, down = math.pi / 2, left = 0, right = math.pi }
-- The movement commands and the arrow each gets.
local MOVES = { MOVEFORWARD = "up", MOVEBACKWARD = "down", STRAFELEFT = "left", TURNLEFT = "left", STRAFERIGHT = "right",
	TURNRIGHT = "right" }
local hasArrowAtlas = C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo("NPE_ArrowLeft") and true or false
local function pointArrow(t, dir)
	if hasArrowAtlas then
		t:SetAtlas("NPE_ArrowLeft")
		t:SetRotation(ARROW_TURN[dir] or 0)
	else
		t:SetTexture("Interface\\Buttons\\JumpUpArrow")
		t:SetRotation((ARROW_TURN[dir] or 0) + math.pi / 2)
	end
	t:SetDesaturated(true)
end
for si, set in ipairs(SETS) do
	for li, L in ipairs(set.plainOnly and { LAYERS[1] } or LAYERS) do
		local bar = { id = set.id .. (set.plainOnly and "" or L.id), name = set.name .. (L.mod == "" and "" or (" " .. L.id)), set = set,
			layerIndex = li, short = set.short or L.short, arrows = {}, buttons = {},
			-- (the Alt mouse bar goes with the plain mouse bar: his pick, Nov 10)
			follow = (L.id == "Alt" and set.id == "Mouse") and "MousePlain" or (set.held and set.twin) or L.follow }
		-- (the Hypershift, Shift and Ctrl bars and the Alt keyboard bar are protected frames of their own: Hold.lua shows them from
		-- secure code while their key is held, in a fight too; WackyBars itself only shows, hides, moves or sizes bars out of a
		-- fight. The Alt mouse bar, your pet bar, is not held: it always shows)
		local held = set.id == "MouseHyper" or set.held or (not set.plainOnly and (L.id == "Shift" or L.id == "Ctrl"))
			or (set.id == "" and L.id == "Alt")
		local f = CreateFrame("Frame", "WackyBars" .. bar.id, container, held and "SecureFrameTemplate" or nil)
		f:SetMovable(true)
		f:SetClampedToScreen(true)
		bar.frame = f
		-- one holder per game bar (QuietHUD fades each with that bar's row: see sortForQuietHUD); no size, no mouse. Holder 9
		-- holds the game's pet buttons placed on this bar (QuietHUD's Pet bar row; placePets)
		bar.holders = {}
		for i = 1, 9 do
			local h = CreateFrame("Frame", "WackyBarsHold" .. bar.id .. i, f)
			h:SetPoint("TOPLEFT", f, "TOPLEFT")
			h:EnableMouse(false)
			h.qhudButtons = {}
			bar.holders[i] = h
		end
		-- the game's pet buttons sit in this, inside holder 9: shown only with a pet (placePets)
		bar.petFrame = CreateFrame("Frame", "WackyBarsPet" .. bar.id, bar.holders[9])
		bar.petFrame:SetPoint("TOPLEFT", f, "TOPLEFT")
		bar.petFrame:EnableMouse(false)
		wbBars[#wbBars + 1] = bar
		for _, S in ipairs(set.spots) do
			if not S.only or S.only[L.id] then
				local b = LAB:CreateButton(#buttons + 1, "WackyBars" .. bar.id .. S.name, pager, BUTTON_CONFIG)
				b:SetParent(f)
				-- (Bartender's key binding mode, when Bartender is on too, would write saved key bindings through these:
				-- WackyBars never does; audit Nov 10)
				b.SetKey, b.ClearBindings = function() end, function() end
				-- (the game's own buttons honour self cast, focus cast and Mouseover Cast through these; the library sets none:
				-- without them a click or a WackyBars key ignored his Mouseover Cast; Codex audit Nov 10)
				b:SetAttribute("checkselfcast", true)
				b:SetAttribute("checkfocuscast", true)
				b:SetAttribute("checkmouseovercast", true)
				b.wb = { id = bar.id .. S.name, def = S.key and (L.mod .. S.key), mod = L.mod, spot = S, bar = bar }
				-- (a WackyBars key is an override binding QuietHUD's Tap Alt can't see: pressed with Alt held it flipped the
				-- whole HUD; the button says it was used; audit Nov 10)
				b:HookScript("PreClick", tapUsed)
				buttons[#buttons + 1] = b
				bar.buttons[#bar.buttons + 1] = b
				if set.arrows then
					local t = f:CreateTexture(nil, "ARTWORK")
					t:SetAlpha(0.3)
					t:Hide()
					b.wb.arrowTex = t
					bar.arrows[#bar.arrows + 1] = { tex = t, spot = S }
				end
			end
		end
	end
end

local function say(msg) print("|cff66bbffWackyBars|r: " .. msg) end
-- Runs the hooks a feature file added (ns.wb, end of this file): an error in one is reported, it doesn't stop the rest.
local function runHooks(list)
	for _, fn in ipairs(list or {}) do
		local ok, err = pcall(fn)
		if not ok then
			local h = geterrorhandler and geterrorhandler()
			if h then h(err) else error(err, 0) end
		end
	end
end
local function barOn(bar)
	-- (the Caps bars: only their own box switches them on, Hold.lua; no bar box, and an old saved "off" never counts)
	if bar.set.held then return DB and DB.capsHold and true or false end
	return not (DB and DB.off[bar.id])
end
-- A button counts when its bar is on, you haven't hidden it (right-click in Edit keys) and it has a slot. One that does not
-- count shows nothing and sets no key.
local function hiddenButton(b) return DB and DB.hidden[b.wb.id] end
-- The edge buttons and the wheel click can go from every bar at once (two boxes in the options, for a mouse without them:
-- his ask, Nov 10, "someone should be able to turn off mmb and edge keys"). Gone: no key, no slot, the bar closes up.
-- The Caps key goes per bar, the same way (a Caps column in the options; his ask, Nov 13: Caps is his Interact key now,
-- "i want to be able to hide the caps 2 key length key thing"). bar: the WackyBars bar the spot is drawn on.
local function spotGone(S, bar)
	if not DB then return false end
	return (DB.noEdges and (S.name == "Edge1" or S.name == "Edge2")) or (DB.noWheel and S.name == "Wheel")
		or (S.name == "Caps" and DB.noCaps and bar and bar.layerIndex and DB.noCaps[LAYERS[bar.layerIndex].id])
		-- (with the Caps bars on, the Caps button on the plain keyboard bar goes when its key is the key you hold, as on his
		-- keyboard: Page Up on both. Its own key, \ unless you gave it another, stays when the key held is another one, such
		-- as CAPSLOCK; audit Nov 29. The key held as Hold.lua's capsKey() says: one named, else the button's, else CAPSLOCK)
		or (S.name == "Caps" and DB.capsHold and bar and bar.id == "Plain"
			and (DB.capsKey or (type(DB.keys.PlainCaps) == "string" and DB.keys.PlainCaps) or "CAPSLOCK")
				== (DB.keys.PlainCaps == nil and S.key or DB.keys.PlainCaps)) or false
end
local function active(b)
	return (b.wb.slot ~= nil or b.wb.pet ~= nil) and barOn(b.wb.bar) and not hiddenButton(b) and not spotGone(b.wb.spot, b.wb.bar)
end

-- What a key does in your saved bindings: "mirror" (a game bar button: bar index, button number), "pet" (a pet bar key:
-- nil, the pet slot), "free" or "other".
local function parse(cmd)
	if not cmd or cmd == "" or cmd == "NONE" then return "free" end
	local pn = tonumber(cmd:match("^BONUSACTIONBUTTON(%d+)$"))
	if pn and pn >= 1 and pn <= 10 then return "pet", nil, pn end
	for i, bar in ipairs(BARS) do
		local n = tonumber(cmd:match("^" .. bar.cmd .. "(%d+)$"))
		if n and n >= 1 and n <= 12 then return "mirror", i, n end
	end
	return "other"
end

-- The key a button answers to now: the one you gave it in quick edit, none if you cleared it, else its own spot's key
-- (none for a spot whose key does something else, like a key bound to a non-bar command: that key is left alone).
local function effKey(b)
	if not active(b) then return nil end
	local e = DB.keys[b.wb.id]
	if e == false then return nil end
	if e then return e end
	if b.wb.kind == "other" then return nil end
	return b.wb.def -- (nil for a blank button: it has a key only once you give it one)
end

-- Reads your saved bindings: which slot each spot shows. Free spots (and spots whose key does something else) get a spare
-- slot, never one that already has something in it; one you fill stays that button's, kept for this character.
-- The binding signature: every spot's key and its bare key (a Shift or Ctrl key with nothing bound moves you if the bare
-- key does), so a change in Key Bindings is noticed.
local function bindSig()
	local sig = {}
	for _, b in ipairs(buttons) do
		if b.wb.def then
			sig[#sig + 1] = GetBindingAction(b.wb.def) or ""
			sig[#sig + 1] = GetBindingAction(b.wb.spot.key) or ""
		end
	end
	return table.concat(sig, ",")
end
-- Which way a key moves you, if it does: its own binding, or for Shift / Ctrl with nothing bound, the bare key's.
-- Movement keys: from Key Bindings (default), or WASD / ESDF picked in the options (his ask, Nov 10): then those four keys
-- show the arrows, and no other key does.
local FORCED_MOVES = {
	WASD = { W = "up", A = "left", S = "down", D = "right" },
	ESDF = { E = "up", S = "left", D = "down", F = "right" },
}
local function moveDir(q)
	if not q.def then return nil end
	local forced = DB and DB.moveKeys and FORCED_MOVES[DB.moveKeys]
	if forced then return forced[q.spot.key] end
	local c = GetBindingAction(q.def) or ""
	-- (a key set to NONE in Key Bindings does nothing, so it does not fall back to the bare key)
	-- (a modifier key bound to something that is not a bar button, like Ctrl + S's Toggle Sound, shows the bare key's arrow:
	-- his ask, Nov 10)
	-- (also a job with a picture: autorun on Alt + E keeps E's arrow, with a word under it, Jobs.lua TAGS. Tried Nov 24 and
	-- dropped: the boot there, a boot with a corner arrow, pictures with the key's direction and chevrons on the bar's other
	-- movement keys; his "it gets in the way", "trust me")
	if q.mod ~= "" and (c == "" or (c ~= "NONE" and parse(c) == "other" and not MOVES[c])) then
		c = GetBindingAction(q.spot.key) or ""
	end
	return MOVES[c]
end
local function port()
	wipe(byCmd)
	for _, b in ipairs(buttons) do
		local q = b.wb
		local cmd = q.def and GetBindingAction(q.def) or ""
		local kind, gi, n = parse(cmd)
		q.kind, q.game, q.n, q.cmd, q.other, q.move, q.pet = kind, gi, n, nil, nil, nil, nil
		local dir = q.arrowTex and moveDir(q)
		if dir then
			q.kind, q.move, q.slot = "move", dir, nil
		elseif kind == "pet" then
			-- (a pet key: the game's own pet button for that slot sits here, placePets)
			q.slot, q.pet, q.cmd = nil, n, cmd
		elseif kind == "mirror" then
			q.slot, q.cmd = (BARS[gi].page - 1) * 12 + n, cmd
			byCmd[cmd] = byCmd[cmd] or {}
			table.insert(byCmd[cmd], b)
		elseif kind == "other" and ns.wb and ns.wb.jobs and ns.wb.jobs.list[cmd] then
			-- (a job with its own picture, Jobs.lua: shown without a slot, so it takes no spare: with every bar on they ran
			-- out and Alt + E's autorun had no button, Nov 24)
			q.kind, q.other, q.slot = "job", cmd, nil
		else
			q.slot = DB.spare[q.id]
			if kind == "other" then q.other = cmd end
		end
	end
	signature = bindSig()
	-- A spare slot stays with its button once you put something in it; empty ones are handed out again, in order, so there
	-- are enough to go round.
	for id, slot in pairs(DB.spare) do
		if not ns.ab.has(slot) then DB.spare[id] = nil end
	end
	for _, b in ipairs(buttons) do
		local q = b.wb
		-- (a key that moves you never gets its old spare back: it would click the button instead of moving; audit Nov 10)
		if q.kind ~= "mirror" and q.kind ~= "move" and q.kind ~= "pet" and q.kind ~= "job" then q.slot = DB.spare[q.id] end
	end
	local taken = {}
	for _, s in pairs(DB.spare) do taken[s] = true end
	-- (plain bars first, then the Shift, Ctrl and Alt copies: if they run out, a copy goes without)
	local pool, p = sparePool(), 1
	for li = 1, #LAYERS do
		for _, b in ipairs(buttons) do
			local q = b.wb
			if q.bar.layerIndex == li and q.kind ~= "mirror" and q.kind ~= "move" and q.kind ~= "pet" and q.kind ~= "job"
				and not q.slot and barOn(q.bar) and not q.bar.set.held
				and not hiddenButton(b) and not spotGone(q.spot, q.bar) then
				while pool[p] and (taken[pool[p]] or ns.ab.has(pool[p])) do p = p + 1 end
				if pool[p] then
					q.slot, DB.spare[q.id], taken[pool[p]] = pool[p], pool[p], true
				end
			end
		end
	end
end

-- A button's own label: the key, with s / c / a / h in front on a modifier bar when the labels show their modifier.
local function label(b)
	local S, bar = b.wb.spot, b.wb.bar
	if DB and DB.mods and not S.fixedMod and bar.short ~= "" then return bar.short .. S.label end
	return S.label
end
-- A key on a button that is not its own is written with the game's short text, except the wheel: the game's
-- "s-Mouse Wheel Up" does not fit a button and was cut to "s-..." (the owner, Nov 18, Shift + wheel up bound on the button
-- beside G: "any idea why the top button shows S-... instead of SWup"). It reads as on its own buttons, sWU and sWD, with
-- c and a for Ctrl and Alt. (All inside this function: the file is at Lua's limit of 200 locals.)
local function hotkeyText(b)
	local k = effKey(b)
	-- (a Caps bar button has no key of its own: it reads as the key in its spot)
	if not k then return (b.wb.bar.set.held and b.wb.slot and not hiddenButton(b)) and label(b) or nil end
	if k == b.wb.def then return label(b) end
	-- (his Caps key sends Page Up inside games, xremap, since Nov 13: bound on the Caps button it still reads Caps, not the
	-- game's "Page Up" cut off to "Pa..."; the owner, Nov 18: "can make it so this still says caps")
	if b.wb.spot.name == "Caps" and k:match("PAGEUP$") then return label(b) end
	local mods, wheel = k:match("^(.-)MOUSEWHEEL(%u+)$")
	if wheel == "UP" or wheel == "DOWN" then
		local short = mods:gsub("SHIFT%-", "s"):gsub("CTRL%-", "c"):gsub("ALT%-", "a")
		return short .. (wheel == "UP" and "WU" or "WD")
	end
	return GetBindingText(k, 1)
end
local function hotkey(b)
	local hk = b.HotKey
	if not hk then return end
	local t = hotkeyText(b)
	if not t or t == "" then
		hk:SetText(RANGE_INDICATOR)
		hk:Hide()
		return
	end
	hk:SetText(t)
	hk:Show()
end
-- (the library asks each button for its hotkey text when bindings change: it gets WackyBars' label)
for _, b in ipairs(buttons) do b.GetHotkey = hotkeyText end

-- The button art, laid out as the game lays out Action Bar 1's buttons with its bar art on (ActionButtonTemplate.xml in
-- Blizzard_ActionBar and the bar branch of its UpdateButtonArt): the 46 x 45 frame and its pressed look pinned at the
-- button's top left over the 45 icon, the icon mask centred on the icon at its own size, the highlight and checked glow
-- 46 x 45 at the top left, the flash, border and spell glows at their own size at the top left, the cooldown 3 in from the
-- icon's edges. Every size is scaled by the button against the game's 45, so a wide key, a small spot and a bigger bar keep
-- the proportions. Every other game bar (Action Bars 2 to 8, Action Bar 1 with Hide Bar Art, the library's buttons) has
-- the other frame, "AddRow": 51 x 51 with a drop shadow hanging 6 past the right and bottom, which read as a box behind
-- each button (his "get rid of the weird phantom bar behind it", Nov 10); squeezed onto the icon, with the mask stretched
-- onto it, it also cropped the icons ("the icons are all cropped"). Action Bar 1 gives only its colour (colourOne, below).
-- The library puts the AddRow frame back on every update; its OnButtonUpdate callback (below) puts this back.
local FRAME_ATLAS, PUSHED_ATLAS = "UI-HUD-ActionBar-IconFrame", "UI-HUD-ActionBar-IconFrame-Down"
-- A button's part: the frame textures through their getters (as the game's own code reaches them), the rest by key.
local function part(b, key)
	local get = b["Get" .. key]
	local t = type(get) == "function" and get(b) or nil
	if type(t) ~= "table" then t = b[key] end
	return (type(t) == "table" and t.SetPoint) and t or nil
end
-- A part the template sizes by its atlas: that size on a 45 button, read once from a WackyBars button as the template made
-- it (else the atlas's), the same for every button. The game's pet buttons (30, sized by their own template) only read it.
-- Unknown: the part is left as the template made it.
local NATURAL = {}
local function naturalSize(key, t)
	local n = NATURAL[key]
	if not n and t then
		local w, h = t:GetSize()
		if not (type(w) == "number" and w > 0 and type(h) == "number" and h > 0) then
			local atlas = t.GetAtlas and t:GetAtlas()
			local info = type(atlas) == "string" and C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(atlas)
			if type(info) == "table" then w, h = info.width, info.height end
		end
		if type(w) == "number" and w > 0 and type(h) == "number" and h > 0 then
			n = { w, h }
			NATURAL[key] = n
		end
	end
	if n then return n[1], n[2] end
end
-- { key, place }: "frame" = 46 x 45 at the top left (the frame, pressed, highlight, checked); "own" = its own size at the
-- top left (flash, border, new action and spell glows); "mask" = its own size, centred on the icon.
local ART = {
	{ "NormalTexture", "frame" }, { "PushedTexture", "frame" }, { "HighlightTexture", "frame" }, { "CheckedTexture", "frame" },
	{ "Flash", "own" }, { "Border", "own" }, { "NewActionTexture", "own" }, { "SpellHighlightTexture", "own" },
	{ "IconMask", "mask" },
}
-- (what the library resets on each update: the frame, the two glows' size, the slot background and the swipe; it never
-- touches the rest, so after its update only these go back on)
local LIBRARY_RESETS = { NormalTexture = true, HighlightTexture = true, CheckedTexture = true }
-- The cooldowns, so far in from the icon's edges (the template's): the swipe, loss of control, charges.
local COOLDOWNS = { { "cooldown", 3 }, { "lossOfControlCooldown", 3 }, { "chargeCooldown", 2 } }
local LAYERED, LAYERED_LIGHT = { "NormalTexture", "PushedTexture" }, { "NormalTexture" }
-- b: a WackyBars button, or the game's pet button in a spot (b.wbPetArt: laid out for its own size, 30). light: only what
-- the library resets (after its update).
local function art(b, light)
	local w, h
	if b.wbSize then w, h = b.wbSize[1], b.wbSize[2] else w, h = b:GetWidth(), b:GetHeight() end
	if not (type(w) == "number" and w > 0 and type(h) == "number" and h > 0) then return end
	local kx, ky = w / 45, h / 45
	local own = not b.wbPetArt
	-- (the parts sized by their atlas are read before anything here moves them)
	if own then
		for _, p in ipairs(ART) do
			local t = p[2] ~= "frame" and part(b, p[1])
			if t then naturalSize(p[1], t) end
		end
	end
	if b.SetNormalAtlas then b:SetNormalAtlas(FRAME_ATLAS) end
	if not light and b.SetPushedAtlas then b:SetPushedAtlas(PUSHED_ATLAS) end
	for _, p in ipairs(ART) do
		local key, place = p[1], p[2]
		local t = (not light or LIBRARY_RESETS[key]) and part(b, key)
		local tw, th
		if t and place == "frame" then
			tw, th = 46 * kx, 45 * ky
		elseif t then
			local nw, nh = naturalSize(key, own and t or nil)
			if nw then tw, th = nw * kx, nh * ky end
		end
		if tw then
			t:ClearAllPoints()
			if place == "mask" then
				t:SetPoint("CENTER", type(b.icon) == "table" and b.icon or b, "CENTER", 0, 0)
			else
				t:SetPoint("TOPLEFT", b, "TOPLEFT", 0, 0)
			end
			t:SetSize(tw, th)
		end
	end
	for _, key in ipairs(light and LAYERED_LIGHT or LAYERED) do
		local t = part(b, key)
		if t and t.SetDrawLayer then t:SetDrawLayer("OVERLAY") end
	end
	-- under the icon: a plain dark slot (as on the game's other bars), or with Bar art ticked in /wbars the faint wing of
	-- Action Bar 1 with its bar art (his "any way to turn the bar art off in wbars?", Nov 10)
	local slot, back = part(b, "SlotArt"), part(b, "SlotBackground")
	local barArt = DB and DB.barArt and true or false
	if slot then slot:SetShown(barArt) end
	if back then back:SetShown(not barArt) end
	-- (the cooldowns: the library moves the swipe on each update; loss of control and charges scale for a wide key or a
	-- smaller spot too, audit Nov 10)
	local icon = b.icon
	if type(icon) == "table" then
		for i, c in ipairs(COOLDOWNS) do
			local cd = (i == 1 or not light) and b[c[1]]
			if type(cd) == "table" and cd.SetPoint then
				cd:ClearAllPoints()
				cd:SetPoint("TOPLEFT", icon, "TOPLEFT", c[2] * kx, -c[2] * ky)
				cd:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", -c[2] * kx, c[2] * ky)
			end
		end
	end
end
-- The colour, from your own Action Bar 1 buttons (BetterBlizzFrames' Dark Mode tint, or the game's own).
local function copyColour(dst, src)
	if not (dst and src) then return end
	if dst.SetDesaturated and src.IsDesaturated then dst:SetDesaturated(src:IsDesaturated()) end
	if dst.SetVertexColor and src.GetVertexColor then dst:SetVertexColor(src:GetVertexColor()) end
end
-- The game's pet button as the game had it, put back when it leaves its spot: its frame, glows, slots, cooldowns and colour
-- (audit Nov 10: it kept WackyBars' colour until a reload). Taken once, before WackyBars changes anything on it.
local SNAP_PARTS = { "NormalTexture", "PushedTexture", "HighlightTexture", "CheckedTexture", "Flash", "Border",
	"NewActionTexture", "SpellHighlightTexture", "IconMask", "SlotArt", "SlotBackground" }
local SNAP_SHOWN = { SlotArt = true, SlotBackground = true } -- (the game shows and hides the others itself)
local function pointsOf(r)
	local out = {}
	for i = 1, (r.GetNumPoints and r:GetNumPoints() or 0) do
		local a, rel, c, x, y = r:GetPoint(i)
		out[i] = { a, rel, c, x, y }
	end
	return out
end
local function setPoints(r, list)
	if #list == 0 then return end
	r:ClearAllPoints()
	for _, p in ipairs(list) do r:SetPoint(p[1], p[2], p[3], p[4], p[5]) end
end
local function snapArt(pb)
	if pb.wbSnap then return end
	local s = { parts = {}, cds = {} }
	local nt, pt = part(pb, "NormalTexture"), part(pb, "PushedTexture")
	s.normal = nt and nt.GetAtlas and nt:GetAtlas()
	s.pushed = pt and pt.GetAtlas and pt:GetAtlas()
	for _, key in ipairs(SNAP_PARTS) do
		local t = part(pb, key)
		if t then
			local o = { points = pointsOf(t) }
			o.w, o.h = t:GetSize()
			if t.IsShown then o.shown = t:IsShown() and true or false end
			if t.GetVertexColor then o.vc = { t:GetVertexColor() } end
			if t.IsDesaturated then o.desat = t:IsDesaturated() and true or false end
			if t.GetDrawLayer then o.layer, o.sub = t:GetDrawLayer() end
			s.parts[key] = o
		end
	end
	for _, c in ipairs(COOLDOWNS) do
		local cd = pb[c[1]]
		if type(cd) == "table" and cd.GetPoint then s.cds[c[1]] = pointsOf(cd) end
	end
	pb.wbSnap = s
end
local function restoreArt(pb)
	local s = pb.wbSnap
	if not s then return end
	if type(s.normal) == "string" and pb.SetNormalAtlas then pb:SetNormalAtlas(s.normal) end
	if type(s.pushed) == "string" and pb.SetPushedAtlas then pb:SetPushedAtlas(s.pushed) end
	for key, o in pairs(s.parts) do
		local t = part(pb, key)
		if t then
			setPoints(t, o.points)
			if type(o.w) == "number" and o.w > 0 and type(o.h) == "number" and o.h > 0 then t:SetSize(o.w, o.h) end
			if SNAP_SHOWN[key] and o.shown ~= nil then t:SetShown(o.shown) end
			if o.vc and t.SetVertexColor then t:SetVertexColor(o.vc[1], o.vc[2], o.vc[3], o.vc[4]) end
			if o.desat ~= nil and t.SetDesaturated then t:SetDesaturated(o.desat) end
			if type(o.layer) == "string" and t.SetDrawLayer then t:SetDrawLayer(o.layer, o.sub) end
		end
	end
	for key, list in pairs(s.cds) do
		local cd = pb[key]
		if type(cd) == "table" and cd.SetPoint then setPoints(cd, list) end
	end
end
-- The look (his ask, Nov 10: "follow the theme of my desktop and the focus window bar thats like purple to pink gradient",
-- "default and the thing i suggested"): Default copies your Action Bar 1 (BetterBlizzFrames' Dark Mode tint with it, as
-- before); Purple to pink colours each button's frame (and its empty slot's wing with Bar art) with a slice of one gradient across its bar,
-- #BD93F9 to #FF79C6 (his desktop's, the same as his mouse pointer). Set at each look update, no timer.
-- More looks (idea 8, Nov 10 night: "one-click swaps that undo as easily as today's two"): four palettes, each two of its own
-- colours, left to right, picked in the Look list in /wbars; every look colours the same things as Purple to pink (the
-- buttons, the cooldown pie, the proc glow, the minimap ring, the arrows). Purple to pink already is Dracula's purple to
-- pink, so Dracula is its cyan to purple; Nord its Frost (nord8 to nord10); Gruvbox its bright orange to bright yellow;
-- Catppuccin (Mocha) its mauve to peach (mauve to pink would look like Purple to pink). Saved as DB.look (nil: Default;
-- Purple to pink keeps its old name, "gradient").
local function hex(n) return { math.floor(n / 65536) / 255, math.floor(n / 256) % 256 / 255, n % 256 / 255 } end
local LOOKS = {
	{ id = "gradient", name = "Purple to pink", from = hex(0xBD93F9), to = hex(0xFF79C6) },
	{ id = "dracula", name = "Dracula", hint = "cyan to purple", from = hex(0x8BE9FD), to = hex(0xBD93F9) },
	{ id = "nord", name = "Nord", hint = "frost blues", from = hex(0x88C0D0), to = hex(0x5E81AC) },
	{ id = "gruvbox", name = "Gruvbox", hint = "orange to yellow", from = hex(0xFE8019), to = hex(0xFABD2F) },
	{ id = "catppuccin", name = "Catppuccin", hint = "mauve to peach", from = hex(0xCBA6F7), to = hex(0xFAB387) },
}
local LOOK_BY_ID = {}
for _, L in ipairs(LOOKS) do LOOK_BY_ID[L.id] = L end
-- The colour look picked, or nil: Default (also for a saved look this version does not know).
local function lookOf() return DB and DB.look and LOOK_BY_ID[DB.look] or nil end
-- (idea 4: how far the colours have drifted, 0 while they don't; Drifting colours, below)
local drift = { phase = 0 }
-- A colour of the gradient, t from 0 (left) to 1 (right): the picked look's, Purple to pink's while Default is picked (a
-- feature file may draw in it then).
local function mix(t)
	local L = lookOf() or LOOKS[1]
	local a, z = L.from, L.to
	if drift.phase ~= 0 then -- (drifting: the gradient slides along and back again, so it never jumps)
		t = (t + drift.phase) % 2
		if t > 1 then t = 2 - t end
	end
	return a[1] + (z[1] - a[1]) * t, a[2] + (z[2] - a[2]) * t, a[3] + (z[3] - a[3]) * t
end
-- Where a button sits across its bar, 0 (left edge) to 1 (right edge), for its left and right side.
local function span(b, bar)
	local bl, bw = b:GetLeft(), b:GetWidth()
	local fl, fw = bar.frame:GetLeft(), bar.frame:GetWidth()
	if not (bl and bw and fl and fw) or fw <= 0 then return 0, 1 end
	local t0, t1 = (bl - fl) / fw, (bl + bw - fl) / fw
	return math.max(0, math.min(1, t0)), math.max(0, math.min(1, t1))
end
local function gradOn(t, bar, b)
	if type(t) ~= "table" or not (t.SetGradient and CreateColor) then return end
	local t0, t1 = span(b, bar)
	local r0, g0, b0 = mix(t0)
	local r1, g1, b1 = mix(t1)
	t:SetDesaturated(true) -- (the frame's own grey, so the colour reads true)
	t:SetGradient("HORIZONTAL", CreateColor(r0, g0, b0, 1), CreateColor(r1, g1, b1, 1))
end
-- The cooldown pie (his "sounds cool but i dont really get it. but we can try it out maybe", Nov 10 night): in Purple to
-- pink each button's pie is the colour of its slice of the bar's gradient (the middle of the slice: a pie has one colour),
-- dimmed so a button on cooldown still reads darker than a ready one (nothing bright on the HUD), and the seconds count down
-- in the slice's own colour. Only the dark pie: loss of control keeps its red, charges have no pie. Default puts the game's
-- dark pie back: the template's black at 0.64 (the library never colours it on this client: its cooldowns come from
-- duration objects and its cast effects are off), on the game's pet buttons the black their own code sets. Written at each
-- look update, nothing runs in between.
local PIE_DIM, PIE_ALPHA = 0.4, 0.64
local function pieOn(b, bar, at)
	local cd = b.cooldown
	if type(cd) ~= "table" or not cd.SetSwipeColor then return end
	local t0, t1 = span(at, bar)
	local r, g, bl = mix((t0 + t1) / 2)
	cd:SetSwipeColor(r * PIE_DIM, g * PIE_DIM, bl * PIE_DIM, PIE_ALPHA)
	local fs = cd.GetCountdownFontString and cd:GetCountdownFontString()
	if type(fs) == "table" and fs.SetTextColor then
		if not cd.wbNumbers and fs.GetTextColor then cd.wbNumbers = { fs:GetTextColor() } end
		fs:SetTextColor(r, g, bl)
		cd.wbFs = fs -- (for Drifting colours)
	end
	cd.wbPie = true
end
-- pet: the game's pet button (its own code set its black without an alpha, so it gets the same call back)
local function pieOff(b, pet)
	local cd = b.cooldown
	if type(cd) ~= "table" or not cd.wbPie then return end
	cd.wbPie = nil
	if pet then cd:SetSwipeColor(0, 0, 0) else cd:SetSwipeColor(0, 0, 0, PIE_ALPHA) end
	local fs, o = cd.GetCountdownFontString and cd:GetCountdownFontString(), cd.wbNumbers
	if type(fs) == "table" and fs.SetTextColor and o and o[1] then fs:SetTextColor(o[1], o[2], o[3], o[4]) end
end
-- The proc glow (idea 9, picked with the presets, Nov 10 night): when Nightfall or another proc lights a button up, its glow
-- takes the button's slice of the gradient instead of the game's yellow; Default keeps the yellow. On this client the button
-- library draws that glow with LibButtonGlow (its own spell alert switch, Feat_UseVanillaOverlayGlow, is off): a glow frame
-- of six yellow textures (spark, inner and outer glow, the ants), taken from a pool every addon using that library shares.
-- So a glow WackyBars coloured gets the game's yellow back as soon as it goes to any other button, and on Default.
local GLOW_PARTS = { "spark", "innerGlow", "innerGlowOver", "outerGlow", "outerGlowOver", "ants" }
local function glowOn(b, bar, at)
	local o = b.__LBGoverlay
	if type(o) ~= "table" then return end
	for _, key in ipairs(GLOW_PARTS) do gradOn(o[key], bar, at) end
	o.wbTint = true
end
local function glowOff(o)
	if type(o) ~= "table" or not o.wbTint then return end
	o.wbTint = nil
	for _, key in ipairs(GLOW_PARTS) do
		local t = o[key]
		if type(t) == "table" and t.SetVertexColor then
			t:SetDesaturated(false)
			t:SetVertexColor(1, 1, 1, 1)
		end
	end
end
-- After LibButtonGlow shows a glow (a proc lit a button): a WackyBars button's in the look's colours, any other's yellow.
local function glowShown(frame)
	local o = type(frame) == "table" and frame.__LBGoverlay
	if not o then return end
	local q = frame.wb
	if q and q.bar and lookOf() then glowOn(frame, q.bar, frame) else glowOff(o) end
end
-- Hooked once all addons are in (the first look update), and again if a newer copy of the library loaded later replaced it.
local glowFn
local function hookGlow()
	local LBG = LibStub and LibStub("LibButtonGlow-1.0", true)
	if type(LBG) ~= "table" or type(LBG.ShowOverlayGlow) ~= "function" or LBG.ShowOverlayGlow == glowFn then return end
	hooksecurefunc(LBG, "ShowOverlayGlow", glowShown)
	glowFn = LBG.ShowOverlayGlow
end
-- b: a WackyBars button or a game pet button in a spot: its spot's bar, and its spot's slice (the pet button is scaled
-- into its spot, so its own left and width are in other units; audit Nov 10).
tint = function(b, bar)
	if not lookOf() then
		pieOff(b, b.wbPetArt)
		glowOff(b.__LBGoverlay)
		return
	end
	bar = bar or (b.wb and b.wb.bar) or (b.wbSpot and b.wbSpot.wb.bar)
	if not bar then return end
	local at = b.wbSpot or b
	local nt, pt, sa = part(b, "NormalTexture"), part(b, "PushedTexture"), part(b, "SlotArt")
	gradOn(nt, bar, at)
	gradOn(pt, bar, at) -- (the pressed frame too: each press flashed the plain one; audit Nov 10)
	gradOn(sa, bar, at)
	pieOn(b, bar, at)
	glowOn(b, bar, at) -- (a glow already showing)
	-- (what Drifting colours repaints, kept until the next look update: the slice and the frame's parts)
	local d = b.wbDrift or {}
	d.t0, d.t1 = span(at, bar)
	d[1], d[2], d[3] = nt, pt, sa
	b.wbDrift = d
end
-- A button's colour: Action Bar 1's on the frame, the pressed look and both slots; Purple to pink (tint) goes on top.
local function colourOne(b, ref)
	copyColour(part(b, "NormalTexture"), part(ref, "NormalTexture"))
	copyColour(part(b, "PushedTexture"), part(ref, "PushedTexture"))
	copyColour(part(b, "SlotArt"), part(ref, "SlotArt"))
	copyColour(part(b, "SlotBackground"), part(ref, "SlotBackground"))
	tint(b)
end
-- The minimap's frame follows the look too (his ask, Nov 10: "any way we can match the look on the mini map to?"): the
-- ring (MinimapCompassTexture), BetterBlizzFrames' classic border and its day / night ring, #BD93F9 on the left to #FF79C6
-- on the right. BetterBlizzFrames' Dark Mode writes their colour again now and then: a hook on each (only once Purple to
-- pink was picked) puts the gradient back on top and keeps what was written, so Default puts exactly that back.
local mapBusy = false
local mapList = {} -- (the minimap's textures at the last look update, for Drifting colours)
local function mapTextures()
	local out = {}
	local function add(t) if type(t) == "table" and t.SetGradient and t.GetVertexColor then out[#out + 1] = t end end
	add(_G.MinimapCompassTexture)
	local B = _G.BBF
	if type(B) == "table" then
		if type(B.classicMinimapTextures) == "table" then
			for _, t in ipairs(B.classicMinimapTextures) do add(t) end
		end
		add(B.dielCycleBorder)
	end
	return out
end
-- (each part gets its slice of one gradient across the whole map, left to right, so the pieces of a border join up; audit
-- Nov 10. A part whose place is not known yet gets the whole gradient.)
local function mapSlices(list)
	local lo, hi, at = math.huge, -math.huge, {}
	for _, t in ipairs(list) do
		local l, r = t.GetLeft and t:GetLeft(), t.GetRight and t:GetRight()
		local p = t.GetParent and t:GetParent()
		local s = p and p.GetEffectiveScale and p:GetEffectiveScale()
		if type(l) == "number" and type(r) == "number" and type(s) == "number" and s > 0 and r > l then
			at[t] = { l * s, r * s }
			lo, hi = math.min(lo, l * s), math.max(hi, r * s)
		end
	end
	for _, t in ipairs(list) do
		local a = at[t]
		t.wbSlice = (a and hi > lo) and { (a[1] - lo) / (hi - lo), (a[2] - lo) / (hi - lo) } or nil
	end
end
local function mapOne(t)
	mapBusy = true
	if lookOf() then
		local sl = t.wbSlice
		local r0, g0, b0 = mix(sl and sl[1] or 0)
		local r1, g1, b1 = mix(sl and sl[2] or 1)
		t:SetDesaturated(true)
		t:SetGradient("HORIZONTAL", CreateColor(r0, g0, b0, 1), CreateColor(r1, g1, b1, 1))
		t.wbGrad = true
	elseif t.wbGrad then
		t.wbGrad = nil
		local o = t.wbOrig
		t:SetVertexColor(o[1], o[2], o[3])
		t:SetDesaturated(o[4])
	end
	mapBusy = false
end
local function mapLook()
	if not CreateColor then return end
	local list = mapTextures()
	mapList = list
	if lookOf() then mapSlices(list) end
	for _, t in ipairs(list) do
		if not t.wbOrig and lookOf() then
			local r, g, b = t:GetVertexColor()
			t.wbOrig = { r or 1, g or 1, b or 1, (t.IsDesaturated and t:IsDesaturated()) and true or false }
			hooksecurefunc(t, "SetVertexColor", function(self, r2, g2, b2)
				if mapBusy then return end
				self.wbOrig[1], self.wbOrig[2], self.wbOrig[3] = r2 or 1, g2 or 1, b2 or 1
				if lookOf() then mapOne(self) end
			end)
			hooksecurefunc(t, "SetDesaturated", function(self, v)
				if mapBusy then return end
				self.wbOrig[4] = v and true or false
				if lookOf() then mapOne(self) end
			end)
		end
		if t.wbOrig then mapOne(t) end
	end
end
-- Glass (idea 3, his "maybe this to", Nov 10 night): WoW can't blur, so it is a dark see-through panel behind each bar, a
-- little bigger than the bar, in the look's two colours dimmed: one clean panel per bar, not the shadow per button that was
-- the "phantom box". Glass behind each bar, a box in the Look list, goes with any colour look; Default shows none. It sits
-- in the holder QuietHUD fades, so it fades with its bar's buttons (on the bar itself while you edit keys or move bars,
-- like the arrows). Made the first time it shows; written at each look update, nothing runs in between.
local GLASS_DIM, GLASS_ALPHA, GLASS_PAD = 0.25, 0.5, 6
local function glassHome(bar) return ((editing or moving) and bar.frame) or bar.arrowHome or bar.frame end
local function glassLook()
	local on = lookOf() and DB.glass and CreateColor and true or false
	local r0, g0, b0 = mix(0)
	local r1, g1, b1 = mix(1)
	for _, bar in ipairs(wbBars) do
		local t = bar.frame.wbGlass
		if on and not t then
			t = bar.frame:CreateTexture("WackyBarsGlass" .. bar.id, "BACKGROUND")
			t:SetTexture("Interface\\Buttons\\WHITE8X8")
			t:SetPoint("TOPLEFT", bar.frame, "TOPLEFT", -GLASS_PAD, GLASS_PAD)
			t:SetPoint("BOTTOMRIGHT", bar.frame, "BOTTOMRIGHT", GLASS_PAD, -GLASS_PAD)
			bar.frame.wbGlass = t
		end
		if t and on then
			t:SetParent(glassHome(bar))
			t:SetGradient("HORIZONTAL", CreateColor(r0 * GLASS_DIM, g0 * GLASS_DIM, b0 * GLASS_DIM, GLASS_ALPHA),
				CreateColor(r1 * GLASS_DIM, g1 * GLASS_DIM, b1 * GLASS_DIM, GLASS_ALPHA))
			t:Show()
		elseif t then
			t:Hide()
		end
	end
end
-- Drifting colours (idea 4, his "yes", Nov 10 night): off by default, a box in the Look list for any colour look. The
-- gradient slides slowly along each bar and back again (DRIFT_ROUND seconds there and back), DRIFT_HZ colour updates a
-- second: the buttons' frames, their cooldown pies and proc glows, the game's pet buttons in spots, the arrows, the glass
-- and the minimap ring. It runs only while a WackyBars bar is on screen above QuietHUD's Faded (the Global Faded,
-- QuietHUDDB.idle, which every bar fades to; 0 without QuietHUD). When none is, the timer is cancelled; a hook on the bars'
-- holders (what QuietHUD fades) or the bars coming back on screen starts it again. A tick reuses two colours, so it makes
-- no garbage, and times itself: /wbars drift says what it costs (he measures it before keeping it on).
local DRIFT_HZ, DRIFT_ROUND = 4, 8 -- (8 seconds there and back: at 24 he saw nothing, "it might be too subtle", Nov 10 night)
local driftTicker, driftHooked, cA, cB
local driftCost = { n = 0, ms = 0, worst = 0 }
local function driftWanted() return (lookOf() and DB.drift and CreateColor) and true or false end
-- (fills the two colours for a slice, k times as bright, at alpha)
local function fill(c, t, k, alpha)
	local r, g, b = mix(t)
	r, g, b = r * k, g * k, b * k
	if c.SetRGBA then c:SetRGBA(r, g, b, alpha) else c.r, c.g, c.b, c.a = r, g, b, alpha end
end
local function pair(t0, t1, k, alpha)
	if not cA then cA, cB = CreateColor(0, 0, 0, 1), CreateColor(0, 0, 0, 1) end
	fill(cA, t0, k, alpha)
	fill(cB, t1, k, alpha)
end
local function fadedLevel()
	local q = _G.QuietHUDDB
	local v = type(q) == "table" and q.idle
	return type(v) == "number" and v or 0
end
-- A bar on screen above QuietHUD's Faded (QuietHUD fades the holder its buttons are in). An opacity QuietHUD set from your
-- health in a fight (its Low health column) is hidden from addons and can't be compared: such a bar counts as up (his
-- error of Nov 10 night, "attempt to compare local 'a' (a secret number value)", 4 a second from the drift's timer).
-- (no local of its own: the file is at the game's 200 locals)
local function barUp(bar)
	if not bar.frame:IsVisible() then return false end
	local a = (bar.arrowHome or bar.frame):GetAlpha()
	if issecretvalue and issecretvalue(a) then return true end
	return type(a) == "number" and a > fadedLevel() + 0.01
end
-- One button (or a game pet button in a spot) at the new drift: its frame's parts, its glow, its pie.
local function repaint(b)
	local d = b.wbDrift
	if not (d and d.t0) then return end
	pair(d.t0, d.t1, 1, 1)
	for i = 1, (DB.barArt and 3 or 2) do
		if d[i] then d[i]:SetGradient("HORIZONTAL", cA, cB) end
	end
	local o = b.__LBGoverlay
	if type(o) == "table" and o.wbTint then
		for _, key in ipairs(GLOW_PARTS) do
			if o[key] then o[key]:SetGradient("HORIZONTAL", cA, cB) end
		end
	end
	local cd = b.cooldown
	if type(cd) == "table" and cd.wbPie then
		local r, g, bl = mix((d.t0 + d.t1) / 2)
		cd:SetSwipeColor(r * PIE_DIM, g * PIE_DIM, bl * PIE_DIM, PIE_ALPHA)
		if cd.wbFs then cd.wbFs:SetTextColor(r, g, bl) end
	end
end
local function stopDrift()
	if driftTicker then
		driftTicker:Cancel()
		driftTicker = nil
	end
end
local function driftTick()
	if not driftWanted() then stopDrift() return end
	local start = debugprofilestop and debugprofilestop()
	drift.phase = (drift.phase + 2 / (DRIFT_ROUND * DRIFT_HZ)) % 2
	local any = false
	for _, bar in ipairs(wbBars) do
		if barUp(bar) then
			any = true
			for _, b in ipairs(bar.buttons) do repaint(b) end
			for _, a in ipairs(bar.arrows) do
				if a.on and a.t0 then
					pair(a.t0, a.t1, 1, 1)
					a.tex:SetGradient("HORIZONTAL", cA, cB)
				end
			end
			local g = bar.frame.wbGlass
			if g and DB.glass then
				pair(0, 1, GLASS_DIM, GLASS_ALPHA)
				g:SetGradient("HORIZONTAL", cA, cB)
			end
		end
	end
	for n = 1, 10 do
		local pb = _G["PetActionButton" .. n]
		if pb and pb.wbSpot and barUp(pb.wbSpot.wb.bar) then repaint(pb) end
	end
	for _, t in ipairs(mapList) do
		if t.wbGrad then
			local sl = t.wbSlice
			pair(sl and sl[1] or 0, sl and sl[2] or 1, 1, 1)
			t:SetGradient("HORIZONTAL", cA, cB)
		end
	end
	if not any then stopDrift() end
	if start then
		local ms = debugprofilestop() - start
		driftCost.n, driftCost.ms, driftCost.worst = driftCost.n + 1, driftCost.ms + ms, math.max(driftCost.worst, ms)
	end
end
local function startDrift()
	if not driftTicker then driftTicker = C_Timer.NewTicker(1 / DRIFT_HZ, driftTick) end
end
-- QuietHUD wrote a holder's opacity: a bar coming back above the Faded starts the stopped drift (one check, only then).
local function holderAlpha(h, a)
	if driftTicker or not driftWanted() then return end
	local bar = h.wbBar
	if bar and bar.arrowHome == h and bar.frame:IsVisible()
		and ((issecretvalue and issecretvalue(a)) or (type(a) == "number" and a > fadedLevel() + 0.01)) then -- (hidden: up, see barUp)
		startDrift()
	end
end
-- At each look update (and the bars coming back on screen): starts or stops the drift; off, the colours stand still again.
local function driftCheck()
	if not driftWanted() then
		stopDrift()
		drift.phase = 0
		return
	end
	if not driftHooked then
		driftHooked = true
		for _, bar in ipairs(wbBars) do
			for _, h in ipairs(bar.holders) do
				h.wbBar = bar
				hooksecurefunc(h, "SetAlpha", holderAlpha)
			end
		end
		container:HookScript("OnShow", driftCheck)
	end
	for _, bar in ipairs(wbBars) do
		if barUp(bar) then
			startDrift()
			return
		end
	end
end
-- /wbars drift: what the drift costs, measured in game.
local function driftReport()
	if driftCost.n == 0 then
		return "Drifting colours: not run yet (a colour look, its box in the Look list, and a bar on screen above QuietHUD's Faded)."
	end
	local avg = driftCost.ms / driftCost.n
	return ("Drifting colours: %d updates, %.3f ms each on average (%.3f at most), %.2f ms a second at %d a second%s."):format(
		driftCost.n, avg, driftCost.worst, avg * DRIFT_HZ, DRIFT_HZ, driftTicker and "" or "; stopped now")
end
local function matchLook()
	driftCheck() -- (first: the colours below start from where the drift is, or from still)
	hookGlow()
	mapLook()
	glassLook()
	local ref = _G.ActionButton1
	if not ref then return end
	-- (only the colour here: the art is laid out by layout and after each of the library's updates)
	for _, b in ipairs(buttons) do colourOne(b, ref) end
	-- the movement arrows (his ask, Nov 10: "gradient the arrows on the movement keys to"): their slice of the bar's
	-- gradient, still at their faint 0.3; Default puts them back to plain grey
	for _, bar in ipairs(wbBars) do
		for _, a in ipairs(bar.arrows) do
			local t = a.tex
			-- (their opacity: the Arrows button in the options, 30% unless picked; QuietHUD's fade multiplies on top)
			t:SetAlpha(DB and DB.arrowAlpha or 0.3)
			if lookOf() then
				gradOn(t, bar, t)
				t.wbGrad = true
				a.t0, a.t1 = span(t, bar) -- (for Drifting colours: only the arrows that show)
				a.on = t:IsShown() and true or false
			elseif t.wbGrad then
				t.wbGrad = nil
				t:SetVertexColor(1, 1, 1)
				t:SetDesaturated(true)
			end
		end
	end
	-- the game's pet buttons in WackyBars spots: Action Bar 1's colour like the buttons round them, the gradient on top
	for n = 1, 10 do
		local pb = _G["PetActionButton" .. n]
		if pb and pb.wbSpot then colourOne(pb, ref) end
	end
	runHooks(ns.wb and ns.wb.lookHooks) -- (the feature files' looks)
end
local lookQueued = false
local function queueLook()
	if lookQueued then return end
	lookQueued = true
	C_Timer.After(0, function() lookQueued = false matchLook() end)
end
local function hookLook()
	local ref = _G.ActionButton1
	if not ref or ref.wbHooked then return end
	ref.wbHooked = true
	for _, t in ipairs({ ref:GetNormalTexture(), ref.SlotArt }) do
		if t then
			hooksecurefunc(t, "SetVertexColor", queueLook)
			hooksecurefunc(t, "SetDesaturated", queueLook)
		end
	end
end

-- The size and spacing of your Action Bar 1 buttons as they show on screen (Edit Mode's Icon Size scales the buttons, not
-- the bar), in UIParent units; measured while that bar still shows, then kept. The scale setting multiplies on top.
local measured = { size = 45, gap = 4 }
local function measure()
	local ref, ref2 = _G.ActionButton1, _G.ActionButton2
	if not (ref and ref:IsVisible()) then return end
	local w, eff, base = ref:GetWidth(), ref:GetEffectiveScale(), UIParent:GetEffectiveScale()
	if not (w and w >= 20 and eff and eff > 0 and base and base > 0) then return end
	measured.size = w * eff / base
	if ref2 and ref:GetRight() and ref2:GetLeft() then
		local g = ref2:GetLeft() - ref:GetRight()
		if g >= 0 and g <= 16 then measured.gap = g * eff / base end
	end
end
-- A wide key: its icon is cropped to the wide shape (a middle band of it) rather than squashed; the art stretches with it
-- (art, above). Kept when the game sets a new icon.
local function cropIcon(b)
	local icon, w, h = b.icon, b:GetWidth(), b:GetHeight()
	if not (type(icon) == "table" and icon.SetTexCoord and w and h and h > 0 and w > h) then return end
	local band = h / w
	icon:SetTexCoord(0, 1, 0.5 - band / 2, 0.5 + band / 2)
end
local function shape(b, light)
	art(b, light)
	cropIcon(b)
	if type(b.icon) == "table" and not b.wbCropHooked then
		b.wbCropHooked = true
		hooksecurefunc(b.icon, "SetTexture", function() cropIcon(b) end)
	end
end
-- (after the library updates a button it has put its own lone-button frame back, shown or hidden its background and reset
-- the glow sizes and the swipe: those and Action Bar 1's colour go back on. Only shown buttons: the library updates all of
-- them at a loading screen or a vehicle, most on bars that are off; a button that comes on gets the library's update on
-- show, and layout lays out every button)
LAB.RegisterCallback(buttons, "OnButtonUpdate", function(_, b)
	-- (the feature files' word that a button's content changed: ns.wb.updateHooks, Jobs.lua's macro pictures)
	if b and b.wb then for _, f in ipairs(ns.wb.updateHooks) do f(b) end end
	if not (b and b.wb and b:IsShown()) then return end
	shape(b, true)
	local ref = _G.ActionButton1
	if ref then colourOne(b, ref) end
	-- (a hidden button, or a pet key's spot, shows faint while you edit keys; the library's update set it back to full)
	if editing and b.wb and DB and (DB.hidden[b.wb.id] or b.wb.kind == "pet") then b:SetAlpha(0.35) end
end)

local function spotX(bar, S) return (bar.set.staggers and DB.stagger) and S.sx or S.x end
-- A bar's size (1 = your Action Bar 1 buttons' size), each bar its own (his ask, Nov 10: "resize each bars indvidually"),
-- set in Move bars like Edit Mode's Icon Size.
local function sizeOf(bar) return DB and DB.sizes and DB.sizes[bar.id] or 1 end
-- Lays out each bar's buttons and puts the bar where you moved it, or, the first time, the keyboard bars side by side at
-- the bottom and the mouse bars in a row above them.
local function layout()
	measure()
	local size, gap = measured.size, measured.gap
	local u = size + gap
	local dims = {}
	for _, bar in ipairs(wbBars) do
		local minX, maxX, minRow, maxRow = math.huge, -math.huge, math.huge, 0
		for _, S in ipairs(bar.set.spots) do
			if not spotGone(S, bar) and (not S.only or S.only[LAYERS[bar.layerIndex].id]) then
				minX = math.min(minX, spotX(bar, S))
				maxX = math.max(maxX, spotX(bar, S) + (S.wide or 1) - 1)
				minRow, maxRow = math.min(minRow, S.row), math.max(maxRow, S.row)
			end
		end
		local w, h = (maxX - minX) * u + size, (maxRow - minRow) * u + size
		bar.frame:SetSize(w, h)
		bar.frame:SetScale(sizeOf(bar))
		dims[bar] = { w = w, h = h, minX = minX, minRow = minRow }
		for _, a in ipairs(bar.arrows) do
			local S = a.spot
			a.tex:SetSize(size * 0.6, size * 0.6)
			a.tex:ClearAllPoints()
			a.tex:SetPoint("CENTER", bar.frame, "TOPLEFT", (spotX(bar, S) - minX) * u + size / 2, -(S.row - minRow) * u - size / 2)
		end
	end
	for _, b in ipairs(buttons) do
		local S, bar = b.wb.spot, b.wb.bar
		local span = S.wide or 1
		local bw = size * span + gap * (span - 1)
		local k = S.small or 1
		local w, h = bw * k, size * k
		b:SetSize(w, h)
		-- (every button, and again after each of the library's updates, which put its own frame and the 46 x 45 glow back:
		-- Caps' glow covered only its left half; audit Nov 10)
		b.wbSize = { w, h }
		shape(b)
		b:ClearAllPoints()
		local ox = S.alignX == "right" and (bw - w) or (bw - w) / 2
		local oy = (size - h) / 2
		b:SetPoint("TOPLEFT", bar.frame, "TOPLEFT", (spotX(bar, S) - dims[bar].minX) * u + ox, -(S.row - dims[bar].minRow) * u - oy)
	end
	-- the first-time places: the plain keyboard, the plain mouse and Hypershift in a row at the bottom, centred; the Shift,
	-- Ctrl and Alt copies in the middle of the screen, keyboard ones left of the middle, mouse ones right, each a little
	-- down and right of the one before (stacked above their plain bar they were taller than the screen, so the game pushed
	-- the Alt mouse bar onto the Ctrl one and you could not grab it: his "you cant move the alt naga bars", Nov 10)
	local between, y = size * 0.75, 140
	local plain, total = {}, 0
	for _, bar in ipairs(wbBars) do
		if bar.layerIndex == 1 and not bar.set.held then
			plain[#plain + 1] = bar
			total = total + dims[bar].w * sizeOf(bar)
		end
	end
	total = total + between * (#plain - 1)
	local x = -total / 2
	for _, bar in ipairs(plain) do
		bar.defaultPoint = { "BOTTOMLEFT", "BOTTOM", x, y }
		x = x + dims[bar].w * sizeOf(bar) + between
	end
	local midY = UIParent:GetHeight() / 2
	for _, copy in ipairs(wbBars) do
		if copy.layerIndex > 1 or copy.set.held then
			-- (the Caps bars: one step past the Alt copies)
			local w, h, step = dims[copy].w * sizeOf(copy), dims[copy].h * sizeOf(copy),
				((copy.set.held and (#LAYERS + 1) or copy.layerIndex) - 2) * 30
			local left = copy.set.staggers and (-w - 10) or 10
			copy.defaultPoint = { "BOTTOMLEFT", "BOTTOM", left + step, midY - h / 2 - step }
		end
	end
	-- A spot switched on or off (Caps, the edge buttons, the wheel click, the stagger) moves where a bar's first
	-- column and top row start, while the bar keeps its saved place, so every other key slid by a key (his Nov 19
	-- screenshot: Caps back on pushed the keyboard's 6 and Y into the mouse bar's E1 and E2). The saved place moves the
	-- other way by as much, so the keys stay where they were on the screen. Only on a change while playing: a reload
	-- leaves every place as saved. Those switches are the same in every bar profile (Profiles.lua) while each profile
	-- keeps its own places, so each saved profile's place for the bar moves the same way: switching to another profile
	-- after Caps went off slid its keys by a key (audit Nov 23). A place is in the bar's own units: its size is no matter.
	local function keepPut(p, d, last)
		if type(p) ~= "table" or type(p[3]) ~= "number" or type(p[4]) ~= "number" then return end
		local pt = type(p[1]) == "string" and p[1] or ""
		local ax = pt:find("LEFT") and 0 or (pt:find("RIGHT") and 1 or 0.5) -- (how far across its anchor is)
		local ty = pt:find("TOP") and 0 or (pt:find("BOTTOM") and 1 or 0.5) -- (how far down)
		p[3] = p[3] + (d.minX - last.minX) * u + ax * (d.w - last.w)
		p[4] = p[4] - (d.minRow - last.minRow) * u - ty * (d.h - last.h)
	end
	for _, bar in ipairs(wbBars) do
		local d, last, p = dims[bar], bar.wbLast, DB.pos[bar.id]
		local changed = last and (last.minX ~= d.minX or last.minRow ~= d.minRow or last.w ~= d.w or last.h ~= d.h)
		if changed and last.u == u then
			keepPut(p, d, last)
			for _, prof in ipairs(type(DB.profiles) == "table" and DB.profiles or {}) do
				local pp = type(prof) == "table" and type(prof.pos) == "table" and prof.pos[bar.id]
				if pp and pp ~= p then keepPut(pp, d, last) end
			end
		end
		bar.wbLast = { minX = d.minX, minRow = d.minRow, w = d.w, h = d.h, u = u }
	end
	for _, bar in ipairs(wbBars) do
		local p = DB.pos[bar.id]
		local f = bar.frame
		f:ClearAllPoints()
		if p then
			f:SetPoint(p[1], UIParent, p[2], p[3], p[4])
		else
			local d, k = bar.defaultPoint, sizeOf(bar)
			f:SetPoint(d[1], UIParent, d[2], d[3] / k, d[4] / k)
		end
	end
end

-- The game's eight action bars are tucked away while any WackyBars bar shows (his ask, Nov 10: "flat out disable the
-- vanilla bars when wacky bars is on"). Tucked, not switched off: their keys keep working (the game presses a bar's buttons
-- without checking that they show), which keeps stealth and vehicle paging. The stance and possess bars stay the game's; the
-- pet bar is tucked only while its buttons sit in WackyBars spots (placePets).
-- Every WackyBars bar off, or WackyBars switched off in the AddOns list: they are all back.
local tucked = {}
local function gameBars()
	local any = false
	for _, bar in ipairs(wbBars) do
		if barOn(bar) then any = true break end
	end
	for i, bar in ipairs(BARS) do
		local frame
		for _, n in ipairs(bar.frames) do frame = frame or _G[n] end
		if frame then
			if any and not tucked[i] then
				tucked[i] = frame:GetParent()
				frame:SetParent(hider)
			elseif not any and tucked[i] then
				frame:SetParent(tucked[i])
				tucked[i] = nil
			end
		end
	end
end

-- A whole WackyBars bar into the holder of the game bar most of its buttons show slots of, so QuietHUD treats it like that
-- bar (its row on the Action bars page: Fade, Mouse over, Low health, Low mana, Hide hotkeys, Hide names; his ask, Nov 10).
-- One bar, one row: per button, a key bound to another game bar (Shift + wheel click) stayed shown while the rest of its
-- bar faded on mouse over (his "shifts mmb stays out when its bars is mouseover", Nov 10). No slot shown at all: its home
-- (Hypershift: Action Bar 8) or Action Bar 1. The Alt keyboard follows Action Bar 1, the Alt mouse the plain mouse bar.
-- Out of a fight only (apply).
local function sortForQuietHUD()
	local byId = {}
	for _, o in ipairs(wbBars) do byId[o.id] = o end
	for _, bar in ipairs(wbBars) do
		local count, main, best = {}, bar.set.home or 1, 0
		for _, b in ipairs(bar.buttons) do
			if b.wb.kind == "mirror" and b.wb.game then count[b.wb.game] = (count[b.wb.game] or 0) + 1 end
		end
		for i = 1, 8 do
			if (count[i] or 0) > best then main, best = i, count[i] end
		end
		if type(bar.follow) == "string" then
			main = byId[bar.follow] and byId[bar.follow].main or main
		else
			main = bar.follow or main
		end
		-- A bar with pet keys is your pet bar: all of it goes with QuietHUD's Pet bar row, its other buttons too (his ask, Nov 10:
		-- "just attach it to the fade in the petbar stuff")
		for _, b in ipairs(bar.buttons) do
			if b.wb.kind == "pet" and active(b) and not hiddenButton(b) then main = 9 break end
		end
		bar.main = main
		for i = 1, 9 do wipe(bar.holders[i].qhudButtons) end -- (the pet buttons join holder 9's in placePets)
		local h = bar.holders[main]
		for _, b in ipairs(bar.buttons) do
			if b:GetParent() ~= h then b:SetParent(h) end
			h.qhudButtons[#h.qhudButtons + 1] = b
		end
		-- (the arrows fade with the bar, but show at full while you edit or move, like the buttons: showFull)
		bar.arrowHome = bar.holders[main]
		for _, a in ipairs(bar.arrows) do a.tex:SetParent((editing or moving) and bar.frame or bar.arrowHome) end
	end
end

-- The pet bar (his ask, Nov 10: "make the wackybar petbar function like an actual petbar", with the extra buttons kept): a
-- spot whose key is a pet key in Key Bindings (Pet bar, BONUSACTIONBUTTON1 to 10) shows the game's own pet button for that
-- slot, so it changes with the pet you summon, autocast, cooldowns and all, exactly as on the game's pet bar. The other
-- spots of that bar stay action buttons. Dominos' way: the game's button is moved into the spot (out of a fight only) and
-- sized to it; WackyBars' own button there stays hidden and only marks the place. The buttons sit in the bar's petFrame,
-- which shows only while you have a pet (a state driver, so a fight can't stop it), inside holder 9, which QuietHUD fades
-- with its Pet bar row (the whole bar is in holder 9 then: sortForQuietHUD). The game's pet bar is tucked away while any of its buttons is in a spot, and every button goes back when none is.
-- Known gap: the tucked bar no longer turns a pet key's text red out of range.
local petMoved, petTucked = {}, nil
local PET_SHOW = "[petbattle][vehicleui][overridebar][possessbar] hide; [@pet,exists] show; hide"
local function petHotkey(pb)
	if not pb.wbHooked and pb.SetHotkeys then
		pb.wbHooked = true
		-- (the game writes the key text again on every binding change: WackyBars' label goes back on)
		hooksecurefunc(pb, "SetHotkeys", function(self) if self.wbSpot then petHotkey(self) end end)
	end
	local b, hk = pb.wbSpot, pb.HotKey
	if not (b and hk) then return end
	local t = hotkeyText(b)
	if t and t ~= "" then
		hk:SetText(t)
		hk:Show()
	else
		hk:Hide()
	end
end
local function placePets()
	local want = {}
	for _, b in ipairs(buttons) do
		local q = b.wb
		if q.kind == "pet" and active(b) and not hiddenButton(b) and not want[q.pet] then want[q.pet] = b end
	end
	local any, withPets, released = false, {}, false
	for n = 1, 10 do
		local pb, b = _G["PetActionButton" .. n], want[n]
		if pb and b then
			any = true
			withPets[b.wb.bar] = true
			snapArt(pb) -- (once, before anything here changes it)
			local h, pf = b.wb.bar.holders[9], b.wb.bar.petFrame
			if pb:GetParent() ~= pf then pb:SetParent(pf) end
			-- (above the spot's own empty slot, which shows when the pet has nothing in this slot)
			if pf:GetFrameLevel() <= b:GetFrameLevel() then pf:SetFrameLevel(b:GetFrameLevel() + 2) end
			pb.wbBase = pb.wbBase or pb:GetHeight()
			local bh = b:GetHeight()
			pb:SetScale((bh and bh > 0 and pb.wbBase and pb.wbBase > 0) and bh / pb.wbBase or 1)
			pb:ClearAllPoints()
			pb:SetPoint("CENTER", b, "CENTER", 0, 0)
			pb.wbSpot, pb.wbPetArt = b, true
			-- Shown whenever you have a pet, empty slots too, by the game's own state driver (it puts it back every fifth of a
			-- second, in a fight too): the game shows and hides its pet buttons from its pet bar's code, which is tucked
			-- away, so after a pet swap the buttons in spots stayed hidden (his "i swapped pets now all his abilities are
			-- gone", Nov 10 night), and an empty slot (his pet's 9) went blank. Like a pet bar with its slots always shown.
			if pb.wbDriven ~= PET_SHOW then
				pb.wbDriven = PET_SHOW
				RegisterStateDriver(pb, "visibility", PET_SHOW)
			end
			h.qhudButtons[#h.qhudButtons + 1] = pb
			petHotkey(pb)
			-- (the same frame as the buttons round it: the game's pet button has the shadowed lone-button one; art review Nov 10)
			art(pb)
			-- (at full while you edit keys or move bars, like the buttons round it: showFull)
			if pb.SetIgnoreParentAlpha then pb:SetIgnoreParentAlpha((editing or moving) and true or false) end
			local ref = _G.ActionButton1
			if ref then colourOne(pb, ref) else tint(pb) end
			petMoved[n] = true
		elseif pb and petMoved[n] then
			petMoved[n], pb.wbSpot, pb.wbPetArt = nil, nil, nil
			if pb.wbDriven then -- (back to the game's own showing and hiding)
				pb.wbDriven = nil
				UnregisterStateDriver(pb, "visibility")
				pb:SetAttribute("statehidden", nil)
				released = true
			end
			restoreArt(pb)
			pieOff(pb, true) -- (its dark pie back too)
			if pb.SetIgnoreParentAlpha then pb:SetIgnoreParentAlpha(false) end
			pb:SetParent(pb.container or _G.PetActionBar or UIParent)
			pb:SetScale(1)
			pb:ClearAllPoints()
			pb:SetPoint("CENTER")
			if pb.SetHotkeys then pb:SetHotkeys() end
		end
	end
	-- (buttons given back: the game's pet bar works out again which of them show)
	if released and _G.PetActionBar and _G.PetActionBar.UpdateShownButtons then
		pcall(_G.PetActionBar.UpdateShownButtons, _G.PetActionBar)
	end
	-- Each bar's pet frame shows with a pet, only while it holds a pet button (a state driver costs a check every 0.2 s:
	-- nine of them ran on every character; audit Nov 10), and not on a vehicle, an override or possess bar or in a pet
	-- battle, where the game's own pet bar is gone too (Bartender's rule).
	for _, bar in ipairs(wbBars) do
		local pf = bar.petFrame
		if withPets[bar] and pf.wbDriven ~= PET_SHOW then
			pf.wbDriven = PET_SHOW
			RegisterStateDriver(pf, "visibility", PET_SHOW)
		elseif not withPets[bar] and pf.wbDriven then
			pf.wbDriven = nil
			UnregisterStateDriver(pf, "visibility")
			pf:Hide()
		end
	end
	local bar = _G.PetActionBar
	if bar then
		if any and not petTucked then
			petTucked = bar:GetParent()
			bar:SetParent(hider)
		elseif not any and petTucked then
			bar:SetParent(petTucked)
			petTucked = nil
		end
	end
end

local refreshOptions -- (the options window, below)
local refreshMovers -- (Move bars, below: a bar switched on while it is open gets its box)
local sizeBar -- (Move bars, below)
-- Puts everything in place: which bars show, the slot of each button, the override keys, the labels, the game bars. Out of
-- a fight only.
local function apply()
	if not DB then return end
	if InCombatLockdown() then
		pending = true
		return
	end
	pending, applying = false, true
	-- The Caps bars' buttons (Hold.lua): each takes after the plain key in its spot, the twin. A key that fires a slot (a game
	-- bar's, with its pages, or a spare one) is shown; a key that moves you keeps its arrow; any other key (a pet key, a job
	-- like Interact, one you hid or unbound) leaves the spot empty, and that key does its own thing while Caps is held.
	for _, b in ipairs(buttons) do
		local q = b.wb
		if q.bar.set.held then
			local tb = _G["WackyBars" .. q.bar.set.twin .. q.spot.name]
			local t = tb and tb.wb
			local key = t and barOn(q.bar) and t.slot and (t.kind == "mirror" or t.kind == "free") and effKey(tb) or nil
			q.kind, q.game, q.n = (key and t.kind == "mirror") and "mirror" or "free", key and t.game or nil, key and t.n or nil
			q.slot, q.twinKey, q.move = key and t.slot or nil, key, (t and barOn(q.bar)) and t.move or nil
		end
	end
	-- Which bars show (fading, mouse over and fights are QuietHUD's).
	for _, bar in ipairs(wbBars) do
		bar.frame:SetShown(barOn(bar))
	end
	-- The slots: a button showing one of Action Bar 1's holds every page (state n = page n) and the pager tells it the page;
	-- any other holds its one slot in state 0. Dragging follows the game's Lock Action Bars setting.
	local paged = {}
	local page = tostring(pager:GetAttribute("state") or "1")
	local locked = true
	if Settings and Settings.GetValue then
		local ok, v = pcall(Settings.GetValue, "lockActionBars")
		if ok and v ~= nil then locked = v and true or false end
	end
	for _, b in ipairs(buttons) do
		local q = b.wb
		b:SetAttribute("buttonlock", locked)
		-- a hidden button shows, faint, only while you edit keys (so you can right-click it back)
		-- a button that shows nothing (its bar off, hidden, no slot, a key that moves you) is emptied too, so the library leaves
		-- it out of its cooldown, usable and range passes (about 170 buttons, most on bars that are off; audit Nov 10)
		-- (a hidden button with no slot still shows, faint and empty, while you edit keys, so you can right-click it back)
		-- (a pet key's spot too, faint under its pet button, so Edit keys can reach it: the pet button is the game's, not in
		-- WackyBars' list; audit Nov 10. Outside Edit keys the pet button shows by itself, empty slots too: placePets)
		local hiddenEmpty = editing and (hiddenButton(b) or q.kind == "pet") and not q.slot and barOn(q.bar)
			and not spotGone(q.spot, q.bar)
		if hiddenEmpty then
			b:Show()
			b:SetAlpha(0.35)
			if tostring(b:GetAttribute("state")) ~= "0" then b:SetAttribute("state", "0") end
			b:SetState("0", "empty")
		elseif (not q.slot and q.kind ~= "job" and not (q.kind == "move" and DB.moveIcons)) or (hiddenButton(b) and not editing)
			or spotGone(q.spot, q.bar) or not barOn(q.bar) then
			b:Hide()
			-- (state 0 and empty, through the library, so a paged button switched off drops its old slot too; Codex audit)
			if tostring(b:GetAttribute("state")) ~= "0" or b:GetAction("0") ~= "empty" then
				b:SetAttribute("state", "0")
				b:SetState("0", "empty")
			end
		else
			b:Show()
			b:SetAlpha(hiddenButton(b) and 0.35 or 1)
			if q.kind == "mirror" and BARS[q.game].paged then
				for p = 1, PAGES do
					local slot = (p - 1) * 12 + q.n
					b:SetStateFromHandlerInsecure(p, "action", slot)
					b:SetAttribute("labtype-" .. p, "action")
					b:SetAttribute("labaction-" .. p, slot)
				end
				b:SetAttribute("state", page)
				b:UpdateState(page)
				paged[#paged + 1] = b
			else
				if tostring(b:GetAttribute("state")) ~= "0" then b:SetAttribute("state", "0") end
				-- (a job, or with Movement keys as icons a key that moves you: a picture, no slot; Jobs.lua)
				if q.kind == "job" or q.kind == "move" then b:SetState("0", "empty") else b:SetState("0", "action", q.slot) end
			end
		end
	end
	for i, b in ipairs(paged) do pager:SetFrameRef("b" .. i, b) end
	pager:SetAttribute("count", #paged)

	-- The keys. A key you moved off a game bar button stops doing it (it is bound to nothing); a key you gave a button does
	-- that button's job (through the game's own command when it shows a game bar slot, so paging still works). A bar that is
	-- off sets no keys: its keys do what the game says.
	ClearOverrideBindings(bindOwner)
	local map = {}
	for _, b in ipairs(buttons) do
		local q = b.wb
		-- (q.def: a Caps bar button has no key of its own to clear; audit Nov 29)
		if active(b) and q.def and (q.kind == "mirror" or q.kind == "pet") and effKey(b) ~= q.def then map[q.def] = "none" end
	end
	for _, b in ipairs(buttons) do
		local q, k = b.wb, effKey(b)
		if k then
			if q.kind == "mirror" or q.kind == "pet" then
				if k ~= q.def then map[k] = { cmd = q.cmd } end
			else
				map[k] = { click = b:GetName() }
			end
		end
	end
	for key, v in pairs(map) do
		if v == "none" then
			SetOverrideBindingClick(bindOwner, false, key, "WackyBarsNone")
		elseif v.cmd then
			SetOverrideBinding(bindOwner, false, key, v.cmd)
		else
			SetOverrideBindingClick(bindOwner, false, key, v.click, "Keybind")
		end
	end
	for _, b in ipairs(buttons) do
		hotkey(b)
		local t = b.wb.arrowTex
		if t then
			if b.wb.move then pointArrow(t, b.wb.move) end
			t:SetShown(b.wb.move ~= nil and not DB.moveIcons) -- (Movement keys as icons: Jobs.lua draws them instead)
		end
	end
	sortForQuietHUD()
	layout()
	placePets()
	-- (QuietHUD's Click through column and its mouse over hooks, per game bar: after the pet buttons joined holder 9, or
	-- they missed QuietHUD's hover until the next loading screen; audit Nov 10)
	if QuietHUD_RefreshBarClicks then QuietHUD_RefreshBarClicks() end
	gameBars()
	-- (an error in matchLook must not leave applying on, or UPDATE_BINDINGS is ignored until a reload: look audit Nov 10, #3)
	local lookOk, lookErr = pcall(matchLook)
	applying = false
	if not lookOk and geterrorhandler then geterrorhandler()(lookErr) end
	if refreshOptions then refreshOptions() end
	if moving and refreshMovers then refreshMovers() end
	runHooks(ns.wb and ns.wb.applyHooks) -- (the feature files, after everything is in place)
end

local function summary()
	local mirror, spare, none, other, moves, pets = 0, 0, 0, {}, 0, 0
	for _, b in ipairs(buttons) do
		local q = b.wb
		-- (not a Caps bar button: it is no key of its own, only the plain key's twin; counted, it doubled the keys and told
		-- of keys with no slot; audit Nov 29)
		if barOn(q.bar) and not q.bar.set.held then
			if q.kind == "move" then moves = moves + 1
			elseif q.kind == "pet" then pets = pets + 1
			elseif q.kind == "mirror" then mirror = mirror + 1
			elseif q.slot then spare = spare + 1
			elseif not hiddenButton(b) and not spotGone(q.spot, q.bar) then none = none + 1 end
			if q.kind == "other" or q.kind == "job" then other[#other + 1] = q.def .. " (" .. q.other .. ")" end
		end
	end
	say(("%d keys show the slot they fire today, %d free keys have a spare slot to fill%s."):format(mirror, spare,
		none > 0 and (", " .. none .. " free keys have no slot (out of spare slots: switch off a bar you don't use)") or ""))
	if #other > 0 then say("Left alone (they do something else): " .. table.concat(other, ", ")) end
	if moves > 0 then say(moves .. " keys move you, so they show an arrow (they follow your Key Bindings).") end
	if pets > 0 then say(pets .. " keys are pet keys, so they show your pet's buttons (the game's pet bar is hidden).") end
	say(next(tucked) and "The game's action bars are hidden while WackyBars shows (their keys still work)."
		or "The game's action bars show: every WackyBars bar is off.")
end

-- While editing or moving, the buttons show at full whatever QuietHUD says (it fades their holders), so you can see what
-- you change.
local function showFull(on)
	for _, b in ipairs(buttons) do
		if b.SetIgnoreParentAlpha then b:SetIgnoreParentAlpha(on and true or false) end
	end
	-- (the game's pet buttons in spots too: QuietHUD fades them with its Pet bar row; audit Nov 10)
	for n = 1, 10 do
		local pb = _G["PetActionButton" .. n]
		if pb and pb.wbSpot and pb.SetIgnoreParentAlpha then pb:SetIgnoreParentAlpha(on and true or false) end
	end
	-- the movement arrows are textures in the faded holder: while editing or moving they sit on the bar itself (his Ctrl
	-- bar's arrows were gone in Move bars, Nov 10)
	for _, bar in ipairs(wbBars) do
		for _, a in ipairs(bar.arrows) do a.tex:SetParent(on and bar.frame or bar.arrowHome or bar.frame) end
		-- (the glass too, idea 3: under the arrows there, and back in its holder after, Move bars closing without an apply)
		if bar.frame.wbGlass then bar.frame.wbGlass:SetParent(glassHome(bar)) end
	end
end

-- Quick edit: hover a button, press the key you want for it (Shift, Ctrl and Alt work, and the middle and side mouse
-- buttons and the wheel). Esc on a button clears its key. Esc anywhere else, or the toggle again, finishes. Changes are
-- override keys only: your saved bindings stay as they are.
local edit = CreateFrame("Frame", "WackyBarsEdit", UIParent)
edit:SetAllPoints(UIParent)
edit:SetFrameStrata("DIALOG")
edit:Hide()
local editBg = edit:CreateTexture(nil, "BACKGROUND")
editBg:SetAllPoints()
editBg:SetColorTexture(0, 0, 0, 0.2)
local editHl = edit:CreateTexture(nil, "OVERLAY")
editHl:SetColorTexture(1, 0.82, 0, 0.35)
editHl:Hide()
local editTip = edit:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
editTip:SetPoint("TOP", edit, "TOP", 0, -120)
editTip:SetText("WackyBars: edit keys. Hover a button and press its new key. Esc on a button clears it.\nRight-click a button to hide it (or bring it back). Esc to finish.")
local hovered
local MOD_KEYS = { LSHIFT = true, RSHIFT = true, LCTRL = true, RCTRL = true, LALT = true, RALT = true, UNKNOWN = true }
local function withMods(key)
	return (IsAltKeyDown() and "ALT-" or "") .. (IsControlKeyDown() and "CTRL-" or "") .. (IsShiftKeyDown() and "SHIFT-" or "") .. key
end
local function defaultKey(b) return b.wb.kind ~= "other" and b.wb.def or nil end
-- Who holds a key right now when it is another addon (KeyUI read, Dec 8): an override binding of theirs, like ClaudeGuide's
-- quest key or !Patchwork's fish key, beats the key you give a button here while it is set. Read for this tooltip only:
-- everything else reads the saved bindings. Not another addon: no override, WackyBars' own (its buttons' clicks, a key it
-- moved to a game bar button's command).
local showTip
do -- (WackyBars.lua is at Lua's 200 locals: takenBy lives in here)
	local function takenBy(b, k)
		local now = GetBindingAction(k, true) or ""
		if now == "" or now == (GetBindingAction(k) or "") or now == b.wb.cmd then return nil end
		local frame = now:match("^CLICK ([^:]+)")
		if frame then return not frame:find("^WackyBars") and frame or nil end
		return _G["BINDING_NAME_" .. now] or now
	end
	function showTip(b)
		GameTooltip:SetOwner(b, "ANCHOR_TOP")
		local k = effKey(b)
		local name = b.wb.spot.label ~= "" and b.wb.spot.label or "(blank)"
		GameTooltip:SetText(b.wb.bar.name .. " " .. name .. ((b.wb.def or name == "(blank)") and "" or " (blank)"))
		GameTooltip:AddLine("Key: " .. (k and GetBindingText(k) or "none"), 1, 1, 1)
		local other = k and takenBy(b, k)
		if other then GameTooltip:AddLine("Taken right now by another addon: " .. other, 0.7, 0.7, 0.7) end
		if hiddenButton(b) then GameTooltip:AddLine("Hidden: right-click to bring it back.", 1, 0.5, 0.5) end
		GameTooltip:AddLine(b.wb.bar.set.held and "No key of its own: it follows the plain key in its spot. Right-click to hide."
			or "Press a key to bind it here, Esc to clear, right-click to hide.", 0.7, 0.7, 0.7)
		GameTooltip:Show()
	end
end
-- Gives a button a key (false clears it). A key another button had moves here.
-- The key a button is set to, on or off (a bar that is off keeps its keys for when it comes back).
local function setTo(o)
	local e = DB.keys[o.wb.id]
	if e == false then return nil end
	return e or defaultKey(o)
end
local function setKey(b, k)
	if InCombatLockdown() then return end
	-- (a Caps bar button takes no key: it follows the plain key in its spot, Hold.lua. A key saved on one made every apply
	-- throw, at login too, and its own plain key left the plain button; audit Nov 29)
	if b.wb.bar.set.held then
		say("a Caps bar button has no key of its own: it follows the plain key in its spot. Give that one its key.")
		return
	end
	-- (a key that moves you is not taken: it would stop moving you while WackyBars is on; audit Nov 10)
	if k and MOVES[GetBindingAction(k) or ""] then
		say(GetBindingText(k) .. " moves you, so it stays a movement key. Pick another key.")
		return
	end
	-- (a key that opens chat, Enter and / by default, is not taken either: chat would stop opening while WackyBars is on;
	-- KeyUI read, Dec 8. It follows Key Bindings like the movement keys)
	local c = k and GetBindingAction(k) or ""
	if c == "OPENCHAT" or c == "OPENCHATSLASH" then
		say(GetBindingText(k) .. " opens chat, so it stays yours. Pick another key.")
		return
	end
	if k then
		-- (the key leaves every other button, also one on a bar that is off, or switching that bar on took it back; audit
		-- Nov 10)
		for _, o in ipairs(buttons) do
			if o ~= b and (effKey(o) == k or setTo(o) == k) then
				if defaultKey(o) then DB.keys[o.wb.id] = false else DB.keys[o.wb.id] = nil end
			end
		end
	end
	local def = defaultKey(b)
	if k == def then
		DB.keys[b.wb.id] = nil
	elseif not k then
		if def then DB.keys[b.wb.id] = false else DB.keys[b.wb.id] = nil end
	else
		DB.keys[b.wb.id] = k
	end
	apply()
	if hovered == b then showTip(b) end
end
edit:SetScript("OnUpdate", function()
	local over
	for _, b in ipairs(buttons) do
		if b:IsVisible() and b:IsMouseOver() then
			over = b
			break
		end
	end
	if over ~= hovered then
		hovered = over
		if over then
			editHl:ClearAllPoints()
			editHl:SetAllPoints(over)
			editHl:Show()
			showTip(over)
		else
			editHl:Hide()
			GameTooltip:Hide()
		end
	end
end)

-- Move bars: each bar shows a box with its name; drag a box to move that bar. Esc finishes. A dropped bar snaps the way Edit
-- Mode's frames do (magnetize, below), the grid being the game's Edit Mode grid (lines from the middle of the screen, its Grid
-- Spacing setting), drawn faint here. In the game's own Edit Mode the boxes come up too, and snap when its Snap is on and its grid shows.
local movers = {}
local inBlizzardEditMode = false
local moveFrame = CreateFrame("Frame", "WackyBarsMove", UIParent)
moveFrame:SetAllPoints(UIParent)
moveFrame:SetFrameStrata("DIALOG")
moveFrame:Hide()
-- The grid spacing in UIParent units.
local function gridSpacing()
	local em = _G.EditModeManagerFrame
	local sp
	if em and em.GetAccountSettingValue and Enum and Enum.EditModeAccountSetting and Enum.EditModeAccountSetting.GridSpacing then
		local ok, v = pcall(em.GetAccountSettingValue, em, Enum.EditModeAccountSetting.GridSpacing)
		if ok and type(v) == "number" and v >= 10 then sp = v end
	end
	sp = sp or 40
	local grid = em and type(em.Grid) == "table" and em.Grid
	if grid and grid.GetEffectiveScale and (grid:GetEffectiveScale() or 0) > 0 then
		sp = sp * grid:GetEffectiveScale() / UIParent:GetEffectiveScale()
	end
	return sp
end
local gridLines = {}
local function drawGrid()
	for _, l in ipairs(gridLines) do l:Hide() end
	if inBlizzardEditMode or (DB and DB.noSnap) then return end
	local sp = gridSpacing()
	local w, h = UIParent:GetWidth(), UIParent:GetHeight()
	local n = 0
	local function line(vertical, off)
		n = n + 1
		local t = gridLines[n]
		if not t then
			t = moveFrame:CreateTexture(nil, "BACKGROUND")
			gridLines[n] = t
		end
		t:ClearAllPoints()
		if vertical then
			t:SetSize(1, h)
			t:SetPoint("CENTER", UIParent, "CENTER", off, 0)
		else
			t:SetSize(w, 1)
			t:SetPoint("CENTER", UIParent, "CENTER", 0, off)
		end
		t:SetColorTexture(1, 1, 1, off == 0 and 0.35 or 0.12)
		t:Show()
	end
	for i = 0, math.floor(w / 2 / sp) do
		line(true, i * sp)
		if i > 0 then line(true, -i * sp) end
	end
	for i = 0, math.floor(h / 2 / sp) do
		line(false, i * sp)
		if i > 0 then line(false, -i * sp) end
	end
end
-- Whether a dropped bar snaps: in the game's Edit Mode when its Snap is on and its grid shows, else unless switched off.
local function snapOn()
	if inBlizzardEditMode then
		local em = _G.EditModeManagerFrame
		local ok, on = pcall(function() return em:IsSnapEnabled() end) -- (as the game: Snap alone; the grid only adds lines)
		return ok and on and true or false
	end
	return not DB.noSnap
end
-- Snapping, the game's Edit Mode rules (EditModeMagnetismManager, Blizzard_EditMode/Shared/EditModeUtil.lua), so a
-- WackyBars bar lands the way a game bar does (his ask, Nov 10: "they arent 1:1"). On drop, only within 8 pixels:
-- - the screen: a side to the same side, the middle to the middle, a side to the middle; and a grid line (its sides or its
--   middle), only when the grid shows;
-- - another bar: only one beside it (they overlap up and down) or above or below it (they overlap side to side), and only
--   edge to edge: your left to its right, your top to its bottom. Never lining up with a bar elsewhere on the screen.
-- - a corner (yours on its corner, beside or above it, not diagonal) within 8 * 1.4 wins over everything: both ways at once.
-- - else the screen or grid both ways, but next to a bar only the nearer of the two ways (the other stays as dropped).
-- While you drag, lines show where it will snap. The other bars: the other WackyBars bars and the game's that show (their
-- Edit Mode box, as the game measures them). Not copied: a game bar snapped to another moves with it later; WackyBars bars
-- keep their own place.
local MAGNET = 8
local GAME_BAR_FRAMES = { "MainActionBar", "MultiBarBottomLeft", "MultiBarBottomRight", "MultiBarRight", "MultiBarLeft",
	"MultiBar5", "MultiBar6", "MultiBar7", "PetActionBar", "StanceBar" }
local function sidesUI(f)
	local l, b, w, h = f:GetRect()
	if not (l and b and w and h) then return nil end
	local k = f:GetEffectiveScale() / UIParent:GetEffectiveScale()
	-- (where the bar really is: without QuietHUD's pixel shift, or a nudge, a resize or a snap saved the shift into its
	-- place, a few pixels more each time; audit Nov 10. While Move bars is open QuietHUD pauses the shift anyway.)
	local dx, dy = 0, 0
	if QuietHUD_ShiftOffset then
		local ok, x, y = pcall(QuietHUD_ShiftOffset, f)
		if ok and type(x) == "number" and type(y) == "number" then dx, dy = x, y end
	end
	return l * k - dx, (l + w) * k - dx, b * k - dy, (b + h) * k - dy, k
end
local function gridShown()
	if inBlizzardEditMode then
		local em = _G.EditModeManagerFrame
		local ok, shown = pcall(function() return type(em.Grid) == "table" and em.Grid:IsShown() end)
		return ok and shown
	end
	return not DB.noSnap
end
local function placeBar(bar, left, top, k)
	local f = bar.frame
	f:ClearAllPoints()
	f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left / k, top / k)
	DB.pos[bar.id] = { "TOPLEFT", "BOTTOMLEFT", left / k, top / k }
end
-- The screen and the grid, one way (vertical: the x way). The nearest, in range or not (checked after).
local function screenSnap(lo, hi, size)
	local mid = (lo + hi) / 2
	local best
	local function try(src, target)
		local d = math.abs(target - src)
		if not best or d < best.dist then best = { dist = d, delta = target - src, pos = target, screen = true } end
	end
	try(lo, 0) try(hi, size) try(mid, size / 2) try(lo, size / 2) try(hi, size / 2)
	if gridShown() then
		local sp = gridSpacing()
		for i = 1, math.floor(size / 2 / sp) do
			for _, g in ipairs({ size / 2 + i * sp, size / 2 - i * sp }) do
				try(lo, g) try(hi, g) try(mid, g)
			end
		end
	end
	return best
end
-- Where a dropped bar goes: dx, dy and the lines to show (x = a vertical line there, y = a horizontal one), or nil.
local function snapPlan(bar)
	local L, R, B, T, k = sidesUI(bar.frame)
	if not L then return nil end
	local range = MAGNET / UIParent:GetEffectiveScale()
	local h = screenSnap(L, R, UIParent:GetWidth())
	local v = screenSnap(B, T, UIParent:GetHeight())
	if h and h.dist > range then h = nil end
	if v and v.dist > range then v = nil end
	local others = {}
	for _, o in ipairs(wbBars) do
		if o ~= bar and o.frame:IsVisible() then others[#others + 1] = { sidesUI(o.frame) } end
	end
	for _, n in ipairs(GAME_BAR_FRAMES) do
		local f = _G[n]
		if f and f.IsVisible and f:IsVisible() then
			local box = (type(f.Selection) == "table" and f.Selection.GetRect and f.Selection:GetRect()) and f.Selection or f
			others[#others + 1] = { sidesUI(box) }
		end
	end
	local hFrame, vFrame
	for _, o in ipairs(others) do
		local l2, r2, b2, t2 = o[1], o[2], o[3], o[4]
		if l2 then
			-- beside it (overlapping up and down): your side to its side
			if T >= b2 and B <= t2 and (r2 < L or l2 > R) then
				local d, pos = (r2 < L) and (L - r2) or (l2 - R), (r2 < L) and r2 or l2
				if d <= range then
					local c = { dist = d, delta = (r2 < L) and (r2 - L) or (l2 - R), pos = pos, rect = o }
					if not h or d < h.dist then h = c end
					if not hFrame or d < hFrame.dist then hFrame = c end
				end
			end
			-- above or below it (overlapping side to side): your top to its bottom, your bottom to its top
			if R >= l2 and L <= r2 and (b2 > T or t2 < B) then
				local d, pos = (b2 > T) and (b2 - T) or (B - t2), (b2 > T) and b2 or t2
				if d <= range then
					local c = { dist = d, delta = (b2 > T) and (b2 - T) or (t2 - B), pos = pos, rect = o }
					if not v or d < v.dist then v = c end
					if not vFrame or d < vFrame.dist then vFrame = c end
				end
			end
		end
	end
	-- corners: of the nearest bar beside and the nearest above or below, the nearest corner pair, not diagonal
	local corner
	local mine = { TOPLEFT = { L, T }, TOPRIGHT = { R, T }, BOTTOMLEFT = { L, B }, BOTTOMRIGHT = { R, B } }
	local DIAGONAL = { TOPLEFT = "BOTTOMRIGHT", TOPRIGHT = "BOTTOMLEFT", BOTTOMLEFT = "TOPRIGHT", BOTTOMRIGHT = "TOPLEFT" }
	for _, c in ipairs({ hFrame or false, vFrame or false }) do
		if c then
			local o = c.rect
			local theirs = { TOPLEFT = { o[1], o[4] }, TOPRIGHT = { o[2], o[4] }, BOTTOMLEFT = { o[1], o[3] }, BOTTOMRIGHT = { o[2], o[3] } }
			for mn, mp in pairs(mine) do
				for tn, tp in pairs(theirs) do
					if DIAGONAL[mn] ~= tn then
						local dx, dy = tp[1] - mp[1], tp[2] - mp[2]
						local sq = dx * dx + dy * dy
						if sq <= 2 * MAGNET * MAGNET and (not corner or sq < corner.sq) then -- (Blizzard: a fixed 128, UI units)
							corner = { sq = sq, dx = dx, dy = dy, x = tp[1], y = tp[2] }
						end
					end
				end
			end
		end
	end
	if corner then return corner.dx, corner.dy, corner.x, corner.y, L, T, k end
	if h and v and h.screen and v.screen then return h.delta, v.delta, h.pos, v.pos, L, T, k end
	if h and (not v or h.dist < v.dist) then return h.delta, 0, h.pos, nil, L, T, k end
	if v then return 0, v.delta, nil, v.pos, L, T, k end
	return nil
end
local function magnetize(bar)
	local dx, dy, _, _, L, T, k = snapPlan(bar)
	if not dx then return false end
	placeBar(bar, L + dx, T + dy, k)
	return true
end
-- The lines while you drag (the game shows them too): where the bar will snap if dropped now.
local previewLines = {}
local function preview(bar)
	local x, y
	if bar and snapOn() then
		local _
		_, _, x, y = snapPlan(bar)
	end
	for i, pos in ipairs({ x or false, y or false }) do
		local t = previewLines[i]
		if not t then
			t = moveFrame:CreateTexture(nil, "OVERLAY")
			t:SetColorTexture(1, 0.82, 0, 0.9)
			previewLines[i] = t
		end
		t:ClearAllPoints()
		if pos and i == 1 then
			t:SetSize(1.5, UIParent:GetHeight())
			t:SetPoint("BOTTOM", UIParent, "BOTTOMLEFT", pos, 0)
		elseif pos then
			t:SetSize(UIParent:GetWidth(), 1.5)
			t:SetPoint("LEFT", UIParent, "BOTTOMLEFT", 0, pos)
		end
		t:SetShown(pos and true or false)
	end
end
-- Arrow keys move the selected bar 1 pixel, 10 with Shift (as in the game's Edit Mode).
local function nudge(bar, dx, dy)
	local L, _, _, T, k = sidesUI(bar.frame)
	if L then placeBar(bar, L + dx, T + dy, k) end
end
local selected
local dragging -- (the bar being dragged, if one is)
-- The picked bar's size, like Edit Mode's Icon Size for one frame: a slider from 50% to 200% in steps of 5 (and - / +),
-- shown while a WackyBars bar is picked in Move bars. The bar's top left corner stays where it is.
local sizePanel = CreateFrame("Frame", "WackyBarsSize", moveFrame)
sizePanel:SetSize(330, 62)
sizePanel:SetPoint("TOP", moveFrame, "TOP", 0, -150)
sizePanel:SetFrameStrata("DIALOG")
sizePanel:EnableMouse(true)
sizePanel:Hide()
local sizeBg = sizePanel:CreateTexture(nil, "BACKGROUND")
sizeBg:SetAllPoints()
sizeBg:SetColorTexture(0, 0, 0, 0.75)
local sizeText = sizePanel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
sizeText:SetPoint("TOP", sizePanel, "TOP", 0, -8)
local slider = CreateFrame("Slider", "WackyBarsSizeSlider", sizePanel)
slider:SetOrientation("HORIZONTAL")
slider:SetSize(220, 16)
slider:SetPoint("BOTTOM", sizePanel, "BOTTOM", 0, 12)
slider:SetMinMaxValues(0.5, 2)
slider:SetValueStep(0.05)
if slider.SetObeyStepOnDrag then slider:SetObeyStepOnDrag(true) end
slider:SetThumbTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")
local track = slider:CreateTexture(nil, "BACKGROUND")
track:SetColorTexture(1, 1, 1, 0.25)
track:SetHeight(4)
track:SetPoint("LEFT", slider, "LEFT")
track:SetPoint("RIGHT", slider, "RIGHT")
local SIZE_MIN, SIZE_MAX = 0.5, 2
-- A bar's new size, its top left corner kept where it is (that place is saved, also for a bar never moved).
sizeBar = function(bar, v)
	local L, _, _, T = sidesUI(bar.frame)
	DB.sizes[bar.id] = (v ~= 1) and v or nil
	bar.frame:SetScale(v)
	if L then placeBar(bar, L, T, bar.frame:GetEffectiveScale() / UIParent:GetEffectiveScale()) end -- (also a bar never moved: it slid)
end
local function resize(bar, v)
	if not bar or InCombatLockdown() then return end
	v = math.max(SIZE_MIN, math.min(SIZE_MAX, math.floor(v * 20 + 0.5) / 20))
	sizeBar(bar, v)
	sizeText:SetText(("%s: %d%%"):format(bar.name, math.floor(v * 100 + 0.5)))
end
local settingSlider = false
slider:SetScript("OnValueChanged", function(_, v)
	if not settingSlider and selected then resize(selected, v) end
end)
for i, d in ipairs({ -0.05, 0.05 }) do
	local b = CreateFrame("Button", nil, sizePanel, "UIPanelButtonTemplate")
	b:SetSize(26, 20)
	b:SetPoint(i == 1 and "RIGHT" or "LEFT", slider, i == 1 and "LEFT" or "RIGHT", i == 1 and -6 or 6, 0)
	b:SetText(i == 1 and "-" or "+")
	b:SetScript("OnClick", function()
		if not selected then return end
		local v = math.max(SIZE_MIN, math.min(SIZE_MAX, sizeOf(selected) + d))
		settingSlider = true
		slider:SetValue(v)
		settingSlider = false
		resize(selected, v)
	end)
end
local function select(bar)
	selected = bar
	if bar then
		settingSlider = true
		slider:SetValue(sizeOf(bar))
		settingSlider = false
		sizeText:SetText(("%s: %d%%"):format(bar.name, math.floor(sizeOf(bar) * 100 + 0.5)))
	end
	sizePanel:SetShown(bar and true or false)
	for b, m in pairs(movers) do
		if b == bar then
			m.bg:SetColorTexture(1, 0.82, 0, 0.45)
			m.label:SetTextColor(1, 1, 1)
		else
			m.bg:SetColorTexture(0.2, 0.5, 1, 0.35)
			m.label:SetTextColor(1, 0.82, 0)
		end
	end
end
local moveTip = moveFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
moveTip:SetPoint("TOP", moveFrame, "TOP", 0, -120)
moveTip:SetText("WackyBars: move bars. Drag a bar to move it; click one to size it, or use the arrow keys (Shift: 10). Esc to finish.")
for i, bar in ipairs(wbBars) do
	local m = CreateFrame("Frame", "WackyBarsMove" .. bar.id, moveFrame)
	m:SetFrameStrata("DIALOG")
	m:SetFrameLevel(moveFrame:GetFrameLevel() + i) -- (later bars on top: where two overlap you grab the one you see)
	m:EnableMouse(true)
	m:RegisterForDrag("LeftButton")
	m.bg = m:CreateTexture(nil, "BACKGROUND")
	m.bg:SetAllPoints()
	m.bg:SetColorTexture(0.2, 0.5, 1, 0.35)
	m.label = m:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	m.label:SetPoint("CENTER")
	m.label:SetText(bar.name)
	m:SetScript("OnMouseDown", function() select(bar) end)
	m:SetScript("OnDragStart", function()
		if InCombatLockdown() then return end
		select(bar)
		bar.frame:StartMoving()
		dragging = bar
		m:SetScript("OnUpdate", function() preview(bar) end) -- (only while dragging)
	end)
	m:SetScript("OnDragStop", function()
		m:SetScript("OnUpdate", nil)
		preview(nil)
		if dragging ~= bar then return end -- (already stopped: Move bars was closed mid drag)
		dragging = nil
		bar.frame:StopMovingOrSizing()
		if bar.frame.SetUserPlaced then bar.frame:SetUserPlaced(false) end
		if not (snapOn() and magnetize(bar)) then
			local p, _, rp, x, y = bar.frame:GetPoint(1)
			if p then DB.pos[bar.id] = { p, rp, x, y } end
		end
	end)
	movers[bar] = m
end

-- A drag cut short (Esc, a fight starting, the game's Edit Mode closing): the bar stops where it is and keeps that place,
-- and the drag's lines go (audit Nov 10). A fight's first moment still allows it (PLAYER_REGEN_DISABLED comes first).
local function stopDrag()
	local bar = dragging
	if not bar then return end
	dragging = nil
	movers[bar]:SetScript("OnUpdate", nil)
	preview(nil)
	if InCombatLockdown() then return end
	bar.frame:StopMovingOrSizing()
	if bar.frame.SetUserPlaced then bar.frame:SetUserPlaced(false) end
	local p, _, rp, x, y = bar.frame:GetPoint(1)
	if p then DB.pos[bar.id] = { p, rp, x, y } end
end
refreshMovers = function()
	for b, m in pairs(movers) do m:SetShown(barOn(b)) end
end
local function stopModes()
	stopDrag()
	local wasEditing = editing
	editing, moving = false, false
	selected = nil
	edit:Hide()
	moveFrame:Hide()
	editHl:Hide()
	hovered = nil
	GameTooltip:Hide()
	showFull(false)
	if QuietHUD_ShiftPause then pcall(QuietHUD_ShiftPause, false) end -- (QuietHUD's pixel shift goes on again)
	if wasEditing then apply() end
	runHooks(ns.wb and ns.wb.modeHooks)
end
local function startEdit()
	if InCombatLockdown() then
		say("not in a fight.")
		return
	end
	stopModes()
	editing = true
	showFull(true)
	apply()
	edit:Show()
	edit:EnableKeyboard(true)
	edit:EnableMouse(true)
	edit:EnableMouseWheel(true)
end
local function startMove()
	if InCombatLockdown() then
		say("not in a fight.")
		return
	end
	stopModes()
	moving = true
	-- (QuietHUD's pixel shift puts the bars back at their places while you move them, as in Edit Mode: what you drop,
	-- nudge or resize is never a shifted place; audit Nov 10)
	if QuietHUD_ShiftPause then pcall(QuietHUD_ShiftPause, true) end
	showFull(true)
	for bar, m in pairs(movers) do
		m:ClearAllPoints()
		m:SetAllPoints(bar.frame)
		m:SetShown(barOn(bar))
	end
	select(nil)
	moveFrame:Show()
	moveFrame:EnableKeyboard(true) -- (arrow keys for the selected bar; in the game's Edit Mode, Esc stays the game's)
	drawGrid()
	moveTip:SetShown(not inBlizzardEditMode)
	runHooks(ns.wb and ns.wb.modeHooks) -- (Hold.lua: the Hypershift bar shows while you move it)
end
-- The game's Edit Mode: our boxes come up with it and go with it.
local function hookBlizzardEditMode()
	local em = _G.EditModeManagerFrame
	if not em or em.wbHooked or not em.HookScript then return end
	em.wbHooked = true
	em:HookScript("OnShow", function()
		if InCombatLockdown() then return end
		inBlizzardEditMode = true
		startMove()
	end)
	em:HookScript("OnHide", function()
		inBlizzardEditMode = false
		if moving then stopModes() end
	end)
	-- picking one of the game's frames there drops the WackyBars selection (so the arrow keys move that one)
	if type(em.SelectSystem) == "function" then
		hooksecurefunc(em, "SelectSystem", function() if selected then select(nil) end end)
	end
end
edit:SetScript("OnKeyDown", function(self, key)
	if key == "ESCAPE" then
		self:SetPropagateKeyboardInput(false)
		if hovered then setKey(hovered, false) else stopModes() end
		return
	end
	if MOD_KEYS[key] or not hovered then
		self:SetPropagateKeyboardInput(true)
		return
	end
	self:SetPropagateKeyboardInput(false)
	setKey(hovered, withMods(key))
end)
edit:SetScript("OnMouseDown", function(_, button)
	if button == "RightButton" and hovered and not InCombatLockdown() then
		local b = hovered
		DB.hidden[b.wb.id] = not DB.hidden[b.wb.id] or nil
		port()
		apply()
		showTip(b)
		return
	end
	-- (any mouse button past the right one: middle is BUTTON3, side buttons Button4 and up are BUTTON4 and up, so a mouse
	-- with more of them works too (KeyUI read, Dec 8); left and right click stay clicks)
	local n = button == "MiddleButton" and 3 or tonumber((button or ""):match("^Button(%d+)$"))
	if n and n >= 3 and hovered then setKey(hovered, withMods("BUTTON" .. n)) end
end)
edit:SetScript("OnMouseWheel", function(_, delta)
	if hovered then setKey(hovered, withMods(delta > 0 and "MOUSEWHEELUP" or "MOUSEWHEELDOWN")) end
end)
local ARROWS = { UP = { 0, 1 }, DOWN = { 0, -1 }, LEFT = { -1, 0 }, RIGHT = { 1, 0 } }
moveFrame:SetScript("OnKeyDown", function(self, key)
	local a = ARROWS[key]
	if a and selected and not InCombatLockdown() then
		self:SetPropagateKeyboardInput(false)
		local step = IsShiftKeyDown() and 10 or 1
		nudge(selected, a[1] * step, a[2] * step)
	elseif key == "ESCAPE" and not inBlizzardEditMode then
		self:SetPropagateKeyboardInput(false)
		stopModes()
	else
		self:SetPropagateKeyboardInput(true)
	end
end)

function WackyBars_ToggleEdit()
	if editing then stopModes() else startEdit() end
end
function WackyBars_ToggleMove()
	if moving then stopModes() else startMove() end
end

-- The options window, four tabs along the top as in QuietHUD's window (his "we might have to make wbars menu better now",
-- Nov 26: the one page had grown to about 885 high, taller than the game's screen at the default UI scale). Since Dec 8
-- (his "its a bit confusing and random") each tab answers one question: Bars (which bars show and when: Keyboard, Mouse and
-- Only while held over a row per bar, the Focus bars, Snap, Profiles), Keys (which buttons the bars have and what the keys
-- do: Caps Lock button, edges, wheel click, stagger, the movement keys, Focus keys, the pet bar), Look, and Alerts (the
-- flashes, a grey line each saying when it lights up). Move bars, Edit keys and Reset places sit under every tab.
-- toggleOptions(tab) opens the window on that tab (/wbars keys); the old words go where their things are now.
local options
local function toggleOptions(tab)
	local OLD_TABS = { held = "bars", looks = "look", extras = "alerts" }
	if not options then
		local ok, w = pcall(CreateFrame, "Frame", "WackyBarsOptions", UIParent, "ButtonFrameTemplate")
		local framed = ok and w and w.SetTitle and type(w.Inset) == "table"
		if ok and w and not framed then w:Hide() end
		options = framed and w or CreateFrame("Frame", "WackyBarsOptions", UIParent)
		options:SetSize(400, 300) -- (as wide as the longest label and the tabs, as tall as the tallest page: set below)
		options:SetPoint("CENTER")
		options:SetFrameStrata("DIALOG")
		options:SetClampedToScreen(true)
		options:SetMovable(true)
		options:EnableMouse(true)
		options:RegisterForDrag("LeftButton")
		options:SetScript("OnDragStart", options.StartMoving)
		options:SetScript("OnDragStop", options.StopMovingOrSizing)
		if UISpecialFrames then table.insert(UISpecialFrames, "WackyBarsOptions") end
		if framed then
			options:SetTitle("WackyBars")
			if options.SetPortraitToAsset then pcall(options.SetPortraitToAsset, options, "Interface\\AddOns\\WackyBars\\icon") end -- (its own icon, as QuietHUD does)
		else
			local bg = options:CreateTexture(nil, "BACKGROUND")
			bg:SetAllPoints()
			bg:SetColorTexture(0.05, 0.05, 0.05, 0.92)
			local title = options:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
			title:SetPoint("TOP", 0, -10)
			title:SetText("WackyBars")
			local close = CreateFrame("Button", nil, options, "UIPanelCloseButton")
			close:SetPoint("TOPRIGHT", 2, 2)
		end
		-- A page per tab: a frame over the whole window that holds that tab's boxes, so showing a tab is showing its page.
		-- The helpers below build into `page`, at places counted from the window's top left; low is how far down each
		-- page reaches (the tallest one sets the window's height).
		local TABS = { { "bars", "Bars" }, { "keys", "Keys" }, { "look", "Look" }, { "alerts", "Alerts" } }
		local pages, low, page = {}, {}, nil
		for _, t in ipairs(TABS) do
			local p = CreateFrame("Frame", nil, options)
			p:SetAllPoints()
			pages[t[1]] = p
		end
		local controls = {}
		-- (the window is as wide as its longest box label or line: his "probably fix width", Nov 11, when Ready shine's and
		-- Interrupt nudge's ran out of it)
		local widest = 400
		local function text(x, y, s, font)
			local t = page:CreateFontString(nil, "OVERLAY", font or "GameFontNormal")
			t:SetPoint("TOPLEFT", x, y)
			t:SetText(s)
			low[page] = math.min(low[page] or 0, y - 14)
			local tw = t:GetStringWidth()
			if page ~= options and type(tw) == "number" then widest = math.max(widest, x + tw + 24) end
			return t
		end
		local function check(x, y, label, get, set)
			local c = CreateFrame("CheckButton", nil, page, "UICheckButtonTemplate")
			c:SetPoint("TOPLEFT", x, y)
			low[page] = math.min(low[page] or 0, y - 32)
			local t = page:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
			t:SetPoint("LEFT", c, "RIGHT", 2, 0)
			t:SetText(label)
			local cw, tw = c:GetWidth(), t:GetStringWidth()
			if type(cw) == "number" and type(tw) == "number" then widest = math.max(widest, x + cw + 2 + tw + 24) end
			c:SetScript("OnClick", function(self)
				if InCombatLockdown() then
					self:SetChecked(get())
					say("after the fight.")
					return
				end
				set(not get())
				port() -- (a bar switched off gives its empty spare slots back)
				apply()
			end)
			controls[#controls + 1] = function() c:SetChecked(get() and true or false) end
			return c, t
		end
		local function button(x, y, width, label, fn)
			local b = CreateFrame("Button", nil, page, "UIPanelButtonTemplate")
			b:SetSize(width, 24)
			b:SetPoint("TOPLEFT", x, y)
			low[page] = math.min(low[page] or 0, y - 24)
			b:SetText(label)
			b:SetScript("OnClick", function(self) fn(self) end)
			return b
		end

		-- BARS: which bars show and when. A box per bar, keyboard and mouse side by side, a row per modifier and one for
		-- Hypershift; the Only while held column holds Hold.lua's boxes (their rows name the grid rows they sit on: r.grid,
		-- with a grey word after the box, r.gridNote; hovering one shows its row's whole label). Then the feature files' Bars
		-- rows (the Focus bars), Snap, Profiles. How they fade, show on mouse over or in a fight is set in QuietHUD.
		page = pages.bars
		local function barById(id)
			for _, bar in ipairs(wbBars) do if bar.id == id then return bar end end
		end
		local function barBox(x, y, id, name)
			local bar = barById(id)
			if bar then check(x, y, name or "", function() return barOn(bar) end, function(v) DB.off[bar.id] = (not v) or nil end) end
		end
		local heldRows = {}
		for _, r in ipairs(ns.wb and ns.wb.optionRows or {}) do
			for _, id in ipairs(r.grid or {}) do heldRows[id] = r end
		end
		local function heldBox(y, id)
			local r = heldRows[id]
			if not r then return end
			local c = check(332, y, "", r.get, r.set)
			c:SetScript("OnEnter", function(self)
				GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
				GameTooltip:SetText(r.label)
				GameTooltip:Show()
			end)
			c:SetScript("OnLeave", function() GameTooltip:Hide() end)
			local note = r.gridNote and r.gridNote[id]
			if note then text(362, y - 8, note, "GameFontDisableSmall") end
		end
		text(140, -72, "Keyboard", "GameFontHighlightSmall")
		text(246, -72, "Mouse", "GameFontHighlightSmall")
		local heldHead = text(300, -72, "Only while held", "GameFontHighlightSmall")
		heldHead:ClearAllPoints()
		heldHead:SetPoint("TOP", page, "TOPLEFT", 345, -72) -- (centred over its boxes)
		for i, L in ipairs(LAYERS) do
			local y = -84 - (i - 1) * 26
			text(24, y - 6, L.mod == "" and "Plain" or L.id, "GameFontHighlight")
			barBox(150, y, L.id)
			barBox(246, y, "Mouse" .. L.id)
			heldBox(y, L.id)
		end
		local below = -84 - #LAYERS * 26
		text(24, below - 6, "Hypershift", "GameFontHighlight")
		barBox(246, below, "MouseHyper")
		heldBox(below, "Hyper")

		-- KEYS: which buttons the bars have (the Caps Lock key's own two-wide button per keyboard bar, unticked: gone from
		-- that bar and its row closes up; the edge and wheel click buttons; the stagger), then the movement keys (which keys,
		-- how strong their arrows are, and Jobs.lua's box about them), then the feature files' Keys rows (Focus keys) and the
		-- pet bar.
		page = pages.keys
		text(24, -76, "Caps Lock button on", "GameFontHighlight")
		for i, L in ipairs(LAYERS) do
			check(160 + (i - 1) * 64, -70, L.mod == "" and "Plain" or L.id, function() return not (DB.noCaps and DB.noCaps[L.id]) end,
				function(v)
					DB.noCaps = DB.noCaps or {}
					DB.noCaps[L.id] = (not v) or nil
					if not next(DB.noCaps) then DB.noCaps = nil end
				end)
		end
		check(20, -100, "Edge buttons (E1, E2)", function() return not DB.noEdges end,
			function(v) DB.noEdges = (not v) or nil end)
		check(200, -100, "Wheel click button", function() return not DB.noWheel end,
			function(v) DB.noWheel = (not v) or nil end)
		check(20, -126, "Staggered keyboard rows", function() return DB.stagger end, function(v) DB.stagger = v or nil end)
		text(20, -166, "Movement keys")
		-- Which keys: one button cycles Key Bindings, WASD, ESDF (three states, so not boxes)
		text(24, -190, "Which keys", "GameFontHighlight")
		local MOVE_MODES = { false, "WASD", "ESDF" }
		local moveCycle = button(150, -184, 160, "", function()
			if InCombatLockdown() then say("after the fight.") return end
			local at = 1
			for i, m in ipairs(MOVE_MODES) do if (DB.moveKeys or false) == m then at = i end end
			DB.moveKeys = MOVE_MODES[at % #MOVE_MODES + 1] or nil
			port()
			apply()
		end)
		controls[#controls + 1] = function() moveCycle:SetText(DB.moveKeys or "From Key Bindings") end
		-- Arrows: how strong the movement arrows are (his ask, Nov 10: "make that an option we can change"); one button cycles
		-- the steps, 30% the default. QuietHUD's fade multiplies on top (30% at his 0.6 Shown is 18% on screen).
		text(24, -218, "Arrows", "GameFontHighlight")
		local ARROW_STEPS = { 0.2, 0.3, 0.5, 0.7, 1 }
		local arrowCycle = button(150, -212, 160, "", function()
			local at = 2
			for i, v in ipairs(ARROW_STEPS) do if math.abs((DB.arrowAlpha or 0.3) - v) < 0.01 then at = i end end
			local v = ARROW_STEPS[at % #ARROW_STEPS + 1]
			DB.arrowAlpha = (v ~= 0.3) and v or nil
			matchLook()
			if refreshOptions then refreshOptions() end
		end)
		controls[#controls + 1] = function()
			arrowCycle:SetText(("%d%%"):format(math.floor((DB.arrowAlpha or 0.3) * 100 + 0.5)))
		end

		-- LOOK: the look, the bar art, the labels; then where fading lives (QuietHUD).
		page = pages.look
		-- Look: Default (your Action Bar 1's, BetterBlizzFrames' dark with it) or a colour look (the look block above). Six looks
		-- are too many to step through one click at a time, so the button opens a short list, the game's own menu: any look in
		-- two clicks, Default always on top (idea 8, decided by the commandments: clear, most intuitive). Without that menu it
		-- steps through them.
		text(24, -76, "Look", "GameFontHighlight")
		local function setLook(id)
			DB.look = id
			matchLook()
			if refreshOptions then refreshOptions() end -- (its label: it kept the old look's name; audit Nov 10)
		end
		local function lookMenu(_, root)
			root:CreateRadio("Default", function() return not lookOf() end, function() setLook(nil) end)
			for _, L in ipairs(LOOKS) do
				root:CreateRadio(L.hint and (L.name .. " (" .. L.hint .. ")") or L.name, function() return lookOf() == L end,
					function() setLook(L.id) end)
			end
			-- glass (idea 3) and the drift (idea 4): one box each for every colour look rather than each look twice; greyed
			-- while Default is picked (kept for when a colour look comes back)
			if root.CreateDivider then root:CreateDivider() end
			for _, box in ipairs({ { "Glass behind each bar", "glass" }, { "Colours drift along the bars", "drift" } }) do
				local key = box[2]
				local e = root.CreateCheckbox and root:CreateCheckbox(box[1], function() return DB[key] end, function()
					DB[key] = (not DB[key]) or nil
					matchLook()
					if refreshOptions then refreshOptions() end
				end)
				if type(e) == "table" and e.SetEnabled then e:SetEnabled(function() return lookOf() ~= nil end) end
			end
		end
		local lookButton = button(150, -70, 210, "", function(self) -- (wider: "Purple to pink + glass + drift")
			if MenuUtil and MenuUtil.CreateContextMenu then
				MenuUtil.CreateContextMenu(self, lookMenu)
				return
			end
			local at = 0
			for i, L in ipairs(LOOKS) do if lookOf() == L then at = i end end
			setLook(LOOKS[at + 1] and LOOKS[at + 1].id or nil)
		end)
		controls[#controls + 1] = function()
			local L = lookOf()
			lookButton:SetText(L and (L.name .. (DB.glass and " + glass" or "") .. (DB.drift and " + drift" or "")) or "Default")
		end
		-- Bar art: the faint wing in empty buttons, as on Action Bar 1 with its bar art; off (the default) a plain dark slot, as
		-- on the game's other bars (his "any way to turn the bar art off in wbars?", Nov 10)
		check(20, -100, "Bar art (the faint wing in empty buttons)", function() return DB.barArt end,
			function(v) DB.barArt = v or nil end)
		check(20, -126, "Show the modifier in labels (sQ, cQ, aQ, h1)", function() return DB.mods end,
			function(v) DB.mods = v or nil end)
		-- The boxes the feature files add (ns.wb.optionRows, see ns.wb below), each on the tab it names (Alerts when it
		-- names none; an old tab word goes where its things are now), under its group's heading, with its grey hint line under
		-- it; a row marked last goes under the others of its tab, a row with a grid sits in the Bars grid instead (above). The
		-- row gets its box and label back (r.box, r.text: Profiles.lua makes its row out of them). Snap comes after the
		-- feature files' Bars rows, before Profiles.
		local at = { bars = low[pages.bars] or -70, keys = low[pages.keys] or -70, look = low[pages.look] or -70, alerts = -70 }
		local headed = { keys = "Movement keys" }
		local function addRow(r)
			local key = OLD_TABS[r.tab] or r.tab
			if not pages[key] then key = "alerts" end
			page = pages[key]
			local y = at[key]
			if r.group and r.group ~= headed[key] then
				if y < -70 then y = y - 12 end
				text(20, y, r.group)
				y = y - 18
				headed[key] = r.group
			end
			r.box, r.text = check(20, y, r.label, r.get, r.set)
			y = y - 26
			if r.hint then
				text(54, y - 2, r.hint, "GameFontDisableSmall")
				y = y - 14
			end
			at[key] = y
		end
		local rows = {}
		for _, r in ipairs(ns.wb and ns.wb.optionRows or {}) do
			if not r.grid then rows[#rows + 1] = r end
		end
		rows[#rows + 1] = { label = "Snap when moving bars (like Edit Mode)", tab = "bars",
			get = function() return not DB.noSnap end,
			set = function(v) DB.noSnap = (not v) or nil; if moving then drawGrid() end end }
		for pass = 1, 2 do
			for _, r in ipairs(rows) do
				if (r.last and 2 or 1) == pass then addRow(r) end
			end
		end
		-- (how each bar fades, shows on mouse over, with the whole HUD or lets clicks through: QuietHUD's Action bars page,
		-- where each row is named after the WackyBars bars on it; one place for all of it)
		page = pages.look
		text(24, at.look - 12, "How bars fade and show: QuietHUD (if installed), Action bars page.", "GameFontHighlightSmall")
		-- KEYS, under the feature files' rows: the pet bar (his "fine then make a button that does it", Nov 10 night: the
		-- demon that is out gets its missing abilities and commands back into its empty pet slots; ns.wb.fillPet, end of
		-- this file)
		page = pages.keys
		text(24, at.keys - 12, "Pet bar", "GameFontHighlight")
		button(150, at.keys - 6, 170, "Fill empty pet slots", function() if ns.wb.fillPet then ns.wb.fillPet() end end)

		-- The tabs, as QuietHUD's window has them: the game's top tabs after the portrait (plain buttons in the fallback
		-- window, the open one greyed out).
		local tabs, tabX = {}, 16
		local function showTab(key)
			if not pages[key] then key = TABS[1][1] end
			for i, t in ipairs(TABS) do
				pages[t[1]]:SetShown(t[1] == key)
				if options.numTabs then
					if t[1] == key then PanelTemplates_SetTab(options, i) end
				elseif tabs[i].SetEnabled then
					tabs[i]:SetEnabled(t[1] ~= key)
				end
			end
		end
		options.wbShowTab = showTab
		for i, t in ipairs(TABS) do
			local b
			if framed then
				b = CreateFrame("Button", nil, options, "PanelTopTabButtonTemplate")
				if i == 1 then b:SetPoint("TOPLEFT", 51, -28) end
			else
				b = CreateFrame("Button", nil, options, "UIPanelButtonTemplate")
				local bw = math.max(44, math.floor(#t[2] * 6.4 + 18))
				b:SetSize(bw, 22)
				b:SetPoint("TOPLEFT", tabX, -36)
				tabX = tabX + bw + 4
			end
			b:SetText(t[2])
			if framed and PanelTemplates_TabResize then PanelTemplates_TabResize(b, 0) end
			b:SetScript("OnClick", function() showTab(t[1]) end)
			tabs[i] = b
		end
		local tabsRight = tabX
		if framed and PanelTemplates_SetNumTabs then
			options.Tabs = tabs
			PanelTemplates_SetNumTabs(options, #tabs) -- (anchors each tab to the one before it, 3 apart)
			tabsRight = 51 + 3 * (#tabs - 1) + 7
			for _, b in ipairs(tabs) do tabsRight = tabsRight + (b:GetWidth() or 0) end
		end

		-- Under every tab: the size note, and Move bars, Edit keys and Reset places in the window's button bar (framed) or
		-- above the bottom edge (plain). The window is as wide as the longest label and the tabs, as tall as the tallest page.
		local tallest = 0
		for _, t in ipairs(TABS) do tallest = math.max(tallest, -(low[pages[t[1]]] or 0)) end
		-- (the plain window at least 424 wide: its three buttons side by side)
		options:SetSize(math.ceil(math.max(widest, tabsRight + 10, framed and 0 or 424)), math.ceil(tallest + (framed and 54 or 66)))
		page = options
		local note = text(24, 0, "Size: Move bars, click a bar (each bar its own, like Edit Mode)", "GameFontHighlightSmall")
		note:ClearAllPoints()
		note:SetPoint("BOTTOMLEFT", 24, framed and 34 or 46)
		local function foot(point, x, label, fn)
			local b = button(0, 0, 130, label, fn)
			b:SetSize(130, framed and 22 or 24)
			b:ClearAllPoints()
			b:SetPoint(point, x, framed and 4 or 14)
		end
		foot("BOTTOMLEFT", framed and 4 or 16, "Move bars", function() options:Hide() startMove() end)
		foot("BOTTOM", 0, "Edit keys", function() options:Hide() startEdit() end)
		foot("BOTTOMRIGHT", framed and -6 or -16, "Reset places", function()
			if InCombatLockdown() then say("after the fight.") return end
			DB.pos, DB.sizes = {}, {}
			apply()
		end)
		showTab(TABS[1][1])
		refreshOptions = function()
			if options and options:IsShown() then
				for _, f in ipairs(controls) do f() end
			end
		end
		options:SetScript("OnShow", refreshOptions)
		options:Hide()
	end
	if tab then -- (a tab's word: the window opens on it, or goes to it when it is open; the last tab stays for next time)
		options.wbShowTab(OLD_TABS[tab] or tab)
		if not options:IsShown() then options:Show() end
		refreshOptions()
	elseif options:IsShown() then
		options:Hide()
	else
		options:Show()
		refreshOptions()
	end
end
function WackyBars_ToggleOptions() toggleOptions() end
-- An entry under Esc, Options, AddOns: one button that opens the window above.
local function addSettingsEntry()
	if not (Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory) then return end
	local panel = CreateFrame("Frame")
	local title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	title:SetPoint("TOPLEFT", 16, -16)
	title:SetText("WackyBars")
	local note = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	note:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -8)
	note:SetText("Bars on and off, move bars, edit keys, size. Also /wbars in chat.")
	local open = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
	open:SetSize(200, 26)
	open:SetPoint("TOPLEFT", note, "BOTTOMLEFT", 0, -12)
	open:SetText("Open WackyBars")
	open:SetScript("OnClick", function()
		if SettingsPanel and SettingsPanel.Close then pcall(SettingsPanel.Close, SettingsPanel) end
		if not (_G.WackyBarsOptions and _G.WackyBarsOptions:IsShown()) then toggleOptions() end
	end)
	local category = Settings.RegisterCanvasLayoutCategory(panel, "WackyBars")
	Settings.RegisterAddOnCategory(category)
end
BINDING_HEADER_WACKYBARS = "WackyBars"
BINDING_NAME_WACKYBARS_OPTIONS = "Options"
BINDING_NAME_WACKYBARS_MOVE = "Move bars"
BINDING_NAME_WACKYBARS_EDIT = "Edit keys (hover a button, press the new key)"

-- When you press a key that goes through a game bar, its buttons here go down too.
local function pushed(cmd, state)
	for _, b in ipairs(byCmd[cmd] or {}) do
		-- (also a mirror given another key in Edit keys: its new key runs the same game command)
		if b:IsVisible() and effKey(b) and b.GetButtonState and b:GetButtonState() ~= state then
			b:SetButtonState(state)
		end
	end
end
if type(ActionButtonDown) == "function" then
	hooksecurefunc("ActionButtonDown", function(id) pushed("ACTIONBUTTON" .. tostring(id), "PUSHED") end)
	hooksecurefunc("ActionButtonUp", function(id) pushed("ACTIONBUTTON" .. tostring(id), "NORMAL") end)
end
if type(MultiActionButtonDown) == "function" then
	local function cmdOf(barName, id)
		local i = BAR_BY_FRAME[barName]
		return i and (BARS[i].cmd .. tostring(id))
	end
	hooksecurefunc("MultiActionButtonDown", function(barName, id) local c = cmdOf(barName, id) if c then pushed(c, "PUSHED") end end)
	hooksecurefunc("MultiActionButtonUp", function(barName, id) local c = cmdOf(barName, id) if c then pushed(c, "NORMAL") end end)
end

-- (Bartender4's order, StateBar.lua; the pager works out "possess")
local function pageDriver()
	return "[vehicleui][overridebar][possessbar][shapeshift] possess; [bonusbar:5] possess; [bar:2] 2; [bar:3] 3; "
		.. "[bar:4] 4; [bar:5] 5; [bar:6] 6; [bonusbar:1] 7; [bonusbar:2] 8; [bonusbar:3] 9; [bonusbar:4] 10; 1"
end

local started = false
local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("UPDATE_BINDINGS")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:RegisterEvent("PLAYER_REGEN_DISABLED")
events:RegisterEvent("CVAR_UPDATE") -- (Lock Action Bars switched in the options reaches the buttons at once)
local function onEvent(_, event, arg)
	if event == "ADDON_LOADED" and arg == ADDON then
		local fresh = type(WackyBarsCharDB) ~= "table"
		WackyBarsCharDB = fresh and {} or WackyBarsCharDB
		DB = WackyBarsCharDB
		-- (a new install or character: Shift and Ctrl bars always shown, the plain way; showing them only while held is his rule,
		-- a box in the options, Hold.lua. Nov 24: "i dont want my weird alt, ctrl, shift rules messing with them". Saved
		-- settings from before keep what they had.)
		-- (the Hypershift hold too, his Naga blue profile's End, since Dec 1: a new install keeps its End key and sees the
		-- Hypershift bar all the time; audit Nov 29)
		if fresh then DB.modsAlways, DB.hyperAlways = true, true end
		DB.noPeek = nil -- (the Alt boxes, Nov 10, moved to QuietHUD's Show with Alt column the same day)
		for _, k in ipairs({ "keys", "spare", "pos", "off", "hidden", "sizes" }) do
			if type(DB[k]) ~= "table" then DB[k] = {} end
		end
		-- the one size for all bars (before Nov 10, late) becomes each bar's size
		if type(DB.scale) == "number" then
			for _, bar in ipairs(wbBars) do DB.sizes[bar.id] = DB.scale end
			DB.scale = nil
		end
		-- Once, for the Nov 10 redesign (and a new character): the plain bars and Hypershift on, the Shift, Ctrl and Alt copies
		-- off. Gone from before: WackyBars' own mouse over and hide in a fight (QuietHUD's job now), Lite's four one-button
		-- bars and the game bars box (always hidden now).
		if (DB.v or 1) < 2 then
			for _, bar in ipairs(wbBars) do DB.off[bar.id] = (not DEFAULT_ON[bar.id]) or nil end
			DB.mouseover, DB.combatHide, DB.moved, DB.lite, DB.hideGame = nil, nil, nil, nil, nil
			DB.v = 2
		end
		-- Once, Dec 1: the Hypershift box switches the whole hold now, End too (Hold.lua). A setting saved with it unticked took
		-- End before, so it keeps End (hyperEnd) until the box is clicked.
		if DB.v < 3 then
			if not fresh and DB.hyperAlways then DB.hyperEnd = true end
			DB.v = 3
		end
		-- Every load: the spare slots, keys and hidden marks of buttons that no longer exist go (a spell in such a slot
		-- would otherwise keep it for nothing).
		local ids = {}
		for _, b in ipairs(buttons) do ids[b.wb.id] = true end
		for _, t in ipairs({ DB.spare, DB.keys, DB.hidden }) do
			for id in pairs(t) do if not ids[id] then t[id] = nil end end
		end
		-- (and a key on a Caps bar button: they take none, but Edit keys let one in before Dec 1, which broke every login;
		-- audit Nov 29)
		for _, b in ipairs(buttons) do if b.wb.bar.set.held then DB.keys[b.wb.id] = nil end end
		pcall(addSettingsEntry)
		pcall(hookBlizzardEditMode)
	elseif event == "PLAYER_ENTERING_WORLD" then
		if not DB or started then return end
		if InCombatLockdown() then
			pending = true
			return
		end
		started = true
		RegisterStateDriver(pager, "page", pageDriver())
		port()
		apply()
		hookLook()
		C_Timer.After(2, matchLook)
		if not DB.told then
			DB.told = true
			summary()
			say("/wbars opens the options (bars on and off, move, edit keys, size).")
		end
	elseif event == "UPDATE_BINDINGS" then
		if not started or applying then return end
		if bindSig() ~= signature then
			port()
			apply()
		end
	elseif event == "CVAR_UPDATE" then
		if started and arg and tostring(arg):lower() == "lockactionbars" then
			if InCombatLockdown() then pending = true else apply() end
		end
	elseif event == "PLAYER_REGEN_DISABLED" then
		if editing or moving then stopModes() end
		if options and options:IsShown() then options:Hide() end
	elseif event == "PLAYER_REGEN_ENABLED" then
		if not started and DB then
			onEvent(nil, "PLAYER_ENTERING_WORLD")
		elseif pending then
			apply()
		end
	end
end
events:SetScript("OnEvent", onEvent)

SLASH_WACKYBARS1, SLASH_WACKYBARS2 = "/wbars", "/wackybars"
SlashCmdList.WACKYBARS = function(msg)
	local cmd, rest = (msg or ""):lower():match("^(%S*)%s*(.-)$")
	if not DB then return end
	local extra = ns.wb and ns.wb.slash[cmd] -- (a word a feature file added)
	if extra then extra(rest) return end
	if cmd == "" or cmd == "options" then
		toggleOptions()
	elseif cmd == "bars" or cmd == "keys" or cmd == "look" or cmd == "alerts"
		or cmd == "held" or cmd == "looks" or cmd == "extras" then -- (the old words too: where their things are now)
		toggleOptions(cmd) -- (the options, on that tab)
	elseif cmd == "edit" then
		WackyBars_ToggleEdit()
	elseif cmd == "move" then
		WackyBars_ToggleMove()
	elseif cmd == "scale" then
		local n = tonumber(rest)
		if InCombatLockdown() then say("after the fight.") return end
		-- (each bar keeps its top left corner: before, the old places came back at the new size, off where they were)
		if n and n >= 0.5 and n <= 2 then -- (the same range as the size slider)
			for _, bar in ipairs(wbBars) do sizeBar(bar, n) end
		elseif rest == "" or rest == "auto" then
			for _, bar in ipairs(wbBars) do sizeBar(bar, 1) end
		else
			say("/wbars scale 0.5 to 2 sets every bar (1 = the size of your Action Bar 1 buttons), or /wbars scale auto")
			return
		end
		apply()
	elseif cmd == "stagger" then
		DB.stagger = not DB.stagger or nil
		apply()
		say(DB.stagger and "rows staggered like the keyboard." or "straight rows.")
	elseif cmd == "reset" then
		DB.keys, DB.pos, DB.sizes, DB.hidden = {}, {}, {}, {}
		if not InCombatLockdown() then port() end -- (a hidden button gets a slot again)
		apply()
		say("keys from edit cleared, hidden buttons back, places and size back to the default. Spells in spare slots kept.")
	elseif cmd == "status" then
		if not InCombatLockdown() then port() apply() end
		summary()
	elseif cmd == "drift" then
		say(driftReport())
	else
		local words = {}
		for w in pairs(ns.wb and ns.wb.slash or {}) do words[#words + 1] = w end
		table.sort(words)
		say("/wbars (options; bars, keys, look or alerts opens that tab), move, edit, scale <n|auto>, stagger, reset, status, drift"
			.. (#words > 0 and (", " .. table.concat(words, ", ")) or ""))
	end
end

-- For WackyBars' feature files, listed after this one in the TOC (the ideas he picked on Nov 10 night): what they may use
-- and where they plug in, so each lives in a file of its own instead of editing this one. optionRows: a box each in /wbars
-- ({ label, get, set }, set runs out of a fight, then the bars are applied again; also tab = "bars", "keys", "look" or
-- "alerts" (none: Alerts), group = the heading it sits under on that tab, hint = a grey line under it, such as the /wbars
-- word that sets what the box can't, last = true to sit under its tab's other rows; grid = { "Shift", ... } puts the box in
-- the Bars tab's Only while held column on those rows instead, gridNote = { [row] = a grey word after it }); slash: /wbars <word> = fn(rest);
-- lookHooks: after each look update; applyHooks: after each apply (out of a fight, everything in place); modeHooks: after
-- Move bars starts and after Move bars or Edit keys ends.
ns.wb = {
	buttons = buttons, bars = wbBars, db = function() return DB end, say = say,
	part = part, art = art, mix = mix, gradOn = gradOn, span = span, tint = tint, colourOne = colourOne,
	lookOf = lookOf, -- (the colour look picked, { id, name, from, to }, or nil for Default)
	effKey = effKey, hotkeyText = hotkeyText, matchLook = matchLook, apply = apply, barOn = barOn,
	editing = function() return editing end, moving = function() return moving end,
	optionRows = {}, slash = {}, lookHooks = {}, applyHooks = {}, modeHooks = {}, updateHooks = {},
	port = port, -- (Profiles.lua: a profile that switches bars on or off hands out spare slots as the bar boxes do)
}

-- Fill empty pet slots (his "fine then make a button that does it", Nov 10 night). Each demon keeps its own pet bar in the
-- game; his Imp's held only Phase Shift (the game's own data, read the same night: Voidwalker 9 of 10 slots, Imp 1), so its
-- spots on the Alt mouse bar stayed empty. The button (and /wbars fillpet) does what dragging from the spellbook's Pet tab
-- does, for the demon that is out: each ability and command in its spellbook that is not on its pet bar goes into an empty
-- slot. A command goes to the slot it has on your other demons (remembered whenever a demon is out: his Voidwalker has
-- Attack in 7, Follow in 8, Move To in 9), so it stays on the same key; the abilities go to the empty slots on your WackyBars
-- spots first, then the others. Nothing on the bar moves, and it says what went where and what did not fit. Out of a fight,
-- with nothing on the cursor. Cost: the remembering reads ten slots a second after the pet bar changes; nothing else runs.
;(function()
	local TOKENS = { "PET_ACTION_ATTACK", "PET_ACTION_FOLLOW", "PET_ACTION_MOVE_TO", "PET_ACTION_WAIT", "PET_MODE_ASSIST",
		"PET_MODE_DEFENSIVEASSIST", "PET_MODE_DEFENSIVE", "PET_MODE_AGGRESSIVE", "PET_MODE_PASSIVE" }
	local function hidden(v) return issecretvalue and issecretvalue(v) or false end
	-- the command a pet spellbook entry is, by its name in your game's language (the game's own strings for them)
	local function tokenOf(name)
		for _, t in ipairs(TOKENS) do
			if type(_G[t]) == "string" and _G[t] == name then return t end
		end
	end
	local function memory()
		local DB = ns.wb.db()
		if not DB then return {} end
		DB.petSlots = type(DB.petSlots) == "table" and DB.petSlots or {}
		return DB.petSlots
	end
	-- remembering where each command sits, whenever a demon is out
	local function learn()
		if not (PetHasActionBar and PetHasActionBar()) then return end
		local mem = memory()
		for i = 1, 10 do
			local name, _, isToken = GetPetActionInfo(i)
			if isToken and type(name) == "string" and not hidden(name) then mem[name] = i end
		end
	end
	local watch = CreateFrame("Frame")
	watch:RegisterEvent("PET_BAR_UPDATE")
	watch:RegisterEvent("UNIT_PET")
	watch:RegisterEvent("PLAYER_ENTERING_WORLD")
	local queued = false
	watch:SetScript("OnEvent", function(_, event, unit)
		if (event == "UNIT_PET" and unit ~= "player") or queued then return end
		queued = true
		C_Timer.After(1, function() queued = false learn() end)
	end)

	local askedAt -- (when it last asked for a set-up demon first: pressing again soon after fills anyway)
	ns.wb.fillPet = function()
		local say = ns.wb.say
		if InCombatLockdown() then say("after the fight.") return end
		if not (PetHasActionBar and PetHasActionBar()) then say("no pet out (or it has no pet bar).") return end
		if GetCursorInfo() then say("put down what is on your cursor first.") return end
		local SB, bank = C_SpellBook, Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Pet
		local types = Enum and Enum.SpellBookItemType
		if not (SB and SB.HasPetSpells and SB.GetSpellBookItemInfo and SB.PickupSpellBookItem and bank and types
			and PickupPetAction) then
			say("this game version can't fill the pet bar.") return
		end
		learn()
		-- the bar now: its empty slots, the commands on it, its abilities' spell ids and names
		local free, onBar = {}, {}
		local empty = 0
		for i = 1, 10 do
			local name, _, isToken, _, _, _, spellID = GetPetActionInfo(i)
			if hidden(name) then say("the game hides the pet bar right now; try again in a moment.") return end
			if name == nil then
				free[i], empty = true, empty + 1
			elseif isToken then
				onBar[name] = true
			else
				if spellID then onBar["spell:" .. tostring(spellID)] = true end
				onBar["name:" .. tostring(name):lower()] = true
			end
		end
		if empty == 0 then say("this pet's bar is full.") return end
		local AB, PI = C_ActionBar, C_PetInfo
		-- Already on the pet's bar (the ten slots your keys use): the game's answer for its mouse and keyboard bar
		-- (Enum.ActionBarSet.Mkb, as the game's own spellbook asks; asked without it, the game counts every bar set, the
		-- gamepad one too, and his Imp's Attack, Follow and the rest counted as there: "nothing missing", Nov 10 night), a
		-- slot it names counting only when that slot holds something; else the bar's own slots by command, ability or name.
		local MKB = Enum and Enum.ActionBarSet and Enum.ActionBarSet.Mkb
		local function there(info, token)
			if MKB and info.itemType == types.PetAction and AB and AB.GetPetActionPetBarIndices then
				local ok, idx = pcall(AB.GetPetActionPetBarIndices, info.actionID, MKB)
				if ok and type(idx) == "table" and not hidden(idx) then
					for _, slot in ipairs(idx) do
						if type(slot) == "number" and slot >= 1 and slot <= 10 and not free[slot] then return true end
					end
				end
			end
			if token then return onBar[token] == true end
			return onBar["spell:" .. tostring(info.spellID)] or onBar["spell:" .. tostring(info.actionID)]
				or onBar["name:" .. tostring(info.name):lower()] or false
		end
		local function passive(info)
			if info.isPassive then return true end
			if info.itemType == types.PetAction and PI and PI.IsPetActionPassive then
				local ok, p = pcall(PI.IsPetActionPassive, info.actionID)
				return ok and p == true
			end
			return false
		end
		-- what the pet has and the bar doesn't: commands, and its abilities in its spellbook's order
		local commands, spells = {}, {}
		for i = 1, (SB.HasPetSpells() or 0) do
			local ok, info = pcall(SB.GetSpellBookItemInfo, i, bank)
			if ok and type(info) == "table" and (info.itemType == types.PetAction or info.itemType == types.Spell)
				and type(info.name) == "string" and not passive(info) then
				local t = tokenOf(info.name)
				if not there(info, t) then
					local e = { index = i, token = t, name = info.name }
					if t then commands[#commands + 1] = e else spells[#spells + 1] = e end
				end
			end
		end
		if #commands + #spells == 0 then say("nothing missing: everything this pet has is on its bar.") return end
		local mem = memory()
		local known = false
		for _, e in ipairs(commands) do if mem[e.token] then known = true end end
		if #commands > 0 and not known and not (askedAt and GetTime() - askedAt < 15) then
			askedAt = GetTime()
			say("no pet bar remembered yet. Summon a pet whose bar is set up (your Voidwalker) once, then this one, and press"
				.. " again: its Attack, Follow and Move To then land on the same keys. Or press again now to fill in order.")
			return
		end
		askedAt = nil
		local placed, failed, noKey = {}, {}, {}
		-- false: that slot is taken after all (never swap one off), try another; true: done with this one, placed or not
		local function put(e, slot)
			if (GetPetActionInfo(slot)) ~= nil then -- (WackyBars has a select of its own: not the game's)
				free[slot] = nil
				return false
			end
			SB.PickupSpellBookItem(e.index, bank)
			if not GetCursorInfo() then failed[#failed + 1] = e.name return true end
			PickupPetAction(slot)
			free[slot] = nil
			if GetCursorInfo() then -- (the game kept it on the cursor: not placed)
				ClearCursor()
				failed[#failed + 1] = e.name
				return true
			end
			placed[#placed + 1] = e.name
			local pb = _G["PetActionButton" .. slot]
			if not (pb and pb.wbSpot) then noKey[#noKey + 1] = e.name .. " (slot " .. slot .. ")" end
			return true
		end
		-- a command to the slot it has on your other pets, when that slot is empty
		local rest = {}
		for _, e in ipairs(commands) do
			local slot = mem[e.token]
			if not (slot and free[slot] and put(e, slot)) then rest[#rest + 1] = e end
		end
		-- then the abilities, then the commands whose slot was taken: the empty slots on your WackyBars spots first
		local queue = {}
		for _, e in ipairs(spells) do queue[#queue + 1] = e end
		for _, e in ipairs(rest) do queue[#queue + 1] = e end
		local order = {}
		for pass = 1, 2 do
			for i = 1, 10 do
				local pb = _G["PetActionButton" .. i]
				if free[i] and ((pb and pb.wbSpot) and 1 or 2) == pass then order[#order + 1] = i end
			end
		end
		local noRoom = {}
		for _, e in ipairs(queue) do
			local done = false
			for _, slot in ipairs(order) do
				if free[slot] then done = put(e, slot) end
				if done then break end
			end
			if not done then noRoom[#noRoom + 1] = e.name end
		end
		local msg = ("filled %d empty pet slot%s: %s."):format(#placed, #placed == 1 and "" or "s",
			#placed > 0 and table.concat(placed, ", ") or "none")
		if #noKey > 0 then msg = msg .. " On no key of yours: " .. table.concat(noKey, ", ") .. "." end
		if #noRoom > 0 then msg = msg .. " No room left for: " .. table.concat(noRoom, ", ") .. "." end
		if #failed > 0 then msg = msg .. " The game would not place: " .. table.concat(failed, ", ") .. "." end
		say(msg)
	end
	ns.wb.slash.fillpet = function() ns.wb.fillPet() end
end)()
