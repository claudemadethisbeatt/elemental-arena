--!strict
--[[
	Every duel on this server, as the server last told it (DuelChanged), and who is in which. The scoreboard, the shots, the
	arena's edge, the crowd and the board all ask here. It decides nothing.
]]

local Players = game:GetService("Players")

export type Card = {
	id: number,
	name: string,
	classId: string?,
	title: string?,
	level: number?,
	streak: number,
}
export type Duel = {
	id: number,
	arena: string,
	x: number,
	y: number,
	z: number,
	radius: number,
	a: Card,
	b: Card,
	winsA: number,
	winsB: number,
	rivalA: number,
	rivalB: number,
	phase: string,
	round: number,
	winner: number?,
	how: string?,
	readyA: boolean,
	readyB: boolean,
	endsAt: number?,
	suddenAt: number?,
}
export type State = { duels: { Duel }, waiting: number }

local DuelState = {}

local state: State = { duels = {}, waiting = 0 }
local listeners: { (state: State) -> () } = {}
local phases: { [number]: string } = {}
local phaseListeners: { (duel: Duel, before: string?) -> () } = {}

function DuelState.get(): State
	return state
end

function DuelState.onChanged(listener: (state: State) -> ())
	table.insert(listeners, listener)
end

-- Hear each duel enter each phase once, with the phase before it (nil for one just heard of).
function DuelState.onPhase(listener: (duel: Duel, before: string?) -> ())
	table.insert(phaseListeners, listener)
end

function DuelState.of(id: number): Duel?
	for _, duel in state.duels do
		if duel.a.id == id or duel.b.id == id then
			return duel
		end
	end
	return nil
end

function DuelState.byId(id: number): Duel?
	for _, duel in state.duels do
		if duel.id == id then
			return duel
		end
	end
	return nil
end

function DuelState.mine(): Duel?
	return DuelState.of(Players.LocalPlayer.UserId)
end

function DuelState.receive(payload: any)
	if type(payload.duels) ~= "table" then
		return
	end
	state = payload
	local seen: { [number]: boolean } = {}
	for _, duel in state.duels do
		seen[duel.id] = true
		local key = duel.phase .. duel.round
		local before = phases[duel.id]
		if before ~= key then
			phases[duel.id] = key
			for _, listener in phaseListeners do
				task.spawn(listener, duel, before)
			end
		end
	end
	for id in phases do
		if not seen[id] then
			phases[id] = nil
		end
	end
	for _, listener in listeners do
		task.spawn(listener, state)
	end
end

return DuelState
