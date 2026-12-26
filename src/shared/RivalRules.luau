--!strict
-- EON's own roadster: the crew's car once more, in black, with nobody in it. It comes up
-- from behind, draws level and throws itself at them (server/Rival.luau moves it,
-- client/RivalFx.luau draws it). No `game` in here.
--
--   COME    up from behind, lamps first
--   STALK   on their tail
--   SIDE    out and level with them
--   TELL    its lamps flare and it leans away. Now is the time to do something
--   RAM     across, into where they would be. Whoever has braked, boosted or lifted off is
--           not there
--   WIDE    it missed, and slides. It takes double now
--   DOWN    it has missed too often, or been shot: over it goes
--   LEAVE   left behind, or they are nearly there
--
-- Where it is goes by the car: `gap` studs behind it along the way it came, and `side` studs
-- to its right. So each player sees it beside the car as they see the car.

export type Mode = "Come" | "Stalk" | "Side" | "Tell" | "Ram" | "Wide" | "Down" | "Leave" | "Gone"
export type View = {
	speed: number, -- of the car, along its nose
	lift: number, -- studs off the ground
	isOver: boolean,
	left: boolean, -- is there room on that side
	right: boolean,
}
export type Rival = {
	mode: Mode,
	since: number,
	gap: number,
	side: number,
	way: number, -- which side it is on: 1 is right
	wait: number,
	was: number, -- how fast they were at the start of it
	misses: number,
	mostMisses: number,
	rams: number,
	hull: number,
	hullMost: number,
	slow: number, -- seconds that they have hardly moved
	shut: number, -- seconds with a wall where it is
	roll: () -> number,
}
export type Event = "Tell" | "Hit" | "Miss" | "Down" | "Gone"
export type Trail = { points: { Vector3 }, at: Vector3, look: Vector3 }

local RivalRules = {}

RivalRules.CHANCE = 0.7 -- of a trip, after the first day
RivalRules.OUTWARD = 0.5
RivalRules.AFTER = { 1.5, 4 } -- seconds on the road. A trip is 8 to 15 of them
RivalRules.FROM_SPEED = 55 -- it comes for a car that is under way
RivalRules.FAR = 120 -- behind them, when it comes
RivalRules.TAIL = 19
RivalRules.BESIDE, RivalRules.LEANS = 11.5, 13.5
RivalRules.TOUCHES = 7.4 -- side by side, metal on metal
RivalRules.COMES, RivalRules.STALKS, RivalRules.DRAWS = 2.2, { 0.7, 1.8 }, 1.1
RivalRules.TELLS, RivalRules.CROSSES, RivalRules.SLIDES = 0.85, 0.26, 2
RivalRules.DODGE = 16 -- studs a second more or less than when it began
RivalRules.HOPS = 4.2 -- or this high off the ground
RivalRules.HARM = 15
RivalRules.SHOVE = 26 -- studs a second sideways
RivalRules.HULL, RivalRules.HULL_MORE = 9, 3 -- shots, and for each more in the crew
RivalRules.MISSES = 3
RivalRules.TOP = 158 -- what it does. With the thrusters on they leave it
RivalRules.LOST = 150 -- studs behind
RivalRules.WALL = 0.35 -- seconds with no room before it drops back
RivalRules.CRAWL = 25
RivalRules.CRAWLS = 5 -- seconds of that, and it goes by and is gone
RivalRules.LIES = 7 -- seconds that the wreck is there
RivalRules.NEAR = 110 -- studs from where they are going

local TRAIL_STEP, TRAIL_MOST = 3, 70

-- Whether it comes on this trip, and on which leg. The first day has it for certain, on the
-- way out: the helicopter has the way back.
function RivalRules.plan(day: number, trip: number, chance: number, leg: number, wait: number): { isHomeward: boolean, after: number }?
	local after = RivalRules.AFTER[1] + (RivalRules.AFTER[2] - RivalRules.AFTER[1]) * wait
	if day <= 1 then
		return if trip <= 1 then { isHomeward = false, after = after } else nil
	elseif chance >= RivalRules.CHANCE then
		return nil
	end
	return { isHomeward = leg >= RivalRules.OUTWARD, after = after }
