--!strict
--[[
	The number that leaps off a landed blow: big and hot, a heavy outline, a pop, a rise and a fade. Twenty-four of them are
	made once and used in turn (Vfx/Ring), so an exchange makes no instances. The look is Hud/HudThemeModel's.
]]

local TweenService = game:GetService("TweenService")

local HudThemeModel = require("../Hud/HudThemeModel")
local Ring = require("./Ring")

type Number = {
	anchor: Part,
	gui: BillboardGui,
	label: TextLabel,
	heat: UIGradient,
	outline: UIStroke,
	pop: UIScale,
	turn: number,
}

local DamageNumbers = {}

DamageNumbers.MOST = 24

local folder: Folder? = nil

local function home(): Folder
	local made = folder
	if made == nil or made.Parent == nil then
		local fresh = Instance.new("Folder")
		fresh.Name = "ElementalDamageNumbers"
		fresh.Parent = workspace
		folder = fresh
		made = fresh
	end
	return made :: Folder
end

local function make(): Number
	local anchor = Instance.new("Part")
	anchor.Name = "DamageNumber"
	anchor.Anchored, anchor.CanCollide, anchor.CanQuery, anchor.CanTouch = true, false, false, false
	anchor.Transparency = 1
	anchor.Size = Vector3.one
	anchor.Parent = home()
	local gui = Instance.new("BillboardGui")
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	gui.Parent = anchor
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBlack
	label.TextScaled = true
	label.TextColor3 = Color3.new(1, 1, 1)
	label.Parent = gui
	local heat = Instance.new("UIGradient")
	heat.Rotation = 90
	heat.Parent = label
	local outline = Instance.new("UIStroke")
	outline.Thickness = 3
	outline.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
	outline.Parent = label
	local pop = Instance.new("UIScale")
	pop.Parent = label
	return {
		anchor = anchor,
		gui = gui,
		label = label,
		heat = heat,
		outline = outline,
		pop = pop,
		turn = 0,
	}
end

local numbers = Ring.new(
	function()
		return DamageNumbers.MOST
	end,
	make,
	function(number: Number)
		number.anchor:Destroy()
	end
)

function DamageNumbers.show(
	at: Vector3,
	amount: number,
	stage: number,
	killed: boolean,
	color: Color3
)
	local style = HudThemeModel.damageStyle(amount, stage, killed)
	local number = numbers.take()
	number.turn += 1
	local mine = number.turn
	local jitter = Vector3.new(math.random() - 0.5, 0, math.random() - 0.5) * 2.5
	local from = at + Vector3.new(0, 3.2, 0) + jitter
	local stroke = Color3.fromHex(style.strokeHex)
	number.anchor.CFrame = CFrame.new(from)
	number.gui.Size = UDim2.fromOffset(style.size * 3.2, style.size * 1.3)
	number.gui.Enabled = true
	number.label.Text = tostring(math.floor(amount + 0.5))
	number.label.TextTransparency = 0
	number.label.TextStrokeColor3 = stroke:Lerp(color, 0.25)
	number.label.TextStrokeTransparency = 0
	number.heat.Color =
		ColorSequence.new(Color3.fromHex(style.colorHex), Color3.fromHex(style.edgeHex))
	number.outline.Color = stroke
	number.outline.Transparency = 0
	number.pop.Scale = 0.3

	local popIn = TweenService:Create(
		number.pop,
		TweenInfo.new(0.09, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
		{ Scale = 1 + style.pop }
	)
	popIn.Completed:Once(function()
		if number.turn == mine then
			TweenService:Create(
				number.pop,
				TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
				{ Scale = 1 }
			):Play()
		end
	end)
	popIn:Play()
	local fade = TweenInfo.new(style.seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	TweenService:Create(number.outline, fade, { Transparency = 1 }):Play()
	TweenService:Create(number.label, fade, { TextTransparency = 1, TextStrokeTransparency = 1 })
		:Play()
	TweenService:Create(
		number.anchor,
		TweenInfo.new(style.seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ CFrame = CFrame.new(from + Vector3.new(0, style.rise, 0)) }
	):Play()
	task.delay(style.seconds + 0.05, function()
		if number.turn == mine then
			number.gui.Enabled = false
		end
	end)
end

function DamageNumbers.clearAll()
	numbers.clear()
	if folder then
		folder:Destroy()
		folder = nil
	end
end

return DamageNumbers
