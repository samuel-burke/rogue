--!nocheck
-- The master mix (src/client/Mix.luau): who makes room for whom, and how much
-- can sound at once. Whether it sounds right still needs ears.

local Pretend = require("./support/roblox")

local function setup()
	local world = Pretend.new(".")
	local Mix = world.load("src/client/Mix")
	Mix.bus("Voice")
	local s = { world = world, Mix = Mix, faders = world.services.SoundService.RogueMix }
	function s.run(seconds)
		world.run(seconds, 1 / 30)
	end
	-- How many dB a bus is under its own level now.
	function s.drop(bus)
		return 20 * math.log10(s.faders[bus].Volume) - Mix.LEVEL[bus]
	end
	return s
end

return function(t)
	local function near(a, b, slack)
		t.ok(math.abs(a - b) <= slack, `{a} is not near {b}`)
	end
	t.test("EON is on top, big hits next, beds at the bottom", function()
		local L = setup().Mix.LEVEL
		for bus, level in L do
			t.ok(level <= L.Voice, `{bus} is over EON`)
		end
		t.ok(L.Impact > L.Effect and L.Effect > L.Room and L.Effect > L.Small, "order")
	end)

	t.test("everything makes room while EON talks, and comes back after", function()
		local s = setup()
		s.Mix.hold("Voice", 3)
		s.run(1)
		near(s.drop("Voice"), 0, 0.1)
		near(s.drop("Music"), s.Mix.DUCK.Voice.Music, 0.2)
		near(s.drop("Room"), s.Mix.DUCK.Voice.Room, 0.2)
		t.ok(s.Mix.isBusy())
		s.run(5)
		for bus in s.Mix.LEVEL do
			near(s.drop(bus), 0, 0.1)
		end
		t.ok(not s.Mix.isBusy())
	end)

	t.test("cut off, EON gives the room back at once", function()
		local s = setup()
		s.Mix.hold("Voice", 30)
		s.run(1)
		s.Mix.hold("Voice", 0)
		t.ok(not s.Mix.isBusy())
	end)

	t.test("the same sound never stacks on itself", function()
		local s = setup()
		t.ok(s.Mix.allow("Thunk", "World", 1))
		t.ok(not s.Mix.allow("Thunk", "World", 1), "again at once")
		t.ok(s.Mix.allow("Creak", "World", 1), "another is fine")
		s.run(0.5)
		t.ok(s.Mix.allow("Thunk", "World", 1), "a moment later")
		t.ok(s.Mix.allow("Alert", "Alarm", 0.5, 7))
		s.run(4)
		t.ok(not s.Mix.allow("Alert", "Alarm", 0.5, 7), "an alarm waits its own gap")
		s.run(4)
		t.ok(s.Mix.allow("Alert", "Alarm", 0.5, 7))
	end)

	t.test("the busiest moment: alarms, EON and smashing at once", function()
		local s = setup()
		s.Mix.hold("Voice", 6)
		local played = { Alarm = 0, Impact = 0, Effect = 0, World = 0, Small = 0 }
		-- Forty things in the same half second, small ones first.
		for _, bus in { "Small", "World", "Effect", "Impact", "Alarm" } do
			for index = 1, 8 do
				if s.Mix.allow(`{bus}{index}`, bus, 1.5) then
					played[bus] += 1
				end
			end
			s.run(0.1)
		end
		local all = 0
		for bus, count in played do
			all += count
			t.ok(count <= s.Mix.CAP[bus], `{bus}: {count}`)
		end
		t.ok(played.Alarm == 1 and played.Impact == 2, "the ones that matter always get in")
		t.ok(all <= s.Mix.TOTAL + 3, `{all} at once`)
	end)
end
