--!strict
--[[
	One small white tag over a place in the world, with how far it is: where a lesson is held. It is gone when one is there, and
	where it is behind the player or off the screen it waits at the edge.
]]

local GuiService = game:GetService("GuiService")

local HudKit = require("../Hud/HudKit")
local Palette = require("../Hud/Palette")

export type Marker = {
	point: (at: Vector3, name: string, far: number) -> (),
	hide: () -> (),
}

local Marker = {}

local NEAR = 14 -- studs: nobody who stands there has to be told
local SIZE = Vector2.new(150, 26)
local EDGE = 12 -- pixels

function Marker.new(screen: ScreenGui): Marker
	local tag = HudKit.sheet(screen, "LessonMarker", UDim2.new(), UDim2.fromOffset(SIZE.X, SIZE.Y))
	tag.AnchorPoint = Vector2.new(0.5, 0.5)
	tag.Visible = false
	local text = HudKit.label(
		tag,
		"Text",
		"",
		12,
		Palette.PAPER.TEXT,
		UDim2.new(),
		UDim2.fromScale(1, 1),
		Enum.TextXAlignment.Center,
		HudKit.STRONG
	)
	return {
		hide = function()
			tag.Visible = false
		end,
		point = function(at, name, far)
			local camera = workspace.CurrentCamera
			if not camera or far < NEAR then
				tag.Visible = false
				return
			end
			local view = camera.ViewportSize
			local bar = GuiService:GetGuiInset().Y -- the screen this is on begins under Roblox's own bar
			local seen = camera.CFrame:PointToObjectSpace(at)
			local tall = math.tan(math.rad(camera.FieldOfView) / 2)
			local depth = math.max(0.1, math.abs(seen.Z))
			local x = seen.X / (depth * tall * view.X / view.Y)
			local y = seen.Y / (depth * tall)
			if seen.Z >= 0 then
				-- behind: at the side one has to turn to
				x, y = if seen.X >= 0 then 2 else -2, 0
			end
			local halfX, halfY = SIZE.X / 2 + EDGE, SIZE.Y / 2 + EDGE
			tag.Position = UDim2.fromOffset(
				math.clamp((x + 1) / 2 * view.X, halfX, view.X - halfX),
				-- clear of the compass above and the bars below
				math.clamp((1 - y) / 2 * view.Y - bar, 60 + halfY, view.Y * 0.7)
			)
			text.Text = string.format("%s   %d m", name, math.floor(far + 0.5))
			tag.Visible = true
		end,
	}
end

return Marker
