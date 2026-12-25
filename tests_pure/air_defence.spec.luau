--!nocheck
-- The gun on the roof: what AVIATION won and lost does outside (server/AirDefence.luau),
-- and that it is seen (client/AirFx.luau). Shooting down the real ones is checked with
-- them: hazards.spec.luau and hunt_sortie.spec.luau.

local roblox = require("@lune/roblox")
local serde = require("@lune/serde")
local Pretend = require("./support/roblox")
local Vector3 = roblox.Vector3
local AirShots = Pretend.new(".").load("src/shared/AirShots")

local function setup()
	local world = Pretend.new(".")
	local s = { world = world, said = {}, forced = {}, fell = {}, mayCome = true }
	local function fell(model)
		if s.isGone then
			return nil
		end
		table.insert(s.fell, model)
		return model.PrimaryPart
	end
	world.stubs["src/server/Drones"] = { mark = function() return s.drone end, fell = fell }
	world.stubs["src/server/Sortie"] = { mark = function() return s.chaser end, fell = fell, isOutAlone = function() return s.isEmpty == true end }
	world.stubs["src/server/Hazards"] = { force = function(kind)
		if s.mayCome then
			table.insert(s.forced, kind)
		end
		return s.mayCome
	end }
	world.stubs["src/server/HuntNews"] = { say = function(text) table.insert(s.said, text) end }
	s.round, s.room = world.new("Folder", "Round"), world.new("Model", "CommandRoom")
	s.room.Parent = world.services.Workspace
	s.Air = world.load("src/server/AirDefence")
	s.Air.setup(s.round, s.room)
	s.day = { stage = "Hold", hasBomber = false, base = 80, plugs = { "STRIKE", "RADAR", "COMMS" } }
	function s.make(kind, at)
		local model = world.new("Model", "Drone")
		model:SetAttribute("Kind", kind)
		local body = world.new("Part", "Body")
		body.Position = at
		body.Parent = model
		model.PrimaryPart = body
		return model
	end
	function s.shot()
		local text = s.round:GetAttribute("AirShot")
		return if text ~= "" then serde.decode("json", text) else nil
	end
	return s
end

