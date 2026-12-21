--!strict
-- Seals and their switches. A brazier is lit by its prompt, a pad by standing on it; when a seal has all the
-- switches it needs it opens for good (until the session ends). Clients animate it from the attributes.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Ms = require(ReplicatedStorage.Shared.Ms)
local Timings = require(ReplicatedStorage.Shared.Config.Timings)
local WorldConfig = require(ReplicatedStorage.Shared.World.WorldConfig)

type Gate = {
	model: Model,
	needs: number,
	lit: number,
	open: boolean,
	label: TextLabel?,
	title: string,
}
type Pad = { model: Model, at: Vector3, lit: boolean }

local GateService = {}

local gates: { [string]: Gate } = {}
local pads: { Pad } = {}

local function wake(model: Model)
	local glow = model:GetAttribute("Glow")
	for _, item in model:GetDescendants() do
		if item:IsA("BasePart") and (item.Name == "Coals" or item.Name == "PadRune") then
			item.Material = Enum.Material.Neon
			if typeof(glow) == "Color3" then
				item.Color = glow
			end
		elseif item:IsA("ParticleEmitter") or item:IsA("PointLight") then
			item:SetAttribute("Off", false);
			(item :: any).Enabled = true
		elseif item:IsA("ProximityPrompt") then
			item.Enabled = false
		end
	end
	model:SetAttribute("Lit", true)
end

local function open(gate: Gate)
	gate.open = true
	if gate.label then
		gate.label.Text = gate.title .. "\nUNSEALED"
	end
	for _, item in gate.model:GetDescendants() do
		if item:IsA("BasePart") then
			item.CanCollide = false
			item.CanQuery = false
		elseif item:IsA("PointLight") then
			item:SetAttribute("Off", true)
			item.Enabled = false
		end
	end
	gate.model:SetAttribute("Open", true)
	task.delay(Ms.seconds(Timings.sealShatterMs), function()
		-- the clients' shatter is long over: hide what they flew apart, for them and for late joiners
		for _, item in gate.model:GetDescendants() do
			if item:IsA("BasePart") then
				item.Transparency = 1
			end
		end
		if gate.label then
			gate.label.Visible = false
		end
	end)
end

local function light(model: Model)
	if model:GetAttribute("Lit") == true then
		return
	end
	wake(model)
	local gate = gates[model:GetAttribute("GateId") :: string]
	if gate and not gate.open then
		gate.lit += 1
		gate.model:SetAttribute("Lit", gate.lit)
		if gate.label then
			gate.label.Text = string.format("%s\nSEALED  %d / %d", gate.title, gate.lit, gate.needs)
		end
		if gate.lit >= gate.needs then
			open(gate)
		end
	end
end

function GateService.step(bodies: { Vector3 })
	for _, pad in pads do
		if not pad.lit then
			for _, body in bodies do
				local offset = body - pad.at
				if
					math.sqrt(offset.X ^ 2 + offset.Z ^ 2) < WorldConfig.PAD_RADIUS
					and offset.Y > 0
					and offset.Y < 6.5
				then
					pad.lit = true
					light(pad.model)
					break
				end
			end
		end
	end
end

function GateService.start(world: Instance)
	for _, model in CollectionService:GetTagged(WorldConfig.TAGS.gate) do
		if model:IsA("Model") and model:IsDescendantOf(world) then
			local gui = model:FindFirstChild("SealLabel", true)
			local line = gui and gui:FindFirstChild("Words")
			gates[model:GetAttribute("GateId") :: string] = {
				model = model,
				needs = (model:GetAttribute("Needs") :: number?) or 1,
				lit = 0,
				open = false,
				label = if line and line:IsA("TextLabel") then line else nil,
				title = (model:GetAttribute("Title") :: string?) or "",
			}
		end
	end
	for _, model in CollectionService:GetTagged(WorldConfig.TAGS.switch) do
		if model:IsA("Model") and model:IsDescendantOf(world) then
			if model:GetAttribute("SwitchKind") == "Pad" then
				local face = model:FindFirstChild("PadFace")
				if face and face:IsA("BasePart") then
					table.insert(pads, { model = model, at = face.Position, lit = false })
				end
			else
				local prompt = model:FindFirstChildWhichIsA("ProximityPrompt", true)
				if prompt then
					prompt.Triggered:Connect(function()
						light(model)
					end)
				end
			end
		end
	end
end

return GateService
