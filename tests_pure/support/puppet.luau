--!nocheck
-- One player with joints on a flat floor, and src/client/Moves.luau at work on them.
--
--   local s = Puppet(function(world) end)     change things before anything loads
--   s.go(seconds, velocity)
--   s.parts()                                 where each part is, in the world

local roblox = require("@lune/roblox")
local Pretend = require("./roblox")
local Body = require("./body")
local Vector3, CFrame, Enum = roblox.Vector3, roblox.CFrame, roblox.Enum

local function give(world, player, at)
	local character = player.Character
	character.Parent = world.services.Workspace
	local human, root = character.Humanoid, character.HumanoidRootPart
	human.HipHeight, human.Sit, human.PlatformStand, human.MoveDirection = 2, false, false, Vector3.zero
	human.MaxHealth = 100
	human.GetState = function()
		return Enum.HumanoidStateType.Running
	end
	root.Size, root.CFrame, root.Position, root.Anchored = Vector3.new(2, 2, 1), CFrame.new(at), at, false
	local motors = {}
	for _, limb in Body.LIMBS do
		local part = world.new("Part", limb[3])
		part.Size = if string.find(limb[3], "Foot") then Vector3.new(1, 0.3, 1) else Vector3.one
		part.CanCollide = true
		part.Parent = character
		local motor = world.new("Motor6D", limb[1])
		motor.Part1, motor.C0, motor.C1, motor.Transform = part, CFrame.new(limb[4]), CFrame.new(limb[5]), CFrame.identity
		motor.Parent = part
		motors[limb[1]] = motor
	end
	return motors
end

return function(prepare)
	local world = Pretend.new(".")
	local s = { world = world, heard = {} }
	world.stubs["src/client/Cinema"] = {
		isPlaying = function()
			return s.isScene == true
		end,
		isShort = function()
			return s.isShort == true
		end,
	}
	world.stubs["src/client/MoveProps"] = { hold = function() end, cue = function() end }
	world.services.Lighting = world.new("Lighting", "Lighting")
	world.services.Players.RespawnTime = 5
	local me = world.addPlayer("Me", 1)
	world.localPlayer = me
	world.services.Players.LocalPlayer = me
	s.me, s.human, s.root = me, me.Character.Humanoid, me.Character.HumanoidRootPart
	s.motors = give(world, me, Vector3.new(0, 3, 0))
	local camera = world.new("Camera", "Camera")
	camera.CFrame = CFrame.new(0, 5, 10)
	world.services.Workspace.CurrentCamera = camera
	s.camera = camera
	s.round, s.room = world.new("Folder", "Round"), world.new("Model", "Room")
	world.new("Folder", "Consoles").Parent = s.room
	world.new("Folder", "Hazards").Parent = s.room
	if prepare then
		prepare(world, s)
	end
	s.Moves = world.load("src/client/Moves")
	s.Moves.start(s.room, s.round)
	s.give = function(player, at)
		return give(world, player, at)
	end
	-- What Roblox's own animation says, written before every frame.
	local THEIRS = CFrame.Angles(0.7, 0, 0)
	s.THEIRS = THEIRS
	function s.go(seconds, v)
		s.root.AssemblyLinearVelocity = v or Vector3.zero
		for _ = 1, math.floor(seconds * 60 + 0.5) do
			if not s.root.Anchored then
				s.root.CFrame += (v or Vector3.zero) / 60
				s.root.Position = s.root.CFrame.Position
			end
			for _, motor in s.motors do
				motor.Transform = THEIRS
			end
			world.services.RunService.PreSimulation:Fire(1 / 60)
			if s.seen then
				s.seen()
			end
			world.run(1 / 60) -- and what is drawn and heard
		end
	end
	function s.isTheirs()
		for _, motor in s.motors do
			if not motor.Transform:FuzzyEq(THEIRS, 1e-3) then
				return false
			end
		end
		return true
	end
	function s.parts()
		local pose = {}
		for name, motor in s.motors do
			pose[name] = motor.Transform
		end
		local parts = Body.parts(pose)
		for name, at in parts do
			parts[name] = s.root.CFrame * at
		end
		return parts
	end
	function s.die()
		s.human.Health = 0
		s.human.HealthChanged:Fire(0)
		s.human.Died:Fire()
	end
	return s
end
