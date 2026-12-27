--!nocheck
-- The three guns on the roof (shared/TurretRules, server/RoofTurret). Samuel, Dec 26: "There is
-- a turret on the roof that does not work": the one for the air had no way to use it, and all of
-- them did nothing, without a word, for somebody with something in their hands.
local roblox = require("@lune/roblox")
local Pretend = require("./support/roblox")
local Vector3, CFrame = roblox.Vector3, roblox.CFrame

local function setup()
	local world = Pretend.new(".")
	local player = world.addPlayer("P1", 1)
	player.Character.HumanoidRootPart.CFrame = CFrame.new(-16, 30, 22)
	world.stubs["src/server/Moves"] = { play = function() end, stop = function() end }
	world.stubs["src/server/Props"] = { has = function() return false end }
	local shots = {}
	world.stubs["src/server/Sidearm"] = { from = function(_, _, gun) table.insert(shots, gun) return {} end }
	local room = world.new("Model", "Room")
	local gun = world.new("Model", "RoofGun")
	gun.Parent = room
	local round = world.new("Folder", "Round")
	local Hands = world.load("src/server/Hands")
	Hands.start()
	world.load("src/server/RoofTurret").build(round, room)
	world.run(0.1)
	local s = { world = world, player = player, room = room, round = round, Hands = Hands, shots = shots, Rules = world.load("src/shared/TurretRules") }
	function s.use(name)
		for _, part in room[name]:GetChildren() do
			if part:FindFirstChild("Man") then
				part.Man.Triggered:Fire(player)
				return true
			end
		end
		return false
	end
	return s
end

return function(t)
	t.test("each gun on the roof can be used and left again, the one for the air too", function()
		local s = setup()
		for index, name in s.Rules.NAMES do
			s.player.Character.HumanoidRootPart.CFrame = CFrame.new(s.Rules.PIVOTS[index] + s.Rules.STANDS[index])
			s.player.Character.HumanoidRootPart.Position = s.Rules.PIVOTS[index] + s.Rules.STANDS[index]
			t.ok(s.use(name), name)
			t.eq(s.player:GetAttribute("Turret"), index)
			t.eq(s.room[name]:GetAttribute("Manned"), true)
			s.world.run(0.3)
			s.round.Turret.OnServerEvent:Fire(s.player, "Fire", Vector3.new(0, 34, 26), Vector3.new(0, 0.2, 1), {})
			t.eq(#s.shots, index)
			s.round.Turret.OnServerEvent:Fire(s.player, "Leave")
			t.eq(s.player:GetAttribute("Turret"), nil)
			t.eq(s.player:GetAttribute("Tool"), nil)
		end
		t.ok(s.shots[3].much > s.shots[1].much and s.shots[3].range > s.shots[1].range, "the big one is the stronger")
	end)

	t.test("what is in the hands goes away first", function()
		local s = setup()
		s.player:SetAttribute("Tool", "Extinguisher")
		s.Hands.take(s.player, "Extinguisher", function()
			s.player:SetAttribute("Tool", nil)
		end)
		s.use("RoofGun")
		t.eq(s.player:GetAttribute("Turret"), 3)
		s.round.Turret.OnServerEvent:Fire(s.player, "Leave")
		local isDown = false
		s.Hands.load(s.player, "CRATE", function()
			isDown = true
		end)
		s.use("RoofGun")
		t.ok(isDown)
		t.eq(s.player:GetAttribute("Turret"), 3)
	end)

	t.test("the one for the air reaches all round and up, but not down into the yard", function()
		local Rules = setup().Rules
		t.ok(Rules.isInReach(Vector3.new(0, 0.3, -1), 3), "behind it")
		t.ok(not Rules.isInReach(Vector3.new(0, 0.3, -1), 1))
		t.ok(Rules.isInReach(Rules.way(1, math.rad(80)), 3), "a bomber overhead")
		t.ok(not Rules.isInReach(Rules.way(0, math.rad(-40)), 3))
		t.ok(Rules.isInReach(Rules.way(0, math.rad(-40)), 1))
	end)
end
