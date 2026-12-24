--!nocheck
-- Being hurt (src/client/Hurt.luau): no bar and no number, edges that follow the wounds,
-- a hit from the side it came from, and nothing left on the screen once it is over.

local fs = require("@lune/fs")
local roblox = require("@lune/roblox")
local Pretend = require("./support/roblox")
local Vector3, Vector2, CFrame = roblox.Vector3, roblox.Vector2, roblox.CFrame

local AHEAD, BEHIND, LEFT, RIGHT = 1, 2, 3, 4

local function setup(isReduced)
	local world = Pretend.new(".")
	world.services.Lighting = world.new("Lighting", "Lighting")
	world.services.GuiService.ReducedMotionEnabled = isReduced == true
	local me = world.addPlayer("Me", 1)
	world.localPlayer = me
	world.services.Players.LocalPlayer = me
	local human = me.Character.Humanoid
	human.MaxHealth = 100
	local camera = world.new("Camera", "Camera")
	camera.CFrame = CFrame.lookAt(Vector3.new(0, 5, 10), Vector3.new(0, 3, 0)) -- ahead is -Z
	world.services.Workspace.CurrentCamera = camera
	local sorties, swarm = world.new("Folder", "Sorties"), world.new("Folder", "Swarm")
	swarm.Parent = sorties
	sorties.Parent = world.services.Workspace
	local Hurt = world.load("src/client/Hurt")
	Hurt.start()
	local s = { world = world, me = me, human = human, Hurt = Hurt, gui = me.PlayerGui.Hurt, drain = world.services.Lighting.HurtColor }
	function s.health(value)
		human.Health = value
		human.HealthChanged:Fire(value)
	end
	function s.drone(at, aim, target)
		local drone = world.new("Model", "Drone")
		local core = world.new("Part", "Body")
		core.CFrame, core.Position = CFrame.new(at), at
		core.Parent = drone
		drone:SetAttribute("Aim", aim)
		drone:SetAttribute("Target", target)
		drone.Parent = swarm
		return drone
	end
	function s.edges()
		local list = {}
		for index = 1, 4 do
			list[index] = if s.gui.Enabled then 1 - s.gui[`Edge{index}`].BackgroundTransparency else 0
		end
		return list
	end
	world.run(0.5)
	return s
end

return function(t)
	t.test("unhurt there is nothing at all", function()
		local s = setup()
		t.eq(s.gui.Enabled, false)
		t.eq(s.drain.Enabled, false)
	end)

	t.test("the worse it is the darker the edges, never shut, and the colour goes late", function()
		local s = setup()
		local lastDark, lastPale = -1, -1
		for health = 100, 0, -5 do
			local dark, pale = s.Hurt.look(health / 100)
			t.ok(dark >= lastDark and pale >= lastPale and dark < 0.8 and pale <= 0.6)
			lastDark, lastPale = dark, pale
		end
		local _, pale = s.Hurt.look(0.6)
		t.eq(pale, 0)
		-- Each shot of a guard can be told from the last.
		local before = 0
		for hits = 1, 4 do
			local dark = s.Hurt.look(1 - hits * 0.18)
			t.ok(dark - before > 0.12, `after {hits}`)
			before = dark
		end
	end)

	t.test("a hit comes in from the side it was fired from", function()
		for side, at in { [AHEAD] = Vector3.new(0, 9, -40), [BEHIND] = Vector3.new(0, 9, 40), [LEFT] = Vector3.new(-40, 9, 0), [RIGHT] = Vector3.new(40, 9, 0) } do
			local s = setup()
			s.drone(-at, "Follow", 1)
			s.drone(at, "Fire", 1)
			s.health(82)
			s.world.run(1 / 60)
			local edges = s.edges()
			for index, strength in edges do
				t.ok(index == side or strength < edges[side] - 0.3, `{side}: {index} is {strength}, not {edges[side]}`)
			end
			s.world.run(3)
			edges = s.edges()
			t.ok(math.abs(edges[AHEAD] - edges[LEFT]) < 0.02, "and evens out")
			t.ok(math.abs(edges[AHEAD] - s.Hurt.look(0.82)) < 0.03)
		end
	end)

	t.test("not known from where: all round, and no less", function()
		local s = setup()
		s.health(82)
		s.world.run(1 / 60)
		local edges = s.edges()
		t.ok(edges[1] > 0.25 and edges[1] == edges[4])
	end)

	t.test("healed, it is all gone, and the effect is off", function()
		local s = setup()
		s.health(20)
		s.world.run(2)
		t.ok(s.drain.Enabled and s.drain.Saturation < -0.4)
		for health = 21, 100 do
			s.health(health)
			s.world.run(1 / 30)
		end
		s.world.run(4)
		t.eq(s.gui.Enabled, false)
		t.eq(s.drain.Enabled, false)
	end)

	t.test("a new body starts without the old one's wounds, and a scene without any", function()
		local s = setup()
		s.health(0)
		s.world.run(1)
		s.me:SetAttribute("InScene", true)
		s.world.run(0.1)
		t.eq(s.gui.Enabled, false)
		t.eq(s.drain.Enabled, false)
		s.me:SetAttribute("InScene", nil)
		local character = s.world.new("Model", "Character")
		local human = s.world.new("Humanoid", "Humanoid")
		human.Health, human.MaxHealth = 100, 100
		human.Parent = character
		s.me.Character = character
		s.me.CharacterAdded:Fire(character)
		s.world.run(3)
		t.eq(s.gui.Enabled, false)
	end)

	t.test("reduced motion: nothing beats and nothing jumps", function()
		local s = setup(true)
		s.drone(Vector3.new(40, 9, 0), "Fire", 1)
		s.health(30)
		local last = 0
		for _ = 1, 240 do
			s.world.run(1 / 60)
			local edges = s.edges()
			t.ok(edges[1] == edges[4] and edges[1] >= last - 1e-6 and edges[1] - last < 0.03)
			last = edges[1]
		end
	end)

	t.test("no part of it can be pressed or covers a word, and Roblox's bar stays away", function()
		local s = setup()
		t.ok(s.gui.DisplayOrder < 0)
		for _, item in s.gui:GetDescendants() do
			t.ok(item.ClassName == "Frame" or item.ClassName == "UIGradient", item.ClassName)
		end
		for _, name in { "HuntHud", "SortieHud", "Hurt" } do
			t.eq(string.find(fs.readFile(`src/client/{name}.luau`), "CoreGuiType.Health", 1, true), nil, name)
		end
	end)
end
