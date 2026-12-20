--!strict
--[[
	The mesh effects and trails of a fighting style (Config/Style): draws the profile's effect for each
	CombatHappened event, on the fighter it happened to, when Shared/StyleCues says an event calls for one. It
	reads the server's events and attributes and never changes an outcome.

	Mesh effects (profile.effects): a one-shot is an anchored, non-colliding `EA_Effect` part with a SpecialMesh
	that grows from startSize to endSize and fades out over its seconds, then goes. The charge's loop
	(ChargeLoop) is the same part welded to the root, held from ChargeStart until ChargeEnd, defeat, the
	character going away or stop(). An effect with no mesh id (all of them until a human uploads one) shows
	nothing: in Studio, one line per key per session says so.

	TEMPORARY LOOK: a trail (profile.trails) needs no asset, so it shows now as a procedural `EA_Trail_TEMP`
	ribbon between two attachments on the root (`EA_TrailTop`, `EA_TrailLow`). Developer 2's art replaces it; the
	timing stays in Config/Style. Names start with EA_ so they are easy to find.

	Bounded: at most MAX_PER_CHARACTER effect parts per fighter (a newer one past it is dropped), one trail per
	fighter. Everything goes with the character, at defeat, and on stop().
	shortcut: every fighter in view gets the full effect rate; if many fighters strain phones, skip the effects of
	fighters far from the camera (measure first).
	shortcut: a mesh's scale is startSize/endSize applied to the mesh as authored in art/vfx/meshes (1 = native
	size), not studs; calibrate startSize/endSize against the first mesh that is uploaded.
]]

local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Elements = require(ReplicatedStorage.Shared.Config.Elements)
local FeedbackLook = require(ReplicatedStorage.Shared.FeedbackLook)
local Presentation = require(ReplicatedStorage.Shared.Presentation)
local Style = require(ReplicatedStorage.Shared.Config.Style)
local StyleCues = require(ReplicatedStorage.Shared.StyleCues)

local Fighters = require(script.Parent.Fighters)

local FOLDER = "EA_Effects"
local PART = "EA_Effect"
local TRAIL = "EA_Trail_TEMP"
local MAX_PER_CHARACTER = 6
local FRONT_STUDS = 3 -- how far ahead of the root a "Front" effect appears
local FEET_STUDS = 3 -- from the root down to the ground for a standing fighter
local TRAIL_HALF = 1.2 -- the trail's attachments sit this far above and below the root's centre
local FADE_FROM = 0.2 -- an effect starts nearly opaque

-- shortcut: one style for every fighter (Style.profile), until fighters say which style they use.
local profile = Style.profile

type Held = {
	-- The effect parts alive, and how many (a set has no length).
	parts: { [BasePart]: true },
	count: number,
	loop: BasePart?,
	trail: Trail?,
	-- The trail and its two attachments, so they can be removed together.
	trailInstances: { Instance },
	-- Bumped by every trail cue, so a cue that was replaced never switches the newer one off.
	trailToken: number,
	watchers: { RBXScriptConnection },
}

local Effects = {}

local held: { [Model]: Held } = {}
local folder: Folder? = nil
local noted: { [string]: true } = {}

local function note(key: string)
	if noted[key] then
		return
	end
	noted[key] = true
	if RunService:IsStudio() then
		print(string.format("[Effect] %s has no id yet, so nothing shows", key))
	end
end

local function isDead(character: Model): boolean
	return character:GetAttribute("CombatState") == "Dead"
end

local function awakenedNow(character: Model): boolean
	return FeedbackLook.statusOn(
		character:GetAttribute(Presentation.awakeningUntilAttribute()),
		Workspace:GetServerTimeNow()
	)
end

-- A name is not a type: a stray child with the right name and the wrong class must not throw later.
local function rootOf(character: Model): BasePart?
	local root = character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

