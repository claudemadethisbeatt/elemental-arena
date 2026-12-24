--!strict
--[[
	The card a name is written on (Shared/Config/Expression CARDS): a tinted sheet of paper with a drawing at its far end, made
	of plain frames. The tint is always pale enough for dark words, and the drawing keeps to the half where none are, so a card
	never makes anything harder to read (tests/Expression.spec).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Cosmetics = require(ReplicatedStorage.Shared.Cosmetics)
local HudKit = require("./HudKit")

local CardArt = {}

-- Bars in hundredths of the card: the middle across and down, the length across, the thickness down, degrees, and how much
-- of the paper shows through.
type Bar = { number }

local function many(count: number, make: (i: number) -> Bar): { Bar }
	local out: { Bar } = {}
	for i = 1, count do
		table.insert(out, make(i))
	end
	return out
end

local ART: { [string]: { Bar } } = {
	Plain = {},
	Ruled = many(4, function(i)
		return { 78, 10 + i * 16, 36, 3, 0, 0.55 }
	end),
	Waves = many(9, function(i)
		return { 56 + i * 5, 62 + (i % 2) * 14, 6.4, 7, if i % 2 == 0 then 28 else -28, 0.5 }
	end),
	Chevrons = many(8, function(i)
		local pair, hand = (i + 1) // 2, if i % 2 == 0 then 1 else -1
		return { 62 + pair * 8, 50 - 15 * hand, 9, 9, 45 * hand, 0.35 + pair * 0.1 }
	end),
	Petals = many(8, function(i)
		return { 60 + i * 11 % 38, 14 + i * 29 % 74, 3.4, 15, i * 47, 0.4 }
	end),
	Storm = {
		{ 72, 26, 11, 8, 60, 0.35 },
		{ 74, 50, 9, 8, -12, 0.35 },
		{ 77, 74, 11, 8, 60, 0.35 },
		{ 88, 20, 9, 6, 60, 0.55 },
		{ 90, 41, 7, 6, -12, 0.55 },
		{ 92, 62, 9, 6, 60, 0.55 },
	},
	Peaks = {
		{ 70, 72, 18, 9, -38, 0.5 },
		{ 81, 72, 18, 9, 38, 0.5 },
		{ 80, 60, 22, 9, -44, 0.35 },
		{ 93, 60, 22, 9, 44, 0.35 },
		{ 87, 88, 50, 4, 0, 0.35 },
	},
	Stars = {
		{ 64, 30, 2.4, 9, 45, 0.2 },
		{ 73, 58, 2.4, 9, 45, 0.2 },
		{ 82, 36, 3, 11, 45, 0.1 },
		{ 92, 66, 2.4, 9, 45, 0.2 },
		{ 68.5, 44, 10, 2, 20, 0.6 },
		{ 77.5, 47, 10, 2, -17, 0.6 },
		{ 87, 51, 11, 2, 21, 0.6 },
	},
	Fracture = {
		{ 84, 50, 30, 5, 62, 0.3 },
		{ 78, 38, 14, 4, -8, 0.4 },
		{ 91, 62, 14, 4, -20, 0.4 },
		{ 73, 24, 10, 3, 50, 0.5 },
		{ 95, 82, 10, 3, 40, 0.5 },
	},
	Sunburst = many(9, function(i)
		-- rising over the lower edge
		local angle = (i - 1) * 22.5
		local out, up = math.cos(math.rad(angle)), math.sin(math.rad(angle))
		return { 84 + 11 * out, 96 - 43 * up, 8, 7, -angle, 0.3 }
	end),
	Eternal = many(12, function(i)
		if i <= 4 then
			-- a double frame round the whole of it
			local far = if i <= 2 then 6 else 94
			return { 50, if i % 2 == 0 then far else (if far < 50 then 12 else 88), 97, 2.4, 0, 0.3 }
		end
		local angle = math.rad((i - 5) * 45)
		return { 84 + 5 * math.cos(angle), 50 + 21 * math.sin(angle), 6, 5, (i - 5) * 45, 0.15 }
	end),
}
CardArt.NAMES = table.freeze(ART)

-- Turns `frame`, which has what is written on it, into the card. Called again with another id it becomes that one. `faint`:
-- words run over the drawing too, so it is only breathed on.
function CardArt.dress(frame: GuiObject, id: string?, faint: boolean?)
	local item = Cosmetics.item("card", id or "Plain") or Cosmetics.list("card")[1]
	frame.BackgroundColor3 = Color3.fromHex(item.hex or "FFFFFF")
	local before = frame:FindFirstChild("Art")
	if before then
		before:Destroy()
	end
	local art = HudKit.frame(frame, "Art", UDim2.new(), UDim2.fromScale(1, 1))
	art.ClipsDescendants = true
	art.ZIndex = 0
	local ink = Color3.fromHex(item.ink or "D9C7AD")
	local bars: { Bar } = ART[item.id] or {}
	for i, bar in bars do
		local made = HudKit.frame(
			art,
			"Bar" .. i,
			UDim2.fromScale(bar[1] / 100, bar[2] / 100),
			UDim2.fromScale(bar[3] / 100, bar[4] / 100),
			ink,
			if faint then 0.6 + bar[6] * 0.4 else bar[6]
		)
		made.AnchorPoint = Vector2.new(0.5, 0.5)
		made.Rotation = bar[5]
	end
end

return table.freeze(CardArt)
