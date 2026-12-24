--!nocheck
-- A body that dies (shared/FallPose.luau, client/Fallen.luau, server/Fallen.luau): it
-- stays whole, goes down onto the floor and not into it, lies still, and the picture is
-- black when the new one comes and never for longer. How it looks needs eyes.

local roblox = require("@lune/roblox")
local Pretend = require("./support/roblox")
local Body = require("./support/body")
local Puppet = require("./support/puppet")
local Vector3, CFrame, Enum = roblox.Vector3, roblox.CFrame, roblox.Enum

local TRUNK = { "LowerTorso", "UpperTorso", "Head" }

-- A world with walls: `walls` is a list of { from, to } boxes the rays run into.
local function withWalls(world, walls)
	local space = rawget(world.services.Workspace, "_").props
	local down = space.Raycast
	space.Raycast = function(self, from, way, ...)
		local best, at = nil, math.huge
		for _, wall in walls do
			local enter, leave = 0, 1
			for _, axis in { "X", "Y", "Z" } do
				if math.abs(way[axis]) < 1e-6 then
					if from[axis] < wall[1][axis] or from[axis] > wall[2][axis] then
						leave = -1
					end
				else
					local a, b = (wall[1][axis] - from[axis]) / way[axis], (wall[2][axis] - from[axis]) / way[axis]
					enter, leave = math.max(enter, math.min(a, b)), math.min(leave, math.max(a, b))
				end
			end
			if enter <= leave and enter > 0 and enter < at then
				best, at = wall, enter
			end
		end
		local floor = down(self, from, way, ...)
		if best and (not floor or at * way.Magnitude < floor.Distance) then
			return { Position = from + way * at, Distance = way.Magnitude * at, Instance = world.new("Part", "Wall") }
		end
		return floor
	end
end

