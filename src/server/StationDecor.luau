--!strict
-- What stands beside POWER, WATER, FOOD and AVIATION in the hall: for each the one
-- cabinet its watch would really have, as SILOS has its two (SystemsDecor.luau).
-- Samuel, Dec 24, on that desk: "I want more changes like that to give the game
-- more realism."
--
-- Only to look at. All of it is on the outside of the desk, away from the table and
-- the doors, and none of it moves.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Shared.Config)
local Kit = require(script.Parent.DecorKit)
local Fittings = require(script.Parent.Fittings)

local BLACK, METAL, PALE = Kit.BLACK, Kit.METAL, Kit.PALE
local LIT, GREEN, AMBER = Fittings.LIT, Fittings.GREEN, Fittings.AMBER
local PHONE = Color3.fromRGB(64, 66, 66)

local StationDecor = {}

-- Which side of the desk, seen by who sits at it: 1 is the right.
StationDecor.SIDE = { POWER = -1, WATER = -1, FOOD = 1, AVIATION = -1 }

local function beside(base: CFrame, side: number): CFrame
	return base * CFrame.new(side * 8.9, 0, -1.3) * CFrame.Angles(0, -side * 0.42, 0)
end

-- The feeder panel: three meters over the switches of seven lines, and what is
-- locked off today.
local function power(parent: Instance, at: CFrame)
	local cabinet = Fittings.cabinet(parent, at, 4.4, 7, 2)
	local model = cabinet.model
	local function on(x: number, y: number): CFrame
		return Fittings.front(cabinet, x, y)
	end
	Fittings.plate(model, on(0, 6.76), 3.7, 0.3, { "BUS A   13.8 KV" })
	Fittings.gauge(model, on(-1.25, 5.9), 1.1, { title = "VOLTS", unit = "KV", low = 0, high = 20, value = 13.8, red = 17 })
	Fittings.gauge(model, on(0, 5.9), 1.1, { title = "LOAD", unit = "MW", low = 0, high = 80, value = 52, red = 68 })
	Fittings.gauge(model, on(1.25, 5.9), 1.1, { title = "FREQ", unit = "HZ", low = 58, high = 62, value = 59.98, red = 61.4 })
	Fittings.alarmBoard(model, on(0, 4.72), 3.8, 0.9, 5, { "GRID TIE", "GEN 1", "GEN 2", "GROUND FAULT", "BREAKER TRIP", "SYNC", "GEN 3", "BATTERY", "OVER TEMP", "TEST" }, { ["GRID TIE"] = LIT, ["GEN 1"] = LIT, SYNC = LIT })
	Fittings.switches(model, on(0, 3.7), { "F1", "F2", "F3", "F4", "F5", "F6", "F7" }, { F6 = true })
	-- A tag on the line that is shut off, as whoever works on it leaves it.
	local tag = Kit.part(model, "Tag", Vector3.new(0.34, 0.6, 0.02), on(0.86, 3.12) * CFrame.new(0, 0, 0.16) * CFrame.Angles(0, 0, 0.1), Color3.fromRGB(196, 176, 92))
	local print = Fittings.sheet(tag, 90, 0.8)
	Fittings.words(print, "DO NOT\nOPERATE", 0, 6, 30, 24, 8, Fittings.RED)
	Fittings.words(print, "F6  HOLT", 0, 34, 30, 12, 7, Fittings.INK)
	Fittings.drawer(model, on(0, 2.1), 3.8)
	Fittings.plate(model, on(0, 2.1) * CFrame.new(0, 0, 0.12), 1.7, 0.26, { "PROTECTION RELAYS" })
	Fittings.louvres(model, on(0, 0.62), 3.4, 5)
	Fittings.phone(model, at * CFrame.new(2.2, 4.4, 0) * CFrame.Angles(0, math.pi / 2, 0), PHONE, "GRID")
	Fittings.binders(model, at * CFrame.new(-0.9, 7.16, 0.7), { "SWITCHING", "LOCKOUT", "FEEDERS", "GEN SETS" })
end

