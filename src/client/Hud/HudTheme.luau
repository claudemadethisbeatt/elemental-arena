--!strict
--[[
	Visual building blocks for the HUD's bold anime-battlegrounds look. Presentation only: these functions create
	Instances under a parent the caller owns (the HUD's ScreenGui is destroyed as one piece on stop, so nothing here
	needs its own cleanup) and hold no state and no connections. Everything is procedural frames, gradients and
	strokes: no image assets.

	  panel     heavy plate: crimson-to-ember diagonal gradient fill, a 2.5 px beveled outer stroke, an inner gold
	            rim, a top highlight and bottom shadow, corner slash flares and a chevron cluster
	  keycap    chunky key plate with a dark 2 px outline, set a little askew by the caller
	  chip      the small top-left utility buttons
	  emblem    the level crest: a glowing diamond with the level number
	  tierPill  the NOVICE / SKY / DOMAIN server badge
]]

local HudTheme = {}

HudTheme.PLATE_TOP = Color3.fromHex("#6A1418")
HudTheme.PLATE_MID = Color3.fromHex("#2A0E10")
HudTheme.PLATE_BOTTOM = Color3.fromHex("#12080A")
HudTheme.EDGE = Color3.fromHex("#FF6A1A")
HudTheme.EDGE_SHADE = Color3.fromHex("#9A3A2C")
HudTheme.EMBER = Color3.fromHex("#FF6A1A")
HudTheme.GOLD = Color3.fromHex("#FFB627")
HudTheme.CRIMSON = Color3.fromHex("#D7263D")
HudTheme.INK = Color3.fromHex("#120C0E")
HudTheme.TEXT = Color3.fromHex("#F8FAFC")
HudTheme.MUTED = Color3.fromHex("#C9D1DE")
HudTheme.FIRE = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromHex("#FF2A14")),
	ColorSequenceKeypoint.new(0.55, Color3.fromHex("#FF7A00")),
	ColorSequenceKeypoint.new(1, Color3.fromHex("#FFD93D")),
})

local function frame(
	parent: Instance,
	name: string,
	position: UDim2,
	size: UDim2,
	color: Color3,
	transparency: number
): Frame
	local f = Instance.new("Frame")
	f.Name = name
	f.Position = position
	f.Size = size
	f.BackgroundColor3 = color
	f.BackgroundTransparency = transparency
	f.BorderSizePixel = 0
	f.Parent = parent
	return f
end

