--!nocheck
-- The player's side of the gun, the drones' look and the markers, run for a few
-- seconds in a pretend Roblox at phone size: nothing breaks, a held FIRE hits
-- what is near the middle, and it is all gone when nothing can be shot.

local roblox = require("@lune/roblox")
local serde = require("@lune/serde")
local Pretend = require("./support/roblox")
local Vector3, Vector2, CFrame, Enum = roblox.Vector3, roblox.Vector2, roblox.CFrame, roblox.Enum

local function setup(input)
	local world = Pretend.new(".")
	local function no() end
	local steps, sent, played = {}, {}, {}
	local run = rawget(world.services.RunService, "_").props
	run.BindToRenderStep = function(_, _, _, fn)
		table.insert(steps, fn)
	end
	local me = world.addPlayer("Me", 1)
	world.localPlayer = me
	rawget(world.services.Players, "_").props.LocalPlayer = me
	for _, name in { "RightHand", "RightUpperArm", "RightLowerArm", "UpperTorso" } do
		local p = world.new("Part", name)
		p.CFrame = CFrame.new(0, 3, 44)
		p.Position = p.CFrame.Position
		p.Parent = me.Character
	end
	local root = me.Character.HumanoidRootPart
	root.CFrame = CFrame.new(0, 3, 44)
	root.Position = root.CFrame.Position
	me.Character.Humanoid.MoveDirection = Vector3.zero

	local camera = world.new("Camera", "Camera")
	camera.CFrame = CFrame.lookAt(Vector3.new(2, 6, 36), Vector3.new(0, 30, 90))
	camera.ViewportSize = Vector2.new(750, 381)
	camera.FieldOfView = 70
	local cam = rawget(camera, "_").props
	cam.WorldToViewportPoint = function(self, at)
		local p = self.CFrame:PointToObjectSpace(at)
		local half = 381 / 2 / math.tan(math.rad(35))
		return Vector3.new(375 + p.X / -p.Z * half, 190.5 - p.Y / -p.Z * half, -p.Z)
	end
	cam.ViewportPointToRay = function(self)
		return { Origin = self.CFrame.Position, Direction = self.CFrame.LookVector }
	end
	local space = rawget(world.services.Workspace, "_").props
	space.CurrentCamera = camera
	space.Raycast = no
	space.Terrain = world.new("Terrain", "Terrain")
	space.Terrain.Parent = world.services.Workspace
	local ui = rawget(world.services.UserInputService, "_").props
	ui.PreferredInput = input
	ui.MouseIconEnabled = true
	ui.GetMouseLocation = function()
		return Vector2.new(375, 190)
	end
	world.services.Lighting = world.new("Lighting", "Lighting")
	world.services.Debris = { AddItem = no }
	world.stubs["src/client/Foley"] = { at = function(name)
		table.insert(played, name)
	end }
	world.stubs["src/client/Mix"] = { bus = function()
		return world.new("AudioFader", "Bus")
	end }
	world.stubs["src/client/Cinema"] = { shake = no, kick = no, flash = no, blur = no }
	world.stubs["src/client/Sounds"] = { play = function(name)
		table.insert(played, name)
	end }
	world.stubs["src/client/Pack"] = { loop = no }
	world.stubs["src/client/DutyHud"] = { place = function(way)
		return Vector2.new(375, 190) + way
	end }
	world.stubs["src/client/MoreHazardsHud"] = { start = no, announce = no, mark = no, warning = no }

	local round = world.new("Folder", "Round")
	for _, name in { "Shoot", "ShotSeen", "HazardAction", "HazardPush" } do
		world.new("RemoteEvent", name).Parent = round
	end
	round.Shoot.OnServerEvent:Connect(function(_, eye, way, model)
		table.insert(sent, { eye = eye, way = way, model = model })
	end)
	local room = world.new("Model", "CommandRoom")
	local hazards = world.new("Folder", "Hazards")
	hazards.Parent = room
	room.Parent = world.services.Workspace

	local drone = world.new("Model", "Drone")
	drone:SetAttribute("Kind", "Bomber")
	drone:SetAttribute("Health", 1)
	local body = world.new("Part", "Body")
	body.Size = Vector3.new(2, 1, 3)
	body.Position = Vector3.new(1, 31, 90)
	body.Parent = drone
	world.new("PointLight", "PointLight").Parent = body
	world.new("Beam", "Beam").Parent = body
	drone.Parent = hazards
	local tagged = { drone }
	rawget(world.services.CollectionService, "_").props.GetTagged = function()
		return table.clone(tagged)
	end
	local s = { world = world, me = me, camera = camera, round = round, hazards = hazards, drone = drone, sent = sent, played = played, tagged = tagged, room = room }
	function s.frames(count)
		for _ = 1, count do
			world.clock += 1 / 60
			for _, fn in steps do
				fn(1 / 60)
			end
			world.services.RunService.RenderStepped:Fire(1 / 60)
			world.services.RunService.PreSimulation:Fire(1 / 60)
		end
	end
	function s.load()
		world.load("src/client/Sidearm").start(round)
		world.load("src/client/DroneFx").start(room, round)
		world.load("src/client/HazardHud").start(room, round)
		s.frames(12)
	end
	return s
