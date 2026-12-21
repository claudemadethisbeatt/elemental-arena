--!strict
--[[
	What an action's plate shows and whether pressing it is worth asking, pure. It reads only what the server published
	(ready times in server time, energy, stamina), so the HUD never shows a cooldown the server does not have and never
	holds back a press the server would take. The server still decides.
]]

export type View = {
	state: "Ready" | "Cooling" | "Poor" | "Locked",
	-- 1 just used, 0 ready
	fraction: number,
	label: string,
}

local SlotModel = {}

-- Asking a little early is right: the request takes time to arrive, and the server refuses what is too soon.
SlotModel.LENIENCE_SECONDS = 0.06

local function isFinite(value: unknown): boolean
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

-- Seconds until `readyAt` (server time); 0 when it is past, absent or junk.
function SlotModel.remaining(readyAt: unknown, serverNow: number): number
	return if isFinite(readyAt) then math.max(0, (readyAt :: number) - serverNow) else 0
end

function SlotModel.view(
	readyAt: unknown,
	cooldown: number,
	serverNow: number,
	affordable: boolean,
	locked: boolean?
): View
	if locked then
		return { state = "Locked", fraction = 0, label = "" }
	end
	local left = SlotModel.remaining(readyAt, serverNow)
	if left > 0 then
		return {
			state = "Cooling",
			fraction = if cooldown > 0 then math.clamp(left / cooldown, 0, 1) else 0,
			label = if left >= 1
				then tostring(math.ceil(left - 0.05))
				else string.format("%.1f", math.max(0.1, left)),
		}
	end
	return { state = if affordable then "Ready" else "Poor", fraction = 0, label = "" }
end

-- Is a press worth sending now?
function SlotModel.canAsk(readyAt: unknown, serverNow: number, affordable: boolean): boolean
	return affordable and SlotModel.remaining(readyAt, serverNow) <= SlotModel.LENIENCE_SECONDS
end

-- A key's name as a plate shows it.
local SHORT: { [string]: string } = {
	MouseButton1 = "LMB",
	MouseButton2 = "RMB",
	MouseButton3 = "MMB",
	LeftShift = "SHIFT",
	RightShift = "RSHIFT",
	LeftControl = "CTRL",
	RightControl = "RCTRL",
	LeftAlt = "ALT",
	Space = "SPACE",
	Zero = "0",
	One = "1",
	Two = "2",
	Three = "3",
	Four = "4",
	Five = "5",
	Six = "6",
	Seven = "7",
	Eight = "8",
	Nine = "9",
}

function SlotModel.keyName(code: string?): string
	if code == nil then
		return ""
	end
	return SHORT[code] or string.upper(string.sub(code, 1, 7))
end

return table.freeze(SlotModel)
