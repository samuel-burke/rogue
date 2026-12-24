--!nocheck
-- The whole server (src/server/init.server.luau) in the pretend Roblox: every part of
-- the base built, a player or more in it, and the game going round. What it looks like
-- is not checked by this, only that it all runs together.
--
--   local s = Server(2)       the server is up, straight into a game
--   s.run(10)                 seconds
--   s.until_(90, function)    until it is true, or that many seconds are over

local fs = require("@lune/fs")
local serde = require("@lune/serde")
local roblox = require("@lune/roblox")
local Pretend = require("./roblox")

local function none()
	return nil
end

local PARTS = {
	"Head", "UpperTorso", "LowerTorso", "LeftUpperArm", "LeftLowerArm", "LeftHand", "RightUpperArm", "RightLowerArm", "RightHand",
	"LeftUpperLeg", "LeftLowerLeg", "LeftFoot", "RightUpperLeg", "RightLowerLeg", "RightFoot",
}
-- A whole body, where the hall's door is.
local function dress(world, player)
	local character = player.Character
	for _, name in PARTS do
		if not character:FindFirstChild(name) then
			local part = world.new("MeshPart", name)
			part.Size = roblox.Vector3.new(1, 1, 1)
			part.CFrame = roblox.CFrame.new(0, 3, 10)
			part.Parent = character
			local joint = world.new("Motor6D", name .. "Joint")
			joint.C0, joint.C1 = roblox.CFrame.new(), roblox.CFrame.new()
			joint.Part1 = part
			joint.Parent = part
		end
	end
	character.Humanoid.Health, character.Humanoid.MaxHealth = 100, 100
	character.HumanoidRootPart.CFrame = roblox.CFrame.new(0, 3, 10)
	character.HumanoidRootPart.Position = roblox.Vector3.new(0, 3, 10)
end

return function(count: number, attributes)
	local world = Pretend.new(".")
	world.preload("src")
	for _, file in fs.readDir("src/server/Models") do
		local name = string.match(file, "^(.+)%.model%.json$")
		if name then
			world.useModels(name)
		end
	end
	local services = world.services
	for _, name in { "StarterPlayer", "PhysicsService", "Lighting", "Teams" } do
		services[name] = world.new(name, name)
	end
	world.new("StarterCharacterScripts", "StarterCharacterScripts").Parent = services.StarterPlayer
	world.new("StarterPlayerScripts", "StarterPlayerScripts").Parent = services.StarterPlayer
	-- What the server asks of services that only the real one has.
	local function quiet(name)
		services[name] = setmetatable({}, {
			__index = function(_, key)
				return if key == "PromptGameInvite" then none else function()
					error(`{name}.{key} is not there`)
				end
			end,
		})
	end
	for _, name in { "RegisterCollisionGroup", "CollisionGroupSetCollidable" } do
		services.PhysicsService[name] = none
	end
	services.TeleportService = { TeleportInitFailed = world.new("BindableEvent", "Failed").Event }
	quiet("DataStoreService")
	quiet("MemoryStoreService")
	quiet("SocialService")
	services.Workspace.Terrain = world.new("Terrain", "Terrain")
	services.Workspace:SetAttribute("Hunt", true)
	for name, value in attributes or {} do
		services.Workspace:SetAttribute(name, value)
	end
	local s = { world = world, crew = {}, services = services }
	for index = 1, count do
		local player = world.addPlayer("P" .. index, index)
		player.DisplayName = "P" .. index
		player.Presence = "Connected"
		s.crew[index] = player
		dress(world, player)
		player.LoadCharacterAsync = function()
			dress(world, player)
		end
	end
	world.spawn(function()
		world.load("src/server/init.server")
	end)
	world.run(0.5, 0.1)
	s.round = services.ReplicatedStorage:FindFirstChild("Round")
	function s.run(seconds)
		world.run(seconds, 0.1)
	end
	function s.until_(seconds, isDone)
		local ends = world.clock + seconds
		while world.clock < ends do
			if isDone() then
				return true
			end
			world.run(0.2, 0.1)
		end
		return isDone()
	end
	function s.read(name)
		local text = s.round:GetAttribute(name)
		return if text and text ~= "" then serde.decode("json", text) else nil
	end
	return s
end
