--!nocheck
-- A guard of ours that goes over to EON: the rules (shared/TurncoatRules.luau) and the real
-- server/Turncoat.luau, Raid.luau and Hazards.luau in a pretend Roblox (as in raid.spec).

local serde = require("@lune/serde")
local roblox = require("@lune/roblox")
local Pretend = require("./support/roblox")
local Vector3, CFrame = roblox.Vector3, roblox.CFrame

local ONE = { much = 1, isWeak = false, kind = "Sidearm", from = Vector3.new(0, 3, 60) }
local WEAK = { much = 2, isWeak = true, kind = "Sidearm", from = Vector3.new(0, 3, 60) }

local function setup(count, day)
	local world = Pretend.new(".")
	local function no() end
	local shots, weak = {}, {}
	world.stubs["src/server/Sidearm"] = {
		track = function(model, _, onHit, how)
			shots[model] = onHit
			weak[model] = how and how.weak
			model:SetAttribute("Health", 1)
		end,
		drop = function(model)
			shots[model] = nil
		end,
		help = function(_, from)
			for model, hit in shots do
				if model.Body and (model.Body.Position - from).Magnitude < 45 then
					hit(world.services.Players:GetPlayers()[1], ONE)
					return model.Body.Position
				end
			end
			return nil
		end,
		firedAt = function()
			return -100
		end,
	}
	world.stubs["src/server/MoreHazards"] = { build = no, begin = function() return false end, clash = function() return false end }
	world.stubs["src/server/Credits"] = { add = no }
	world.stubs["src/server/Moves"] = { hit = no }
	world.stubs["src/server/Hands"] = { take = function() return true end, free = no, load = no }
	world.stubs["src/server/Props"] = { has = function() return false end, place = no, fit = no, wear = no }
	world.stubs["src/server/Upgrades"] = { has = function() return false end }
	world.stubs["src/server/WaterRoom"] = { works = no }
	local said = {}
	world.stubs["src/server/HuntNews"] = { say = function(text)
		table.insert(said, text)
	end }
	local space = rawget(world.services.Workspace, "_").props
	space.Raycast = function(_, from, way)
		-- The front wall, open only at the garage.
		local to = from + way
		if (from.Z - 34) * (to.Z - 34) < 0 then
			local at = from + way * ((34 - from.Z) / way.Z)
			if math.abs(at.X) > 6 or at.Y > 10 then
				return { Position = at, Instance = world.new("Part", "Wall") }
			end
		end
		return nil
	end
	world.services.Workspace.Terrain = world.new("Terrain", "Terrain")
	local crew = {}
	for index = 1, count do
		local player = world.addPlayer("P" .. index, index)
		rawget(player, "_").props.GetNetworkPing = function()
			return 0.05
		end
		local human = player.Character:FindFirstChildOfClass("Humanoid")
		rawget(human, "_").props.TakeDamage = function(_, amount)
			human.Health = math.max(0, human.Health - amount)
		end
		crew[index] = player
	end
	local round, room = world.new("Folder", "Round"), world.new("Model", "CommandRoom")
	world.new("Folder", "Consoles").Parent = room
	local Hazards = world.load("src/server/Hazards")
	round:SetAttribute("Day", day or 1)
	Hazards.build(room, round)
	world.load("src/server/Turncoat").build(round)
	world.load("src/server/Escort").build()
	local s = {
		world = world, round = round, crew = crew, Hazards = Hazards, Rules = world.load("src/shared/RaidRules"),
		shots = shots, weak = weak, hurt = {}, folder = room.Hazards, raid = room.Raid, cleared = {}, said = said,
	}
	Hazards.start({
		crew = count,
		isEasy = false,
		onDamage = function(amount, kind)
			s.hurt[kind] = (s.hurt[kind] or 0) + amount
		end,
		onClear = function(kind)
			table.insert(s.cleared, kind)
		end,
	})
	function s.run(seconds, each)
		for _ = 1, math.ceil(seconds * 10) do
			world.run(0.1)
			if each then
				each()
			end
			Hazards.step()
		end
	end
	function s.put(player, x, z, y)
		player.Character.HumanoidRootPart.Position = Vector3.new(x, y or 3, z)
	end
	function s.walkers()
		local list = {}
		for _, child in s.folder:GetChildren() do
			if child.Name == "Walker" and child:GetAttribute("Mode") ~= "Down" then
				table.insert(list, child)
			end
		end
		return list
	end
	function s.at(model)
		return model.Body:FindFirstChildOfClass("AlignPosition").Position
	end
	function s.mast()
		return s.folder:FindFirstChild("ControlMast")
	end
	function s.isOn()
		for _, item in serde.decode("json", round:GetAttribute("Hazards")) do
			if item.kind == "Raid" then
				return item
			end
		end
		return nil
	end
	function s.guards()
		local list = {}
		for _, model in s.raid:GetChildren() do
			if model.Name == "OurWalker" then
				table.insert(list, model)
			end
		end
		return list
	end
	function s.turned()
		for _, model in s.guards() do
			if model:GetAttribute("Turned") then
				return model
			end
		end
		return nil
	end
	-- Until it flickers.
	function s.begin()
		s.put(crew[1], 0, 20)
		for _ = 1, 400 do
			if s.turned() then
				break
			end
			s.run(1)
		end
		return s.turned()
	end
	function s.pull(model, player)
		local spot = model.Body:FindFirstChild("Battery")
		local prompt = spot and spot:FindFirstChild("BatteryPrompt")
		if prompt then
			prompt.Triggered:Fire(player)
		end
		return prompt ~= nil
	end
	return s
end

