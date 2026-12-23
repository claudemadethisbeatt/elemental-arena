--!strict
--[[
	The arena while two fight in it: the ember border that closes in when a round runs long, the light that tightens with
	it, and scars that stay on the floor until the round is over. One set of border parts, moved, never made anew.
]]

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ConserveMotion = require("../Settings/ConserveMotion")
local DuelRules = require(ReplicatedStorage.Shared.DuelRules)
local DuelShots = require("./DuelShots")
local DuelState = require("./DuelState")
local GroundScars = require("../World/GroundScars")
local Timings = require(ReplicatedStorage.Shared.Config.Timings)

local RingFx = {}

local PIECES = 40
local EMBER, DEEP = Color3.fromRGB(255, 122, 43), Color3.fromRGB(200, 32, 47)

local folder: Folder? = nil
local border: { Part } = {}
local tone: ColorCorrectionEffect? = nil
local watched: number? = nil -- a duel spectated
local sudden = false

local function build()
	local made = Instance.new("Folder")
	made.Name = "ElementalRing"
	made.Parent = workspace
	folder = made
	for i = 1, PIECES do
		local part = Instance.new("Part")
		part.Name = "Border"
		part.Anchored, part.CanCollide, part.CanQuery, part.CanTouch, part.CastShadow =
			true, false, false, false, false
		part.Material = Enum.Material.Neon
		part.Transparency = 1
		part.Parent = made
		border[i] = part
	end
	local effect = Instance.new("ColorCorrectionEffect")
	effect.Name = "SuddenTone"
	effect.Parent = Lighting
	tone = effect
end

-- Whether a sudden death is on in the arena in front of the player (the music asks).
function RingFx.isSudden(): boolean
	return sudden
end

local function hide()
	if sudden then
		sudden = false
		for _, part in border do
			part.Transparency = 1
		end
		if tone then
			tone.Contrast, tone.Saturation = 0, 0
		end
	end
end

function RingFx.step(_dt: number)
	local duel = DuelState.mine() or (if watched then DuelState.byId(watched) else nil)
	local now = workspace:GetServerTimeNow()
	if not (duel and duel.phase == "Fight" and duel.suddenAt and now > duel.suddenAt) then
		hide()
		return
	end
	if folder == nil then
		build()
	end
	sudden = true
	local gone = math.min(1, (now - duel.suddenAt) * 1000 / Timings.duelShrinkMs)
	local radius = duel.radius * (1 - (1 - DuelRules.SMALLEST) * gone)
	local width = 2 * math.pi * radius / PIECES
	local pulse = if ConserveMotion.isOn() then 0.5 else 0.5 + 0.5 * math.sin(now * 5)
	for i, part in border do
		local angle = i / PIECES * math.pi * 2
		local at = Vector3.new(
			duel.x + math.cos(angle) * radius,
			duel.y + 0.7,
			duel.z + math.sin(angle) * radius
		)
		part.Size = Vector3.new(width * 0.86, 0.5 + 0.9 * pulse * (i % 2), 0.3)
		part.CFrame = CFrame.lookAt(at, Vector3.new(duel.x, at.Y, duel.z))
		part.Color = EMBER:Lerp(DEEP, gone)
		part.Transparency = 0.15 + 0.3 * pulse
	end
	if tone then
		tone.Contrast, tone.Saturation = 0.1 + 0.08 * gone, -0.12 * gone
	end
end

function RingFx.start()
	DuelShots.onWatch(function(duel)
		watched = if duel then duel.id else nil
	end)
	-- the scars of a round stay until it is over: the next one begins on a clean floor
	local kept: { [number]: { round: number, free: () -> () } } = {}
	DuelState.onChanged(function(state)
		local seen: { [number]: boolean } = {}
		for _, duel in state.duels do
			seen[duel.id] = true
			local before = kept[duel.id]
			if before == nil or before.round ~= duel.round then
				if before then
					before.free()
				end
				kept[duel.id] = {
					round = duel.round,
					free = GroundScars.keep(Vector3.new(duel.x, duel.y, duel.z), duel.radius + 6),
				}
			end
		end
		for id, item in kept do
			if not seen[id] then
				kept[id] = nil
				item.free()
			end
		end
	end)
end

return RingFx
