--!strict
--[[
	What every HUD widget shares: the palette, the fonts, a few draw helpers, and the two types that make a widget
	(what the controller gives it, what it gives back). Presentation only: no state of its own, no connections, and
	nothing here reads the game.

	A widget is one file in Hud/Widgets: `build(host)` makes its frame through `host.register` (so the controller owns
	its place on screen and its removal) and returns a Widget whose `update` the controller calls once a frame with
	what the server published. A widget keeps its state in its own closure, so starting the HUD twice starts clean.
]]

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local HudLayoutModel = require("./HudLayoutModel")
local Input = require("../Input")
local Presentation = require(ReplicatedStorage.Shared.Presentation)

export type Ctx = {
	-- The local fighter, nil between lives.
	character: Model?,
	-- workspace:GetServerTimeNow(): the clock every published ReadyAt and Until value is on.
	serverNow: number,
	dt: number,
}

export type Widget = {
	update: (ctx: Ctx) -> (),
	-- Called before the HUD's frames are destroyed: let go of what the widget holds (a finger-held button).
	destroy: (() -> ())?,
}

export type Host = {
	-- The frame a widget draws in, and its CanvasGroup. The controller places it from the layout and destroys it.
	-- `onHide` is called when the layout hides the frame (a preset or an edit): let go of anything held through it.
	register: (id: HudLayoutModel.WidgetId, onHide: (() -> ())?) -> (Frame, CanvasGroup),
	controls: Input.Controls,
	-- Called with every well-formed CombatHappened event (Presentation.check has passed it), for the whole life of
	-- the HUD. The event is about anyone: compare `who` with the local character's CombatFighterId.
	onEvent: (handler: (event: Presentation.Event) -> ()) -> (),
	-- True while the layout editor is open. Every control is let go when it opens (the `onHide` of each widget), and a
	-- press does nothing until it closes (`bindControl` checks it).
	isEditing: () -> boolean,
}

local HudKit = {}

export type Binding = {
	-- Let go of every hold this control has (it is about to be hidden, or the layout editor opened).
	releaseAll: () -> (),
	-- Release, then stop listening. The widget calls it from its own destroy.
	destroy: () -> (),
}

HudKit.COLOR = table.freeze({
	BG = Color3.fromHex("#130E10"),
	BG_ELEV = Color3.fromHex("#1F171A"),
	EMBER = Color3.fromHex("#FF6A1A"),
	GOLD = Color3.fromHex("#FFB627"),
	CRIMSON = Color3.fromHex("#D7263D"),
	TEXT = Color3.fromHex("#F8FAFC"),
	MUTED = Color3.fromHex("#B8C2D1"),
	TRACK = Color3.fromHex("#261D20"),
	BORDER = Color3.fromHex("#525E70"),
	WIPE = Color3.fromHex("#090607"),
	SPENT = Color3.fromHex("#9A4A3A"),
	INK = Color3.fromHex("#120C0E"),
})

HudKit.FONT = table.freeze({
	NUM = Enum.Font.GothamBlack,
	TITLE = Enum.Font.GothamBold,
	BODY = Enum.Font.GothamMedium,
	MONO = Enum.Font.RobotoMono,
})

function HudKit.corner(parent: Instance, radius: UDim): UICorner
	local corner = Instance.new("UICorner")
	corner.CornerRadius = radius
	corner.Parent = parent
	return corner
end

function HudKit.gradient(parent: Instance, from: Color3, to: Color3, rotation: number?): UIGradient
	local gradient = Instance.new("UIGradient")
	gradient.Color = ColorSequence.new(from, to)
	gradient.Rotation = rotation or 0
	gradient.Parent = parent
	return gradient
end

function HudKit.stroke(
	parent: Instance,
	color: Color3,
	thickness: number,
	transparency: number
): UIStroke
	local stroke = Instance.new("UIStroke")
	stroke.Color = color
	stroke.Thickness = thickness
	stroke.Transparency = transparency
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = parent
	return stroke
end

-- A finger or the primary mouse button going down: the two inputs a touch control and a drag handle answer to.
function HudKit.isPress(input: InputObject): boolean
	return input.UserInputType == Enum.UserInputType.Touch
		or input.UserInputType == Enum.UserInputType.MouseButton1
end

-- Make `button` hold `action` for as long as a finger or the mouse button is down on it, through the controls every
-- press shares (Input.start). The finger is the owner, so two fingers on one button release it when the last lifts
-- (Shared/HeldActions). Lifting ends the hold wherever the finger is by then: sliding off the button does not.
-- A press never counts while the layout editor is open (`host.isEditing`); `enabled` adds a reason of the widget's own.
function HudKit.bindControl(
	button: GuiButton,
	action: string,
	host: Host,
	enabled: (() -> boolean)?
): Binding
	local held: { [InputObject]: boolean } = {}
	local began = button.InputBegan:Connect(function(input: InputObject)
		-- No check for a hold already in `held`: a window that lost focus released every hold (Input.start) and may
		-- hand the same InputObject out again; pressing twice by one owner is a no-op in Shared/HeldActions.
		if not HudKit.isPress(input) or host.isEditing() or (enabled and not enabled()) then
			return
		end
		held[input] = true
		host.controls.press(action, input)
	end)
	local ended = UserInputService.InputEnded:Connect(function(input: InputObject)
		if held[input] then
			held[input] = nil
			host.controls.release(action, input)
		end
	end)
	local function releaseAll()
		for input in held do
			held[input] = nil
			host.controls.releaseOwner(input)
		end
	end
	-- Losing focus can swallow the InputEnded (alt-tab with a finger or the mouse down), and Input lets go of every
	-- hold then. Forget ours too, or the stale entry would swallow the next press of the same InputObject.
	local unfocused = UserInputService.WindowFocusReleased:Connect(releaseAll)
	return {
		releaseAll = releaseAll,
		destroy = function()
			releaseAll()
			began:Disconnect()
			ended:Disconnect()
			unfocused:Disconnect()
		end,
	}
end

-- The pixels the HUD's ScreenGui has: the camera's viewport less Roblox's own top bar and any other inset (the gui
-- keeps its default, inset-respecting space, so a pixel measured from the whole viewport would land below its bottom
-- edge). A placeholder before there is a camera, never zero.
function HudKit.viewport(): (number, number)
	local camera = workspace.CurrentCamera
	if camera then
		local topLeft, bottomRight = GuiService:GetGuiInset()
		return math.max(1, camera.ViewportSize.X - topLeft.X - bottomRight.X),
			math.max(1, camera.ViewportSize.Y - topLeft.Y - bottomRight.Y)
	end
	return 1920, 1080
end

return HudKit
