--!strict
--[[
	Hairstyles anybody may wear in place of their class's own, as rows of Config/Personas ("Head Shape | size | place and turn
	| paint | what else"). They are painted with the persona's own hair colours, so a class is still told by them. Nothing
	here reaches down over an eye or stands wider than the shoulders (tests/Expression.spec).

	The ids are items of Config/Expression HAIRS and are saved in profiles: never rename or reuse one.
]]

local CAP = "Head Block | 1.27 0.42 1.24 | 0 0.46 0.05 | hair"
local NAPE = "Head Block | 1.22 0.7 0.36 | 0 0.02 0.5 | hair"
-- a fringe that stays above the brows
local FRINGE = "2 Head Block | 0.42 0.24 0.1 | 0.24 0.43 -0.63 0 0 -10 | hair"
local LOCK = "Head Block | 0.26 0.28 0.1 | -0.04 0.43 -0.65 0 0 12 | hairLight"

local Hairs: { [string]: { string } } = {
	Cropped = {
		"Head Block | 1.26 0.3 1.22 | 0 0.5 0.03 | hair",
		"Head Block | 1.22 0.48 0.3 | 0 0.14 0.5 | hair",
		"2 Head Block | 0.08 0.36 0.6 | 0.62 0.2 0.05 | hairLight",
		"Head Block | 1.1 0.12 0.1 | 0 0.42 -0.62 | hairLight",
	},
	Swept = {
		CAP,
		NAPE,
		"Head Wedge | 0.7 0.5 1.2 | 0.26 0.78 0.02 -8 180 10 | hair",
		"Head Wedge | 0.44 0.44 1.1 | -0.34 0.74 0.02 -8 180 16 | hairLight",
		"Head Block | 0.6 0.2 0.1 | -0.24 0.44 -0.63 0 0 18 | hair",
		"2 Head Block | 0.12 0.5 0.4 | 0.63 0.12 0.1 | hair",
	},
	Tied = {
		CAP,
		NAPE,
		FRINGE,
		LOCK,
		"2 Head Block | 0.1 0.5 0.2 | 0.63 0.06 -0.3 4 | hair",
		"Head Block | 0.28 0.2 0.28 | 0 0.66 0.62 35 | wear",
		"Head Wedge | 0.42 1.4 0.34 | 0 -0.02 0.98 190 | hair | tail",
		"Head Wedge | 0.26 1.1 0.22 | 0.12 0.06 1.06 196 0 -6 | hairLight | tail",
	},
	Cloud = {
		"Head Block | 1.24 0.34 1.2 | 0 0.44 0.05 | hair",
		"Head Ball | 1 1 1 | 0 0.76 0.06 | hair",
		"2 Head Ball | 0.82 0.82 0.82 | 0.46 0.52 0.12 | hair",
		"2 Head Ball | 0.56 0.56 0.56 | 0.34 0.74 -0.34 | hairLight",
		"Head Ball | 1.1 1.1 1.1 | 0 0.34 0.46 | hair",
		"2 Head Ball | 0.56 0.56 0.56 | 0.52 0.04 0.4 | hairLight",
	},
	Twin = {
		CAP,
		NAPE,
		FRINGE,
		LOCK,
		"2 Head Block | 0.22 0.28 0.28 | 0.66 0.5 0.12 | wear",
		"2 Head Wedge | 0.34 1.5 0.34 | 0.84 -0.24 0.16 180 0 -10 | hair | tail",
		"2 Head Wedge | 0.2 1.1 0.22 | 0.94 -0.1 0.22 180 0 -14 | hairLight | tail",
	},
	Braid = {
		CAP,
		NAPE,
		FRINGE,
		"2 Head Block | 0.14 0.7 0.2 | 0.62 -0.02 -0.36 0 0 2 | hairLight",
		"Head Block | 0.4 0.16 0.34 | 0 -0.12 0.74 | wear",
		"Head Block | 0.34 1.7 0.28 | 0 -0.95 0.8 -6 | hair | tail",
		"Head Block | 0.18 1.5 0.3 | 0 -0.86 0.85 -6 | hairLight | tail",
	},
	Mane = {
		CAP,
		NAPE,
		FRINGE,
		"Head Wedge | 0.5 1.1 0.5 | 0 0.96 0.02 14 | hairLight",
		"2 Head Wedge | 0.4 1 0.5 | 0.34 0.86 0.1 20 0 -18 | hair",
		"2 Head Wedge | 0.42 1.2 0.5 | 0.54 0.4 0.4 64 0 -40 | hair",
		"Head Wedge | 0.6 1.4 0.5 | 0 0.3 0.8 100 | hair",
		"2 Head Wedge | 0.4 1.2 0.4 | 0.3 -0.2 0.78 130 0 -14 | hairLight",
	},
	River = {
		CAP,
		"Head Block | 1.24 1.2 0.34 | 0 -0.14 0.52 | hair",
		"2 Head Block | 0.48 0.2 0.09 | 0.32 0.43 -0.64 0 0 -14 | hair",
		"2 Head Block | 0.18 1.5 0.3 | 0.62 -0.32 -0.3 0 0 2 | hair",
		"Head Block | 1.2 2.1 0.16 | 0 -1.3 0.7 -5 | hair | tail",
		"2 Head Block | 0.3 2 0.1 | 0.4 -1.36 0.83 -7 | hairLight | tail",
	},
	Crest = {
		"Head Block | 1.24 0.26 1.2 | 0 0.44 0.04 | hair",
		"Head Block | 1.18 0.4 0.3 | 0 0.2 0.5 | hair",
		"Head Wedge | 0.3 0.9 0.6 | 0 0.94 -0.3 -8 | hairLight",
		"Head Wedge | 0.32 1 0.6 | 0 0.98 0.08 14 | hair",
		"Head Wedge | 0.3 0.95 0.56 | 0 0.72 0.5 48 | hairLight",
		"Head Wedge | 0.28 0.9 0.5 | 0 0.24 0.78 86 | hair",
	},
	Wreath = {
		CAP,
		"Head Block | 1.22 0.96 0.36 | 0 -0.1 0.5 | hair",
		"Head Block | 1.3 0.2 0.2 | 0 0.58 -0.54 | hairLight",
		"2 Head Block | 0.22 0.2 1.1 | 0.56 0.6 0.02 | hairLight",
		"Head Block | 1.3 0.22 0.22 | 0 0.58 0.6 | hairLight",
		"2 Head Ball | 0.26 0.26 0.26 | 0.5 0.62 0.54 | wear",
		"2 Head Block | 0.12 0.9 0.2 | 0.62 -0.1 -0.34 | hair",
		"Head Block | 0.9 1.5 0.14 | 0 -1 0.7 -5 | hair | tail",
	},
}
for _, rows in Hairs do
	table.freeze(rows)
end

return table.freeze(Hairs)
