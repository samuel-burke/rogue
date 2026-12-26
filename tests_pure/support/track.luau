--!nocheck
-- A road to drive the thruster car on without Roblox: shared/CarRide.luau with
-- just enough physics round it. The ground is a function, `road(x, z)`, that
-- gives a height and a normal, or nil over a hole. The car goes toward -Z.
--
-- It is what tools/simulate_car.luau measures with, and what the tests drive.

local roblox = require("@lune/roblox")
local Pretend = require("./roblox")
local Vector3, CFrame = roblox.Vector3, roblox.CFrame

local Track = {}
local UP = Vector3.yAxis

-- A ramp whose lip is at z = 0, then `gap` studs of nothing, and road after it.
function Track.jump(height, length, gap)
	local normal = Vector3.new(0, length, height).Unit
	return function(_, z)
		if z > length or z < -gap then
			return 0, UP
		elseif z >= 0 then
			return height * (1 - z / length), normal
		end
		return nil
	end
end

function Track.flat()
	return 0, UP
end

local BOX = { { -3.3, -6.5 }, { 3.3, -6.5 }, { -3.3, 6.5 }, { 3.3, 6.5 }, { 0, 0 } }

function Track.new(road, options)
	options = options or {}
	local world = options.world or Pretend.new(".")
	local Ride = world.load("src/shared/CarRide")
	local car = {
		Ride = Ride,
		motion = Ride.newMotion(options.gas),
		cframe = options.cframe or CFrame.new(0, if options.handling then Ride.HANDLING[options.handling].ride else 1.6, options.z or 0),
		velocity = (options.cframe or CFrame.identity).LookVector * (options.speed or 0),
		spin = Vector3.zero,
		time = 0,
		log = {},
		deepest = 0,
	}
	local idle = { go = false, brake = false, boost = false, hover = false, stop = false, steer = 0, pitch = 0, roll = 0, drag = 1 }
	local function cast(from, down)
		local y, normal = road(from.X, from.Z)
		if y and y <= from.Y and y >= from.Y - down then
			return { y = y, normal = normal }
		end
		return nil
	end
	function car.step(input, dt)
		dt = dt or 1 / 60
		local all = table.clone(idle)
		for key, value in input or {} do
			all[key] = value
		end
		car.velocity, car.spin = Ride.step(car.motion, { cframe = car.cframe, velocity = car.velocity, spin = car.spin }, all, cast, dt, options.handling and Ride.HANDLING[options.handling])
		for _, event in car.motion.events do
			table.insert(car.log, { what = event.what, much = event.much, at = car.time })
		end
		local turn = car.spin.Magnitude * dt
		local rotation = car.cframe.Rotation
		if turn > 1e-6 then
			rotation = CFrame.fromAxisAngle(car.spin.Unit, turn) * rotation
		end
		local position = car.cframe.Position + car.velocity * dt
		-- The box of the chassis does not go through the road.
		local lift = 0
		for _, spot in BOX do
			local corner = position + rotation * Vector3.new(spot[1], -0.4, spot[2])
			local y = road(corner.X, corner.Z)
			if y and y - corner.Y < 1 then
				lift = math.max(lift, y - corner.Y)
			end
		end
		if lift > 0 then
			car.deepest = math.max(car.deepest, lift)
			position += Vector3.new(0, lift, 0)
			car.velocity = Vector3.new(car.velocity.X, math.max(car.velocity.Y, 0), car.velocity.Z)
		end
		car.cframe = CFrame.new(position) * rotation
		car.time += dt
	end
	function car.drive(seconds, input, each)
		for _ = 1, math.round(seconds * 60) do
			car.step(input)
			if each and each(car) then
				return true
			end
		end
		return false
	end
	function car.speed()
		return (car.velocity * Vector3.new(1, 0, 1)).Magnitude
	end
	function car.count(what)
		local n = 0
		for _, event in car.log do
			n += if event.what == what then 1 else 0
		end
		return n
	end
	return car
end

return Track
