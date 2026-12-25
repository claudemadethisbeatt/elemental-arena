--!strict
--[[
	What the lands of the valley are to each class: where it is at home, and where it is at odds. At home a charge gathers
	faster (Config/Energy.homeChargeFactor; Server/HomeGround decides it). Everything else about it is for the eye
	(Client/World/Affinities). A land that is not listed is all one to the class. Every class has three homes. Provisional.
]]

export type Feeling = "Home" | "Odds"

local LANDS: { [string]: { [string]: Feeling } } = {
	InfernoBrawler = {
		Caldera = "Home",
		Dunes = "Home",
		Flats = "Home",
		Frost = "Odds",
		Mere = "Odds",
		Cascades = "Odds",
	},
	VoltHerald = {
		Skybreak = "Home",
		Moor = "Home",
		Flats = "Home",
		Fen = "Odds",
		Mere = "Odds",
		Hollow = "Odds",
	},
	RimeWarden = {
		Frost = "Home",
		Mere = "Home",
		Cascades = "Home",
		Caldera = "Odds",
		Dunes = "Odds",
	},
	DawnTemplar = {
		Shrine = "Home",
		Vale = "Home",
		Dunes = "Home",
		Hollow = "Odds",
		Cavern = "Odds",
		Fen = "Odds",
	},
}
for _, lands in LANDS do
	table.freeze(lands)
end

local Homelands = {}

-- How a land is to a class, or nil when it is all one to them.
function Homelands.feeling(classId: unknown, biome: string): Feeling?
	local own = if type(classId) == "string" then LANDS[classId] else nil
	return if own then own[biome] else nil
end

return table.freeze(Homelands)