-- Two pen recorders over four pressures, and the round sheet of whoever walks the pumps.
local function water(parent: Instance, at: CFrame)
	local cabinet = Fittings.cabinet(parent, at, 4.4, 7, 2, Color3.fromRGB(98, 108, 110))
	local model = cabinet.model
	local function on(x: number, y: number): CFrame
		return Fittings.front(cabinet, x, y)
	end
	Fittings.recorder(model, on(-0.98, 5.95), 1.8, 1.7, "TANK LEVEL  FT", 5)
	Fittings.recorder(model, on(0.98, 5.95), 1.8, 1.7, "OUTFLOW  GPM", 11)
	for index, info in { { "MAIN 1", 62 }, { "MAIN 2", 60 }, { "PUMP 1", 71 }, { "FILTER", 8 } } do
		Fittings.gauge(model, on((index - 2.5) * 0.95, 4.45), 0.84, { title = info[1] :: string, unit = "PSI", low = 0, high = 100, value = info[2] :: number, red = 85 })
	end
	Fittings.switches(model, on(-0.75, 3.45), { "P1", "P2", "V3", "V4", "DOSE" }, { P2 = true, V4 = true })
	Fittings.notice(model, on(1.2, 3), 0.9, 1.25, { "PUMP ROUNDS", "0000 OK  RH", "0200 OK  RH", "0400 SEAL", "     DRIP P2", "0600 OK  MB", "0800", "1000" }, true)
	Fittings.drawer(model, on(-0.75, 2.2), 2.3)
	Fittings.plate(model, on(-0.75, 2.2) * CFrame.new(0, 0, 0.12), 1.2, 0.26, { "CHLORINE" })
	Fittings.louvres(model, on(0, 0.62), 3.4, 5)
	Fittings.binders(model, at * CFrame.new(0.9, 7.16, 0.7), { "PUMPS", "TEST LOG", "VALVE MAP" })
	-- Wall valve key, as long as an arm, leaned on the side.
	local key = Kit.metal(Kit.rod(model, "ValveKey", at * Vector3.new(-2.5, 0.05, 0.5), at * Vector3.new(-2.28, 4.6, 0.2), 0.14, METAL))
	key.CastShadow = true
	Kit.metal(Kit.rod(model, "ValveKey", at * Vector3.new(-2.28, 4.6, -0.5), at * Vector3.new(-2.28, 4.6, 0.9), 0.14, METAL))
end

-- The cold stores' recorders, the seals and the day's issue sheet.
local function food(parent: Instance, at: CFrame)
	local cabinet = Fittings.cabinet(parent, at, 4.4, 7, 2, Color3.fromRGB(116, 118, 110))
	local model = cabinet.model
	local function on(x: number, y: number): CFrame
		return Fittings.front(cabinet, x, y)
	end
	for index = 1, 3 do
		Fittings.recorder(model, on((index - 2) * 1.28, 6.1), 1.16, 1.5, `STORE {index}  F`, 20 + index * 7)
	end
	Fittings.alarmBoard(model, on(0, 4.92), 3.8, 0.6, 6, { "STORE 1", "STORE 2", "STORE 3", "DOOR OPEN", "DEFROST", "COMPR FAULT" }, { ["STORE 1"] = LIT, ["STORE 2"] = LIT, DEFROST = AMBER })
	Fittings.notice(model, on(-1.25, 3.62), 1.1, 1.5, { "ISSUE SHEET", "CREW     14", "MEALS    42", "WATER 28 GAL", "RATION  FULL", "", "SEAL  40417", "SEAL  40418", "SIGNED  HOLT" }, true)
	Fittings.notice(model, on(0.55, 3.72), 1.9, 1.2, { "KEEP OUT OF THE DANGER ZONE", "FREEZER   0 F OR UNDER", "CHILLED  33 TO 40 F", "HOT     140 F OR OVER", "OPEN OVER 2 HOURS: THROW OUT" })
	Fittings.switches(model, on(0.55, 2.7), { "C1", "C2", "C3", "FAN", "LIGHT" }, { C3 = true })
	-- Numbered seals on a hook.
	for index = 0, 5 do
		Kit.part(model, "Seal", Vector3.new(0.05, 0.5, 0.02), on(-1.55 + index * 0.09, 2.4) * CFrame.new(0, 0, 0.05) * CFrame.Angles(0, 0, (index - 2.5) * 0.07), if index % 2 == 0 then Color3.fromRGB(150, 52, 40) else Color3.fromRGB(168, 164, 150))
	end
	Fittings.drawer(model, on(0, 1.72), 3.8, 0.7)
	Fittings.louvres(model, on(0, 0.62), 3.4, 4)
	Fittings.binders(model, at * CFrame.new(-0.7, 7.16, 0.7), { "STOCK", "RECALLS", "CLEANING", "SUPPLIERS" })
end

