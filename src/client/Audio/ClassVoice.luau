--!strict
--[[
	Which sound a class makes where the game asks for a general one, pure. The effects and the animator go on asking for
	"MeleeWhoosh2" or "FireCast"; a Volt Herald answers with a snap, a Rime Warden with a chime, a Dawn Templar with a hum
	of the sun, and the Inferno Brawler with exactly what was asked. Every class cue is its own entry in Audio/SfxConfig
	and its own slot in Config/AssetManifest.
]]

local ClassVoice = {}

ClassVoice.PREFIX = table.freeze({
	VoltHerald = "Volt",
	RimeWarden = "Rime",
	DawnTemplar = "Dawn",
}) :: { [string]: string }

-- general cue -> the part of a class's voice that answers it
ClassVoice.PARTS = table.freeze({
	MeleeWhoosh1 = "Swing",
	MeleeWhoosh2 = "Swing",
	MeleeWhoosh3 = "Swing",
	MeleeWhoosh4 = "Heavy",
	DashBurst = "Dash",
	HitConfirm = "Hit",
	HitConfirmHeavy = "Impact",
	-- one breath for each of the three abilities
	FireCast = "Cast",
	EvolvedFireCast = "Cast",
	RushCast = "Rush",
	EvolvedRushCast = "Rush",
	RoarCast = "Finish",
	EvolvedRoarCast = "Finish",
	FireBreath = "Finish",
	FireImpact = "Impact",
	EvolvedFireImpact = "Impact",
	EvolvedRoarImpact = "Impact",
	AwakeningActivate = "Awaken",
	ClassLanding = "Land",
	UltRumble = "Ult",
	IdleVoice = "Idle",
}) :: { [string]: string }

ClassVoice.VOICES = table.freeze({
	"Swing",
	"Heavy",
	"Hit",
	"Dash",
	"Cast",
	"Rush",
	"Finish",
	"Impact",
	"Land",
	"Awaken",
	"Ult",
	"Idle",
})
-- The general cue of each ability slot's wind-up.
ClassVoice.CASTS = table.freeze({ "FireCast", "RushCast", "RoarCast" })

function ClassVoice.of(classId: string?, cue: string): string
	local prefix = if classId then ClassVoice.PREFIX[classId] else nil
	local part = ClassVoice.PARTS[cue]
	return if prefix and part then prefix .. part else cue
end

-- Every cue a class can answer with, for the audits.
function ClassVoice.all(): { string }
	local out = {}
	for _, prefix in ClassVoice.PREFIX do
		for _, part in ClassVoice.VOICES do
			table.insert(out, prefix .. part)
		end
	end
	table.sort(out)
	return out
end

return table.freeze(ClassVoice)