end

return function(t)
	t.test("on a phone, holding FIRE near a drone hits it, and the view comes back", function()
		local s = setup(Enum.PreferredInput.Touch)
		s.load()
		local button = s.me.PlayerGui.SidearmFire.Trigger
		t.eq(button.Visible, true)
		local before = s.camera.CFrame.LookVector
		local thumb = { UserInputType = Enum.UserInputType.Touch, Position = Vector3.new(600, 260, 0) }
		button.InputBegan:Fire(thumb)
		s.frames(60)
		t.ok(#s.sent >= 6 and #s.sent <= 8, `{#s.sent} shots in a second`)
		local hits = 0
		for _, shot in s.sent do
			hits += if shot.model == s.drone then 1 else 0
		end
		t.ok(hits >= #s.sent - 2, `{hits} of {#s.sent} hit`)
		t.eq(s.sent[1].model, s.drone, "the first one does")
		t.eq(s.me:GetAttribute("Firing"), true)
		s.world.services.UserInputService.InputEnded:Fire(thumb)
		s.frames(90)
		t.eq(#s.sent <= 8, true, "it stops")
		t.eq(s.me:GetAttribute("Firing"), nil)
		-- The pull brought it nearer the drone, not away.
		local to = (s.drone.Body.Position - s.camera.CFrame.Position).Unit
		t.ok(s.camera.CFrame.LookVector:Dot(to) >= before:Dot(to) - 1e-3)
	end)

	t.test("sliding the thumb that fires turns the view", function()
		local s = setup(Enum.PreferredInput.Touch)
		s.load()
		s.drone.Body.Position = Vector3.new(80, 31, 90)
		local from = s.camera.CFrame.LookVector
		local thumb = { UserInputType = Enum.UserInputType.Touch, Position = Vector3.new(600, 260, 0) }
		s.me.PlayerGui.SidearmFire.Trigger.InputBegan:Fire(thumb)
		thumb.Position = Vector3.new(660, 260, 0)
		s.world.services.UserInputService.InputChanged:Fire(thumb)
		s.frames(2)
		local right = from:Cross(Vector3.yAxis)
		t.ok(s.camera.CFrame.LookVector:Dot(right) > 0.2, "to the right")
	end)

	t.test("the way it points is never past straight up", function()
		local s = setup(Enum.PreferredInput.Touch)
		s.load()
		local thumb = { UserInputType = Enum.UserInputType.Touch, Position = Vector3.new(600, 260, 0) }
		s.me.PlayerGui.SidearmFire.Trigger.InputBegan:Fire(thumb)
		for step = 1, 20 do
			thumb.Position = Vector3.new(600, 260 - step * 40, 0)
			s.world.services.UserInputService.InputChanged:Fire(thumb)
			s.frames(1)
		end
		t.ok(s.camera.CFrame.LookVector.Y < 0.98, s.camera.CFrame.LookVector.Y)
	end)

	t.test("the clip empties, reloads by itself and goes on", function()
		local s = setup(Enum.PreferredInput.Gamepad)
		s.load()
		t.eq(s.me.PlayerGui.SidearmFire.Trigger.Visible, false)
		s.world.services.UserInputService.InputBegan:Fire({ UserInputType = Enum.UserInputType.Gamepad1, KeyCode = Enum.KeyCode.ButtonR2 }, false)
		s.frames(math.ceil(60 * 2.6))
		t.eq(#s.sent, 16)
		t.eq(s.me.PlayerGui.SidearmAim.Enabled, true)
		s.frames(60 * 2)
		t.ok(#s.sent > 20, #s.sent)
	end)

	t.test("nothing to shoot, no gun: not on the screen and not in the hand", function()
		local s = setup(Enum.PreferredInput.KeyboardAndMouse)
		s.load()
		t.eq(s.me.PlayerGui.SidearmAim.Enabled, true)
		table.clear(s.tagged)
		s.frames(12)
		t.eq(s.me.PlayerGui.SidearmAim.Enabled, false)
		s.world.services.UserInputService.InputBegan:Fire({ UserInputType = Enum.UserInputType.MouseButton1 }, false)
		s.frames(30)
		t.eq(#s.sent, 0)
	end)

	t.test("not at a console, not with an extinguisher", function()
		for _, name in { "InPanel", "Tool", "HeldSince" } do
			local s = setup(Enum.PreferredInput.Touch)
			s.me:SetAttribute(name, if name == "HeldSince" then s.world.clock else if name == "Tool" then "Extinguisher" else true)
			s.load()
			t.eq(s.me.PlayerGui.SidearmFire.Trigger.Visible, false, name)
		end
	end)

	t.test("the markers say what failed and where a bomber is going", function()
		local s = setup(Enum.PreferredInput.Touch)
		s.load()
		local clock = s.world.clock
		s.round:SetAttribute("Hazards", serde.encode("json", {
			{ id = 1, kind = "Fire", x = 0, y = 0, z = -20, endsAt = clock + 7, level = 0, what = "FRIED SERVER" },
			{ id = 2, kind = "Bomber", x = 27, y = 40, z = 52, endsAt = clock + 14, level = 0, what = "THE POWER LINE" },
			{ id = 3, kind = "Spy", x = 0, y = 8, z = 54, endsAt = 0, level = 0 },
		}))
		-- One of them has its marker at a time (alarms_once.spec.luau).
		local Nearest = s.world.load("src/client/Nearest")
		s.frames(5)
		t.eq(#Nearest.hazards, 3)
		local words = {}
		for id = 1, 3 do
			Nearest.hazard = id
			s.frames(1)
			local up = 0
			for _, frame in s.me.PlayerGui.HazardMarkers:GetChildren() do
				up += if frame.Visible then 1 else 0
				for _, label in if frame.Visible then frame:GetDescendants() else {} do
					if label.ClassName == "TextLabel" then
						words[label.Text] = true
					end
				end
			end
			t.eq(up, 1)
		end
		t.ok(words["FRIED SERVER  7"], "fire")
		t.ok(words["BOMBER  14"], "bomber")
		t.ok(words["HEADS FOR THE POWER LINE"], "where to")
		t.ok(words["SPY DRONE"], "spy")
		local klaxons = 0
		for _, name in s.played do
			klaxons += if name == "Klaxon" then 1 else 0
		end
		t.eq(klaxons, 2, "a spy says nothing")
	end)

	t.test("being seen shows, a surge and a blast do no harm", function()
		local s = setup(Enum.PreferredInput.Touch)
		s.load()
		s.me:SetAttribute("Spied", true)
		s.frames(30)
		t.eq(s.me.PlayerGui.Spied.Frame.Visible, true)
		s.me:SetAttribute("Spied", nil)
		s.frames(60)
		t.eq(s.me.PlayerGui.Spied.Frame.Visible, false)
		s.round:SetAttribute("Surge", s.world.clock)
		local boom = s.world.new("Explosion", "Explosion")
		boom.Position = Vector3.new(0, 6, 60)
		s.world.services.Workspace.ChildAdded:Fire(boom)
		s.world.run(2)
		s.drone:SetAttribute("Hits", 2)
		s.frames(5)
		t.eq(s.drone.Body.Beam.Enabled, false, "the red line goes with it")
	end)
end