-- Radios by frequency, a wind and an air pressure dial, and the paper strip of every
-- flight in its holder.
local function aviation(parent: Instance, at: CFrame)
	local cabinet = Fittings.cabinet(parent, at, 4.4, 7, 2, Color3.fromRGB(100, 104, 108))
	local model = cabinet.model
	local function on(x: number, y: number): CFrame
		return Fittings.front(cabinet, x, y)
	end
	for index, info in { { "TOWER", "118.700", GREEN }, { "APPROACH", "124.350", GREEN }, { "GUARD", "121.500", AMBER } } do
		local y = 6.62 - (index - 1) * 0.68
		Fittings.drawer(model, on(-0.62, y), 2.6, 0.6)
		local face = Kit.part(model, "Radio", Vector3.new(1.62, 0.36, 0.02), on(-0.62, y) * CFrame.new(0, 0, 0.14), Color3.fromRGB(16, 18, 18))
		local gui = Fittings.sheet(face, 80, 0.1)
		Fittings.words(gui, info[1] :: string, 4, 0, 56, 29, 10, PALE, Enum.TextXAlignment.Left)
		Fittings.words(gui, info[2] :: string, 58, 0, 66, 29, 17, info[3] :: Color3, Enum.TextXAlignment.Right, Fittings.TYPED)
		local knob = Kit.metal(Kit.part(model, "Knob", Vector3.new(0.12, 0.24, 0.24), on(0.36, y) * CFrame.new(0, 0, 0.17) * CFrame.Angles(0, math.pi / 2, 0), BLACK))
		knob.Shape = Enum.PartType.Cylinder
	end
	Fittings.gauge(model, on(1.36, 6.42), 1.02, { title = "WIND", unit = "KNOTS", low = 0, high = 60, value = 12, red = 45 })
	Fittings.gauge(model, on(1.36, 5.26), 1.02, { title = "ALTIM", unit = "IN HG", low = 28, high = 32, value = 29.92 })
	-- The strips lie in a sloped rack.
	local rack = on(0, 3.7) * CFrame.new(0, 0, 0.34) * CFrame.Angles(math.rad(-24), 0, 0)
	Kit.metal(Kit.part(model, "StripRack", Vector3.new(3.8, 1.9, 0.1), rack, BLACK))
	local board = Kit.part(model, "Strips", Vector3.new(3.7, 1.8, 0.02), rack * CFrame.new(0, 0, 0.06), BLACK)
	local gui = Fittings.sheet(board, 80, 0.8)
	local flights = {
		{ "RCH 412", "C17", "FL240", "HOLD" }, { "N73 BRAVO", "PC12", "110", "" }, { "EVAC 09", "UH60", "030", "PRI" }, { "KNIFE 21", "F16", "FL310", "" },
		{ "KNIFE 22", "F16", "FL310", "" }, { "RCH 860", "C130", "170", "" }, { "UNKNOWN", "?", "045", "NO CODE" },
	}
	for index, flight in flights do
		local column, row = (index - 1) // 4, (index - 1) % 4
		local x, y = 5 + column * 147, 5 + row * 34
		Kit.rect(gui, x, y, 140, 29, if flight[4] == "NO CODE" then Color3.fromRGB(214, 176, 150) else Fittings.PAPER)
		Kit.rect(gui, x + 62, y, 1, 29, Fittings.INK)
		Kit.rect(gui, x + 96, y, 1, 29, Fittings.INK)
		Fittings.words(gui, flight[1], x + 4, y, 58, 29, 11, Fittings.INK, Enum.TextXAlignment.Left)
		Fittings.words(gui, flight[2], x + 63, y, 33, 29, 9, Fittings.INK, nil, Fittings.TYPED)
		Fittings.words(gui, flight[3], x + 97, y + 1, 42, 14, 9, Fittings.INK, nil, Fittings.TYPED)
		Fittings.words(gui, flight[4], x + 97, y + 14, 42, 14, 9, Fittings.RED)
	end
	Fittings.drawer(model, on(0, 1.72), 3.8, 0.7)
	Fittings.plate(model, on(0, 1.72) * CFrame.new(0, 0, 0.12), 1.4, 0.24, { "RADAR FEED" })
	Fittings.louvres(model, on(0, 0.62), 3.4, 4)
	-- The light gun every tower keeps for when the radio is dead.
	Kit.metal(Kit.rod(model, "LightGun", at * Vector3.new(0.5, 7.5, 0.5), at * Vector3.new(1.3, 7.5, 0.7), 0.44, BLACK))
	Kit.part(model, "LightGunGrip", Vector3.new(0.18, 0.4, 0.2), at * CFrame.new(0.85, 7.28, 0.6), BLACK)
	Fittings.phone(model, at * CFrame.new(-2.2, 4.4, 0) * CFrame.Angles(0, -math.pi / 2, 0), PHONE, "TOWER")
end

local BUILDERS: { [string]: (Instance, CFrame) -> () } = { POWER = power, WATER = water, FOOD = food, AVIATION = aviation }

function StationDecor.build(room: Model)
	local folder = Instance.new("Folder")
	folder.Name = "StationDecor"
	for _, info in Config.Stations do
		local build = BUILDERS[info.name]
		if build then
			local base = CFrame.new(info.position.X, 0, info.position.Z) * CFrame.Angles(0, info.turn, 0)
			build(folder, beside(base, StationDecor.SIDE[info.name]))
		end
	end
	folder.Parent = room
end

return StationDecor
