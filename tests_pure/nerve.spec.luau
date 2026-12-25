--!nocheck
-- How seriously EON takes a crew (src/shared/Nerve.luau), and what a day and the last
-- night make of it.

local Pretend = require("./support/roblox")
local Random = require("./support/random")

local world = Pretend.new(".")
local Campaign = world.load("src/shared/Campaign")
local HuntDay = world.load("src/shared/HuntDay")
local LastNight = world.load("src/shared/LastNight")
local Nerve = world.load("src/shared/Nerve")

return function(t)
	t.test("it remembers a crew that has won before, and a lost game lets go", function()
		t.eq(Nerve.known({}), 0)
		t.eq(Nerve.known({ 0 }), 0)
		t.eq(Nerve.known({ 1 }), 1)
		t.eq(Nerve.known({ 3 }), 2)
		t.eq(Nerve.known({ 40 }), 2, "never at its worst from the start")
		t.eq(Nerve.known({ 9, 0, 0, 0 }), 0, "one good player among new ones")
		t.eq(Nerve.known({ 3, 1 }), 1)
		t.eq(Nerve.step(Nerve.new(2)), 2)
		t.eq(Nerve.step(Nerve.new()), 0)
	end)

	t.test("plugs that come home cleanly count up to an end, slow or battered ones do not", function()
		local nerve = Nerve.new()
		t.eq(Nerve.step(nerve), 0)
		Nerve.home(nerve, 2, 100, 100)
		t.eq(Nerve.step(nerve), 1)
		Nerve.home(nerve, 3, Nerve.LEAST_BASE - 1, 100)
		Nerve.home(nerve, 1, 100, Nerve.QUICK + 1)
		t.eq(Nerve.step(nerve), 1)
		for _ = 1, 9 do
			Nerve.home(nerve, 3, 100, 100)
		end
		t.eq(Nerve.step(nerve), Nerve.MOST)
	end)

	t.test("a good crew loses one step for a slip, one that keeps losing finds it careless", function()
		local nerve = Nerve.new()
		Nerve.home(nerve, 6, 100, 100)
		Nerve.failed(nerve)
		t.eq(Nerve.step(nerve), 3, "an alarm is no slip while they are ahead")
		Nerve.dayLost(nerve)
		t.eq(Nerve.step(nerve), 2)
		nerve = Nerve.new()
		Nerve.failed(nerve)
		t.eq(Nerve.step(nerve), 0)
		Nerve.failed(nerve)
		t.eq(Nerve.step(nerve), -1)
		Nerve.coreLost(nerve)
		t.eq(Nerve.step(nerve), Nerve.LEAST)
		for _ = 1, 9 do
			Nerve.dayLost(nerve)
		end
		-- And it is soon forgotten.
		Nerve.home(nerve, 3, 10, 999)
		t.eq(Nerve.step(nerve), 0)
	end)

	t.test("every step has its numbers and its line", function()
		for step = Nerve.LEAST, Nerve.MOST do
			t.ok(Nerve.ALARM[step] and Nerve.HARM[step], `{step}`)
			local line = Nerve.line(step)
			t.eq(line ~= nil, step > 0)
			t.ok(not line or #line <= 64, line)
		end
	end)

	t.test("a day against a crew it takes seriously is shorter and harder, and says so", function()
		local function day(run, crew)
			return HuntDay.new(Random(3), crew or 1, { nerve = { run = run }, number = 2 })
		end
		local plain, hard, soft = day(0), day(6), day(-4)
		t.eq(plain.endsAt - hard.endsAt, 3 * Nerve.DAYLIGHT)
		t.eq(plain.endsAt, soft.endsAt)
		t.ok(HuntDay.guards(hard) > HuntDay.guards(plain) and HuntDay.guards(soft) >= 1)
		t.eq(HuntDay.waveSize(hard), HuntDay.waveSize(plain) + 1)
		t.eq(HuntDay.fury(hard), 3)
		t.eq(HuntDay.place(hard), 3)
		t.eq(HuntDay.place(soft), 1)
		t.ok(HuntDay.level(hard) > HuntDay.level(plain))
		local said = false
		for _, e in hard.effects do
			said = said or (e.kind == "Eon" and e.text == Nerve.line(3))
		end
		t.ok(said)
	end)

	t.test("it goes on from day to day, and into the last night", function()
		local game_ = Campaign.new(Random(4))
		game_.nerve.run = 4
		Campaign.nextDay(game_)
		Campaign.finish(game_, true, 90, {}, 0, 1)
		t.eq(game_.nerve.run, 4)
		Campaign.nextDay(game_)
		Campaign.finish(game_, false, 0, {}, 0, 1)
		t.eq(game_.nerve.run, 2)
		t.eq(LastNight.new(Random(4), 2, { nerve = game_.nerve }).nerve, 1)
		t.eq(LastNight.new(Random(4), 2).nerve, 0)
	end)
end
