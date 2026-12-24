--!strict
--[[
	The way to the highest graphics preset, pure: a button and three sheets, one after the other. The preset is chosen by
	the last answer and by nothing else. An answer to another step than the one that is open is ignored, a cancel at any
	step ends it and leaves everything as it was, and a gate that was passed opens once (`spend`).

	The words are here and not in the interface, so that tests/QualityGate.spec reads what a player reads.
]]

export type Step = { title: string, body: string, confirm: string }
export type Gate = { step: number } -- 0 closed, 1 to #STEPS open, PASSED when every sheet was answered

local QualityGate = {}

QualityGate.TRIGGER = "Switch to 100%"
QualityGate.CANCEL = "Cancel"
QualityGate.STEPS = table.freeze({
	table.freeze({
		title = "Confirmation",
		body = "“100% computer” turns everything up to the most this game can draw: the finest shadows, "
			.. "layered atmosphere, dense ground cover and leaves, and the largest effect pools.",
		confirm = "YES",
	}),
	table.freeze({
		title = "Confirmation",
		body = "It is built to push a dedicated desktop graphics card to 100%. Laptops, integrated graphics "
			.. "and older computers will lose a lot of frames, run hot and turn their fans up.",
		confirm = "ACCEPT",
	}),
	table.freeze({
		title = "Final Warning",
		body = "This is the last step. The auto-FPS guard will not lower this preset for you. You can leave it "
			.. "at any time here in the graphics settings.",
		confirm = "I AM SURE",
	}),
}) :: { Step }

local PASSED = #QualityGate.STEPS + 1

function QualityGate.new(): Gate
	return { step = 0 }
end

-- The trigger was pressed. It always begins at the first sheet, however far an earlier try came.
function QualityGate.begin(gate: Gate)
	gate.step = 1
end

-- The sheet that is open, or nil.
function QualityGate.sheet(gate: Gate): Step?
	return QualityGate.STEPS[gate.step]
end

-- The confirm button of sheet `step` was pressed. True when that was the last one.
function QualityGate.confirm(gate: Gate, step: number): boolean
	if step ~= gate.step or QualityGate.STEPS[step] == nil then
		return false
	end
	gate.step += 1
	return gate.step == PASSED
end

function QualityGate.cancel(gate: Gate)
	gate.step = 0
end

-- True once for a gate that was passed; it is closed afterwards.
function QualityGate.spend(gate: Gate): boolean
	local passed = gate.step == PASSED
	gate.step = 0
	return passed
end

return table.freeze(QualityGate)
