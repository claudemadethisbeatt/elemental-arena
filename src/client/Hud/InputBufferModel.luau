--!strict
--[[
	Pure combat input buffer (~0.12 s window) for Dash and Ability1..3.
	Zero Roblox APIs, clock-injected (`now`), safe to require under Lune.
]]

export type InputBuffer = {
	action: string?,
	expiresAt: number,
	windowSeconds: number,
}

local DEFAULT_WINDOW_SECONDS = 0.12

local InputBufferModel = {}

InputBufferModel.DEFAULT_WINDOW_SECONDS = DEFAULT_WINDOW_SECONDS

local function isFinite(value: unknown): boolean
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

function InputBufferModel.new(windowSeconds: number?): InputBuffer
	local win = if isFinite(windowSeconds) and (windowSeconds :: number) > 0
		then windowSeconds :: number
		else DEFAULT_WINDOW_SECONDS
	return {
		action = nil,
		expiresAt = 0,
		windowSeconds = win,
	}
end

function InputBufferModel.queue(buf: InputBuffer, action: string, now: number)
	if not isFinite(now) then
		return
	end
	buf.action = action
	buf.expiresAt = now + buf.windowSeconds
end

function InputBufferModel.peek(buf: InputBuffer, now: number): string?
	if buf.action == nil or not isFinite(now) then
		return nil
	end
	if now > buf.expiresAt then
		buf.action = nil
		buf.expiresAt = 0
		return nil
	end
	return buf.action
end

function InputBufferModel.consume(buf: InputBuffer, now: number): string?
	local act = InputBufferModel.peek(buf, now)
	if act ~= nil then
		buf.action = nil
		buf.expiresAt = 0
	end
	return act
end

function InputBufferModel.clear(buf: InputBuffer)
	buf.action = nil
	buf.expiresAt = 0
end

return table.freeze(InputBufferModel)
