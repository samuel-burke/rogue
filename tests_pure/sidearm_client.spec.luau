--!nocheck
-- The player's side of the guns, the drones' look and the markers, run for a few
-- seconds in a pretend Roblox at phone size: nothing breaks, a held FIRE hits
-- what is near the middle, and it is all gone when nothing can be shot.

local roblox = require("@lune/roblox")
local serde = require("@lune/serde")
local Pretend = require("./support/roblox")
local Vector3, Vector2, CFrame, Enum = roblox.Vector3, roblox.Vector2, roblox.CFrame, roblox.Enum

local function setup(input, how)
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
	for _, name in { "LowerTorso", "UpperTorso", "Head", "RightUpperArm", "RightLowerArm", "RightHand", "LeftUpperArm", "LeftLowerArm", "LeftHand" } do
		local p = world.new("Part", name)
		p.CFrame = CFrame.new(0, 3, 44)
		p.Position = p.CFrame.Position
		p.Size = Vector3.new(1, 0.8, 1)
		p.Parent = me.Character
		if name ~= "LowerTorso" then
			local joint = world.new("Motor6D", "Joint")
			joint.C0 = CFrame.new(if string.find(name, "Upper") then 0.5 else 0, 0.4, 0)
			joint.C1 = CFrame.new(0, -0.4, 0)
			joint.Parent = p
		end
	end
	-- What the server would have put there (Items.luau).
	local function hold(kind)
		for _, item in me.Character:GetChildren() do
			if item:GetAttribute("Gun") then
				item:Destroy()
			end
		end
		me:SetAttribute("InHand", kind)
		me:SetAttribute("Drawn", kind)
		if not kind then
			return
		end
		local Kinds = world.load("src/shared/ItemKinds")
		local model = world.new("Model", kind)
		model:SetAttribute("Gun", kind)
		for index, spec in Kinds.Kinds[kind].pieces do
			local p = world.new("Part", if index == 1 then "Body" else spec.name or "Piece")
			p.Size, p.Transparency = spec.size, 0
			p.CFrame = me.Character.RightHand.CFrame * Kinds.hold(me.Character.RightHand.Size) * spec.at
			p.Position = p.CFrame.Position
			local joint = world.new("Weld", "Weld")
			joint.Part0, joint.Part1 = me.Character.RightHand, p
			joint.C0 = Kinds.hold(me.Character.RightHand.Size) * spec.at
			joint.Parent = p
			p.Parent = model
			if index == 1 then
				model.PrimaryPart = p
			end
		end
		model.Parent = me.Character
	end
	me:SetAttribute("Carrying", serde.encode("json", { { kind = "Flashlight", slot = 1 }, { kind = "Sidearm", slot = 2 } }))
	hold(if how == nil then "Sidearm" else how or nil)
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
	ui.MouseBehavior = Enum.MouseBehavior.Default
	ui.MouseDeltaSensitivity = 1
	ui.GetMouseLocation = function()
		return Vector2.new(375, 190)
	end
	world.services.Lighting = world.new("Lighting", "Lighting")
	world.services.Debris = { AddItem = no }
	world.stubs["src/client/WarMachines"] = { shape = function() return nil end }
	world.stubs["src/client/Foley"] = { at = function(name)
		table.insert(played, name)
	end }
	world.stubs["src/client/Mix"] = { bus = function()
		return world.new("AudioFader", "Bus")
	end, hold = no, allow = function(name)
		table.insert(played, name) -- a shot with a file of its own asks here before it sounds
		return true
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
	round.Shoot.OnServerEvent:Connect(function(_, eye, way, hits)
		local first = hits[1]
		table.insert(sent, { eye = eye, way = way, hits = hits, model = first and first[1], isWeak = first and first[2] })
	end)
	local asked = {}
	local drop = world.new("RemoteEvent", "ItemsDrop")
	drop.Parent = world.services.ReplicatedStorage
	drop.OnServerEvent:Connect(function(_, what)
		table.insert(asked, what)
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
	body.AssemblyLinearVelocity = Vector3.zero
	local eye = world.new("Part", "Eye")
	eye.Size = Vector3.new(0.5, 0.3, 0.2)
	eye.Position = Vector3.new(1, 30.9, 88.6)
	eye.Parent = drone
	drone:SetAttribute("Weak", "Eye")
	world.new("PointLight", "PointLight").Parent = body
	world.new("Beam", "Beam").Parent = body
	drone.Parent = hazards
	local tagged = { drone }
	rawget(world.services.CollectionService, "_").props.GetTagged = function()
		return table.clone(tagged)
	end
	local s = { world = world, me = me, camera = camera, round = round, hazards = hazards, drone = drone, sent = sent, played = played, tagged = tagged, room = room, asked = asked, hold = hold, ui = ui }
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
	function s.press(what, isDown)
		local input = if what == "Left" then { UserInputType = Enum.UserInputType.MouseButton1 }
			elseif what == "Right" then { UserInputType = Enum.UserInputType.MouseButton2 }
			else { UserInputType = Enum.UserInputType.Keyboard, KeyCode = Enum.KeyCode[what] }
		local signal = if isDown == false then world.services.UserInputService.InputEnded else world.services.UserInputService.InputBegan
		signal:Fire(input, false)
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
	t.test("on a phone FIRE hits what it points at, and nothing beside it moves the view or the shot", function()
		for _, aside in { 0, 9 } do
			local s = setup(Enum.PreferredInput.Touch)
			s.load()
			local button = s.me.PlayerGui.SidearmFire.Trigger
			t.eq(button.Visible, true)
			s.camera.CFrame = CFrame.lookAt(s.camera.CFrame.Position, s.drone.Body.Position) * CFrame.Angles(0, math.rad(aside), 0)
			local before = s.camera.CFrame.LookVector
			local thumb = { UserInputType = Enum.UserInputType.Touch, Position = Vector3.new(600, 260, 0) }
			button.InputBegan:Fire(thumb)
			s.frames(60)
			t.ok(#s.sent >= 4 and #s.sent <= 6, `{#s.sent} shots in a second`)
			local hits = 0
			for _, shot in s.sent do
				hits += if shot.model == s.drone then 1 else 0
			end
			if aside == 0 then
				t.eq(s.sent[1].model, s.drone, "the first one does")
			else
				t.eq(hits, 0, "beside it")
			end
			t.eq(s.me:GetAttribute("Firing"), true)
			s.world.services.UserInputService.InputEnded:Fire(thumb)
			s.frames(90)
			t.eq(#s.sent <= 6, true, "it stops")
			t.eq(s.me:GetAttribute("Firing"), nil)
			t.ok(s.camera.CFrame.LookVector:Dot(before) > 0.9999, "the kick comes back, and nothing pulls")
		end
	end)

	t.test("with a thumb: the slot lights up, a tap fires, holding aims, and it loads by itself", function()
		local s = setup(Enum.PreferredInput.Touch, false)
		s.load()
		s.frames(20)
		local button = s.me.PlayerGui.SidearmFire.Trigger
		t.eq(button.Visible, false)
		t.eq(s.me:GetAttribute("GunWanted"), true, "a drone, and the gun is on the belt")
		s.hold("Sidearm")
		s.frames(30)
		t.eq(s.me:GetAttribute("GunWanted"), nil)
		t.eq(button.Visible, true)
		local input = s.world.services.UserInputService
		local thumb = { UserInputType = Enum.UserInputType.Touch, Position = Vector3.new(600, 260, 0) }
		local function tap()
			button.InputBegan:Fire(thumb)
			s.frames(3)
			input.InputEnded:Fire(thumb)
			s.frames(9)
		end
		for _ = 1, 9 do
			tap()
		end
		t.eq(#s.sent, 9)
		t.ok(s.camera.FieldOfView > 69, "a tap does not aim")
		button.InputBegan:Fire(thumb)
		s.frames(40)
		t.ok(s.camera.FieldOfView < 55, "holding does")
		input.InputEnded:Fire(thumb)
		s.frames(60)
		t.ok(s.camera.FieldOfView > 69, "and lets go again")
		local fired = #s.sent
		t.ok(fired < 16)
		s.frames(60 * 4)
		t.eq(s.me.PlayerGui.GunCounter.TextLabel.Text, "16", "full again")
		t.eq(#s.sent, fired)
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
		s.frames(math.ceil(60 * 3.6))
		t.eq(#s.sent, 16)
		t.eq(s.me.PlayerGui.SidearmAim.Enabled, true)
		s.frames(60 * 2)
		t.ok(#s.sent > 17, #s.sent)
	end)

	-- Without a gun, and with MOUSE_LOOK on as it is, see pointer.spec.luau.
	t.test("with the mouse look switched off, a mouse is the aim while a gun is out, and a pointer again when it is not", function()
		local s = setup(Enum.PreferredInput.KeyboardAndMouse)
		s.world.load("src/client/Pointer").MOUSE_LOOK = false
		s.load()
		t.eq(s.ui.MouseBehavior, Enum.MouseBehavior.LockCenter)
		t.eq(s.ui.MouseIconEnabled, false)
		t.eq(s.me.PlayerGui.SidearmAim.Enabled, true)
		for _, name in { "InPanel", "InScene", "InMenu" } do
			s.me:SetAttribute(name, true)
			s.frames(2)
			t.eq(s.ui.MouseBehavior, Enum.MouseBehavior.Default, name)
			t.eq(s.ui.MouseIconEnabled, true, name)
			s.me:SetAttribute(name, nil)
			s.frames(2)
			t.eq(s.ui.MouseBehavior, Enum.MouseBehavior.LockCenter, name)
		end
		s.world.services.UserInputService.TextBoxFocused:Fire()
		s.frames(2)
		t.eq(s.ui.MouseBehavior, Enum.MouseBehavior.Default, "while they type")
		s.world.services.UserInputService.TextBoxFocusReleased:Fire()
		s.hold(nil)
		s.frames(2)
		t.eq(s.ui.MouseBehavior, Enum.MouseBehavior.Default)
		t.eq(s.me.PlayerGui.SidearmAim.Enabled, false)
	end)

	t.test("it can be fired at nothing at all, once it is in the hand", function()
		local s = setup(Enum.PreferredInput.KeyboardAndMouse)
		table.clear(s.tagged)
		s.load()
		s.press("Left")
		s.frames(2)
		s.press("Left", false)
		s.frames(30)
		t.eq(#s.sent, 1, "one press, one shot")
		t.eq(#s.sent[1].hits, 0)
	end)

	t.test("an empty hand draws the sidearm if a drone is near, and does nothing if not", function()
		local s = setup(Enum.PreferredInput.KeyboardAndMouse, false)
		s.load()
		t.ok((s.me:GetAttribute("GunHint") or "") == "", "nothing says to draw it")
		s.press("Left")
		s.frames(5)
		t.eq(#s.sent, 0)
		t.eq(s.asked[1], 2)
		s.drone.Body.Position = Vector3.new(0, 60, 210)
		s.frames(12)
		s.press("Left")
		t.eq(#s.asked, 1, "too far off to matter")
		s.me:SetAttribute("InHand", "Crowbar")
		s.drone.Body.Position = Vector3.new(0, 30, 90)
		s.frames(12)
		s.press("Left")
		t.eq(#s.asked, 1, "not out of a hand that is full")
	end)

	t.test("right aims: closer, slower, and it all goes back", function()
		local s = setup(Enum.PreferredInput.KeyboardAndMouse)
		s.camera.Focus = CFrame.lookAt(s.camera.CFrame.Position, Vector3.new(0, 30, 90)) * CFrame.new(0, 0, -9)
		s.load()
		s.me.Character.Humanoid.WalkSpeed = 24
		local from, focus = s.camera.CFrame, s.camera.Focus.Position
		s.press("Right")
		for _ = 1, 40 do
			s.camera.CFrame = from -- as Roblox's own camera does each frame
			s.camera.FieldOfView = 70
			s.frames(1)
		end
		t.ok(math.abs(s.camera.FieldOfView - 48) < 0.5, s.camera.FieldOfView)
		local away = (s.camera.CFrame.Position - focus).Magnitude
		t.ok(away < 6 and away > 3, away)
		t.ok(s.ui.MouseDeltaSensitivity < 0.7)
		t.ok(s.me.Character.Humanoid.WalkSpeed <= 10)
		t.eq(s.me:GetAttribute("Firing"), true, "the body faces the aim")
		s.press("Right", false)
		for _ = 1, 40 do
			s.camera.CFrame = from
			s.camera.FieldOfView = 70
			s.frames(1)
		end
		t.eq(s.camera.FieldOfView, 70)
		t.eq(s.ui.MouseDeltaSensitivity, 1)
		t.ok((s.camera.CFrame.Position - from.Position).Magnitude < 0.01)
	end)

	t.test("a shot at the eye says so, one at the body does not", function()
		local s = setup(Enum.PreferredInput.KeyboardAndMouse)
		s.load()
		local at = s.camera.CFrame.Position
		s.camera.CFrame = CFrame.lookAt(at, s.drone.Eye.Position)
		s.frames(1)
		s.press("Left")
		s.camera.CFrame = CFrame.lookAt(at, s.drone.Eye.Position)
		s.frames(1)
		s.press("Left", false)
		t.eq(s.sent[1].model, s.drone)
		t.eq(s.sent[1].isWeak, true)
		s.frames(60)
		s.press("Left")
		s.camera.CFrame = CFrame.lookAt(at, s.drone.Body.Position + Vector3.new(1.4, 0.6, 0))
		s.frames(1)
		t.eq(s.sent[2].model, s.drone)
		t.eq(s.sent[2].isWeak, false)
	end)

	t.test("the shotgun: pumped between shots, loaded shell by shell, all that is in front", function()
		local s = setup(Enum.PreferredInput.KeyboardAndMouse, "Shotgun")
		s.drone.Body.Position = Vector3.new(2, 9, 55)
		s.drone.Eye.Position = Vector3.new(2, 9, 54)
		s.camera.CFrame = CFrame.lookAt(Vector3.new(2, 6, 36), Vector3.new(2, 9, 55))
		s.load()
		s.press("Left")
		s.frames(60)
		s.press("Left", false)
		t.eq(#s.sent, 2, "held, one each time it is pumped")
		t.eq(s.sent[1].model, s.drone)
		s.press("R")
		s.frames(125)
		t.eq(s.me.PlayerGui.GunCounter.TextLabel.Text, "6")
		s.drone.Body.Position = Vector3.new(2, 9, 130)
		s.press("Left")
		s.frames(2)
		t.eq(#s.sent[3].hits, 0, "out of its reach")
	end)

	t.test("in first person the gun and two arms are there, and gone again after", function()
		local s = setup(Enum.PreferredInput.KeyboardAndMouse)
		s.camera.Focus = s.camera.CFrame * CFrame.new(0, 0, -0.5)
		s.load()
		local view = s.camera:FindFirstChild("GunView")
		t.ok(view, "nothing there")
		t.eq(#view:GetChildren(), 12 + 6)
		s.press("Left")
		s.frames(20)
		s.press("Left", false)
		s.press("R")
		s.frames(30)
		s.press("Right")
		s.frames(90)
		-- Down the sights: the front one in the middle.
		local sight
		for _, part in view:GetChildren() do
			sight = if part.Name == "Sight" then part else sight
		end
		local at = s.camera.CFrame:PointToObjectSpace(sight.CFrame.Position)
		t.ok(math.abs(at.X) < 0.05 and math.abs(at.Y) < 0.08, tostring(at))
		s.camera.Focus = s.camera.CFrame * CFrame.new(0, 0, -9)
		s.frames(2)
		t.eq(s.camera:FindFirstChild("GunView"), nil)
	end)

	t.test("somebody else's shots are seen and heard", function()
		local s = setup(Enum.PreferredInput.KeyboardAndMouse)
		s.load()
		s.round.ShotSeen.OnClientEvent:Fire(s.me, Vector3.new(0, 30, 90), "Shotgun")
		s.round.ShotSeen.OnClientEvent:Fire(s.me, Vector3.new(0, 30, 90), "Rubbish")
		s.frames(5)
		t.ok(table.find(s.played, "ShotgunFar"))
	end)

	t.test("a drone that comes down smokes, and lands with a crash", function()
		local s = setup(Enum.PreferredInput.KeyboardAndMouse)
		s.load()
		s.drone:SetAttribute("Health", 0.4)
		t.ok(s.drone.Body:FindFirstChild("Hurt"))
		s.drone:SetAttribute("Hits", 2)
		s.drone.Body.AssemblyLinearVelocity = Vector3.new(0, -30, 0)
		s.world.run(0.5)
		s.drone.Body.AssemblyLinearVelocity = Vector3.zero
		s.world.run(0.5)
		t.ok(table.find(s.played, "DroneCrash"))
	end)

	t.test("a driver alone fires with the mouse, slower, never down the sights; not with a passenger", function()
		local function count(beside, input)
			local s = setup(input or Enum.PreferredInput.KeyboardAndMouse, false)
			local car = s.world.new("Model", "Car")
			car:SetAttribute("PassengerId", beside)
			local seat = s.world.new("VehicleSeat", "DriverSeat")
			seat.Parent = car
			s.me.Character.Humanoid.SeatPart = seat
			s.load()
			local lens = s.camera.FieldOfView
			s.press("Right")
			s.press("Left")
			s.frames(120)
			t.eq(s.camera.FieldOfView, lens)
			return #s.sent
		end
		local shots = count(0)
		t.ok(shots >= 4 and shots <= 6, `{shots} in two seconds`)
		t.eq(count(77), 0)
	end)

	t.test("a passenger holds the rifle's trigger, and without one it is the sidearm", function()
		local function count(kinds)
			local s = setup(Enum.PreferredInput.KeyboardAndMouse, false)
			local list = {}
			for slot, kind in kinds do
				table.insert(list, { kind = kind, slot = slot })
			end
			s.me:SetAttribute("Carrying", serde.encode("json", list))
			s.me.Character.Humanoid.SeatPart = s.world.new("Seat", "PassengerSeat")
			s.load()
			s.press("Left")
			s.frames(90)
			return #s.sent
		end
		local rifle, sidearm = count({ "Flashlight", "Sidearm", "Rifle" }), count({ "Flashlight", "Sidearm" })
		t.ok(rifle >= 12 and rifle <= 16, `{rifle} in a second and a half`)
		t.ok(sidearm >= 1 and sidearm < rifle, `{sidearm} with the sidearm`)
	end)

	t.test("a driver on a pad or a phone pulls a trigger of its own, and has to aim", function()
		for _, how in { "Gamepad", "Touch" } do
			local s = setup(Enum.PreferredInput[how], false)
			local car = s.world.new("Model", "Car")
			car:SetAttribute("PassengerId", 0)
			local seat = s.world.new("VehicleSeat", "DriverSeat")
			seat.Parent = car
			s.me.Character.Humanoid.SeatPart = seat
			s.load()
			-- Looking well past it, as somebody does who drives.
			local at = s.drone.Body.Position
			local eye = s.camera.CFrame.Position
			local aside = CFrame.lookAt(eye, at) * CFrame.Angles(0, math.rad(20), 0)
			s.camera.CFrame = aside
			local input = s.world.services.UserInputService
			input.InputBegan:Fire({ KeyCode = Enum.KeyCode.ButtonR2, UserInputType = Enum.UserInputType.Gamepad1 }, false)
			s.frames(60)
			t.eq(#s.sent, 0, "the gas is not the trigger")
			local press = if how == "Touch" then { UserInputType = Enum.UserInputType.Touch, Position = Vector3.new(660, 170, 0) } else { KeyCode = Enum.KeyCode.ButtonY, UserInputType = Enum.UserInputType.Gamepad1 }
			if how == "Touch" then
				local trigger = s.me.PlayerGui.SidearmFire.Trigger
				t.eq(trigger.Visible, true)
				t.ok(trigger.Position.Y.Offset < -200, "clear of the pedals")
				trigger.InputBegan:Fire(press)
			else
				input.InputBegan:Fire(press, false)
			end
			s.frames(600)
			local shots, hits = #s.sent, 0
			for _, one in s.sent do
				hits += if #one.hits > 0 then 1 else 0
			end
			t.ok(shots >= 14, `{how} {shots} shots`)
			t.eq(hits, 0, `{how}: beside it`)
			t.ok(s.camera.CFrame.LookVector:Dot(aside.LookVector) > 0.99, "the road stays in view")
			input.InputEnded:Fire(press)
			local before = #s.sent
			s.frames(60)
			t.eq(#s.sent, before, how)
		end
	end)

	t.test("not at a console, not with an extinguisher", function()
		for _, name in { "InPanel", "Tool", "HeldSince" } do
			local s = setup(Enum.PreferredInput.Touch)
			s.me:SetAttribute(name, if name == "HeldSince" then s.world.clock else if name == "Tool" then "Extinguisher" else true)
			s.load()
			t.eq(s.me.PlayerGui.SidearmFire.Trigger.Visible, false, name)
		end
	end)

	t.test("no words hang in the air: a dot at most, and nothing on what is in sight", function()
		local s = setup(Enum.PreferredInput.Touch)
		s.load()
		local clock = s.world.clock
		s.round:SetAttribute("Hazards", serde.encode("json", {
			{ id = 1, kind = "Fire", x = 0, y = 0, z = -20, endsAt = clock + 7, level = 0, what = "FRIED SERVER" },
			{ id = 2, kind = "Bomber", x = 27, y = 40, z = 52, endsAt = clock + 14, level = 0, what = "THE BASE" },
			{ id = 3, kind = "Spy", x = 0, y = 8, z = 54, endsAt = 0, level = 0 },
		}))
		s.frames(5)
		for _, frame in s.me.PlayerGui.HazardMarkers:GetChildren() do
			t.ok(frame.Size.X.Offset <= 12, frame.Name)
			for _, inst in frame:GetDescendants() do
				t.ok(inst.ClassName ~= "TextLabel", frame.Name)
			end
		end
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
