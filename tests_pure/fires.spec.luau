--!nocheck
-- Every fire has a reason (src/shared/FireCauses.luau).

local fs = require("@lune/fs")
local Pretend = require("./support/roblox")

return function(t)
	local Fires = Pretend.new(".").load("src/shared/FireCauses")
	local crisis = fs.readFile("src/server/Crisis.luau")

	t.test("the strikes that burn are strikes the game has", function()
		local count = 0
		for kind in string.gmatch(crisis, "\n\t(%w+) = { title = ") do
			local cause = Fires.ofStrike(kind)
			if cause then
				count += 1
				t.ok(Fires.LOOKS[cause], `{kind} has a look`)
			end
		end
		t.eq(count, 10)
	end)

	t.test("nothing burns for a mail, a forged pass or a burst pipe", function()
		for _, kind in { "Phish", "Certs", "Swipe", "Logs", "Valves", "Manifest", "Radar", "Lockout" } do
			t.eq(Fires.ofStrike(kind), nil, kind)
		end
	end)

	t.test("no fire in the water room or at the radar", function()
		t.ok(not Fires.canBurn("WATER"))
		t.ok(not Fires.canBurn("AVIATION"))
		for _, name in Fires.SITES do
			t.ok(string.find(crisis, `"{name}"`, 1, true) or string.find(fs.readFile("src/shared/Config.luau"), `"{name}"`, 1, true), `{name} is a console`)
		end
	end)

	t.test("everything but a blast smokes first, longer for one alone", function()
		for cause, look in Fires.LOOKS do
			for crew = 1, 8 do
				local seconds = Fires.warning(cause, crew)
				t.eq(seconds == 0, look.isSudden, cause)
				t.ok(look.isSudden or seconds >= 6)
			end
			t.ok(Fires.warning(cause, 1) >= Fires.warning(cause, 8))
		end
	end)

	t.test("left alone it burns when it said it would", function()
		local state = Fires.smoulder("Surge", 1)
		local ran = 0
		while Fires.step(state, 0.1, 0) == "Smoking" do
			ran += 0.1
		end
		t.ok(math.abs(ran - Fires.warning("Surge", 1)) < 0.25, ran)
	end)

	t.test("foam while it smokes stops it for good", function()
		local state = Fires.smoulder("Server", 1)
		local turn
		for _ = 1, 8 do
			turn = Fires.step(state, 0.1, 1)
		end
		t.eq(turn, "Out")
	end)

	t.test("foam at the last moment still counts", function()
		local state = Fires.smoulder("Server", 1)
		while state.left > 0.15 do
			t.eq(Fires.step(state, 0.1, 0), "Smoking")
		end
		local turn
		for _ = 1, 8 do
			turn = Fires.step(state, 0.1, 1)
		end
		t.eq(turn, "Out")
	end)

	t.test("one alone starts with one flame, and it never grows past nine", function()
		local first, most = Fires.size(1)
		t.eq(first, 1)
		t.eq(most, 4)
		for crew = 1, 8 do
			local start, limit = Fires.size(crew)
			t.ok(start < limit and limit <= 9)
		end
	end)

	t.test("a surge never picks what burns already, or the last one", function()
		local busy = { POWER = true, FUSES = true }
		for roll = 0, 1, 0.05 do
			local name = Fires.pickSite(roll, busy, "SILOS")
			t.ok(name and not busy[name] and name ~= "SILOS", tostring(name))
		end
		local all = {}
		for _, name in Fires.SITES do
			all[name] = true
		end
		t.eq(Fires.pickSite(0.5, all, nil), nil)
	end)

	t.test("nothing in the game starts a fire without a cause", function()
		-- Whoever adds a loose fire again fails this.
		for _, name in fs.readDir("src/server") do
			if string.match(name, "%.luau$") then
				local text = fs.readFile("src/server/" .. name)
				t.ok(not string.find(text, 'force("Fire")', 1, true), `{name} forces a fire`)
				t.ok(not string.find(text, "FLAME_SPOTS", 1, true), `{name} has loose fire spots`)
			end
		end
	end)
end
