--!nocheck
-- A strike in a pretend Roblox (src/server/Sortie.luau with the real Nest.luau and the
-- real missions), for hunt_sortie.spec.luau and hideouts.spec.luau: players, a car that
-- goes where it is put, drones that fly straight to where they are told, and vehicles
-- that are where they should be.

local roblox = require("@lune/roblox")
local serde = require("@lune/serde")
local Pretend = require("./roblox")
local PropsLook = require("./props")
local Puller = require("./puller")
local Vector3, CFrame = roblox.Vector3, roblox.CFrame

local HOME = CFrame.new(0, 3, 50)
-- On the wide map (ROGUE_WIDE=1) two of the places stand further out. The spots below
-- are written for the old ones, and move with them.
local IS_WIDE = require("@lune/process").env.ROGUE_WIDE == "1"
local function placed(to)
	if not IS_WIDE or typeof(to) ~= "Vector3" or to.X > -124 or to.X < -230 or (to.Z >= 120 and to.Z <= 300) then
		return to
	end
	return to + (if to.Z < 120 then Vector3.new(-297.5, 0, -14.5) else Vector3.new(-358.5, 0, 12.5))
end

local BULLET = { much = 1, isWeak = false, kind = "Sidearm", from = Vector3.new(0, 3, 50) }

