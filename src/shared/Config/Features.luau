--!strict
--[[
	Switches for work that is not in the approved roadmap phase (AGENTS.md: "Do not start work from a later
	phase than the current one without human approval"). Each flag turns a whole system off on the server and
	the client: with it false the system registers no handler, builds no UI and draws nothing. Data only.

	  startMenu    the start menu and its PLAY button (client), which sends the SkyDropRequest
	  skyDrop      the sky-drop spawn dive, its landing blast and the Studio level preview (server and client)
	  levels       PlayerLevel scaling of the visuals (aura, halos, blast size) and the Studio debug level setter
	  profiles     saved progression and settings (Server/ProfileService, Config/Persistence)
	  world        the valley: its builder, reactive scenery, shrines, treasures and fast travel (Server/World)
	  serverGate   level-gated servers (ServerGateService). OFF: on a live place it moves or kicks players, so
	               a human turns it on per place once the place ids exist (Config/ServerTiers)

	Studio-only tools are separate and always gated by RunService:IsStudio() as well.
]]

return table.freeze({
	startMenu = true,
	skyDrop = true,
	levels = true,
	profiles = true,
	world = true,
	serverGate = false,
})
