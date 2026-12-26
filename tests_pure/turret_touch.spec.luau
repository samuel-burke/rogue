--!nocheck
-- The gun on the roof with thumbs (src/client/RoofTurret.luau). Samuel, Dec 26: "The turret
-- shoots on mobile anywhere you click. Is there a way to get off the turret?"
local roblox = require("@lune/roblox")
local Pretend = require("./support/roblox")
local Vector2, Vector3, CFrame, Enum = roblox.Vector2, roblox.Vector3, roblox.CFrame, roblox.Enum

local function setup(preferred)
	local world = Pretend.new(".")
	local s = { world = world, sent = {}, steps = {} }
	rawget(world.services.RunService, "_").props.BindToRenderStep = function(_, _, _, fn)
		table.insert(s.steps, fn)
	end
	local me = world.addPlayer("Me", 1)
	rawget(world.services.Players, "_").props.LocalPlayer = me
	s.me = me
	local input = world.services.UserInputService
	s.input = input
	rawget(input, "_").props.PreferredInput = Enum.PreferredInput[preferred]
	local camera = world.new("Camera", "Camera")
	camera.CFrame = CFrame.new()
	camera.ViewportSize = Vector2.new(750, 381)
	rawget(world.services.Workspace, "_").props.CurrentCamera = camera
	s.camera = camera
	world.services.Workspace.Raycast = function() end
	local gui = me:FindFirstChild("PlayerGui") or world.new("Folder", "PlayerGui")
	gui.Parent = me
	for _, name in { "Cinema", "Foley", "GunFx", "GunSound" } do
		world.stubs["src/client/" .. name] = setmetatable({ unseen = function() return world.new("Folder", "Unseen") end }, { __index = function() return function() end end })
	end
	local round = world.new("Folder", "Round")
	local ask = world.new("RemoteEvent", "Turret")
	ask.FireServer = function(_, what)
		table.insert(s.sent, what)
	end
	ask.Parent = round
	world.new("UnreliableRemoteEvent", "TurretSeen").Parent = round
	world.load("src/client/RoofTurret").start(world.new("Folder", "Room"), round)
	function s.go(seconds)
		for _ = 1, math.ceil(seconds * 60) do
			world.run(1 / 60)
			for _, step in s.steps do
				step(1 / 60)
			end
		end
	end
	function s.touch(x, y)
		return { UserInputType = Enum.UserInputType.Touch, Position = Vector3.new(x, y, 0), Delta = Vector3.new(20, 0, 0) }
	end
	function s.count(what)
		local count = 0
		for _, one in s.sent do
			count += if one == what then 1 else 0
		end
		return count
	end
	me:SetAttribute("Turret", 1)
	s.go(0.5)
	s.thumbs = gui:FindFirstChild("TurretThumbs")
	return s
end

return function(t)
	t.test("a thumb on the view aims and does not fire, FIRE fires and aims, LEAVE leaves", function()
		local s = setup("Touch")
		t.ok(s.thumbs.Enabled, "the buttons are there")
		local thumb = s.touch(500, 200)
		local was = s.camera.CFrame.LookVector
		s.input.InputBegan:Fire(thumb, false)
		s.input.InputChanged:Fire(thumb, false)
		s.go(1)
		t.eq(s.count("Fire"), 0)
		t.ok((s.camera.CFrame.LookVector - was).Magnitude > 0.05, "it turned")
		-- The other thumb on the trigger, while the first still aims.
		local finger = s.touch(610, 260)
		s.input.InputBegan:Fire(finger, true)
		s.thumbs.Trigger.InputBegan:Fire(finger)
		s.go(0.6)
		local fired = s.count("Fire")
		t.ok(fired >= 2, `{fired} shots`)
		s.input.InputEnded:Fire(thumb, false)
		s.go(0.4)
		t.ok(s.count("Fire") > fired, "still held")
		s.input.InputEnded:Fire(finger, true)
		fired = s.count("Fire")
		s.go(0.5)
		t.eq(s.count("Fire"), fired)
		s.thumbs.Leave.Activated:Fire()
		t.eq(s.count("Leave"), 1)
		s.me:SetAttribute("Turret", nil)
		t.ok(not s.thumbs.Enabled, "gone with it")
	end)

	t.test("with a mouse there are no buttons, and it fires as before", function()
		local s = setup("KeyboardAndMouse")
		t.ok(not s.thumbs.Enabled)
		s.input.InputBegan:Fire({ UserInputType = Enum.UserInputType.MouseButton1 }, false)
		s.go(0.5)
		t.ok(s.count("Fire") >= 1)
		s.input.InputBegan:Fire({ UserInputType = Enum.UserInputType.Keyboard, KeyCode = Enum.KeyCode.E }, false)
		t.eq(s.count("Leave"), 1)
	end)
end
