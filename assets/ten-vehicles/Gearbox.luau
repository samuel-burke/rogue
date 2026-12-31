--!strict
-- What the motor does behind the speed: revs, gears and how hard it pulls. For the sound and the feel. No `game` in
-- here, like CarRide: `lune` can run it. NOT RUN YET: it was written without a Luau to try it in.
--
--   local box = Gearbox.new(NewVehicles.Ridgeback.gearbox)
--   Gearbox.step(box, forward, throttle, brake, isSliding, dt)     once a frame; forward in studs a second
--   Gearbox.pull(box)      times the launch in CarRide.step: strong in a low gear, almost nothing during a shift
--   box.rpm, box.gear, box.load (0 to 1), box.shiftFor, box.events ({ "Up", "Down", "LiftOff" } this frame)
--
-- A gear is the speed it is good for: `tops` is what each does at the red line.

local Gearbox = {}

export type Spec = {
	motor: string, -- "Electric", "Petrol" or "Diesel"
	tops: { number },
	idle: number, red: number, upHalf: number, upFull: number, down: number,
	shift: number, -- seconds without pull
	spin: number, -- how fast the revs follow, a second: small is a heavy flywheel
}
export type Box = { spec: Spec, gear: number, rpm: number, load: number, shiftFor: number, sinceShift: number, wasOn: boolean, events: { string } }

local LAUNCH_SHARE = 0.38 -- of the way from idle to red that the clutch holds while it pulls away
local LOAD_IN, LOAD_OUT = 6, 9 -- a second
local WAIT = 0.35 -- seconds after a shift before the next, so it never hunts

function Gearbox.new(spec: Spec): Box
	return { spec = spec, gear = 1, rpm = spec.idle, load = 0, shiftFor = 0, sinceShift = 1, wasOn = false, events = {} }
end

local function approach(value: number, goal: number, step: number): number
	return if value < goal then math.min(value + step, goal) else math.max(value - step, goal)
end

function Gearbox.step(box: Box, forward: number, throttle: number, brake: boolean, isSliding: boolean, dt: number)
	local spec = box.spec
	table.clear(box.events)
	local speed = math.abs(forward)
	local isOn = throttle > 0.05
	box.load = approach(box.load, throttle, (if isOn then LOAD_IN else LOAD_OUT) * dt)
	box.shiftFor = math.max(box.shiftFor - dt, 0)
	box.sinceShift += dt
	if box.wasOn and not isOn and box.rpm > spec.idle + (spec.red - spec.idle) * 0.6 then
		table.insert(box.events, "LiftOff")
	end
	box.wasOn = isOn

	local wheel = spec.red * speed / spec.tops[box.gear] -- what the road turns the motor at in this gear
	local count = #spec.tops
	if forward < -1 then
		box.gear = 1
	elseif count > 1 and box.shiftFor == 0 and box.sinceShift > WAIT and not isSliding then
		local up = spec.upHalf + (spec.upFull - spec.upHalf) * box.load
		if wheel > up and box.gear < count then
			box.gear += 1
			box.shiftFor, box.sinceShift = spec.shift, 0
			table.insert(box.events, "Up")
		elseif box.gear > 1 then
			-- Down when it labours, and down again for a foot put flat on the floor.
			local below = spec.red * speed / spec.tops[box.gear - 1]
			if wheel < spec.down or (box.load > 0.9 and below < spec.upFull * 0.78) then
				box.gear -= 1
				box.shiftFor, box.sinceShift = spec.shift * 0.7, 0
				table.insert(box.events, "Down")
			end
		end
		wheel = spec.red * speed / spec.tops[box.gear]
	end

	local goal = math.max(spec.idle, wheel)
	if spec.motor ~= "Electric" and box.gear == 1 and isOn and not brake then
		goal = math.max(goal, spec.idle + (spec.red - spec.idle) * LAUNCH_SHARE * box.load)
	end
	if isSliding and isOn then
		goal = math.max(goal, spec.red * 0.86) -- the back wheels spin
	end
	box.rpm += (math.min(goal, spec.red) - box.rpm) * (1 - math.exp(-spec.spin * dt))
end

function Gearbox.pull(box: Box): number
	local spec = box.spec
	local count = #spec.tops
	local share = if count == 1 then 0 else (box.gear - 1) / (count - 1)
	if spec.motor == "Electric" then
		return if box.shiftFor > 0 then 0.35 else 1.06 - 0.22 * share
	end
	local at = math.clamp((box.rpm - spec.idle) / (spec.red - spec.idle), 0, 1)
	return (1.16 - 0.34 * share) * (0.8 + 0.2 * math.sin(math.pi * at)) * (if box.shiftFor > 0 then 0.12 else 1)
end

return Gearbox
