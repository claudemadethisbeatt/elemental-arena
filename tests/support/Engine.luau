--!strict
--[[
	A stand-in for Roblox, enough to run the game's real server and client modules under Lune: a DataModel from
	@lune/roblox holding a ModuleScript for every file in src, a `require` that loads those files, a clock that moves
	only when told, a scheduler, signals, players that are plain tables, and simple rays against a flat floor (or any
	`ground` a test supplies).

	It finds script errors, wrong rules, leaks and missing cleanup. It proves nothing about physics, replication,
	streaming, looks or frame rate: those stay on the Studio list.

		local engine = Engine.new()
		local Combat = engine.server("Combat")      -- src/server/Combat.luau
		local player = engine.join("A", Vector3.new(0, 3, 0))
		engine.advance(0.5)
]]
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox") :: any

local Engine = {}

local Instance = roblox.Instance
local Vector3 = roblox.Vector3
local CFrame = roblox.CFrame

Engine.roblox = roblox

-- State of the engine now running. Lune's implementMethod is global, so the methods below read these.
local clock = 100
local queue: { { at: number, thread: thread, args: { any } } } = {}
local watching: { any } = {}
local cancelled: { [thread]: boolean } = setmetatable({}, { __mode = "k" }) :: any
local signals: { [string]: any } = {}
local ids = 0
local current: any = nil

--------------------------------------------------------------------------------
-- Signals and time
--------------------------------------------------------------------------------

local function resume(thread: thread, ...)
	local ok, failure = coroutine.resume(thread, ...)
	if not ok then
		error(tostring(failure) .. "\n" .. debug.traceback(thread), 0)
	end
end

local function signal(owner: any?): any
	local made = { handlers = {} :: { any }, waiting = {} :: { thread }, owner = owner }
	-- `written`: what the caller wrote, where that is not the handler itself
	function made.Connect(_, handler, written)
		local connection = { Connected = true }
		local entry = { handler = handler, written = written or handler }
		table.insert(made.handlers, entry)
		function connection.Disconnect()
			connection.Connected = false
			local index = table.find(made.handlers, entry)
			if index then
				table.remove(made.handlers, index)
			end
		end
		return connection
	end
	function made.Once(_, handler)
		local connection
		connection = made:Connect(function(...)
			connection.Disconnect()
			handler(...)
		end, handler)
		return connection
	end
	function made.Wait(_)
		table.insert(made.waiting, coroutine.running())
		return coroutine.yield()
	end
	function made.Fire(_, ...)
		for _, entry in table.clone(made.handlers) do
			resume(coroutine.create(entry.handler), ...)
		end
		local waiting = made.waiting
		made.waiting = {}
		for _, thread in waiting do
			resume(thread, ...)
		end
	end
	return made
end
Engine.signal = signal

-- A module's bytecode, kept for as long as the process runs: a spec starts dozens of games, each of all the modules, and
-- reading and compiling them again was half of what a start took. Only the code is shared, never what it returned.
local bytecode: { [string]: any } = {}
local function compiled(file: string): any
	if bytecode[file] == nil then
		-- `game` is a stand-in here, and Lune's own IsDescendantOf takes only the real one. Asked of an instance that is
		-- destroyed it is an error besides, where Roblox says no.
		local source = string.gsub(
			fs.readFile(file),
			"([%w_%.]+):IsDescendantOf%(game%)",
			"MOCK_IS_IN_GAME(%1)"
		)
		bytecode[file] = luau.compile(source, { optimizationLevel = 1, debugLevel = 1 })
	end
	return bytecode[file]
end

-- One signal per instance and event; Lune gives no stable key for an instance, so it carries a number.
local function keyOf(instance: any): number
	local id = instance:GetAttribute("MockId")
	if id == nil then
		ids += 1
		id = ids
		instance:SetAttribute("MockId", id)
	end
	return id
end

function Engine.signalOf(instance: any, name: string): any
	local key = keyOf(instance) .. name
	signals[key] = signals[key] or signal(instance)
	return signals[key]
end
local signalOf = Engine.signalOf

-- Where the live handlers were written, and how many of each: what a leak check prints when it finds one.
function Engine.connectionSources(): { [string]: number }
	local out: { [string]: number } = {}
	local function add(made: any)
		if made.owner and not pcall(made.owner.GetAttribute, made.owner, "MockId") then
			return
		end
		for _, entry in made.handlers do
			local source, line = debug.info(entry.written, "sl")
			local key = tostring(source) .. ":" .. tostring(line)
			out[key] = (out[key] or 0) + 1
		end
	end
	for _, made in signals do
		add(made)
	end
	for _, watch in watching do
		add(watch.signal)
	end
	current.eachExtra(add)
	return out
end

-- How many handlers are connected anywhere: a leak check compares two of these.
function Engine.connectionCount(): number
	local count = 0
	for key, made in signals do
		-- destroying an instance disconnects what listened to it
		if made.owner and not pcall(made.owner.GetAttribute, made.owner, "MockId") then
			signals[key] = nil
		else
			count += #made.handlers
		end
	end
	for _, watch in watching do
		count += #watch.signal.handlers
	end
	return count + current.extraConnections()
end

--------------------------------------------------------------------------------
-- Engine members Lune does not have
--------------------------------------------------------------------------------

