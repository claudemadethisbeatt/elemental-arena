--!strict
--[[
	The combat interaction matrix as data: what each request does to a fighter in each state, and what a hit
	does to a victim in each state. Not a spec (no .spec suffix): tests/CombatMatrix.spec.luau asserts every
	row against the real pure modules (Fighter, LightCombo, Dash, Block), and docs/COMBAT_INTERACTION_MATRIX.md
	lists the same rows by id. Change a rule and a row fails; add a rule and add its rows.

	It covers the pure rules. The server adapter (Server/Combat: the sweep for a dash, mitigation applied at
	the instant a hit lands, timers) is verified in Studio (docs/STUDIO_TEST_PLAN.md S7 to S11).
]]

local Block = require("../src/shared/Block")
local BlockData = require("../src/shared/Config/Block")
local Dash = require("../src/shared/Dash")
local DashData = require("../src/shared/Config/Dash")
local Fighter = require("../src/shared/Fighter")
local LightCombo = require("../src/shared/LightCombo")
local LightComboData = require("../src/shared/Config/LightCombo")

export type Request = "LightAttack" | "Dash" | "BlockStart" | "BlockEnd"

-- started: the action began. held: a light attack was buffered for the end of the swing. refused: with the
-- reason (dead, state, cooldown, early, busy, held). lowered: a block ended. nothing: a release with no
-- block to lower.
export type Result = { outcome: string, reason: string?, stage: number? }

export type Scene = { fighter: Fighter.Fighter, combo: LightCombo.Memory, now: number }

export type Row = {
	id: string,
	-- Where the fighter is, in words.
	situation: string,
	build: () -> Scene,
	request: Request,
	expected: Result,
}

export type Hit = {
	id: string,
	situation: string,
	build: () -> Scene,
	-- Which side of the victim the attacker is on: "front" is inside the block's arc.
	side: string,
	damage: number,
	stun: number,
	-- The victim afterwards.
	state: string,
	health: number,
}

local CombatMatrix = {}

local DASH = Dash.spec(DashData)
local BLOCK = Block.spec(BlockData)

local function fresh(): Scene
	return { fighter = Fighter.new(100), combo = LightCombo.new(), now = 0 }
end

-- A light attack at `at`, as the server does it: bring the Fighter up to date, then request.
local function light(scene: Scene, at: number)
	Fighter.update(scene.fighter, at)
	LightCombo.request(scene.fighter, scene.combo, LightComboData, at)
	scene.now = at
end

local function at(scene: Scene, now: number): Scene
	scene.now = now
	return scene
end

local function stage(index: number): number
	local s = LightComboData.stages[index]
	return s.startupSeconds + s.activeSeconds
end

-- The scene after the first `count` stages of a combo, each started the instant the last swing ended.
local function chain(count: number): (Scene, number)
	local scene = fresh()
	local start = 0
	for _ = 1, count do
		light(scene, start)
		start = scene.combo.swingEndsAt
	end
	return scene, scene.combo.swingEndsAt - stage(count) -- when the last stage started
end

local rows: { Row } = {}
local function row(
	id: string,
	situation: string,
	build: () -> Scene,
	request: Request,
	outcome: string,
	reason: string?,
	stageAfter: number?
)
	table.insert(rows, {
		id = id,
		situation = situation,
		build = build,
		request = request,
		expected = { outcome = outcome, reason = reason, stage = stageAfter },
	})
end

-- Scenes ----------------------------------------------------------------------------------------------

local function idle()
	return fresh()
end
local function swingEarly()
	local s = fresh()
	light(s, 0)
	return at(s, 0.02) -- stage 1's swing ends at 0.25; the buffer opens at 0.05
end
local function swingBuffer()
	local s = fresh()
	light(s, 0)
	return at(s, 0.1)
end
local function swingHeld()
	local s = swingBuffer()
	Fighter.update(s.fighter, s.now)
	LightCombo.request(s.fighter, s.combo, LightComboData, s.now)
	return at(s, 0.15)