return function(t)
	local world = Pretend.new(".")
	local FallPose = world.load("src/shared/FallPose")
	local GaitPose = world.load("src/shared/GaitPose")
	local places = {}
	for _, limb in Body.LIMBS do
		table.insert(places, { joint = limb[1], on = limb[2], part = limb[3], at = limb[4], own = limb[5] })
	end
	local function standing()
		local body = Body.new(GaitPose, 1)
		body.go(1, Vector3.zero)
		return body.state.pose
	end

	t.test("it goes down, never up again, and nothing jumps", function()
		local from = standing()
		for name, kind in FallPose.kinds do
			if kind.isSeated then
				continue
			end
			local last, high, lift = nil, math.huge, nil
			for frame = 0, math.ceil(kind.seconds * 60) + 6 do
				local pose = FallPose.pose(name, frame / 60, from)
				lift = FallPose.settle(lift, -FallPose.lowest(places, pose), 1 / 60)
				t.ok(-FallPose.lowest(places, pose) - lift < 0.2, `{name} {frame}: in the floor`)
				local parts = Body.parts(pose)
				for part, at in parts do
					if last and part ~= "HumanoidRootPart" then
						local gone = (at.Position + Vector3.new(0, lift, 0) - last[part]).Magnitude
						t.ok(gone < 0.62, `{name} {frame}: {part} went {gone}`)
					end
				end
				local chest = parts.UpperTorso.Position.Y + lift
				-- Once it is down it may settle.
				t.ok(chest < high + (if frame / 60 < kind.thud then 0.03 else 0.12), `{name} {frame}: up again`)
				high = math.min(high, chest)
				last = {}
				for part, at in parts do
					last[part] = at.Position + Vector3.new(0, lift, 0)
				end
			end
			t.ok(kind.thud <= kind.seconds)
		end
	end)

	t.test("lying it is flat on the floor, and no part of it is deep in it", function()
		for name, chestMost in { Front = 0.85, Back = 0.85, Fold = 2.7 } do
			local pose = FallPose.pose(name, 10, standing())
			local lift = -FallPose.lowest(places, pose)
			local parts = Body.parts(pose)
			t.ok(parts.UpperTorso.Position.Y + lift < chestMost, `{name}: chest {parts.UpperTorso.Position.Y + lift}`)
			t.ok(parts.UpperTorso.Position.Y + lift > 0.4, name)
			for part, at in parts do
				local box = FallPose.boxOf(part)
				if box then
					for corner = 0, 7 do
						local x = if corner % 2 == 0 then box[1].X else box[2].X
						local y = if corner // 2 % 2 == 0 then box[1].Y else box[2].Y
						local z = if corner // 4 == 0 then box[1].Z else box[2].Z
						local low = (at * Vector3.new(x, y, z)).Y + lift
						t.ok(low > -0.3, `{name}: {part} is {low} under the floor`)
					end
				end
			end
		end
		-- One on its face, one on its back.
		t.ok(Body.parts(FallPose.pose("Front", 10, standing())).UpperTorso.LookVector.Y < -0.9)
		t.ok(Body.parts(FallPose.pose("Back", 10, standing())).UpperTorso.LookVector.Y > 0.9)
	end)

	t.test("knees and elbows only shut the way they do", function()
		for name in FallPose.kinds do
			for frame = 12, 110 do
				local pose = FallPose.pose(name, frame / 60, standing())
				for _, joint in { "RK", "LK" } do
					local up = pose[joint].YVector
					t.ok(math.deg(math.atan2(up.Z, up.Y)) < 3, `{name} {frame}: {joint}`)
				end
			end
		end
	end)

	t.test("which way: on the way it was going, and only where there is room", function()
		t.eq(FallPose.choose(13, true, true, 1), "Front")
		t.eq(FallPose.choose(-9, true, true, 2), "Back")
		t.eq(FallPose.choose(0, true, true, 2), "Front")
		t.eq(FallPose.choose(0, true, true, 3), "Back")
		t.eq(FallPose.choose(13, false, true, 2), "Back")
		t.eq(FallPose.choose(-9, true, false, 2), "Front")
		t.eq(FallPose.choose(13, false, false, 2), "Fold")
	end)

	-- ON THE JOINTS

	t.test("shot on foot: down on the floor, in one piece, where it stood", function()
		local s = Puppet()
		local thuds = {}
		s.world.load("src/client/Fallen").onThud = function(at)
			table.insert(thuds, at)
		end
		s.go(1)
		local before = s.parts()
		s.die()
		s.go(1 / 60)
		local after = s.parts()
		t.ok((before.Head.Position - after.Head.Position).Magnitude < 0.5, "it starts from what it was doing")
		t.ok(s.root.Anchored, "your own is held at once")
		s.go(3)
		local parts = s.parts()
		for _, name in TRUNK do
			t.ok(parts[name].Position.Y < 1 and parts[name].Position.Y > 0.3, `{name} at {parts[name].Position.Y}`)
			t.ok((parts[name].Position * Vector3.new(1, 0, 1)).Magnitude < 3, name)
		end
		t.eq(#thuds, 1)
		t.ok(math.abs(thuds[1].Y) < 0.01, "heard on the floor")
		-- And it stays like that.
		local lying = parts.Head.Position
		s.go(1)
		t.ok((s.parts().Head.Position - lying).Magnitude < 0.01)
	end)

	t.test("a root part that tips over does not tip the body with it", function()
		local s = Puppet()
		s.go(0.5)
		s.die()
		s.go(1.8)
		local lying = s.parts().UpperTorso
		s.root.CFrame = CFrame.new(s.root.Position) * CFrame.Angles(0.5, 0, 0.3)
		s.go(1 / 60)
		t.ok((s.parts().UpperTorso.Position - lying.Position).Magnitude < 0.05)
	end)

	t.test("shot in the air: it comes down first, and is heard when it does", function()
		local s = Puppet()
		s.go(0.5)
		s.root.CFrame, s.root.Position = CFrame.new(0, 33, 0), Vector3.new(0, 33, 0)
		local thudAt
		s.world.load("src/client/Fallen").onThud = function(_, hard)
			thudAt, s.hard = s.world.clock, hard
		end
		s.die()
		local died = s.world.clock
		s.go(0.2)
		t.ok(s.parts().UpperTorso.Position.Y > 20)
		s.go(3)
		t.ok(s.parts().UpperTorso.Position.Y < 1)
		t.ok(thudAt - died > 0.5 and s.hard > 0.9)
	end)

	t.test("against a wall it folds up, by an edge it does not hang out over it", function()
		local s = Puppet(function(w)
			withWalls(w, { { Vector3.new(-9, 0, -2.5), Vector3.new(9, 9, -2) }, { Vector3.new(-9, 0, 2), Vector3.new(9, 9, 2.5) } })
		end)
		s.go(0.5)
		s.die()
		s.go(3)
		for _, name in TRUNK do
			local at = s.parts()[name].Position
			t.ok(math.abs(at.Z) < 1.9, `{name} at {at.Z}`)
		end
		-- A crate's top, three studs across and four high.
		s = Puppet(function(w)
			withWalls(w, { { Vector3.new(-1.5, 0, -1.5), Vector3.new(1.5, 4, 1.5) } })
		end)
		s.root.CFrame, s.root.Position = CFrame.new(0, 7, 0), Vector3.new(0, 7, 0)
		s.go(0.5)
		s.die()
		s.go(3)
		local head = s.parts().Head.Position
		t.ok(head.Y > 5 and math.abs(head.Z) < 2.2, `{head}`)
	end)

	t.test("in a seat it stays there and only slumps", function()
		local s = Puppet()
		s.human.Sit = true
		s.go(0.5)
		s.die()
		s.go(2)
		t.ok(not s.root.Anchored, "never held in the air while the car goes on")
		t.ok(s.motors.RH.Transform:FuzzyEq(s.THEIRS, 1e-3), "the legs as they were")
		t.ok(s.motors.R.Transform:FuzzyEq(s.THEIRS, 1e-3))
		t.ok(not s.motors.N.Transform:FuzzyEq(s.THEIRS, 1e-2), "the head is not")
	end)

	t.test("thrown out of the seat first: it lets go of the car once the server says so", function()
		local s = Puppet()
		s.go(0.5)
		s.die()
		s.go(0.1)
		t.ok(s.root.Anchored)
		s.world.new("Weld", "Slumped").Parent = s.root
		s.go(1)
		t.ok(not s.root.Anchored)
		t.ok(s.parts().UpperTorso.Position.Y > 2)
	end)

	t.test("into nothing, or switched off: left alone", function()
		local s = Puppet(function(w)
			rawget(w.services.Workspace, "_").props.Raycast = function() end
		end)
		s.go(0.2)
		s.die()
		s.go(1)
		t.ok(s.isTheirs() and not s.root.Anchored)
		s = Puppet(function(w)
			w.load("src/shared/FallPose").ENABLED = false
		end)
		s.go(0.2)
		s.die()
		s.go(1)
		t.ok(s.isTheirs() and not s.root.Anchored)
	end)

	t.test("somebody who joins later finds it lying, and hears nothing", function()
		local s = Puppet(function(w, s2)
			s2.human.Health = 0
			s2.me.Character:SetAttribute("DownSince", w.clock - 4)
		end)
		local count = 0
		s.world.load("src/client/Fallen").onThud = function()
			count += 1
		end
		s.go(0.3)
		t.ok(s.parts().UpperTorso.Position.Y < 1)
		t.eq(count, 0)
	end)

	-- THE BLACK

	local function shadeOf(s)
		local gui = s.me.PlayerGui.FallenBlack
		return if gui.Enabled then 1 - gui.Frame.BackgroundTransparency else 0
	end
	local function comeBack(s)
		local character = s.world.new("Model", "Character")
		local human = s.world.new("Humanoid", "Humanoid")
		human.Health, human.MaxHealth = 100, 100
		human.Parent = character
		local root = s.world.new("Part", "HumanoidRootPart")
		root.Parent = character
		s.me.Character = character
		s.me.CharacterAdded:Fire(character)
		return character
	end

	t.test("black before they are back, open again after, whatever the wait is", function()
		for _, wait in { 2, 3, 5, 9 } do
			local s = Puppet()
			s.world.services.Players.RespawnTime = wait
			s.world.load("src/client/Fallen").start()
			s.go(0.5)
			s.die()
			s.go(math.min(1.4, wait - 0.1))
			t.ok(shadeOf(s) < 0.05, `{wait}: the fall is seen`)
			if wait >= 4 then
				s.go(wait - 1.4 - 0.05)
				t.ok(shadeOf(s) > 0.99, `{wait}: black as the new body comes, {shadeOf(s)}`)
			end
			local character = comeBack(s)
			s.world.run(0.5)
			local gear = s.world.new("Model", "CrewGear")
			gear.Parent = character
			local before = shadeOf(s)
			s.world.run(0.1)
			t.ok(shadeOf(s) >= before - 0.05, "not until they are dressed")
			s.world.run(1.6)
			t.eq(shadeOf(s), 0)
			t.eq(s.me.PlayerGui.FallenBlack.Enabled, false)
		end
	end)

	t.test("a new body without a death is no black, and nobody is left in the dark", function()
		local s = Puppet()
		s.world.load("src/client/Fallen").start()
		comeBack(s)
		s.world.run(1)
		t.eq(shadeOf(s), 0)
		s = Puppet()
		s.world.load("src/client/Fallen").start()
		s.die()
		s.world.run(10)
		t.ok(shadeOf(s) > 0.99)
		s.world.run(6)
		t.eq(shadeOf(s), 0)
	end)

	-- THE SERVER

	local function serve()
		local w = Pretend.new(".")
		local player = w.addPlayer("P1", 1)
		local character = player.Character
		character.HumanoidRootPart.CFrame = CFrame.new(0, 3, 0)
		character.HumanoidRootPart.Anchored = false
		local chest = w.new("Part", "UpperTorso")
		chest.CanCollide = true
		chest.Parent = character
		w.load("src/server/Fallen").start()
		return w, character, character.Humanoid, character.HumanoidRootPart
	end

	t.test("the server keeps it whole and holds it where it fell", function()
		local w, character, human, root = serve()
		t.eq(human.BreakJointsOnDeath, false)
		human.Health = 0
		human.Died:Fire()
		t.eq(root.Anchored, true)
		t.eq(character.UpperTorso.CanCollide, false, "nobody trips over it")
		t.eq(character:GetAttribute("DownSince"), w.clock)
	end)

	t.test("in a seat: the body stays in it, and the seat is free at once", function()
		local w, character, human, root = serve()
		local seat = w.new("VehicleSeat", "DriverSeat")
		seat.CFrame = CFrame.new(0, 2, 0)
		seat.Parent = w.services.Workspace
		local joint = w.new("Weld", "SeatWeld")
		joint.Parent = seat
		human.SeatPart = seat
		seat.Occupant = human
		human.Health = 0
		human.Died:Fire()
		t.eq(root.Anchored, false)
		t.eq(seat:FindFirstChild("SeatWeld"), nil)
		local hold = root:FindFirstChild("Slumped")
		t.ok(hold and hold.Part0 == seat and hold.Part1 == root)
		t.ok((seat.CFrame * hold.C0).Position == root.CFrame.Position, "without a jump")
		t.eq(character.UpperTorso.Transparency, 0)
		seat.Occupant = w.new("Humanoid", "Humanoid")
		t.eq(character.UpperTorso.Transparency, 1, "out of the way of whoever sits down there")
	end)

	t.test("out of the seat a moment before, and into nothing", function()
		local w, _, human, root = serve()
		local seat = w.new("Seat", "PassengerSeat")
		seat.CFrame = CFrame.new(0, 2, 0)
		seat.Parent = w.services.Workspace
		human.SeatPart = seat
		human.SeatPart = nil
		human.Died:Fire()
		t.ok(root:FindFirstChild("Slumped"), "dying threw it out")
		w, _, human, root = serve()
		rawget(w.services.Workspace, "_").props.Raycast = function() end
		human.Died:Fire()
		t.eq(root.Anchored, false)
	end)
end
