--!strict
--[[
	The local fighter's own presentation, apart from any HUD: it binds the animators to each new body, keeps the
	animator's stance in step with what the server publishes (health, class, style, accessory clearance), and turns the
	published Awakening into its cutscene, its look and its end. One owner, so the HUD only draws.

	Awakening here is only ever what CombatAwakeningUntil says; the Studio debug ult is the one exception, and says so.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local ActionAnimator = require("./Animation/ActionAnimator")
local AwakeningConfig = require(ReplicatedStorage.Shared.Config.Awakening)
local AwakeningCutscene = require("./Vfx/AwakeningCutscene")
local AwakeningVoice = require("./Audio/AwakeningVoice")
local ClassFx = require("./Vfx/ClassFx")
local Classes = require(ReplicatedStorage.Shared.Config.Classes)
local CombatLock = require(ReplicatedStorage.Shared.CombatLock)
local InfernoAscension = require("./Vfx/InfernoAscension")
local InfernoMoves = require("./Vfx/InfernoMoves")
local InfernoVfx = require("./Vfx/InfernoVfx")
local LandingWatch = require("./LandingWatch")
local Ms = require(ReplicatedStorage.Shared.Ms)
local OwnerLook = require("./Vfx/OwnerLook")
local PlayerLevel = require(ReplicatedStorage.Shared.PlayerLevel)
local Presentation = require(ReplicatedStorage.Shared.Presentation)
local ProceduralAnimator = require("./Animation/ProceduralAnimator")
local SfxController = require("./Audio/SfxController")
local UltModeRules = require(ReplicatedStorage.Shared.UltModeRules)
local UltPresentation = require("./Vfx/UltPresentation")

local FRESH_WINDOW_MS = 3000 -- an Awakening published with this much already gone had begun before we looked
local WISP_EVERY_MS = 650
local WISP_METER = 10

export type Awakened = { active: boolean, remaining: number, total: number }

local LocalFighter = {}

local started = false
local connections: { RBXScriptConnection } = {}
local bodyConnections: { RBXScriptConnection } = {}
local published = false -- the Awakening was on at the last look
local debugUntil = 0 -- os.clock, Studio only
local wispAt = 0
local lastStyle, lastClass = "", ""
local lastClearance = -1
local goingOver = false -- the edge of a duel's ring, and down
local GOING_DOWN = -4 -- studs a second

local function rootOf(character: Model?): BasePart?
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

local function awakenedUntil(character: Model?): number?
	local value = character and character:GetAttribute(Presentation.awakeningUntilAttribute())
	return if type(value) == "number" then value else nil
end

-- What the Awakening is doing now, for the HUD.
function LocalFighter.awakened(): Awakened
	local character = Players.LocalPlayer.Character
	local total = AwakeningConfig.durationSeconds
	local untilTime = awakenedUntil(character)
	local left = if untilTime then untilTime - workspace:GetServerTimeNow() else 0
	left = math.max(left, debugUntil - os.clock())
	return { active = left > 0, remaining = math.max(0, left), total = math.max(total, left) }
end

local function ignite(character: Model, seconds: number)
	if not AwakeningCutscene.play(character) then
		ProceduralAnimator.play("AwakeningSlam")
		InfernoAscension.activate(character, seconds)
	end
	ClassFx.awaken(character)
	AwakeningVoice.on(character)
end

local function bind(character: Model)
	for _, connection in bodyConnections do
		connection:Disconnect()
	end
	table.clear(bodyConnections)
	published = false
	debugUntil = 0
	ActionAnimator.bindCharacter(character)
	ProceduralAnimator.bindCharacter(character)
	InfernoVfx.bindCharacterLifecycle(character)
	task.spawn(function()
		local humanoid = character:WaitForChild("Humanoid", 10)
		if humanoid and humanoid:IsA("Humanoid") and Players.LocalPlayer.Character == character then
			table.insert(
				bodyConnections,
				humanoid.StateChanged:Connect(function(_, new)
					if new == Enum.HumanoidStateType.Jumping then
						ProceduralAnimator.play("Jump")
						InfernoMoves.jump(character)
						SfxController.at(character, nil, "JumpBurst")
					end
				end)
			)
		end
	end)
end

local function unbind()
	for _, connection in bodyConnections do
		connection:Disconnect()
	end
	table.clear(bodyConnections)
	published = false
	debugUntil = 0
	ActionAnimator.unbind()
	ProceduralAnimator.unbind()
end

local function step()
	local player = Players.LocalPlayer
	local character = player.Character
	if not character then
		return
	end
	local health = character:GetAttribute("CombatHealth")
	local most = character:GetAttribute("CombatMaxHealth")
	if type(health) == "number" and type(most) == "number" and most > 0 then
		ProceduralAnimator.setHealthFraction(health / most)
	end
	local state = character:GetAttribute("CombatState")
	ProceduralAnimator.setCombatState(
		if type(state) == "string" then state else nil,
		character:GetAttribute("SpawnDropState") == "Diving"
	)
	local body = rootOf(character)
	local over = body ~= nil
		and state ~= "Dead"
		and body.AssemblyLinearVelocity.Y < GOING_DOWN
		and LandingWatch.isOffFloor(body.Position)
	if over then
		goingOver = true
		ProceduralAnimator.play("RingOutFall") -- a loop: asked again it only goes on
	elseif goingOver then
		goingOver = false
		ProceduralAnimator.stopClip("RingOutFall")
	end
	-- a stun that outlasts the blow that brought it
	if state == "Stunned" and not over and not ProceduralAnimator.isPlaying("") then
		ProceduralAnimator.play("Stagger")
	elseif state ~= "Stunned" then
		ProceduralAnimator.stopClip("Stagger")
	end
	ProceduralAnimator.setAtEase(
		state == "Idle" and CombatLock.isPeaceful(character, workspace:GetServerTimeNow())
	)
	ProceduralAnimator.setIdle(OwnerLook.idleOf(character))
	ProceduralAnimator.setMode(UltModeRules.stanceOf(character))
	-- how far big hats or wings push the guard hands out, 0 to 1
	local clearance = character:GetAttribute("AnimClearance")
	if type(clearance) == "number" and clearance ~= lastClearance then
		lastClearance = clearance
		ProceduralAnimator.setClearance(clearance)
	end
	local style = player:GetAttribute("ComboStyle")
	if type(style) == "string" and style ~= lastStyle then
		lastStyle = style
		ProceduralAnimator.setStyle(style)
	end
	local class = player:GetAttribute("ClassId")
	if type(class) == "string" and class ~= lastClass then
		lastClass = class
		ProceduralAnimator.setClass(class)
	end

	local untilTime = awakenedUntil(character)
	local left = if untilTime then untilTime - workspace:GetServerTimeNow() else 0
	local on = left > 0 or debugUntil > os.clock()
	if on ~= published then
		published = on
		ProceduralAnimator.setEmpowered(on)
		if not on then
			SfxController.at(character, nil, "AwakeningExpire")
		elseif left > AwakeningConfig.durationSeconds - Ms.seconds(FRESH_WINDOW_MS) then
			ignite(character, left)
		end
	end
	-- the meter smoulders while it builds
	local meter = character:GetAttribute(Presentation.awakeningMeterAttribute())
	local now = os.clock()
	if
		not on
		and type(meter) == "number"
		and meter >= WISP_METER
		and now - wispAt > Ms.seconds(WISP_EVERY_MS)
	then
		local root = rootOf(character)
		if root then
			wispAt = now
			if not ClassFx.wisp(character) then
				InfernoVfx.playChargeWisp(root.CFrame, character)
			end
		end
	end
end

-- Studio only (/ult): show the whole Awakening on this screen without the server's.
function LocalFighter.debugAwaken(): boolean
	local player = Players.LocalPlayer
	local character = player.Character
	if not RunService:IsStudio() or not started or not character then
		return false
	end
	debugUntil = os.clock() + AwakeningConfig.durationSeconds
	published = true
	ProceduralAnimator.setEmpowered(true)
	ignite(character, AwakeningConfig.durationSeconds)
	local root = rootOf(character)
	if root and not ClassFx.has(character) then
		InfernoVfx.playAwakeningBurst(root.CFrame * CFrame.new(0, -2.5, 0), character)
	end
	local classId = player:GetAttribute("ClassId")
	local class = (if type(classId) == "string" then Classes[classId] else nil)
		or Classes.InfernoBrawler
	UltPresentation.castLocal(
		character,
		class.ult.weight,
		class.id,
		player:GetAttribute("UltPalette") :: string?,
		PlayerLevel.get(player)
	)
	return true
end

function LocalFighter.start()
	if started then
		return
	end
	started = true
	local player = Players.LocalPlayer
	table.insert(connections, player.CharacterAdded:Connect(bind))
	table.insert(connections, player.CharacterRemoving:Connect(unbind))
	table.insert(connections, RunService.RenderStepped:Connect(step))
	if player.Character then
		bind(player.Character)
	end
end

function LocalFighter.stop()
	if not started then
		return
	end
	started = false
	unbind()
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
end

return LocalFighter
