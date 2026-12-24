--!nocheck
-- How bodies stand and go (src/shared/GaitPose.luau, src/client/Gait.luau): a foot
-- that is down stays where it is, legs bend the way legs do, nothing jumps, and the
-- moves, the gun and the seats still come first.

local roblox = require("@lune/roblox")
local Pretend = require("./support/roblox")
local Body = require("./support/body")
local Vector3, CFrame, Enum = roblox.Vector3, roblox.CFrame, roblox.Enum

local SIDES = { "Right", "Left" }
local FALL = -196.2

return function(t)
	local world = Pretend.new(".")
	local Gait = world.load("src/shared/GaitPose")

	local function bodyAt(v, seconds, seed)
		local body = Body.new(Gait, seed)
		body.go(1, Vector3.zero)
		body.go(seconds or 1.5, v)
		return body
	end
	-- The angle between two turns, in degrees.
	local function between(a, b)
		local _, angle = (a:Inverse() * b):ToAxisAngle()
		return math.deg(math.abs(angle))
	end
	-- Around a joint's own X, with everything else that is in it.
	local function bendOf(cf)
		local y = cf.YVector
		return math.deg(math.atan2(y.Z, y.Y)), math.abs(cf.XVector.X - 1) < 1e-3
	end
	local function lowest(body)
		local parts, low = Body.parts(body.state.pose), math.huge
		for _, side in SIDES do
			local toe, heel = Body.boot(parts, side)
			low = math.min(low, toe.Y, heel.Y)
		end
		return low + body.y
	end

	t.test("the steps fit the legs: not a shuffle, not a leap", function()
		local last = 0
		for speed = 1, 40 do
			local length, travel, duty = Gait.stance(speed, 1)
			t.ok(length > last, `shorter at {speed}`)
			last = length
			t.ok(travel <= 2.5 and duty > 0.15 and duty < 0.63, `{speed}: {travel} {duty}`)
			t.ok(speed / length < 5.6, `{speed / length} steps a second at {speed}`)
		end
		local _, _, duty = Gait.stance(3, 1)
		t.ok(duty > 0.5, "slow is a walk, with a foot down all the time")
	end)

	t.test("a foot that is down does not slide", function()
		local ways = { Vector3.new(0, 0, -5), Vector3.new(0, 0, -13), Vector3.new(0, 0, -24), Vector3.new(13, 0, 0), Vector3.new(0, 0, 13), Vector3.new(-9, 0, -9) }
		for _, v in ways do
			local body = bodyAt(v)
			local state = body.state
			local share = 0.74 + 0.26 * math.clamp(-state.wayZ, 0, 1)
			local _, _, duty = Gait.stance(state.speed, share)
			local from, worst, downs = {}, 0, 0
			for _ = 1, 480 do
				body.frame(1 / 480, v)
				local parts = Body.parts(state.pose)
				for index, side in SIDES do
					local u = (state.phase + (index - 1) * 0.5) % 1
					local toe, heel = Body.boot(parts, side)
					if u >= duty then
						from[side] = nil
						continue
					end
					-- Whichever end carries it: the middle, while it is flat.
					local isToe = toe.Y < heel.Y - 0.01
					local isHeel = heel.Y < toe.Y - 0.01
					local at = if isToe then toe elseif isHeel then heel else (toe + heel) / 2
					local kind = if isToe then "toe" elseif isHeel then "heel" else "flat"
					at = Vector3.new(at.X + body.x, 0, at.Z + body.z)
					if not from[side] or from[side].kind ~= kind then
						from[side] = { kind = kind, at = at }
						downs += 1
					end
					worst = math.max(worst, (at - from[side].at).Magnitude)
				end
			end
			t.ok(downs > 4, `{downs}`)
			t.ok(worst < 0.12, `{v}: slides {worst}`)
		end
	end)

	t.test("no foot goes into the ground, and one of them is near it", function()
		for seed = 1, 6 do
			local body = Body.new(Gait, seed)
			local low, high = math.huge, -math.huge
			local function look()
				local at = lowest(body)
				low, high = math.min(low, at), math.max(high, at)
			end
			body.go(6, Vector3.zero, nil, look)
			t.ok(low > -0.03 and high < 0.05, `standing: {low} to {high}`)
			body.go(1, Vector3.zero, { spin = 4 }, look)
			for speed = 1, 24 do
				body.go(0.15, Vector3.new(0, 0, -speed), nil, look)
			end
			body.go(0.7, Vector3.new(0, 0, -30), nil, look)
			body.go(0.7, Vector3.new(13, 0, 0), nil, look)
			body.go(0.7, Vector3.new(0, 0, 13), nil, look)
			body.go(1, Vector3.zero, nil, look)
			t.ok(low > -0.1, `goes {low} into it`)
			t.ok(high < 0.45, `floats {high}`)
		end
	end)

	t.test("knees shut backwards only, elbows forwards only, and ankles stay on", function()
		for _, v in { Vector3.zero, Vector3.new(0, 0, -6), Vector3.new(0, 0, -13), Vector3.new(0, 0, -24), Vector3.new(13, 0, 0), Vector3.new(0, 0, 13) } do
			local body = Body.new(Gait, 3)
			local function look()
				for _, side in { "R", "L" } do
					local pose = body.state.pose
					local knee, isHinge = bendOf(pose[side .. "K"])
					t.ok(isHinge, "a knee turned sideways")
					t.ok(knee < 0 and knee > -130, `{v}: knee {knee}`)
					local elbow = bendOf(pose[side .. "E"])
					t.ok(elbow > 0 and elbow < 125, `{v}: elbow {elbow}`)
					local ankle = bendOf(pose[side .. "A"])
					t.ok(ankle > -75 and ankle < 55, `{v}: ankle {ankle}`)
				end
			end
			body.go(2, v, nil, look)
			body.go(0.3, v, { up = 34, pull = FALL }, look)
			body.go(1, v, nil, look)
			body.go(1, Vector3.zero, { climb = 6 }, look)
		end
	end)

	t.test("faster is only a little different, all the way from a walk to a run", function()
		local last
		for step = 0, 90 do
			local v = Vector3.new(0, 0, -(4 + step * 0.25))
			local body = bodyAt(v)
			body.untilPhase(0.2, v)
			local pose = table.clone(body.state.pose)
			for name, cf in last or {} do
				t.ok(between(cf, pose[name]) < 9, `{name} jumps {between(cf, pose[name])} at {v}`)
			end
			last = pose
		end
	end)

	t.test("nothing jumps from one frame to the next, whatever it does", function()
		local body = Body.new(Gait, 2)
		local last
		local function look()
			for name, cf in last or {} do
				local by = between(cf, body.state.pose[name])
				t.ok(by < 28, `{name} jumps {by} at {body.state.speed}, phase {body.state.phase}`)
				t.ok((cf.Position - body.state.pose[name].Position).Magnitude < 0.2, name)
			end
			last = table.clone(body.state.pose)
		end
		body.go(1, Vector3.zero, nil, look)
		-- As View.luau has it: the first step at 6, then up by 45 a second.
		for speed = 6, 24, 0.75 do
			body.go(1 / 60, Vector3.new(0, 0, -speed), nil, look)
		end
		body.go(1, Vector3.new(0, 0, -24), nil, look)
		body.go(0.34, Vector3.new(0, 0, -24), { up = 34, pull = FALL }, look)
		body.go(1, Vector3.new(0, 0, -20), nil, look)
		for speed = 20, 0, -3 do
			body.go(1 / 60, Vector3.new(0, 0, -speed), nil, look)
		end
		body.go(1, Vector3.zero, nil, look)
		body.go(1, Vector3.zero, { spin = 6 }, look)
		body.go(0.34, Vector3.zero, { up = 34, pull = FALL }, look)
		body.go(1, Vector3.zero, nil, look)
		body.go(1, Vector3.zero, { climb = 8 }, look)
		body.go(0.5, Vector3.zero, nil, look)
	end)

	t.test("a landing bends the knees by how far it fell, and they come up again", function()
		local function deepest(seconds)
			local body = Body.new(Gait, 1)
			body.go(1, Vector3.zero)
			local rest = body.state.pose.R.Y
			body.go(seconds, Vector3.zero, { up = 0, pull = FALL })
			local low = 0
			body.go(0.4, Vector3.zero, nil, function()
				low = math.min(low, body.state.pose.R.Y - rest)
			end)
			body.go(1, Vector3.zero)
			t.ok(math.abs(body.state.pose.R.Y - rest) < 0.05, "it stays down")
			return -low
		end
		local step, jump, storey = deepest(0.08), deepest(0.18), deepest(0.4)
		t.ok(step < 0.1, `a step down: {step}`)
		t.ok(jump > 0.12 and jump < 0.45, `a jump: {jump}`)
		t.ok(storey > jump + 0.2 and storey < 0.95, `a long fall: {storey}`)
	end)

	t.test("standing it is never quite still, never quite even, and no two are alike", function()
		local one, two = Body.new(Gait, 1), Body.new(Gait, 2)
		one.go(3, Vector3.zero)
		two.go(3, Vector3.zero)
		local before = table.clone(one.state.pose)
		t.ok(between(one.state.pose.RE, one.state.pose.LE) > 1, "both arms the same")
		t.ok(between(one.state.pose.RK, one.state.pose.LK) > 3, "both legs the same")
		t.ok(between(one.state.pose.W, two.state.pose.W) > 0.3, "the same as the next one")
		one.go(1, Vector3.zero)
		t.ok(between(before.W, one.state.pose.W) > 0.1, "like a statue")
		t.eq(one.state.steps, 0, "and nobody hears it")
	end)

	t.test("turning on the spot the feet stay, then step after it, one at a time", function()
		local body = Body.new(Gait, 1)
		body.go(1, Vector3.zero)
		local lifted, both = 0, 0
		body.go(1.5, Vector3.zero, { spin = 2 }, function()
			local up = (if body.state.right.t < 1 then 1 else 0) + (if body.state.left.t < 1 then 1 else 0)
			lifted += if up > 0 then 1 else 0
			both += if up == 2 then 1 else 0
		end)
		t.ok(lifted > 10, "it turns like a plate")
		t.eq(both, 0)
		body.go(1, Vector3.zero)
		for _, foot in { body.state.right, body.state.left } do
			local off = (foot.yaw - math.deg(body.yaw) + 180) % 360 - 180
			t.ok(math.abs(off) < 45, `a foot is still turned {off}`)
		end
	end)

	t.test("one step is counted for each foot that lands", function()
		local v = Vector3.new(0, 0, -13)
		local body = bodyAt(v)
		local before = body.state.steps
		body.go(2, v)
		local want = 26 / Gait.stepLength(13)
		t.ok(math.abs(body.state.steps - before - want) <= 1, `{body.state.steps - before} for {want}`)
	end)

	t.test("the gun's chest stays with the gun, wherever the hips are turned", function()
		local GunPose = world.load("src/shared/GunPose")
		local chest = CFrame.Angles(0.2, 0.1, 0)
		for _, degrees in { -50, 0, 50 } do
			local hip = CFrame.new(0, -0.2, 0) * CFrame.Angles(0, math.rad(degrees), 0)
			t.ok(between(hip.Rotation * GunPose.over(hip, chest), chest) < 0.1, `{degrees}`)
		end
	end)

	-- ON THE JOINTS: client/Moves.luau with a body that has some.
	local function play()
		local w = Pretend.new(".")
		w.stubs["src/client/Cinema"] = {
			isPlaying = function()
				return false
			end,
			isShort = function()
				return w.isShort == true
			end,
		}
		w.stubs["src/client/MoveProps"] = { hold = function() end, cue = function() end }
		local me = w.addPlayer("Me", 1)
		rawget(w.services.Players, "_").props.LocalPlayer = me
		rawget(w.services.Players, "_").props.GetPlayerByUserId = function()
			return me
		end
		local character = me.Character
		character.Parent = w.services.Workspace
		local human, root = character.Humanoid, character.HumanoidRootPart
		human.HipHeight, human.Sit, human.PlatformStand, human.MoveDirection = 2, false, false, Vector3.zero
		human.GetState = function()
			return Enum.HumanoidStateType.Running
		end
		root.Size, root.CFrame = Vector3.new(2, 2, 1), CFrame.new(0, 3, 0)
		local motors = {}
		for _, limb in Body.LIMBS do
			local part = w.new("Part", limb[3])
			part.Size = if string.find(limb[3], "Foot") then Vector3.new(1, 0.3, 1) else Vector3.one
			part.Parent = character
			local motor = w.new("Motor6D", limb[1])
			motor.Part1, motor.C0, motor.C1, motor.Transform = part, CFrame.new(limb[4]), CFrame.new(limb[5]), CFrame.identity
			motor.Parent = part
			motors[limb[1]] = motor
		end
		local camera = w.new("Camera", "Camera")
		camera.CFrame = CFrame.new(0, 5, 10)
		w.services.Workspace.CurrentCamera = camera
		local room, round = w.new("Model", "Room"), w.new("Folder", "Round")
		w.new("Folder", "Consoles").Parent = room
		w.new("Folder", "Hazards").Parent = room
		local Moves = w.load("src/client/Moves")
		Moves.start(room, round)
		local s = { world = w, me = me, human = human, root = root, motors = motors, camera = camera, Moves = Moves, Gait = w.load("src/client/Gait") }
		-- What Roblox's own animation says, written before every frame.
		local THEIRS = CFrame.Angles(0.7, 0, 0)
		s.THEIRS = THEIRS
		function s.go(seconds, v)
			root.AssemblyLinearVelocity = v or Vector3.zero
			for _ = 1, math.floor(seconds * 60 + 0.5) do
				w.clock += 1 / 60
				root.CFrame += (v or Vector3.zero) / 60
				root.Position = root.CFrame.Position
				for _, motor in motors do
					motor.Transform = THEIRS
				end
				w.services.RunService.PreSimulation:Fire(1 / 60)
			end
		end
		function s.isTheirs()
			for _, motor in motors do
				if between(motor.Transform, THEIRS) > 0.1 then
					return false
				end
			end
			return true
		end
		return s
	end

	t.test("a body that does nothing else stands and walks our way", function()
		local s = play()
		s.go(1)
		t.ok(not s.isTheirs())
		t.ok(between(s.motors.RS.Transform, s.THEIRS) > 15)
		t.eq(s.Gait.footfalls(s.me.Character), 0)
		s.go(1, Vector3.new(0, 0, -13))
		t.ok(s.Gait.footfalls(s.me.Character) >= 2)
		-- The sizes were read from the body.
		local parts = {}
		for name, motor in s.motors do
			parts[name] = motor.Transform
		end
		local toe, heel = Body.boot(Body.parts(parts), "Right")
		t.ok(math.min(toe.Y, heel.Y) > -3.1)
	end)

	t.test("seats, scenes, far away and the off switch: Roblox's own, as before", function()
		local s = play()
		s.go(1)
		s.human.Sit = true
		s.go(0.5)
		t.ok(s.isTheirs(), "in a seat")
		t.eq(s.Gait.footfalls(s.me.Character), nil)
		s.human.Sit = false
		s.go(0.5)
		t.ok(not s.isTheirs(), "and up again")
		s.root.Anchored = true
		s.go(0.5)
		t.ok(s.isTheirs(), "held in a place")
		s.root.Anchored = false
		s.me:SetAttribute("InScene", true)
		s.go(0.1)
		t.ok(s.isTheirs(), "in a scene")
		s.me:SetAttribute("InScene", nil)
		s.camera.CFrame = CFrame.new(0, 5, 400)
		s.go(0.1)
		t.ok(s.isTheirs(), "far away")
		s.camera.CFrame = CFrame.new(0, 5, 10)
		s.go(0.5)
		t.ok(not s.isTheirs())
		s.human.GetState = function()
			return Enum.HumanoidStateType.Swimming
		end
		s.go(0.5)
		t.ok(s.isTheirs(), "in the water")
		s.human.GetState = function()
			return Enum.HumanoidStateType.Running
		end
		s.Gait.ENABLED = false
		s.go(0.5)
		t.ok(s.isTheirs(), "switched off")
		-- The dead go down our way (fallen.spec.luau), unless that is off as well.
		s.world.load("src/shared/FallPose").ENABLED = false
		s.human.Health = 0
		s.go(0.1)
		t.ok(s.isTheirs())
	end)

	t.test("a move wins over the walk, and gives the body back", function()
		local s = play()
		local MoveData = s.world.load("src/shared/MoveData")
		s.go(1)
		s.Moves.play("SmashHold", nil)
		s.go(0.75 + 0.17)
		local track = MoveData.tracks("SmashHold")
		local elbow = MoveData.sample(track.RE, 0.17)
		local bend = bendOf(s.motors.RE.Transform)
		t.ok(math.abs(bend - elbow.X) < 6, `{bend}, not {elbow.X}`)
		s.Moves.stop()
		s.go(0.6)
		t.ok(bendOf(s.motors.RE.Transform) < 35)
		t.ok(not s.isTheirs())
	end)

	t.test("what is written after it, like the gun's arms, is left alone", function()
		local s = play()
		s.go(1)
		local arm = CFrame.Angles(1.5, 0, 0)
		s.motors.RS.Transform = arm -- Sidearm.luau, later in the same frame
		t.ok(between(s.motors.RS.Transform, arm) < 0.01)
		s.go(1 / 60)
		t.ok(between(s.motors.RS.Transform, arm) > 40, "and is not taken for Roblox's own")
	end)

	t.test("falling and landing are seen from the floor below", function()
		local s = play()
		s.go(0.5)
		s.root.CFrame = CFrame.new(0, 12, 0)
		s.go(0.2, Vector3.new(0, -20, 0))
		local inAir = s.motors.RS.Transform
		t.ok(s.root.CFrame.Y > 5)
		s.root.CFrame = CFrame.new(0, 3, 0)
		s.go(2)
		t.ok(between(inAir, s.motors.RS.Transform) > 8, "the arms come up in the air")
		t.eq(s.Gait.footfalls(s.me.Character), 1, "and it is heard to land")
	end)

	t.test("a figure on the menu stands our way", function()
		local s = play()
		local model = s.me.Character:Clone()
		model.Name = "MenuCrew"
		for _, item in model:GetDescendants() do
			if item.ClassName == "Motor6D" then
				item.Part1 = item.Parent
			end
		end
		model.HumanoidRootPart.Anchored = true
		model.Parent = s.world.services.Workspace
		t.ok(s.Gait.stand(model, 3))
		s.go(0.2)
		t.ok(between(model.RightUpperArm.RS.Transform, CFrame.identity) > 1)
		model:Destroy()
		s.go(0.1)
	end)
end
