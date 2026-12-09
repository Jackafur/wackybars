-- Checks WackyBars with fake frames: each key shows the slot it fires today, free keys get a spare slot that holds nothing,
-- keys that do something else are left alone, movement keys show arrows (ESDF or WASD, from Key Bindings), the mouse bars,
-- quick edit moves and clears keys through override bindings only, bars switch off, move mode snaps like Edit Mode and
-- saves places, the game's bars are tucked away while WackyBars shows, and the saved key bindings are never written.
-- Run: luajit tests/wackybars_test.lua (from wow-wackybars)
local out = print
local HERE = (arg and arg[0] or ""):match("^(.*)[/\\]tests[/\\]") or "."
package.path = HERE .. "/../wow-addon-harness/?.lua;" .. package.path
local M = require("wowmock")
M.install()
local failures = 0
local function check(name, cond) out(("%-76s %s"):format(name, cond and "ok" or "FAILED")); if not cond then failures = failures + 1 end end
-- In the options window: on the window itself or on one of its four tab pages (a frame each, the window's child).
function M.inOptions(f)
	local w, p = _G.WackyBarsOptions, f.__parent
	return w ~= nil and p ~= nil and (p == w or (p.__kind == "Frame" and p.__parent == w and p.__template == nil))
end

-- Saved bindings (what GetBindingAction reads), what has something in it, the override keys WackyBars sets.
local binds = {
	Q = "ACTIONBUTTON1", W = "ACTIONBUTTON2", T = "ACTIONBUTTON5", ["1"] = "MULTIACTIONBAR1BUTTON7",
	["SHIFT-Q"] = "MULTIACTIONBAR3BUTTON1", ["CTRL-Q"] = "MULTIACTIONBAR6BUTTON2", ["\\"] = "CLICK LockMenuKey:LeftButton", CAPSLOCK = "MULTIACTIONBAR4BUTTON9",
	E = "MOVEFORWARD", S = "STRAFELEFT", D = "MOVEBACKWARD", F = "STRAFERIGHT",
	["SHIFT-E"] = "MULTIACTIONBAR2BUTTON3", F5 = "MULTIACTIONBAR3BUTTON2", F1 = "MULTIACTIONBAR3BUTTON3",
	NUMPAD1 = "MULTIACTIONBAR7BUTTON10", NUMPADPLUS = "MULTIACTIONBAR7BUTTON3", ["SHIFT-MOUSEWHEELUP"] = "MULTIACTIONBAR1BUTTON6",
	MOUSEWHEELUP = "CAMERAZOOMIN", ["CTRL-E"] = "NONE", ["CTRL-S"] = "TOGGLESOUND",
}
local actions = { [1] = true, [2] = true, [67] = true, [25] = true, [158] = true, [26] = true, [13] = true, [27] = true }
local overrides, written = {}, 0
-- (override bindings are read only for the Edit keys tooltip's "another addon" line, takenBy: everything else reads the
-- saved bindings)
rawset(_G, "GetBindingAction", function(key, checkOverride)
	if checkOverride then
		if not debug.traceback():find("takenBy", 1, true) then error("override read") end
		local v = overrides[key]
		if v then return v.cmd or ("CLICK " .. v.click .. ":" .. (v.how or "LeftButton")) end
	end
	return binds[key] or ""
end)
rawset(_G, "GetBindingKey", function(cmd) for k, c in pairs(binds) do if c == cmd then return k end end end)
rawset(_G, "GetBindingText", function(k) return k end)
-- The bare action names are Blizzard's forwarders (Blizzard_DeprecatedActionBar, gone at the next expansion): here they still
-- answer but count each call, and C_ActionBar answers the same. The end checks WackyBars called none of them.
local bareCalls = {}
local function bare(name, f) rawset(_G, name, function(...) bareCalls[#bareCalls + 1] = name return f(...) end) end
bare("HasAction", function(s) return actions[s] or false end)
bare("GetActionTexture", function() end)
bare("GetActionText", function() end)
rawset(_G, "SetBinding", function() written = written + 1 end)
rawset(_G, "SaveBindings", function() written = written + 1 end)
-- (per owner, as in the game: clearing one owner's keys leaves the others'; overrides is every owner's together, a priority
-- one over a plain one)
local byOwner = {}
local function merge()
	overrides = {}
	for pass = 1, 2 do
		for _, t in pairs(byOwner) do
			for k, v in pairs(t) do if (pass == 1) ~= (v.priority == true) then overrides[k] = v end end
		end
	end
end
local function setOverride(owner, priority, key, v)
	byOwner[owner] = byOwner[owner] or {}
	if v then v.priority = priority and true or nil end
	byOwner[owner][key] = v
	merge()
end
rawset(_G, "SetOverrideBinding", function(o, p, key, cmd) setOverride(o, p, key, cmd and { cmd = cmd } or nil) end)
rawset(_G, "SetOverrideBindingClick", function(o, p, key, name, how) setOverride(o, p, key, { click = name, how = how }) end)
rawset(_G, "ClearOverrideBindings", function(o) byOwner[o] = nil merge() end)
local drivers = {}
rawset(_G, "RegisterStateDriver", function(f, state, v) drivers[f] = drivers[f] or {}; drivers[f][state] = v end)
rawset(_G, "UnregisterStateDriver", function(f, state) if drivers[f] then drivers[f][state] = nil end end)
rawset(_G, "C_ActionBar", { GetOverrideBarIndex = function() return 14 end, GetVehicleBarIndex = function() return 12 end,
	HasAction = function(s) return actions[s] or false end, GetActionTexture = function() end, GetActionText = function() end })
rawset(_G, "C_Texture", { GetAtlasInfo = function() return {} end })
rawset(_G, "RANGE_INDICATOR", "*")
local combat = false
rawset(_G, "InCombatLockdown", function() return combat end)
local shift = false
rawset(_G, "IsShiftKeyDown", function() return shift end)

-- The action button template: an id, a hotkey text, the icon and the art a wide key stretches.
local create = CreateFrame
rawset(_G, "CreateFrame", function(kind, name, parent, template)
	local f = create(kind, name, parent, template)
	if template == "ActionBarButtonTemplate" then
		rawset(f, "SetID", function(s, id) s.__id = id end)
		rawset(f, "GetID", function(s) return s.__id or 0 end)
		local hk = M.newObj("FontString", nil, f)
		rawset(hk, "SetText", function(s, t) s.__text = t end)
		rawset(f, "HotKey", hk)
		local icon = M.newObj("Texture", nil, f)
		rawset(icon, "SetTexCoord", function(s2, ...) s2.__coord = { ... } end)
		rawset(f, "icon", icon)
		rawset(f, "SetIgnoreParentAlpha", function(s, v) s.__ignoreParentAlpha = v end)
		rawset(f, "RegisterForClicks", function(s, ...) s.__clicks = { ... } end)
		-- the art, each part at the size the template leaves it (ActionButtonTemplate.xml): the frame 51 x 51 after the
		-- template's own UpdateButtonArt for a lone button (the AddRow one, with the slot background up and the slot art
		-- down), the glows 46 x 45, the icon mask at a made-up atlas size of 58
		for k, s in pairs({ NormalTexture = { 51, 51 }, PushedTexture = { 51, 51 }, HighlightTexture = { 46, 45 },
			CheckedTexture = { 46, 45 }, Flash = { 46, 45 }, Border = { 46, 45 }, NewActionTexture = { 46, 45 },
			SpellHighlightTexture = { 46, 45 }, IconMask = { 58, 58 }, SlotArt = { 45, 45 }, SlotBackground = { 45, 45 } }) do
			local t = M.newObj("Texture", nil, f)
			t.__w, t.__h = s[1], s[2]
			rawset(t, "GetSize", function(s2) return s2.__w, s2.__h end)
			rawset(f, k, t)
		end
		f.SlotArt.__shown = false
		for _, k in ipairs({ "NormalTexture", "PushedTexture", "HighlightTexture", "CheckedTexture" }) do
			rawset(f, "Get" .. k, function(s) return rawget(s, k) end)
		end
		f.__normalAtlas, f.__pushedAtlas = "UI-HUD-ActionBar-IconFrame-AddRow", "UI-HUD-ActionBar-IconFrame-AddRow-Down"
		rawset(f, "SetNormalAtlas", function(s, a) s.__normalAtlas = a end)
		rawset(f, "SetPushedAtlas", function(s, a) s.__pushedAtlas = a end)
		rawset(f, "cooldown", M.newObj("Cooldown", nil, f))
	end
	-- a moved frame: GetPoint gives where it was dropped
	if kind == "Frame" and name and name:match("^WackyBars") then
		rawset(f, "StartMoving", function() end)
		rawset(f, "StopMovingOrSizing", function(s) s.__points = { { "BOTTOMLEFT", UIParent, "BOTTOMLEFT", 300, 400 } } end)
		rawset(f, "SetIgnoreParentAlpha", function(s, v) s.__ignoreParentAlpha = v end)
	end
	return f
end)
for _, n in ipairs({ "MultiBarBottomLeft", "MultiBarBottomRight", "MultiBarRight", "MultiBarLeft", "MultiBar5", "MultiBar6", "MultiBar7" }) do
	M.newObj("Frame", n)
end

WackyBarsCharDB = { v = 2 } -- (every bar on, the Shift, Ctrl and Alt copies too; the first load is checked in first_load_test)
dofile(HERE .. "/tests/fake_lab.lua")(M)
local ok, err, wbNs = dofile(HERE .. "/tests/load_wackybars.lua")(M, HERE) -- (WackyBars.lua and the feature files after it)
check("loads", ok)
if not ok then out(err) os.exit(1) end
M.fire("ADDON_LOADED", "WackyBars")
M.fire("PLAYER_ENTERING_WORLD")
M.flushTimers()
check("no errors at login", #M.errors == 0)
for _, e in ipairs(M.errors) do out(e) end

local DB = WackyBarsCharDB
local function attr(n, a) return _G[n].__attrs[a] end
local function x(n) local p = _G[n].__points[#_G[n].__points]; return p and p[4] end
check("Q shows Action Bar 1 button 1, paged: every page held (page 2: slot 13), on page 1 now", attr("WackyBarsPlainQ", "action") == 1
	and attr("WackyBarsPlainQ", "labaction-2") == 13 and attr("WackyBarsPlainQ", "labaction-7") == 73
	and attr("WackyBarsPlainQ", "state") == "1")
check("1 shows slot 67 (bar 2 button 7) in state 0", attr("WackyBarsPlain1", "action") == 67 and attr("WackyBarsPlain1", "state") == "0")
check("buttons honour self cast, focus cast and Mouseover Cast like the game's", attr("WackyBarsPlainQ", "checkmouseovercast") == true
	and attr("WackyBarsPlainQ", "checkselfcast") == true and attr("WackyBarsPlainQ", "checkfocuscast") == true)
check("buttons are the library's (Bartender's), dragging follows Lock Action Bars", _G.WackyBarsPlainQ.config
	and _G.WackyBarsPlainQ.config.keyBoundClickButton == "Keybind" and attr("WackyBarsPlainQ", "buttonlock") ~= nil)
check("Shift + Q shows slot 25, Ctrl + Q slot 158", attr("WackyBarsShiftQ", "action") == 25 and attr("WackyBarsCtrlQ", "action") == 158)
check("free 2 gets spare slot 14 (13 holds something), Y one too", DB.spare.Plain2 == 14
	and DB.spare.PlainY and attr("WackyBarsPlainY", "action") == DB.spare.PlainY)
check("free Y is bound to its button (override)", overrides.Y and overrides.Y.click == "WackyBarsPlainY")
check("Caps is the \\ key: LockMenu on \\ keeps its key, the button gets a spare slot", overrides["\\"] == nil
	and DB.spare.PlainCaps ~= nil and _G.WackyBarsPlainCaps.wb.def == "\\")
check("CAPSLOCK itself is not read (Linux never sends it)", attr("WackyBarsPlainCaps", "action") ~= 45)
check("Shift + Caps is SHIFT-\\ (free: a spare slot when there are enough)", _G.WackyBarsShiftCaps.wb.def == "SHIFT-\\"
	and _G.WackyBarsShiftCaps.wb.kind == "free")
check("Caps (LockMenu's key, not a bar button) shows its key, Caps", _G.WackyBarsPlainCaps.HotKey.__text == "Caps")
check("untouched game keys get no override", overrides.Q == nil and overrides["SHIFT-Q"] == nil and overrides["1"] == nil)
check("Shift + Q is labelled Q on the Shift bar", _G.WackyBarsShiftQ.HotKey.__text == "Q")
local spares, dup = {}, false
for _, s in pairs(DB.spare) do
	if spares[s] or actions[s] or (s > 24 and s < 73) or s > 120 then dup = true end
	spares[s] = true
end
check("spare slots: no repeats, never a slot in use, only 13-24 and 73-120", not dup)
-- you drop a spell onto free Y: its slot stays Y's from then on
local ySlot = DB.spare.PlainY
actions[ySlot] = true
SlashCmdList.WACKYBARS("status")
check("a filled spare slot stays with its button", DB.spare.PlainY == ySlot and attr("WackyBarsPlainY", "action") == ySlot)

-- Movement keys: arrows from Key Bindings.
local function arrowShown(n) return _G[n].wb.arrowTex.__shown end
check("E S D F (your binds) show arrows, no buttons", arrowShown("WackyBarsPlainE") and arrowShown("WackyBarsPlainF")
	and not _G.WackyBarsPlainE.__shown and DB.spare.PlainE == nil)
check("W is a button (fires Action Bar 1 button 2), no arrow", _G.WackyBarsPlainW.__shown and not arrowShown("WackyBarsPlainW"))
check("Ctrl + E set to NONE does nothing, so no arrow: a free button", not arrowShown("WackyBarsCtrlE")
	and _G.WackyBarsCtrlE.wb.kind == "free")
check("spare slots go to the plain bars first (Ctrl + E got none: every copy is on here)", DB.spare.CtrlE == nil
	and DB.spare.MouseHyperSide2 ~= nil)
check("Ctrl + F (nothing bound) moves you like F, so an arrow", arrowShown("WackyBarsCtrlF"))
check("Ctrl + S (Toggle Sound) shows S's left arrow", arrowShown("WackyBarsCtrlS"))
check("Shift + E is bound to a spell: a button, not an arrow", _G.WackyBarsShiftE.__shown and attr("WackyBarsShiftE", "action") == 51
	and not arrowShown("WackyBarsShiftE"))

-- The mouse bars.
check("mouse side 5 (F5) shows slot 26", attr("WackyBarsMousePlainSide5", "action") == 26)
check("mouse side 1 (F1) shows slot 27, labelled 1", attr("WackyBarsMousePlainSide1", "action") == 27
	and _G.WackyBarsMousePlainSide1.HotKey.__text == "1")
check("free mouse side 2 gets a spare slot", DB.spare.MousePlainSide2 ~= nil)
check("out of spare slots: the last free keys (the Alt mouse bar) hide", DB.spare.MouseAltSide12 == nil
	and not _G.WackyBarsMouseAltSide12.__shown)
local allTucked = true
for _, n in ipairs({ "MainActionBar", "MultiBarBottomLeft", "MultiBarBottomRight", "MultiBarRight", "MultiBarLeft", "MultiBar5",
	"MultiBar6", "MultiBar7" }) do
	if _G[n]:GetParent() == UIParent then allTucked = false end
end
check("all eight game bars tucked away (also ones holding more than shows here)", allTucked)
check("no pet keys: the pet bar stays the game's", _G.PetActionBar == nil or _G.PetActionBar:GetParent() == UIParent)

-- Hypershift: your items, Numpad on the side buttons, its own bar straight off the screen (QuietHUD fades it with Bar 8).
check("Hypershift side 1 (Numpad 1) shows slot 178 (Bar 8 button 10), labelled 1", attr("WackyBarsMouseHyperSide1", "action") == 178
	and _G.WackyBarsMouseHyperSide1.HotKey.__text == "1")
check("Hypershift side 12 is Numpad +", _G.WackyBarsMouseHyperSide12.wb.def == "NUMPADPLUS")
check("QuietHUD: each bar sits in the holder of its main game bar (keyboard: Bar 1, thumbs: Bar 4, Hypershift: Bar 8)",
	_G.WackyBarsPlainQ.__parent == _G.WackyBarsHoldPlain1 and _G.WackyBarsMousePlainSide1.__parent == _G.WackyBarsHoldMousePlain4
	and _G.WackyBarsMouseHyperSide1.__parent == _G.WackyBarsHoldMouseHyper8)
check("a whole bar goes with its most common game bar: 1 (on Bar 2) and free Y stay with the keyboard's Bar 1",
	_G.WackyBarsPlain1.__parent == _G.WackyBarsHoldPlain1 and _G.WackyBarsPlainY.__parent == _G.WackyBarsHoldPlain1
	and _G.WackyBarsMouseHyperEdge1.__parent == _G.WackyBarsHoldMouseHyper8 and #_G.WackyBarsHoldPlain2.qhudButtons == 0)
local inList = false
for _, b in ipairs(_G.WackyBarsHoldPlain1.qhudButtons) do if b == _G.WackyBarsPlainQ then inList = true end end
check("the holder lists its buttons for QuietHUD (mouse over, hotkeys, names)", inList)
check("the Alt keyboard follows Action Bar 1, the Alt mouse the same bar as the mouse (Bar 4 here)", _G.WackyBarsAltQ.__parent == _G.WackyBarsHoldAlt1
	and _G.WackyBarsMouseAltSide1.__parent == _G.WackyBarsHoldMouseAlt4)
check("a free key presses its button the library's way (key down casting works)", overrides.Y and overrides.Y.how == "Keybind")
check("one Hypershift bar, no Shift copy", _G.WackyBarsMouseHyperShift == nil)

-- The wheel: Shift + wheel on the two keys after V; the plain wheel is the camera (no button).
check("Shift + wheel up (after V) shows slot 66, labelled sWU", attr("WackyBarsPlainWheelUp", "action") == 66
	and _G.WackyBarsPlainWheelUp.HotKey.__text == "sWU" and _G.WackyBarsPlainWheelUp.wb.def == "SHIFT-MOUSEWHEELUP")
check("Shift + wheel down is the other one", _G.WackyBarsPlainWheelDown.wb.def == "SHIFT-MOUSEWHEELDOWN")
check("no plain wheel button; not on the Shift bar twice", overrides.MOUSEWHEELUP == nil
	and _G.WackyBarsShiftWheelUp == nil and _G.WackyBarsMousePlainWheelUp == nil)
check("middle on the plain mouse bar; Shift / Ctrl + middle on their copies, not beside it", _G.WackyBarsMousePlainWheel.wb.def == "BUTTON3"
	and _G.WackyBarsMousePlainShiftWheel == nil and _G.WackyBarsMousePlainCtrlWheel == nil
	and _G.WackyBarsMouseShiftWheel.wb.def == "SHIFT-BUTTON3" and _G.WackyBarsMouseCtrlWheel.wb.def == "CTRL-BUTTON3")
check("the Alt mouse bar has E1, E2 and middle with Alt", _G.WackyBarsMouseAltEdge1.wb.def == "ALT-NUMPADMULTIPLY"
	and _G.WackyBarsMouseAltEdge2.wb.def == "ALT-NUMPADDIVIDE" and _G.WackyBarsMouseAltWheel.wb.def == "ALT-BUTTON3")
check("Hypershift has E1, E2 and middle, blank (you give them their keys)", _G.WackyBarsMouseHyperEdge1.wb.def == nil
	and _G.WackyBarsMouseHyperEdge2.wb.def == nil and _G.WackyBarsMouseHyperWheel.wb.def == nil
	and DB.spare.MouseHyperEdge1 ~= nil)
check("blank buttons after V on Shift and Ctrl, no key (not B and N); none on Alt", _G.WackyBarsShiftBlank1.wb.def == nil
	and _G.WackyBarsCtrlBlank2.wb.def == nil and _G.WackyBarsAltBlank1 == nil and _G.WackyBarsPlainBlank1 == nil
	and overrides.B == nil and overrides.N == nil and overrides["SHIFT-B"] == nil)

-- Straight rows by default: Q under 1, Caps two wide, left of A; stagger shifts them.
check("straight: Q under 1, A under Q", x("WackyBarsPlainQ") == x("WackyBarsPlain1") and x("WackyBarsPlainA") == x("WackyBarsPlainQ"))
check("Shift blanks sit where the plain bar has Shift + wheel", x("WackyBarsShiftBlank1") == x("WackyBarsShiftG"))
check("Shift + wheel up and down square off the bottom row (under G and H)", x("WackyBarsPlainWheelUp") == x("WackyBarsPlainG")
	and x("WackyBarsPlainWheelDown") == x("WackyBarsPlainH") and _G.WackyBarsPlainB == nil and _G.WackyBarsPlainN == nil)
check("Caps is two buttons wide and ends where A starts", _G.WackyBarsPlainCaps.__w == 2 * 45 + 4
	and x("WackyBarsPlainCaps") + _G.WackyBarsPlainCaps.__w + 4 == x("WackyBarsPlainA"))
local c = _G.WackyBarsPlainCaps.icon.__coord
check("Caps' icon is cropped to the wide shape, not squashed", c and c[3] > 0.2 and c[4] < 0.8)
local caps = _G.WackyBarsPlainCaps
caps.HighlightTexture:SetSize(46, 45) -- (the library puts the mouse over glow back at 46 x 45 on each update)
LibStub("LibActionButton-1.0").callbacks.OnButtonUpdate("OnButtonUpdate", caps)
check("after a library update Caps' glow is two keys wide again", caps.HighlightTexture.__w > 46 * 1.5
	and caps.Border.__w > 46 * 1.5)
do -- the art, laid out like the game's own bar buttons (his "icons are all cropped", "phantom bar behind", "the
	-- highlight is off", Nov 10)
	local w = _G.WackyBarsPlainW
	local function at(t, rel)
		local p = t.__points[1]
		return #t.__points == 1 and p[1] == "TOPLEFT" and p[2] == rel and p[3] == "TOPLEFT" and p[4] == 0 and p[5] == 0
	end
	check("W's frame: Action Bar 1's with its bar art (not the shadowed AddRow), 46 x 45 at its top left", w.__normalAtlas
		== "UI-HUD-ActionBar-IconFrame" and w.__pushedAtlas == "UI-HUD-ActionBar-IconFrame-Down" and at(w.NormalTexture, w)
		and w.NormalTexture.__w == 46 and w.NormalTexture.__h == 45 and at(w.PushedTexture, w) and w.PushedTexture.__w == 46)
	check("W's highlight and checked glow sit exactly on the frame (46 x 45 at its top left)", at(w.HighlightTexture, w)
		and w.HighlightTexture.__w == 46 and w.HighlightTexture.__h == 45 and at(w.CheckedTexture, w)
		and w.CheckedTexture.__w == 46 and w.CheckedTexture.__h == 45)
	check("W's flash, border and spell glows at their own size at its top left", at(w.Flash, w) and w.Flash.__w == 46
		and at(w.Border, w) and at(w.SpellHighlightTexture, w) and at(w.NewActionTexture, w))
	local mp = w.IconMask.__points
	check("W's icon mask keeps the game's size, centred on the icon (shrunk onto the icon it cropped them)", #mp == 1
		and mp[1][1] == "CENTER" and mp[1][2] == w.icon and w.IconMask.__w == 58 and w.IconMask.__h == 58)
	check("W's empty slot: plain dark (as the game's other bars), the bar art's faint wing hidden",
		w.SlotArt.__shown == false and w.SlotBackground.__shown == true)
	local cp = w.cooldown.__points
	check("W's cooldown 3 in from the icon's edges, as the game's", #cp == 2 and cp[1][1] == "TOPLEFT" and cp[1][2] == w.icon
		and cp[1][4] == 3 and cp[1][5] == -3 and cp[2][1] == "BOTTOMRIGHT" and cp[2][4] == -3 and cp[2][5] == 3)
	local k = caps.__w / 45
	check("Caps (two keys wide): frame, glow and mask stretch with it", math.abs(caps.NormalTexture.__w - 46 * k) < 0.01
		and caps.NormalTexture.__h == 45 and math.abs(caps.HighlightTexture.__w - 46 * k) < 0.01
		and math.abs(caps.IconMask.__w - 58 * k) < 0.01 and caps.IconMask.__h == 58)
	local e1 = _G.WackyBarsMousePlainEdge1
	check("E1 (75%): frame and mask at 75% of the game's", math.abs(e1.NormalTexture.__w - 46 * 0.75) < 0.01
		and math.abs(e1.NormalTexture.__h - 45 * 0.75) < 0.01 and math.abs(e1.IconMask.__w - 58 * 0.75) < 0.01)
	-- the library's update puts its lone-button frame (the one with the shadow) back and hides the slot of a filled button
	w:SetNormalAtlas("UI-HUD-ActionBar-IconFrame-AddRow")
	w.NormalTexture:SetSize(51, 51)
	w.SlotBackground:Hide()
	LibStub("LibActionButton-1.0").callbacks.OnButtonUpdate("OnButtonUpdate", w)
	check("after a library update W has the game's bar frame back (no shadow box) and its slot", w.__normalAtlas
		== "UI-HUD-ActionBar-IconFrame" and w.NormalTexture.__w == 46 and w.SlotBackground.__shown == true
		and at(w.NormalTexture, w))
	-- Bar art in /wbars: the game's faint wing in empty buttons instead of the plain dark slot
	SlashCmdList.WACKYBARS("")
	local box
	for _, f in ipairs(M.frames) do
		if f.__text == "Bar art (the faint wing in empty buttons)" and f.__points[1] then box = f.__points[1][2] end
	end
	if box and box.__scripts.OnClick then box.__scripts.OnClick(box) end
	check("Bar art ticked in /wbars: the faint wing shows in W's slot, the plain slot hidden", box ~= nil
		and DB.barArt == true and w.SlotArt.__shown == true and w.SlotBackground.__shown == false)
	if box and box.__scripts.OnClick then box.__scripts.OnClick(box) end
	check("... unticked: the plain dark slot again", DB.barArt == nil and w.SlotArt.__shown == false
		and w.SlotBackground.__shown == true)
	SlashCmdList.WACKYBARS("")
end
SlashCmdList.WACKYBARS("stagger")
check("stagger: Q half a key right of 1", x("WackyBarsPlainQ") > x("WackyBarsPlain1") and DB.stagger == true)
check("stagger: Caps still ends where A starts", math.abs(x("WackyBarsPlainCaps") + _G.WackyBarsPlainCaps.__w + 4 - x("WackyBarsPlainA")) < 0.01)
local function y(n) local p = _G[n].__points[#_G[n].__points]; return p and p[5] end
check("mouse: middle full size above side 2, E1 over E2 left of the grid",
	x("WackyBarsMousePlainWheel") == x("WackyBarsMousePlainSide2") and _G.WackyBarsMousePlainWheel.__w == 45
	and y("WackyBarsMousePlainWheel") == y("WackyBarsMousePlainSide2") + 45 + 4
	and x("WackyBarsMousePlainEdge1") == x("WackyBarsMousePlainEdge2") and x("WackyBarsMousePlainEdge1") < x("WackyBarsMousePlainSide1")
	and y("WackyBarsMousePlainEdge1") > y("WackyBarsMousePlainEdge2"))
check("E1 and E2 are 75%", _G.WackyBarsMousePlainEdge1.__w == 45 * 0.75)
check("E1 sits one gap (4) left of the grid", math.abs(x("WackyBarsMousePlainSide1") - (x("WackyBarsMousePlainEdge1")
	+ _G.WackyBarsMousePlainEdge1.__w) - 4) < 0.01)
check("E1 level with side 1's row, E2 with side 4's", y("WackyBarsMousePlainEdge1") > y("WackyBarsMousePlainEdge2")
	and math.abs(y("WackyBarsMousePlainEdge1") - (y("WackyBarsMousePlainSide1") - (45 - 45 * 0.75) / 2)) < 0.01)
check("E1 (on top) is Numpad *, E2 is Numpad /", _G.WackyBarsMousePlainEdge1.wb.def == "NUMPADMULTIPLY"
	and _G.WackyBarsMousePlainEdge2.wb.def == "NUMPADDIVIDE")
check("stagger leaves the mouse grid alone", x("WackyBarsMousePlainSide4") == x("WackyBarsMousePlainSide1"))
SlashCmdList.WACKYBARS("stagger")
check("stagger again: straight", x("WackyBarsPlainQ") == x("WackyBarsPlain1") and DB.stagger == nil)

-- First places: the copies in the middle of the screen, a little apart, so none is pushed onto another (Reset places).
local dp = {}
for _, n in ipairs({ "MouseShift", "MouseCtrl", "MouseAlt", "Shift" }) do
	local p = _G["WackyBars" .. n].__points[1]
	dp[n] = p
end
check("copies start mid screen: Alt mouse right of the middle, below and right of Ctrl", dp.MouseAlt[4] > dp.MouseCtrl[4]
	and dp.MouseAlt[5] < dp.MouseCtrl[5] and dp.MouseShift[4] >= 10 and dp.Shift[4] < 0)

-- Quick edit: hover Shift + Q, press T.
local edit = _G.WackyBarsEdit
_G.WackyBars_ToggleEdit()
check("edit shows the buttons at full whatever QuietHUD says", _G.WackyBarsPlainQ.__ignoreParentAlpha == true)
check("... and the movement arrows (on the bar, not the faded holder)", _G.WackyBarsPlainE.wb.arrowTex.__parent == _G.WackyBarsPlain)
rawset(_G.WackyBarsShiftQ, "IsMouseOver", function() return true end)
edit.__scripts.OnUpdate(edit)
edit.__scripts.OnKeyDown(edit, "T")
check("T now does Shift + Q's job (game command, so paging works)", overrides.T and overrides.T.cmd == "MULTIACTIONBAR3BUTTON1")
check("Shift + Q does nothing now", overrides["SHIFT-Q"] and overrides["SHIFT-Q"].click == "WackyBarsNone")
check("T's own button lost its key", DB.keys.PlainT == false and _G.WackyBarsPlainT.HotKey.__text == "*")
check("Shift + Q's button shows T", _G.WackyBarsShiftQ.HotKey.__text == "T")
shift = true
edit.__scripts.OnKeyDown(edit, "LSHIFT")
check("a bare modifier does nothing", DB.keys.ShiftQ == "T")
edit.__scripts.OnKeyDown(edit, "H")
shift = false
check("Shift + H works as a new key; T is free again", DB.keys.ShiftQ == "SHIFT-H" and overrides["SHIFT-H"].cmd == "MULTIACTIONBAR3BUTTON1")
check("T stays off (its button was cleared)", overrides.T and overrides.T.click == "WackyBarsNone")
edit.__scripts.OnKeyDown(edit, "ESCAPE")
check("Esc on a key clears it", DB.keys.ShiftQ == false and overrides["SHIFT-H"] == nil)
edit.__scripts.OnKeyDown(edit, "Q")
check("plain Q onto Shift + Q's button moves Q off the plain bar", DB.keys.PlainQ == false and overrides.Q.cmd == "MULTIACTIONBAR3BUTTON1")
-- A wheel key on a button that is not its own reads as on its own button, not as the game's long name cut off (the owner,
-- Nov 18: Shift + wheel up bound on the button beside G read "s-...")
rawset(_G.WackyBarsShiftQ, "IsMouseOver", function() return false end)
rawset(_G.WackyBarsPlainG, "IsMouseOver", function() return true end)
edit.__scripts.OnUpdate(edit)
shift = true
edit.__scripts.OnMouseWheel(edit, 1)
check("Shift + wheel up on G's button reads sWU", DB.keys.PlainG == "SHIFT-MOUSEWHEELUP" and _G.WackyBarsPlainG.HotKey.__text == "sWU")
check("... and its own button after V lost the key", DB.keys.PlainWheelUp == false and _G.WackyBarsPlainWheelUp.HotKey.__text == "*")
edit.__scripts.OnMouseWheel(edit, -1)
check("Shift + wheel down there reads sWD", _G.WackyBarsPlainG.HotKey.__text == "sWD")
edit.__scripts.OnKeyDown(edit, "H")
check("any other key keeps the game's own short text", _G.WackyBarsPlainG.HotKey.__text == "SHIFT-H")
shift = false
-- (back as they were: G on its own button, the two wheel keys on theirs)
edit.__scripts.OnKeyDown(edit, "G")
rawset(_G.WackyBarsPlainG, "IsMouseOver", function() return false end)
for name, delta in pairs({ WackyBarsPlainWheelUp = 1, WackyBarsPlainWheelDown = -1 }) do
	rawset(_G[name], "IsMouseOver", function() return true end)
	edit.__scripts.OnUpdate(edit)
	shift = true
	edit.__scripts.OnMouseWheel(edit, delta)
	shift = false
	rawset(_G[name], "IsMouseOver", function() return false end)
end
edit.__scripts.OnUpdate(edit)
check("put back: G, sWU and sWD on their own buttons", DB.keys.PlainG == nil and DB.keys.PlainWheelUp == nil
	and DB.keys.PlainWheelDown == nil and _G.WackyBarsPlainWheelUp.HotKey.__text == "sWU"
	and _G.WackyBarsPlainWheelDown.HotKey.__text == "sWD" and _G.WackyBarsPlainG.HotKey.__text == "G")
-- His Caps key sends Page Up inside games: bound on the Caps button it still reads Caps (the owner, Nov 18)
rawset(_G.WackyBarsPlainCaps, "IsMouseOver", function() return true end)
edit.__scripts.OnUpdate(edit)
edit.__scripts.OnKeyDown(edit, "PAGEUP")
check("Page Up on the Caps button reads Caps", DB.keys.PlainCaps == "PAGEUP" and _G.WackyBarsPlainCaps.HotKey.__text == "Caps")
edit.__scripts.OnKeyDown(edit, "ESCAPE")
check("... cleared again, as it was (Caps: LockMenu's key)", not DB.keys.PlainCaps and _G.WackyBarsPlainCaps.HotKey.__text == "Caps")
rawset(_G.WackyBarsPlainCaps, "IsMouseOver", function() return false end)
rawset(_G.WackyBarsPlainG, "IsMouseOver", function() return true end)
edit.__scripts.OnUpdate(edit)
edit.__scripts.OnKeyDown(edit, "PAGEUP")
check("Page Up on any other button keeps the game's own text", _G.WackyBarsPlainG.HotKey.__text == "PAGEUP")
edit.__scripts.OnKeyDown(edit, "G")
rawset(_G.WackyBarsPlainG, "IsMouseOver", function() return false end)
edit.__scripts.OnUpdate(edit)
rawset(_G.WackyBarsShiftQ, "IsMouseOver", function() return false end)
edit.__scripts.OnUpdate(edit)
edit.__scripts.OnKeyDown(edit, "ESCAPE")
check("Esc with nothing hovered finishes", not edit:IsShown() and _G.WackyBarsPlainQ.__ignoreParentAlpha == false)
check("the arrows go back into the bar's holder (they fade with it)", _G.WackyBarsPlainE.wb.arrowTex.__parent == _G.WackyBarsHoldPlain1)

-- A key that moves you is refused in edit (it would stop moving you).
_G.WackyBars_ToggleEdit()
rawset(_G.WackyBarsPlainY, "IsMouseOver", function() return true end)
edit.__scripts.OnUpdate(edit)
edit.__scripts.OnKeyDown(edit, "E")
check("Edit keys refuses E (it moves you)", DB.keys.PlainY == nil and overrides.E == nil)
-- Keys that open chat are refused too (Enter and / by default: they'd stop opening chat while WackyBars is on; KeyUI read).
do
	local was = { ENTER = binds.ENTER, ["/"] = binds["/"] }
	binds.ENTER, binds["/"] = "OPENCHAT", "OPENCHATSLASH" -- (the game's defaults; read at the press, no rebuild needed)
	local function said() return M.printed and M.printed[#M.printed] or "" end
	edit.__scripts.OnKeyDown(edit, "ENTER")
	check("Edit keys refuses Enter (it opens chat), and says so", DB.keys.PlainY == nil and overrides.ENTER == nil
		and said():find("opens chat", 1, true) ~= nil)
	edit.__scripts.OnKeyDown(edit, "/")
	check("... and / (it opens chat with a /)", DB.keys.PlainY == nil and overrides["/"] == nil)
	binds.ENTER, binds["/"] = was.ENTER, was["/"]
	-- Any mouse button past the right one (KeyUI read): a mouse whose extra buttons come as Button6 and up.
	edit.__scripts.OnMouseDown(edit, "Button6")
	check("a mouse's Button6 is a key: BUTTON6", DB.keys.PlainY == "BUTTON6" and overrides.BUTTON6
		and overrides.BUTTON6.click == "WackyBarsPlainY")
	edit.__scripts.OnMouseDown(edit, "Button12")
	check("... Button12 too", DB.keys.PlainY == "BUTTON12" and overrides.BUTTON12 and overrides.BUTTON6 == nil)
	edit.__scripts.OnMouseDown(edit, "LeftButton")
	check("... left click is never a key", DB.keys.PlainY == "BUTTON12")
	edit.__scripts.OnMouseDown(edit, "MiddleButton")
	check("... middle is still BUTTON3", DB.keys.PlainY == "BUTTON3")
	edit.__scripts.OnKeyDown(edit, "Y")
	check("... Y back on its own button", DB.keys.PlainY == nil and overrides.BUTTON3 == nil)
end
rawset(_G.WackyBarsPlainY, "IsMouseOver", function() return false end)
edit.__scripts.OnUpdate(edit)
edit.__scripts.OnKeyDown(edit, "ESCAPE")

-- A free button gets another key in edit (Ctrl + B), and loses it with Esc.
_G.WackyBars_ToggleEdit()
rawset(_G.WackyBarsPlain2, "IsMouseOver", function() return true end)
edit.__scripts.OnUpdate(edit)
rawset(_G, "IsControlKeyDown", function() return true end)
edit.__scripts.OnKeyDown(edit, "B")
rawset(_G, "IsControlKeyDown", function() return false end)
check("free 2's button given Ctrl + B fires on it", overrides["CTRL-B"] and overrides["CTRL-B"].click == "WackyBarsPlain2"
	and _G.WackyBarsPlain2.HotKey.__text == "CTRL-B" and overrides["2"] == nil)
edit.__scripts.OnKeyDown(edit, "ESCAPE")
check("Esc takes its key off", overrides["CTRL-B"] == nil and DB.keys.Plain2 == false)
rawset(_G.WackyBarsPlain2, "IsMouseOver", function() return false end)
edit.__scripts.OnUpdate(edit)
edit.__scripts.OnKeyDown(edit, "ESCAPE")

-- Hide one button: right-click it in edit.
_G.WackyBars_ToggleEdit()
rawset(_G.WackyBarsPlainY, "IsMouseOver", function() return true end)
edit.__scripts.OnUpdate(edit)
edit.__scripts.OnMouseDown(edit, "RightButton")
check("right-click hides Y: faint while editing, its key off", DB.hidden.PlainY and _G.WackyBarsPlainY.__shown
	and _G.WackyBarsPlainY.__alpha < 1 and overrides.Y == nil)
rawset(_G.WackyBarsPlainY, "IsMouseOver", function() return false end)
edit.__scripts.OnUpdate(edit)
edit.__scripts.OnKeyDown(edit, "ESCAPE")
check("after editing, the hidden button is gone", not _G.WackyBarsPlainY.__shown)
_G.WackyBars_ToggleEdit()
rawset(_G.WackyBarsPlainY, "IsMouseOver", function() return true end)
edit.__scripts.OnUpdate(edit)
edit.__scripts.OnMouseDown(edit, "RightButton")
rawset(_G.WackyBarsPlainY, "IsMouseOver", function() return false end)
edit.__scripts.OnUpdate(edit)
edit.__scripts.OnKeyDown(edit, "ESCAPE")
check("right-click again brings it back, key and all", not DB.hidden.PlainY and _G.WackyBarsPlainY.__shown
	and _G.WackyBarsPlainY.__alpha == 1 and overrides.Y ~= nil)

-- Move mode: drag a bar, its place is kept.
_G.WackyBars_ToggleMove()
check("move mode is on", _G.WackyBarsMove:IsShown())
local mover
for _, f in ipairs(M.frames) do
	if f.__parent == _G.WackyBarsMove and f.__scripts.OnDragStop then
		mover = mover or f
	end
end
DB.noSnap = true
mover.__scripts.OnDragStart(mover)
mover.__scripts.OnDragStop(mover)
check("snap off: the dragged bar's place is kept as dropped", DB.pos.Plain and DB.pos.Plain[3] == 300 and DB.pos.Plain[4] == 400)
DB.noSnap = nil
-- the game's Edit Mode rules: only within 8 pixels; the screen and grid both ways; a bar only edge to edge and only one it
-- overlaps, then only the nearer way; a corner beats everything
UIParent.__w = 1820
local function rect(f, l, b, w, h) rawset(f, "GetRect", function() return l, b, w, h end) end
for _, n in ipairs({ "WackyBarsShift", "WackyBarsCtrl", "WackyBarsAlt", "WackyBarsMousePlain", "WackyBarsMouseShift",
	"WackyBarsMouseCtrl", "WackyBarsMouseAlt", "WackyBarsMouseHyper" }) do rect(_G[n], 5000, 5000, 10, 10) end
rect(_G.WackyBarsPlain, 133, 377, 300, 100)
mover.__scripts.OnDragStart(mover)
check("while dragging, the snap lines follow (only then)", mover.__scripts.OnUpdate ~= nil)
mover.__scripts.OnUpdate(mover)
local shownLines = 0
for _, f in ipairs(M.frames) do
	local pt = f.__parent == _G.WackyBarsMove and f.__kind == "CreateTexture" and f.__shown and f.__points[1]
	if pt and (pt[1] == "BOTTOM" or pt[1] == "LEFT") then shownLines = shownLines + 1 end
end
check("two snap lines show (grid both ways)", shownLines == 2)
mover.__scripts.OnDragStop(mover)
check("dropped: no more lines, nothing runs", mover.__scripts.OnUpdate == nil)
local pl = DB.pos.Plain
check("snap: the right side goes to the grid line 3 away, the top to the one 5 away", pl and pl[1] == "TOPLEFT"
	and pl[3] == 130 and pl[4] == 472)
rect(_G.WackyBarsShift, 140, 800, 300, 100)
rect(_G.WackyBarsPlain, 136, 377, 300, 100)
mover.__scripts.OnDragStart(mover)
mover.__scripts.OnDragStop(mover)
check("a bar far above with almost the same left side: no lining up with it (grid instead)", DB.pos.Plain[3] == 130)
rect(_G.WackyBarsShift, 440, 400, 300, 100)
rect(_G.WackyBarsPlain, 136, 377, 300, 100)
mover.__scripts.OnDragStart(mover)
mover.__scripts.OnDragStop(mover)
check("beside the Shift bar, 4 away: right side to its left side, the top stays as dropped", DB.pos.Plain[3] == 140
	and DB.pos.Plain[4] == 477)
rect(_G.WackyBarsShift, 440, 380, 300, 100)
rect(_G.WackyBarsPlain, 136, 377, 300, 100)
mover.__scripts.OnDragStart(mover)
mover.__scripts.OnDragStop(mover)
check("corner: bottom right onto its bottom left, both ways", DB.pos.Plain[3] == 140 and DB.pos.Plain[4] == 480)
rect(_G.WackyBarsShift, 5000, 5000, 10, 10)
check("dragging selects the bar (gold)", mover.bg and true)
rect(_G.WackyBarsPlain, 140, 372, 300, 100)
_G.WackyBarsMove.__scripts.OnKeyDown(_G.WackyBarsMove, "UP")
check("arrow up nudges the selected bar 1 pixel", DB.pos.Plain[3] == 140 and DB.pos.Plain[4] == 473)
shift = true
_G.WackyBarsMove.__scripts.OnKeyDown(_G.WackyBarsMove, "LEFT")
shift = false
check("Shift + arrow left: 10 pixels", DB.pos.Plain[3] == 130)
-- Size, each bar its own: picking a bar shows the slider; the top left corner stays.
check("the picked bar's size slider shows", _G.WackyBarsSize:IsShown())
rect(_G.WackyBarsPlain, 130, 372, 300, 100)
_G.WackyBarsSizeSlider.__scripts.OnValueChanged(_G.WackyBarsSizeSlider, 1.23)
check("size 1.25 (steps of 5) for the keyboard only, its top left kept", DB.sizes.Plain == 1.25 and DB.sizes.MousePlain == nil
	and _G.WackyBarsPlain.__scale == 1.25 and math.abs(DB.pos.Plain[3] * 1.25 - 130) < 0.01
	and math.abs(DB.pos.Plain[4] * 1.25 - 472) < 0.01)
_G.WackyBarsSizeSlider.__scripts.OnValueChanged(_G.WackyBarsSizeSlider, 1)
check("back to 100%: no size kept", DB.sizes.Plain == nil)
DB.pos.MousePlain = nil
rect(_G.WackyBarsMousePlain, 700, 300, 200, 250)
_G.WackyBarsMoveMousePlain.__scripts.OnMouseDown(_G.WackyBarsMoveMousePlain)
_G.WackyBarsSizeSlider.__scripts.OnValueChanged(_G.WackyBarsSizeSlider, 1.5)
check("sizing a bar never moved keeps its top left too (it slid before)", DB.pos.MousePlain
	and math.abs(DB.pos.MousePlain[3] * 1.5 - 700) < 0.01 and math.abs(DB.pos.MousePlain[4] * 1.5 - 550) < 0.01)
_G.WackyBarsSizeSlider.__scripts.OnValueChanged(_G.WackyBarsSizeSlider, 1)
_G.WackyBarsMovePlain.__scripts.OnMouseDown(_G.WackyBarsMovePlain)
local lines = 0
for _, f in ipairs(M.frames) do if f.__parent == _G.WackyBarsMove and f.__kind == "CreateTexture" and f.__shown then lines = lines + 1 end end
check("move mode draws the grid", lines > 10)
-- Esc in the middle of a drag: the bar stops and keeps its place, the lines go.
rect(_G.WackyBarsPlain, 150, 380, 300, 100)
mover.__scripts.OnDragStart(mover)
local stopped = false
rawset(_G.WackyBarsPlain, "StopMovingOrSizing", function(s) stopped = true; s.__points = { { "BOTTOMLEFT", UIParent, "BOTTOMLEFT", 222, 333 } } end)
_G.WackyBarsMove.__scripts.OnKeyDown(_G.WackyBarsMove, "ESCAPE")
check("Esc finishes moving", not _G.WackyBarsMove:IsShown())
check("Esc mid drag: the bar stops, keeps where it was, no drag work left", stopped and DB.pos.Plain[3] == 222
	and mover.__scripts.OnUpdate == nil)
mover.__scripts.OnDragStop(mover) -- (the late drop from the hidden box does nothing)
check("a late drop afterwards changes nothing", DB.pos.Plain[3] == 222)
-- A bar switched on while Move bars is open gets its box.
DB.off.MouseAlt = true
SlashCmdList.WACKYBARS("status")
_G.WackyBars_ToggleMove()
local altBox = _G.WackyBarsMoveMouseAlt
check("an off bar has no box", not altBox.__shown)
DB.off.MouseAlt = nil
SlashCmdList.WACKYBARS("status")
check("switched on while moving: its box shows", altBox.__shown)
_G.WackyBarsMove.__scripts.OnKeyDown(_G.WackyBarsMove, "ESCAPE")
-- the game's Edit Mode brings the boxes up and takes them away
local em = _G.EditModeManagerFrame
check("hooked into the game's Edit Mode", em.__scripts.OnShow ~= nil)
em.__scripts.OnShow(em)
check("opening Edit Mode shows WackyBars' boxes", _G.WackyBarsMove:IsShown())
em.__scripts.OnHide(em)
check("closing it takes them away", not _G.WackyBarsMove:IsShown())

-- Options: switch the Ctrl bar off.
SlashCmdList.WACKYBARS("")
check("/wbars opens the options window", _G.WackyBarsOptions and _G.WackyBarsOptions:IsShown())
DB.keys = {}
DB.off.Ctrl = true
SlashCmdList.WACKYBARS("status")
check("an off bar hides and sets no keys", not _G.WackyBarsCtrl:IsShown() and overrides["CTRL-Y"] == nil)
check("... and its buttons are emptied (left out of the library's passes)", _G.WackyBarsCtrlQ:GetAction("0") == "empty"
	and _G.WackyBarsCtrlQ:GetAttribute("state") == "0" and not _G.WackyBarsCtrlQ.__shown)
check("game bars stay tucked while another WackyBars bar shows", _G.MultiBar6:GetParent() ~= UIParent)
DB.off.Ctrl = nil
DB.off.Shift = true
SlashCmdList.WACKYBARS("status")
check("a bar switched off gives its empty spare slots to the others", DB.spare.Ctrl1 ~= nil
	and DB.spare.ShiftY == nil)
DB.off.Shift = nil

-- The options: a box per bar (keyboard and mouse side by side, a row per modifier), Hypershift under them; one page (the
-- Alt boxes went to QuietHUD's Show with Alt column, Nov 10).
local boxes = {}
for _, f in ipairs(M.frames) do
	if M.inOptions(f) and f.__template == "UICheckButtonTemplate" then boxes[#boxes + 1] = f end
end
local shiftBox = boxes[3] -- (Plain keyboard, Plain mouse, Shift keyboard, ...: Plain has no Only while held box)
shiftBox.__scripts.OnClick(shiftBox)
check("the Shift keyboard box switches that bar off", DB.off.Shift and not _G.WackyBarsShift:IsShown())
shiftBox.__scripts.OnClick(shiftBox)
check("and on again", not DB.off.Shift and _G.WackyBarsShift:IsShown())
check("no Alt boxes of its own any more (QuietHUD's Show with Alt column)", DB.noPeek == nil
	and _G.WackyBarsHoldPlain1.qhudNoPeek == nil)
check("no mouse over or fight settings of its own (QuietHUD's job)", DB.mouseover == nil and DB.combatHide == nil
	and _G.WackyBarsPlain.__alpha ~= 0)
-- Every bar off: the game's bars are back.
for _, bar in ipairs({ "Plain", "Shift", "Ctrl", "Alt", "MousePlain", "MouseShift", "MouseCtrl", "MouseAlt", "MouseHyper" }) do
	DB.off[bar] = true
end
SlashCmdList.WACKYBARS("status")
check("every WackyBars bar off: the game's bars come back", _G.MainActionBar:GetParent() == UIParent
	and _G.MultiBar7:GetParent() == UIParent)
DB.off = {}
SlashCmdList.WACKYBARS("status")

-- The edge buttons and the wheel click off (two boxes): gone from every bar, no key, the mouse bar closes up.
local h0 = _G.WackyBarsMousePlain.__h
DB.noEdges, DB.noWheel = true, true
SlashCmdList.WACKYBARS("status")
check("edges and wheel click off: hidden, no keys, no spare slots", not _G.WackyBarsMousePlainEdge1.__shown
	and not _G.WackyBarsMouseShiftWheel.__shown and overrides.NUMPADMULTIPLY == nil and DB.spare.MouseHyperEdge1 == nil)
check("the mouse bar closes up (one row less, no column on the left)", _G.WackyBarsMousePlain.__h < h0
	and x("WackyBarsMousePlainSide1") == 0)
DB.noEdges, DB.noWheel = nil, nil
SlashCmdList.WACKYBARS("status")
check("back on: they come back", _G.WackyBarsMousePlainWheel.__shown and _G.WackyBarsMousePlain.__h == h0)

-- The Caps key off per bar (Keys tab, Caps Lock button on: a box per keyboard bar): gone from that bar only, its row closes
-- up, no key, no spare slot.
local capsBox
for _, f in ipairs(M.frames) do
	if M.inOptions(f) and f.__kind == "CreateFontString" and f.__text == "Plain" and f.__points[1][1] == "LEFT" then
		capsBox = f.__points[1][2]
	end
end
local w0, a0, sw0 = _G.WackyBarsPlain.__w, x("WackyBarsPlainA"), _G.WackyBarsShift.__w
check("the Caps column starts ticked", capsBox.__checked ~= false and DB.noCaps == nil)
capsBox.__scripts.OnClick(capsBox)
check("Plain's Caps box unticked: DB.noCaps.Plain", DB.noCaps and DB.noCaps.Plain == true and not DB.noCaps.Shift)
check("Caps gone from the plain bar, the Shift bar keeps its own", not _G.WackyBarsPlainCaps.__shown and _G.WackyBarsShift.__w == sw0)
check("the plain bar closes up (A moves left, the bar gets narrower)", x("WackyBarsPlainA") < a0
	and _G.WackyBarsPlain.__w < w0)
check("no spare slot or key for the gone Caps", DB.spare.PlainCaps == nil and overrides["\\"] == nil)
capsBox.__scripts.OnClick(capsBox)
check("ticked again: back, DB.noCaps cleared", _G.WackyBarsPlainCaps.__shown and DB.noCaps == nil
	and _G.WackyBarsPlain.__w == w0)
-- The other keys stay where they are on the screen when Caps, the edges or the wheel click go or come back (his Nov 19
-- screenshot: Caps back on pushed the keyboard into the mouse bar). The bar's saved place moves the other way instead.
DB.pos.Plain = { "TOPLEFT", "BOTTOMLEFT", 100, 500 }
SlashCmdList.WACKYBARS("status")
local aAt = DB.pos.Plain[3] + x("WackyBarsPlainA")
capsBox.__scripts.OnClick(capsBox)
check("Caps off: A stays put on the screen (the place moved right by what the row closed up)",
	math.abs(DB.pos.Plain[3] + x("WackyBarsPlainA") - aAt) < 0.01 and DB.pos.Plain[3] > 100 and DB.pos.Plain[4] == 500)
capsBox.__scripts.OnClick(capsBox)
check("Caps back on: A still put, the place back where it was", math.abs(DB.pos.Plain[3] + x("WackyBarsPlainA") - aAt) < 0.01
	and math.abs(DB.pos.Plain[3] - 100) < 0.01)
DB.pos.MousePlain = { "CENTER", "CENTER", 0, 0 }
SlashCmdList.WACKYBARS("status")
local function side1()
	local f = _G.WackyBarsMousePlain
	local p = DB.pos.MousePlain
	return p[3] - f.__w / 2 + x("WackyBarsMousePlainSide1"), p[4] + f.__h / 2 + y("WackyBarsMousePlainSide1")
end
local sx0, sy0 = side1()
DB.noEdges, DB.noWheel = true, true
SlashCmdList.WACKYBARS("status")
local sx1, sy1 = side1()
check("edges and wheel click off, a bar placed by its middle: side 1 stays put both ways",
	math.abs(sx1 - sx0) < 0.01 and math.abs(sy1 - sy0) < 0.01)
DB.noEdges, DB.noWheel = nil, nil
SlashCmdList.WACKYBARS("status")
local sx2, sy2 = side1()
check("... and back on", math.abs(sx2 - sx0) < 0.01 and math.abs(sy2 - sy0) < 0.01 and math.abs(DB.pos.MousePlain[3]) < 0.01
	and math.abs(DB.pos.MousePlain[4]) < 0.01)
DB.pos.Plain, DB.pos.MousePlain = nil, nil
SlashCmdList.WACKYBARS("status")

-- Labels with their modifier (a box, off by default).
check("by default the Shift bar reads E (no s)", _G.WackyBarsShiftE.HotKey.__text == "E")
DB.mods = true
SlashCmdList.WACKYBARS("status")
check("with the box: sE on Shift, cQ on Ctrl, h1 on Hypershift, W stays W", _G.WackyBarsShiftE.HotKey.__text == "sE"
	and _G.WackyBarsCtrlQ.HotKey.__text == "cQ"
	and _G.WackyBarsMouseHyperSide1.HotKey.__text == "h1" and _G.WackyBarsPlainW.HotKey.__text == "W"
	and _G.WackyBarsPlainWheelUp.HotKey.__text == "sWU")
DB.mods = nil
SlashCmdList.WACKYBARS("status")

-- A key given to a button leaves a button on a bar that is off too (switching that bar on must not take it back).
DB.keys.ShiftQ = "CTRL-J"
DB.off.Shift = true
SlashCmdList.WACKYBARS("status")
_G.WackyBars_ToggleEdit()
rawset(_G.WackyBarsPlain2, "IsMouseOver", function() return true end)
edit.__scripts.OnUpdate(edit)
rawset(_G, "IsControlKeyDown", function() return true end)
edit.__scripts.OnKeyDown(edit, "J")
rawset(_G, "IsControlKeyDown", function() return false end)
rawset(_G.WackyBarsPlain2, "IsMouseOver", function() return false end)
edit.__scripts.OnUpdate(edit)
edit.__scripts.OnKeyDown(edit, "ESCAPE")
DB.off.Shift = nil
SlashCmdList.WACKYBARS("status")
check("Ctrl + J went to 2; the off Shift bar's Q lost it, also once switched on", DB.keys.Plain2 == "CTRL-J"
	and DB.keys.ShiftQ ~= "CTRL-J" and overrides["CTRL-J"] and overrides["CTRL-J"].click == "WackyBarsPlain2")
DB.keys = {}
SlashCmdList.WACKYBARS("status")

-- Combat: nothing changes until it ends.
DB.keys.PlainQ = false
SlashCmdList.WACKYBARS("status")
check("Q cleared: bound to nothing", overrides.Q and overrides.Q.click == "WackyBarsNone")
combat = true
M.fire("PLAYER_REGEN_DISABLED")
SlashCmdList.WACKYBARS("reset")
check("in a fight the keys wait", overrides.Q and overrides.Q.click == "WackyBarsNone")
combat = false
M.fire("PLAYER_REGEN_ENABLED")
check("after the fight the reset is in", overrides.Q == nil and DB.pos.Plain == nil)
DB.pos.Plain = { "TOPLEFT", "BOTTOMLEFT", 100, 400 }
SlashCmdList.WACKYBARS("status")
rect(_G.WackyBarsPlain, 100, 300, 300, 100)
SlashCmdList.WACKYBARS("scale 1.5")
check("/wbars scale sets every bar", DB.sizes.Plain == 1.5 and DB.sizes.MouseHyper == 1.5)
check("... and a placed bar keeps its top left (not moved to the old offsets at the new size)",
	math.abs(DB.pos.Plain[3] * 1.5 - 100) < 0.01 and math.abs(DB.pos.Plain[4] * 1.5 - 400) < 0.01)
DB.pos.Plain = nil
SlashCmdList.WACKYBARS("scale auto")
check("/wbars scale auto: all back", next(DB.sizes) == nil)

-- You bind Y in the game's Key Bindings: it follows. You switch to WASD: the arrows follow.
binds.Y = "MULTIACTIONBAR1BUTTON1"
M.fire("UPDATE_BINDINGS")
check("Y now shows slot 61 and has no override", attr("WackyBarsPlainY", "action") == 61 and overrides.Y == nil)
local aSlot = DB.spare.PlainA
if aSlot then actions[aSlot] = true end -- (a spell sits in A's spare slot, then A becomes strafe left)
binds.E, binds.S, binds.D, binds.F = "", "MOVEBACKWARD", "STRAFERIGHT", ""
binds.W, binds.A = "MOVEFORWARD", "STRAFELEFT"
M.fire("UPDATE_BINDINGS")
check("WASD: W A S D are arrows", arrowShown("WackyBarsPlainW") and arrowShown("WackyBarsPlainA") and arrowShown("WackyBarsPlainS")
	and arrowShown("WackyBarsPlainD"))
check("A had a spell in its spare slot and now moves you: no button, no click override (it strafes)", aSlot ~= nil
	and not _G.WackyBarsPlainA.__shown and (overrides.A == nil or overrides.A.click == nil) and DB.spare.PlainA == aSlot)
DB.moveKeys = "ESDF"
SlashCmdList.WACKYBARS("status")
check("Movement keys set to ESDF in the options: E S D F show arrows whatever the bindings say", arrowShown("WackyBarsPlainE")
	and arrowShown("WackyBarsPlainF") and not arrowShown("WackyBarsPlainW"))
DB.moveKeys = nil
SlashCmdList.WACKYBARS("status")
check("WASD: E and F are buttons again, with spare slots", _G.WackyBarsPlainE.__shown and DB.spare.PlainE ~= nil and not arrowShown("WackyBarsPlainE"))

-- The pet bar: Alt + side 1 and 2 are pet keys in Key Bindings (his Naga, Nov 10). Those two spots on the Alt mouse bar show
-- the game's own pet buttons (they change with the pet), the rest of the bar stays action buttons, the game's pet bar is
-- tucked away; unbound again, everything goes back.
rawset(_G, "hooksecurefunc", function(t, name, fn)
	if type(t) ~= "table" then return end
	local old = t[name]
	rawset(t, name, function(...) if old then old(...) end fn(...) end)
end)
local petBar = M.newObj("Frame", "PetActionBar")
local function petPart(pb, w, h, atlas)
	local t = M.newObj("Texture", nil, pb)
	t.__w, t.__h, t.__atlas = w, h, atlas
	t.__points = { { "TOPLEFT", pb, "TOPLEFT", 0, 0 } }
	rawset(t, "GetSize", function(s2) return s2.__w, s2.__h end)
	rawset(t, "GetNumPoints", function(s2) return #s2.__points end)
	rawset(t, "GetAtlas", function(s2) return s2.__atlas end)
	rawset(t, "SetVertexColor", function(s2, r, g, b) s2.__vc = { r, g, b }; s2.__grad = nil end)
	rawset(t, "GetVertexColor", function(s2) local v = s2.__vc or { 1, 1, 1 }; return v[1], v[2], v[3], 1 end)
	rawset(t, "SetDesaturated", function(s2, v) s2.__desat = v end)
	rawset(t, "IsDesaturated", function(s2) return s2.__desat end)
	rawset(t, "SetGradient", function(s2, o, c0, c1) s2.__grad = { o, c0, c1 } end)
	rawset(t, "GetDrawLayer", function() return "OVERLAY", 0 end)
	return t
end
for n = 1, 10 do
	local c = M.newObj("Frame", "PetActionBarButtonContainer" .. n, petBar)
	local pb = M.newObj("CheckButton", "PetActionButton" .. n, c)
	pb.__w, pb.__h = 30, 30
	rawset(pb, "container", c)
	rawset(pb, "icon", M.newObj("Texture", nil, pb))
	for k, v in pairs({ NormalTexture = { 35, 35, "UI-HUD-ActionBar-IconFrame-AddRow" }, PushedTexture = { 35, 35,
		"UI-HUD-ActionBar-IconFrame-AddRow-Down" }, HighlightTexture = { 31.6, 30.9 }, CheckedTexture = { 31.6, 30.9 },
		Flash = { 31.6, 30.9 }, Border = { 31.6, 30.9 }, NewActionTexture = { 31.6, 30.9 }, SpellHighlightTexture = { 31.6, 30.9 },
		IconMask = { 45, 45 }, SlotArt = { 30, 30 }, SlotBackground = { 30, 30 } }) do
		rawset(pb, k, petPart(pb, v[1], v[2], v[3]))
	end
	pb.IconMask.__points = { { "CENTER", pb.icon, "CENTER", 0, 0 } }
	pb.SlotArt.__shown = false
	pb.NormalTexture:SetVertexColor(0.3, 0.3, 0.3) -- (BetterBlizzFrames' dark on the game's pet bar)
	for _, k in ipairs({ "NormalTexture", "PushedTexture", "HighlightTexture", "CheckedTexture" }) do
		rawset(pb, "Get" .. k, function(s2) return rawget(s2, k) end)
	end
	rawset(pb, "SetNormalAtlas", function(s2, a) s2.NormalTexture.__atlas = a end)
	rawset(pb, "SetPushedAtlas", function(s2, a) s2.PushedTexture.__atlas = a end)
	rawset(pb, "SetIgnoreParentAlpha", function(s2, v) s2.__ignoreParentAlpha = v end)
	local hk = M.newObj("FontString", nil, pb)
	rawset(hk, "SetText", function(s, t) s.__text = t end)
	rawset(pb, "HotKey", hk)
	rawset(pb, "SetHotkeys", function(s) s.HotKey:SetText("game") end)
end
binds["ALT-F1"], binds["ALT-F2"] = "BONUSACTIONBUTTON1", "BONUSACTIONBUTTON2"
M.fire("UPDATE_BINDINGS")
local pet1, petSpot = _G.PetActionButton1, _G.WackyBarsMouseAltSide1
check("Alt + side 1 is a pet key: the game's pet button 1 sits in its spot", pet1:GetParent() == _G.WackyBarsPetMouseAlt
	and pet1.__points[#pet1.__points][2] == petSpot and _G.PetActionButton2:GetParent() == _G.WackyBarsPetMouseAlt
	and _G.WackyBarsPetMouseAlt:GetParent() == _G.WackyBarsHoldMouseAlt9)
check("... sized to the spot, labelled like it, WackyBars' own button hidden (one key label), no spare slot",
	math.abs(pet1.__scale * 30 - petSpot:GetHeight()) < 0.01 and pet1.HotKey.__text == "1" and not petSpot.__shown
	and petSpot.wb.slot == nil)
check("... the pet button shows whenever a pet is out, by a rule of its own (his \"i swapped pets now all his abilities are gone\")",
	drivers[pet1] and drivers[pet1].visibility == "[petbattle][vehicleui][overridebar][possessbar] hide; [@pet,exists] show; hide")
-- his pet has nothing in slot 9: the game hides that pet button, the spot keeps its empty slot (his "9 disappeared")
binds["ALT-F9"] = "BONUSACTIONBUTTON9"
M.fire("UPDATE_BINDINGS")
_G.PetActionButton9:Hide() -- (the game: an empty pet slot's button is hidden)
check("a pet key whose pet slot is empty: its pet button shows anyway, as an empty slot, by its rule (his \"9 disappeared\")",
	drivers[_G.PetActionButton9] and drivers[_G.PetActionButton9].visibility == "[petbattle][vehicleui][overridebar][possessbar] hide; [@pet,exists] show; hide")
binds["ALT-F9"] = nil
M.fire("UPDATE_BINDINGS")
pet1:SetHotkeys()
check("... the game's key text is replaced again after a binding change", pet1.HotKey.__text == "1")
check("... no override: the key stays the game's pet key", overrides["ALT-F1"] == nil)
check("... they show only with a pet, not on a vehicle, override or possess bar or in a pet battle",
	drivers[_G.WackyBarsPetMouseAlt] and drivers[_G.WackyBarsPetMouseAlt].visibility
	== "[petbattle][vehicleui][overridebar][possessbar] hide; [@pet,exists] show; hide" and not drivers[_G.WackyBarsHoldMouseAlt9])
check("... and only the bar holding pet buttons runs that check (none on the others)", not (drivers[_G.WackyBarsPetPlain]
	and drivers[_G.WackyBarsPetPlain].visibility) and not (drivers[_G.WackyBarsPetMousePlain]
	and drivers[_G.WackyBarsPetMousePlain].visibility))
do -- the game's pet button takes the frame of the buttons round it, scaled for its own 30 (art review Nov 10)
	local k = 30 / 45
	local nt = pet1.NormalTexture
	local np = nt.__points[#nt.__points]
	local mp = pet1.IconMask.__points[#pet1.IconMask.__points]
	check("... the pet button gets the shadowless frame of its neighbours, 46 x 45 scaled to its 30, at its top left",
		nt.__atlas == "UI-HUD-ActionBar-IconFrame" and math.abs(nt.__w - 46 * k) < 0.01 and math.abs(nt.__h - 30) < 0.01
		and np[1] == "TOPLEFT" and np[2] == pet1 and pet1.PushedTexture.__atlas == "UI-HUD-ActionBar-IconFrame-Down")
	check("... its icon mask the game's 45 size scaled to 30 (from WackyBars' own buttons, not its own 45), on the icon",
		math.abs(pet1.IconMask.__w - 58 * k) < 0.01 and mp[1] == "CENTER" and mp[2] == pet1.icon)
	check("... a plain dark slot like its neighbours (Bar art off)", pet1.SlotBackground.__shown == true and pet1.SlotArt.__shown == false)
end
rawset(_G, "CreateColor", function(r, g, b, a) return { r = r, g = g, b = b, a = a } end)
DB.look = "gradient"
SlashCmdList.WACKYBARS("status")
do
	local g = pet1.NormalTexture.__grad
	local g2 = pet1.PushedTexture.__grad
	-- (the spot's own left and width: the fake frames all sit at 0, so the slice is the whole bar's left end, never a
	-- squashed or negative one from the pet button's scaled units)
	check("Purple to pink: the pet button gets its spot's slice, its pressed frame too", g and g2 and g[2].r >= 0xBD / 255 - 0.01
		and pet1.NormalTexture.__desat == true)
end
do -- (a stand-in Action Bar 1 for this one check, BetterBlizzFrames' dark on it; the look checks below make their own)
	local ab = M.newObj("CheckButton", "ActionButton1")
	ab.__w, ab.__h = 45, 45
	local ref = petPart(ab, 51, 51, "UI-HUD-ActionBar-IconFrame-AddRow")
	ref:SetVertexColor(0.2, 0.2, 0.2)
	rawset(ab, "GetNormalTexture", function() return ref end)
	DB.look = nil
	SlashCmdList.WACKYBARS("status")
	check("Default: the pet button takes Action Bar 1's colour like its neighbours, the gradient gone",
		pet1.NormalTexture.__grad == nil and pet1.NormalTexture.__vc and pet1.NormalTexture.__vc[1] == 0.2)
	rawset(_G, "ActionButton1", nil)
end
-- Edit keys: a pet key's spot shows faint under its pet button, so it can be hovered, given a key or hidden; both at full
SlashCmdList.WACKYBARS("edit")
check("Edit keys: the pet key's spot shows faint and empty (reachable), its pet button at full", petSpot.__shown == true
	and math.abs(petSpot.__alpha - 0.35) < 0.01 and pet1.__ignoreParentAlpha == true)
SlashCmdList.WACKYBARS("edit")
check("... done editing: the spot hidden again, the pet button follows QuietHUD's fade again", petSpot.__shown == false
	and pet1.__ignoreParentAlpha == false)
local inHolder9 = {}
for _, b in ipairs(_G.WackyBarsHoldMouseAlt9.qhudButtons) do inHolder9[b] = true end
check("... the whole Alt mouse bar goes with QuietHUD's Pet bar row (holder 9): the pet buttons and the extra buttons",
	inHolder9[pet1] and inHolder9[_G.WackyBarsMouseAltEdge1] and _G.WackyBarsMouseAltEdge1:GetParent() == _G.WackyBarsHoldMouseAlt9
	and #_G.WackyBarsHoldMouseAlt5.qhudButtons == 0)
check("... the plain mouse bar still goes with its own row", _G.WackyBarsMousePlainSide1:GetParent() ~= _G.WackyBarsHoldMousePlain9)
check("pet slot 3 has no key here: stays in the game's bar", _G.PetActionButton3:GetParent() == _G.PetActionBarButtonContainer3)
check("the other Alt mouse spots stay action buttons", _G.WackyBarsMouseAltSide11.wb.kind ~= "pet" and _G.WackyBarsMouseAltEdge1.wb.kind ~= "pet")
check("the game's pet bar is tucked away", petBar:GetParent() ~= UIParent)
-- Fill empty pet slots (his "fine then make a button that does it", Nov 10 night): his Voidwalker's bar is set up, his Imp's
-- held only Phase Shift. The button fills the Imp's empty slots from its spellbook the way dragging does: commands on the
-- keys they have on the Voidwalker, abilities on the spots first, nothing moved, and it says what did not fit.
do
	local saved, names = {}, { "PetHasActionBar", "GetPetActionInfo", "GetCursorInfo", "ClearCursor", "PickupPetAction",
		"C_SpellBook", "C_ActionBar", "C_PetInfo", "PET_ACTION_ATTACK", "PET_ACTION_FOLLOW", "PET_ACTION_MOVE_TO",
		"PET_ACTION_WAIT", "PET_MODE_ASSIST", "PET_MODE_DEFENSIVEASSIST", "PET_MODE_PASSIVE" }
	for _, k in ipairs(names) do saved[k] = rawget(_G, k) end
	local savedEnum = rawget(_G, "Enum")
	local STR = { PET_ACTION_ATTACK = "Attack", PET_ACTION_FOLLOW = "Follow", PET_ACTION_MOVE_TO = "Move To",
		PET_ACTION_WAIT = "Stay", PET_MODE_ASSIST = "Assist", PET_MODE_DEFENSIVEASSIST = "Defensive", PET_MODE_PASSIVE = "Passive" }
	for k, v in pairs(STR) do rawset(_G, k, v) end
	-- the pet bar as the game keeps it: per slot a command (its token) or an ability; a pet action id each
	local bar, cursor = {}, nil
	local ID = { PET_ACTION_ATTACK = 101, PET_ACTION_FOLLOW = 102, PET_ACTION_MOVE_TO = 103, PET_ACTION_WAIT = 104,
		PET_MODE_ASSIST = 105, PET_MODE_DEFENSIVEASSIST = 106, PET_MODE_PASSIVE = 107 }
	local function cmd(t) return { name = t, tok = true, id = ID[t] } end
	local function ab(n, sid) return { name = n, sid = sid, id = sid } end
	rawset(_G, "PetHasActionBar", function() return true end)
	rawset(_G, "GetPetActionInfo", function(i)
		local e = bar[i]
		if e then return e.name, "tex", e.tok or false, false, true, false, e.sid end
	end)
	rawset(_G, "GetCursorInfo", function() if cursor then return "petaction", cursor.id end end)
	rawset(_G, "ClearCursor", function() cursor = nil end)
	rawset(_G, "PickupPetAction", function(i) bar[i], cursor = cursor, bar[i] end)
	local book = {}
	local E = setmetatable({ SpellBookSpellBank = { Player = 0, Pet = 1 },
		SpellBookItemType = { None = 0, Spell = 1, FutureSpell = 2, PetAction = 3, Flyout = 4 },
		ActionBarSet = { None = 0, Mkb = 1, Gamepad = 2, All = 3 } }, { __index = savedEnum })
	rawset(_G, "Enum", E)
	rawset(_G, "C_SpellBook", {
		HasPetSpells = function() if #book > 0 then return #book, "DEMON" end end,
		GetSpellBookItemInfo = function(i, bank)
			local e = bank == 1 and book[i]
			if e then return { actionID = e.it.id, spellID = e.it.sid, itemType = 3, name = e.label, subName = "",
				iconID = 1, isPassive = false, isOffSpec = false } end
		end,
		PickupSpellBookItem = function(i, bank) if bank == 1 and book[i] then cursor = book[i].it end end,
	})
	-- the game's answer for where a pet action sits: its mouse and keyboard bar (set 1), and asked without a set (or for all
	-- of them) its gamepad bar too, which keeps the pet's whole default layout out of sight
	local gamepad = {}
	local asked = {}
	rawset(_G, "C_ActionBar", setmetatable({ GetPetActionPetBarIndices = function(id, set)
		asked[#asked + 1] = set
		local out = {}
		for i = 1, 10 do if bar[i] and bar[i].id == id then out[#out + 1] = i end end
		if set ~= 1 then for i = 1, 10 do if gamepad[i] and gamepad[i].id == id then out[#out + 1] = i end end end
		if #out > 0 then return out end
	end }, { __index = saved.C_ActionBar }))
	rawset(_G, "C_PetInfo", { IsPetActionPassive = function(id) return id == 999 end })
	local function said() return M.printed and M.printed[#M.printed] or "" end
	-- his keys: Alt + side 1 and 2 (pet slots 1 and 2) and Alt + side 3 on pet slot 5
	binds["ALT-F3"] = "BONUSACTIONBUTTON5"
	M.fire("UPDATE_BINDINGS")
	-- his Voidwalker out: the bar is remembered
	bar = { cmd("PET_MODE_DEFENSIVEASSIST"), cmd("PET_ACTION_WAIT"), ab("Sacrifice", 7812), cmd("PET_MODE_ASSIST"),
		ab("Torment", 3716), cmd("PET_MODE_PASSIVE"), cmd("PET_ACTION_ATTACK"), cmd("PET_ACTION_FOLLOW"),
		cmd("PET_ACTION_MOVE_TO") }
	M.fire("PET_BAR_UPDATE")
	M.flushTimers()
	-- his Imp out: only Phase Shift on its bar; its spellbook has the commands, four abilities and a passive one
	bar = { ab("Phase Shift", 4511) }
	book = {}
	for _, t in ipairs({ "PET_ACTION_ATTACK", "PET_ACTION_FOLLOW", "PET_ACTION_MOVE_TO", "PET_ACTION_WAIT", "PET_MODE_ASSIST",
		"PET_MODE_DEFENSIVEASSIST", "PET_MODE_PASSIVE" }) do book[#book + 1] = { label = STR[t], it = cmd(t) } end
	for _, a in ipairs({ { "Firebolt", 3110 }, { "Blood Pact", 6307 }, { "Fire Shield", 2947 }, { "Phase Shift", 4511 },
		{ "Some Passive", 999 } }) do book[#book + 1] = { label = a[1], it = ab(a[1], a[2]) } end
	-- (the gamepad bar keeps the Imp's whole default layout: commands and abilities in every slot)
	for i, t in ipairs({ "PET_ACTION_ATTACK", "PET_ACTION_FOLLOW", "PET_ACTION_MOVE_TO", "PET_MODE_ASSIST", "PET_MODE_DEFENSIVEASSIST",
		"PET_MODE_PASSIVE", "PET_ACTION_WAIT" }) do gamepad[i] = cmd(t) end
	gamepad[8], gamepad[9], gamepad[10] = ab("Firebolt", 3110), ab("Blood Pact", 6307), ab("Fire Shield", 2947)
	M.fire("PET_BAR_UPDATE")
	M.flushTimers()
	SlashCmdList.WACKYBARS("fillpet")
	local function at(i) return bar[i] and bar[i].name end
	local onlyMkb = #asked > 0
	for _, set in ipairs(asked) do if set ~= 1 then onlyMkb = false end end
	check("Fill empty pet slots: it asks the game about the mouse and keyboard pet bar only, never the hidden gamepad one (his"
		.. " Imp's \"nothing missing\", Nov 10 night)", onlyMkb and not said():find("nothing missing", 1, true))
	check("Fill empty pet slots: the commands go on the keys they have on the Voidwalker (Attack 7, Follow 8, Move To 9, ...)",
		at(7) == "PET_ACTION_ATTACK" and at(8) == "PET_ACTION_FOLLOW" and at(9) == "PET_ACTION_MOVE_TO"
		and at(2) == "PET_ACTION_WAIT" and at(4) == "PET_MODE_ASSIST" and at(6) == "PET_MODE_PASSIVE")
	check("... the Imp's abilities: the empty slot on a spot first (Firebolt on Alt + side 3), then the others",
		at(5) == "Firebolt" and at(3) == "Blood Pact" and at(10) == "Fire Shield")
	local passiveOn = false
	for i = 1, 10 do if bar[i] and bar[i].id == 999 then passiveOn = true end end
	check("... Phase Shift stays in slot 1, no second Phase Shift, nothing passive, nothing left on the cursor",
		at(1) == "Phase Shift" and not passiveOn and cursor == nil)
	check("... it says what has no key and what did not fit (Defensive: its slot 1 holds Phase Shift, 11 for 10 slots)",
		said():find("No room left for: Defensive.", 1, true) ~= nil and said():find("Fire Shield (slot 10)", 1, true) ~= nil
		and said():find("filled 9 empty pet slots", 1, true) ~= nil)
	SlashCmdList.WACKYBARS("fillpet")
	check("... pressed again: the bar is full, it says so", said():find("this pet's bar is full", 1, true) ~= nil)
	-- in a fight, or with something on the cursor: nothing happens
	bar = { ab("Phase Shift", 4511) }
	combat = true
	SlashCmdList.WACKYBARS("fillpet")
	local fight = said():find("after the fight", 1, true) ~= nil and at(7) == nil
	combat = false
	cursor = ab("Firebolt", 3110)
	SlashCmdList.WACKYBARS("fillpet")
	check("... in a fight, or with something on the cursor: it refuses and changes nothing", fight and at(7) == nil
		and said():find("put down what is on your cursor first", 1, true) ~= nil and cursor and cursor.name == "Firebolt")
	cursor = nil
	-- nothing remembered yet (no pet with a set-up bar seen): it asks first; pressed again soon, it fills in order
	DB.petSlots = nil
	SlashCmdList.WACKYBARS("fillpet")
	check("nothing remembered yet: it asks for a set-up pet first and changes nothing", at(2) == nil and at(7) == nil
		and said():find("no pet bar remembered yet", 1, true) ~= nil)
	SlashCmdList.WACKYBARS("fillpet")
	check("... pressed again right away: it fills in order (spots first) and says what did not fit", at(2) == "Firebolt"
		and at(5) == "Blood Pact" and at(3) == "Fire Shield" and at(4) == "PET_ACTION_ATTACK" and at(10) ~= nil
		and said():find("No room left for: Passive.", 1, true) ~= nil)
	binds["ALT-F3"] = nil
	M.fire("UPDATE_BINDINGS")
	for _, k in ipairs(names) do rawset(_G, k, saved[k]) end -- (also the ones that were not there: gone again)
	rawset(_G, "Enum", savedEnum)
end
binds["ALT-F1"], binds["ALT-F2"] = nil, nil
M.fire("UPDATE_BINDINGS")
check("pet keys unbound: the pet buttons and the game's pet bar are back", pet1:GetParent() == _G.PetActionBarButtonContainer1
	and pet1.__scale == 1 and pet1.HotKey.__text == "game" and petBar:GetParent() == UIParent)
do
	local nt = pet1.NormalTexture
	check("... the pet button has the game's own art and colour back (frame, mask, slots, BetterBlizzFrames' dark)",
		nt.__atlas == "UI-HUD-ActionBar-IconFrame-AddRow" and nt.__w == 35 and nt.__h == 35 and pet1.IconMask.__w == 45
		and pet1.SlotArt.__shown == false and pet1.SlotBackground.__shown == true and nt.__vc and nt.__vc[1] == 0.3
		and nt.__grad == nil and pet1.PushedTexture.__atlas == "UI-HUD-ActionBar-IconFrame-AddRow-Down")
	check("... and the pet buttons are the game's to show again (their rule gone, nothing left hidden by it)",
		not (drivers[pet1] and drivers[pet1].visibility) and pet1.__attrs.statehidden == nil)
	check("... and no bar runs the pet check any more", not (drivers[_G.WackyBarsPetMouseAlt]
		and drivers[_G.WackyBarsPetMouseAlt].visibility) and _G.WackyBarsPetMouseAlt.__shown == false)
end
check("... and the Alt mouse bar follows the mouse bar's row again", _G.WackyBarsMouseAltEdge1:GetParent() ~= _G.WackyBarsHoldMouseAlt9
	and #_G.WackyBarsHoldMouseAlt9.qhudButtons == 0)

-- The look (Nov 10): Default copies Action Bar 1's tint (BetterBlizzFrames' dark); Purple to pink sets a gradient slice.
rawset(_G, "CreateColor", function(r, g, b, a) return { r = r, g = g, b = b, a = a } end)
local function tex()
	local t = M.newObj("Texture")
	rawset(t, "SetGradient", function(s, o, c0, c1) s.__grad = { o, c0, c1 } end)
	rawset(t, "SetVertexColor", function(s, r, g, b) s.__vc = { r, g, b }; s.__grad = nil end)
	rawset(t, "GetVertexColor", function(s) local v = s.__vc or { 1, 1, 1 }; return v[1], v[2], v[3] end)
	rawset(t, "SetDesaturated", function(s, v) s.__desat = v end)
	rawset(t, "IsDesaturated", function(s) return s.__desat end)
	return t
end
local ab1 = M.newObj("CheckButton", "ActionButton1")
ab1.__w, ab1.__h = 45, 45 -- (his: 45, at Edit Mode's 100% icon size)
local refTex, qTex = tex(), tex()
refTex:SetVertexColor(0.2, 0.2, 0.2)
rawset(ab1, "GetNormalTexture", function() return refTex end)
for _, k in ipairs({ "SlotArt", "SlotBackground" }) do rawset(ab1, k, false) end
rawset(ab1, "GetPushedTexture", function() return nil end)
-- (the other buttons' frames are the fake template's, which keep no colour; Q's records it, below)
for _, v in pairs(_G) do
	if type(v) == "table" and rawget(v, "wb") then
		rawset(v, "GetNormalTexture", function() return nil end)
		rawset(v, "GetPushedTexture", function() return nil end)
		rawset(v, "SlotArt", false)
	end
end
rawset(_G.WackyBarsPlainQ, "GetNormalTexture", function() return qTex end)
-- the minimap ring, darkened by BetterBlizzFrames
local ring = tex()
ring:SetVertexColor(0.2, 0.2, 0.2)
rawset(_G, "MinimapCompassTexture", ring)
check("Default: the minimap ring is left alone", ring.__grad == nil and ring.__vc[1] == 0.2)
local arrowT = _G.WackyBarsPlainS.wb.arrowTex
rawset(arrowT, "SetGradient", function(s2, o, c0, c1) s2.__grad = { o, c0, c1 } end)
rawset(arrowT, "SetVertexColor", function(s2, r) s2.__vc = r; s2.__grad = nil end)
-- BetterBlizzFrames' classic minimap border in two pieces, left and right half of the map
local mapL, mapR = tex(), tex()
rawset(mapL, "GetLeft", function() return 0 end)
rawset(mapL, "GetRight", function() return 50 end)
rawset(mapR, "GetLeft", function() return 50 end)
rawset(mapR, "GetRight", function() return 100 end)
rawset(_G, "BBF", { classicMinimapTextures = { mapL, mapR } })
DB.look = "gradient"
SlashCmdList.WACKYBARS("status")
check("Purple to pink: the minimap border's two pieces each get their half of one gradient (they join in the middle)",
	mapL.__grad and mapR.__grad and math.abs(mapL.__grad[2].r - 0xBD / 255) < 0.01 and math.abs(mapR.__grad[3].b - 0xC6 / 255) < 0.01
	and math.abs(mapL.__grad[3].g - mapR.__grad[2].g) < 0.001 and mapL.__grad[3].g < 0x93 / 255 - 0.01)
check("Purple to pink: the movement arrows get their slice of the gradient", arrowT.__grad ~= nil and arrowT.__grad[1] == "HORIZONTAL")
check("Purple to pink: the minimap ring gets the whole gradient", ring.__grad and math.abs(ring.__grad[2].r - 0xBD / 255) < 0.01
	and math.abs(ring.__grad[3].b - 0xC6 / 255) < 0.01)
ring:SetVertexColor(0.3, 0.3, 0.3) -- (BetterBlizzFrames writes its dark again)
check("... BetterBlizzFrames writing its dark again: the gradient goes back on top", ring.__grad ~= nil)
local g = qTex.__grad
check("Purple to pink: Q's frame gets its slice of the bar's gradient (#BD93F9 at the bar's left, partway to #FF79C6)", g
	and g[1] == "HORIZONTAL" and g[2].r >= 0xBD / 255 - 0.01 and g[3].b < 0xF9 / 255 and g[3].b > 0xC6 / 255 and qTex.__desat == true)
DB.look = nil
SlashCmdList.WACKYBARS("status")
check("Default: Q copies Action Bar 1's dark tint again", qTex.__grad == nil and qTex.__vc and qTex.__vc[1] == 0.2)
-- His Action Bar 1 (readout Nov 10): button 45, icon 45, frame 51 (Hide Bar Art on: the game's lone-button AddRow frame).
-- WackyBars takes only its colour; the frame is the game's bar frame, 46 by 45 at the button's top left.
refTex.__w, refTex.__h = 51, 51
rawset(refTex, "GetAtlas", function() return "UI-HUD-ActionBar-IconFrame-AddRow" end)
SlashCmdList.WACKYBARS("status")
local qp = qTex.__points[#qTex.__points]
check(("Q's frame: the game's bar frame, 46 x 45 at the button's top left, not Action Bar 1's 51 AddRow (%s x %s)"):format(
	tostring(qTex.__w), tostring(qTex.__h)), qp and qp[1] == "TOPLEFT" and qp[2] == _G.WackyBarsPlainQ
	and math.abs(qTex.__w - 46) < 0.01 and math.abs(qTex.__h - 45) < 0.01
	and _G.WackyBarsPlainQ.__normalAtlas == "UI-HUD-ActionBar-IconFrame" and qTex.__vc and qTex.__vc[1] == 0.2)
check("Default: the minimap ring has BetterBlizzFrames' latest dark back", ring.__grad == nil and ring.__vc[1] == 0.3)
check("Default: the arrows plain grey again", arrowT.__grad == nil and arrowT.__vc == 1)
check("arrows at 30% by default", math.abs(arrowT.__alpha - 0.3) < 0.01)
DB.arrowAlpha = 0.5
SlashCmdList.WACKYBARS("status")
check("Arrows set to 50% in the options: the arrows at 50%", math.abs(arrowT.__alpha - 0.5) < 0.01)
DB.arrowAlpha = nil
SlashCmdList.WACKYBARS("status")
do -- the Arrows button in /wbars: one click, 30% to 50%
	local btn
	SlashCmdList.WACKYBARS("")
	for _, f in ipairs(M.frames) do
		if M.inOptions(f) and f.__template == "UIPanelButtonTemplate" and f.__text == "30%" then btn = f end
	end
	if btn and btn.__scripts.OnClick then btn.__scripts.OnClick(btn) end
	check("the Arrows button in /wbars steps 30% to 50% and says so", btn and DB.arrowAlpha == 0.5 and btn.__text == "50%"
		and math.abs(arrowT.__alpha - 0.5) < 0.01)
	DB.arrowAlpha = nil
	SlashCmdList.WACKYBARS("status")
end

-- The look tab's ideas (Nov 10 night, his picks 2, 9, 8, 3, 4), each in its own block. The fakes they need are made here.
do -- 2: the gradient cooldown pie. Default leaves the game's dark pie; Purple to pink gives each button its slice's colour.
	local function pieFakes(cd)
		local fs = M.newObj("FontString")
		fs.__tc = { 1, 1, 1, 1 }
		rawset(fs, "SetTextColor", function(s, r, g, b, a) s.__tc = { r, g, b, a } end)
		rawset(fs, "GetTextColor", function(s) return s.__tc[1], s.__tc[2], s.__tc[3], s.__tc[4] end)
		rawset(cd, "SetSwipeColor", function(s, r, g, b, a) s.__swipe = { r, g, b, a } end)
		rawset(cd, "GetCountdownFontString", function() return fs end)
		return fs
	end
	local qCd = _G.WackyBarsPlainQ.cooldown
	local qNum = pieFakes(qCd)
	SlashCmdList.WACKYBARS("status")
	check("Default: the cooldown pie and its seconds stay as the game has them", qCd.__swipe == nil and qNum.__tc[1] == 1)
	DB.look = "gradient"
	SlashCmdList.WACKYBARS("status")
	local sw, tc = qCd.__swipe, qNum.__tc
	check("Purple to pink: Q's pie is its slice's colour dimmed to 40%, at the game's 0.64; the seconds in the slice's colour",
		sw and math.abs(sw[4] - 0.64) < 0.001 and math.abs(sw[1] - tc[1] * 0.4) < 0.001 and math.abs(sw[2] - tc[2] * 0.4) < 0.001
		and math.abs(sw[3] - tc[3] * 0.4) < 0.001 and tc[1] >= 0xBD / 255 - 0.01 and tc[3] <= 0xF9 / 255 + 0.01
		and tc[3] >= 0xC6 / 255 - 0.01)
	DB.look = nil
	SlashCmdList.WACKYBARS("status")
	sw = qCd.__swipe
	check("Default again: the game's dark pie back (black at 0.64), the seconds white again", sw[1] == 0 and sw[2] == 0
		and sw[3] == 0 and math.abs(sw[4] - 0.64) < 0.001 and qNum.__tc[1] == 1 and qNum.__tc[2] == 1 and qNum.__tc[3] == 1)
	-- the game's pet button in a spot: its slice's pie too, and the black its own code sets once it is back in its bar
	local petCd = M.newObj("Cooldown", nil, pet1)
	rawset(pet1, "cooldown", petCd)
	pieFakes(petCd)
	DB.look = "gradient"
	binds["ALT-F1"] = "BONUSACTIONBUTTON1"
	M.fire("UPDATE_BINDINGS")
	check("Purple to pink: the game's pet button in a spot gets its slice's pie too", pet1:GetParent() == _G.WackyBarsPetMouseAlt
		and petCd.__swipe and math.abs(petCd.__swipe[4] - 0.64) < 0.001 and petCd.__swipe[3] > 0)
	binds["ALT-F1"] = nil
	M.fire("UPDATE_BINDINGS")
	check("... back in the game's pet bar: the black its own code sets (no alpha), whatever the look", petCd.__swipe[1] == 0
		and petCd.__swipe[3] == 0 and petCd.__swipe[4] == nil and pet1:GetParent() == _G.PetActionBarButtonContainer1)
	DB.look = nil
	SlashCmdList.WACKYBARS("status")
end
do -- 9: the proc glow. LibButtonGlow as the library has it: glow frames of six textures, from a pool shared by every addon.
	local LBG, pool = {}, {}
	function LBG.ShowOverlayGlow(frame)
		if rawget(frame, "__LBGoverlay") then return end
		local o = table.remove(pool)
		if not o then
			o = {}
			for _, k in ipairs({ "spark", "innerGlow", "innerGlowOver", "outerGlow", "outerGlowOver", "ants" }) do o[k] = tex() end
		end
		rawset(frame, "__LBGoverlay", o)
	end
	function LBG.HideOverlayGlow(frame)
		local o = rawget(frame, "__LBGoverlay")
		if o then pool[#pool + 1] = o; rawset(frame, "__LBGoverlay", nil) end
	end
	local oldStub = LibStub
	rawset(_G, "LibStub", setmetatable({}, { __call = function(_, n, silent)
		if n == "LibButtonGlow-1.0" then return LBG end
		return oldStub(n, silent)
	end }))
	SlashCmdList.WACKYBARS("status") -- (a look update: the glow is hooked once the library is there)
	local Q = _G.WackyBarsPlainQ
	LBG.ShowOverlayGlow(Q)
	local o = rawget(Q, "__LBGoverlay")
	check("Default: a proc on Q shows the game's yellow glow, untouched", o and o.ants.__grad == nil and not o.ants.__desat)
	DB.look = "gradient"
	SlashCmdList.WACKYBARS("status")
	check("Purple to pink: the glow already showing takes Q's slice, all six parts (#BD93F9 at the bar's left)",
		o.ants.__grad and o.ants.__desat == true and o.outerGlow.__grad and o.spark.__grad
		and math.abs(o.ants.__grad[2].r - 0xBD / 255) < 0.01 and o.ants.__grad[1] == "HORIZONTAL")
	LBG.HideOverlayGlow(Q)
	local other = M.newObj("CheckButton", "SomeOtherAddonButton") -- (another addon's button using the same library)
	LBG.ShowOverlayGlow(other)
	local o2 = rawget(other, "__LBGoverlay")
	check("... that glow frame goes back to the shared pool: on another addon's button it is the game's yellow again",
		o2 == o and o2.ants.__grad == nil and o2.ants.__desat == false and o2.ants.__vc and o2.ants.__vc[1] == 1
		and o2.innerGlow.__vc and o2.innerGlow.__vc[3] == 1)
	LBG.HideOverlayGlow(other)
	LBG.ShowOverlayGlow(Q)
	check("... a new proc on Q: its slice again", rawget(Q, "__LBGoverlay").ants.__grad ~= nil)
	DB.look = nil
	SlashCmdList.WACKYBARS("status")
	o = rawget(Q, "__LBGoverlay")
	check("Default again: Q's glow is the game's yellow (white, not greyed)", o.ants.__grad == nil and o.ants.__desat == false
		and o.ants.__vc[1] == 1 and o.ants.__vc[2] == 1 and o.ants.__vc[3] == 1)
	LBG.HideOverlayGlow(Q)
	rawset(_G, "LibStub", oldStub)
end
do -- 8: more looks. The Look button opens a short list (the game's menu); each look colours what Purple to pink does.
	if not _G.WackyBarsOptions:IsShown() then SlashCmdList.WACKYBARS("") end
	local lookBtn
	for _, f in ipairs(M.frames) do
		if M.inOptions(f) and f.__template == "UIPanelButtonTemplate" and f.__text == "Default" then lookBtn = f end
	end
	check("the Look button in /wbars shows Default", lookBtn ~= nil)
	if lookBtn then lookBtn.__scripts.OnClick(lookBtn) end
	check("without the game's menu a click steps to the next look: Purple to pink, and says so", DB.look == "gradient"
		and lookBtn.__text == "Purple to pink")
	local menuOwner, menuGen
	rawset(_G, "MenuUtil", { CreateContextMenu = function(owner, gen) menuOwner, menuGen = owner, gen end })
	lookBtn.__scripts.OnClick(lookBtn)
	local radios = {}
	local root = { CreateRadio = function(_, text, isSel, set) radios[#radios + 1] = { text = text, isSel = isSel, set = set } end }
	if menuGen then menuGen(menuOwner, root) end
	check("with the game's menu a click opens the list: six looks, Default first, the one picked marked", menuOwner == lookBtn
		and #radios == 6 and radios[1].text == "Default" and radios[2].text == "Purple to pink" and radios[2].isSel()
		and not radios[1].isSel() and radios[3].text == "Dracula (cyan to purple)" and DB.look == "gradient")
	local function pick(name)
		for _, r in ipairs(radios) do if r.text:find(name, 1, true) == 1 then r.set() end end
	end
	pick("Nord")
	local g = qTex.__grad
	check("Nord picked: the label says Nord, Q's frame starts at Nord's #88C0D0 on the bar's left, toward #5E81AC", DB.look == "nord"
		and lookBtn.__text == "Nord" and g and math.abs(g[2].r - 0x88 / 255) < 0.01 and math.abs(g[2].g - 0xC0 / 255) < 0.01
		and g[3].r < 0x88 / 255 and radios[4].isSel())
	check("... the minimap ring and the arrows follow Nord (#88C0D0 to #5E81AC)", ring.__grad
		and math.abs(ring.__grad[2].b - 0xD0 / 255) < 0.01 and math.abs(ring.__grad[3].r - 0x5E / 255) < 0.01 and arrowT.__grad ~= nil)
	local starts, allOk = { Dracula = 0x8BE9FD, Gruvbox = 0xFE8019, Catppuccin = 0xCBA6F7 }, true
	for name, hx in pairs(starts) do
		pick(name)
		local s = qTex.__grad and qTex.__grad[2]
		if not (s and math.abs(s.r - math.floor(hx / 65536) / 255) < 0.01 and math.abs(s.b - hx % 256 / 255) < 0.01
			and lookBtn.__text == name) then allOk = false end
	end
	check("Dracula, Gruvbox and Catppuccin each start at their own colour (cyan, orange, mauve) and say their name", allOk)
	pick("Default")
	check("Default from the list: Q has Action Bar 1's dark again, the ring BetterBlizzFrames' dark, the arrows grey",
		DB.look == nil and qTex.__grad == nil and qTex.__vc and qTex.__vc[1] == 0.2 and ring.__grad == nil and ring.__vc[1] == 0.3
		and arrowT.__grad == nil and lookBtn.__text == "Default")
	DB.look = "someday" -- (a look a newer version saved)
	SlashCmdList.WACKYBARS("status")
	check("a saved look this version does not know shows Default", qTex.__grad == nil and qTex.__vc[1] == 0.2 and ring.__grad == nil)
	DB.look = nil
	SlashCmdList.WACKYBARS("status")
	rawset(_G, "MenuUtil", nil)
end
do -- 3: glass. A box in the Look list for every colour look: one dark see-through panel per bar, in the bar's holder.
	for _, n in ipairs({ "WackyBarsPlain", "WackyBarsMouseHyper" }) do -- (their glass records its colours)
		rawset(_G[n], "CreateTexture", function(s, _, layer)
			local t = tex()
			t.__parent, t.__layer = s, layer
			return t
		end)
	end
	local lookBtn
	for _, f in ipairs(M.frames) do
		if M.inOptions(f) and f.__template == "UIPanelButtonTemplate" and f.__text == "Default" then lookBtn = f end
	end
	local entries = {}
	local root = {
		CreateRadio = function(_, text, isSel, set) entries[#entries + 1] = { text = text, isSel = isSel, set = set } end,
		CreateDivider = function() end,
		CreateCheckbox = function(_, text, isSel, set)
			local e = { text = text, isSel = isSel, set = set, box = true }
			function e:SetEnabled(v) self.enabled = v end
			entries[#entries + 1] = e
			return e
		end,
	}
	rawset(_G, "MenuUtil", { CreateContextMenu = function(owner, gen) wipe(entries) gen(owner, root) end })
	local function click(name)
		lookBtn.__scripts.OnClick(lookBtn)
		for _, e in ipairs(entries) do if e.text:find(name, 1, true) == 1 then e.set() return e end end
	end
	lookBtn.__scripts.OnClick(lookBtn)
	local box
	for _, e in ipairs(entries) do if e.text == "Glass behind each bar" then box = e end end
	check("the Look list has a box, Glass behind each bar, after the looks, greyed while Default is picked", box and box.box
		and entries[7] == box and type(box.enabled) == "function" and box.enabled() == false and not box.isSel())
	check("Default: no glass is made", _G.WackyBarsPlain.wbGlass == nil and _G.WackyBarsMouseHyper.wbGlass == nil)
	click("Purple to pink")
	click("Glass behind each bar")
	local glass, Q = _G.WackyBarsPlain.wbGlass, _G.WackyBarsPlainQ
	local g = glass and glass.__grad
	check("Purple to pink + glass: each bar gets one panel, in the holder QuietHUD fades with its buttons, behind them",
		glass and glass.__shown ~= false and glass.__parent == Q:GetParent() and glass.__layer == "BACKGROUND"
		and _G.WackyBarsMouseHyper.wbGlass ~= nil and lookBtn.__text == "Purple to pink + glass" and DB.glass == true)
	local p1, p2 = glass.__points[1], glass.__points[2]
	check("... a little bigger than its bar (6 all round)", p1 and p2 and p1[1] == "TOPLEFT" and p1[2] == _G.WackyBarsPlain
		and p1[4] == -6 and p1[5] == 6 and p2[1] == "BOTTOMRIGHT" and p2[4] == 6 and p2[5] == -6)
	check("... dark and see-through: the look's two colours at a quarter, half see-through (#BD93F9 left, #FF79C6 right)", g
		and g[1] == "HORIZONTAL" and math.abs(g[2].r - 0xBD / 255 * 0.25) < 0.001 and math.abs(g[3].b - 0xC6 / 255 * 0.25) < 0.001
		and g[2].a == 0.5 and g[3].a == 0.5)
	SlashCmdList.WACKYBARS("move")
	local onFrame = glass.__parent == _G.WackyBarsPlain
	SlashCmdList.WACKYBARS("move")
	check("Move bars: the glass sits on the bar (full, under the arrows), back in its holder after", onFrame
		and glass.__parent == Q:GetParent())
	click("Nord")
	g = glass.__grad
	check("Nord + glass: the glass takes Nord's colours", g and math.abs(g[2].r - 0x88 / 255 * 0.25) < 0.001
		and lookBtn.__text == "Nord + glass" and glass.__shown ~= false)
	click("Default")
	check("Default: the glass hides (the box is kept for a colour look), the label says Default", glass.__shown == false
		and _G.WackyBarsMouseHyper.wbGlass.__shown == false and DB.glass == true and lookBtn.__text == "Default")
	click("Gruvbox")
	check("Gruvbox: the glass is back", glass.__shown == true and lookBtn.__text == "Gruvbox + glass")
	click("Glass behind each bar")
	check("glass unticked: hidden, the label says Gruvbox", glass.__shown == false and DB.glass == nil and lookBtn.__text == "Gruvbox")
	click("Default")
	rawset(_G, "MenuUtil", nil)
end
do -- 4: drifting colours. Off by default; a box in the Look list; a timer only while a bar shows above QuietHUD's Faded.
	local lookBtn
	for _, f in ipairs(M.frames) do
		if M.inOptions(f) and f.__template == "UIPanelButtonTemplate" and f.__text == "Default" then lookBtn = f end
	end
	local entries = {}
	local root = {
		CreateRadio = function(_, text, isSel, set) entries[#entries + 1] = { text = text, isSel = isSel, set = set } end,
		CreateDivider = function() end,
		CreateCheckbox = function(_, text, isSel, set)
			local e = { text = text, isSel = isSel, set = set }
			function e:SetEnabled(v) self.enabled = v end
			entries[#entries + 1] = e
			return e
		end,
	}
	rawset(_G, "MenuUtil", { CreateContextMenu = function(owner, gen) wipe(entries) gen(owner, root) end })
	local function click(name)
		lookBtn.__scripts.OnClick(lookBtn)
		for _, e in ipairs(entries) do if e.text:find(name, 1, true) == 1 then e.set() return e end end
	end
	local tickers = {}
	rawset(C_Timer, "NewTicker", function(sec, fn)
		local tk = { sec = sec, fn = fn }
		function tk:Cancel() self.cancelled = true end
		tickers[#tickers + 1] = tk
		return tk
	end)
	local made, oldColor = 0, CreateColor
	rawset(_G, "CreateColor", function(...) made = made + 1 return oldColor(...) end)
	rawset(_G, "QuietHUDDB", { idle = 0.2 }) -- (QuietHUD's Global Faded)
	local clock = 0
	rawset(_G, "debugprofilestop", function() clock = clock + 0.05 return clock end)
	-- Q's frame keeps a copy of what it was given (a tick reuses its two colours)
	rawset(qTex, "SetGradient", function(s, o, c0, c1)
		s.__grad = { o, { r = c0.r, g = c0.g, b = c0.b, a = c0.a }, { r = c1.r, g = c1.g, b = c1.b, a = c1.a } }
	end)
	lookBtn.__scripts.OnClick(lookBtn)
	local box
	for _, e in ipairs(entries) do if e.text == "Colours drift along the bars" then box = e end end
	check("off by default: the Look list's last box, Colours drift along the bars, greyed with Default, no timer", box
		and entries[#entries] == box and box.enabled() == false and not box.isSel() and #tickers == 0 and not DB.drift)
	click("Purple to pink")
	check("Purple to pink alone: no timer", #tickers == 0 and math.abs(qTex.__grad[2].r - 0xBD / 255) < 0.001)
	click("Colours drift along the bars")
	local tk = tickers[1]
	check("ticked: one timer, 4 colour updates a second, the label says + drift", #tickers == 1 and tk and tk.sec == 0.25
		and DB.drift == true and lookBtn.__text == "Purple to pink + drift")
	local before = made
	tk.fn()
	local made1 = made - before
	local r1 = qTex.__grad[2].r
	tk.fn()
	check("a tick slides Q's colours along the gradient (toward pink at the bar's left)", r1 > 0xBD / 255 + 0.001
		and qTex.__grad[2].r > r1)
	check("... and a tick makes no new colours after the first (no garbage)", made1 <= 2 and made - before == made1)
	-- QuietHUD fades every bar to its Faded: the timer stops at the next tick; one bar back up starts it again
	local ids = { "Plain", "Shift", "Ctrl", "Alt", "MousePlain", "MouseShift", "MouseCtrl", "MouseAlt", "MouseHyper" }
	for _, id in ipairs(ids) do
		for i = 1, 9 do _G["WackyBarsHold" .. id .. i]:SetAlpha(0.2) end
	end
	tk.fn()
	check("every bar at QuietHUD's Faded: the timer is cancelled (nothing runs)", tk.cancelled == true and #tickers == 1)
	local held = qTex.__grad[2].r
	local home = _G.WackyBarsPlainQ:GetParent()
	home:SetAlpha(0.6)
	check("the keyboard's holder back above the Faded (QuietHUD shows it): a new timer", #tickers == 2 and not tickers[2].cancelled
		and qTex.__grad[2].r == held)
	for _, id in ipairs(ids) do
		for i = 1, 9 do _G["WackyBarsHold" .. id .. i]:SetAlpha(1) end
	end
	SlashCmdList.WACKYBARS("drift")
	local said = M.printed and M.printed[#M.printed] or ""
	check("/wbars drift says what it costs: updates, ms each, ms a second", said:find("Drifting colours: 3 updates", 1, true)
		and said:find("ms a second at 4 a second", 1, true) ~= nil)
	-- his error of Nov 10 night: QuietHUD's Low health sets a bar's opacity from his hidden health in a fight; the drift
	-- never compares it ("attempt to compare local 'a' (a secret number value)", 4 a second): such a bar counts as up
	local SECRET = setmetatable({}, { __lt = function() error("attempt to compare a secret number value") end,
		__le = function() error("attempt to compare a secret number value") end })
	rawset(_G, "issecretvalue", function(v) return v == SECRET end)
	local errorsBefore = #M.errors
	for _, id in ipairs(ids) do
		for i = 1, 9 do _G["WackyBarsHold" .. id .. i]:SetAlpha(SECRET) end
	end
	local okTick, errTick = pcall(tickers[2].fn)
	check(("a hidden opacity from Low health is never compared: the drift goes on, no error (%s)"):format(tostring(errTick)),
		okTick and #M.errors == errorsBefore and not tickers[2].cancelled)
	for _, id in ipairs(ids) do
		for i = 1, 9 do _G["WackyBarsHold" .. id .. i]:SetAlpha(1) end
	end
	rawset(_G, "issecretvalue", function() return false end)
	click("Colours drift along the bars")
	check("unticked: the timer stops, the colours stand still again (#BD93F9 at the bar's left)", tickers[2].cancelled == true
		and DB.drift == nil and math.abs(qTex.__grad[2].r - 0xBD / 255) < 0.001 and lookBtn.__text == "Purple to pink")
	click("Colours drift along the bars")
	click("Default")
	local last = tickers[#tickers]
	check("Default with the box ticked: no timer, Q has Action Bar 1's dark again", last.cancelled == true and qTex.__grad == nil
		and qTex.__vc[1] == 0.2 and DB.drift == true and lookBtn.__text == "Default")
	DB.drift = nil
	rawset(_G, "CreateColor", oldColor)
	rawset(_G, "QuietHUDDB", nil)
	rawset(_G, "MenuUtil", nil)
end

-- The feature files of the ideas he picked on Nov 10 night (Ding.lua, ...): their fakes. The fake game's animations,
-- texture atlases and blend modes keep what they are given here, so the checks can read them; put back at the end.
local objMt = getmetatable(UIParent)
local baseIndex = objMt.__index
do
	local REC = { SetAtlas = "__atlas", SetBlendMode = "__blend", SetStartDelay = "__delay", SetFromAlpha = "__from",
		SetToAlpha = "__to", SetDuration = "__dur", SetLooping = "__loop", SetSmoothing = "__smooth", SetOrder = "__order",
		SetDesaturated = "__desat" }
	objMt.__index = function(self, key)
		if REC[key] then return function(s, v) rawset(s, REC[key], v) return s end end
		if key == "CreateAnimation" then
			return function(s, kind)
				local a = M.newObj("Animation", nil, s)
				rawset(a, "__animKind", kind)
				local list = rawget(s, "__anims") or {}
				list[#list + 1] = a
				rawset(s, "__anims", list)
				return a
			end
		end
		if key == "Play" then
			return function(s) rawset(s, "__playing", true) rawset(s, "__plays", (rawget(s, "__plays") or 0) + 1) return s end
		end
		if key == "Stop" then return function(s) rawset(s, "__playing", false) return s end end
		if key == "IsPlaying" then return function(s) return rawget(s, "__playing") or false end end
		if key == "SetGradient" then return function(s, o, c0, c1) rawset(s, "__grad", { o, c0, c1 }) return s end end
		return baseIndex(self, key)
	end
end
local function groupOf(t)
	for _, o in ipairs(M.frames) do
		if o.__kind == "CreateAnimationGroup" and o.__parent == t then return o end
	end
end

-- Ding wave (Ding.lua, his "this was a nice one"): a level up plays one purple to pink glow across every spot that shows,
-- left to right, with the game's animations; /wbars ding plays it to look at.
do
	local function dingGlow(b)
		local layer = _G["WackyBarsDing" .. b.wb.bar.id]
		for _, o in ipairs(M.frames) do
			if layer and o.__kind == "CreateTexture" and o.__parent == layer then
				local p = o.__points[#o.__points]
				if p and p[2] == b then return o end
			end
		end
	end
	local all = {}
	for _, v in pairs(_G) do
		if type(v) == "table" and rawget(v, "wb") and v.wb.bar then all[#all + 1] = v end
	end
	local function spotShows(b)
		local a = b.wb.arrowTex
		return b.wb.bar.frame.__shown and (b.__shown or (a and a.__shown)) and true or false
	end
	local timers = #M.timers
	rawset(_G.WackyBarsPlainQ, "GetCenter", function() return 100, 50 end)
	rawset(_G.WackyBarsPlainY, "GetCenter", function() return 400, 50 end)
	SlashCmdList.WACKYBARS("ding")
	local want, lit, wrong, arrows = 0, 0, 0, 0
	for _, b in ipairs(all) do
		local g = dingGlow(b)
		if spotShows(b) then
			want = want + 1
			if g and g.__shown then lit = lit + 1 end
			if g and g.__shown and not b.__shown then arrows = arrows + 1 end
		elseif g and g.__shown then
			wrong = wrong + 1
		end
	end
	check(("Ding: /wbars ding lights every spot that shows (%d of %d), movement arrows too, nothing else"):format(lit, want),
		want > 0 and lit == want and wrong == 0 and arrows > 0)
	local q, yb = dingGlow(_G.WackyBarsPlainQ), dingGlow(_G.WackyBarsPlainY)
	local gq, gy = q and groupOf(q), yb and groupOf(yb)
	local riseQ, riseY = gq and gq.__anims and gq.__anims[1], gy and gy.__anims and gy.__anims[1]
	check("... left to right: the leftmost at once, Q next, Y (rightmost) 1.4 seconds after the first",
		riseQ and riseY and math.abs(riseQ.__delay - 0.35) < 0.001 and math.abs(riseY.__delay - 1.4) < 0.001
		and groupOf(dingGlow(_G.WackyBarsPlain1)).__anims[1].__delay == 0)
	check("... once: fade in 0.25 s to half strength, out in 0.35 s, played by the game (no loop)", gq and gq.__plays == 1
		and gq.__loop == nil and riseQ.__from == 0 and riseQ.__to == 0.5 and riseQ.__dur == 0.25 and gq.__anims[2].__to == 0
		and gq.__anims[2].__dur == 0.35)
	check("... the game's spell highlight, added light, tinted with the button's slice of the bar's gradient",
		q and q.__atlas == "UI-HUD-ActionBar-IconFrame-Mouseover" and q.__blend == "ADD" and q.__grad
		and q.__grad[1] == "HORIZONTAL" and q.__desat == true)
	local layer = _G.WackyBarsDingPlain
	check("... on the bar itself, not in QuietHUD's faded holders, at full whatever they fade", layer
		and layer.__parent == _G.WackyBarsPlain and layer.__ignoreParentAlpha == true)
	local onUpdate = false
	for _, o in ipairs(M.frames) do
		if o.__name and o.__name:match("^WackyBarsDing") and o.__scripts.OnUpdate then onUpdate = true end
	end
	check("... no OnUpdate and no timer: the game's animations only", not onUpdate and #M.timers == timers)
	gq.__scripts.OnFinished(gq)
	check("... when it is done the glow is hidden again", q.__shown == false)
	DB.off.Shift = true
	SlashCmdList.WACKYBARS("status")
	local shiftQ = dingGlow(_G.WackyBarsShiftQ)
	if shiftQ then shiftQ:Hide() end
	M.fire("PLAYER_LEVEL_UP", 61, 10, 10, 0, 0, 1, 1, 1, 1, 1)
	check("a level up (PLAYER_LEVEL_UP) plays it again; a bar switched off stays dark", gq.__plays == 2 and q.__shown == true
		and not (shiftQ and shiftQ.__shown))
	DB.off.Shift = nil
	SlashCmdList.WACKYBARS("status")
end

-- Bar profiles (Profiles.lua, his "this could be nice to"): one Profiles row in /wbars; a profile keeps which bars show,
-- their places and their sizes; one click on the name switches; changes go into the profile you are on.
do
	local popups = {}
	rawset(_G, "StaticPopupDialogs", {})
	rawset(_G, "StaticPopup_Show", function(which) popups[#popups + 1] = which end)
	local function dialogSays(text) return { GetEditBox = function() return { GetText = function() return text end } end } end
	local opts = _G.WackyBarsOptions
	if opts.__shown then SlashCmdList.WACKYBARS("") end
	SlashCmdList.WACKYBARS("") -- (the window opens: the row is made)
	local pick, save, label = _G.WackyBarsProfilePick, _G.WackyBarsProfileSave, nil
	for _, o in ipairs(M.frames) do if M.inOptions(o) and o.__text == "Profiles" then label = o end end
	local box = label and label.__points[1] and label.__points[1][2]
	check("Profiles: one row in /wbars, the label, a name button (None yet) and Save where the other rows have buttons",
		pick and save and pick.__text == "None" and save.__text == "Save" and pick.__w == 160 and box
		and box.__shown == false and label.__points[1][1] == "LEFT" and pick.__points[1][2] == box and pick.__points[1][4] == 130)
	pick.__scripts.OnClick(pick)
	check("... no profile yet: a click on the name asks for one", popups[#popups] == "WACKYBARS_PROFILE")
	local P = StaticPopupDialogs.WACKYBARS_PROFILE
	local keys0, pos0, sizes0, off0 = M.copy(DB.keys), M.copy(DB.pos), M.copy(DB.sizes), M.copy(DB.off)
	P.OnAccept(dialogSays(" Leveling "))
	check("... Save: the bars kept as Leveling (copies of which are off, places, sizes), on it now", DB.profile == "Leveling"
		and #DB.profiles == 1 and DB.profiles[1].pos ~= DB.pos and DB.profiles[1].off ~= DB.off and pick.__text == "Leveling")
	P.OnAccept(dialogSays("Dungeon"))
	-- on Dungeon: the Shift keyboard switched off, the keyboard moved, the mouse bar made bigger
	DB.off.Shift = true
	DB.pos.Plain = { "TOPLEFT", "BOTTOMLEFT", 111, 222 }
	DB.sizes.MousePlain = 1.5
	SlashCmdList.WACKYBARS("status")
	local function shiftSpares()
		local n = 0
		for id in pairs(DB.spare) do if id:match("^Shift") then n = n + 1 end end
		return n
	end
	check("... (Dungeon: Shift keyboard off, its empty spare slots handed back)", shiftSpares() == 0
		and _G.WackyBarsShift.__shown == false)
	pick.__scripts.OnClick(pick)
	local d = DB.profiles[2]
	check("one click on the name: Leveling's bars back (Shift keyboard on, the keyboard's place, the mouse bar's size)",
		DB.profile == "Leveling" and pick.__text == "Leveling" and _G.WackyBarsShift.__shown == true and DB.off.Shift == nil
		and (_G.WackyBarsPlain.__points[1][4] ~= 111) and _G.WackyBarsMousePlain.__scale == 1)
	check("... the Shift keyboard's free keys get spare slots again (as its box in /wbars does)", shiftSpares() > 0)
	check("... and Dungeon kept the changes made on it", d.name == "Dungeon" and d.off.Shift == true and d.pos.Plain[3] == 111
		and d.sizes.MousePlain == 1.5)
	pick.__scripts.OnClick(pick)
	check("one more click: Dungeon (keyboard at its place, mouse bar at 150%, Shift keyboard off)", DB.profile == "Dungeon"
		and _G.WackyBarsPlain.__points[1][4] == 111 and _G.WackyBarsMousePlain.__scale == 1.5 and _G.WackyBarsShift.__shown == false)
	local same = true
	for k, v in pairs(keys0) do if DB.keys[k] ~= v then same = false end end
	for k, v in pairs(DB.keys) do if keys0[k] ~= v then same = false end end
	check("... keys stay the same in every profile", same)
	SlashCmdList.WACKYBARS("profile leveling")
	check("/wbars profile leveling switches to it (for a macro)", DB.profile == "Leveling" and _G.WackyBarsShift.__shown == true)
	SlashCmdList.WACKYBARS("profile nope")
	check("... a name that isn't one says so", M.printed[#M.printed]:find("no profile named nope", 1, true) ~= nil)
	combat = true
	pick.__scripts.OnClick(pick)
	combat = false
	check("in a fight a click switches nothing (after the fight)", DB.profile == "Leveling"
		and M.printed[#M.printed]:find("after the fight", 1, true) ~= nil)
	P.OnAlt(dialogSays("dungeon"))
	check("Delete in the Save box: Dungeon gone, still on Leveling", #DB.profiles == 1 and DB.profile == "Leveling")
	local posNow = DB.pos
	P.OnAlt(dialogSays("Leveling"))
	check("... deleting the one you are on: no profile, the bars stay as they are", DB.profile == nil and #DB.profiles == 0
		and pick.__text == "None" and DB.pos == posNow)
	DB.keys, DB.pos, DB.sizes, DB.off, DB.profiles = keys0, pos0, sizes0, off0, nil
	SlashCmdList.WACKYBARS("status")
end

-- Two profiles and a shared switch (audit Nov 23): Caps, the edges, the wheel click and the stagger are the same in every
-- profile, while each profile keeps its own places. Caps switched off on one profile: switching to the other, its keys are
-- where they were too (before, only the places in use moved, so the other profile's keys slid by a key).
do
	local pick, P = _G.WackyBarsProfilePick, StaticPopupDialogs.WACKYBARS_PROFILE
	local function dialogSays(text) return { GetEditBox = function() return { GetText = function() return text end } end } end
	local pos0, sizes0, off0 = M.copy(DB.pos), M.copy(DB.sizes), M.copy(DB.off)
	-- (where the keyboard's A sits, in the bar's own units from the screen point its place hangs on; a bar by its right edge
	-- would keep its keys anyway, as Caps is on the left)
	local function aFrom(p) return p[3] + x("WackyBarsPlainA") end
	DB.pos.Plain = { "TOPLEFT", "BOTTOMLEFT", 100, 500 }
	SlashCmdList.WACKYBARS("status")
	P.OnAccept(dialogSays("Questing"))
	P.OnAccept(dialogSays("Raid"))
	-- on Raid: the keyboard somewhere else, at 150%
	DB.pos.Plain = { "TOPLEFT", "BOTTOMLEFT", 300, 600 }
	DB.sizes.Plain = 1.5
	SlashCmdList.WACKYBARS("status")
	local raidA = aFrom(DB.pos.Plain)
	pick.__scripts.OnClick(pick)
	local questA = aFrom(DB.pos.Plain)
	check("two profiles: Questing and Raid (the keyboard elsewhere, at 150%), on Questing",
		DB.profile == "Questing" and DB.pos.Plain[3] == 100 and _G.WackyBarsPlain.__scale == 1)
	capsBox.__scripts.OnClick(capsBox)
	check("Caps off on Questing: its A stays put", DB.noCaps and DB.noCaps.Plain == true
		and math.abs(aFrom(DB.pos.Plain) - questA) < 0.01 and DB.pos.Plain[3] > 100)
	pick.__scripts.OnClick(pick)
	check("... switched to Raid: Raid's A is where it was too (its saved place moved the same way)", DB.profile == "Raid"
		and _G.WackyBarsPlain.__scale == 1.5 and math.abs(aFrom(DB.pos.Plain) - raidA) < 0.01 and DB.pos.Plain[3] > 300
		and DB.pos.Plain[4] == 600)
	capsBox.__scripts.OnClick(capsBox)
	check("Caps back on, now on Raid: Raid's A still put, its place back", DB.noCaps == nil
		and math.abs(aFrom(DB.pos.Plain) - raidA) < 0.01 and math.abs(DB.pos.Plain[3] - 300) < 0.01)
	pick.__scripts.OnClick(pick)
	check("... and Questing's: back at its first place, A where it was", DB.profile == "Questing"
		and math.abs(DB.pos.Plain[3] - 100) < 0.01 and math.abs(aFrom(DB.pos.Plain) - questA) < 0.01)
	P.OnAlt(dialogSays("Raid"))
	P.OnAlt(dialogSays("Questing"))
	DB.pos, DB.sizes, DB.off, DB.profiles = pos0, sizes0, off0, nil
	SlashCmdList.WACKYBARS("status")
end

-- Panic flash (Panic.lua, his "not a bad idea either"): in a fight, under 30% health, the buttons holding an escape spell (by
-- name, any rank), a Healthstone or a healing potion pulse; the game sets their opacity from a step curve over your health
-- (hidden from addons); one box in /wbars switches it off.
do
	local hp = 1
	local curves = {}
	rawset(_G, "C_CurveUtil", { CreateCurve = function()
		local c = { points = {} }
		function c:SetType(t) self.type = t end
		function c:ClearPoints() self.points = {} end
		function c:AddPoint(x, y) self.points[#self.points + 1] = { x, y } end
		curves[#curves + 1] = c
		return c
	end })
	Enum.LuaCurveType = { Step = "Step" }
	rawset(_G, "UnitHealthPercent", function(unit, _, c) -- (a step curve: the value of the last point at or left of your health)
		if unit ~= "player" or not c then return hp end
		local v
		for _, p in ipairs(c.points) do if p[1] <= hp + 1e-9 then v = p[2] end end
		return v
	end)
	local info, spells, items, macros = {}, { [17926] = "Death Coil", [686] = "Shadow Bolt", [17928] = "Howl of Terror" }, {}, { [3] = 17928 }
	rawset(_G, "GetActionInfo", function(slot) local i = info[slot] if i then return i[1], i[2], i[3] end end)
	C_Spell.GetSpellName = function(id) return spells[id] end
	C_Item.GetItemNameByID = function(id) return items[id] end
	rawset(_G, "GetMacroSpell", function(id) return macros[id] end)
	-- four shown buttons with a slot of their own: Death Coil (a rank's id), a Healthstone, Shadow Bolt, a macro casting Howl
	-- of Terror
	local picked, seen = {}, {}
	for _, v in ipairs(M.frames) do
		if rawget(v, "wb") and v.__shown and v.wb.bar.frame.__shown and #picked < 4 then
			local kind, slot = v:GetAction()
			if kind == "action" and type(slot) == "number" and not seen[slot] then
				seen[slot] = true
				picked[#picked + 1] = v
			end
		end
	end
	local A, B, C, D = picked[1], picked[2], picked[3], picked[4]
	local function slotOf(b) return select(2, b:GetAction()) end
	info[slotOf(A)], info[slotOf(B)], info[slotOf(C)], info[slotOf(D)] = { "spell", 17926 }, { "item", 5510 }, { "spell", 686 },
		{ "macro", 3 }
	local function pulse(b)
		for _, o in ipairs(M.frames) do
			if o.__kind == "Frame" and o.__parent == b then
				for _, t in ipairs(M.frames) do
					if t.__kind == "CreateTexture" and t.__parent == o and t.__atlas == "UI-HUD-ActionBar-IconFrame-Mouseover" then
						return o, t, groupOf(t)
					end
				end
			end
		end
	end
	local function pulsing(b)
		local gate, _, g = pulse(b)
		return gate and gate.__shown and g and g.__playing and true or false
	end
	local function listening(e)
		for _, o in ipairs(M.frames) do if o.__events[e] and o.__scripts.OnEvent then return true end end
		return false
	end
	check("Panic: four buttons to try it on", D ~= nil)
	check("... out of a fight nothing pulses and your health is not listened to", not pulse(A) and not listening("UNIT_HEALTH"))
	combat = true
	M.fire("PLAYER_REGEN_DISABLED")
	check("a fight: Death Coil (by name, any rank) and the Howl of Terror macro pulse, Shadow Bolt doesn't",
		pulsing(A) and pulsing(D) and not pulsing(C))
	check("... the Healthstone's name not loaded yet: it waits for the game's item info", not pulsing(B)
		and listening("GET_ITEM_INFO_RECEIVED"))
	items[5510] = "Major Healthstone"
	M.fire("GET_ITEM_INFO_RECEIVED", 5510, true)
	M.flushTimers()
	check("... and pulses once the game has it (then stops waiting)", pulsing(B) and not listening("GET_ITEM_INFO_RECEIVED"))
	-- the warlock's Create Healthstone holds the word but is not the stone (audit Nov 10, F3)
	spells[6202] = "Create Healthstone"
	info[slotOf(C)] = { "spell", 6202 }
	M.fire("ACTIONBAR_SLOT_CHANGED", slotOf(C))
	M.flushTimers()
	check("... Create Healthstone doesn't pulse, the stone still does", not pulsing(C) and pulsing(B))
	info[slotOf(C)] = { "spell", 686 }
	M.fire("ACTIONBAR_SLOT_CHANGED", slotOf(C))
	M.flushTimers()
	local gate, tex, g = pulse(A)
	check("... the game's spell highlight, looping 0.35 s up and down at half strength, tinted with the bar's gradient",
		tex.__blend == "ADD" and g.__loop == "REPEAT" and g.__anims[1].__to == 0.5 and g.__anims[1].__dur == 0.35
		and g.__anims[2].__to == 0 and tex.__grad and tex.__desat == true)
	check("... on the button, so it fades with its bar (QuietHUD's row)", gate.__parent == A)
	local c = curves[#curves]
	check("... a step curve over your health: 1 under 30%, 0 from 30% up", c and c.type == "Step" and #c.points == 4
		and c.points[2][2] == 1 and c.points[3][1] == 0.3 and c.points[3][2] == 0)
	hp = 0.8
	M.fire("UNIT_HEALTH", "player")
	local high = gate.__alpha
	hp = 0.25
	M.fire("UNIT_HEALTH", "player")
	check("... health 80%: hidden; 25%: shown (the game's number, never read here)", high == 0 and gate.__alpha == 1
		and select(1, pulse(D)).__alpha == 1)
	M.fire("UNIT_HEALTH", "target")
	check("... another unit's health changes nothing", gate.__alpha == 1)
	info[slotOf(A)] = { "spell", 686 }
	local before = #M.timers
	M.fire("UPDATE_BONUS_ACTIONBAR")
	M.fire("ACTIONBAR_SLOT_CHANGED", slotOf(A))
	check("a page or slot change in a fight: read again once, a frame later", #M.timers == before + 1)
	M.flushTimers()
	check("... Death Coil's button now holds Shadow Bolt: it stops", not pulsing(A) and pulsing(D))
	combat = false
	M.fire("PLAYER_REGEN_ENABLED")
	check("the fight ends: every pulse stops, your health is not listened to", not pulsing(B) and not pulsing(D)
		and not listening("UNIT_HEALTH") and not listening("UPDATE_BONUS_ACTIONBAR"))
	local noUpdate = true
	for _, b in ipairs({ A, B, C, D }) do
		local gt, t = pulse(b)
		if (gt and gt.__scripts.OnUpdate) or (t and t.__scripts.OnUpdate) then noUpdate = false end
	end
	check("... no OnUpdate on any pulse (the game's animations), no timer left", noUpdate and #M.timers == 0)
	info[slotOf(A)] = { "spell", 17926 }
	local opts = _G.WackyBarsOptions
	if not opts.__shown then SlashCmdList.WACKYBARS("") end
	local box
	for _, o in ipairs(M.frames) do
		if M.inOptions(o) and o.__text == "Panic flash" then box = o.__points[1][2] end
	end
	box.__scripts.OnClick(box)
	combat = true
	M.fire("PLAYER_REGEN_DISABLED")
	check("the box in /wbars unticked: a fight pulses nothing, health not listened to", DB.noPanic == true
		and not pulsing(A) and not listening("UNIT_HEALTH"))
	combat = false
	M.fire("PLAYER_REGEN_ENABLED")
	SlashCmdList.WACKYBARS("")
	if not opts.__shown then SlashCmdList.WACKYBARS("") end
	box.__scripts.OnClick(box)
	combat = true
	M.fire("PLAYER_REGEN_DISABLED")
	check("... ticked again: it pulses in the next fight", DB.noPanic == nil and pulsing(A))
	combat = false
	M.fire("PLAYER_REGEN_ENABLED")
end

-- Proc light (Proc.lua, his "you can do the thing where it lights up the things i should cast when it procs to"): while
-- Revelation (buff 1323392) is on you, the buttons of the spells to spend it on pulse; off unless its /wbars box is ticked.
do
	local info, spells = {}, { [686] = "Shadow Bolt", [17926] = "Death Coil" }
	rawset(_G, "GetActionInfo", function(slot) local i = info[slot] if i then return i[1], i[2], i[3] end end)
	C_Spell.GetSpellName = function(id) return spells[id] end
	local aura
	rawset(_G, "C_UnitAuras", { GetPlayerAuraBySpellID = function(id) if id == 1323392 then return aura end end })
	local picked, seen = {}, {}
	for _, v in ipairs(M.frames) do
		if rawget(v, "wb") and v.__shown and v.wb.bar.frame.__shown and #picked < 2 then
			local kind, slot = v:GetAction()
			if kind == "action" and type(slot) == "number" and not seen[slot] then
				seen[slot] = true
				picked[#picked + 1] = v
			end
		end
	end
	local A, B = picked[1], picked[2]
	local function slotOf(b) return select(2, b:GetAction()) end
	info[slotOf(A)], info[slotOf(B)] = { "spell", 686 }, { "spell", 17926 }
	local function lit(b)
		for _, o in ipairs(M.frames) do
			if rawget(o, "wbProc") and o.__parent == b and o.__shown then
				for _, t in ipairs(M.frames) do
					if t.__kind == "CreateTexture" and t.__parent == o then
						local g = groupOf(t)
						return g and g.__playing and true or false, t, g
					end
				end
			end
		end
		return false
	end
	local function listening(e)
		for _, o in ipairs(M.frames) do if o.__events[e] and o.__scripts.OnEvent then return true end end
		return false
	end
	local label = "Proc light"
	local function box()
		local opts = _G.WackyBarsOptions
		if not opts.__shown then SlashCmdList.WACKYBARS("") end
		for _, o in ipairs(M.frames) do
			if M.inOptions(o) and o.__text == label then return o.__points[1][2] end
		end
	end
	check("Proc light: two buttons to try it on", B ~= nil)
	aura = { spellId = 1323392 }
	M.fire("UNIT_AURA", "player")
	check("... off by default: your buffs aren't listened to, nothing lights", DB.procLight == nil
		and not listening("UNIT_AURA") and not lit(A))
	local b = box()
	check("... its box sits on the Alerts tab", b ~= nil)
	b.__scripts.OnClick(b)
	check("ticked: your buffs are listened to, Revelation already up lights Shadow Bolt, not Death Coil",
		DB.procLight == true and listening("UNIT_AURA") and lit(A) and not lit(B))
	local _, tex, g = lit(A)
	check("... the game's spell highlight at full strength, looping, tinted with the bar's gradient",
		tex.__blend == "ADD" and g.__loop == "REPEAT" and g.__anims[1].__to == 1 and tex.__grad)
	info[slotOf(B)] = { "spell", 686 }
	local before = #M.timers
	M.fire("ACTIONBAR_SLOT_CHANGED", slotOf(B))
	check("a slot change while it's up: read again a frame later", #M.timers == before + 1)
	M.flushTimers()
	check("... the second button now holds Shadow Bolt: it lights too", lit(B))
	-- (a buff the game hides: it says so, and the lookup returns nothing at all, RequiresNonSecretAura)
	local hiddenNow = true
	rawset(_G, "C_Secrets", { ShouldSpellAuraBeSecret = function() return hiddenNow end })
	local saved = aura
	aura = nil
	M.fire("UNIT_AURA", "player")
	check("a hidden buff (no values at all, in a fight): the lights stay", lit(A) and lit(B))
	M.fire("PLAYER_REGEN_ENABLED")
	check("... still hidden at the fight's end: they stay", lit(A))
	hiddenNow = false
	aura = saved
	M.fire("PLAYER_REGEN_ENABLED")
	check("... the fight is over and the buff is readable, still up: they stay", lit(A) and lit(B))
	aura = nil
	M.fire("UNIT_AURA", "target")
	check("another unit's buffs: nothing", lit(A))
	M.fire("UNIT_AURA", "player")
	local procEvents
	for _, o in ipairs(M.frames) do if o.__events.UNIT_AURA and o.__scripts.OnEvent then procEvents = o end end
	check("Revelation spent: both stop, its slot changes aren't listened to", not lit(A) and not lit(B)
		and procEvents and not procEvents.__events.ACTIONBAR_SLOT_CHANGED)
	aura = { spellId = 1323392 }
	M.fire("UNIT_AURA", "player")
	check("the next proc: Shadow Bolt lights again", lit(A) and lit(B))
	local now = GetTime()
	aura = { spellId = 1323392, expirationTime = now + 15 }
	M.fire("UNIT_AURA", "player")
	hiddenNow = true
	aura = nil
	M.fire("UNIT_AURA", "player")
	check("hidden while up, with its end time known: still lit", lit(A))
	local realTime = GetTime
	rawset(_G, "GetTime", function() return now + 16 end)
	M.flushTimers()
	check("... its 15 s run out while hidden: the timer at its end turns it off", not lit(A) and not lit(B))
	rawset(_G, "GetTime", realTime)
	hiddenNow = false
	aura = { spellId = 1323392 }
	M.fire("UNIT_AURA", "player")
	b = box()
	b.__scripts.OnClick(b)
	check("unticked: everything stops, your buffs aren't listened to", DB.procLight == nil and not lit(A)
		and not listening("UNIT_AURA"))
	SlashCmdList.WACKYBARS("")
	aura = nil
end

-- Your keys on Warlock HUD's icons (WhudKeys.lua, his "just like a wackybar thing that overlays the keys their to"): each icon
-- whose picture is on one of your keys shows that key; Warlock HUD itself is left as it is.
do
	local function listening(e)
		for _, o in ipairs(M.frames) do if o.__events[e] and o.__scripts.OnEvent and not o.wbJobs then return true end end
		return false
	end
	check("Warlock HUD keys: nothing listened to until Warlock HUD is there at login", not listening("ACTIONBAR_SLOT_CHANGED"))
	-- a plain keyboard button and a Shift keyboard button that show a slot, as they are now
	local plain, shiftB
	for _, v in ipairs(M.frames) do
		if rawget(v, "wb") and v.__shown and v.wb.bar.frame.__shown and v.wb.def and select(1, v:GetAction()) == "action"
			and DB.keys[v.wb.id] == nil then
			if v.wb.bar.id == "Plain" and not plain then plain = v end
			if v.wb.bar.id == "Shift" and not shiftB then shiftB = v end
		end
	end
	local sA, sB = select(2, plain:GetAction()), select(2, shiftB:GetAction())
	local pics = { [sA] = 136197, [sB] = 136200, [45] = 136300 } -- (45: Action Bar 5 button 9, on Caps Lock, no WackyBars spot)
	C_ActionBar.GetActionTexture = function(slot) return pics[slot] end
	local function icon(parent, x, pic)
		local t = M.newObj("Texture", nil, parent)
		rawset(t, "__pic", pic)
		rawset(t, "GetObjectType", function() return "Texture" end)
		rawset(t, "GetTextureFileID", function(s) return s.__pic end)
		rawset(t, "SetTexture", function(s, p) rawset(s, "__pic", p) end)
		t.__points = { { "CENTER", parent, "CENTER", x, 0 } }
		return t
	end
	local function row(list, holder)
		local a = M.newObj("Frame")
		local regions = {}
		local on = a
		if holder then
			on = M.newObj("Frame", nil, a)
			rawset(on, "GetRegions", function() return unpack(regions) end)
			rawset(a, "GetRegions", function() end)
		else
			rawset(a, "GetRegions", function() return unpack(regions) end)
		end
		for i, pic in ipairs(list) do regions[i] = icon(on, i * 40, pic) end
		rawset(a, "GetChildren", function(s)
			local out = {}
			for _, o in ipairs(M.frames) do if o.__parent == s and o.__kind == "Frame" then out[#out + 1] = o end end
			return unpack(out)
		end)
		return a, regions
	end
	local mainA, main = row({ 136197, 999 })
	local utilA, util = row({ 136200, 135230 }) -- (135230: a Healthstone)
	for _, t in ipairs(util) do rawset(t, "__w", 24) end
	local buffA, buff = row({ 136300 }, true)
	local rebuilt = false
	local main2A, main2 = row({ 136200, 136197 })
	rawset(_G, "WarlockHudAPI", {
		GetDemoAnchors = function()
			if rebuilt then return { main = main2A, utility = utilA, buffs = buffA } end
			return { main = mainA, utility = utilA, buffs = buffA }
		end,
		Rebuild = function() rebuilt = true return true end,
		Stones = { { name = "Healthstone", ids = { 5512 } } },
	})
	-- (Warlock HUD's global that every rebuild of its own ends with)
	rawset(_G, "WarlockHudRefreshNameplates", function() end)
	local function keyOn(t)
		for _, o in ipairs(M.frames) do
			local p = o.__kind == "CreateFontString" and o.__points[#o.__points]
			if p and p[2] == t and o.__shown then return o.__text, o end
		end
	end
	local pointsBefore = #main[1].__points
	M.fire("PLAYER_LOGIN")
	M.flushTimers()
	local plainKey = plain.wb.spot.label
	check(("Warlock HUD's icons show the key: %s (plain keyboard), s%s (Shift keyboard, its modifier shown)"):format(plainKey,
		shiftB.wb.spot.label), keyOn(main[1]) == plainKey and keyOn(util[1]) == "s" .. shiftB.wb.spot.label)
	check("... a key bound to a game bar button that is no WackyBars spot: the game's key text", keyOn(buff[1]) == "CAPSLOCK")
	rawset(buff[1], "__w", 10) -- (narrower than the key text: his "can we take this caps text off here")
	M.fire("UPDATE_BINDINGS")
	M.flushTimers()
	check("... a key wider than its icon is left off (his Caps on Warlock HUD's small buff icons)", keyOn(buff[1]) == nil)
	rawset(buff[1], "__w", nil)
	M.fire("UPDATE_BINDINGS")
	M.flushTimers()
	check("... an icon whose picture is on no key shows none", keyOn(main[2]) == nil)
	local _, fs = keyOn(main[1])
	local ov = fs and fs.__parent
	check("... in WackyBars' own frame on the row, at the icon's top right, like an action button's key", ov
		and ov.__parent == mainA and fs.__points[#fs.__points][1] == "TOPRIGHT" and not ov.__scripts.OnUpdate)
	do -- his "the ability you marked as swu is actually 1": a macro showing a spell's picture, earlier in the order, loses to
		-- the slot holding the spell itself
		local oldInfo = GetActionInfo
		pics[sA], pics[sB] = 136500, 136500
		rawset(_G, "GetActionInfo", function(slot)
			if slot == sA then return "macro", 1 end
			if slot == sB then return "spell", 172 end
		end)
		main[1]:SetTexture(136500)
		M.flushTimers()
		check("a macro showing a spell's picture loses to the slot with the spell itself (his sWU that is really 1)",
			keyOn(main[1]) == "s" .. shiftB.wb.spot.label)
		-- both macros (his case: "Ago..." on 1 is a macro too): a macro casting only that spell beats a Spam macro, even one
		-- on a key without a modifier and earlier in the order
		rawset(_G, "GetActionInfo", function(slot)
			if slot == sA then return "macro", 1 end
			if slot == sB then return "macro", 2 end
		end)
		local bodies = { [1] = "#showtooltip\n/castsequence reset=3 Shadow Bolt, Immolate, Corruption\n/cast Life Tap",
			[2] = "#showtooltip\n/cast [@mouseover,harm,nodead][] Curse of Agony" }
		rawset(_G, "GetMacroInfo", function(id) return id == 1 and "Spam" or "Agony", 0, bodies[id] end)
		pics[sA], pics[sB] = 136501, 136501
		main[1]:SetTexture(136501)
		M.flushTimers()
		check("two macros, one picture: the macro casting only that spell wins over the Spam macro (his \"still sWU\")",
			keyOn(main[1]) == "s" .. shiftB.wb.spot.label)
		bodies[1] = "/cast [@mouseover,harm][] Curse of Agony"
		M.fire("ACTIONBAR_SLOT_CHANGED")
		M.flushTimers()
		check("... two one-spell macros: the key without Shift, Ctrl or Alt wins", keyOn(main[1]) == plain.wb.spot.label)
		rawset(_G, "GetMacroInfo", nil)
		rawset(_G, "GetActionInfo", oldInfo)
		pics[sA], pics[sB] = 136197, 136200
		main[1]:SetTexture(136197)
		M.flushTimers()
	end
	check("... Warlock HUD left as it is (its icons keep their places, its rows get no scripts)", #main[1].__points == pointsBefore
		and next(mainA.__scripts) == nil and next(buffA.__scripts) == nil)
	DB.keys[plain.wb.id] = "Z"
	SlashCmdList.WACKYBARS("status")
	M.flushTimers()
	check("a key changed in Edit keys: the icon shows the new key", keyOn(main[1]) == "Z")
	DB.keys[plain.wb.id] = nil
	SlashCmdList.WACKYBARS("status")
	M.flushTimers()
	main[2]:SetTexture(136200)
	M.flushTimers()
	check("Warlock HUD changes an icon's picture: its key follows", keyOn(main[2]) == "s" .. shiftB.wb.spot.label)
	main[1]:Hide()
	check("Warlock HUD hides an icon: its key hides too", keyOn(main[1]) == nil)
	main[1]:Show()
	check("... and shows again with it", keyOn(main[1]) == plainKey)
	WarlockHudAPI.Rebuild()
	M.flushTimers()
	check("Warlock HUD rebuilds its rows: the keys go onto the new icons", keyOn(main2[1]) == "s" .. shiftB.wb.spot.label
		and keyOn(main2[2]) == plainKey and fs.__parent.__parent == main2A)
	do -- a rebuild of its own (a pet summoned, Warlock HUD's UNIT_PET): new rows, no API call, only its global at the end
		local main3A, main3 = row({ 136197, 136200 })
		local api = WarlockHudAPI
		local oldGet = api.GetDemoAnchors
		api.GetDemoAnchors = function() return { main = main3A, utility = utilA, buffs = buffA } end
		WarlockHudRefreshNameplates()
		M.flushTimers()
		check("Warlock HUD rebuilds by itself on a pet summoned: the keys go onto its new rows (his \"the binds are gone on whud\")",
			keyOn(main3[1]) == plainKey and keyOn(main3[2]) == "s" .. shiftB.wb.spot.label)
		api.GetDemoAnchors = oldGet
		WarlockHudRefreshNameplates()
		M.flushTimers()
	end
	M.fire("UPDATE_BINDINGS")
	M.fire("ACTIONBAR_SLOT_CHANGED", 1)
	M.fire("ACTIONBAR_SLOT_CHANGED", 2)
	check("bindings or slots changing: worked out again once, a frame later", #M.timers == 1)
	M.flushTimers()
	rawset(_G, "WarlockHudAPI", nil)
	rawset(_G, "WarlockHudRefreshNameplates", nil)
end

-- Ready shine (Ready.lua, his "probably do fear and other big spells"): a big cooldown's button shines once when its sweep
-- ends, a sweep under 3 seconds (the global cooldown) never; Interrupt nudge (Nudge.lua, his "maybe this to if its legal"):
-- your enemy target's cast makes the buttons that can stop it pulse until it ends.
do
	local now = 0
	local oldTime = GetTime
	rawset(_G, "GetTime", function() return now end)
	local info, spells = {}, { [17926] = "Death Coil", [686] = "Shadow Bolt", [19244] = "Spell Lock" }
	rawset(_G, "GetActionInfo", function(slot) local i = info[slot] if i then return i[1], i[2], i[3] end end)
	C_Spell.GetSpellName = function(id) return spells[id] end
	local picked, seen = {}, {}
	for _, v in ipairs(M.frames) do
		if rawget(v, "wb") and v.__shown and v.wb.bar.frame.__shown and #picked < 3 then
			local kind, slot = v:GetAction()
			if kind == "action" and type(slot) == "number" and not seen[slot] then
				seen[slot] = true
				picked[#picked + 1] = v
			end
		end
	end
	local A, C, S = picked[1], picked[2], picked[3]
	local function slotOf(b) return select(2, b:GetAction()) end
	info[slotOf(A)], info[slotOf(C)], info[slotOf(S)] = { "spell", 17926 }, { "spell", 686 }, { "macro", 1, "spell" }
	info[slotOf(S)] = { "macro", 19244, "spell" } -- (a macro casting Spell Lock)
	-- (fresh sweeps on the three buttons: the ones made at load were followed before this test's hooks existed)
	for _, b in ipairs({ A, C, S }) do rawset(b, "cooldown", M.newObj("Cooldown", nil, b)) end
	SlashCmdList.WACKYBARS("status")
	local function glowOn(b)
		for _, o in ipairs(M.frames) do
			if o.__kind == "Frame" and o.__parent == b then
				for _, t in ipairs(M.frames) do
					if t.__kind == "CreateTexture" and t.__parent == o and t.__atlas == "UI-HUD-ActionBar-IconFrame-Mouseover" then
						local g = groupOf(t)
						if g and g.__playing then return o, t, g end
					end
				end
			end
		end
	end
	local function stopAll()
		for _, o in ipairs(M.frames) do if o.__kind == "CreateAnimationGroup" then rawset(o, "__playing", false) end end
	end
	stopAll()
	-- the global cooldown: 1.5 s, then cleared
	A.cooldown:SetCooldown(0, 1.5)
	now = 1.5
	A.cooldown:Clear()
	check("Ready shine: the global cooldown ending lights nothing", not glowOn(A))
	-- Death Coil cast: a 2 minute sweep, then cleared when it is back
	now = 10
	A.cooldown:SetCooldown(10, 120)
	A.cooldown:SetCooldown(10, 120) -- (the button sets it again and again: the start stays)
	C.cooldown:SetCooldown(10, 8)
	now = 130
	A.cooldown:Clear()
	C.cooldown:Clear()
	local _, tex, g = glowOn(A)
	check("Death Coil comes back after 2 minutes: its button shines once (the game's highlight, tinted, not looping)",
		g ~= nil and g.__loop ~= "REPEAT" and tex.__grad ~= nil and tex.__blend == "ADD")
	check("... Shadow Bolt's sweep ending lights nothing (not a big spell)", not glowOn(C))
	-- the copy of the sweep running out (the button never cleared its own): the same
	stopAll()
	now = 200
	A.cooldown:SetCooldown(200, 120)
	now = 320
	local mirror
	for _, o in ipairs(M.frames) do
		if o.__kind == "Cooldown" and o.__parent == A and o.__scripts.OnCooldownDone then mirror = o end
	end
	if mirror then mirror.__scripts.OnCooldownDone(mirror) end
	check("... also when WackyBars' own copy of the sweep runs out first, and only once", glowOn(A) ~= nil)
	stopAll()
	A.cooldown:Clear()
	check("... (the button's clear right after shines nothing more)", not glowOn(A))
	DB.noReady = true
	now = 400
	A.cooldown:SetCooldown(400, 120)
	now = 520
	A.cooldown:Clear()
	check("... the box in /wbars unticked: nothing shines", not glowOn(A))
	DB.noReady = nil
	-- After a loading screen (a /reload too) the first sweeps are cooldowns that were already running (KeyUI read, Dec 8;
	-- the Dec 8 audit, findings 4 to 6): then, and only then, the game's own cooldown is read. One longer than a global
	-- cooldown (and not flagged as one) that has really run out shines, even under 3 s; one cleared early doesn't.
	local cds, reads = {}, 0
	C_ActionBar.GetActionCooldown = function(slot) reads = reads + 1 return cds[slot] or { isActive = false, isEnabled = true } end
	local function loaded(t) now = t M.fire("PLAYER_ENTERING_WORLD") end
	stopAll()
	loaded(600)
	cds[slotOf(A)] = { isActive = true, isEnabled = true, isOnGCD = false, startTime = 482, duration = 120 }
	A.cooldown:SetCooldown(482, 120) -- (2 s left)
	now = 602
	A.cooldown:Clear()
	check("after a /reload, Death Coil with 2 s left: back, it shines", glowOn(A) ~= nil)
	stopAll()
	loaded(650)
	cds[slotOf(A)] = { isActive = true, isEnabled = true, isOnGCD = false, startTime = 532, duration = 120 }
	A.cooldown:SetCooldown(532, 120)
	now = 651
	A.cooldown:Clear() -- (the bar paged, or a loss of control sweep took its place: 1 s left)
	check("... that sweep cleared early (paged away, a stun's sweep): nothing", not glowOn(A))
	loaded(700)
	cds[slotOf(A)] = { isActive = true, isEnabled = true, isOnGCD = false, startTime = 700, duration = 1.5 }
	A.cooldown:SetCooldown(700, 1.5)
	now = 701.5
	A.cooldown:Clear()
	check("... a global cooldown the flag got wrong (Fear has nothing longer): nothing", not glowOn(A))
	loaded(750)
	cds[slotOf(A)] = { isActive = true, isEnabled = true, isOnGCD = true, startTime = 682, duration = 70 }
	A.cooldown:SetCooldown(682, 70)
	now = 752
	A.cooldown:Clear()
	check("... flagged as the global cooldown: nothing", not glowOn(A))
	now = 800 -- (well past the loading screen)
	reads = 0
	cds[slotOf(A)] = { isActive = true, isEnabled = true, isOnGCD = false, startTime = 798, duration = 120 }
	A.cooldown:SetCooldown(798, 120)
	A.cooldown:SetCooldown(798, 120)
	check("... in play, the game's cooldown is never read (no cost on every sweep)", reads == 0)
	now = 801
	A.cooldown:Clear()
	local SECRET, oldSecret = {}, rawget(_G, "issecretvalue")
	rawset(_G, "issecretvalue", function(v) return v == SECRET end)
	loaded(900)
	cds[slotOf(A)] = { isActive = true, isEnabled = true, isOnGCD = false, startTime = SECRET, duration = SECRET }
	A.cooldown:SetCooldown(782, 120)
	now = 902
	A.cooldown:Clear()
	check("... its numbers hidden (a fight): the 3 s rule, no error", not glowOn(A) and #M.errors == 0)
	rawset(_G, "issecretvalue", oldSecret)
	C_ActionBar.GetActionCooldown = function() error("not a valid action slot") end
	loaded(1000)
	A.cooldown:SetCooldown(1000, 1.5)
	now = 1001.5
	A.cooldown:Clear()
	local shortShone = glowOn(A) ~= nil
	now = 1010
	A.cooldown:SetCooldown(1010, 120)
	now = 1130
	A.cooldown:Clear()
	check("... the game's answer failing: the 3 s rule, no error", not shortShone and glowOn(A) ~= nil and #M.errors == 0)
	stopAll()
	C_ActionBar.GetActionCooldown = nil
	-- Interrupt nudge
	stopAll()
	local enemy = true
	rawset(_G, "UnitCanAttack", function() return enemy end)
	M.fire("UNIT_SPELLCAST_START", "target")
	check("Interrupt nudge: your enemy target starts a cast: Death Coil and the Spell Lock macro pulse, Shadow Bolt doesn't",
		glowOn(A) ~= nil and glowOn(S) ~= nil and not glowOn(C))
	local _, _, ng = glowOn(A)
	check("... looping, like Panic flash", ng and ng.__loop == "REPEAT")
	M.fire("UNIT_SPELLCAST_STOP", "target")
	check("... the cast ends: they stop", not glowOn(A) and not glowOn(S))
	M.fire("UNIT_SPELLCAST_CHANNEL_START", "target")
	M.fire("PLAYER_TARGET_CHANGED")
	check("... a channel, then you change target: they stop", not glowOn(A))
	M.fire("UNIT_SPELLCAST_START", "focus")
	check("... another unit's cast: nothing", not glowOn(A))
	enemy = false
	M.fire("UNIT_SPELLCAST_START", "target")
	check("... a friendly target's cast: nothing", not glowOn(A))
	enemy = true
	DB.noNudge = true
	M.fire("UNIT_SPELLCAST_START", "target")
	check("... the box in /wbars unticked: nothing", not glowOn(A))
	DB.noNudge = nil
	M.fire("UNIT_SPELLCAST_START", "target")
	M.fire("PLAYER_REGEN_ENABLED")
	check("... the fight ends: they stop", not glowOn(A))
	-- The game's own interrupt flag (KeyUI read, Dec 8): a button holding a spell that can interrupt pulses whatever its name,
	-- on any class; the stuns stay on the lists by name.
	local flagged = {}
	C_ActionBar.IsInterruptAction = function(slot) return flagged[slot] or false end
	flagged[slotOf(C)] = true
	M.fire("UNIT_SPELLCAST_START", "target")
	check("Interrupt nudge, the game's interrupt flag: a flagged button pulses, not on the list", glowOn(C) ~= nil
		and glowOn(A) ~= nil)
	M.fire("UNIT_SPELLCAST_STOP", "target")
	C_ActionBar.IsInterruptAction = function() error("not a valid action slot") end
	M.fire("UNIT_SPELLCAST_START", "target")
	check("... the game's answer failing: the list still counts, no error", glowOn(A) ~= nil and not glowOn(C)
		and #M.errors == 0)
	M.fire("UNIT_SPELLCAST_STOP", "target")
	local SECRET, oldSecret = {}, rawget(_G, "issecretvalue")
	C_ActionBar.IsInterruptAction = function() return SECRET end
	rawset(_G, "issecretvalue", function(v) return v == SECRET end)
	M.fire("UNIT_SPELLCAST_START", "target")
	check("... a hidden answer counts as no (else every button would pulse)", glowOn(A) ~= nil and not glowOn(C))
	M.fire("UNIT_SPELLCAST_STOP", "target")
	rawset(_G, "issecretvalue", oldSecret)
	-- a class with no list (a warrior) listens too, only while the game has the flag
	local oldClass = rawget(_G, "UnitClass")
	rawset(_G, "UnitClass", function() return "Warrior", "WARRIOR", 1 end)
	local function warrior()
		local n = #M.frames
		M.run(HERE .. "/WackyBars/Nudge.lua", "WackyBars", { wb = setmetatable({ optionRows = {} }, { __index = wbNs.wb }) })
		local ev
		for i = n + 1, #M.frames do
			local f = M.frames[i]
			if f.__kind == "Frame" and f.__events.PLAYER_LOGIN then ev = f end
		end
		if ev then ev.__scripts.OnEvent(ev, "PLAYER_LOGIN") end
		return ev
	end
	C_ActionBar.IsInterruptAction = nil
	local ev = warrior()
	check("... a warrior, no flag in the game: nothing listened to", ev and not ev.__events.UNIT_SPELLCAST_START)
	if ev then ev:UnregisterAllEvents() end
	C_ActionBar.IsInterruptAction = function(slot) return flagged[slot] or false end
	ev = warrior()
	check("... a warrior with the flag: listens", ev and ev.__events.UNIT_SPELLCAST_START and ev.__events.PLAYER_TARGET_CHANGED)
	if ev then ev:UnregisterAllEvents() end
	rawset(_G, "UnitClass", oldClass)
	C_ActionBar.IsInterruptAction = nil
	rawset(_G, "UnitCanAttack", nil)
	rawset(_G, "GetTime", oldTime)
end

do -- Hypershift while held (Hold.lua; his ask, Nov 12): End (xremap's stand-in for the Naga's F14 on blue) held turns the plain
	-- mouse keys into the Hypershift bar's, through a secure snippet run here by a small stand-in for the game's
	local hold, refs = _G.WackyBarsHyperHold, {}
	rawset(hold, "SetFrameRef", function(_, k, f) refs[k] = f end)
	SlashCmdList.WACKYBARS("status")
	local env = { tostring = tostring }
	local snippet = assert(loadstring("local self, button, down = ...\n" .. hold.__attrs._onclick))
	setfenv(snippet, env)
	local handle = {
		GetAttribute = function(_, k) return hold.__attrs[k] end,
		SetAttribute = function(_, k, v) hold.__attrs[k] = v end,
		GetFrameRef = function(_, k) return refs[k] end,
		SetBinding = function(_, p, key, cmd) SetOverrideBinding(hold, p, key, cmd) end,
		SetBindingClick = function(_, p, key, name, how) SetOverrideBindingClick(hold, p, key, name, how) end,
		ClearBindings = function() ClearOverrideBindings(hold) end,
	}
	local function press(down) snippet(handle, "LeftButton", down) end
	local bar = _G.WackyBarsMouseHyper
	check("Hypershift held: End presses the hold button", overrides.END and overrides.END.click == "WackyBarsHyperHold")
	check("... its bar is protected and hidden until End is down", bar.__template == "SecureFrameTemplate" and not bar.__shown
		and refs.bar == bar)
	check("... up: side 1 (F1) still does its own job", overrides.F1 == nil)
	local told = {}
	rawset(_G, "QuietHUD_HeldBar", function(holders, on) told[#told + 1] = { holders = holders, on = on } end)
	press(true)
	check("End down: the bar shows", bar.__shown)
	check("... QuietHUD is told, with the bar's holders (it brings them up to the Shown)", #told == 1 and told[1].on == true
		and told[1].holders[8] == _G.WackyBarsHoldMouseHyper8)
	check("... side 1 (F1) fires Hypershift side 1's (Bar 8 button 10, the game's command)", overrides.F1
		and overrides.F1.cmd == "MULTIACTIONBAR7BUTTON10" and overrides.F1.priority)
	check("... side 12 (=) fires Numpad +'s", overrides["="] and overrides["="].cmd == "MULTIACTIONBAR7BUTTON3")
	check("... side 2 (F2) clicks Hypershift side 2's spare slot the library's way", overrides.F2
		and overrides.F2.click == "WackyBarsMouseHyperSide2" and overrides.F2.how == "Keybind")
	check("... E1, E2 and the wheel click press the Hypershift bar's own", overrides.NUMPADMULTIPLY
		and overrides.NUMPADMULTIPLY.click == "WackyBarsMouseHyperEdge1" and overrides.NUMPADDIVIDE.click == "WackyBarsMouseHyperEdge2"
		and overrides.BUTTON3.click == "WackyBarsMouseHyperWheel")
	check("... Shift + side and Alt + side are left as they are", overrides["SHIFT-F1"] == nil and overrides["ALT-F1"] == nil)
	press(true)
	check("... the key repeating changes nothing", overrides.F1 and bar.__shown)
	press(false)
	check("End up: the keys are the plain ones again (the wheel click its plain button's), the bar goes", overrides.F1 == nil
		and overrides.BUTTON3 and overrides.BUTTON3.click == "WackyBarsMousePlainWheel" and overrides.END and not bar.__shown)
	check("... the bar's own keys (Numpad) never touched", overrides.NUMPAD1 == nil)
	check("... and QuietHUD told it went", told[#told].on == false)
	rawset(_G, "QuietHUD_HeldBar", nil)
	DB.hidden.MouseHyperSide2 = true
	SlashCmdList.WACKYBARS("status")
	press(true)
	check("a Hypershift spot you hid: its side key does nothing while held", overrides.F2 and overrides.F2.click == "WackyBarsNone")
	press(false)
	DB.hidden.MouseHyperSide2 = nil
	-- (the box: his Naga blue profile's hold, off for a new install since Dec 1; audit Nov 29, finding 3)
	local hyperRow
	for _, r in ipairs(wbNs.wb.optionRows) do if r.label:find("^Hypershift bar only while") then hyperRow = r end end
	hyperRow.set(false)
	SlashCmdList.WACKYBARS("status")
	check("box unticked: the bar stays on screen and End is not taken (the side keys stay their own)", bar.__shown
		and overrides.END == nil and hold.__attrs.count == 0 and not hyperRow.get())
	DB.hyperEnd = true -- (a setting saved before Dec 1 with the box unticked: End was taken then, and it keeps that)
	SlashCmdList.WACKYBARS("status")
	check("a setting saved before with the box unticked keeps End: the bar on screen", bar.__shown
		and overrides.END and overrides.END.click == "WackyBarsHyperHold")
	press(true)
	check("... and End still turns the side keys into Hypershift's", overrides.F1 and overrides.F1.cmd == "MULTIACTIONBAR7BUTTON10"
		and bar.__shown)
	press(false)
	check("... let go: still shown", bar.__shown)
	hyperRow.set(true)
	SlashCmdList.WACKYBARS("status")
	check("ticking the box: the whole hold, End taken, the bar only while held", hyperRow.get() and DB.hyperAlways == nil
		and DB.hyperEnd == nil and overrides.END and overrides.END.click == "WackyBarsHyperHold" and not bar.__shown)
	hyperRow.set(false)
	SlashCmdList.WACKYBARS("status")
	check("... unticked again: End is free (the old way is gone once the box is clicked)", overrides.END == nil and bar.__shown)
	hyperRow.set(true)
	DB.off.MouseHyper = true
	SlashCmdList.WACKYBARS("status")
	check("Hypershift bar off: End is not taken", overrides.END == nil and hold.__attrs.count == 0)
	DB.off.MouseHyper = nil
	SlashCmdList.WACKYBARS("status")
	WackyBars_ToggleMove()
	check("Move bars: the Hypershift bar shows to be moved", bar.__shown)
	WackyBars_ToggleMove()
	check("... done: hidden again", not bar.__shown)
	-- Shift and Ctrl bars while held (his ask, Nov 12): their copies on a state driver, the game's own [mod:] check
	local S, MS, C, MC, A = _G.WackyBarsShift, _G.WackyBarsMouseShift, _G.WackyBarsCtrl, _G.WackyBarsMouseCtrl, _G.WackyBarsAlt
	local function rule(f) return drivers[f] and drivers[f].visibility end
	local offWas = { DB.off.Shift, DB.off.MouseShift, DB.off.Ctrl, DB.off.MouseCtrl, DB.off.Alt }
	DB.off.Shift, DB.off.MouseShift, DB.off.Ctrl, DB.off.MouseCtrl, DB.off.Alt = nil, nil, nil, nil, nil
	SlashCmdList.WACKYBARS("status")
	check("Shift and Ctrl copies on: protected frames, shown by the game only while their key is held",
		S.__template == "SecureFrameTemplate" and MC.__template == "SecureFrameTemplate"
		and rule(S) == "[mod:shift] show; hide" and rule(MS) == "[mod:shift] show; hide"
		and rule(C) == "[mod:ctrl] show; hide" and rule(MC) == "[mod:ctrl] show; hide")
	check("... the Alt keyboard copy: protected, but always shown unless its own box is ticked (off by default)",
		A.__template == "SecureFrameTemplate" and rule(A) == nil and A.__shown)
	DB.altHeld = true
	SlashCmdList.WACKYBARS("status")
	check("... its box ticked (his ~ key, Nov 24): shown only while Alt is held", rule(A) == "[mod:alt] show; hide")
	local told = {}
	rawset(_G, "QuietHUD_HeldBar", function(holders, on) told[#told + 1] = { holders = holders, on = on } end)
	A.__scripts.OnShow(A)
	local MA = _G.WackyBarsMouseAlt
	local liftedPet = false
	for _, t in ipairs(told) do if t.on and t.holders[9] == _G.WackyBarsHoldMouseAlt9 then liftedPet = true end end
	check("... Alt held: QuietHUD brings up the Alt bar and the pet bar (his \"alt should show the pet menu to\")", #told == 2
		and liftedPet)
	A.__scripts.OnHide(A)
	check("... let go: both told they went", #told == 4 and told[3].on == false and told[4].on == false)
	rawset(_G, "QuietHUD_HeldBar", nil)
	DB.altHeld = nil
	SlashCmdList.WACKYBARS("status")
	check("... unticked again: always shown", rule(A) == nil and A.__shown)
	check("... the Alt mouse copy (the pet bar) is not held: always shown", rule(_G.WackyBarsMouseAlt) == nil
		and _G.WackyBarsMouseAlt.__template == nil)
	WackyBars_ToggleMove()
	check("Move bars: the rule is off and they show to be moved", rule(S) == nil and rule(MC) == nil and S.__shown and MC.__shown)
	WackyBars_ToggleMove()
	check("... done: the rule is back", rule(S) == "[mod:shift] show; hide" and rule(MC) == "[mod:ctrl] show; hide")
	DB.modsAlways = true
	SlashCmdList.WACKYBARS("status")
	check("box unticked: no rule, the copies stay on screen", rule(S) == nil and rule(MC) == nil and S.__shown and MC.__shown)
	DB.modsAlways = nil
	DB.off.Ctrl = true
	SlashCmdList.WACKYBARS("status")
	check("a copy switched off: no rule, hidden", rule(C) == nil and not C.__shown and rule(MC) == "[mod:ctrl] show; hide")
	DB.off.Shift, DB.off.MouseShift, DB.off.Ctrl, DB.off.MouseCtrl, DB.off.Alt = unpack(offWas, 1, 5)
	SlashCmdList.WACKYBARS("status")
	check("... put back as before: a rule exactly on each copy that is on", (rule(S) ~= nil) == not DB.off.Shift
		and (rule(MS) ~= nil) == not DB.off.MouseShift and (rule(C) ~= nil) == not DB.off.Ctrl
		and (rule(MC) ~= nil) == not DB.off.MouseCtrl)
end

do -- The Caps bars (Hold.lua; his ask, Nov 26): hold Caps and each plain key presses its twin, which casts on your focus
	local hold, unitFrame = _G.WackyBarsCapsHold, _G.WackyBarsCapsUnit
	local urefs = {}
	rawset(hold, "SetFrameRef", function(s, k, f) s.__attrs["frameref-" .. k] = f end)
	rawset(unitFrame, "SetFrameRef", function(_, k, f) urefs[k] = f end)
	local K, MK = _G.WackyBarsCaps, _G.WackyBarsMouseCaps
	local function focusRule() return drivers[unitFrame] and drivers[unitFrame].wbfocus end
	SlashCmdList.WACKYBARS("status")
	check("the Caps bars: nothing until their box is ticked (hidden, no key taken, no focus check, no spare slot)",
		not K.__shown and not MK.__shown and not _G.WackyBarsCapsQ.__shown and overrides.PAGEUP == nil and overrides.CAPSLOCK == nil
		and focusRule() == nil and DB.spare.CapsQ == nil and attr("WackyBarsCapsQ", "unit") == nil)
	local capsWas, capsShown = DB.keys.PlainCaps, _G.WackyBarsPlainCaps.__shown
	local copyOff = { DB.off.Shift, DB.off.Ctrl, DB.off.Alt }
	DB.off.Shift, DB.off.Ctrl, DB.off.Alt = nil, nil, nil
	DB.keys.PlainCaps = "PAGEUP" -- (his Caps button's key: xremap sends Page Up for Caps over games)
	DB.capsHold = true
	local eWas = binds.E
	binds.E = "MOVEFORWARD"
	M.fire("UPDATE_BINDINGS")
	SlashCmdList.WACKYBARS("status")
	local snippet = assert(loadstring("local self, button, down = ...\n" .. hold.__attrs._onclick))
	setfenv(snippet, { tostring = tostring })
	local handle = {
		GetAttribute = function(_, k) return hold.__attrs[k] end,
		SetAttribute = function(_, k, v) hold.__attrs[k] = v end,
		GetFrameRef = function(_, k) return hold.__attrs["frameref-" .. k] end,
		SetBindingClick = function(_, p, key, name, how) SetOverrideBindingClick(hold, p, key, name, how) end,
		ClearBindings = function() ClearOverrideBindings(hold) end,
	}
	local function press(down) snippet(handle, "LeftButton", down) end
	check("box ticked: the key on your Caps button presses the hold button, over that button's own key",
		overrides.PAGEUP and overrides.PAGEUP.click == "WackyBarsCapsHold" and overrides.PAGEUP.priority)
	check("... the Caps button itself is gone from the plain keyboard bar", not _G.WackyBarsPlainCaps.__shown)
	-- (Shift or Ctrl already down: the game looks for the chord's own binding first, and Ctrl + Page Up has one in the
	-- default keys, the combat log's; audit Nov 29, finding 4)
	local function holds(k) return overrides[k] and overrides[k].click == "WackyBarsCapsHold" and overrides[k].priority or false end
	check("... with Shift or Ctrl already down too (Shift, Ctrl, Ctrl + Shift + the key), never with Alt",
		holds("SHIFT-PAGEUP") and holds("CTRL-PAGEUP") and holds("CTRL-SHIFT-PAGEUP") and overrides["ALT-PAGEUP"] == nil)
	check("... both bars are protected and hidden until the key is down", K.__template == "SecureFrameTemplate"
		and MK.__template == "SecureFrameTemplate" and not K.__shown and not MK.__shown)
	check("... a twin shows what its plain key fires: Q Action Bar 1 button 1 with its pages, 1 slot 67",
		attr("WackyBarsCapsQ", "action") == 1 and attr("WackyBarsCapsQ", "labaction-2") == 13
		and attr("WackyBarsCaps1", "action") == 67 and attr("WackyBarsCapsQ", "action") == attr("WackyBarsPlainQ", "action"))
	check("... side 1's twin shows side 1's slot, labelled like the key", attr("WackyBarsMouseCapsSide1", "action")
		== attr("WackyBarsMousePlainSide1", "action") and attr("WackyBarsMouseCapsSide1", "action") ~= nil
		and _G.WackyBarsCapsQ.HotKey.__text == "Q" and _G.WackyBarsMouseCapsSide1.HotKey.__text == "1")
	check("... the twins take no spare slots and no keys of their own", DB.spare.CapsQ == nil and DB.spare.MouseCapsSide1 == nil
		and overrides.Q == nil)
	-- (the holder with the same number as the plain bar's: QuietHUD fades it with that game bar's row)
	local function row(b) return (b.__parent.__name or ""):match("(%d+)$") end
	check("... they fade with their plain bar's row in QuietHUD", row(_G.WackyBarsCapsQ) == row(_G.WackyBarsPlainQ)
		and _G.WackyBarsCapsQ.__parent.__name == "WackyBarsHoldCaps" .. row(_G.WackyBarsPlainQ)
		and row(_G.WackyBarsMouseCapsSide1) == row(_G.WackyBarsMousePlainSide1))
	check("... a key that moves you keeps moving you: its arrow, no button", _G.WackyBarsPlainE.wb.move ~= nil
		and _G.WackyBarsCapsE.wb.move == _G.WackyBarsPlainE.wb.move and not _G.WackyBarsCapsE.__shown
		and _G.WackyBarsCapsE.wb.arrowTex.__shown)
	local told = {}
	rawset(_G, "QuietHUD_HeldBar", function(holders, on) told[#told + 1] = on end)
	press(true)
	check("Caps down: both bars show, QuietHUD told", K.__shown and MK.__shown and #told == 2 and told[1] == true)
	check("... Q presses its twin the library's way, over anything else on Q", overrides.Q and overrides.Q.click == "WackyBarsCapsQ"
		and overrides.Q.how == "Keybind" and overrides.Q.priority)
	check("... side 1 (F1) and the wheel click press theirs", overrides.F1 and overrides.F1.click == "WackyBarsMouseCapsSide1"
		and overrides.BUTTON3 and overrides.BUTTON3.click == "WackyBarsMouseCapsWheel")
	check("... the movement keys and Alt + Q are left as they are", overrides.E == nil and overrides["ALT-Q"] == nil)
	check("... Shift + Q and Ctrl + Q press the Shift and Ctrl bars' own buttons, on your target while there is no focus",
		overrides["SHIFT-Q"] and overrides["SHIFT-Q"].click == "WackyBarsShiftQ" and overrides["SHIFT-Q"].how == "Keybind"
		and overrides["SHIFT-Q"].priority and overrides["CTRL-Q"] and overrides["CTRL-Q"].click == "WackyBarsCtrlQ"
		and attr("WackyBarsShiftQ", "unit") == nil)
	press(true)
	check("... the key repeating changes nothing", overrides.Q and K.__shown)
	press(false)
	check("... let go: Shift + Q is its own key again", overrides["SHIFT-Q"] == nil)
	unitFrame.__attrs["state-wbfocus"] = "focus"
	press(true)
	check("with a focus: Caps down makes the Shift and Ctrl buttons cast on it", attr("WackyBarsShiftQ", "unit") == "focus"
		and attr("WackyBarsCtrlQ", "unit") == "focus" and attr("WackyBarsAltQ", "unit") == nil)
	press(false)
	check("... Caps up: they cast like any button again", attr("WackyBarsShiftQ", "unit") == nil and attr("WackyBarsCtrlQ", "unit") == nil)
	unitFrame.__attrs["state-wbfocus"] = nil
	check("Caps up: every key is the plain one again, the bars go, the hold key stays", overrides.Q == nil and overrides.F1 == nil
		and not K.__shown and not MK.__shown and overrides.PAGEUP and overrides.PAGEUP.click == "WackyBarsCapsHold"
		and told[#told] == false)
	rawset(_G, "QuietHUD_HeldBar", nil)
	-- who the twins cast on: the game's own state check, one for all of them
	check("no focus: the twins cast like any button (no unit written), one focus check runs",
		attr("WackyBarsCapsQ", "unit") == nil and focusRule() == "[@focus,exists] focus; none")
	local onFocus = assert(loadstring("local self, stateid, newstate = ...\n" .. unitFrame.__attrs["_onstate-wbfocus"]))
	local uh = { GetAttribute = function(_, k) return unitFrame.__attrs[k] end, GetFrameRef = function(_, k) return urefs[k] end }
	onFocus(uh, "wbfocus", "focus")
	check("... the Shift and Ctrl buttons don't follow while the key is up", attr("WackyBarsShiftQ", "unit") == nil)
	press(true)
	onFocus(uh, "wbfocus", "none")
	onFocus(uh, "wbfocus", "focus")
	check("... a focus that comes while the key is down: they follow", attr("WackyBarsShiftQ", "unit") == "focus")
	press(false)
	check("a focus appears: every twin casts on it, keyboard and mouse; the plain buttons don't",
		attr("WackyBarsCapsQ", "unit") == "focus" and attr("WackyBarsMouseCapsSide1", "unit") == "focus"
		and attr("WackyBarsMouseCapsWheel", "unit") == "focus" and attr("WackyBarsPlainQ", "unit") == nil)
	onFocus(uh, "wbfocus", "none")
	check("... it goes: back to your target", attr("WackyBarsCapsQ", "unit") == nil and attr("WackyBarsMouseCapsSide1", "unit") == nil)
	rawset(_G, "UnitExists", function(u) return u == "focus" end)
	SlashCmdList.WACKYBARS("status")
	check("a focus already there when the bars are set up: on it at once", attr("WackyBarsCapsQ", "unit") == "focus")
	rawset(_G, "UnitExists", nil)
	SlashCmdList.WACKYBARS("status")
	DB.hidden.CapsQ = true
	SlashCmdList.WACKYBARS("status")
	press(true)
	check("a twin you hid: its key keeps its plain job while held", overrides.Q == nil and overrides.F1 ~= nil)
	press(false)
	DB.hidden.CapsQ = nil
	SlashCmdList.WACKYBARS("status")
	WackyBars_ToggleMove()
	check("Move bars: the Caps bars show to be moved", K.__shown and MK.__shown)
	press(true)
	press(false)
	check("... and the key does not hide them there", K.__shown and MK.__shown)
	WackyBars_ToggleMove()
	check("... done: hidden again", not K.__shown and not MK.__shown)
	-- Edit keys on a Caps bar button (audit Nov 29, finding 1): a twin takes no key. Before, the key was saved as the twin's own
	-- and the next apply threw (a twin has no key to clear), then at every login; its own plain key left the plain button.
	WackyBars_ToggleEdit()
	rawset(_G.WackyBarsCapsQ, "IsMouseOver", function() return true end)
	edit.__scripts.OnUpdate(edit)
	local errs, yWas, yOver = #M.errors, DB.keys.PlainY, overrides.Y and overrides.Y.click
	local okKey = pcall(edit.__scripts.OnKeyDown, edit, "K")
	local okWheel = pcall(edit.__scripts.OnMouseWheel, edit, 1)
	rawset(_G.WackyBarsCapsQ, "IsMouseOver", function() return false end)
	rawset(_G.WackyBarsCapsY, "IsMouseOver", function() return true end)
	edit.__scripts.OnUpdate(edit)
	local okY = pcall(edit.__scripts.OnKeyDown, edit, "Y")
	check("Edit keys: a key or the wheel on a Caps bar button is refused (it follows its plain key), nothing breaks",
		okKey and okWheel and okY and #M.errors == errs and DB.keys.CapsQ == nil and DB.keys.CapsY == nil
		and overrides.K == nil and overrides.MOUSEWHEELUP == nil)
	check("... its plain key stays on the plain button", DB.keys.PlainY == yWas and (overrides.Y and overrides.Y.click) == yOver)
	rawset(_G.WackyBarsCapsY, "IsMouseOver", function() return false end)
	edit.__scripts.OnUpdate(edit)
	pcall(edit.__scripts.OnKeyDown, edit, "ESCAPE")
	DB.keys.CapsQ = "K" -- (a saved file from before the fix, with a key on a twin)
	M.fire("ADDON_LOADED", "WackyBars")
	local okLoad = pcall(SlashCmdList.WACKYBARS, "status")
	check("... one saved before the fix is dropped at load: no error, no key on the twin", okLoad and #M.errors == errs
		and DB.keys.CapsQ == nil and overrides.K == nil)
	SlashCmdList.WACKYBARS("capskey button4")
	check("/wbars capskey BUTTON4: that key is held instead, Caps is a button again", overrides.BUTTON4
		and overrides.BUTTON4.click == "WackyBarsCapsHold" and not (overrides.PAGEUP and overrides.PAGEUP.click == "WackyBarsCapsHold")
		and _G.WackyBarsPlainCaps.__shown)
	check("... its Shift and Ctrl chords too, Page Up's gone", holds("CTRL-BUTTON4") and holds("SHIFT-BUTTON4")
		and holds("CTRL-SHIFT-BUTTON4") and not holds("CTRL-PAGEUP"))
	-- (/wbars status: a Caps bar button is not a key of its own, so the counts are the ones with the box unticked; audit
	-- Nov 29, finding 10. Here the Caps button stays on its bar either way: the key held is BUTTON4.)
	local function statusLine()
		SlashCmdList.WACKYBARS("status")
		for i = #M.printed, 1, -1 do
			if M.printed[i]:find("keys show the slot they fire today", 1, true) then return M.printed[i] end
		end
	end
	local onLine = statusLine()
	DB.capsHold = nil
	local offLine = statusLine()
	DB.capsHold = true
	SlashCmdList.WACKYBARS("status")
	check("/wbars status leaves the Caps bars' buttons out of its counts (the same as with the box unticked)",
		onLine ~= nil and onLine == offLine)
	SlashCmdList.WACKYBARS("capskey shift-f13")
	check("... a key named with its modifier gets no chords of its own", holds("SHIFT-F13") and not holds("CTRL-SHIFT-F13")
		and overrides["SHIFT-SHIFT-F13"] == nil and overrides["CTRL-SHIFT-SHIFT-F13"] == nil)
	SlashCmdList.WACKYBARS("capskey")
	check("/wbars capskey: back to the key on the Caps button", DB.capsKey == nil and overrides.BUTTON4 == nil
		and overrides.PAGEUP and overrides.PAGEUP.click == "WackyBarsCapsHold")
	DB.keys.PlainCaps = nil
	SlashCmdList.WACKYBARS("status")
	check("no key on the Caps button: the Caps key itself", overrides.CAPSLOCK and overrides.CAPSLOCK.click == "WackyBarsCapsHold"
		and holds("CTRL-CAPSLOCK"))
	-- (the Caps button's own key, \ by default, is not the key held then: the button stays, with its key; audit Nov 29,
	-- finding 8)
	local bsWas = binds["\\"]
	binds["\\"] = nil
	M.fire("UPDATE_BINDINGS")
	check("... and the Caps button stays on the plain bar, \\ still pressing it (only the key held leaves)",
		_G.WackyBarsPlainCaps.__shown and overrides["\\"] and overrides["\\"].click == "WackyBarsPlainCaps")
	binds["\\"] = bsWas
	M.fire("UPDATE_BINDINGS")
	DB.capsHold = nil
	DB.keys.PlainCaps = capsWas
	DB.off.Shift, DB.off.Ctrl, DB.off.Alt = unpack(copyOff, 1, 3)
	binds.E = eWas
	M.fire("UPDATE_BINDINGS")
	SlashCmdList.WACKYBARS("status")
	check("box unticked: no key taken, no focus check, the bars and twins gone, nothing written on them, Caps a button again",
		overrides.CAPSLOCK == nil and not (overrides.PAGEUP and overrides.PAGEUP.click == "WackyBarsCapsHold") and focusRule() == nil
		and not holds("CTRL-CAPSLOCK") and not holds("SHIFT-CAPSLOCK") and not holds("CTRL-SHIFT-CAPSLOCK")
		and not K.__shown and not _G.WackyBarsCapsQ.__shown and attr("WackyBarsCapsQ", "unit") == nil
		and hold.__attrs.count == 0 and _G.WackyBarsPlainCaps.__shown == capsShown)
end

do -- Focus keys (Hold.lua; his ask, Nov 26): two keys set and clear the focus through hidden buttons, no bar button
	local S, C = _G.WackyBarsFocusSet, _G.WackyBarsFocusClear
	check("focus keys: two hidden buttons that run the game's /focus and /clearfocus", S and C and S.__attrs.type == "macro"
		and S.__attrs.macrotext == "/focus [@mouseover,exists,nodead][]" and C.__attrs.macrotext == "/clearfocus")
	SlashCmdList.WACKYBARS("status")
	check("... box unticked: no key taken", overrides["["] == nil and overrides["]"] == nil)
	DB.focusKeys = true
	SlashCmdList.WACKYBARS("status")
	check("... ticked: [ sets, ] clears, both only override bindings", overrides["["] and overrides["["].click == "WackyBarsFocusSet"
		and overrides["]"] and overrides["]"].click == "WackyBarsFocusClear")
	binds["["], binds["]"] = "FOCUSTARGET", "TOGGLESOUND"
	SlashCmdList.WACKYBARS("status")
	check("... a key that is your Focus Target key is taken (same job, your mouse first); one doing something else is left",
		overrides["["] and overrides["["].click == "WackyBarsFocusSet" and overrides["]"] == nil)
	binds["["], binds["]"] = nil, nil
	SlashCmdList.WACKYBARS("status")
	-- (a later change in Key Bindings: followed without a /wbars change or a reload; audit Nov 29, finding 6)
	local function listeners()
		local n = 0
		for _, f in ipairs(M.frames) do if f.__events.UPDATE_BINDINGS then n = n + 1 end end
		return n
	end
	binds["["] = "TOGGLESOUND"
	M.fire("UPDATE_BINDINGS")
	check("... [ bound in Key Bindings later: left to that at once", overrides["["] == nil and overrides["]"] ~= nil)
	binds["["] = nil
	M.fire("UPDATE_BINDINGS")
	check("... freed again: it sets your focus again", overrides["["] and overrides["["].click == "WackyBarsFocusSet")
	combat = true
	binds["]"] = "TOGGLESOUND"
	M.fire("UPDATE_BINDINGS")
	check("... a change in a fight waits (no override set or cleared there)", overrides["]"] ~= nil)
	combat = false
	M.fire("PLAYER_REGEN_ENABLED")
	check("... and is followed when the fight ends", overrides["]"] == nil and overrides["["] ~= nil)
	binds["]"] = nil
	M.fire("UPDATE_BINDINGS")
	local withBox = listeners()
	DB.focusKeys = nil
	SlashCmdList.WACKYBARS("status")
	check("... box unticked: Key Bindings changes are not listened to for it", listeners() == withBox - 1)
	DB.focusKeys = true
	SlashCmdList.WACKYBARS("status")
	SlashCmdList.WACKYBARS("focuskeys button4 button5")
	check("/wbars focuskeys BUTTON4 BUTTON5: those two instead", overrides.BUTTON4 and overrides.BUTTON4.click == "WackyBarsFocusSet"
		and overrides.BUTTON5 and overrides.BUTTON5.click == "WackyBarsFocusClear" and overrides["["] == nil)
	SlashCmdList.WACKYBARS("focuskeys")
	check("/wbars focuskeys: back to [ and ]", overrides["["] and overrides["]"] and overrides.BUTTON4 == nil)
	-- (the box and the two keys each have a field of their own; audit Nov 29, finding 7)
	local focusRow
	for _, r in ipairs(wbNs.wb.optionRows) do if r.label:find("^Focus keys") then focusRow = r end end
	SlashCmdList.WACKYBARS("focuskeys button4 button5")
	focusRow.set(false)
	SlashCmdList.WACKYBARS("status")
	focusRow.set(true)
	SlashCmdList.WACKYBARS("status")
	check("named keys survive the box unticked and ticked again", overrides.BUTTON4 and overrides.BUTTON4.click == "WackyBarsFocusSet"
		and overrides.BUTTON5 and overrides["["] == nil)
	focusRow.set(false)
	SlashCmdList.WACKYBARS("status")
	SlashCmdList.WACKYBARS("focuskeys button6 button7")
	check("/wbars focuskeys with the box unticked: names the keys, ticks nothing, says so", not focusRow.get()
		and overrides.BUTTON6 == nil and overrides["["] == nil
		and (M.printed[#M.printed] or ""):find("not ticked", 1, true) ~= nil)
	focusRow.set(true)
	SlashCmdList.WACKYBARS("status")
	check("... ticked later: those keys", overrides.BUTTON6 and overrides.BUTTON6.click == "WackyBarsFocusSet"
		and overrides.BUTTON7 and overrides.BUTTON7.click == "WackyBarsFocusClear")
	DB.focusKeys, DB.focusKeyNames = { "BUTTON8", "BUTTON9" }, nil -- (saved before Dec 1: the keys in the box's own field)
	SlashCmdList.WACKYBARS("status")
	check("a setting saved the old way keeps its box ticked and its keys", overrides.BUTTON8 and overrides.BUTTON9
		and focusRow.get() and overrides.BUTTON6 == nil)
	focusRow.set(false)
	focusRow.set(true)
	SlashCmdList.WACKYBARS("status")
	check("... and now they survive the box unticked too", overrides.BUTTON8 and overrides.BUTTON9)
	SlashCmdList.WACKYBARS("focuskeys")
	DB.focusKeys = nil
	SlashCmdList.WACKYBARS("status")
	check("... unticked again: both keys free", overrides["["] == nil and overrides["]"] == nil)
end

-- Job pictures (Jobs.lua, his "like H is my interact", Nov 24): a key bound to Interact shows the interact picture and its key,
-- the job's name on hover; a spell dragged onto that button shows instead; the key itself is never bound by WackyBars.
do
	local H = _G.WackyBarsPlainH
	local jobs = wbNs.wb.jobs
	local function pic(b) return jobs.pic(b) end
	check("job pictures: nothing listened to while no key has a job", H and not pic(H))
	local hWas = binds.H
	binds.H = "INTERACTTARGET"
	M.fire("UPDATE_BINDINGS")
	local p = pic(H)
	check("H bound to Interact: the interact picture on H, with its key", H.__shown and p and p.__shown
		and p.wbIcon == "Interface\\AddOns\\WackyBars\\icons\\interact" and H.HotKey.__text == "H" and H:GetHotkey() == "H")
	check("... and no override on H (Interact stays your binding)", overrides.H == nil)
	local tip
	rawset(_G, "GameTooltip_SetDefaultAnchor", function() end)
	rawset(GameTooltip, "SetText", function(_, t) tip = t end)
	H.__scripts.OnEnter(H)
	check("... hover: the job's name", tip == "Interact With Target")
	check("... a job with a picture takes no spare slot (they run out with every bar on)", H.wb.kind == "job"
		and H.wb.slot == nil and attr("WackyBarsPlainH", "labtype-0") ~= "action")
	binds.H = hWas
	M.fire("UPDATE_BINDINGS")
	check("H back to what it was: no picture", not p.__shown)
	-- Downtime on 2 (his "i have downtime on 2 but it shows nothing bound on my bars")
	local two = _G.WackyBarsPlain2
	local twoWas = binds["2"]
	binds["2"] = "CLICK DowntimeKey:LeftButton"
	M.fire("UPDATE_BINDINGS")
	local tp = pic(two)
	check("2 bound to Downtime's menu: the campfire on 2, with its key", tp and tp.__shown
		and tp.wbIcon:match("downtime$") and two.HotKey.__text == "2")
	tip = nil
	two.__scripts.OnEnter(two)
	check("... hover: Downtime menu", tip == "Downtime menu")
	binds["2"] = twoWas
	M.fire("UPDATE_BINDINGS")
	-- Alt + E autorun while E moves you: E's arrow stays (his "nah it still looks weird" to the boot there)
	local AE = _G.WackyBarsAltE
	local eWas, aeWas = binds.E, binds["ALT-E"]
	binds.E, binds["ALT-E"] = "MOVEFORWARD", "TOGGLEAUTORUN"
	M.fire("UPDATE_BINDINGS")
	local tg = wbNs.wb.jobs.tag(AE)
	check("Alt + E autorun (E moves you): E's arrow with AUTO under it (the pictures there were dropped: \"it gets in the way\")",
		AE.wb.arrowTex.__shown and not AE.__shown and tg and tg.__shown and tg.__text == "AUTO")
	local AF = _G.WackyBarsAltF
	local fWas, afWas = binds.F, binds["ALT-F"]
	binds.F, binds["ALT-F"] = "STRAFERIGHT", "FOLLOWTARGET"
	M.fire("UPDATE_BINDINGS")
	local tf = wbNs.wb.jobs.tag(AF)
	check("... Alt + F follow (F strafes right): F's arrow with FOLLOW under it", AF.wb.arrowTex.__shown and not AF.__shown
		and tf and tf.__shown and tf.__text == "FOLLOW")
	binds.F, binds["ALT-F"] = fWas, afWas
	M.fire("UPDATE_BINDINGS")
	-- Movement keys as icons (the box): E an arrow picture, no faint arrows
	DB.moveIcons = true
	SlashCmdList.WACKYBARS("status")
	local PE = _G.WackyBarsPlainE
	check("Movement keys as icons: E shows the up arrow picture, the faint arrow is gone", PE.__shown and pic(PE)
		and pic(PE).__shown and pic(PE).wbIcon:match("move%-up$") and not PE.wb.arrowTex.__shown and PE.HotKey.__text == "E")
	check("... E's key itself is left alone (no override)", overrides.E == nil and overrides["ALT-E"] == nil)
	DB.moveIcons = nil
	SlashCmdList.WACKYBARS("status")
	check("... box unticked: the faint arrows again", PE.wb.arrowTex.__shown and not PE.__shown)
	binds.E, binds["ALT-E"] = eWas, aeWas
	M.fire("UPDATE_BINDINGS")
	check("the Alt bar has B, N and a 4-wide Space (Alt + B, Alt + N, Alt + Space)", _G.WackyBarsAltB.wb.def == "ALT-B"
		and _G.WackyBarsAltN.wb.def == "ALT-N" and _G.WackyBarsAltSpace.wb.def == "ALT-SPACE"
		and _G.WackyBarsAltSpace.wb.spot.wide == 4 and _G.WackyBarsShiftB == nil and _G.WackyBarsPlainSpace == nil)
end

-- The /wbars window (his "we might have to make wbars menu better now", Nov 26; Dec 8, his "its a bit confusing and random":
-- four tabs that each answer one question). Bars: which bars show and when (Keyboard, Mouse and Only while held columns, a
-- row per bar, the Focus bars, Snap, Profiles). Keys: which buttons the bars have and what the keys do (Caps Lock button,
-- edges, wheel click, stagger, the movement keys, Focus keys, the pet bar). Look. Alerts: the four flashes, a grey line each
-- saying when it lights up. Every box keeps its saved setting; the old tab words still work.
do
	local opts = _G.WackyBarsOptions
	if opts.__shown then SlashCmdList.WACKYBARS("") end
	local pageOf, headPage, pageList = {}, {}, {}
	for _, o in ipairs(M.frames) do
		local p = o.__parent
		if p and p ~= opts and M.inOptions(o) then
			if not pageOf[p] then pageOf[p] = true; pageList[#pageList + 1] = p end
			if o.__kind == "CreateFontString" and o.__text and o.__text ~= "" then headPage[o.__text] = p end
		end
	end
	check("the options have four pages", #pageList == 4)
	local tabs = {}
	for _, o in ipairs(M.frames) do
		if o.__parent == opts and o.__template == "PanelTopTabButtonTemplate" then tabs[#tabs + 1] = o end
	end
	check("... and four tabs along the top, as QuietHUD's window: Bars, Keys, Look, Alerts", #tabs == 4
		and tabs[1].__text == "Bars" and tabs[2].__text == "Keys" and tabs[3].__text == "Look"
		and tabs[4].__text == "Alerts" and opts.numTabs == 4 and tabs[1].__points[1][2] == 51)
	local bars, keys, look, alerts = headPage["Keyboard"], headPage["Movement keys"], headPage["Look"], headPage["Panic flash"]
	local function shownOnly(p)
		for _, q in ipairs(pageList) do if q.__shown ~= (q == p) then return false end end
		return p ~= nil
	end
	local function y(text)
		for _, o in ipairs(M.frames) do
			if M.inOptions(o) and o.__text == text then
				local pt = o.__points[1]
				return pt[1] == "LEFT" and pt[2].__points[1][3] or pt[3] -- (a box's label: the box's place)
			end
		end
	end
	-- a box by its label on a page, or by its place
	local function boxOn(page, label)
		for _, o in ipairs(M.frames) do
			if o.__parent == page and o.__kind == "CreateFontString" and o.__text == label and o.__points[1][1] == "LEFT" then
				return o.__points[1][2]
			end
		end
	end
	local function boxAt(page, x, yy)
		for _, o in ipairs(M.frames) do
			local pt = o.__points[1]
			if o.__parent == page and o.__template == "UICheckButtonTemplate" and pt and pt[2] == x and pt[3] == yy then return o end
		end
	end
	SlashCmdList.WACKYBARS("")
	check("/wbars opens on Bars the first time", opts.__shown and shownOnly(bars) and opts.selectedTab == 1)
	check("Bars: Keyboard, Mouse and Only while held over a row per bar, Hypershift a row, then the Focus bars, Snap, Profiles",
		bars ~= nil and headPage["Mouse"] == bars and headPage["Only while held"] == bars and headPage["Hypershift"] == bars
		and headPage["Focus bars: hold Caps and your keys cast on your focus"] == bars
		and headPage["Another key to hold: /wbars capskey KEY"] == bars
		and headPage["Snap when moving bars (like Edit Mode)"] == bars and headPage["Profiles"] == bars
		and _G.WackyBarsProfilePick.__parent == bars
		and y("Hypershift") < y("Alt") and y("Focus bars: hold Caps and your keys cast on your focus") < y("Hypershift")
		and y("Snap when moving bars (like Edit Mode)") < y("Focus bars: hold Caps and your keys cast on your focus")
		and y("Profiles") < y("Snap when moving bars (like Edit Mode)"))
	check("... no Caps Lock button column, no pointer to another tab, no Held tab's heading", headPage["Caps Lock button"] == nil
		and headPage["Caps bars: on the Held keys and focus tab."] == nil and headPage["Bars that show only while you hold a key"] == nil)
	-- the Only while held column: Plain has none, Shift and Ctrl share one setting, Alt is the keyboard bar's, Hypershift's
	local hs, hc, ha, hh = boxAt(bars, 332, -110), boxAt(bars, 332, -136), boxAt(bars, 332, -162), boxAt(bars, 332, -188)
	check("... Only while held: a box on the Shift, Ctrl, Alt and Hypershift rows, none on Plain", hs and hc and ha and hh
		and boxAt(bars, 332, -84) == nil and headPage["with Ctrl"] == bars and headPage["with Shift"] == bars
		and headPage["keyboard bar"] == bars)
	local was = DB.modsAlways
	hs.__scripts.OnClick(hs)
	check("... Shift's box sets the Shift and Ctrl bars together, and Ctrl's box shows it", (DB.modsAlways or false) ~= (was or false)
		and hc.__checked == hs.__checked)
	hc.__scripts.OnClick(hc)
	check("... Ctrl's box sets them back", (DB.modsAlways or false) == (was or false) and hc.__checked == hs.__checked)
	local altWas, hyperWas = DB.altHeld, DB.hyperAlways
	ha.__scripts.OnClick(ha)
	hh.__scripts.OnClick(hh)
	check("... Alt's box is the Alt keyboard bar's, Hypershift's the Hypershift bar's", (DB.altHeld or false) ~= (altWas or false)
		and (DB.hyperAlways or false) ~= (hyperWas or false))
	ha.__scripts.OnClick(ha)
	hh.__scripts.OnClick(hh)
	local tipText
	rawset(GameTooltip, "SetText", function(_, t) tipText = t end)
	if hh.__scripts.OnEnter then hh.__scripts.OnEnter(hh) end
	check("... hovering one says what it does", tipText == "Hypershift bar only while you hold Hypershift (Naga blue profile)")
	if hh.__scripts.OnLeave then hh.__scripts.OnLeave(hh) end
	check("Keys: Caps Lock button on each keyboard bar, edges, wheel click, stagger, the movement keys together, Focus keys,"
		.. " the pet bar", keys ~= nil and keys ~= bars and headPage["Caps Lock button on"] == keys
		and headPage["Edge buttons (E1, E2)"] == keys and headPage["Wheel click button"] == keys
		and headPage["Staggered keyboard rows"] == keys and headPage["Which keys"] == keys and headPage["Arrows"] == keys
		and headPage["Movement keys as icons (else faint arrows)"] == keys
		and headPage["Focus keys: [ sets your focus, ] clears it (no bar button needed)"] == keys
		and headPage["Other keys: /wbars focuskeys SET CLEAR"] == keys and headPage["Pet bar"] == keys
		and y("Movement keys as icons (else faint arrows)") < y("Arrows")
		and y("Focus keys: [ sets your focus, ] clears it (no bar button needed)") < y("Movement keys as icons (else faint arrows)")
		and y("Pet bar") < y("Focus keys: [ sets your focus, ] clears it (no bar button needed)"))
	local capsShift = boxOn(keys, "Shift")
	capsShift.__scripts.OnClick(capsShift)
	check("... the Caps Lock button's Shift box takes it off the Shift keyboard bar only", DB.noCaps and DB.noCaps.Shift
		and not DB.noCaps.Plain)
	capsShift.__scripts.OnClick(capsShift)
	check("... and back", DB.noCaps == nil)
	check("Look: the look, bar art, the modifier in labels, where fading lives", look ~= nil and look ~= keys
		and headPage["Bar art (the faint wing in empty buttons)"] == look
		and headPage["Show the modifier in labels (sQ, cQ, aQ, h1)"] == look
		and headPage["How bars fade and show: QuietHUD (if installed), Action bars page."] == look)
	check("Alerts: Panic flash, Proc light, Ready shine, Interrupt nudge, a grey line under each saying when it lights up",
		alerts ~= nil and headPage["Proc light"] == alerts and headPage["Ready shine"] == alerts
		and headPage["Interrupt nudge"] == alerts and headPage["Under 30% health: your escape spells pulse."] == alerts
		and headPage["Revelation up (warlock): the spells to spend it on pulse."] == alerts
		and headPage["A big cooldown comes back: its button shines once."] == alerts
		and headPage["Your enemy target casts: the spells that can stop it pulse."] == alerts
		and y("Proc light") < y("Panic flash") and y("Interrupt nudge") < y("Ready shine"))
	check("one heading per group (Focus once, Movement keys once)", (function()
		local n = { Focus = 0, ["Movement keys"] = 0 }
		for _, o in ipairs(M.frames) do if M.inOptions(o) and n[o.__text] then n[o.__text] = n[o.__text] + 1 end end
		return n.Focus == 1 and n["Movement keys"] == 1
	end)())
	check("no two things on a page at the same place", (function()
		local seen = {}
		for _, o in ipairs(M.frames) do
			local pt = o.__points[1]
			if pageOf[o.__parent] and pt and pt[1] == "TOPLEFT" and type(pt[2]) == "number" then
				local k = tostring(o.__parent) .. ":" .. pt[2] .. ":" .. pt[3]
				if seen[k] then return false end
				seen[k] = true
			end
		end
		return true
	end)())
	check("the window fits the game's screen (768 high at the default UI scale): under 420 high", opts.__h < 420 and opts.__h > 300)
	tabs[3].__scripts.OnClick(tabs[3])
	check("a click on the Look tab shows that page only", shownOnly(look) and opts.selectedTab == 3)
	SlashCmdList.WACKYBARS("")
	SlashCmdList.WACKYBARS("")
	check("closed and opened again: still on Look", opts.__shown and shownOnly(look))
	SlashCmdList.WACKYBARS("keys")
	check("/wbars keys goes to Keys while the window is open", opts.__shown and shownOnly(keys) and opts.selectedTab == 2)
	SlashCmdList.WACKYBARS("")
	SlashCmdList.WACKYBARS("alerts")
	check("/wbars alerts opens the window on Alerts", opts.__shown and shownOnly(alerts))
	SlashCmdList.WACKYBARS("look")
	check("/wbars look: Look", opts.__shown and shownOnly(look))
	SlashCmdList.WACKYBARS("bars")
	check("/wbars bars: back on Bars", opts.__shown and shownOnly(bars))
	SlashCmdList.WACKYBARS("extras")
	local oldExtras = shownOnly(alerts)
	SlashCmdList.WACKYBARS("looks")
	local oldLooks = shownOnly(look)
	SlashCmdList.WACKYBARS("held")
	check("the old words still go to where their things are now (extras: Alerts, looks: Look, held: Bars)", oldExtras
		and oldLooks and shownOnly(bars))
	check("... the Profiles row's own box stays hidden through the tab switches", _G.WackyBarsProfilePick.__points[1][2].__shown == false)
	-- under every tab: the three buttons and the size note sit on the window itself
	local foot = {}
	for _, o in ipairs(M.frames) do
		if o.__parent == opts and o.__template == "UIPanelButtonTemplate" then foot[o.__text or ""] = o.__points[1] and o.__points[1][1] end
	end
	check("Move bars, Edit keys and Reset places under every tab, in the window's button bar", foot["Move bars"] == "BOTTOMLEFT"
		and foot["Edit keys"] == "BOTTOM" and foot["Reset places"] == "BOTTOMRIGHT")
	-- the old words still work
	local was = DB.stagger
	SlashCmdList.WACKYBARS("stagger")
	check("the old words still work (/wbars stagger)", (DB.stagger or false) ~= (was or false))
	SlashCmdList.WACKYBARS("stagger")
	SlashCmdList.WACKYBARS("nonsense")
	check("an unknown word lists the words, the tab words too", (M.printed[#M.printed] or ""):find("bars, keys, look or alerts", 1, true)
		and (M.printed[#M.printed] or ""):find("capskey", 1, true))
	SlashCmdList.WACKYBARS("")
end

do -- a macro named SelfDevour shows our picture
	local jobs = wbNs.wb.jobs
	local b, at
	for _, o in ipairs(wbNs.wb.buttons) do
		local kind, slot = o:GetAction()
		if kind == "action" and type(slot) == "number" then b, at = o, slot break end
	end
	local name = "SelfDevour"
	C_ActionBar.GetActionText = function(slot) if slot == at then return name end end
	jobs.macroWatch.__scripts.OnEvent(jobs.macroWatch, "UPDATE_MACROS")
	local p = b and jobs.macroPic(b)
	check("a macro named SelfDevour: our picture on its button", p and p.__shown and p.wbIcon:find("selfdevour", 1, true))
	-- (the Dec 8 audit, 7 to 9) the library's own word that a button's content changed (a slot, a page, a vehicle bar): that
	-- button only, no events of its own for it
	local calls = 0
	C_ActionBar.GetActionText = function(slot) calls = calls + 1 if slot == at then return name end end
	LibStub("LibActionButton-1.0").callbacks.OnButtonUpdate("OnButtonUpdate", b)
	check("... the library updates that button (paged, a vehicle bar): its picture follows, only that button read",
		p and p.__shown and calls == 1)
	check("... no slot or page events listened to (the library's update covers them)",
		not jobs.macroWatch.__events.ACTIONBAR_SLOT_CHANGED and not jobs.macroWatch.__events.ACTIONBAR_PAGE_CHANGED
		and jobs.macroWatch.__events.UPDATE_MACROS)
	rawset(p, "SetVertexColor", function(t, r, g, bb) t.__vc = { r, g, bb } end)
	rawset(p, "SetDesaturated", function(t, v) t.__desat = v end)
	b.icon:SetVertexColor(0.4, 0.4, 0.4)
	b.icon:SetDesaturated(true)
	check("... the library greys the icon (can't cast, out of range): the picture takes the same tint", p.__vc
		and p.__vc[1] == 0.4 and p.__desat == true)
	b.icon:SetVertexColor(1, 1, 1)
	b.icon:SetDesaturated(false)
	name = "Shoot"
	jobs.macroWatch.__scripts.OnEvent(jobs.macroWatch, "UPDATE_MACROS")
	check("... gone when the slot holds another macro", p and not p.__shown)

	-- the mount picture (Dec 9): only with its box ticked, any capitals, cut to the button's shape
	name = "mount"
	jobs.macroWatch.__scripts.OnEvent(jobs.macroWatch, "UPDATE_MACROS")
	check("a macro named mount, box off (the default): no picture, nobody else's Mount macro changes",
		DB.mountPic == nil and not p.__shown)
	local row
	for _, r in ipairs(wbNs.wb.optionRows) do if r.label:find("macro named Mount", 1, true) then row = r end end
	check("... the box sits on the Look tab", row and row.tab == "look")
	row.set(true)
	rawset(p, "SetTexCoord", function(t, ...) t.__coord = { ... } end)
	rawset(b, "GetWidth", function() return 45 end)
	rawset(b, "GetHeight", function() return 45 end)
	jobs.macroWatch.__scripts.OnEvent(jobs.macroWatch, "UPDATE_MACROS")
	local c = p.__coord or {}
	check("... box ticked: the burning steed, on a square button the middle of the wide picture",
		p.__shown and p.wbIcon:find("mount", 1, true) and math.abs(c[1] - 0.375) < 0.001 and math.abs(c[2] - 0.625) < 0.001
		and c[3] == 0 and c[4] == 1)
	name = "Mount"
	rawset(b, "GetWidth", function() return 45 * 4 + 3 * 4 end) -- (a Space key: 4 wide with its gaps)
	jobs.macroWatch.__scripts.OnEvent(jobs.macroWatch, "UPDATE_MACROS")
	c = p.__coord or {}
	check("... \"Mount\" too, and on a Space key a band across the middle, nothing squashed",
		p.__shown and c[1] == 0 and c[2] == 1 and c[3] > 0 and c[3] < 0.05 and math.abs(c[3] + c[4] - 1) < 0.001)
	row.set(false)
	jobs.macroWatch.__scripts.OnEvent(jobs.macroWatch, "UPDATE_MACROS")
	check("... box off again: gone", not p.__shown)
	rawset(b, "GetWidth", nil)
	rawset(b, "GetHeight", nil)
	rawset(p, "SetTexCoord", nil)
	C_ActionBar.GetActionText = function() end
end

do -- Edit keys: a key another addon holds right now says so in the tooltip (ClaudeGuide's quest key on H, !Patchwork's fish key)
	local lines = {}
	local was = { SetText = rawget(GameTooltip, "SetText"), AddLine = rawget(GameTooltip, "AddLine") }
	rawset(GameTooltip, "SetText", function() lines = {} end)
	rawset(GameTooltip, "AddLine", function(_, t) lines[#lines + 1] = t end)
	local function hover(b)
		for _, o in ipairs(wbNs.wb.buttons) do rawset(o, "IsMouseOver", function() return o == b end) end
		edit.__scripts.OnUpdate(edit)
	end
	local function taken(b)
		hover(nil)
		hover(b)
		for _, l in ipairs(lines) do if l:find("another addon", 1, true) then return l end end
	end
	if not edit.__shown then _G.WackyBars_ToggleEdit() end
	local W -- (a plain button showing a game bar slot on its own key)
	for _, o in ipairs(wbNs.wb.buttons) do
		if not W and o.wb.bar.id == "Plain" and o.wb.kind == "mirror" and o.wb.def and DB.keys[o.wb.id] == nil
			and o.HotKey.__text == o.wb.def and #o.wb.def == 1 then W = o end
	end
	local key = W and W.wb.def
	local other = CreateFrame("Frame")
	check("Edit keys, " .. tostring(key) .. ": no other addon on it, no line", W and taken(W) == nil)
	SetOverrideBindingClick(other, true, key, "ClaudeGuideQuestKey")
	local l = taken(W)
	check("... another addon's override on it: the tooltip says so, and whose", l and l:find("ClaudeGuideQuestKey", 1, true))
	ClearOverrideBindings(other)
	check("... gone with it", taken(W) == nil)
	hover(W)
	edit.__scripts.OnKeyDown(edit, "J")
	check("a key Edit keys moved (WackyBars' own override) is not another addon's", overrides.J and overrides.J.cmd
		and W.HotKey.__text == "J" and taken(W) == nil)
	edit.__scripts.OnKeyDown(edit, key)
	local mine
	for _, v in pairs(overrides) do
		if v.click and v.how == "Keybind" and v.click:find("^WackyBars") and _G[v.click] and _G[v.click].wb then mine = _G[v.click] end
	end
	check("a free key WackyBars gave a spare slot is not another addon's", mine and taken(mine) == nil)
	hover(nil)
	for _, o in ipairs(wbNs.wb.buttons) do rawset(o, "IsMouseOver", nil) end
	_G.WackyBars_ToggleEdit()
	rawset(GameTooltip, "SetText", was.SetText)
	rawset(GameTooltip, "AddLine", was.AddLine)
	check("... the key back as it was", W.HotKey.__text == key and DB.keys[W.wb.id] == nil and not edit.__shown)
end

do -- an older client without C_ActionBar's names: the bare ones still answer
	local saved = C_ActionBar
	rawset(_G, "C_ActionBar", {})
	local n = #bareCalls
	local ab = wbNs.ab
	check("no C_ActionBar.HasAction: the bare HasAction answers", ab and ab.has(1) == true and ab.has(3) == false and #bareCalls == n + 2)
	rawset(_G, "HasAction", nil)
	check("... and neither: nothing there, no error", ab and ab.has(1) == false and ab.texture(1) == nil and ab.text(1) == nil)
	bare("HasAction", function(s) return actions[s] or false end)
	rawset(_G, "C_ActionBar", saved)
	for i = #bareCalls, n + 1, -1 do bareCalls[i] = nil end -- (those were asked for)
end

objMt.__index = baseIndex -- (the fake game as it was)
check("no bare action names called (C_ActionBar's own)", #bareCalls == 0)
if #bareCalls > 0 then out("  first: " .. bareCalls[1]) end
check("saved bindings never written", written == 0)
check("no errors", #M.errors == 0)
for _, e in ipairs(M.errors) do out(e) end
out(failures == 0 and "ALL OK" or (failures .. " FAILED"))
os.exit(failures == 0 and 0 or 1)
