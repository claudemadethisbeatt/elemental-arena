--!strict
--[[
	Pure rules for the start menu: which input mode it opens in, whether a mode can be picked, the one-shot
	PLAY lock and the layout scale. No Roblox APIs, so Lune tests it.
]]

export type Mode = "Desktop" | "Mobile"

export type Launch = { claimed: boolean }

local StartMenuModel = {}

-- touchOnly: a touch device with no keyboard, which is always Mobile. saved: the InputMode attribute from an
-- earlier pick this session, honoured on devices that can choose. Anything else opens on Desktop.
function StartMenuModel.initialMode(touchOnly: boolean, saved: unknown): Mode
	if touchOnly then
		return "Mobile"
	end
	if saved == "Mobile" then
		return "Mobile"
	end
	return "Desktop"
end

function StartMenuModel.canPick(touchOnly: boolean, mode: unknown): boolean
	if mode == "Mobile" then
		return true
	end
	return mode == "Desktop" and not touchOnly
end

function StartMenuModel.newLaunch(): Launch
	return { claimed = false }
end

-- true exactly once: the first PLAY press launches, every later press (double click, tap and click) is dropped
function StartMenuModel.claim(launch: Launch): boolean
	if launch.claimed then
		return false
	end
	launch.claimed = true
	return true
end

function StartMenuModel.viewScale(viewportWidth: number, viewportHeight: number): number
	local w = if viewportWidth == viewportWidth and viewportWidth > 0 then viewportWidth else 1280
	local h = if viewportHeight == viewportHeight and viewportHeight > 0
		then viewportHeight
		else 720
	return math.clamp(math.min(w / 1280, h / 720), 0.55, 1.25)
end

return StartMenuModel
