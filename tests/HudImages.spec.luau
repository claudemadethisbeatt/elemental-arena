--!strict

local HudIcons = require("../src/client/Hud/HudIcons")
local HudImages = require("../src/shared/Config/HudImages")
local TestKit = require("./TestKit")

local suite: TestKit.Suite = {}

-- What is wrong with an entry of HudImages, or nil.
local function problem(id: string, image: string): string?
	if not HudIcons.has(id) then
		return "no icon named " .. id
	end
	if not string.match(image, "^rbxassetid://%d+$") then
		return id .. ": not an uploaded asset id"
	end
	return nil
end

suite["every image is an asset id for a known icon"] = function()
	for id, image in HudImages.images do
		TestKit.equal(problem(id, image), nil)
	end
end

suite["the check refuses a bad entry"] = function()
	TestKit.equal(problem("IgnitionFist", "rbxassetid://123"), nil, "a good one")
	for _, image in { "", "123", "rbxassetid://", "rbxassetid://12a", "https://example.com/a.png" } do
		TestKit.truthy(problem("IgnitionFist", image), "refused: " .. image)
	end
	TestKit.truthy(problem("NoSuchIcon", "rbxassetid://123"), "an id nothing draws")
end

return suite
