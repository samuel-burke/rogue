--!nocheck
-- How the car drives (src/shared/CarRide.luau), on a road with just enough
-- physics round it (support/track.luau), and the driver's camera
-- (src/client/CarCamera.luau). How it feels is for Studio.

local roblox = require("@lune/roblox")
local Pretend = require("./support/roblox")
local Track = require("./support/track")
local Vector3, CFrame = roblox.Vector3, roblox.CFrame

local function near(t, value, goal, by, message)
	t.ok(math.abs(value - goal) <= by, `{message or ""}: {value}, wanted {goal} give or take {by}`)
end
local function turned(a, b)
	return math.deg(math.acos(math.clamp(a:Dot(b), -1, 1)))
end

return function(t)
	t.test("the numbers that the roads are laid out by (docs/DRIVING.md)", function()
		local car = Track.new(Track.flat)
		local at = {}
		car.drive(4, { go = true }, function()
			for _, speed in { 60, 100, 118 } do
				at[speed] = at[speed] or (car.speed() >= speed and -car.cframe.Position.Z or nil)
			end
		end)
		near(t, at[60], 15, 3, "to 60")
		near(t, at[100], 61, 5, "to 100")
		near(t, at[118], 137, 10, "to 118")
		near(t, car.speed(), 120, 1, "top speed")
		car.drive(2, { go = true, boost = true })
		near(t, car.speed(), 185, 1, "boosted")
		car = Track.new(Track.flat, { speed = 120 })
		car.drive(3, { brake = true }, function()
			return car.speed() < 3
		end)
		near(t, -car.cframe.Position.Z, 43, 4, "stopping")
	end)

	t.test("today's three trenches are cleared from a stand, and missed when crawling", function()
		for _, trench in { { 4, 44 }, { 6, 64 }, { 6, 56 } } do
			local function run(input, speed)
				local car = Track.new(Track.jump(trench[1], 24, trench[2]), { z = 24 + 64, speed = speed })
				local fell = car.drive(5, input, function()
					return car.cframe.Position.Y < -2 or car.cframe.Position.Z < -trench[2] - 60
				end)
				return fell and car.cframe.Position.Y > 0
			end
			t.ok(run({ go = true }), `{trench[2]} on the gas`)
			t.ok(run({ go = true, boost = true }), `{trench[2]} on the boost`)
			local slow = Track.new(Track.jump(trench[1], 24, trench[2]), { z = 30, speed = 50 })
			slow.drive(2, {})
			t.ok(slow.cframe.Position.Y < 0, "coasting up it is not enough")
		end
	end)

	t.test("a jump: nose up off the ramp, nose down to meet the road, down hard, and it does not bounce off", function()
		for _, fps in { 30, 60, 144 } do
			local car = Track.new(Track.jump(6, 24, 64), { z = 60, speed = 120 })
			local up, down, low, high = 0, 0, 0, 0
			for _ = 1, fps * 3 do
				car.step({ go = true }, 1 / fps)
				local nose = math.deg(math.asin(car.cframe.LookVector.Y))
				up, down = math.max(up, nose), math.min(down, nose)
				if car.count("Land") > 0 then
					low = math.min(low, car.cframe.Position.Y - 1.6)
					if car.time > 1.7 then
						high = math.max(high, car.cframe.Position.Y - 1.6)
					end
				end
			end
			t.ok(up > 10 and up < 20, `{fps}: nose up {up}`)
			t.ok(down < -2 and down > -15, `{fps}: nose down {down}`)
			t.eq(car.count("Land"), 1, `{fps}: lands once`)
			t.eq(car.count("Crash"), 0, `{fps}: that is no crash`)
			t.ok(low < -0.3 and low > -1.3, `{fps}: the springs give {low}`)
			t.ok(high < 0.3, `{fps}: bounces {high}`)
			near(t, car.speed(), 120, 3, `{fps}: it keeps its speed`)
		end
	end)

	t.test("still when it stands, level at every speed", function()
		local car = Track.new(Track.flat)
		car.drive(2, {})
		near(t, car.cframe.Position.Y, 1.6, 0.01)
		near(t, car.velocity.Magnitude, 0, 0.05)
		car.drive(5, { go = true, boost = true })
		near(t, car.cframe.Position.Y, 1.6, 0.05)
		t.ok(car.cframe.UpVector.Y > 0.99)
	end)

	t.test("the body squats, dives and leans out of the corner", function()
		local car = Track.new(Track.flat)
		car.drive(0.35, { go = true })
		t.ok(car.cframe.LookVector.Y > 0.05, "squats")
		car = Track.new(Track.flat, { speed = 110 })
		car.drive(0.35, { brake = true })
		t.ok(car.cframe.LookVector.Y < -0.05, "dives")
		car = Track.new(Track.flat, { speed = 110 })
		car.drive(0.6, { go = true, steer = 1 })
		t.ok(car.cframe.RightVector.Y > 0.04, "right turn, leans left")
		t.ok(car.cframe.LookVector.X > 0.3, "and it does go right")
		t.ok(turned(car.velocity.Unit, car.cframe.LookVector) < 14, "without sliding away")
	end)

	t.test("a drift: only braking in a turn starts it, it holds its speed, fills the tank, and it catches", function()
		local car = Track.new(Track.flat, { speed = 110, gas = 20 })
		car.drive(0.3, { brake = true })
		t.eq(car.motion.drift, 0, "straight on is only braking")
		car = Track.new(Track.flat, { speed = 110, gas = 20 })
		car.drive(0.4, { go = true, steer = 1 })
		t.eq(car.motion.drift, 0, "steering alone is a corner")
		car.drive(0.1, { brake = true, steer = 1 })
		t.eq(car.motion.drift, 1)
		local before, from = car.motion.gas, car.cframe.LookVector
		car.drive(1, { go = true, steer = 1 })
		t.eq(car.motion.drift, 1, "the brake is only to start it")
		t.ok(turned(from, car.cframe.LookVector) > 95, "it turns harder than a corner")
		t.ok(math.abs(math.deg(car.motion.slip)) > 30, "sideways")
		t.ok(car.speed() > 85, `slowed to {car.speed()}`)
		t.ok(car.motion.gas - before > 11, "the tank")
		car.drive(1, { go = true })
		t.eq(car.motion.drift, 0)
		t.ok(math.abs(math.deg(car.motion.slip)) < 5, "straight again")
		car = Track.new(Track.flat, { speed = 40 })
		car.drive(0.2, { brake = true, steer = 1 })
		t.eq(car.motion.drift, 0, "not when slow")
	end)

	t.test("into a wall: once a crash, the power is gone for a moment, and along it the nose follows", function()
		local car = Track.new(Track.flat, { speed = 110 })
		car.drive(0.2, { go = true })
		car.velocity = Vector3.zero -- what a wall does
		car.step({ go = true })
		t.eq(car.count("Crash"), 1)
		t.ok(car.velocity.Z > 0, "off it")
		car.drive(0.2, { go = true })
		t.ok(car.speed() < 20, "stunned")
		car.drive(1.5, { go = true })
		t.ok(car.speed() > 80, "and away again")
		t.eq(car.count("Crash"), 1)

		car = Track.new(Track.flat, { speed = 110 })
		car.cframe *= CFrame.Angles(0, 0.35, 0)
		for _ = 1, 60 do
			car.step({ go = true })
			car.velocity = Vector3.new(math.max(car.velocity.X, 0), car.velocity.Y, car.velocity.Z)
		end
		t.ok(math.deg(math.asin(-car.cframe.LookVector.X)) < 8, "it still points into the wall")
		t.ok(car.speed() > 90, "and grinds along it")
		t.ok(car.count("Scrape") > 3)
	end)

	t.test("put down somewhere else is no crash, and keeps the tank", function()
		local car = Track.new(Track.flat, { speed = 120, gas = 33 })
		car.drive(0.1, { go = true })
		local gas = car.motion.gas
		car.Ride.rest(car.motion)
		car.velocity = Vector3.zero
		car.step({})
		t.eq(car.count("Crash"), 0)
		near(t, car.motion.gas, gas, 1)
	end)

	t.test("a tap of the hover clears seven studs, for the drones on it, and lands level", function()
		local car = Track.new(Track.flat, { speed = 100 })
		car.step({ go = true, hover = true })
		local top = 0
		car.drive(2, { go = true }, function()
			top = math.max(top, car.cframe.Position.Y)
		end)
		t.ok(top > 10 and top < 20, `up {top}`)
		t.ok(car.motion.isGrounded)
		t.ok(car.cframe.UpVector.Y > 0.98)
	end)

	t.test("hovering stays up until the tank is dry, and the roof comes back to the top", function()
		local car = Track.new(Track.flat)
		car.drive(3, { hover = true })
		near(t, car.cframe.Position.Y, 15.6, 2, "up")
		car.drive(4, { hover = true })
		t.ok(car.motion.isGrounded, "down again")
		car.drive(3, { hover = true })
		t.ok(car.motion.isGrounded, "and it stays down until the key is let go")
		car.drive(0.1, {})
		car.drive(0.6, { hover = true })
		t.ok(not car.motion.isGrounded, "then it goes again")
		car = Track.new(Track.flat)
		car.cframe = CFrame.new(0, 2.2, 0) * CFrame.Angles(0, 0, math.pi)
		car.drive(3, {})
		t.ok(car.cframe.UpVector.Y > 0.95, "still on its roof")
	end)

	t.test("a crate in the way is a wall, a kerb is not", function()
		local function step(high)
			return function(_, z)
				return if z < -40 then high else 0, Vector3.yAxis
			end
		end
		local car = Track.new(step(0.6), { speed = 60 })
		car.drive(1.5, { go = true })
		near(t, car.cframe.Position.Y, 2.2, 0.1, "up the kerb")
		car = Track.new(step(2.5), { speed = 60 })
		car.drive(0.6, { go = true }, function()
			return car.cframe.Position.Z < -36
		end)
		t.ok(car.cframe.Position.Y < 1.9, `it climbs onto a crate: {car.cframe.Position.Y}, {car.cframe.LookVector.Y}, {car.cframe.Position.Z}`)
	end)

	t.test("weight: foot down it runs wide, off the gas it tucks in, and in the grass there is less of everything", function()
		local function bend(input, soft)
			local car = Track.new(Track.flat, { speed = 110 })
			local all = table.clone(input)
			all.steer, all.soft = 1, soft
			car.drive(0.9, all)
			return math.deg(math.acos(math.clamp(car.cframe.LookVector.Z * -1, -1, 1))), car
		end
		local power, lift = bend({ go = true }), bend({})
		t.ok(lift > power * 1.08, `{lift} and {power}`)
		t.ok(bend({ go = true }, 1) < power * 0.9)
		local function top(soft)
			local car = Track.new(Track.flat)
			car.drive(6, { go = true, soft = soft })
			return car.speed(), car
		end
		local road = top(0)
		local grass, car = top(1)
		t.ok(grass < road * 0.9 and grass > road * 0.8, `{grass} of {road}`)
		t.ok(math.abs(car.cframe.UpVector.Y) > 0.985, "shaken, not thrown about")
		local function stop(soft)
			local it = Track.new(Track.flat, { speed = 100 })
			it.drive(3, { brake = true, soft = soft }, function() return it.speed() < 3 end)
			return -it.cframe.Position.Z
		end
		t.ok(stop(1) > stop(0) * 1.2)
	end)

	-- THE CAMERA -------------------------------------------------------------------

	local function camera()
		local world = Pretend.new(".")
		local player = world.addPlayer("P1", 1)
		world.services.Players.LocalPlayer = player
		local picture = world.new("Camera", "Camera")
		picture.CFrame, picture.FieldOfView, picture.CameraType = CFrame.new(0, 8, 12), 70, roblox.Enum.CameraType.Custom
		world.services.Workspace.CurrentCamera = picture
		local model, root = world.new("Model", "Car"), world.new("Part", "Chassis")
		root.CFrame, root.Parent, model.PrimaryPart = CFrame.new(0, 1.6, 0), model, root
		local Camera = world.load("src/client/CarCamera")
		local car = Track.new(Track.flat, { world = world })
		Camera.follow(model, car.motion)
		local s = { world = world, player = player, picture = picture, root = root, car = car, Camera = Camera }
		function s.drive(seconds, input)
			for _ = 1, seconds * 60 do
				car.step(input)
				root.CFrame, root.AssemblyLinearVelocity = car.cframe, car.velocity
				Camera.step(1 / 60, 0)
			end
		end
		function s.gap()
			return (picture.CFrame.Position - root.CFrame.Position).Magnitude
		end
		return s
	end

	t.test("the lens opens with speed, and more on the boost", function()
		local s = camera()
		s.drive(1.5, {})
		local still, gap = s.picture.FieldOfView, s.gap()
		s.drive(2.5, { go = true })
		local fast = s.picture.FieldOfView
		s.drive(1.5, { go = true, boost = true })
		t.ok(fast > still + 8, `{still} to {fast}`)
		t.ok(s.picture.FieldOfView > fast + 6)
		t.ok(s.gap() > gap, "and it falls back")
		s.world.services.GuiService.ReducedMotionEnabled = true
		s.drive(3, { go = true, boost = true })
		t.ok(s.picture.FieldOfView < fast, "calm for who asked for that")
	end)

	t.test("it stays behind the car, looks into the slide, and C looks back", function()
		local s = camera()
		s.drive(1, { go = true })
		t.ok(s.picture.CFrame.LookVector:Dot(s.car.cframe.LookVector) > 0.9)
		s.drive(0.2, { go = true, steer = 1 })
		s.drive(0.15, { brake = true, steer = 1 })
		s.drive(0.8, { go = true, steer = 1 })
		local toSlide = turned(s.picture.CFrame.LookVector, s.car.velocity.Unit)
		t.ok(toSlide < turned(s.picture.CFrame.LookVector, s.car.cframe.LookVector) + 30, "it loses the road")
		t.ok(turned(s.picture.CFrame.LookVector, s.car.cframe.LookVector) < 75)
		s.drive(2, { go = true })
		s.Camera.lookBack(true)
		s.drive(0.1, { go = true })
		t.ok(s.picture.CFrame.LookVector:Dot(s.car.cframe.LookVector) < -0.8)
		s.Camera.lookBack(false)
		s.drive(0.1, { go = true })
		t.ok(s.picture.CFrame.LookVector:Dot(s.car.cframe.LookVector) > 0.8)
	end)

	t.test("a scene has the picture to itself, and so has whoever got out", function()
		local s = camera()
		s.drive(1, { go = true })
		s.player:SetAttribute("InScene", true)
		s.picture.CFrame = CFrame.new(1, 2, 3)
		s.drive(0.2, { go = true })
		t.eq(s.picture.CFrame, CFrame.new(1, 2, 3))
		s.player:SetAttribute("InScene", nil)
		s.Camera.release()
		s.drive(0.2, { go = true })
		t.eq(s.picture.CFrame, CFrame.new(1, 2, 3))
		t.eq(s.Camera.isOn(), false)
	end)

	t.test("thrown by a machine it goes over in the air and comes down on its wheels", function()
		local car = Track.new(Track.flat, { speed = 80 })
		car.drive(0.5, {})
		car.velocity = Vector3.new(26, 46, -36)
		car.Ride.toss(car.motion, 6.6)
		local least, high = 1, 0
		car.drive(3, {}, function()
			least = math.min(least, car.cframe.UpVector.Y)
			high = math.max(high, car.cframe.Position.Y)
		end)
		t.ok(least < -0.5, `over it goes: {least}`)
		t.ok(high > 8, `{high}`)
		t.ok(car.cframe.UpVector.Y > 0.95, `on its wheels: {car.cframe.UpVector.Y}`)
		t.eq(car.motion.tumble, 0)
	end)
end