local function colors(): (Color3, Color3)
	local palette = Elements[profile.element].palette
	return Color3.fromHex(palette[1]), Color3.fromHex(palette[#palette])
end

-- The direction on the ground plane, unit, or nil if it points nowhere.
local function flatUnit(x: number, z: number): Vector3?
	local flat = Vector3.new(x, 0, z)
	return if flat.Magnitude > 0.1 then flat.Unit else nil
end

local function folderOf(): Folder
	if folder == nil or folder.Parent == nil then
		local made = Instance.new("Folder")
		made.Name = FOLDER
		made.Parent = Workspace
		folder = made
	end
	return folder :: Folder
end

local function clearParts(state: Held)
	local alive: { BasePart } = {}
	for part in state.parts do
		table.insert(alive, part)
	end
	for _, part in alive do
		part:Destroy()
	end
	state.loop = nil
end

-- Everything this fighter's effects hold goes dark: its parts, and the trail stops drawing.
local function defeat(state: Held)
	clearParts(state)
	state.trailToken += 1
	if state.trail then
		state.trail.Enabled = false
	end
end

local function drop(character: Model)
	local state = held[character]
	if state == nil then
		return
	end
	held[character] = nil
	for _, watcher in state.watchers do
		watcher:Disconnect()
	end
	defeat(state)
	for _, instance in state.trailInstances do
		instance:Destroy()
	end
end

-- The state of a fighter's effects, made on first use; each new life is a new character.
local function stateOf(character: Model): Held
	local existing = held[character]
	if existing then
		return existing
	end
	local state: Held = {
		parts = {},
		count = 0,
		loop = nil,
		trail = nil,
		trailInstances = {},
		trailToken = 0,
		watchers = {},
	}
	held[character] = state
	table.insert(
		state.watchers,
		character.Destroying:Once(function()
			drop(character)
		end)
	)
	table.insert(
		state.watchers,
		character:GetAttributeChangedSignal("CombatState"):Connect(function()
			if isDead(character) then
				defeat(state)
			end
		end)
	)
	return state
end

-- A part that counts against the cap until it is gone.
local function track(state: Held, part: BasePart)
	state.parts[part] = true
	state.count += 1
	part.Destroying:Once(function()
		if state.parts[part] then
			state.parts[part] = nil
			state.count -= 1
		end
	end)
end

-- The effect part for `def`, anchored, at the mesh's starting scale, not yet in the world.
local function newPart(id: string, def: Style.EffectDef): (Part, SpecialMesh)
	local core = colors()
	local part = Instance.new("Part")
	part.Name = PART
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.Massless = true
	part.CastShadow = false
	part.Material = Enum.Material.Neon
	part.Color = core
	part.Transparency = FADE_FROM
	part.Size = Vector3.one
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.FileMesh
	mesh.MeshId = id
	mesh.Scale = Vector3.one * def.startSize
	mesh.Parent = part
	return part, mesh
end

-- Where `place` is for a fighter whose root is `root`; "Front" is along `way`, else the way it faces.
local function placeOf(root: BasePart, place: string, way: Vector3?): CFrame
	if place == "Front" then
		local look = root.CFrame.LookVector
		local dir = way or flatUnit(look.X, look.Z) or -Vector3.zAxis
		return CFrame.lookAt(
			root.Position + dir * FRONT_STUDS,
			root.Position + dir * (FRONT_STUDS + 1)
		)
	elseif place == "Feet" then
		return CFrame.new(root.Position - Vector3.new(0, FEET_STUDS, 0))
	end
	return CFrame.new(root.Position) -- "Chest" and "Root": the centre of the body
end

local function burst(state: Held, root: BasePart, id: string, def: Style.EffectDef, way: Vector3?)
	if state.count >= MAX_PER_CHARACTER then
		return
	end
	local part, mesh = newPart(id, def)
	part.CFrame = placeOf(root, def.place, way)
	part.Parent = folderOf()
	track(state, part)
	local info = TweenInfo.new(def.seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(mesh, info, { Scale = Vector3.one * def.endSize }):Play()
	local fade = TweenService:Create(part, info, { Transparency = 1 })
	fade.Completed:Once(function()
		part:Destroy()
	end)
	fade:Play()
	Debris:AddItem(part, def.seconds + 0.5) -- in case the tween never completes
end

local function show(character: Model, key: string, def: Style.EffectDef, way: Vector3?)
	if def.id == nil then
		note(key)
		return
	end
	local root = rootOf(character)
	if root then
		burst(stateOf(character), root, def.id, def, way)
	end
end

local function startLoop(character: Model)
	local def: Style.EffectDef? = profile.effects.ChargeLoop
	if def == nil or not def.loop then
		return
	end
	if def.id == nil then
		note("ChargeLoop")
		return
	end
	local root = rootOf(character)
	if root == nil then
		return
	end
	local state = stateOf(character)
	if state.loop or state.count >= MAX_PER_CHARACTER then
		return
	end
	local part = newPart(def.id, def)
	-- Welded, so it follows the body: unanchored, but massless and without collision, it cannot push anyone.
	part.Anchored = false
	part.CFrame = placeOf(root, def.place, nil)
	part.Parent = character
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = root
	weld.Part1 = part
	weld.Parent = part
	state.loop = part
	track(state, part)
end

local function stopLoop(state: Held)
	local loop = state.loop
	state.loop = nil
	if loop then
		loop:Destroy()
	end
end

-- The trail of the fighter, made on first use and kept for the whole life.
local function trailOf(state: Held, root: BasePart): Trail
	local existing = state.trail
	if existing and existing.Parent then
		return existing
	end
	local top = Instance.new("Attachment")
	top.Name = "EA_TrailTop"
	top.Position = Vector3.new(0, TRAIL_HALF, 0)
	top.Parent = root
	local low = Instance.new("Attachment")
	low.Name = "EA_TrailLow"
	low.Position = Vector3.new(0, -TRAIL_HALF, 0)
	low.Parent = root
	local core, edge = colors()
	local made = Instance.new("Trail")
	made.Name = TRAIL
	made.Attachment0 = top
	made.Attachment1 = low
	made.Color = ColorSequence.new(core, edge)
	made.Transparency = NumberSequence.new(FADE_FROM, 1)
	made.LightEmission = 1
	made.Enabled = false
	made.Parent = root
	state.trail = made
	state.trailInstances = { made, top, low }
	return made
end

local function showTrail(character: Model, def: Style.TrailDef)
	local root = rootOf(character)
	if root == nil then
		return
	end
	local state = stateOf(character)
	local trail = trailOf(state, root)
	trail.Lifetime = def.lifetime
	-- The ribbon is as wide as the attachments are far apart (2 * TRAIL_HALF) times the scale; it tapers away.
	trail.WidthScale = NumberSequence.new(def.width / (2 * TRAIL_HALF), 0)
	trail.Enabled = true
	state.trailToken += 1
	local mine = state.trailToken
	task.delay(def.seconds, function()
		if state.trailToken == mine and trail.Parent then
			trail.Enabled = false
		end
	end)
end

-- The way an event points on the ground, if it says.
local function wayOf(event: Presentation.Event): Vector3?
	if event.dx and event.dz then
		return flatUnit(event.dx, event.dz)
	end
	return nil
end

-- Show the profile's effect `key` on `character` (for a moment no event marks: Imbue's AwakenExpire).
function Effects.play(character: Model, key: string)
	local def: Style.EffectDef? = profile.effects[key]
	if def and not isDead(character) then
		show(character, key, def, nil)
	end
end

function Effects.onEvent(event: Presentation.Event)
	local who = event.who
	local character = if who then Fighters.characterOf(who) else nil
	if character == nil then
		return
	end
	local loop = StyleCues.loop(event)
	local state = held[character]
	if loop == "stop" and state then
		stopLoop(state) -- also for a fighter that just fell: the loop must end
	end
	if isDead(character) then
		return
	end
	local awakened = awakenedNow(character)
	if loop == "start" then
		startLoop(character)
	end
	local key, def = StyleCues.effect(profile, event, awakened)
	if key and def then
		show(character, key, def, wayOf(event))
	end
	local trailKey, trail = StyleCues.trail(profile, event, awakened)
	if trailKey and trail then
		showTrail(character, trail)
	end
end

function Effects.stop()
	local characters: { Model } = {}
	for character in held do
		table.insert(characters, character)
	end
	for _, character in characters do
		drop(character)
	end
	if folder then
		folder:Destroy()
		folder = nil
	end
end

return Effects
