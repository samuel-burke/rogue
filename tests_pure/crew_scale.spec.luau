--!nocheck
-- Every machine of EON's is more for each more in the crew, or as much, and never less: one to eight.
local Vector3 = require("@lune/roblox").Vector3
local Pretend = require("./support/roblox")
local newRandom = require("./support/random")

local world = Pretend.new(".")
local CrewScale = world.load("src/shared/CrewScale")
local DroneRules = world.load("src/shared/DroneRules")
local HeliRules = world.load("src/shared/HeliRules")
local Hideouts = world.load("src/shared/Hideouts")
local HordeRules = world.load("src/shared/HordeRules")
local NestRules = world.load("src/shared/NestRules")
local OutpostRules = world.load("src/shared/OutpostRules")
local PadRules = world.load("src/shared/PadRules")
local ProwlRules = world.load("src/shared/ProwlRules")
local RaidRules = world.load("src/shared/RaidRules")
local RoadWalkerRules = world.load("src/shared/RoadWalkerRules")
local SiegeRules = world.load("src/shared/SiegeRules")
local WarRules = world.load("src/shared/WarRules")

local function total(of: { [any]: number }): number
	local sum = 0
	for _, count in of do
		sum += count
	end
	return sum
end

return function(t: any)
	local day = 2
	-- Each: what it comes to, and how many times as much eight have to face as two.
	local all: { [string]: { of: (number) -> number, least: number } } = {
		walker = { of = function(crew) return RaidRules.hits(crew, day) end, least = 1.3 },
		["large walker"] = { of = function(crew) return RaidRules.hits(crew, day, true) end, least = 1.3 },
		raid = { of = function(crew) return RaidRules.count(crew, false, day) * RaidRules.hits(crew, day) end, least = 2 },
		wave = { of = function(crew) return total(HordeRules.counts(2, math.max(2, crew), day)) * RaidRules.hits(crew, day) end, least = 3 },
		Breacher = { of = function(crew) return WarRules.hits("Breacher", crew, day) end, least = 1.5 },
		Longshot = { of = function(crew) return WarRules.hits("Longshot", crew, day) end, least = 1.5 },
		Tracker = { of = function(crew) return WarRules.hits("Tracker", crew, day) end, least = 1.5 },
		Scorcher = { of = function(crew) return WarRules.hits("Scorcher", crew, day) end, least = 1.5 },
		Volley = { of = function(crew) return WarRules.hits("Volley", crew, day) end, least = 1.5 },
		Crusher = { of = function(crew) return WarRules.hits("Crusher", crew, day) end, least = 1.5 },
		Sapper = { of = function(crew) return WarRules.hits("Sapper", crew, day) end, least = 1.5 },
		Blackout = { of = function(crew) return WarRules.hits("Blackout", crew, day) end, least = 1.5 },
		Dropgun = { of = function(crew) return WarRules.hits("Dropgun", crew, day) end, least = 1.5 },
		Overseer = { of = function(crew) return WarRules.hits("Overseer", crew, day) end, least = 1.5 },
		["Drop Guns it calls"] = { of = function(crew) return WarRules.calls(crew) * WarRules.hits("Dropgun", crew, day) end, least = 1.5 },
		["mines at once"] = { of = function(crew) return WarRules.mines(crew) end, least = 1.5 },
		["rockets in a volley"] = { of = function(crew) return WarRules.rockets(crew) end, least = 1.5 },
		["war machines"] = { of = function(crew) return WarRules.count(1, 1, crew) end, least = 3 },
		helicopter = { of = function(crew) return HeliRules.new(newRandom(1), Vector3.new(-600, 5, 250), crew).hull end, least = 2.5 },
		siege = { of = function(crew) return SiegeRules.tough(crew, day) end, least = 2.5 },
		["guard drone"] = { of = NestRules.hits, least = 1.7 },
		bombers = { of = DroneRules.enough, least = 2.5 },
		prowlers = { of = function(crew) return ProwlRules.count(crew, day) * RaidRules.hits(crew, day) end, least = 3 },
		["mast guards"] = { of = function(crew) return OutpostRules.guards(day, crew) * RaidRules.hits(crew, day) end, least = 2 },
		["on the road"] = { of = function(crew) return RoadWalkerRules.count(day, crew) * RaidRules.hits(crew, day) end, least = 2 },
		["at the pad"] = { of = function(crew) return PadRules.count(crew) * RaidRules.hits(crew, day) end, least = 1.7 },
		["at a hideout"] = { of = function(crew) return RaidRules.hunters(crew, 1) * RaidRules.hits(crew, day) end, least = 2 },
		["hideout drones"] = { of = function(crew) return Hideouts.waveSize(4, 5, crew) * NestRules.hits(crew) end, least = 2 },
	}
	for name, one in all do
		t.test(name .. ": more for a bigger crew", function()
			for crew = 2, CrewScale.MOST do
				t.ok(one.of(crew) >= one.of(crew - 1), `{crew}: {one.of(crew)} after {one.of(crew - 1)}`)
			end
			t.ok(one.of(8) >= one.of(2) * one.least, `eight {one.of(8)}, two {one.of(2)}`)
			t.ok(one.of(8) > one.of(5) or name == "bombers", `eight {one.of(8)}, five {one.of(5)}`)
			t.ok(one.of(12) > one.of(8), `twelve {one.of(12)}, eight {one.of(8)}`)
		end)
	end
	t.test("nobody and more than twelve are no trouble", function()
		t.eq(CrewScale.tough(0), 1)
		t.eq(CrewScale.tough(20), CrewScale.tough(12))
	end)
end