end

-- Whether something beside the road is a wall to it: no lamp, sign, fence or parked car.
function RivalRules.isWall(size: Vector3): boolean
	return size.Y >= 6 and math.max(size.X, size.Z) >= 16
end

function RivalRules.new(day: number, crew: number, roll: () -> number): Rival
	local hull = (RivalRules.HULL + RivalRules.HULL_MORE * (crew - 1)) * (if day <= 1 then 0.7 else 1)
	return {
		mode = "Come",
		since = 0,
		gap = RivalRules.FAR,
		side = 0,
		way = 1,
		wait = 0,
		was = 0,
		misses = 0,
		mostMisses = if day <= 2 then RivalRules.MISSES - 1 else RivalRules.MISSES,
		rams = 0,
		hull = hull,
		hullMost = hull,
		slow = 0,
		shut = 0,
		roll = roll,
	}
end

local function set(it: Rival, mode: Mode)
	it.mode, it.since = mode, 0
end

local function stalk(it: Rival)
	set(it, "Stalk")
	it.wait = RivalRules.STALKS[1] + (RivalRules.STALKS[2] - RivalRules.STALKS[1]) * it.roll()
end

local function toward(from: number, to: number, most: number): number
	return from + math.clamp(to - from, -most, most)
end

function RivalRules.step(it: Rival, dt: number, view: View): Event?
	it.since += dt
	local mode = it.mode
	if mode == "Down" then
		if it.since >= RivalRules.LIES then
			set(it, "Gone")
			return "Gone"
		end
		return nil
	elseif mode == "Gone" then
		return nil
	elseif mode == "Leave" then
		-- On past somebody who has stopped, and left behind by anybody else.
		if it.slow > 0 or view.speed < 40 then
			it.slow = 1
			it.side = toward(it.side, it.way * RivalRules.BESIDE, dt * 30)
			it.gap -= 110 * dt
		else
			it.gap += 70 * dt
		end
		if math.abs(it.gap) > RivalRules.LOST then
			set(it, "Gone")
			return "Gone"
		end
		return nil
	end

	it.slow = if view.speed < RivalRules.CRAWL then it.slow + dt else 0
	if view.isOver or it.slow > RivalRules.CRAWLS then
		set(it, "Leave")
		return nil
	end
	-- It is as fast as they are, up to a point.
	local lost = math.max(0, view.speed - RivalRules.TOP)
	if lost > 0 and mode ~= "Ram" and mode ~= "Tell" then
		it.gap += lost * dt
		if it.gap > RivalRules.LOST then
			set(it, "Gone")
			return "Gone"
		end
		if mode == "Side" and it.gap > RivalRules.TAIL then
			stalk(it)
		end
	end
	local gains = if lost > 0 then 0 else 1

	if mode == "Come" then
		it.gap = toward(it.gap, RivalRules.TAIL, gains * dt * (RivalRules.FAR - RivalRules.TAIL) / RivalRules.COMES)
		if it.gap <= RivalRules.TAIL then
			stalk(it)
		end
	elseif mode == "Stalk" then
		it.gap = toward(it.gap, RivalRules.TAIL, gains * dt * 30)
		it.side = toward(it.side, math.sin(it.since * 1.7) * 2.4, dt * 9)
		if it.since >= it.wait and it.gap <= RivalRules.TAIL + 2 and view.speed >= RivalRules.FROM_SPEED and (view.left or view.right) then
			it.way = if view.left and view.right then (if it.roll() < 0.5 then -1 else 1) elseif view.right then 1 else -1
			set(it, "Side")
		end
	elseif mode == "Side" then
		it.side = toward(it.side, it.way * RivalRules.BESIDE, dt * 22)
		if math.abs(it.side) > 9 then
			it.gap = toward(it.gap, 0, dt * RivalRules.TAIL / (RivalRules.DRAWS * 0.6))
		end
		it.shut = if (if it.way > 0 then view.right else view.left) then 0 else it.shut + dt
		if it.shut >= RivalRules.WALL then
			it.shut = 0
			stalk(it) -- a wall is coming
		elseif it.since >= RivalRules.DRAWS and it.gap <= 0.5 then
			it.was = view.speed
			set(it, "Tell")
			return "Tell"
		end
	elseif mode == "Tell" then
		it.side = toward(it.side, it.way * RivalRules.LEANS, dt * 8)
		if it.since >= RivalRules.TELLS then
			set(it, "Ram")
		end
	elseif mode == "Ram" then
		it.side = toward(it.side, it.way * RivalRules.TOUCHES, dt * (RivalRules.LEANS - RivalRules.TOUCHES) / RivalRules.CROSSES)
		if it.since >= RivalRules.CROSSES then
			local change = view.speed - it.was
			if math.abs(change) < RivalRules.DODGE and view.lift < RivalRules.HOPS then
				it.rams += 1
				stalk(it)
				return "Hit"
			end
			it.misses += 1
			if it.misses >= it.mostMisses then
				set(it, "Down")
				return "Down"
			end
			-- On past them when they braked, and left behind when they did not.
			it.wait = if change < 0 then -34 else 30
			set(it, "Wide")
			return "Miss"
		end
	elseif mode == "Wide" then
		it.gap = toward(it.gap, it.wait, dt * 42)
		it.side = toward(it.side, -it.way * 4 * math.cos(it.since * 5), dt * 26)
		if it.since >= RivalRules.SLIDES then
			stalk(it)
		end
	end
	return nil