local function corner(parent: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = parent
end

local function stroke(
	parent: Instance,
	color: Color3,
	thickness: number,
	transparency: number
): UIStroke
	local s = Instance.new("UIStroke")
	s.Color = color
	s.Thickness = thickness
	s.Transparency = transparency
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = parent
	return s
end

-- A bar lying across a corner, centred on (x, y); clipped by the panel into a diagonal "flare"
local function slash(
	parent: Instance,
	x: UDim,
	y: UDim,
	length: number,
	thick: number,
	color: Color3,
	t: number
)
	local f = frame(
		parent,
		"Flare",
		UDim2.new(x.Scale, x.Offset, y.Scale, y.Offset),
		UDim2.fromOffset(length, thick),
		color,
		t
	)
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	f.Rotation = -45
end

export type PanelOptions = {
	name: string?,
	transparency: number?,
	accent: Color3?, -- flare colour (ember by default)
	radius: number?,
}

-- Returns the panel Frame and its outer UIStroke (the caller recolours it for ready / awakened states)
function HudTheme.panel(parent: Instance, o: PanelOptions?): (Frame, UIStroke)
	local opts: PanelOptions = o or {}
	local accent = opts.accent or HudTheme.EMBER
	local radius = opts.radius or 7
	local p = Instance.new("Frame")
	p.Name = opts.name or "Panel"
	p.Size = UDim2.fromScale(1, 1)
	p.BackgroundColor3 = Color3.new(1, 1, 1)
	p.BackgroundTransparency = opts.transparency or 0.04
	p.BorderSizePixel = 0
	p.ClipsDescendants = true
	p.Parent = parent
	local fill = Instance.new("UIGradient")
	fill.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, HudTheme.PLATE_TOP),
		ColorSequenceKeypoint.new(0.55, HudTheme.PLATE_MID),
		ColorSequenceKeypoint.new(1, HudTheme.PLATE_BOTTOM),
	})
	fill.Rotation = 25
	fill.Parent = p
	corner(p, radius)

	local outer = stroke(p, HudTheme.EDGE, 2.5, 0)
	local edge = Instance.new("UIGradient")
	edge.Color = ColorSequence.new(Color3.new(1, 1, 1), HudTheme.EDGE_SHADE)
	edge.Rotation = 90
	edge.Parent = outer

	-- Everything below sits at the default ZIndex and is created first, so the caller's labels draw on top.
	local rim = frame(
		p,
		"InnerRim",
		UDim2.fromOffset(3, 3),
		UDim2.new(1, -6, 1, -6),
		Color3.new(1, 1, 1),
		1
	)
	corner(rim, math.max(radius - 2, 2))
	stroke(rim, HudTheme.GOLD, 1, 0.6)
	frame(p, "Highlight", UDim2.fromOffset(0, 0), UDim2.new(1, 0, 0, 2), Color3.new(1, 1, 1), 0.72)
	local shadow =
		frame(p, "Shadow", UDim2.fromScale(0, 1), UDim2.new(1, 0, 0, 3), Color3.new(0, 0, 0), 0.45)
	shadow.AnchorPoint = Vector2.new(0, 1)

	slash(p, UDim.new(0, 5), UDim.new(0, 5), 46, 4, accent, 0.1)
	slash(p, UDim.new(0, 14), UDim.new(0, 14), 34, 2, HudTheme.GOLD, 0.35)
	slash(p, UDim.new(1, -5), UDim.new(1, -5), 46, 4, accent, 0.1)
	slash(p, UDim.new(1, -14), UDim.new(1, -14), 34, 2, HudTheme.GOLD, 0.35)
	for i = 0, 2 do
		local chevron = frame(
			p,
			"Chevron",
			UDim2.new(1, -16 - i * 6, 0, 5),
			UDim2.fromOffset(3, 12),
			HudTheme.GOLD,
			0.2 + 0.2 * i
		)
		chevron.Rotation = 25
	end
	return p, outer
end

-- Chunky key plate. The gradient only darkens the lower edge, so BackgroundColor3 can still be set freely.
function HudTheme.keycap(parent: Instance, text: string, size: number): TextLabel
	local k = Instance.new("TextLabel")
	k.Name = "KeyCap"
	k.Size = UDim2.fromOffset(size, size)
	k.BackgroundColor3 = HudTheme.EMBER
	k.Font = Enum.Font.GothamBlack
	k.TextSize = 13
	k.TextColor3 = HudTheme.INK
	k.Text = text
	k.BorderSizePixel = 0
	k.Parent = parent
	corner(k, 5)
	local bevel = Instance.new("UIGradient")
	bevel.Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromHex("#A89A9A"))
	bevel.Rotation = 90
	bevel.Parent = k
	stroke(k, Color3.fromHex("#1A0608"), 2, 0)
	return k
end

-- Small utility button (LAYOUT / PROFILE / TAGS / DUMMY)
function HudTheme.chip(button: TextButton, accent: Color3?)
	button.BackgroundColor3 = Color3.new(1, 1, 1)
	button.BackgroundTransparency = 0.08
	button.TextColor3 = accent or HudTheme.TEXT
	button.Font = Enum.Font.GothamBlack
	button.AutoButtonColor = false
	button.BorderSizePixel = 0
	local fill = Instance.new("UIGradient")
	fill.Color = ColorSequence.new(HudTheme.PLATE_TOP, HudTheme.PLATE_BOTTOM)
	fill.Rotation = 90
	fill.Parent = button
	corner(button, 4)
	local edge = stroke(button, HudTheme.EDGE, 1.5, 0.15)
	local tick = frame(
		button,
		"AccentTick",
		UDim2.new(0, 0, 1, -3),
		UDim2.new(1, 0, 0, 3),
		accent or HudTheme.EMBER,
		0.1
	)
	tick.ZIndex = button.ZIndex + 1
	button.MouseEnter:Connect(function()
		button.BackgroundTransparency = 0
		edge.Color = HudTheme.GOLD
		edge.Transparency = 0
	end)
	button.MouseLeave:Connect(function()
		button.BackgroundTransparency = 0.08
		edge.Color = HudTheme.EDGE
		edge.Transparency = 0.15
	end)