local function setup(crew, options)
	local world = Pretend.new(".")
	world.services.Workspace:SetAttribute("HuntBlow", true) -- the bridges are gone: the jump
	world.isStudio = false
	local isWide = IS_WIDE or (options ~= nil and options.isWide)
	if isWide then
		world.services.Workspace:SetAttribute("WideMap", true)
	end
	if options and options.dress then
		world.useModels("Props")
		options.dress(world.files["src/server/Models/Props"], world)
	end
	local services = world.services
	local s = { world = world, said = {}, log = {}, drones = {}, targets = {}, fired = {}, parts = {}, stalls = 0, shots = 0, seated = {}, solids = {} }

	-- PEOPLE -----------------------------------------------------------------------
	local function body(player, at)
		local character = world.new("Model", "Character")
		local human = world.new("Humanoid", "Humanoid")
		human.Health = 100
		human.TakeDamage = function(self, amount)
			self.Health = math.max(0, self.Health - amount)
		end
		human.Parent = character
		for _, name in { "HumanoidRootPart", "UpperTorso" } do
			local part = world.new("Part", name)
			part.CFrame = at
			part.Parent = character
		end
		character.PivotTo = function(self, to)
			self.HumanoidRootPart.CFrame = to
			self.UpperTorso.CFrame = to
		end
		player.Character = character
	end
	s.players = {}
	for index = 1, crew or 1 do
		local player = world.addPlayer("P" .. index, index)
		player.GetNetworkPing = function()
			return 0
		end
		body(player, CFrame.new(index * 3, 3, 40))
		table.insert(s.players, player)
	end
	function s.at(player, to)
		to = placed(to)
		player.Character:PivotTo(if typeof(to) == "Vector3" then CFrame.new(to) else to)
	end
	function s.health(player)
		return player.Character.Humanoid.Health
	end
	-- Down, and back at the base a moment later.
	function s.die(player)
		s.leaveCar(player)
		player.Character.Humanoid.Health = 0
		world.run(1)
		body(player, CFrame.new(0, 3, 10))
	end

	-- THE CAR ------------------------------------------------------------------------
	local model = world.new("Model", "Car")
	local chassis = world.new("Part", "Chassis")
	chassis.CFrame = HOME
	chassis.Size = Vector3.new(6.6, 0.8, 13)
	chassis.Parent = model
	model.PrimaryPart = chassis
	model.Parent = services.Workspace
	local recovered = world.new("Part", "Recovered").Touched or world.new("Folder", "R").Changed
	local car = { model = model, Recovered = recovered, resets = 0 }
	function car:getSeated()
		local list = {}
		for _, player in s.seated do
			if player.Character.Humanoid.Health > 0 then
				table.insert(list, player)
			end
		end
		return list
	end
	-- Into the river (server/Car.luau): dead until it is put somewhere.
	function car:sink()
		car.isDown = true
		model:SetAttribute("Sunk", true)
	end
	function car:isSunk()
		return car.isDown == true
	end
	local function surface()
		car.isDown = nil
		model:SetAttribute("Sunk", nil)
	end
	function car:placeAt(at)
		surface()
		car.puts = (car.puts or 0) + 1
		s.drive(at.Position + Vector3.new(0, 3, 0))
	end
	function car:reset()
		car.resets += 1
		surface()
		for _, player in table.clone(s.seated) do
			s.leaveCar(player)
			s.at(player, Vector3.new(5, 3, 50))
		end
		chassis.CFrame = HOME
	end
	s.car = car
	function s.sit(player)
		table.insert(s.seated, player)
		player.Character.Humanoid.SeatPart = chassis
		s.at(player, chassis.CFrame)
	end
	function s.leaveCar(player)
		local at = table.find(s.seated, player)
		if at then
			table.remove(s.seated, at)
			player.Character.Humanoid.SeatPart = nil
			s.at(player, chassis.Position + Vector3.new(6, 0, 0))
		end
	end
	function s.drive(to)
		to = placed(to)
		chassis.CFrame = CFrame.new(to)
		for _, player in s.seated do
			s.at(player, chassis.CFrame)
		end
		world.run(0.1)
	end

	-- WHAT IT LEANS ON -----------------------------------------------------------------
	if not (options and options.dress) then
		PropsLook.use(world)
	end
	world.stubs["src/server/Credits"] = { add = function() end }
	world.stubs["src/server/Crisis"] = {
		isRunning = function() return true end,
		stall = function(seconds) s.stalls += seconds end,
	}
	world.stubs["src/server/Hazards"] = {
		makeDrone = function(start, parent)
			local drone = world.new("Model", "Drone")
			local core = world.new("Part", "Body")
			core.CFrame = CFrame.new(start)
			core.CanSetNetworkOwnership = function() return true end
			core.Parent = drone
			local align = world.new("AlignPosition")
			align.Position = start
			align.Parent = core
			world.new("AlignOrientation").Parent = core
			drone.Parent = parent
			local made = { model = drone, body = core, align = align, hits = 0 }
			table.insert(s.drones, made)
			return made
		end,
		dropDrone = function(drone)
			s.targets[drone.model] = nil
			drone.isDown = true
			drone.model:Destroy()
		end,
	}
	world.stubs["src/server/Sidearm"] = {
		track = function(target, _, onHit)
			s.targets[target] = onHit
		end,
		drop = function(target)
			s.targets[target] = nil
		end,
		firedAt = function(player)
			return s.fired[player] or -math.huge
		end,
	}
	world.stubs["src/server/Truck"] = {
		root = function() return nil end,
		getSeated = function() return {} end,
		reset = function() end,
		sink = function() end,
		isSunk = function() return false end,
		placeAt = function() end,
	}
	for key, value in (options and options.truck) or {} do
		world.stubs["src/server/Truck"][key] = value
	end
	world.stubs["src/server/TownCars"] = { all = function() return (options and options.town) or {} end }
	world.stubs["src/server/Upgrades"] = { has = function() return false end }
	world.stubs["src/server/RocketParts"] = {
		add = function(name) s.parts[name] = true end,
		has = function(name) return s.parts[name] == true end,
		count = function()
			local n = 0
			for _ in s.parts do
				n += 1
			end
			return n
		end,
		set = function() table.clear(s.parts) end,
		build = function() end,
	}

	-- The convoy: each body is where it is pulled to, with all that is welded to it.
	local ties = {}
	function s.pull_along()
		if not s.isConvoy then
			return
		end
		local sorties = services.Workspace.Sorties
		for _, item in sorties:GetDescendants() do
			if item:IsA("WeldConstraint") and item.Part0 and item.Part0.Name == "Root" and not ties[item] then
				ties[item] = item.Part0.CFrame:ToObjectSpace(item.Part1.CFrame)
			end
		end
		for _, root in sorties:GetDescendants() do
			if root.Name == "Root" and not root.Anchored then
				root.CFrame = CFrame.new(root.AlignPosition.Position) * root.AlignOrientation.CFrame.Rotation
			end
		end
		for item, offset in ties do
			if not item.Parent then
				ties[item] = nil
			elseif item.Part0.Parent and not item.Part1.Anchored then
				item.Part1.CFrame = item.Part0.CFrame * offset
			end
		end
	end

	-- PHYSICS, as little as will do ---------------------------------------------------------
	services.RunService.Heartbeat:Connect(function()
		for _, drone in s.drones do
			if not drone.isDown then
				drone.body.CFrame = CFrame.new(drone.align.Position)
			end
		end
		s.pull_along()
		for _, item in services.Workspace:GetDescendants() do
			if item.Name == "SortieCase" then
				local joint = item:FindFirstChildOfClass("Weld")
				if joint then
					item.CFrame = joint.Part0.CFrame * joint.C0
				end
			end
		end
	end)
	services.Workspace.Raycast = function(_, from, way, params)
		for _, item in s.walls or {} do
			local a = item.CFrame:PointToObjectSpace(from)
			local b = item.CFrame:PointToObjectSpace(from + way)
			local half, step = item.Size / 2, b - a
			local t0, t1 = 0, 1
			for _, axis in { "X", "Y", "Z" } do
				local d = if math.abs(step[axis]) < 1e-6 then 1e-6 else step[axis]
				local u, v = (-half[axis] - a[axis]) / d, (half[axis] - a[axis]) / d
				t0, t1 = math.max(t0, math.min(u, v)), math.min(t1, math.max(u, v))
			end
			if t0 < t1 and item.Parent then
				return { Instance = item, Position = from + way * t0 }
			end
		end
		return nil
	end

	local round = world.new("Folder", "Round")
	round.Parent = services.ReplicatedStorage
	s.round = round
	services.Workspace:SetAttribute("PlugTrail", "Cables")
	Puller.watch(world)
	-- Hazards.luau builds it before anything here, and its walkers come to the plant.
	services.Workspace.Terrain = services.Workspace.Terrain or world.new("Terrain", "Terrain")
	world.load("src/server/Raid").build(world.new("Model", "Room"), {
		folder = world.new("Folder", "Hazards"), round = round,
		push = function() end, damage = function() end, burn = function() end, reward = function() end, say = function() end,
		rootOf = function() return nil end,
		isOn = function() return true end, isEasy = function() return false end, oneShot = function() return false end,
	})
	local Sortie = world.load("src/server/Sortie")
	s.Sortie = Sortie
	Sortie.build(round, car, world.new("Model", "Rocket"))
	round.SortieAction.FireClient = function(_, _, what)
		if what == "Shot" then
			s.shots += 1
		end
	end
	s.Rules = world.load("src/shared/NestRules")
	if isWide then
		s.Rules.PLACES = world.load("src/shared/MapPlan").PLACES
	end

	-- THE HUNT ----------------------------------------------------------------------------
	s.plugs = { "STRIKE", "RADAR", "COMMS" }
	s.allowed, s.guards, s.wakes, s.chasers = 2, 2, 1, 1
	s.isStrike = true
	-- `mission` as in shared/Hideouts.luau, on the wide map only.
	function s.hunt(part, mission)
		s.isConvoy = mission == "Convoy"
		local function note(what)
			table.insert(s.log, what)
		end
		Sortie.hunt({
			part = part or "FUEL",
			plugs = function() return s.plugs end,
			allowed = function() return s.allowed end,
			guards = function() return s.guards end,
			wakes = function() return s.wakes end,
			chasers = function() return s.chasers end,
			onLeave = function()
				note("leave")
				return s.isStrike
			end,
			onPull = function(plug)
				note("pull " .. plug)
				return true
			end,
			onHome = function() note("home") end,
			onLost = function() note("lost") end,
			mission = mission,
			level = s.level,
			say = function(text) table.insert(s.said, text) end,
			onGone = function() note("gone") end,
			shut = s.shut,
			locked = s.locked,
			onRoad = function(way, isSeen)
				note(`road {way}{if isSeen then " seen" else ""}`)
				s.guards += s.more or 0 -- as HuntDay.guards counts them
				return s.more or 0
			end,
		})
		s.place = s.Rules.PLACES[part or "FUEL"]
		s.frame = s.Rules.frame(s.place)
		s.walls = {}
		for _, item in (s.nest() or world.new("Folder")):GetDescendants() do
			if item.CanCollide then
				table.insert(s.walls, item)
			end
		end
	end
	function s.nest()
		return services.Workspace.Sorties:FindFirstChild("Nest")
	end
	function s.case()
		return services.Workspace.Sorties:FindFirstChild("SortieCase")
	end
	function s.data()
		world.run(0.2)
		local text = round:GetAttribute("Sortie")
		return if text == "" then nil else serde.decode("json", text)
	end
	-- What the road brought is only of interest where EON has something ready.
	function s.logged(withRoads)
		local list = {}
		for _, what in s.log do
			if withRoads or not string.find(what, "^road") then
				table.insert(list, what)
			end
		end
		return table.concat(list, ", ")
	end
	function s.flying()
		local count = 0
		for _, drone in s.drones do
			count += if drone.model.Parent then 1 else 0
		end
		return count
	end
	function s.shootAll(player)
		for _ = 1, 40 do
			for _, onHit in table.clone(s.targets) do
				onHit(player or s.players[1], BULLET)
			end
		end
	end
	-- Wins the fight for it (support/puller.luau).
	function s.pull(plug, player)
		return Puller.pull(world, s.nest(), s.frame, player or s.players[1], plug)
	end
	function s.take(player)
		player = player or s.players[1]
		s.at(player, s.frame * CFrame.new(-8.5, 3, -4.5))
		world.run(0.05)
		local case = s.case()
		if not case or not case.ProximityPrompt.Enabled then
			return false
		end
		case.ProximityPrompt.Triggered:Fire(player)
		world.run(0.05)
		return player:GetAttribute("Burden") ~= nil
	end
	-- Over the trench to the landing.
	function s.go(site)
		s.sit(s.players[1])
		s.drive(Vector3.new(-75, 3, 73))
		s.drive(Vector3.new(-160, 3, 73))
	end
	function s.loadCar(player)
		s.at(player or s.players[1], chassis.Position + Vector3.new(6, 0, 0))
		world.run(0.1)
	end
	return s
end

return { setup = setup, IS_WIDE = IS_WIDE, HOME = HOME, BULLET = BULLET, placed = placed }