end

-- A shot. True when that was the last.
function RivalRules.shot(it: Rival, much: number): boolean
	if it.mode == "Down" or it.mode == "Gone" then
		return false
	end
	it.hull -= much * (if it.mode == "Wide" then 2 else 1)
	if it.hull > 0 then
		return false
	end
	set(it, "Down")
	return true
end

-- WHERE THAT IS -------------------------------------------------------------------------------

function RivalRules.trail(): Trail
	return { points = {}, at = Vector3.zero, look = -Vector3.zAxis }
end

-- The car is here now.
function RivalRules.mark(trail: Trail, at: Vector3, look: Vector3)
	local flat = Vector3.new(look.X, 0, look.Z)
	if flat.Magnitude > 0.05 then
		trail.look = flat.Unit
	end
	local points = trail.points
	if (at - trail.at).Magnitude > 60 then
		table.clear(points) -- put down somewhere else
	end
	trail.at = at
	local last = points[#points]
	if not last or (at - last).Magnitude >= TRAIL_STEP then
		table.insert(points, at)
		if #points > TRAIL_MOST then
			table.remove(points, 1)
		end
	end
end

function RivalRules.pose(trail: Trail, gap: number, side: number): CFrame
	local at, look = trail.at, trail.look
	if gap <= 0 then
		at -= look * gap
	else
		local left = gap
		for index = #trail.points, 1, -1 do
			local to = trail.points[index]
			local step = at - to
			local long = step.Magnitude
			if long > 0.01 then
				local flat = Vector3.new(step.X, 0, step.Z)
				if flat.Magnitude > 0.5 then
					-- Turned over some studs, so that it does not jerk from point to point.
					look = look:Lerp(flat.Unit, 0.35)
				end
				if long >= left then
					at -= step.Unit * left
					left = 0
					break
				end
			end
			at = to
			left -= long
		end
		if left > 0 then
			at -= look * left
		end
	end
	look = Vector3.new(look.X, 0, look.Z).Unit
	local right = Vector3.new(-look.Z, 0, look.X)
	return CFrame.lookAlong(at + right * side, look)
end

-- The wreck, from where it was: over and over, and then it lies on its roof.
function RivalRules.wreck(from: CFrame, speed: number, way: number, since: number): CFrame
	local time = math.min(since, 1.9)
	local share = time / 1.9
	local far = speed * 0.5 * time * (1 - share / 2)
	local high = math.abs(math.sin(share * math.pi * 2)) * 7 * (1 - share)
	local turns = (1 - (1 - share) ^ 2) * math.pi * 5
	local ground = from + from.LookVector * far + from.RightVector * way * far * 0.22
	return (ground + Vector3.new(0, high + 0.9 * share, 0)) * CFrame.Angles(0, share * 0.9 * way, 0) * CFrame.Angles(0, 0, -turns * way)
end

return RivalRules
