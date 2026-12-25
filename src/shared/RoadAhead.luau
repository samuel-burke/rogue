--!strict
-- Where a car will be, if it goes on the way it does and the road does what the map says.
-- EON knows every road, so its helicopter reckons with the bends (HeliRules.luau).
--
--   RoadAhead.reckon(at, vel, push, times)   a point for each of `times`, in seconds, or nil
--                                            for a car that is on no road, or across one
--
-- At a junction it takes the way that is the most straight on: turning off is a surprise.

local MapPlan = require("./MapPlan")

local RoadAhead = {}

local STEP = 6 -- studs between two points of a road
local SAME_WAY = 0.55 -- how much the car has to go the road's way
local BESIDE = 4 -- studs off the road and still on it
local MEETS = 16 -- studs from the end of one road to the next
local BENDS, SLOWS = 8.4, 125 -- a car takes a bend at so many times the root of its radius
local MOST = 185
local BASE_BEND = 40 -- how people take the corners round the launch site

-- `up` is how fast a car can be at each point with the bends behind it on the way up the
-- list, and `down` on the way down.
type Line = { points: { MapPlan.Spot }, half: number, up: { number }, down: { number } }
local lines: { Line }? = nil

local function make(points: { MapPlan.Spot }, half: number): Line
	local up: { number }, down: { number } = {}, {}
	local count = #points
	for index = 1, count do
		local a, b, c = points[math.max(1, index - 1)], points[index], points[math.min(count, index + 1)]
		local ux, uz, vx, vz = b.x - a.x, b.z - a.z, c.x - b.x, c.z - b.z
		local u, v = math.sqrt(ux * ux + uz * uz), math.sqrt(vx * vx + vz * vz)
		local bent = if u > 0 and v > 0 then math.acos(math.clamp((ux * vx + uz * vz) / (u * v), -1, 1)) else 0
		local most = if bent > 0.02 then math.clamp(BENDS * math.sqrt((u + v) / 2 / bent), 45, MOST) else MOST
		up[index], down[index] = most, most
	end
	for index = count - 1, 1, -1 do
		up[index] = math.min(up[index], math.sqrt(up[index + 1] ^ 2 + 2 * SLOWS * STEP))
	end
	for index = 2, count do
		down[index] = math.min(down[index], math.sqrt(down[index - 1] ^ 2 + 2 * SLOWS * STEP))
	end
	return { points = points, half = half, up = up, down = down }
end

local function roads(): { Line }
	local list: { Line } = lines or {}
	if #list == 0 then
		for _, road in MapPlan.ROADS do
			table.insert(list, make(MapPlan.smooth(road.points, road.bend or 0, STEP), road.wide / 2))
		end
		for _, road in MapPlan.BASE_ROADS do
			table.insert(list, make(MapPlan.smooth(road.points, BASE_BEND, STEP), road.half))
		end
		lines = list
	end
	return list
end

-- The road that goes that way there: which one, the point before it, and up or down the list.
local function find(x: number, z: number, wx: number, wz: number, extra: number, not_: Line?): (Line?, number, number)
	local best: Line?, bestAt, bestTurn, most = nil, 0, 1, SAME_WAY
	for _, line in roads() do
		if line == not_ then
			continue
		end
		local points = line.points
		local near, nearAt = line.half + extra, 0
		for index = 1, #points do
			local far = math.sqrt((points[index].x - x) ^ 2 + (points[index].z - z) ^ 2)
			if far < near then
				near, nearAt = far, index
			end
		end
		if nearAt > 0 then
			for turn = -1, 1, 2 do
				local to = points[nearAt + turn]
				if to then
					local dx, dz = to.x - points[nearAt].x, to.z - points[nearAt].z
					local long = math.sqrt(dx * dx + dz * dz)
					local same = if long > 0 then (dx * wx + dz * wz) / long else -1
					if same > most then
						best, bestAt, bestTurn, most = line, nearAt, turn, same
					end
				end
			end
		end
	end
	return best, bestAt, bestTurn
end

function RoadAhead.reckon(at: Vector3, vel: Vector3, push: number, times: { number }): { Vector3 }?
	local speed = math.sqrt(vel.X ^ 2 + vel.Z ^ 2)
	if speed < 15 then
		return nil
	end
	local wx, wz = vel.X / speed, vel.Z / speed
	local line, index, turn = find(at.X, at.Z, wx, wz, BESIDE)
	if not line then
		return nil
	end
	-- It keeps to its side of the road.
	local here = line.points[index]
	local off = (at.X - here.x) * -wz + (at.Z - here.z) * wx
	local x, z = at.X + wz * off, at.Z - wx * off
	local list: { Vector3 } = {}
	local clock, last, count = 0, times[#times], 1
	local dt = 0.05
	while count <= #times and clock <= last + dt do
		if clock >= times[count] - dt / 2 then
			list[count] = Vector3.new(x - wz * off, 0, z + wx * off)
			count += 1
			continue
		end
		-- On to the next point that is still ahead.
		local goal: MapPlan.Spot? = nil
		for _ = 1, 8 do
			local next = (line :: Line).points[index + turn]
			if not next then
				local other, otherAt, otherTurn = find(x, z, wx, wz, MEETS, line)
				if not other then
					break
				end
				line, index, turn = other, otherAt, otherTurn
				continue
			end
			if (next.x - x) * wx + (next.z - z) * wz > 1.5 then
				goal = next
				break
			end
			index += turn
		end
		if goal then
			local dx, dz = goal.x - x, goal.z - z
			local long = math.sqrt(dx * dx + dz * dz)
			if long > 0.1 then
				-- Round, not round a corner at once.
				wx, wz = wx + (dx / long - wx) * 0.45, wz + (dz / long - wz) * 0.45
				local unit = math.sqrt(wx * wx + wz * wz)
				wx, wz = wx / unit, wz / unit
			end
		end
		local it = line
		local most = (if turn > 0 then it.up else it.down)[index] or MOST
		local gain = if clock < 0.7 then math.clamp(push, -SLOWS, SLOWS) else 0
		speed = math.clamp(speed + gain * dt, 30, MOST)
		if speed > most then
			speed = math.max(most, speed - 165 * dt)
		end
		x += wx * speed * dt
		z += wz * speed * dt
		clock += dt
	end
	return if #list == #times then list else nil
end

return RoadAhead
