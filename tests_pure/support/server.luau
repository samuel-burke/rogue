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
	character.Humanoid.GetState = function()
		return roblox.Enum.HumanoidStateType.Running
	end
	for _, name in { "ChangeState", "SetStateEnabled", "Move", "MoveTo", "UnequipTools" } do
		character.Humanoid[name] = none
	end
	character.Humanoid.MoveDirection = roblox.Vector3.zero
	character.Humanoid.CameraOffset = roblox.Vector3.zero
	character.Humanoid.FloorMaterial = roblox.Enum.Material.Concrete
	character.HumanoidRootPart.AssemblyLinearVelocity = roblox.Vector3.zero
	character.Humanoid.Health, character.Humanoid.MaxHealth = 100, 100
	character.HumanoidRootPart.CFrame = roblox.CFrame.new(0, 3, 10)
	character.HumanoidRootPart.Position = roblox.Vector3.new(0, 3, 10)
end

return function(count: number, attributes)
	local world = Pretend.new(".")
	world.preload("src")
	world.isPatient = true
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
	-- What the project file puts there.
	local function give(inst, properties)
		for key, value in properties or {} do
			if type(value) == "number" or type(value) == "boolean" then
				inst[key] = value
			elseif type(value) == "table" and #value == 3 then
				local isColor = string.find(key, "Color") or string.find(key, "Ambient") or string.find(key, "Tint") or key == "Decay"
				inst[key] = (if isColor then roblox.Color3.new else roblox.Vector3.new)(value[1], value[2], value[3])
			end
		end
	end
	local function plant(tree, parent)
		give(parent, tree["$properties"])
		for name, item in tree do
			if type(item) == "table" and string.sub(name, 1, 1) ~= "$" and item["$className"] then
				local inst = world.new(item["$className"], name)
				inst.Parent = parent
				plant(item, inst)
			end
		end
	end
	local project = serde.decode("json", fs.readFile("default.project.json")).tree
	plant(project.Lighting, services.Lighting)
	plant(project.Workspace, services.Workspace)
	for name, value in project.Workspace["$attributes"] do
		services.Workspace:SetAttribute(name, value)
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
	for _, name in { "IsCollisionGroupRegistered", "RegisterCollisionGroup", "CollisionGroupSetCollidable" } do
		services.PhysicsService[name] = none
	end
	services.TeleportService = { TeleportInitFailed = world.new("BindableEvent", "Failed").Event }
	quiet("DataStoreService")
	quiet("MemoryStoreService")
	quiet("SocialService")
	services.Workspace.Terrain = world.new("Terrain", "Terrain")
	services.Workspace.BulkMoveTo = function(_, parts, frames)
		for index, part in parts do
			part.CFrame = frames[index]
		end
	end
	for _, name in { "GetPartBoundsInBox", "GetPartBoundsInRadius", "GetPartsInPart" } do
		services.Workspace[name] = function()
			return {}
		end
	end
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
	-- Every screen of the first player too (src/client/init.client.luau).
	function s.startScreens()
		local me = s.crew[1]
		world.localPlayer = me
		services.Players.LocalPlayer = me
		services.Debris = world.new("Debris", "Debris")
		services.Debris.AddItem = function(_, item, seconds)
			world.delay(seconds or 10, function()
				item:Destroy()
			end)
		end
		services.UserInputService.MouseBehavior = roblox.Enum.MouseBehavior.Default
		services.UserInputService.MouseIconEnabled = true
		me.CameraMaxZoomDistance, me.CameraMinZoomDistance = 128, 0.5
		local camera = world.new("Camera", "Camera")
		camera.CFrame = roblox.CFrame.new(0, 8, 20)
		camera.Focus = roblox.CFrame.new(0, 5, 10)
		camera.ViewportSize = roblox.Vector2.new(1280, 720)
		camera.FieldOfView = 70
		camera.WorldToViewportPoint = function()
			return roblox.Vector3.new(640, 300, 20), true
		end
		camera.WorldToScreenPoint = camera.WorldToViewportPoint
		camera.ViewportPointToRay = function(self)
			return { Origin = self.CFrame.Position, Direction = self.CFrame.LookVector }
		end
		services.Workspace.CurrentCamera = camera
		world.spawn(function()
			world.load("src/client/init.client")
		end)
	end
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
