--!strict
--[[
	The player's settings, as data: what exists, its default and what it may be. Shared/SettingsRules cleans anything
	that comes from a save or a client against this list; the panel (client Settings/SettingsPanel) is drawn from it.
	Adding a setting is one entry here plus the module that reads it.

	Settings are presentation and controls only. None of them changes a combat result.
]]

local QualityPresets = require("../World/QualityPresets")

export type Field = {
	key: string,
	label: string,
	group: "Audio" | "Graphics" | "Clarity" | "Interface",
	kind: "number" | "toggle" | "choice",
	default: any,
	-- number
	min: number?,
	max: number?,
	step: number?,
	unit: string?,
	-- choice
	options: { string }?,
	gated: string?, -- the option that is chosen by passing Shared/QualityGate, and in no other way
	hint: string?,
}

local SHOWCASE = QualityPresets.SHOWCASE

local function number(
	key: string,
	label: string,
	group: any,
	default: number,
	min: number,
	max: number,
	step: number,
	hint: string?
): Field
	return table.freeze({
		key = key,
		label = label,
		group = group,
		kind = "number" :: "number",
		default = default,
		min = min,
		max = max,
		step = step,
		unit = "%",
		hint = hint,
	})
end

local function toggle(
	key: string,
	label: string,
	group: any,
	default: boolean,
	hint: string?
): Field
	return table.freeze({
		key = key,
		label = label,
		group = group,
		kind = "toggle" :: "toggle",
		default = default,
		hint = hint,
	})
end

local function choice(
	key: string,
	label: string,
	group: any,
	default: string,
	options: { string },
	hint: string?
): Field
	return table.freeze({
		key = key,
		label = label,
		group = group,
		kind = "choice" :: "choice",
		default = default,
		options = table.freeze(options),
		hint = hint,
	})
end

local FIELDS: { Field } = {
	number("master", "Master volume", "Audio", 80, 0, 100, 5),
	number("sfx", "Effects", "Audio", 90, 0, 100, 5),
	number("ui", "Interface", "Audio", 70, 0, 100, 5),
	number("ambience", "Ambience", "Audio", 60, 0, 100, 5),
	number("music", "Music", "Audio", 60, 0, 100, 5),

	table.freeze({
		key = "graphics",
		label = "Quality",
		group = "Graphics" :: "Graphics",
		kind = "choice" :: "choice",
		default = QualityPresets.DEFAULT,
		options = QualityPresets.ORDER,
		gated = SHOWCASE,
	}),
	toggle(
		"autoGuard",
		"Auto-FPS guard",
		"Graphics",
		true,
		"Lowers quality while the frame rate drops"
	),
	toggle("telemetry", "FPS and ping", "Graphics", false),

	number("enemyVfx", "Enemy effect opacity", "Clarity", 100, 20, 100, 10),
	number("screenShake", "Screen shake", "Clarity", 100, 0, 100, 10),
	toggle("hitstop", "Hitstop", "Clarity", true),
	toggle("damageNumbers", "Damage numbers", "Clarity", true),
	toggle(
		"reticle",
		"Target reticle",
		"Clarity",
		false,
		"Corners round the fighter ahead; the lock key holds on to one"
	),
	toggle(
		"impactFrames",
		"Impact frames",
		"Clarity",
		true,
		"Two black and white frames on the heaviest blows"
	),
	choice(
		"outline",
		"Target outline",
		"Clarity",
		"Off",
		{ "Off", "Ember", "Red-green safe", "Blue-yellow safe", "High contrast" }
	),
	toggle(
		"reducedMotion",
		"Reduced motion",
		"Clarity",
		false,
		"No camera nudges or screen sweeps"
	),

	number("hudScale", "HUD scale", "Interface", 100, 80, 120, 5),
	toggle("compass", "Compass", "Interface", true),
	toggle("nametags", "Nametags", "Interface", true),
	toggle(
		"inputQueue",
		"Input buffer indicator",
		"Interface",
		false,
		"A plate blinks when a press waits for you to be free"
	),
	toggle(
		"quietHud",
		"Auto-hide HUD in peace",
		"Interface",
		false,
		"Plates fade while nothing happens, and snap back"
	),
}

local byKey: { [string]: Field } = {}
for _, field in FIELDS do
	assert(byKey[field.key] == nil, "two settings share the key " .. field.key)
	byKey[field.key] = field
end

return table.freeze({
	fields = table.freeze(FIELDS),
	byKey = table.freeze(byKey),
	groups = table.freeze({ "Audio", "Graphics", "Clarity", "Interface" }),
})
