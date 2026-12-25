--!strict
--[[
	The highest graphics preset and the way to it: four presses, in order, each of which can be taken back; no way round
	them; nothing that chooses it for a player or takes it from one; and the way out of it, one press away.
]]
local Engine = require("./support/Engine")
local Play = require("./support/Play")
local QualityGate = require("../src/shared/QualityGate")
local QualityPresets = require("../src/shared/World/QualityPresets")
local Settings = require("../src/shared/Config/Settings")
local SettingsRules = require("../src/shared/SettingsRules")
local TestKit = require("./TestKit")
local suite: TestKit.Suite = {}

local Vector2 = Engine.roblox.Vector2
local SHOWCASE = "100% computer"

local function started(width: number?, height: number?, phone: boolean?): (any, any, any)
	local g = Play.watched()
	if width and height then
		g.engine.workspace.CurrentCamera.ViewportSize = Vector2.new(width, height)
	end
	if phone then
		g.engine.input.TouchEnabled = true
		g.engine.input.KeyboardEnabled, g.engine.input.MouseEnabled = false, false
	end
	Play.start(g)
	return g.engine, g.player, Play.find(g.player.screen, "ElementalMenus")
end

-- The settings sheet, open on the graphics page.
local function graphics(engine: any, menus: any): any
	Play.tap(engine, "O")
	engine.advance(0.6)
	local sheet = Play.find(menus, "Settings")
	Play.click(Play.find(sheet, "GraphicsTab"))
	engine.advance(0.1)
	return sheet
end

local function press(engine: any, sheet: any, name: string)
	Play.click(Play.find(sheet, name))
	engine.advance(0.5)
end

