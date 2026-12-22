--!strict
--[[
	Who may run the server's operator commands (/tornado). The ONLY list: nothing else in the game grants them, not Studio,
	not a group, not the experience's creator. It lives on the server, so no client ever sees it.

	[CONFIRM] Both ids are placeholders. 0 is nobody, so until a human fills them in the command is refused to everyone.
	A UserId is the number in a profile's address: roblox.com/users/<UserId>/profile.
]]

local AdminConfig = {}

AdminConfig.REPO_OWNER_USER_ID = 0 -- [CONFIRM] the repository owner's Roblox UserId
AdminConfig.DEVELOPER_1_USER_ID = 0 -- [CONFIRM] Developer 1's Roblox UserId

local allowed: { [number]: boolean } = {}
for _, id in { AdminConfig.REPO_OWNER_USER_ID, AdminConfig.DEVELOPER_1_USER_ID } do
	if id > 0 then
		allowed[id] = true
	end
end

function AdminConfig.isOperator(userId: number): boolean
	return allowed[userId] == true
end

return table.freeze(AdminConfig)
