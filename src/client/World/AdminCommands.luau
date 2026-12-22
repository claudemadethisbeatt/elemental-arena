--!strict
--[[
	The chat words an operator may type: /tornado, /tornado stop, /tornado duels. They are registered only for somebody the
	server has marked (the Player attribute Operator), and only carry the words there: the server checks who sent them
	against its own list every time (Server/AdminService). Setting the attribute by hand gives a command that is refused.
]]

local Players = game:GetService("Players")
local TextChatService = game:GetService("TextChatService")

local Requests = require("../Requests")

local AdminCommands = {}

local OPTIONS = { [""] = "start", stop = "stop", duels = "duels" }
local command: TextChatCommand? = nil

-- "/tornado  Stop " -> "stop"; nil for words that mean nothing.
function AdminCommands.option(text: string): string?
	local word = string.match(string.lower(text), "^/tornado%s*(%a*)%s*$")
	return if word then OPTIONS[word] else nil
end

local function refresh()
	local wanted = Players.LocalPlayer:GetAttribute("Operator") == true
	if wanted and command == nil then
		local made = Instance.new("TextChatCommand")
		made.Name = "OperatorTornado"
		made.PrimaryAlias = "/tornado"
		made.Triggered:Connect(function(_, text)
			local option = AdminCommands.option(text)
			if option then
				Requests.fire("AdminRequest", { command = "tornado", option = option })
			end
		end)
		made.Parent = TextChatService
		command = made
	elseif not wanted and command then
		command:Destroy()
		command = nil
	end
end

function AdminCommands.start()
	Players.LocalPlayer:GetAttributeChangedSignal("Operator"):Connect(refresh)
	refresh()
end

return AdminCommands
