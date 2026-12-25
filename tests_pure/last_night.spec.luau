--!nocheck
-- The last night, first as rules (src/shared/LastNight.luau) and then on the server
-- (src/server/LastNight.luau) with a pretend rocket. How long it takes real crews is
-- in tools/simulate_hunt.luau.

local roblox = require("@lune/roblox")
local serde = require("@lune/serde")
local Pretend = require("./support/roblox")
local seeded = require("./support/random")
local LastNight = require("../src/shared/LastNight")

-- The missiles are left out here: silo.spec.luau.
local function newNight(...)
	local night = LastNight.new(...)
	night.silo.stage = "Shut"
	return night
end

local function run(night, seconds, crew, onEffect)
	local seen = {}
	for _ = 1, math.ceil(seconds / 0.1) do
		for _, e in LastNight.step(night, 0.1, crew) do
			seen[e.kind] = (seen[e.kind] or 0) + 1
			if onEffect then
				onEffect(e)
			end
		end
	end
	return seen
end

local function toOrbit(night, crew)
	for _ = 1, 2000 do
		if night.stage ~= "Count" and night.stage ~= "Climb" then
			break
		end
		run(night, 0.1, crew)
	end
	return night.stage == "Orbit"
end

local function setup(count)
	local world = Pretend.new(".")
	local s = { world = world, crew = {}, launched = 0, home = 0, phase = "Pad", seated = {}, isOpen = false, credits = {}, stalled = 0 }
	world.stubs["src/server/Hazards"] = {
		start = function() end,
		step = function() end,
		stop = function() end,
		hurry = function() return 0 end,
	}
	-- The walkers out at the rocket have tests of their own (pad.spec.luau).
	local function no() end
	world.stubs["src/server/PadWalkers"] = { start = function() return { step = no, burn = no, stop = no } end }
	world.stubs["src/server/LaunchSite"] = { Pad = roblox.CFrame.new(300, 8, 0) }
	world.stubs["src/server/Props"] = { place = function() return false end }
	world.stubs["src/server/Ranks"] = { cleared = function() end }
	world.stubs["src/server/Upgrades"] = { has = function() return false end }
	world.stubs["src/server/Credits"] = { add = function(_, name) s.credits[name] = (s.credits[name] or 0) + 1 end }
	world.stubs["src/server/WaterRoom"] = { CONSOLE = roblox.CFrame.new(-60, 0, 20) }
	for index = 1, count do
		s.crew[index] = world.addPlayer("P" .. index, index)
	end
	local round, room = world.new("Folder", "Round"), world.new("Model", "CommandRoom")
	local Crisis = world.load("src/server/Crisis")
	Crisis.build(room, round)
	local stall = Crisis.stall
	Crisis.stall = function(seconds)
		s.stalled += seconds
		stall(seconds)
	end
	world.load("src/server/HuntNews").setup(round)
	local Night = world.load("src/server/LastNight")
	Night.build(room, round, {
		launch = function(_, seconds, isHeld)
			s.launched += 1
			s.launchArgs = { seconds, isHeld }
			return true
		end,
		getSeated = function() return s.seated end,
		getPhase = function() return s.phase end,
		getConsolePosition = function() return roblox.Vector3.new(0, 1000, 0) end,
		comeHome = function() s.home += 1 return true end,
	})
	s.round, s.room, s.Night, s.Crisis = round, room, Night, Crisis
	function s.read(name)
		local text = round:GetAttribute(name)
		return if text and text ~= "" then serde.decode("json", text) else nil
	end
	function s.at(player, x, y, z)
		player.Character.HumanoidRootPart.Position = roblox.Vector3.new(x, y, z)
	end
	function s.go(options)
		world.services.Workspace:SetAttribute("HuntSilo", "Shut")
		world.spawn(function()
			s.result = Night.run(function() return count end, options, function() s.isOpen = true end)
		end)
	end
	function s.beat(player, item)
		local marker = room.Consoles:FindFirstChild(item.site)
		player.Character.HumanoidRootPart.Position = marker.Position + roblox.Vector3.new(0, 0, 2)
		round.RequestCrisis.OnServerEvent:Fire(player, "Open", item.id)
		world.run(2, 0.1)
		round.RequestCrisis.OnServerEvent:Fire(player, "Win", item.id)
		world.run(0.2, 0.1)
	end
	-- Beats whatever is on until this many seconds have gone.
	function s.hold(player, seconds)
		local ends = world.clock + seconds
		while world.clock < ends and not s.result do
			local list = s.read("Crises")
			local item = list and list[1]
			if item then
				s.beat(player, item)
			else
				world.run(0.5, 0.1)
			end
		end
	end
	return s