return function(t)
	local R = Pretend.new(".").load("src/shared/TurncoatRules")

	t.test("the rules: once on the first day, and only from behind once it is EON's", function()
		local state, begun = R.new(1, 0.5), 0
		for _ = 1, 700 do
			local what = R.step(state, 1, true)
			begun += if what == "Flicker" then 1 else 0
			if state.mood == "Turned" then
				R.over(state, 0.5)
			end
		end
		t.eq(begun, 1)
		local at, look = Vector3.zero, Vector3.zAxis
		t.ok(R.mayPull("Flicker", at, look, Vector3.new(0, 3, 4)))
		t.ok(not R.mayPull("Turned", at, look, Vector3.new(0, 3, 4)))
		t.ok(not R.mayPull("Turned", at, look, Vector3.new(4, 3, 0)))
		t.ok(R.mayPull("Turned", at, look, Vector3.new(1, 3, -4)))
		t.ok(not R.mayPull("Turned", at, look, Vector3.new(0, 3, -12)))
		t.ok(not R.mayPull("Home", at, look, Vector3.new(0, 3, -4)))
	end)

	t.test("nobody at home: it waits", function()
		local s = setup(1)
		s.put(s.crew[1], 500, 300)
		s.run(260)
		t.eq(s.turned(), nil)
		t.ok(s.begin() ~= nil)
	end)

	t.test("in time: it never turns, and stands where it stood", function()
		local s = setup(1)
		local model = s.begin()
		t.eq(model:GetAttribute("Turned"), "Flicker")
		s.put(s.crew[1], s.at(model).X, 41)
		t.ok(s.pull(model, s.crew[1]))
		s.run(12)
		t.eq(model:GetAttribute("Turned"), nil)
		t.eq(model:GetAttribute("Mode"), "Stand")
		t.eq(s.hurt.Raid, nil)
	end)

	t.test("too late: it comes in by the garage after them, hits, and can be had back from behind", function()
		local s = setup(1)
		local model = s.begin()
		local me = s.crew[1]
		s.run(12)
		t.eq(model:GetAttribute("Turned"), "Red")
		local swung = 0
		s.run(25, function()
			swung = model:GetAttribute("Swing")
		end)
		t.ok(s.at(model).Z < 34, `{s.at(model)}`)
		t.ok(swung > 0, "it never got to them")
		t.ok(me.Character:FindFirstChildOfClass("Humanoid").Health < 100)
		me.Character:FindFirstChildOfClass("Humanoid").Health = 100
		local at = s.at(model)
		local look = model.Body:FindFirstChildOfClass("AlignOrientation").CFrame.LookVector
		s.put(me, at.X + look.X * 4, at.Z + look.Z * 4)
		s.pull(model, me)
		t.eq(model:GetAttribute("Turned"), "Red", "from the front")
		s.put(me, at.X - look.X * 4, at.Z - look.Z * 4)
		s.pull(model, me)
		t.eq(model:GetAttribute("Turned"), nil)
		s.run(14)
		t.eq(model:GetAttribute("Mode"), "Stand")
		t.ok(s.at(model).Z > 35, "at its post")
		s.run(300)
		t.eq(s.turned(), nil, "once on the first day")
	end)

	t.test("left alone it breaks the door motor; shot, it is gone until the next day", function()
		local s = setup(1)
		local model = s.begin()
		s.put(s.crew[1], -30, -20, 30) -- on the roof
		s.run(50)
		t.ok((s.hurt.Raid or 0) >= R.HARM, "nothing was broken")
		for _ = 1, 60 do
			if s.shots[model] then
				s.shots[model](s.crew[1], ONE)
			end
		end
		t.eq(model:GetAttribute("Mode"), "Down")
		s.run(10)
		t.eq(#s.guards(), 1)
		s.round:SetAttribute("Day", 2)
		s.run(1)
		t.eq(#s.guards(), 2)
	end)

	t.test("one guard goes along, one stays, and sent back it stands where it stood", function()
		local s = setup(1)
		local me = s.crew[1]
		local a, b = s.guards()[1], s.guards()[2]
		local function ask(model)
			model.Body.EscortPrompt.Triggered:Fire(me)
			s.run(0.3)
		end
		s.put(me, s.at(a).X, 45)
		s.run(0.5)
		ask(a)
		t.eq(a:GetAttribute("With"), me.UserId)
		t.eq(b.Body.EscortPrompt.Enabled, false)
		ask(b)
		t.eq(b:GetAttribute("With"), nil)
		s.put(me, 10, 5)
		s.run(8)
		local gap = (s.at(a) - Vector3.new(10, 5, 5)).Magnitude
		t.ok(gap < 11 and gap > 4, `{gap}`)
		s.put(me, 10, 5, -20) -- down in the basement it waits
		local at = s.at(a)
		s.run(5)
		t.ok((s.at(a) - at).Magnitude < 1)
		s.put(me, 10, 5)
		s.run(0.5)
		ask(a)
		t.eq(a:GetAttribute("With"), nil)
		s.run(15)
		t.eq(a:GetAttribute("Mode"), "Stand")
		t.ok((s.at(a) - s.at(b)).Magnitude > 18.5, `{s.at(a)}`)
	end)

	t.test("EON can take the one that is with you", function()
		local s = setup(1)
		local me = s.crew[1]
		s.put(me, -9.5, 45)
		s.run(0.5)
		local a = s.guards()[1]
		a.Body.EscortPrompt.Triggered:Fire(me)
		s.put(me, 5, 15)
		s.run(6)
		t.ok(s.begin() ~= nil)
		local model = s.turned()
		local was = s.at(model)
		t.eq(model:GetAttribute("With") ~= nil and model ~= a, false)
		s.put(me, 30, 0)
		s.run(5)
		t.ok((s.at(model) - was).Magnitude < 0.5, "it holds still while it flickers")
		s.run(8)
		t.eq(model:GetAttribute("Turned"), "Red")
	end)
end
