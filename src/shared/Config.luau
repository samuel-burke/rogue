--!strict
-- Numbers from the game plan. Tune the game here.

local Workspace = game:GetService("Workspace")

-- Test builds skip most of the waiting between rounds. Only
-- test.project.json turns this on, so the real game is never affected.
local isFast = Workspace:GetAttribute("FastTest") == true
local function wait(normal: number, fast: number): number
	return if isFast then fast else normal
end

export type Station = { name: string, position: Vector3, turn: number, color: Color3 }

local STATIONS: { Station } = {
	{ name = "POWER", position = Vector3.new(-16, 3, 7.5), turn = 0.16, color = Color3.fromRGB(255, 150, 40) },
	{ name = "WATER", position = Vector3.new(-25, 3, -11), turn = 0.35, color = Color3.fromRGB(40, 205, 205) },
	{ name = "FOOD", position = Vector3.new(16, 3, 7.5), turn = -0.16, color = Color3.fromRGB(110, 235, 150) },
	{ name = "AVIATION", position = Vector3.new(25, 3, -11), turn = -0.35, color = Color3.fromRGB(190, 150, 255) },
	{ name = "SILOS", position = Vector3.new(0, 3, -25), turn = 0, color = Color3.fromRGB(205, 212, 222) },
}

return table.freeze({
	-- Between two days, unless everybody is ready sooner.
	BreakSeconds = wait(30, 3),
	-- The opening of a new game (server/Opening.luau): command talks, then one easy
	-- console, then the first day. No part of the talking lasts longer than this.
	BriefingMostSeconds = wait(30, 1),
	-- The easy console's clock. Running out costs nothing.
	FirstJobSeconds = wait(60, 3),
	-- To pick a reward after a win.
	OfferSeconds = wait(22, 8),
	-- How long the picture and the cards at the end of a day stay up.
	ResultSeconds = wait(16, 3),
	-- About how long the climb to orbit takes after the countdown.
	ClimbSeconds = 30,
	-- The base on three levels (shared/Base.luau). Turn on in the same change that
	-- builds the rooms: the consoles stand where Base says. Off, it is one hall with
	-- two rooms beside it.
	BiggerBase = true,
	-- The country around the base (shared/MapPlan.luau, docs/MAP.md): a town, a
	-- river, woods, hills, and two ways to every hideout. Off, the outside is as it
	-- was. A place file can turn it on by itself with WideMap on Workspace.
	WideMap = Workspace:GetAttribute("WideMap") == true,
	-- True brings back the lot with one of every vehicle, to try them (server/TestLot.luau).
	-- The garage where each player takes their own (server/Garage.luau) is not there then.
	TestLot = false,

	-- EON's hold on the road (shared/RoadTrapRules.luau): barriers, a truck with nobody in it,
	-- lamps and signs that turn on a car it is after, and poles to bring down on what flies
	-- behind. Only on the wide map. Off, the roads are as they were.
	RoadTraps = true,
	-- And its walkers that step out in front of the car (shared/RoadWalkerRules.luau).
	RoadWalkers = true,
	Downed = true, -- who is killed is out for the day, unless somebody gets them up (server/Downed.luau)
	Horde = true, -- machines come in waves (server/Horde.luau)
	Outposts = true, -- EON's masts in the open country, under guard (server/Outposts.luau)

	-- Room size in studs. Y is up.
	RoomSize = Vector3.new(84, 26, 68),
	Stations = STATIONS,
	TablePosition = Vector3.new(0, 3, -4),
	TableUseDistance = 10,
	ConsoleUseDistance = 14, -- of the console in the ship
	RoofPanelPosition = Vector3.new(8, 30, 0),
	CorePanelPosition = Vector3.new(68, 3, -14), -- the main switch's, in the server room
	CorePanelUseDistance = 10,
	LadderPosition = Vector3.new(33, 0, 20),
})