return function(t)
	t.test("won: the one at the base is hit when the rounds get there, and burns", function()
		local s = setup()
		s.drone = s.make("Bomber", Vector3.new(4, 24, 78))
		s.Air.won(s.day, "POWER")
		t.eq(s.shot(), nil, "only AVIATION has the gun")
		s.Air.won(s.day, "AVIATION")
		local shot = s.shot()
		t.eq(shot.what, "Bomber")
		t.eq(s.drone:GetAttribute("AirShot"), shot.n)
		t.eq(#s.fell, 0, "not before")
		s.world.run(shot.lands - shot.at + 0.1, 0.05)
		t.eq(s.fell[1], s.drone)
		t.ok(s.drone.PrimaryPart:FindFirstChild("Burning"))
	end)

	t.test("won, but somebody else was quicker: nothing burns", function()
		local s = setup()
		s.drone, s.isGone = s.make("Spy", Vector3.new(0, 10, 54)), true
		s.Air.won(s.day, "AVIATION")
		s.world.run(2, 0.1)
		t.eq(s.drone.PrimaryPart:FindFirstChild("Burning"), nil)
	end)

	t.test("won during a strike: the one on their tail, before any at home", function()
		local s = setup()
		s.day.stage = "Strike"
		s.drone, s.chaser = s.make("Spy", Vector3.new(0, 10, 54)), s.make("Guns", Vector3.new(-300, 12, 73))
		s.Air.won(s.day, "AVIATION")
		s.world.run(2, 0.1)
		t.eq(#s.fell, 1)
		t.eq(s.fell[1], s.chaser)
		-- With nothing after them it is the one at home.
		s.chaser = nil
		s.Air.won(s.day, "AVIATION")
		s.world.run(2, 0.1)
		t.eq(s.fell[2], s.drone)
	end)

	t.test("won with nothing about: one falls behind the hills, not the same hills twice", function()
		local s = setup()
		local last
		for _ = 1, 20 do
			s.Air.won(s.day, "AVIATION")
			local shot = s.shot()
			t.eq(shot.what, "Far")
			t.ok(AirShots.FALLS[shot.fall] ~= nil and shot.fall ~= last)
			last = shot.fall
		end
	end)

	t.test("lost: a bomber, if one may come", function()
		local s = setup()
		s.Air.lost(s.day, "WATER")
		t.eq(#s.forced, 0)
		s.Air.lost(s.day, "AVIATION")
		t.eq(s.forced[1], "Bomber")
		t.eq(s.day.hasBomber, true, "the day has to know of it, or it costs nothing")
		t.eq(#s.said, 1)
		for _, change in {
			function(o) o.day.hasBomber = true end,
			function(o) o.mayCome = false end,
			function(o) o.isEmpty = true end,
			function(o) o.day.plugs = { "STRIKE", "COMMS" } end,
			function(o) o.day.stage = "Over" end,
		} do
			local other = setup()
			change(other)
			local had = other.day.hasBomber
			other.Air.lost(other.day, "AVIATION")
			t.eq(#other.forced, 0)
			t.eq(#other.said, 0)
			t.eq(other.day.hasBomber, had)
		end
	end)

	t.test("the wrecks are seen from the yard, and go down behind something", function()
		local world = Pretend.new(".")
		local MapPlan = world.load("src/shared/MapPlan")
		local eye = Vector3.new(0, 5, 60)
		for index, fall in AirShots.FALLS do
			t.ok(fall.from.Y > 150 and (fall.from - eye).Magnitude < 420, `{index}: starts high, and not too far`)
			t.ok(AirShots.fallAt(fall, 0) == fall.from and (AirShots.fallAt(fall, 1) - fall.to).Magnitude < 0.01)
			local last = math.huge
			for step = 0, 20 do
				local at = AirShots.fallAt(fall, step / 20)
				t.ok(at.Y <= last, "always down")
				last = at.Y
			end
			-- Is there land in the way of where it goes down?
			local isHidden = false
			for step = 1, 99 do
				local at = eye:Lerp(fall.to, step / 100)
				isHidden = isHidden or MapPlan.height(at.X, at.Z) > at.Y
			end
			t.ok(isHidden, `{index}: it goes down in plain sight`)
		end
	end)

	t.test("everybody sees it: the rounds, and the wreck all the way down", function()
		local s = setup()
		local heard = {}
		s.world.stubs["src/client/Foley"] = { at = function(name) table.insert(heard, name) end }
		local space = s.world.services.Workspace
		space.Terrain = s.world.new("Terrain", "Terrain")
		space.CurrentCamera = { CFrame = roblox.CFrame.new(0, 5, 60) }
		for _, thing in s.room:GetDescendants() do
			if thing.Name == "Head" then
				thing.PivotTo = function() s.hasTurned = true end
			end
		end
		s.world.load("src/client/AirFx").start(s.room, s.round)
		s.Air.won(s.day, "AVIATION")
		s.world.run(0.3, 1 / 30)
		t.ok(s.hasTurned, "the gun turns")
		local seen = 0
		for _, part in space.AirFx:GetChildren() do
			seen += if part.Name == "FlakRound" and part.Transparency < 1 then 1 else 0
		end
		t.ok(seen >= 3, `{seen} rounds`)
		s.world.run(2, 1 / 30)
		local wreck = space.AirFx:FindFirstChild("FarWreck")
		t.ok(wreck ~= nil and wreck.CFrame.Position.Y > 40)
		t.eq(space.AirFx:FindFirstChild("FlakRound"), nil)
		s.world.run(6, 1 / 30)
		t.eq(wreck.Transparency, 1)
		t.eq(table.concat(heard, " "), "ShotgunFar Blast Blast")
	end)
end
