--!strict
--[[
	Who may run the server's operator commands (/tornado). The ONLY list: nothing else in the game grants them, not Studio,
	not a group, not the experience's creator. It lives on the server, so no client ever sees it.

	Both ids were given by a human. 0 is nobody: set one to 0 to take the command away from that person.
	A UserId is the number in a profile's address: roblox.com/users/<UserId>/profile.
]]

local AdminConfig = {}

AdminConfig.REPO_OWNER_USER_ID = 440694459
AdminConfig.DEVELOPER_1_USER_ID = 4544227041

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