end

return function(t)
	t.test("every alarm that is beaten rules one out, never the one it is", function()
		for seed = 1, 60 do
			local night = newNight(seeded(seed), 4)
			run(night, 60, { home = 3, aboard = 1 }, function(e)
				if e.kind == "Alarm" then
					LastNight.cleared(night, e.site, 0.2)
				end
			end)
			t.ok(#night.out >= 1 and #night.out <= LastNight.OUT_EARLY, `{#night.out} before it has left`)
			t.ok(toOrbit(night, { home = 3, aboard = 1 }))
			run(night, 40, { home = 3, aboard = 1 }, function(e)
				if e.kind == "Alarm" then
					LastNight.cleared(night, e.site, 0.2)
				end
			end)
			t.ok(not table.find(night.out, night.copy), "it ruled out EON")
			t.ok(LastNight.left(night) >= 1)
		end
	end)

	t.test("the right one ends it, one wrong one is forgiven, two are not", function()
		for seed = 1, 30 do
			local night = newNight(seeded(seed), 2)
			t.ok(not LastNight.shut(night, night.copy), "not from the ground")
			t.ok(toOrbit(night, { home = 1, aboard = 1 }))
			local wrong = {}
			for index in LastNight.SATELLITES do
				if index ~= night.copy and not table.find(night.out, index) then
					table.insert(wrong, index)
				end
			end
			local before = night.endsAt
			t.ok(LastNight.shut(night, wrong[1]))
			t.ok(night.endsAt < before, "it costs time")
			t.eq(night.stage, "Orbit")
			t.ok(not LastNight.shut(night, wrong[1]), "not the same one again")
			t.ok(not LastNight.shut(night, 9), "there is no such thing")
			if seed % 2 == 0 then
				LastNight.shut(night, wrong[2])
				t.eq(night.stage, "Switch")
			else
				LastNight.shut(night, night.copy)
				t.eq(night.stage, "Over")
			end
		end
	end)

	t.test("nobody aboard, or no time left up there: the main switch, once", function()
		local night = newNight(seeded(1), 1)
		local seen = run(night, LastNight.COUNT + 1, { home = 1, aboard = 0 })
		t.eq(night.stage, "Switch")
		t.eq(seen.Away, 1)
		t.eq(seen.Switch, 1)
		t.ok(LastNight.pull(night))
		t.eq(night.effects[#night.effects].result, "Switch")

		night = newNight(seeded(2), 1)
		t.ok(not LastNight.pull(night), "not before")
		t.ok(toOrbit(night, { home = 0, aboard = 1 }))
		run(night, LastNight.ORBIT + 1, { home = 0, aboard = 1 })
		t.eq(night.stage, "Switch")
		local result
		run(night, LastNight.SWITCH + LastNight.SWITCH_ALONE + 1, { home = 1, aboard = 0 }, function(e)
			result = e.result or result
		end)
		t.eq(result, "Gone", "nobody pulled it")
	end)

	t.test("somebody alone up there is not hit at home, and the ship finds some by itself", function()
		for seed = 1, 20 do
			local night = newNight(seeded(seed), 1)
			local seen = run(night, LastNight.COUNT + 1, { home = 0, aboard = 1 })
			t.eq(seen.Alarm, nil, "nobody could have got to it")
			t.ok(toOrbit(night, { home = 0, aboard = 1 }))
			run(night, LastNight.ORBIT - 2, { home = 0, aboard = 1 })
			t.ok(#night.out >= 3, `{#night.out} ruled out alone`)
			t.eq(night.base, 100)
		end
	end)

	t.test("while the rocket leaves nothing is hit", function()
		local night = newNight(seeded(4), 4)
		local lit, after = false, 0
		run(night, LastNight.COUNT + LastNight.CLIMB - 0.5, { home = 3, aboard = 1 }, function(e)
			if e.kind == "Ignite" then
				lit = true
			elseif e.kind == "Alarm" then
				after += if lit then 1 else 0
				LastNight.cleared(night, e.site, 0.5)
			end
		end)
		t.ok(lit)
		t.eq(after, 0)
	end)

	t.test("a base that nobody holds is gone", function()
		local night, result = newNight(seeded(5), 2, { base = 40, held = { "POWER", "WATER" } }), nil
		run(night, 200, { home = 1, aboard = 1 }, function(e)
			if e.kind == "Alarm" then
				LastNight.failed(night, e.site)
			end
			result = e.result or result
		end)
		t.eq(result, "Base")
	end)

	t.test("what a screen is told never says which one it is", function()
		local night = newNight(seeded(6), 2)
		local text = serde.encode("json", LastNight.view(night))
		t.ok(not string.find(text, "copy"), text)
	end)

	-- THE SERVER --------------------------------------------------------------------

	t.test("a crew of two: one flies, one holds the base, and it is shut off up there", function()
		local s = setup(2)
		s.go()
		s.world.run(1, 0.1)
		t.eq(s.round:GetAttribute("State"), "Launch")
		t.ok(s.round:GetAttribute("LiftAt"), "the way to the ship")
		s.at(s.crew[1], 300, 40, 0)
		s.seated = { s.crew[1] }
		s.hold(s.crew[2], 95)
		t.eq(s.launched, 1)
		t.eq(s.launchArgs[2], true, "it waits up there")
		local out = #s.read("LastNight").out
		t.ok(out >= 1, "the base helped")
		s.world.run(12, 0.1)
		t.eq(s.read("LastNight").stage, "Climb")
		t.eq(s.round:GetAttribute("Missed"), false)
		s.phase = "Orbit"
		s.at(s.crew[1], 0, 1002, 0)
		s.world.run(0.5, 0.1)
		t.eq(s.round:GetAttribute("State"), "Satellite")
		-- From the ground nobody shuts anything off, and nonsense does nothing.
		local remote = s.round.ShutSatellite.OnServerEvent
		for index = 1, 5 do
			remote:Fire(s.crew[2], index)
			s.world.run(0.6, 0.1)
		end
		t.eq(s.read("LastNight").wrong, 0)
		remote:Fire(s.crew[1], "all of them")
		-- Waits for the base to rule out the rest.
		for _ = 1, 40 do
			local view = s.read("LastNight")
			if view.left <= 1 or view.stage ~= "Orbit" then
				break
			end
			s.hold(s.crew[2], 1)
		end
		local view = s.read("LastNight")
		t.eq(view.stage, "Orbit", "there is time for it")
		for index = 1, 5 do
			if not table.find(view.out, index) then
				remote:Fire(s.crew[1], index)
				s.world.run(0.6, 0.1)
				break
			end
		end
		s.world.run(6, 0.1)
		t.ok(s.result, "over")
		if view.left == 1 then
			t.eq(s.result.result, "Copy")
		end
		t.eq(s.result.wasManned, true)
		t.ok(s.home >= 1, "the ship comes down")
		t.eq(s.round:GetAttribute("LastNight"), "")
	end)

	t.test("nobody went: the server room opens, and the switch turns everything off", function()
		local s = setup(1)
		s.go()
		local switch = s.room.EverythingSwitch:FindFirstChildWhichIsA("ProximityPrompt", true)
		t.eq(switch.Enabled, false)
		s.hold(s.crew[1], 102)
		t.eq(s.round:GetAttribute("Missed"), true)
		t.eq(s.round:GetAttribute("State"), "Switch")
		t.ok(s.isOpen and switch.Enabled)
		t.ok(s.round:GetAttribute("EndsAt") > s.world.services.Workspace:GetServerTimeNow() + 20)
		switch.Triggered:Fire(s.crew[1])
		s.world.run(4, 0.1)
		t.eq(s.result.result, "Switch")
		t.eq(s.result.wasManned, false)
		t.eq(switch.Enabled, false)
		t.eq(s.credits.Switch, 1)
		t.ok(s.round:GetAttribute("Blackout") > s.world.services.Workspace:GetServerTimeNow(), "it is dark")
	end)

	t.test("alone in the ship, an alarm at home waits", function()
		local s = setup(1)
		s.go()
		-- One comes before they leave.
		for _ = 1, 40 do
			s.world.run(0.5, 0.1)
			if #(s.read("Crises") or {}) > 0 then
				break
			end
		end
		t.eq(#s.read("Crises"), 1)
		s.at(s.crew[1], 300, 40, 0)
		s.seated = { s.crew[1] }
		s.world.run(60, 0.1)
		t.ok(s.stalled > 50, "its clock stands still")
		t.eq(s.round:GetAttribute("Integrity"), 100)
	end)

	t.test("in Studio the night can be ended in all four ways", function()
		for _, how in { "Copy", "Switch", "Gone", "Base" } do
			local s = setup(1)
			s.go()
			s.world.run(1, 0.1)
			s.world.services.Workspace:SetAttribute("HuntSkip", how)
			s.world.run(4, 0.1)
			t.eq(s.result and s.result.result, how)
		end
	end)
end