suite["the words are the ones that were asked for, in their order"] = function()
	TestKit.equal(QualityPresets.SHOWCASE, SHOWCASE)
	TestKit.equal(QualityGate.TRIGGER, "Switch to 100%")
	TestKit.equal(QualityGate.CANCEL, "Cancel")
	local said = {}
	for _, step in QualityGate.STEPS do
		table.insert(said, step.title .. "/" .. step.confirm)
		TestKit.truthy(#step.body > 60, "it says what it means: " .. step.title)
	end
	TestKit.equal(
		table.concat(said, " > "),
		"Confirmation/YES > Confirmation/ACCEPT > Final Warning/I AM SURE"
	)
end

suite["a gate opens after every step in order, once, and a cancel anywhere starts it over"] = function()
	local gate = QualityGate.new()
	TestKit.falsy(QualityGate.spend(gate), "never begun")
	for last = 0, #QualityGate.STEPS do
		QualityGate.begin(gate)
		for step = 1, last do
			TestKit.equal(QualityGate.confirm(gate, step), step == #QualityGate.STEPS)
		end
		if last < #QualityGate.STEPS then
			TestKit.truthy(QualityGate.sheet(gate) ~= nil, "a sheet is open")
		end
		QualityGate.cancel(gate)
		TestKit.equal(gate.step, 0, "back to the start after " .. last)
		TestKit.equal(QualityGate.sheet(gate), nil)
		TestKit.falsy(QualityGate.spend(gate), "cancelled after " .. last)
	end
	-- out of order, twice, and steps that do not exist
	QualityGate.begin(gate)
	for _, step in { 3, 2, 0, 4, -1, 99 } do
		TestKit.falsy(QualityGate.confirm(gate, step), "step " .. step .. " is not open")
		TestKit.equal(gate.step, 1)
	end
	QualityGate.confirm(gate, 1)
	TestKit.falsy(QualityGate.confirm(gate, 1), "one answer counts once")
	TestKit.falsy(QualityGate.spend(gate), "two sheets are missing")
	QualityGate.begin(gate)
	for step = 1, 3 do
		QualityGate.confirm(gate, step)
	end
	TestKit.truthy(QualityGate.spend(gate))
	TestKit.falsy(QualityGate.spend(gate), "once")
end

suite["no other way in: not by default, not by its name, not by the arrows, not by the guard"] = function()
	TestKit.equal(QualityPresets.DEFAULT, "High")
	TestKit.equal(SettingsRules.defaults().graphics, "High")
	TestKit.equal(Settings.byKey.graphics.gated, SHOWCASE)
	TestKit.equal(SettingsRules.clean("graphics", SHOWCASE), SHOWCASE, "a save may hold it")
	-- the guard climbs to what was chosen and no further
	local guard = QualityPresets.newGuard("Ultra")
	for _ = 1, 400 do
		TestKit.truthy(QualityPresets.guardStep(guard, 240, "Ultra") ~= SHOWCASE)
	end

	local engine, _, menus = started()
	local store, world = engine.client("Settings/SettingsStore"), engine.client("World/Graphics")
	store.set("graphics", SHOWCASE)
	TestKit.equal(store.get("graphics"), "High", "asked for by name")
	TestKit.falsy(store.pass("graphics", QualityGate.new()), "with a gate nobody walked through")
	local half = QualityGate.new()
	QualityGate.begin(half)
	QualityGate.confirm(half, 1)
	QualityGate.confirm(half, 2)
	TestKit.falsy(store.pass("graphics", half), "with a gate two sheets in")
	TestKit.falsy(store.pass("sfx", half), "a setting without a gate")
	TestKit.equal(store.get("graphics"), "High")

	local sheet = graphics(engine, menus)
	local row = Play.find(sheet, "Quality")
	local seen = {}
	for _, arrow in { "More", "More", "More", "More", "More", "Less", "Less", "Less", "Less" } do
		press(engine, row, arrow)
		table.insert(seen, store.get("graphics"))
	end
	TestKit.equal(
		table.concat(seen, " "),
		"Ultra Low Medium High Ultra High Medium Low Ultra",
		"the arrows pass it over"
	)
	TestKit.equal(world.status().active, "Ultra")
end

suite["the four presses by hand: Cancel on every sheet leaves things as they were, the last answer switches"] = function()
	local engine, _, menus = started()
	local store, world = engine.client("Settings/SettingsStore"), engine.client("World/Graphics")
	local sheet = graphics(engine, menus)
	local trigger, gate = Play.find(sheet, "Showcase"), Play.find(sheet, "Gate")
	local title, confirm = Play.find(sheet, "GateTitle"), Play.find(sheet, "GateConfirm")
	TestKit.equal(trigger.Text, "Switch to 100%")
	TestKit.equal(Play.find(sheet, "GateCancel").Text, "Cancel")
	TestKit.falsy(gate.Visible, "nothing is asked yet")

	local WANTED = {
		{ "Confirmation", "YES" },
		{ "Confirmation", "ACCEPT" },
		{ "Final Warning", "I AM SURE" },
	}
	for stopAt = 1, 3 do
		press(engine, sheet, "Showcase")
		for step = 1, stopAt do
			TestKit.truthy(gate.Visible, "sheet " .. step)
			TestKit.equal(title.Text, WANTED[step][1])
			TestKit.equal(confirm.Text, WANTED[step][2])
			TestKit.equal(store.get("graphics"), "High", "nothing is switched at sheet " .. step)
			if step < stopAt then
				press(engine, sheet, "GateConfirm")
			end
		end
		press(engine, sheet, "GateCancel")
		TestKit.falsy(gate.Visible, "shut at sheet " .. stopAt)
		TestKit.equal(store.get("graphics"), "High")
		TestKit.equal(world.status().chosen, "High")
	end

	-- a hammering finger answers one sheet at a time
	press(engine, sheet, "Showcase")
	for _ = 1, 8 do
		Play.click(confirm)
	end
	TestKit.equal(confirm.Text, "ACCEPT", "eight clicks in one moment are one answer")
	-- closing the settings is a cancel as well
	Play.click(Play.find(sheet, "Close"))
	engine.advance(0.5)
	graphics(engine, menus)
	TestKit.falsy(gate.Visible, "it does not wait behind a closed sheet")

	press(engine, sheet, "Showcase")
	engine.requests = {}
	for _ = 1, 3 do
		press(engine, sheet, "GateConfirm")
	end
	TestKit.falsy(gate.Visible)
	TestKit.equal(store.get("graphics"), SHOWCASE)
	TestKit.equal(world.status().active, SHOWCASE)
	TestKit.equal(trigger.Text, "Leave 100%")
	engine.advance(1.5)
	local sent: any = nil
	for _, request in engine.requests do
		sent = if request.remote == "SettingsRequest" then request.payload else sent
	end
	TestKit.truthy(sent and sent.settings.graphics == SHOWCASE, "it is saved")

	-- and out again with one press, to where it came from
	press(engine, sheet, "Showcase")
	TestKit.equal(store.get("graphics"), "High")
	TestKit.falsy(gate.Visible, "leaving asks nothing")
end

suite["the guard leaves it alone; the game offers the way back, and takes it only from a frozen screen"] = function()
	local guard = QualityPresets.newGuard(SHOWCASE)
	for _ = 1, 200 do
		TestKit.equal(QualityPresets.guardStep(guard, 5, SHOWCASE), SHOWCASE)
	end
	TestKit.equal(guard.relief, 0, "nothing is thinned behind the player's back either")
	local stall, offers = QualityPresets.newStall(), 0
	for second = 1, 200 do
		offers += if QualityPresets.stallStep(stall, if second % 5 == 0 then 60 else 10)
			then 1
			else 0
	end
	TestKit.equal(offers, 0, "single good seconds: it is not stalling")
	for _ = 1, 200 do
		offers += if QualityPresets.stallStep(stall, 10) then 1 else 0
	end
	TestKit.equal(offers, 2, "offered, and not again for two minutes")

	local engine, _, menus = started()
	local store, world = engine.client("Settings/SettingsStore"), engine.client("World/Graphics")
	local sheet = graphics(engine, menus)
	local strip = Play.find(menus, "ShowcaseStrip")
	local function switch()
		press(engine, sheet, "Showcase")
		for _ = 1, 3 do
			press(engine, sheet, "GateConfirm")
		end
		TestKit.equal(world.status().active, SHOWCASE)
	end
	local function frames(fps: number, seconds: number)
		for _ = 1, fps * seconds do
			engine.renderStepped:Fire(1 / fps)
		end
	end
	switch()
	TestKit.truthy(strip.Visible, "keep it?")
	engine.advance(16)
	TestKit.falsy(strip.Visible, "left alone it goes")
	TestKit.equal(store.get("graphics"), SHOWCASE, "and the choice stands")
	frames(10, 8)
	TestKit.truthy(strip.Visible, "very slow: the way back is offered")
	TestKit.equal(store.get("graphics"), SHOWCASE, "and not taken")
	Play.click(Play.find(strip, "StripRevert"))
	TestKit.equal(store.get("graphics"), "High")
	TestKit.falsy(strip.Visible)

	-- a screen that never draws: nobody could press anything
	engine.advance(1)
	switch()
	engine.input.WindowFocusReleased:Fire()
	for _ = 1, 6 do
		engine.renderStepped:Fire(4)
	end
	TestKit.equal(store.get("graphics"), SHOWCASE, "a window in the background proves nothing")
	engine.input.WindowFocused:Fire()
	for _ = 1, 6 do
		engine.renderStepped:Fire(4)
	end
	TestKit.equal(store.get("graphics"), "High", "it went back by itself")
	TestKit.equal(world.status().active, "High")
	TestKit.truthy(strip.Visible, "and says so")
end

suite["a phone is told politely, and a choice made at a desk is drawn as High there and kept"] = function()
	local engine, _, menus = started(844, 390, true)
	local world = engine.client("World/Graphics")
	TestKit.falsy(world.supportsShowcase())
	local sheet = Play.find(menus, "Settings")
	TestKit.falsy(Play.find(sheet, "Showcase").Visible, "no button")
	local note = Play.find(sheet, SHOWCASE):FindFirstChild("Hint").Text
	TestKit.truthy(string.find(note, "desktop", 1, true), note)
	world.setPreset("Low")
	world.setPreset(SHOWCASE)
	TestKit.equal(world.status().active, "High")
	TestKit.equal(engine.client("World/Quality").preset.name, "High")
end

return suite