local function baseParts(root: any): { any }
	local list = {}
	if root:IsA("BasePart") then
		table.insert(list, root)
	end
	for _, item in root:GetDescendants() do
		if item:IsA("BasePart") and not item:IsA("Terrain") then
			table.insert(list, item)
		end
	end
	return list
end
Engine.baseParts = baseParts

-- What a remote does to a table: the other side never shares it.
local function copy(value: any): any
	if type(value) ~= "table" then
		return value
	end
	local out = {}
	for key, item in value do
		out[key] = copy(item)
	end
	return out
end

local EVENTS: { [string]: { string } } = {
	Instance = { "ChildAdded", "ChildRemoved", "AncestryChanged", "Destroying", "DescendantAdded" },
	Humanoid = { "Died", "StateChanged", "Running" },
	GuiObject = { "MouseEnter", "MouseLeave", "InputBegan", "InputEnded" },
	GuiButton = { "Activated", "MouseButton1Click", "MouseButton1Down", "MouseButton1Up" },
	ProximityPrompt = { "Triggered" },
	BindableEvent = { "Event" },
	RemoteEvent = { "OnServerEvent", "OnClientEvent" },
	Sound = { "Ended", "Stopped" },
	Animator = { "AnimationPlayed" },
	NumberValue = { "Changed" },
	TextChatCommand = { "Triggered" },
}