end
local function finalSwing()
	local s, started = chain(#LightComboData.stages)
	return at(s, started + 0.05)
end
local function recoverAttack()
	local s = fresh()
	light(s, 0)
	return at(s, 0.3) -- Recovering from 0.25 to 0.55
end
local function recoverFinal()
	local s, started = chain(#LightComboData.stages)
	return at(s, started + 0.5) -- Recovering, inside the final cooldown
end
local function idleFinalCooldown()
	local s, started = chain(#LightComboData.stages)
	local final = LightComboData.stages[#LightComboData.stages]
	return at(s, started + stage(#LightComboData.stages) + final.recoverySeconds + 0.1)
end
local function dashing()
	local s = fresh()
	Fighter.start(s.fighter, DASH, 0)
	return at(s, 0.1)
end
local function recoverDash()
	local s = fresh()
	Fighter.start(s.fighter, DASH, 0)
	return at(s, DASH.activeSeconds + DASH.recoverySeconds / 2)
end
local function idleDashCooldown()
	local s = fresh()
	Fighter.start(s.fighter, DASH, 0)
	-- Idle again, and the cooldown not over
	return at(s, (DASH.activeSeconds + DASH.recoverySeconds + (DASH.cooldownSeconds :: number)) / 2)
end
local function blocking()
	local s = fresh()
	Fighter.start(s.fighter, BLOCK, 0)
	return at(s, 0.3)
end
local function blockTapped()
	local s = fresh()
	Fighter.start(s.fighter, BLOCK, 0)
	Fighter.release(s.fighter, 0.1)
	return at(s, 0.3) -- the block's cooldown (0.6 s from the press) is still running
end
local function stunned()
	local s = fresh()
	Fighter.stun(s.fighter, 1, 0)
	return at(s, 0.3)
end
local function dead()
	local s = fresh()
	Fighter.kill(s.fighter)
	return at(s, 0.3)
end

-- Rows ----------------------------------------------------------------------------------------------------
-- LightAttack
row("M01", "Idle", idle, "LightAttack", "started", nil, 1)
row("M02", "Attacking, early in the swing", swingEarly, "LightAttack", "refused", "early")
row("M03", "Attacking, in the last 0.2 s of the swing", swingBuffer, "LightAttack", "held")
row("M04", "Attacking, a request already held", swingHeld, "LightAttack", "refused", "held")
row("M05", "Attacking, the final stage", finalSwing, "LightAttack", "refused", "busy")
row(
	"M06",
	"Recovering from stage 1, inside the continue window",
	recoverAttack,
	"LightAttack",
	"started",
	nil,
	2
)
row(
	"M07",
	"Recovering from the final stage (its cooldown runs)",
	recoverFinal,
	"LightAttack",
	"refused",
	"cooldown"
)
row(
	"M08",
	"Idle, inside the final stage's cooldown",
	idleFinalCooldown,
	"LightAttack",
	"refused",
	"cooldown"
)
row("M09", "Dashing", dashing, "LightAttack", "refused", "state")
row("M10", "Recovering from a dash", recoverDash, "LightAttack", "started", nil, 1)
row("M11", "Idle, dash on cooldown", idleDashCooldown, "LightAttack", "started", nil, 1)
row("M12", "Blocking", blocking, "LightAttack", "refused", "state")
row("M13", "Idle, block just released", blockTapped, "LightAttack", "started", nil, 1)
row("M14", "Stunned", stunned, "LightAttack", "refused", "state")
row("M15", "Dead", dead, "LightAttack", "refused", "dead")
-- Dash
row("M16", "Idle", idle, "Dash", "started")
row("M17", "Attacking, in the buffer window", swingBuffer, "Dash", "refused", "state")
row("M18", "Recovering from an attack", recoverAttack, "Dash", "refused", "state")
row("M19", "Dashing", dashing, "Dash", "refused", "state")
row("M20", "Recovering from a dash", recoverDash, "Dash", "refused", "state")
row("M21", "Idle, dash on cooldown", idleDashCooldown, "Dash", "refused", "cooldown")
row("M22", "Idle, inside the final stage's cooldown", idleFinalCooldown, "Dash", "started")
row("M23", "Blocking", blocking, "Dash", "refused", "state")
row("M24", "Idle, block just released", blockTapped, "Dash", "started")
row("M25", "Stunned", stunned, "Dash", "refused", "state")
row("M26", "Dead", dead, "Dash", "refused", "dead")
-- BlockStart
row("M27", "Idle", idle, "BlockStart", "started")
row("M28", "Attacking, in the buffer window", swingBuffer, "BlockStart", "refused", "state")
row("M29", "Recovering from an attack", recoverAttack, "BlockStart", "refused", "state")
row("M30", "Dashing", dashing, "BlockStart", "refused", "state")
row("M31", "Recovering from a dash", recoverDash, "BlockStart", "refused", "state")
row("M32", "Idle, dash on cooldown", idleDashCooldown, "BlockStart", "started")
row("M33", "Blocking", blocking, "BlockStart", "refused", "state")
row(
	"M34",
	"Idle, block released 0.2 s after its press (cooldown 0.6 s)",
	blockTapped,
	"BlockStart",
	"refused",
	"cooldown"
)
row("M35", "Stunned", stunned, "BlockStart", "refused", "state")
row("M36", "Dead", dead, "BlockStart", "refused", "dead")
-- BlockEnd
row("M37", "Blocking", blocking, "BlockEnd", "lowered")
row("M38", "Idle", idle, "BlockEnd", "nothing")
row("M39", "Attacking, in the buffer window", swingBuffer, "BlockEnd", "nothing")
row("M40", "Dashing", dashing, "BlockEnd", "nothing")
row("M41", "Idle, block already released", blockTapped, "BlockEnd", "nothing")
row("M42", "Stunned (a guard break already ended the block)", stunned, "BlockEnd", "nothing")
row("M43", "Dead", dead, "BlockEnd", "nothing")

-- Applying a request ----------------------------------------------------------------------------------------

-- Do what the server's executors do with the pure rules (the dash's sweep for walls is the adapter's).
function CombatMatrix.apply(scene: Scene, request: Request): Result
	local fighter, now = scene.fighter, scene.now
	if request == "LightAttack" then
		Fighter.update(fighter, now)
		local outcome, reason = LightCombo.request(fighter, scene.combo, LightComboData, now)
		return { outcome = outcome, reason = reason, stage = scene.combo.stage }
	elseif request == "BlockEnd" then
		return { outcome = if Fighter.release(fighter, now) then "lowered" else "nothing" }
	end
	local spec = if request == "Dash" then DASH else BLOCK
	local allowed, reason = Fighter.canStart(fighter, spec, now)
	if not allowed then
		return { outcome = "refused", reason = reason }
	end
	Fighter.start(fighter, spec, now)
	if request == "Dash" or request == "BlockStart" then
		LightCombo.interrupt(scene.combo) -- starting either ends the combo
	end
	return { outcome = "started" }
end

CombatMatrix.rows = rows

-- Hits ----------------------------------------------------------------------------------------------------------

local hits: { Hit } = {}
local function hit(
	id: string,
	situation: string,
	build: () -> Scene,
	side: string,
	damage: number,
	stun: number,
	state: string,
	health: number
)
	table.insert(hits, {
		id = id,
		situation = situation,
		build = build,
		side = side,
		damage = damage,
		stun = stun,
		state = state,
		health = health,
	})
end

-- The victim stands at the origin facing -z; "front" is the attacker 4 studs ahead, "behind" 4 studs back.
local POSITION = { x = 0, y = 0, z = 0 }
local FACING = { x = 0, y = 0, z = -1 }
local ATTACKER = { front = { x = 0, y = 0, z = -4 }, behind = { x = 0, y = 0, z = 4 } }

-- What the server does when a light attack's hit reaches a victim (Server/Combat.resolveHit and hurt), as
-- far as the pure rules go: a block mitigates it if the attacker is inside its arc; the damage is taken; a
-- stunning hit that does not kill stuns.
function CombatMatrix.receive(scene: Scene, side: string, damage: number, stun: number)
	local fighter = scene.fighter
	Fighter.update(fighter, scene.now)
	local blocked = Block.blocks(
		fighter.state,
		POSITION,
		FACING,
		ATTACKER[side :: "front" | "behind"],
		BlockData
	)
	if blocked then
		damage, stun = Block.mitigate(BlockData, damage, stun)
	end
	local _, died = Fighter.damage(fighter, damage)
	if not died and stun > 0 and Fighter.stun(fighter, stun, scene.now) then
		LightCombo.interrupt(scene.combo)
	end
end

hit("H01", "Idle", idle, "front", 6, 0, "Idle", 94)
hit("H02", "Idle, a stunning hit (the finisher)", idle, "front", 10, 0.5, "Stunned", 90)
hit("H03", "Attacking, a non-stunning hit (a trade)", swingBuffer, "front", 6, 0, "Attacking", 94)
hit("H04", "Attacking, a stunning hit", swingBuffer, "front", 10, 0.5, "Stunned", 90)
hit(
	"H05",
	"Recovering from an attack, a stunning hit",
	recoverAttack,
	"front",
	10,
	0.5,
	"Stunned",
	90
)
hit("H06", "Dashing, a stunning hit", dashing, "front", 10, 0.5, "Stunned", 90)
hit("H07", "Blocking, hit from the front", blocking, "front", 6, 0, "Blocking", 98.5)
hit(
	"H08",
	"Blocking, the finisher from the front (stun ignored)",
	blocking,
	"front",
	10,
	0.5,
	"Blocking",
	97.5
)
hit("H09", "Blocking, hit from behind", blocking, "behind", 6, 0, "Blocking", 94)
hit(
	"H10",
	"Blocking, the finisher from behind (guard break)",
	blocking,
	"behind",
	10,
	0.5,
	"Stunned",
	90
)
hit("H11", "Stunned, a non-stunning hit", stunned, "front", 6, 0, "Stunned", 94)
hit(
	"H12",
	"Stunned, a stunning hit (refreshed, never shortened)",
	stunned,
	"front",
	10,
	0.5,
	"Stunned",
	90
)
hit("H13", "Dead", dead, "front", 6, 0, "Dead", 0)

CombatMatrix.hits = hits

return table.freeze(CombatMatrix)
