-- Proc light (Nov 26, his "you can do the thing where it lights up the things i should cast when it procs to"): while a proc
-- buff that only boosts your next spell is on you, the buttons of the spells worth spending it on pulse, the game's spell
-- highlight at full strength, tinted with the button's slice of its bar's gradient (Panic flash's pulse, twice as strong and
-- quicker). So far one proc: Revelation, the Forever weapon enchant (buff 1323392, 15 s, "Critical Strike chance of your next
-- non-periodic spell increased by 100%"); its spells are each class's direct nukes (periodic spells don't use it). Only the
-- warlock's Shadow Bolt is seen on Forever; the others are the old game's names (a name the game doesn't have lights nothing).
-- Off unless you tick its box in /wbars (built for his warlock; other players never get it unasked).
-- The game may hide buffs from addons in a fight: then what was known stays until the buff's own end time or the fight's end
-- (a proc spent in such a fight stays lit until then).
-- Cost: with the box off, nothing is listened to. With it on: one buff lookup per change of your buffs and at a fight's end,
-- one timer per proc (its end); while the proc is up, the buttons are read once, again a frame after a page or slot change.
-- No OnUpdate.
local _, ns = ...
local wb = ns and ns.wb
if not wb then return end

local PROCS = {
	[1323392] = { -- Revelation
		WARLOCK = { "Shadow Bolt" },
		MAGE = { "Fireball", "Frostbolt", "Scorch" },
		PRIEST = { "Smite", "Mind Blast" },
		DRUID = { "Wrath", "Starfire" },
		SHAMAN = { "Lightning Bolt", "Chain Lightning" },
		PALADIN = { "Exorcism", "Holy Shock" },
	},
}
local PEAK, HALF = 1, 0.25
local GLOW_ATLAS = "UI-HUD-ActionBar-IconFrame-Mouseover"

local function on()
	local DB = wb.db()
	return DB and DB.procLight and true or false
end
local function secret(v) return issecretvalue and issecretvalue(v) or false end

-- The names to light now: the spells of every proc that is up, for your class.
local up = {} -- (proc buff id = true while it's on you)
local function wanted()
	local _, class = UnitClass("player")
	local names = {}
	for id in pairs(up) do
		for _, n in ipairs((PROCS[id] or {})[class] or {}) do names[n] = true end
	end
	return names
end

local pulses = {}
local function pulseOf(b)
	local p = pulses[b]
	if p then return p end
	local gate = CreateFrame("Frame", nil, b)
	gate.wbProc = true
	gate:SetAllPoints(b)
	gate:SetFrameLevel(b:GetFrameLevel() + 5) -- (over the icon and the cooldown, under the key text)
	gate:EnableMouse(false)
	local tex = gate:CreateTexture(nil, "OVERLAY")
	tex:SetAtlas(GLOW_ATLAS)
	tex:SetBlendMode("ADD")
	local anim = tex:CreateAnimationGroup()
	anim:SetLooping("REPEAT")
	local rise = anim:CreateAnimation("Alpha")
	rise:SetFromAlpha(0)
	rise:SetToAlpha(PEAK)
	rise:SetDuration(HALF)
	rise:SetSmoothing("OUT")
	rise:SetOrder(1)
	local fall = anim:CreateAnimation("Alpha")
	fall:SetFromAlpha(PEAK)
	fall:SetToAlpha(0)
	fall:SetDuration(HALF)
	fall:SetSmoothing("IN")
	fall:SetOrder(2)
	p = { gate = gate, tex = tex, anim = anim }
	pulses[b] = p
	return p
end

local lit = {}
local function stop(b)
	pulses[b].anim:Stop()
	pulses[b].gate:Hide()
	lit[b] = nil
end
local function scan()
	local names, now = wanted(), {}
	if next(names) then
		for _, b in ipairs(wb.buttons) do
			if b:IsShown() and wb.barOn(b.wb.bar) then
				local kind, slot = b:GetAction()
				if kind == "action" and type(slot) == "number" then
					local n = wb.actionName(slot)
					if type(n) == "string" and names[n] then now[b] = true end
				end
			end
		end
	end
	for b in pairs(lit) do if not now[b] then stop(b) end end
	for b in pairs(now) do
		if not lit[b] then
			local p = pulseOf(b)
			local w, h
			if b.wbSize then w, h = b.wbSize[1], b.wbSize[2] else w, h = b:GetWidth(), b:GetHeight() end
			p.tex:ClearAllPoints()
			p.tex:SetPoint("TOPLEFT", b, "TOPLEFT", 0, 0) -- (where the game puts the button's own highlight, scaled with it)
			p.tex:SetSize(46 / 45 * (w or 45), h or 45)
			wb.gradOn(p.tex, b.wb.bar, b)
			p.gate:Show()
			p.anim:Play()
			lit[b] = true
		end
	end
end

local events = CreateFrame("Frame")
local BUTTONS = { "ACTIONBAR_SLOT_CHANGED", "ACTIONBAR_PAGE_CHANGED", "UPDATE_BONUS_ACTIONBAR", "UPDATE_SHAPESHIFT_FORM" }
local watchingButtons, rescanQueued = false, false
local function watchButtons(yes)
	if yes == watchingButtons then return end
	watchingButtons = yes
	for _, e in ipairs(BUTTONS) do
		if yes then events:RegisterEvent(e) else events:UnregisterEvent(e) end
	end
end
-- Is the game hiding this buff from addons now? A hidden buff's lookup returns nothing at all (RequiresNonSecretAura: "will
-- return no values"), which would read as gone, so the game is asked first.
local function hidden(id)
	if not (C_Secrets and C_Secrets.ShouldSpellAuraBeSecret) then return false end
	local ok, v = pcall(C_Secrets.ShouldSpellAuraBeSecret, id)
	if not ok then return false end
	return secret(v) or v == true
end
-- Reads your proc buffs. While the game hides one (in a fight), what was known stays, until the buff's own end time (from the
-- last read it allowed: a timer then) or the fight's end, when it is read again.
local ends = {}
local readBuffs
local function readBuffsNow()
	if not (C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID) then return end
	local changed = false
	for id in pairs(PROCS) do
		local has
		if hidden(id) then
			if up[id] and ends[id] and GetTime() >= ends[id] then has = false end
		else
			local ok, aura = pcall(C_UnitAuras.GetPlayerAuraBySpellID, id)
			if ok and not secret(aura) then
				has = aura ~= nil
				if type(aura) == "table" and not secret(aura.expirationTime) and type(aura.expirationTime) == "number"
					and aura.expirationTime > 0 then
					if ends[id] ~= aura.expirationTime then
						ends[id] = aura.expirationTime
						C_Timer.After(math.max(0, aura.expirationTime - GetTime()) + 0.1, readBuffs)
					end
				end
			end
		end
		if has ~= nil and has ~= (up[id] == true) then
			up[id] = has or nil
			changed = true
		end
	end
	if changed then
		scan()
		watchButtons(next(up) ~= nil)
	end
end
readBuffs = function() if on() then readBuffsNow() end end
local function listen(yes)
	if yes then
		if not pcall(events.RegisterUnitEvent, events, "UNIT_AURA", "player") then events:RegisterEvent("UNIT_AURA") end
		events:RegisterEvent("PLAYER_REGEN_ENABLED") -- (a fight that hid the buff is over: read it again)
		readBuffsNow()
	else
		events:UnregisterEvent("UNIT_AURA")
		events:UnregisterEvent("PLAYER_REGEN_ENABLED")
		for id in pairs(up) do up[id] = nil end
		for b in pairs(lit) do stop(b) end
		watchButtons(false)
	end
end
local function rescan()
	rescanQueued = false
	if next(up) then scan() end
end
events:SetScript("OnEvent", function(_, event, unit)
	if event == "PLAYER_LOGIN" then
		events:UnregisterEvent("PLAYER_LOGIN")
		if on() then listen(true) end
	elseif event == "UNIT_AURA" then
		if unit == "player" then readBuffs() end
	elseif event == "PLAYER_REGEN_ENABLED" then
		readBuffs()
	elseif not rescanQueued then
		rescanQueued = true
		C_Timer.After(0, rescan)
	end
end)
events:RegisterEvent("PLAYER_LOGIN")

wb.optionRows[#wb.optionRows + 1] = {
	label = "Proc light", tab = "alerts", hint = "Revelation up (warlock): the spells to spend it on pulse.",
	get = on,
	set = function(v)
		wb.db().procLight = v and true or nil
		listen(v and true or false)
	end,
}