local function implement()
	local method, property = roblox.implementMethod, roblox.implementProperty
	for class, names in EVENTS do
		for _, name in names do
			property(class, name, function(self)
				return signalOf(self, name)
			end)
		end
	end
	method("Instance", "WaitForChild", function(self, name)
		return self:FindFirstChild(name)
	end)
	method("Instance", "GetAttributeChangedSignal", function(self, name)
		local made = signal()
		table.insert(
			watching,
			{ instance = self, name = name, last = self:GetAttribute(name), signal = made }
		)
		return made
	end)
	method("Instance", "GetPropertyChangedSignal", function(self, name)
		return signalOf(self, "Property" .. name)
	end)
	method("RemoteEvent", "FireAllClients", function(self, payload)
		table.insert(current.sent, { remote = self.Name, payload = payload })
		if current.wired then
			signalOf(self, "OnClientEvent"):Fire(copy(payload))
		end
	end)
	method("RemoteEvent", "FireClient", function(self, player, payload)
		table.insert(current.sent, { remote = self.Name, to = player, payload = payload })
		if current.wired == player then
			signalOf(self, "OnClientEvent"):Fire(copy(payload))
		end
	end)
	method("RemoteEvent", "FireServer", function(self, payload)
		table.insert(current.requests, { remote = self.Name, payload = payload })
		if current.wired then
			signalOf(self, "OnServerEvent"):Fire(current.wired, copy(payload))
		end
	end)
	method("BindableEvent", "Fire", function(self, ...)
		signalOf(self, "Event"):Fire(...)
	end)
	method("Humanoid", "GetState", function(self)
		return roblox.Enum.HumanoidStateType[self:GetAttribute("MockState") or "Running"]
	end)
	method("Humanoid", "ApplyDescriptionResetAsync", function() end)
	method("BasePart", "SetNetworkOwner", function() end)
	method("ParticleEmitter", "Emit", function() end)
	method("Sound", "Play", function(self)
		self.IsPlaying = true
		-- a play that was stopped, or begun again, never comes to its end: only the last one's end counts
		local play = (self:GetAttribute("MockPlay") or 0) + 1
		self:SetAttribute("MockPlay", play)
		if self.Looped ~= true then
			current.task.delay(1.5, function()
				local there, last = pcall(self.GetAttribute, self, "MockPlay")
				if there and last == play and self.IsPlaying then
					self.IsPlaying = false
					signalOf(self, "Ended"):Fire()
				end
			end)
		end
		table.insert(current.played, self.Name)
	end)
	method("Sound", "Stop", function(self)
		self.IsPlaying = false
	end)
	method("Model", "PivotTo", function(self, frame)
		local root = self:FindFirstChild("HumanoidRootPart")
		local parts = baseParts(self)
		local from = if root
			then root.CFrame
			else (if parts[1] then parts[1].CFrame else CFrame.new())
		for _, part in parts do
			part.CFrame = frame * (from:Inverse() * part.CFrame)
			part.Position = part.CFrame.Position
		end
	end)
	method("Model", "GetPivot", function(self)
		local root = self:FindFirstChild("HumanoidRootPart")
		return if root then root.CFrame else CFrame.new()
	end)
	method("Model", "GetBoundingBox", function(self)
		local low, high = Vector3.new(1e9, 1e9, 1e9), Vector3.new(-1e9, -1e9, -1e9)
		for _, part in baseParts(self) do
			local half = part.Size.Magnitude / 3.4
			local at = part.CFrame.Position
			low = Vector3.new(
				math.min(low.X, at.X - half),
				math.min(low.Y, at.Y - half),
				math.min(low.Z, at.Z - half)
			)
			high = Vector3.new(
				math.max(high.X, at.X + half),
				math.max(high.Y, at.Y + half),
				math.max(high.Z, at.Z + half)
			)
		end
		return CFrame.new((low + high) / 2), high - low
	end)
	method("Workspace", "GetServerTimeNow", function()
		return clock
	end)
	method("Workspace", "BulkMoveTo", function(_, list, frames)
		assert(#list == #frames, "BulkMoveTo needs one frame per part")
		for i, part in list do
			local at = frames[i].Position
			assert(at.X == at.X and at.Y == at.Y and at.Z == at.Z, "a part was moved to NaN")
			part.CFrame = frames[i]
			part.Position = at
		end
	end)
	-- A ray meets the ground and nothing else.
	method("Workspace", "Raycast", function(_, from, direction, params)
		return current.raycast(from, direction, params)
	end)
	method("Camera", "WorldToViewportPoint", function(self, at)
		local own = self.CFrame:Inverse() * at
		local depth = -own.Z
		if depth <= 0.1 then
			return Vector3.new(0, 0, depth), false
		end
		local size = self.ViewportSize
		local k = size.Y / 2 / math.tan(math.rad(35)) / depth
		return Vector3.new(size.X / 2 + own.X * k, size.Y / 2 - own.Y * k, depth), true
	end)
	method("Animator", "GetPlayingAnimationTracks", function()
		return {}
	end)
	method("Humanoid", "GetPlayingAnimationTracks", function()
		return {}
	end)
	method("Humanoid", "ChangeState", function() end)
	method("Player", "Move", function() end)
	for _, member in { "AbsolutePosition", "AbsoluteSize" } do
		property("GuiObject", member, function()
			return if member == "AbsoluteSize"
				then roblox.Vector2.new(200, 40)
				else roblox.Vector2.new(0, 0)
		end)
	end
	local callbacks: { [number]: any } = {}
	property("BindableFunction", "OnInvoke", function(self)
		return callbacks[keyOf(self)]
	end, function(self, value)
		callbacks[keyOf(self)] = value
	end)
	method("BindableFunction", "Invoke", function(self, ...)
		return callbacks[keyOf(self)](...)
	end)
	method("Workspace", "Spherecast", function(_, from, radius, direction)
		return if current.sphere then current.sphere(from, radius, direction) else nil
	end)
	method("Workspace", "Blockcast", function()
		return current.wall
	end)
	method("Workspace", "GetPartBoundsInBox", function(self, frame, size, params)
		local at, half = frame.Position, size / 2
		local listed = (if params then params.FilterDescendantsInstances else nil) or {}
		local found = {}
		for _, part in baseParts(self) do
			local gap, own = part.CFrame.Position - at, part.Size / 2
			local among = false
			for _, root in listed do
				among = among or part == root or part:IsDescendantOf(root)
			end
			if
				math.abs(gap.X) < half.X + own.X
				and math.abs(gap.Y) < half.Y + own.Y
				and math.abs(gap.Z) < half.Z + own.Z
				and (among == (params ~= nil and params.FilterType == roblox.Enum.RaycastFilterType.Include))
				and not (params and params.RespectCanCollide and not part.CanCollide)
			then
				table.insert(found, part)
			end
		end
		return found
	end)
	-- Terrain records what is written and checks the shape of the arrays; it holds no voxels.
	method("Terrain", "WriteVoxelChannels", function(_, region, resolution, channels)
		assert(resolution == 4, "voxel resolution")
		local size = region.Size / 4
		assert(#channels.SolidMaterial == size.X, "voxel array width")
		assert(#channels.SolidMaterial[1] == size.Y, "voxel array height")
		assert(#channels.SolidMaterial[1][1] == size.Z, "voxel array depth")
		assert(#channels.LiquidOccupancy[size.X][size.Y] == size.Z, "liquid array depth")
		current.terrain.voxels += size.X * size.Y * size.Z
	end)
	for _, name in { "FillBall", "FillBlock", "FillCylinder" } do
		method("Terrain", name, function(_, at, a, b, c)
			local fill = { kind = name, at = at, args = { a, b, c }, material = (c or b).Name }
			assert(typeof(at) ~= "nil", "a fill needs a place")
			table.insert(current.terrain.fills, fill)
		end)
	end
	method("Terrain", "GetMaterialColor", function()
		return roblox.Color3.new(0.4, 0.4, 0.4)
	end)
	method("Terrain", "SetMaterialColor", function(_, material)
		current.terrain.painted += 1
		assert(material.Name ~= "Air", "air has no colour")
	end)
end
implement()

--------------------------------------------------------------------------------
-- The DataModel
--------------------------------------------------------------------------------

local Random = {}
function Random.new(seed: number?)
	local state = ((seed or 1) * 7919 + 17) % 2147483647
	local self = {}
	function self.NextNumber(_, low: number?, high: number?): number
		state = (state * 48271) % 2147483647
		local unit = state / 2147483647
		return if low and high then low + (high - low) * unit else unit
	end
	function self.NextInteger(_, low: number, high: number): number
		return low + math.floor(self.NextNumber(self) * (high - low + 1))
	end
	return self
end

-- A ModuleScript for every file, so instance-path requires work as they do under Rojo.
local function mirror(parent: any, dir: string, paths: { [number]: string })
	for _, name in fs.readDir(dir) do
		local path = dir .. "/" .. name
		if fs.isDir(path) then
			local isModule = fs.isFile(path .. "/init.luau")
			local made = Instance.new(if isModule then "ModuleScript" else "Folder")
			made.Name = name
			made.Parent = parent
			if isModule then
				paths[keyOf(made)] = path
			end
			mirror(made, path, paths)
		elseif string.sub(name, -5) == ".luau" and not string.match(name, "^init") then
			local made = Instance.new("ModuleScript")
			made.Name = string.sub(name, 1, -6)
			made.Parent = parent
			paths[keyOf(made)] = string.sub(path, 1, -6)
		end
	end
end

local function normalize(path: string): string
	local parts: { string } = {}
	for piece in string.gmatch(path, "[^/]+") do
		if piece == ".." and #parts > 0 and parts[#parts] ~= ".." then
			table.remove(parts)
		elseif piece ~= "." then
			table.insert(parts, piece)
		end
	end
	return table.concat(parts, "/")
end

local DEFAULTS: { { any } } = {
	{ "BasePart", "LocalTransparencyModifier", 0 },
	{ "BasePart", "Transparency", 0 },
	{ "BasePart", "Position", Vector3.zero }, -- does not follow a CFrame set later: see BulkMoveTo and PivotTo
	{ "BasePart", "CFrame", CFrame.new() },
	{ "BasePart", "Size", Vector3.new(4, 1, 2) },
	{ "BasePart", "Color", roblox.Color3.new(0.6, 0.6, 0.6) },
	{ "BasePart", "Material", roblox.Enum.Material.Plastic },
	{ "Attachment", "WorldPosition", Vector3.zero },
	{ "Attachment", "WorldCFrame", CFrame.new() },
	{ "BasePart", "CanCollide", true },
	{ "Sound", "IsPlaying", false },
	{ "Sound", "Looped", false },
	{ "Sound", "IsLoaded", true },
	{ "GuiObject", "Visible", true },
}

export type Player = any
export type Running = any

-- `options.ground(x, z)` is the height of the floor (0 when absent).
function Engine.new(options: {
	ground: ((x: number, z: number) -> number)?,
	studio: boolean?,
	raw: boolean?,
}?): Running
	local opts: any = options or {}
	clock = 100
	queue, watching, signals = {}, {}, {}
	local game = Instance.new("DataModel")
	local workspace = game:GetService("Workspace")
	workspace.Gravity = 196.2
	workspace.StreamingEnabled = false -- as default.project.json has it
	workspace.GlobalWind = Vector3.zero
	game:GetService("TextChatService").ChatVersion = roblox.Enum.ChatVersion.TextChatService
	local terrain = Instance.new("Terrain")
	terrain.Name = "Terrain"
	terrain.Parent = workspace
	local camera = Instance.new("Camera")
	camera.CFrame = CFrame.new(0, 12, 40)
	camera.ViewportSize = roblox.Vector2.new(1920, 1080)
	camera.FieldOfView = 70
	camera.Parent = workspace
	workspace.CurrentCamera = camera

	local self = {
		game = game,
		workspace = workspace,
		sent = {} :: { any },
		requests = {} :: { any },
		played = {} :: { string },
		log = {} :: { string },
		warnings = {} :: { string },
		wired = nil :: any, -- the player whose client runs here too; its remotes then really connect
		players = {} :: { Player },
		wall = nil :: any,
		terrain = { voxels = 0, fills = {} :: { any }, painted = 0 },
		modules = {} :: { [string]: any },
		arrived = true,
	}
	current = self

	local paths: { [number]: string } = {}
	local shared = Instance.new("Folder")
	shared.Name = "Shared"
	shared.Parent = game:GetService("ReplicatedStorage")
	mirror(shared, "src/shared", paths)
	local server = Instance.new("Script")
	server.Name = "Server"
	server.Parent = game:GetService("ServerScriptService")
	mirror(server, "src/server", paths)
	local starterPlayer = game:GetService("StarterPlayer")
	local client = Instance.new("LocalScript")
	client.Name = "Client"
	client.Parent = starterPlayer
	mirror(client, "src/client", paths)

	function self.raycast(from: any, direction: any, _params: any): any
		local ground = if opts.ground then opts.ground(from.X, from.Z) else 0
		if direction.Y < 0 and from.Y >= ground and from.Y + direction.Y <= ground then
			return {
				Position = Vector3.new(from.X, ground, from.Z),
				Normal = Vector3.new(0, 1, 0),
				Distance = from.Y - ground,
				Material = roblox.Enum.Material.Slate,
				Instance = terrain,
			}
		end
		return nil
	end

	-- Services that are more than containers
	local playerSignals = { PlayerAdded = signal(), PlayerRemoving = signal() }
	local heartbeat, renderStepped, preSimulation = signal(), signal(), signal()
	self.heartbeat, self.renderStepped = heartbeat, renderStepped
	function self.eachExtra(visit: (any) -> ())
		for _, made in { heartbeat, renderStepped, preSimulation } do
			visit(made)
		end
		for _, made in playerSignals do
			visit(made)
		end
		for _, player in self.players do
			for _, made in player.signals do
				visit(made)
			end
		end
	end
	function self.extraConnections(): number
		local count = #heartbeat.handlers + #renderStepped.handlers + #preSimulation.handlers
		for _, made in playerSignals do
			count += #made.handlers
		end
		for _, player in self.players do
			for _, made in player.signals do
				count += #made.handlers
			end
		end
		return count
	end
	local playersFolder = Instance.new("Folder")
	local Players: any = {
		CharacterAutoLoads = true,
		PlayerAdded = playerSignals.PlayerAdded,
		PlayerRemoving = playerSignals.PlayerRemoving,
		GetPlayers = function()
			return table.clone(self.players)
		end,
		GetPlayerByUserId = function(_, id: number)
			for _, player in self.players do
				if player.UserId == id then
					return player
				end
			end
			return nil
		end,
		GetPlayerFromCharacter = function(_, character: any)
			for _, player in self.players do
				if player.Character == character then
					return player
				end
			end
			return nil
		end,
		FindFirstChild = function(_, name: string)
			for _, player in self.players do
				if player.Name == name then
					return player
				end
			end
			return nil
		end,
	}
	Players.CreateHumanoidModelFromDescription = function()
		return self.body(Vector3.zero)
	end
	self.Players = Players

	-- What the DataStore holds, and how it misbehaves when a test says so
	local stores: { [string]: { [string]: any } } = {}
	self.stores = stores
	self.storeFails = 0 -- the next this many calls error
	local function storeCall()
		if self.storeFails > 0 then
			self.storeFails -= 1
			error("502: API Services rejected request", 0)
		end
	end
	local DataStoreService = {
		GetDataStore = function(_, name: string)
			stores[name] = stores[name] or {}
			return {
				GetAsync = function(_, key: string)
					storeCall()
					return copy(stores[name][key])
				end,
				UpdateAsync = function(_, key: string, transform: (any) -> any)
					storeCall()
					local value = transform(copy(stores[name][key]))
					if value ~= nil then
						stores[name][key] = copy(value)
					end
					return value
				end,
			}
		end,
	}

	local input = {
		InputBegan = signal(),
		InputEnded = signal(),
		InputChanged = signal(),
		JumpRequest = signal(),
		WindowFocusReleased = signal(),
		WindowFocused = signal(),
		LastInputTypeChanged = signal(),
		TouchEnabled = false,
		KeyboardEnabled = true,
		MouseEnabled = true,
		GetFocusedTextBox = function()
			return nil
		end,
		IsKeyDown = function()
			return false
		end,
		GetLastInputType = function()
			return roblox.Enum.UserInputType.Keyboard
		end,
		IsMouseButtonPressed = function()
			return false
		end,
		GetMouseDelta = function()
			return roblox.Vector2.new(0, 0)
		end,
	}
	self.input = input

	local fakes: { [string]: any } = {
		Players = Players,
		DataStoreService = DataStoreService,
		UserInputService = input,
		RunService = {
			Heartbeat = heartbeat,
			RenderStepped = renderStepped,
			PreSimulation = preSimulation,
			IsStudio = function()
				return opts.studio == true
			end,
			IsServer = function()
				return true
			end,
			BindToRenderStep = function(_, name: string, _priority: number, handler: any)
				self.modules["render " .. name] = renderStepped:Connect(handler)
			end,
			UnbindFromRenderStep = function(_, name: string)
				local connection = self.modules["render " .. name]
				if connection then
					connection.Disconnect()
				end
			end,
		},
		-- A tween is its end: it is applied at once, and Completed fires when its time is up.
		TweenService = {
			Create = function(_, instance: any, info: any, goal: { [string]: any })
				local tween = { Completed = signal(), cancelled = false }
				function tween.Play()
					for name, value in goal do
						pcall(function()
							instance[name] = value
						end)
					end
					self.task.delay(info.Time or 0, function()
						if not tween.cancelled then
							tween.Completed:Fire()
						end
					end)
				end
				function tween.Cancel()
					tween.cancelled = true
				end
				return tween
			end,
		},
		Debris = {
			AddItem = function(_, item: any, seconds: number?)
				self.task.delay(seconds or 10, function()
					item:Destroy()
				end)
			end,
		},
		CollectionService = {
			AddTag = function(_, instance: any, tag: string)
				instance:AddTag(tag)
			end,
			HasTag = function(_, instance: any, tag: string)
				return instance:HasTag(tag)
			end,
			GetTagged = function(_, tag: string)
				local list = {}
				for _, item in workspace:GetDescendants() do
					if item:HasTag(tag) then
						table.insert(list, item)
					end
				end
				return list
			end,
			GetInstanceAddedSignal = signal,
			GetInstanceRemovedSignal = signal,
		},
		PhysicsService = {
			RegisterCollisionGroup = function() end,
			CollisionGroupSetCollidable = function() end,
		},
		StarterGui = {
			SetCoreGuiEnabled = function() end,
			GetCoreGuiEnabled = function()
				return true
			end,
			SetCore = function() end,
		},
		ContextActionService = {
			BindActionAtPriority = function(_, name: string, handler: any)
				self.modules["action " .. name] = handler
			end,
			UnbindAction = function(_, name: string)
				self.modules["action " .. name] = nil
			end,
		},
		GuiService = {
			GetGuiInset = function()
				return roblox.Vector2.new(0, 36), roblox.Vector2.new(0, 0)
			end,
		},
	}
	self.services = fakes
	local serviceGame = {
		GetService = function(_, name: string): any
			return fakes[name] or game:GetService(name)
		end,
		BindToClose = function(_, handler: any)
			self.onClose = handler
		end,
		-- set `engine.arrived` to false for a client whose place is still being downloaded, then call engine.arrive()
		IsLoaded = function()
			return self.arrived
		end,
		Loaded = signal(),
		PlaceId = 0,
	}
	self.serviceGame = serviceGame
	function self.arrive()
		self.arrived = true
		serviceGame.Loaded:Fire()
	end

	--------------------------------------------------------------------------------
	-- Scheduler and globals
	--------------------------------------------------------------------------------

	local function schedule(delay: number, thread: thread, ...)
		table.insert(queue, { at = clock + delay, thread = thread, args = { ... } })
	end
	self.task = {
		delay = function(seconds: number, action: any, ...)
			local thread = coroutine.create(action)
			schedule(seconds, thread, ...)
			return thread
		end,
		defer = function(action: any, ...)
			local thread = coroutine.create(action)
			schedule(0, thread, ...)
			return thread
		end,
		spawn = function(action: any, ...)
			local thread = if type(action) == "thread" then action else coroutine.create(action)
			resume(thread, ...)
			return thread
		end,
		wait = function(seconds: number?)
			local from = clock
			schedule(seconds or 0, coroutine.running())
			coroutine.yield()
			return clock - from
		end,
		cancel = function(thread: thread)
			cancelled[thread] = true -- also when it is due in this very frame
			for index = #queue, 1, -1 do
				if queue[index].thread == thread then
					table.remove(queue, index)
				end
			end
		end,
	}
	local function record(...)
		local words = {}
		for _, word in { ... } do
			table.insert(words, tostring(word))
		end
		table.insert(self.log, table.concat(words, " "))
	end
	local made = {
		new = function(class: string, parent: any)
			local instance = Instance.new(class)
			for _, entry in DEFAULTS do
				if instance:IsA(entry[1]) then
					pcall(function()
						instance[entry[2]] = entry[3]
					end)
				end
			end
			if parent then
				instance.Parent = parent
			end
			return instance
		end,
	}
	local environment: { [string]: any } = {
		game = serviceGame,
		MOCK_IS_IN_GAME = function(instance: any): boolean
			local there, inside = pcall(instance.IsDescendantOf, instance, game)
			return there and inside
		end,
		workspace = workspace,
		Instance = made,
		Random = Random,
		Enum = roblox.Enum,
		print = record,
		warn = function(...)
			record(...)
			table.insert(self.warnings, self.log[#self.log])
		end,
		task = self.task,
		os = {
			clock = function()
				return clock
			end,
			time = os.time,
			date = os.date,
		},
		RaycastParams = {
			new = function()
				return {}
			end,
		},
		OverlapParams = {
			new = function()
				return {}
			end,
		},
		TweenInfo = {
			new = function(seconds: number?)
				return { Time = seconds or 1 }
			end,
		},
	}
	for _, name in
		{
			"CFrame",
			"Vector3",
			"Vector2",
			"Vector3int16",
			"Region3",
			"Region3int16",
			"Color3",
			"UDim",
			"UDim2",
			"Rect",
			"Font",
			"NumberSequence",
			"NumberSequenceKeypoint",
			"PhysicalProperties",
			"NumberRange",
			"ColorSequence",
			"ColorSequenceKeypoint",
		}
	do
		environment[name] = roblox[name]
	end
	self.environment = environment

	local instances: { [string]: any } = {}
	for _, root in { shared, server, client } do
		instances[if root == shared
			then "src/shared"
			elseif root == server then "src/server"
			else "src/client"] =
			root
		for _, item in root:GetDescendants() do
			local path = paths[keyOf(item)]
			if path then
				instances[path] = item
			end
		end
	end
	local cache: { [string]: any } = {}
	local function load(path: string): any
		if cache[path] == nil then
			local file = path .. ".luau"
			if not fs.isFile(file) then
				file = path .. "/init.luau"
			end
			local env = table.clone(environment)
			env.script = instances[path]
			local folder = string.match(path, "^(.*)/[^/]+$") or ""
			env.require = function(target: any): any
				if type(target) == "string" then
					return load(normalize(folder .. "/" .. target))
				end
				return load(assert(paths[keyOf(target)], "not a module: " .. tostring(target)))
			end
			local chunk =
				luau.load(compiled(file), { debugName = path, environment = env } :: any) :: any
			cache[path] = chunk()
		end
		return cache[path]
	end
	self.load = load
	-- Run an entry point, as the engine runs a Script.
	local function run(path: string, script: any)
		local env = table.clone(environment)
		env.script = script
		env.require = function(target: any): any
			return load(assert(paths[keyOf(target)], "not a module: " .. tostring(target)))
		end
		local chunk =
			luau.load(compiled(path), { debugName = path, environment = env } :: any) :: any
		self.task.spawn(chunk)
	end
	-- Every module is loaded first, outside any mock thread: one loaded inside would suspend it.
	local function preload(under: string)
		for path in instances do
			if
				string.sub(path, 1, #under + 1) == under .. "/"
				and not string.find(path, "/SelfTest", 1, true)
			then
				load(path)
			end
		end
	end
	function self.startServer()
		preload("src/shared")
		preload("src/server")
		run("src/server/init.server.luau", server)
	end
	function self.startClient()
		preload("src/client")
		local early = table.clone(self.sent)
		run("src/client/init.client.luau", client)
		-- the engine keeps what was fired before anybody listened, and hands it over now
		local remotes = game:GetService("ReplicatedStorage"):FindFirstChild("Remotes")
		for _, item in early do
			if item.to == nil or item.to == self.wired then
				local remote = remotes and remotes:FindFirstChild(item.remote)
				if remote then
					signalOf(remote, "OnClientEvent"):Fire(copy(item.payload))
				end
			end
		end
	end
	function self.wire(player: any)
		self.wired = player
	end

	-- Put a stand-in where a module would load.
	function self.replace(path: string, value: any)
		cache[path] = value
	end
	function self.server(name: string): any
		return load("src/server/" .. name)
	end
	function self.client(name: string): any
		return load("src/client/" .. name)
	end
	function self.shared(name: string): any
		return load("src/shared/" .. name)
	end

	--------------------------------------------------------------------------------
	-- Bodies and players
	--------------------------------------------------------------------------------

	-- An R15 body with the thirteen joints and a Humanoid, standing with its root at `at`.
	function self.body(at: any): (any, any)
		local character = Instance.new("Model")
		character.Name = "Fighter"
		local root = Instance.new("Part")
		root.Name = "HumanoidRootPart"
		root.Size = Vector3.new(2, 2, 1)
		root.CFrame = CFrame.new(at)
		root.Position = at
		root.Anchored = false
		root.AssemblyLinearVelocity = Vector3.zero
		root.AssemblyMass = 12
		root.Parent = character
		root.AssemblyRootPart = root
		-- the fifteen limbs of a plain R15 body: name, where its middle is from the root, size
		for name, limb in
			{
				Head = { { 0, 1.5, 0 }, { 1.2, 1.2, 1.2 } },
				UpperTorso = { { 0, 0.2, 0 }, { 2, 1.6, 1 } },
				LowerTorso = { { 0, -0.8, 0 }, { 2, 0.4, 1 } },
				LeftUpperArm = { { -1.5, 0.4, 0 }, { 1, 1.17, 1 } },
				RightUpperArm = { { 1.5, 0.4, 0 }, { 1, 1.17, 1 } },
				LeftLowerArm = { { -1.5, -0.2, 0 }, { 1, 1.05, 1 } },
				RightLowerArm = { { 1.5, -0.2, 0 }, { 1, 1.05, 1 } },
				LeftHand = { { -1.5, -0.8, 0 }, { 1, 0.3, 1 } },
				RightHand = { { 1.5, -0.8, 0 }, { 1, 0.3, 1 } },
				LeftUpperLeg = { { -0.5, -1.2, 0 }, { 1, 1.22, 1 } },
				RightUpperLeg = { { 0.5, -1.2, 0 }, { 1, 1.22, 1 } },
				LeftLowerLeg = { { -0.5, -2, 0 }, { 1, 1.19, 1 } },
				RightLowerLeg = { { 0.5, -2, 0 }, { 1, 1.19, 1 } },
				LeftFoot = { { -0.5, -2.8, 0 }, { 1, 0.3, 1 } },
				RightFoot = { { 0.5, -2.8, 0 }, { 1, 0.3, 1 } },
			} :: { [string]: { { number } } }
		do
			local part = Instance.new("Part")
			part.Name = name
			local offset, size = limb[1], limb[2]
			part.Size = Vector3.new(size[1], size[2], size[3])
			part.CFrame = CFrame.new(at + Vector3.new(offset[1], offset[2], offset[3]))
			part.Position = part.CFrame.Position
			part.Parent = character
		end
		for _, name in load("src/shared/RigRules").JOINTS do
			local joint = Instance.new("Motor6D")
			joint.Name = name
			joint.Transform = CFrame.new()
			joint.Parent = root
		end
		local humanoid = Instance.new("Humanoid")
		for name, value in
			{
				Health = 100,
				MaxHealth = 100,
				HipHeight = 2,
				WalkSpeed = 16,
				JumpPower = 50,
				JumpHeight = 7.2,
				UseJumpPower = false,
				PlatformStand = false,
				Sit = false,
				Jump = false,
				MoveDirection = Vector3.zero,
				CameraOffset = Vector3.zero,
			} :: { [string]: any }
		do
			humanoid[name] = value
		end
		humanoid.Parent = character
		local animator = Instance.new("Animator")
		animator.Parent = humanoid
		return character, humanoid
	end

	-- Destroy a body as the engine does: it leaves the world first, and says so.
	function self.destroyBody(character: any)
		-- Roblox tells the body and everything in it, both times
		local all = character:GetDescendants()
		table.insert(all, 1, character)
		local destroying, moved = {}, {}
		for _, item in all do -- looked up first: a listener may destroy some of them
			table.insert(destroying, signalOf(item, "Destroying"))
			table.insert(moved, signalOf(item, "AncestryChanged"))
		end
		for _, told in destroying do
			told:Fire()
		end
		character.Parent = nil
		for _, told in moved do
			told:Fire()
		end
		character:Destroy()
	end

	local UNPLACED = Vector3.new(0, 100, 0) -- where a body is before it is moved to its spawn
	local nextId = 0
	-- A player enters. With `at` they have a body at once; without, the game's own spawning gives them one.
	function self.join(name: string, at: any?): Player
		nextId += 1
		local attributes = Instance.new("Folder")
		attributes.Name = name
		attributes.Parent = playersFolder
		local screen = Instance.new("Folder")
		screen.Name = "PlayerGui"
		local player: any = {
			Name = name,
			DisplayName = name,
			UserId = nextId,
			Parent = Players,
			Character = nil,
			screen = screen,
			signals = { CharacterAdded = signal(), CharacterRemoving = signal() },
		}
		player.CameraMinZoomDistance, player.CameraMaxZoomDistance = 0.5, 128
		player.CharacterAdded = player.signals.CharacterAdded
		player.CharacterRemoving = player.signals.CharacterRemoving
		function player.IsA(_, class: string)
			return class == "Player"
		end
		function player.SetAttribute(_, key: string, value: any)
			attributes:SetAttribute(key, value)
		end
		function player.GetAttribute(_, key: string)
			return attributes:GetAttribute(key)
		end
		function player.GetAttributeChangedSignal(_, key: string)
			return attributes:GetAttributeChangedSignal(key)
		end
		function player.WaitForChild()
			return screen
		end
		function player.FindFirstChildOfClass()
			return screen
		end
		function player.GetNetworkPing()
			return 0.04
		end
		function player.Kick(_, reason: string)
			player.kicked = reason
			self.leave(player)
		end
		-- Give this player a new body at `where`, in the order Roblox documents for LoadCharacterAsync: Character is set,
		-- CharacterAdded fires, and only then is the body parented and moved to its spawn.
		function player.spawn(where: any, template: any?)
			if player.Character then
				player.CharacterRemoving:Fire(player.Character)
				self.destroyBody(player.Character)
			end
			local character, humanoid
			if template then
				character = template:Clone()
				humanoid = character:FindFirstChildOfClass("Humanoid")
				local root = character:FindFirstChild("HumanoidRootPart")
				root.AssemblyMass = 12
				root.AssemblyRootPart = root
			else
				character, humanoid = self.body(UNPLACED)
			end
			character.Name = name
			player.Character = character
			player.humanoid = humanoid
			player.root = character:FindFirstChild("HumanoidRootPart")
			player.place(UNPLACED)
			player.CharacterAdded:Fire(character)
			if player.Character ~= character then
				return character -- a listener already replaced it
			end
			character.Parent = workspace
			player.place(where)
			return character
		end
		function player.LoadCharacterAsync()
			player.loads = (player.loads or 0) + 1
			player.spawn(Vector3.new(0, 3, 26), starterPlayer:FindFirstChild("StarterCharacter"))
		end
		-- Put the body somewhere, moving at `velocity`, facing `look`.
		function player.Move() end -- what its controls do with every frame; a test sets MoveDirection instead
		function player.place(where: any, velocity: any?, look: any?)
			player.root.CFrame = if look
				then CFrame.lookAt(where, where + look)
				else CFrame.new(where)
			player.root.Position = where
			player.root.AssemblyLinearVelocity = velocity or Vector3.zero
		end
		table.insert(self.players, player)
		Players.LocalPlayer = Players.LocalPlayer or player
		playerSignals.PlayerAdded:Fire(player)
		if at then
			player.spawn(at)
		elseif Players.CharacterAutoLoads then
			player.LoadCharacterAsync()
		end
		return player
	end

	function self.leave(player: Player)
		local index = table.find(self.players, player)
		if not index then
			return
		end
		table.remove(self.players, index)
		player.Parent = nil
		playerSignals.PlayerRemoving:Fire(player)
		if player.Character then
			self.destroyBody(player.Character)
			player.Character = nil
		end
	end

	-- A client's request, as Network receives it.
	function self.request(player: Player, remote: string, payload: any)
		local event = game:GetService("ReplicatedStorage").Remotes:FindFirstChild(remote)
		signalOf(event, "OnServerEvent"):Fire(player, payload)
	end

	-- Everything sent on a remote since the last call, optionally only to one player.
	function self.take(remote: string, player: Player?): { any }
		local out, kept = {}, {}
		for _, item in self.sent do
			if item.remote == remote and (player == nil or item.to == player) then
				table.insert(out, item.payload)
			else
				table.insert(kept, item)
			end
		end
		self.sent = kept
		return out
	end

	function self.now(): number
		return clock
	end

	-- Move time on in frames: the scheduler, attribute signals, then the frame events.
	function self.advance(seconds: number, each: ((dt: number) -> ())?)
		local dt = 1 / 60
		for _ = 1, math.max(1, math.round(seconds / dt)) do
			clock += dt
			if each then
				each(dt)
			end
			local due = {}
			for index = #queue, 1, -1 do
				if queue[index].at <= clock then
					table.insert(due, table.remove(queue, index))
				end
			end
			table.sort(due, function(a: any, b: any)
				return a.at < b.at
			end)
			for _, entry in due :: { any } do
				if
					coroutine.status(entry.thread) == "suspended" and not cancelled[entry.thread]
				then
					resume(entry.thread, table.unpack(entry.args))
				end
			end
			preSimulation:Fire(dt)
			heartbeat:Fire(dt)
			renderStepped:Fire(dt)
			for index = #watching, 1, -1 do
				local watch = watching[index]
				local alive, now = pcall(watch.instance.GetAttribute, watch.instance, watch.name)
				if not alive then
					table.remove(watching, index) -- destroying an instance disconnects its signals
				elseif now ~= watch.last then
					watch.last = now
					watch.signal:Fire()
				end
			end
		end
	end
	return self
end

return Engine