end

export type Emblem = { root: Frame, core: Frame, rim: UIStroke, halo: UIStroke, glyph: TextLabel }

-- The level crest: a diamond with a halo diamond behind it and the level number on top. The caller recolours
-- core / rim / halo from HudThemeModel.emblem and pulses halo.Transparency.
function HudTheme.emblem(parent: Instance, position: UDim2, size: number): Emblem
	local root =
		frame(parent, "Crest", position, UDim2.fromOffset(size, size), Color3.new(1, 1, 1), 1)
	local haloDiamond = frame(
		root,
		"Halo",
		UDim2.fromScale(0.5, 0.5),
		UDim2.fromOffset(size * 0.78, size * 0.78),
		Color3.new(1, 1, 1),
		1
	)
	haloDiamond.AnchorPoint = Vector2.new(0.5, 0.5)
	haloDiamond.Rotation = 45
	corner(haloDiamond, 4)
	local halo = stroke(haloDiamond, HudTheme.GOLD, 2, 0.4)

	local core = frame(
		root,
		"Core",
		UDim2.fromScale(0.5, 0.5),
		UDim2.fromOffset(size * 0.6, size * 0.6),
		HudTheme.GOLD,
		0
	)
	core.AnchorPoint = Vector2.new(0.5, 0.5)
	core.Rotation = 45
	corner(core, 4)
	local shade = Instance.new("UIGradient")
	shade.Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromHex("#8A6A6A"))
	shade.Rotation = 90
	shade.Parent = core
	local rim = stroke(core, HudTheme.EMBER, 2, 0)

	local glyph = Instance.new("TextLabel")
	glyph.Name = "Level"
	glyph.AnchorPoint = Vector2.new(0.5, 0.5)
	glyph.Position = UDim2.fromScale(0.5, 0.5)
	glyph.Size = UDim2.fromOffset(size, size * 0.5)
	glyph.BackgroundTransparency = 1
	glyph.Font = Enum.Font.GothamBlack
	glyph.TextSize = 11
	glyph.TextColor3 = HudTheme.INK
	glyph.Text = "1"
	glyph.ZIndex = 3
	glyph.Parent = root
	return { root = root, core = core, rim = rim, halo = halo, glyph = glyph }
end

export type TierPill = { frame: Frame, label: TextLabel, stroke: UIStroke }

-- Empty until set: call setTierPill with a HudThemeModel.TierBadge (or nil to hide it)
function HudTheme.tierPill(parent: Instance, position: UDim2, width: number): TierPill
	local pill =
		frame(parent, "ServerTierBadge", position, UDim2.fromOffset(width, 14), HudTheme.INK, 0)
	pill.Visible = false
	corner(pill, 3)
	local outline = stroke(pill, HudTheme.GOLD, 1.5, 0)
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBlack
	label.TextSize = 9
	label.Text = ""
	label.Parent = pill
	return { frame = pill, label = label, stroke = outline }
end

function HudTheme.setTierPill(
	pill: TierPill,
	badge: { label: string, hex: string, glowHex: string }?
)
	if not badge then
		pill.frame.Visible = false
		return
	end
	pill.frame.Visible = true
	pill.label.Text = badge.label
	pill.label.TextColor3 = Color3.fromHex(badge.hex)
	pill.stroke.Color = Color3.fromHex(badge.glowHex)
end

return HudTheme
