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
	QuietSeconds = wait(12, 2),
	-- Between two rounds, unless everybody is ready sooner.
	BreakSeconds = wait(30, 3),
	-- The opening of a new game (server/Opening.luau) stands in for the first
	-- quiet: command talks, then one easy console, then it all breaks. No part of
	-- the talking lasts longer than the first number.
	BriefingMostSeconds = wait(30, 1),
	-- The easy console's clock. Running out costs nothing.
	FirstJobSeconds = wait(60, 3),
	-- The first real strike, counted from the easy one. Later if that one takes
	-- longer. Not under AssaultFirstSeconds + 6, when an assault's strikes start.
	FirstStrikeSeconds = wait(30, 11),
	-- To pick a reward after a win.
	OfferSeconds = wait(22, 8),
	OrderSeconds = wait(60, 12),
	OrderResultSeconds = wait(7, 1),
	-- EON hits the whole base at once. After this long comes one last wave.
	AssaultSeconds = wait(150, 90),
	AssaultFirstSeconds = 5,
	-- FOOD and AVIATION fight back like POWER, WATER and SILOS: a game of their
	-- own, a quick way to give them up, and trouble while EON holds them
	-- (server/Crisis.luau). Turn off to go back to three systems.
	FiveSystems = true,
	-- The base on three levels (shared/Base.luau). Turn on in the same change that
	-- builds the rooms: EON then goes for a few areas at a time, by the size of
	-- the crew, and the consoles stand where Base says. Off, nothing changes.
	BiggerBase = false,
	-- The country around the base (shared/MapPlan.luau, docs/MAP.md): a town, a
	-- river, woods, hills, and two ways to every hideout. Off, the outside is as it
	-- was. A place file can turn it on by itself with WideMap on Workspace.
	WideMap = Workspace:GetAttribute("WideMap") == true,
	-- The assault is lost once EON holds this many systems, any of them. With
	-- three systems that was all of them. With five it stays at three, so two
	-- more systems mean more to defend, not a softer loss rule.
	SystemsToLose = 3,
	-- What a lost strike costs, out of 100.
	StrikeDamage = 25,
	ShockDamage = 34,
	-- The button at the table only freezes EON for a moment, and each time in a
	-- round it breaks out sooner.
	StallSeconds = { 20, 14, 9, 6 },
	StallRestSeconds = 35,
	-- Finding EON is half of it. Then it has to be shut out by hand.
	ShutOutSeconds = 45,
	-- Inside a case, one strike at a time, this far apart. Losing it costs time.
	CaseStrikeGap = 50,
	CaseStrikeGapAlone = 80,
	CaseStrikePenaltySeconds = 20,
	-- Time to solve a case. The lights and music build over the last minute.
	AttackSeconds = 240,
	-- Balance.luau stretches or shrinks this to suit the team.
	ShortestAttackSeconds = 150,
	-- The clue hunt over five stations is only for a crew this big.
	CaseMinPlayers = 3,
	-- What each system that is still dead costs the base at the start of a fight.
	DeadSystemCost = 8,
	-- A dead station stays dead until somebody starts it by hand. In a case its
	-- screens still show for part of each cycle, so the case can be read.
	BrokenCycleSeconds = 9,
	BrokenShowSeconds = 3.5,
	ResultSeconds = wait(16, 3),
	-- Solve this many cases to open the server room. Lose this many and the
	-- AI wins.
	WinsNeeded = 4,
	LossesAllowed = 3,
	FinaleSeconds = 180,
	-- After a win, the time to reach the rocket before it leaves.
	LaunchSeconds = wait(75, 30),
	-- The satellite. It needs a crew in orbit and someone at the base.
	SatelliteSeconds = 360,
	SatelliteMinPlayers = 2,
	SatellitePenaltySeconds = 60,
	SatelliteMaxMistakes = 2,
	-- The one try with the drive.
	TrapSeconds = 300,
	ConsoleUseDistance = 14,
	-- About how long the climb to orbit takes after the countdown.
	ClimbSeconds = 30,
	WrongCutPenaltySeconds = 45,
	MaxWrongCuts = 3,
	-- The trip to the power plant. It needs a crew there and one at the base.
	PlantSeconds = 300,
	PlantMinPlayers = 2,
	PlantAfterWins = 2,
	PlantPenaltySeconds = 60,
	PlantMaxMistakes = 2,
	WrongBlockPenaltySeconds = 45,
	MaxWrongBlocks = 2,

	-- The next attack is this much longer after a good call on the roof, and
	-- this much shorter after falling for a trick.
	AntennaSeconds = 30,
	TrickChance = 0.6,

	-- Room size in studs. Y is up.
	RoomSize = Vector3.new(84, 26, 68),

	-- Every station is at least 19.7 studs from the table. Keep the two
	-- distances below that in total, so nobody can read a station and block
	-- at the same time.
	Stations = STATIONS,
	StationReadDistance = 9,
	TablePosition = Vector3.new(0, 3, -4),
	TableUseDistance = 10,

	DirectoryPosition = Vector3.new(-41, 5, 20),
	DirectoryReadDistance = 14,
	RoofPanelPosition = Vector3.new(8, 30, 0),
	RoofPanelUseDistance = 10,
	CorePanelPosition = Vector3.new(68, 3, -14),
	CorePanelUseDistance = 10,
	LadderPosition = Vector3.new(33, 0, 20),
})
