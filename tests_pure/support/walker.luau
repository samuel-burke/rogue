--!nocheck
-- Walks a body through a built pretend world (roblox.luau) on a grid, to see
-- where a player can get to, where they would fall, and what stands in the way.
--
--   local walker = Walker.new(parts)         every part that can be bumped into
--   walker.clear(x, feet, z)                 a body fits here
--   walker.ground(x, feet, z)                height of the floor under it, or nil
--   walker.explore(x, feet, z, limits)       everywhere it can walk from here

local CELL = 4
local STEP_UP = 1.4 -- a body climbs this much without a jump
local DROP = 2.4 -- more than this is a fall
local TALL, WIDE = 5, 0.85

local Walker = {}

local function boxOf(part)
	local at, size = part.CFrame, part.Size
	local r, u, l = at.RightVector, at.UpVector, at.LookVector
	local hx, hy, hz = size.X / 2, size.Y / 2, size.Z / 2
	local function reach(name)
		return math.abs(r[name]) * hx + math.abs(u[name]) * hy + math.abs(l[name]) * hz
	end
	local p = at.Position
	return {
		part = part, x = p.X, y = p.Y, z = p.Z, hx = hx, hy = hy, hz = hz,
		rx = r.X, ry = r.Y, rz = r.Z, ux = u.X, uy = u.Y, uz = u.Z, lx = l.X, ly = l.Y, lz = l.Z,
		ax = reach("X"), ay = reach("Y"), az = reach("Z"),
	}
end

function Walker.new(parts)
	local cells = {}
	for _, part in parts do
		local b = boxOf(part)
		if b.ax > 300 or b.az > 300 then
			-- The ground, in one piece: only where anybody walks.
			b.wide = true
		end
		for i = math.max(-30, math.floor((b.x - b.ax - 1) / CELL)), math.min(30, math.floor((b.x + b.ax + 1) / CELL)) do
			for k = math.max(-30, math.floor((b.z - b.az - 1) / CELL)), math.min(30, math.floor((b.z + b.az + 1) / CELL)) do
				local key = i * 1000 + k
				cells[key] = cells[key] or {}
				table.insert(cells[key], b)
			end
		end
	end
	local none = {}
	local function near(x, z)
		return cells[math.floor(x / CELL) * 1000 + math.floor(z / CELL)] or none
	end
	local function holds(b, x, y, z)
		local dx, dy, dz = x - b.x, y - b.y, z - b.z
		if math.abs(dx) > b.ax or math.abs(dy) > b.ay or math.abs(dz) > b.az then
			return false
		end
		return math.abs(dx * b.rx + dy * b.ry + dz * b.rz) <= b.hx
			and math.abs(dx * b.ux + dy * b.uy + dz * b.uz) <= b.hy
			and math.abs(dx * b.lx + dy * b.ly + dz * b.lz) <= b.hz
	end
	local self = {}

	function self.at(x, y, z)
		for _, b in near(x, z) do
			if holds(b, x, y, z) then
				return b.part
			end
		end
		return nil
	end

	-- `feet` is the height of the floor stood on. Low things are stepped over.
	function self.clear(x, feet, z)
		for _, y in { STEP_UP + 0.15, 2.6, 3.8, TALL } do
			local hit = self.at(x, feet + y, z)
			if hit then
				return false, hit
			end
			for angle = 0, 7 do
				local a = angle / 8 * math.pi * 2
				hit = self.at(x + math.cos(a) * WIDE, feet + y, z + math.sin(a) * WIDE)
				if hit then
					return false, hit
				end
			end
		end
		return true, nil
	end

	-- Straight down from a step above the feet, onto the first top.
	function self.ground(x, feet, z)
		local top, best = feet + STEP_UP, nil
		for _, b in near(x, z) do
			local dx, dz = x - b.x, z - b.z
			if math.abs(dx) > b.ax or math.abs(dz) > b.az then
				continue
			end
			-- Where the line through x, z is inside the box.
			local low, high = -1e9, 1e9
			for _, axis in { { b.rx, b.ry, b.rz, b.hx }, { b.ux, b.uy, b.uz, b.hy }, { b.lx, b.ly, b.lz, b.hz } } do
				local flat = dx * axis[1] + dz * axis[3]
				if math.abs(axis[2]) < 1e-6 then
					if math.abs(flat) > axis[4] then
						low = 1e9
					end
				else
					local one, two = (-axis[4] - flat) / axis[2], (axis[4] - flat) / axis[2]
					low, high = math.max(low, math.min(one, two)), math.min(high, math.max(one, two))
				end
			end
			if low <= high then
				local y = b.y + high
				if y <= top and (not best or y > best) then
					best = y
				end
			end
		end
		return best
	end

	-- Gives back the places reached, the falls, and what blocked the way.
	function self.explore(x, feet, z, isInside)
		local seen, found, falls, blocks = {}, {}, {}, {}
		local queue = { { x, feet, z } }
		local function key(px, py, pz)
			return math.floor(px + 200) * 1000000 + math.floor(pz + 200) * 1000 + math.floor((py + 60) / 3)
		end
		seen[key(x, feet, z)] = true
		local head = 1
		while queue[head] do
			local here = queue[head]
			head += 1
			table.insert(found, here)
			for _, way in { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } } do
				local nx, nz = here[1] + way[1], here[3] + way[2]
				-- Half a step on too, or a thin wall is walked through.
				local y = self.ground(nx, here[2], nz)
				if not isInside(nx, y or here[2], nz) then
					continue
				end
				local isClear, hit = self.clear(nx, math.max(here[2], y or -1e9), nz)
				if isClear then
					isClear, hit = self.clear((here[1] + nx) / 2, here[2], (here[3] + nz) / 2)
				end
				if not isClear then
					blocks[hit.Name] = (blocks[hit.Name] or 0) + 1
				elseif not y or y < here[2] - DROP then
					table.insert(falls, { nx, here[2], nz, y })
				elseif not seen[key(nx, y, nz)] then
					seen[key(nx, y, nz)] = true
					table.insert(queue, { nx, y, nz })
				end
			end
		end
		return found, falls, blocks
	end
	return self
end

return Walker
