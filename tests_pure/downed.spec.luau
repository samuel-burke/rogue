--!nocheck
-- Down for the day, and up again (server/Downed.luau).
local Pretend = require("./support/roblox")
local roblox = require("@lune/roblox")
local Vector3, CFrame = roblox.Vector3, roblox.CFrame

local function setup(count)
	local world = Pretend.new(".")
	local said = {}
	world.stubs["src/server/Credits"] = { add = function() end }
	world.stubs["src/server/HuntNews"] = { say = function(text) table.insert(said, text) end }
	local crew = {}
	for index = 1, count do
		crew[index] = world.addPlayer("P" .. index, index)
		local player = crew[index]
		player.Character:FindFirstChildOfClass("Humanoid").MaxHealth = 100
		local props = rawget(player, "_").props
		props.LoadCharacterAsync = function()
			player.loads = nil
			local human = player.Character:FindFirstChildOfClass("Humanoid")
			human.Health = 100
			s_loads = (s_loads or 0) + 1
		end
	end
	local Downed = world.load("src/server/Downed")
	Downed.build()
	local s = { world = world, crew = crew, said = said, Downed = Downed }
	function s.kill(player)
		local human = player.Character:FindFirstChildOfClass("Humanoid")
		human.Health = 0
		human.Died:Fire()
		world.run(0.1, 0.1)
	end
	function s.prompt(player)
		for _, spot in world.services.Workspace:GetChildren() do
			local prompt = spot.Name == "FoundHere" and spot:FindFirstChild("Revive")
			if prompt and prompt.ObjectText == player.DisplayName then return prompt end
		end
		return nil
	end
	return s
end

return function(t)
	t.test("dropping out while down and coming back is no way to get up", function()
		local s = setup(2)
		local players = s.world.services.Players
		s.Downed.begin()
		s.kill(s.crew[1])
		players.PlayerRemoving:Fire(s.crew[1])
		t.eq(s.crew[1]:GetAttribute("Down"), nil)
		local character, human = s.crew[1].Character, s.crew[1].Character:FindFirstChildOfClass("Humanoid")
		local props = rawget(s.crew[1], "_").props
		s.crew[1].Character = nil
		props.LoadCharacterAsync = function()
			human.Health = 100
			s.crew[1].Character = character
		end
		s.world.spawn(function()
			players.PlayerAdded:Fire(s.crew[1])
		end)
		s.world.run(1, 0.1)
		t.eq(human.Health, 0)
		-- And the one after that is an ordinary one.
		s.crew[1].Character = nil
		s.world.spawn(function()
			players.PlayerAdded:Fire(s.crew[1])
		end)
		s.world.run(1, 0.1)
		t.eq(human.Health, 100)
	end)

	t.test("somebody down stays down, and is up again once helped", function()
		local s = setup(2)
		s.Downed.begin()
		t.eq(s.world.services.Players.CharacterAutoLoads, false)
		s.kill(s.crew[1])
		t.ok(s.crew[1]:GetAttribute("Down"))
		for _ = 1, 100 do t.eq(s.Downed.step(0.1), false) end
		local prompt = s.prompt(s.crew[1])
		t.ok(prompt)
		prompt.Triggered:Fire(s.crew[1])
		t.ok(s.crew[1]:GetAttribute("Down"), "not by themself")
		s.crew[2].Character.HumanoidRootPart.Position = Vector3.new(80, 3, 0)
		prompt.Triggered:Fire(s.crew[2])
		t.ok(s.crew[1]:GetAttribute("Down"), "not from far off")
		s.crew[2].Character.HumanoidRootPart.Position = s.crew[1].Character.HumanoidRootPart.Position + Vector3.new(4, 0, 0)
		prompt.Triggered:Fire(s.crew[2])
		s.world.run(0.1, 0.1)
		t.eq(s.crew[1]:GetAttribute("Down"), nil)
		t.eq(s.crew[1].Character:FindFirstChildOfClass("Humanoid").Health, 50)
		-- A moment in which nothing hurts them, and no longer.
		t.ok(s.crew[1].Character:FindFirstChildOfClass("ForceField"))
		s.world.run(3, 0.1)
		t.eq(s.crew[1].Character:FindFirstChildOfClass("ForceField"), nil)
	end)
	t.test("nobody left standing: the day is lost, and then everybody is back", function()
		local s = setup(2)
		s.Downed.begin()
		s.kill(s.crew[1])
		s.kill(s.crew[2])
		local after
		for step = 1, 60 do
			if s.Downed.step(0.1) then after = step / 10 break end
		end
		t.ok(after and after >= 2.9 and after < 3.3, after)
		s.Downed.finish()
		s.world.run(0.1, 0.1)
		t.eq(s.world.services.Players.CharacterAutoLoads, true)
		for _, player in s.crew do
			t.eq(player:GetAttribute("Down"), nil)
			t.eq(player.Character:FindFirstChildOfClass("Humanoid").Health, 100)
		end
	end)
	t.test("outside of a day nothing is different", function()
		local s = setup(1)
		s.kill(s.crew[1])
		t.eq(s.crew[1]:GetAttribute("Down"), nil)
		t.eq(s.Downed.step(10), false)
	end)
end
