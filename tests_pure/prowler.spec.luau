--!nocheck
-- The thing in the dark: its rules, and the real server/Prowler.luau and Raid.luau in a
-- pretend hall.

local roblox = require("@lune/roblox")
local Pretend = require("./support/roblox")
local Vector3, CFrame = roblox.Vector3, roblox.CFrame

local s_blows = 0
local function setup(count, day)
	local world = Pretend.new(".")
	local function no() end
	local shots, said, harm = {}, {}, 0
	world.stubs["src/server/Sidearm"] = {
		track = function(model, _, onHit) shots[model] = onHit model:SetAttribute("Health", 1) end,
		drop = function(model) shots[model] = nil end,
		firedAt = function() return -100 end,
	}
	world.stubs["src/server/Hazards"] = { count = function() return 0 end }
	world.stubs["src/server/Storm"] = { thick = function() return 0 end }
	world.stubs["src/server/Credits"] = { add = no }
	world.stubs["src/server/HuntNews"] = { say = function(text) table.insert(said, text) end }
	local space = rawget(world.services.Workspace, "_").props
	space.Raycast = function(_, from, way)
		local to = from + way
		if from.Y > 0 and to.Y < 0 then
			return { Position = from + way * (from.Y / (from.Y - to.Y)), Instance = world.new("Part", "Floor") }
		end
		return nil
	end
	local room = world.new("Folder", "CommandRoom")
	room.Parent = world.services.Workspace
	local switch = world.new("Model", "MainSwitch")
	switch.Parent = room
	local hub = world.new("Part", "DecorHub")
	hub.Parent = switch
	local round = world.new("Folder", "Round")
	round:SetAttribute("Day", day or 1)
	round:SetAttribute("Blackout", 0)
	world.services.Workspace.Terrain = world.new("Terrain", "Terrain")
	local isOn = true
	local crew = {}
	for index = 1, count do
		crew[index] = world.addPlayer("P" .. index, index)
		local human = crew[index].Character:FindFirstChildOfClass("Humanoid")
		rawget(human, "_").props.TakeDamage = function() s_blows += 1 end
	end
	local Raid = world.load("src/server/Raid")
	Raid.build(room, {
		round = round,
		folder = room,
		isOn = function() return isOn end,
		rootOf = function(player) return player.Character and player.Character:FindFirstChild("HumanoidRootPart") end,
		damage = function(amount) harm += amount end,
		push = no, reward = no, oneShot = function() return false end,
		say = no, isEasy = function() return false end, burn = no,
	})
	world.load("src/server/Prowler").build(round, room)
	local s = { world = world, round = round, crew = crew, said = said, shots = shots, hub = hub }
	function s.harm() return harm end
	function s.off() isOn = false end
	function s.run(seconds) world.run(seconds, 1 / 20) end
	function s.put(player, at, look)
		player.Character.HumanoidRootPart.CFrame = CFrame.lookAt(at, look or at + Vector3.new(0, 0, -1))
	end
	function s.prowlers()
		local list = {}
		for _, model in room.Prowlers:GetChildren() do
			if model:GetAttribute("Mode") ~= "Down" then table.insert(list, model) end
		end
		return list
	end
	function s.at(model) return model.Body:FindFirstChildOfClass("AlignPosition").Position end
	function s.begin()
		for _ = 1, 600 do
			if #s.prowlers() > 0 then return s.prowlers()[1] end
			s.run(0.5)
		end
	end
	return s
end

return function(t)
	local world = Pretend.new(".")
	local Rules = world.load("src/shared/ProwlRules")

	t.test("a light has to point at it, and be near enough", function()
		local from = Vector3.new(0, 5, 0)
		t.eq(Rules.isLit(from, Vector3.new(0, 0, -1), Vector3.new(0, 5, -30)), true)
		t.eq(Rules.isLit(from, Vector3.new(0, 0, 1), Vector3.new(0, 5, -30)), false)
		t.eq(Rules.isLit(from, Vector3.new(0, 0, -1), Vector3.new(20, 5, -30)), false)
		t.eq(Rules.isLit(from, Vector3.new(0, 0, -1), Vector3.new(0, 5, -80)), false)
	end)

	t.test("a long look dazzles it for somebody alone, hardly for a crew", function()
		local alone, crew = 0, 0
		for _ = 1, 40 do
			alone, crew = Rules.dazzle(alone, 0.05, true, true), Rules.dazzle(crew, 0.05, true, false)
		end
		t.ok(alone > Rules.HOLD and crew < 0.5)
		t.eq(Rules.dazzle(0.1, 0.2, false, true), 0)
	end)

	t.test("it comes in far from everybody", function()
		local spots = Rules.spots({ Vector3.new(-30, 3, -20) })
		t.ok(spots[1].X > 0 and spots[1].Z > 0)
	end)

	t.test("on the first day too: it stands in the light, walks in the dark, and falls with the switch", function()
		local s = setup(1, 1)
		local me = s.crew[1]
		s.put(me, Vector3.new(0, 3, 10))
		local it = s.begin()
		t.ok(it ~= nil)
		t.ok(s.round:GetAttribute("Blackout") > 0)
		t.eq(s.hub.Lights.LightsPrompt.Enabled, true)
		s.run(3)
		me:SetAttribute("InHand", "Flashlight")
		s.put(me, Vector3.new(0, 3, 10), s.at(it) * Vector3.new(1, 0, 1) + Vector3.new(0, 3, 0))
		s.run(0.5)
		local was = s.at(it)
		s.run(2)
		t.ok((s.at(it) - was).Magnitude < 0.2, "held")
		me:SetAttribute("InHand", nil)
		s.run(2)
		t.ok((s.at(it) - was).Magnitude < 0.2, "dazzled: they are alone")
		s.run(3)
		t.ok((s.at(it) - was).Magnitude > 10, "comes")
		s.hub.Lights.LightsPrompt.Triggered:Fire(me)
		t.eq(#s.prowlers(), 0)
		t.eq(s.round:GetAttribute("Blackout"), 0)
		t.eq(s.hub.Lights.LightsPrompt.Enabled, false)
		t.eq(s.harm(), 0)
	end)

	t.test("left alone in the dark it costs the base, and the day's end takes it away", function()
		local s = setup(1, 1)
		s.put(s.crew[1], Vector3.new(0, 3, 10))
		t.ok(s.begin())
		s.run(50)
		t.eq(#s.prowlers(), 0)
		t.eq(s.harm(), Rules.HARM)
		local o = setup(5, 2)
		for index, player in o.crew do o.put(player, Vector3.new(index * 3, 3, 10)) end
		t.ok(o.begin())
		t.eq(#o.prowlers(), 2)
		o.off()
		o.run(0.5)
		t.eq(#o.prowlers(), 0)
		t.eq(o.round:GetAttribute("Prowl"), 0)
	end)
end
