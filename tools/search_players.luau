--!nocheck
-- How a crew looks for EON while it moves about the wide map (src/shared/Search.luau and
-- Catch.luau), on the real roads and the real rules. tools/simulate_hunt.luau sends them
-- out with NET=1. Until Jan 1 that tool played every day without EON moving at all.
--
-- They know what the wall shows: the circle, what was heard and what they have already
-- looked at. They drive to the nearest place it can still be at, and whoever gets near
-- its lights has found it.

local Pretend = require("../tests_pure/support/roblox")
local world = Pretend.new(".")
world.services.Workspace:SetAttribute("WideMap", true)
local MapPlan = world.load("src/shared/MapPlan")
local Search = require("../src/shared/Search")
local Catch = require("../src/shared/Catch")
local HuntDay = require("../src/shared/HuntDay")
local Tricks = require("../src/shared/Tricks")

local Players = {}

-- `speed` is what they make on the road, bends and mistakes included. `ram` how often a try
-- at the mast lands, `shot` seconds for the bullets, `read` how often they work out from
-- what was heard which places are left. `look` how often they see that a light is false.
Players.BY = {
	["new"] = { speed = 60, ram = 0.45, shot = 15, read = 0.4, look = 0.35 },
	["used to it"] = { speed = 80, ram = 0.68, shot = 10, read = 0.8, look = 0.7 },
	["good"] = { speed = 96, ram = 0.85, shot = 7, read = 0.95, look = 0.92 },
}

-- THE ROADS, as points with their neighbours -------------------------------------------

local nodes, links = {}, {}
local STEP = 14
local function link(a, b, far)
	table.insert(links[a], { to = b, far = far })
	table.insert(links[b], { to = a, far = far })
end
local function add(points)
	local last = nil
	for _, p in points do
		table.insert(nodes, { x = p.x, z = p.z })
		links[#nodes] = {}
		if last then
			link(last, #nodes, math.sqrt((nodes[last].x - p.x) ^ 2 + (nodes[last].z - p.z) ^ 2))
		end
		last = #nodes
	end
end
for _, road in MapPlan.BASE_ROADS do
	add(MapPlan.smooth(road.points, 0, STEP))
end
for _, road in MapPlan.ROADS do
	add(MapPlan.smooth(road.points, road.bend or 0, STEP))
end
for a = 1, #nodes do
	for b = a + 1, #nodes do
		local far = math.sqrt((nodes[a].x - nodes[b].x) ^ 2 + (nodes[a].z - nodes[b].z) ^ 2)
		-- Junctions, and the short bridges over the water, which stand at the end of a road.
		if far < 20 or (far < 66 and #links[a] == 1 and #links[b] == 1 and math.abs(nodes[a].z - nodes[b].z) < 2 and MapPlan.isWater((nodes[a].x + nodes[b].x) / 2, nodes[a].z)) then
			link(a, b, far)
		end
	end
end

-- The nearest point of a road, past which it is open ground.
local function nearest(x, z)
	local best, least = 1, math.huge
	for index, node in nodes do
		local far = (node.x - x) ^ 2 + (node.z - z) ^ 2
		if far < least then
			best, least = index, far
		end
	end
	return best, math.sqrt(least)
end

local routes = {}
-- The way from one spot to another: points with how far along each is, and how long in all.
-- Nil if no road leads there.
function Players.route(ax, az, bx, bz)
	local key = `{math.round(ax)} {math.round(az)} {math.round(bx)} {math.round(bz)}`
	if routes[key] then
		return routes[key]
	end
	local from, offFrom = nearest(ax, az)
	local to, offTo = nearest(bx, bz)
	local dist, before, done = { [from] = 0 }, {}, {}
	-- Few points, so a plain search is enough.
	local open = { from }
	while #open > 0 do
		local at, least = 1, math.huge
		for index, node in open do
			if dist[node] < least then
				at, least = index, dist[node]
			end
		end
		local node = table.remove(open, at)
		if done[node] then
			continue
		end
		done[node] = true
		if node == to then
			break
		end
		for _, l in links[node] do
			local far = least + l.far
			if not dist[l.to] or far < dist[l.to] then
				dist[l.to], before[l.to] = far, node
				table.insert(open, l.to)
			end
		end
	end
	if not dist[to] then
		return nil
	end
	local points = { { x = bx, z = bz, at = offFrom + dist[to] + offTo } }
	local node = to
	while node do
		table.insert(points, 1, { x = nodes[node].x, z = nodes[node].z, at = offFrom + dist[node] })
		node = before[node]
	end
	table.insert(points, 1, { x = ax, z = az, at = 0 })
	local route = { points = points, far = offFrom + dist[to] + offTo, off = offTo }
	routes[key] = route
	return route
end

local function along(route, far)
	local points = route.points
	for index = 2, #points do
		if points[index].at >= far then
			local a, b = points[index - 1], points[index]
			local t = if b.at > a.at then (far - a.at) / (b.at - a.at) else 1
			return a.x + (b.x - a.x) * t, a.z + (b.z - a.z) * t
		end
	end
	return points[#points].x, points[#points].z
end

Players.HOME = { x = 0, z = 60 }

-- THE TRIP -----------------------------------------------------------------------------

-- `fight(site, road, done)` is what they do once they stand before it: a mission at a big
-- one. `mast(won)` tells about each try at one.
-- Gives back something to step. It calls `over(result)` once: "Won", "Lost", "Gone" or
-- "Nothing" when they give up.
function Players.trip(random, day, who, hooks)
	local skill = Players.BY[who.name]
	local speed = skill.speed * random:NextNumber(0.9, 1.1)
	local it = { x = Players.HOME.x, z = Players.HOME.z, route = nil, far = 0, goal = nil, been = {}, looked = 0, ran = 0, fooled = 0, state = "Drive", sharp = random:NextNumber() }
	local wasAt = day.site
	local isReading = random:NextNumber() < skill.read

	local wrong = 0
	local function candidates()
		if day.isKnown then
			return { day.site }
		end
		local trick = day.trick
		if trick.name == "Double" and not trick.isSprung then
			-- Two are lit, and that is seen from far off. Is there smoke?
			-- Or does only one of them fit what they know?
			return if it.sharp < skill.look or (isReading and Tricks.against(day.clues)[trick.other]) then { day.site } else { day.site, trick.other }
		elseif trick.name == "FarMast" then
			-- The line has two ends. Whoever thinks goes for the mast.
			return if it.sharp < skill.read then { trick.other } else { day.site, trick.other }
		elseif trick.name == "Dark" and it.looked > wrong then
			-- The radio was louder or not so loud on the way.
			wrong = it.looked
			if random:NextNumber() < skill.read then
				return { day.site }
			end
		end
		local against = Tricks.against(day.clues)
		local list, sure = {}, {}
		for index, site in day.sites do
			if not it.been[index] and not table.find(day.out, index) then
				table.insert(list, index)
				if not against[index] then
					table.insert(sure, index)
				end
			end
		end
		return if isReading and #sure > 0 then sure else list
	end
	it.candidates = candidates

	local function choose()
		local best, least, route = nil, math.huge, nil
		for _, index in candidates() do
			local site = day.sites[index]
			local way = Players.route(it.x, it.z, site.x, site.z)
			if way and way.far < least then
				best, least, route = index, way.far, way
			end
		end
		it.goal, it.route, it.far = best, route, 0
		return best ~= nil
	end

	local function over(result)
		it.state = "Over"
		local back = Players.route(it.x, it.z, Players.HOME.x, Players.HOME.z)
		hooks.over(result, back.far / speed, it)
	end

	local function catch()
		it.state = "Catch"
		local mast = Catch.new(day.crew, math.min(HuntDay.place(day), 2), day.runs)
		local seconds = mast.left
		if not Catch.canRun(day.runs) or it.isCut then
			it.state = "Fight"
			hooks.later(2, function()
				hooks.fight(it, 0, over)
			end)
			return
		end
		-- The car at the mast, and whoever sits beside it shoots. If it is at another place
		-- somebody has to drive there, unless there are enough of them to wait at both.
		local trick = day.trick
		local isFar = trick.name == "FarMast"
		local there = 0
		if isFar then
			seconds += trick.seconds - Catch.SECONDS
			if day.crew < 3 or it.sharp > skill.read then
				local a, b = day.sites[day.site], day.sites[trick.other]
				there = 1.5 + Players.route(a.x, a.z, b.x, b.z).far / speed
			end
		end
		local tries = 4
		while random:NextNumber() > skill.ram do
			tries += 5.5
		end
		local taken = tries * random:NextNumber(0.85, 1.2)
		if day.crew > 1 then
			taken = math.min(taken, skill.shot * random:NextNumber(0.7, 1.6))
		end
		taken += there
		hooks.later(math.min(taken, seconds), function()
			if day.stage ~= "Strike" then
				return
			end
			if taken <= seconds then
				it.state = "Fight"
				-- And back again.
				hooks.later(there, function()
					hooks.fight(it, 0, over)
				end)
			else
				it.ran += 1
				HuntDay.ran(day)
				it.been = {}
				wasAt = day.site
				it.state = "Drive"
				choose()
			end
		end)
	end

	function it.step(dt)
		if it.state ~= "Drive" then
			return
		end
		if day.site ~= wasAt then
			-- It has moved, and they have seen which way.
			wasAt = day.site
			it.been = {}
			it.goal = nil
			it.isCut = nil
		end
		if day.isKnown and it.goal ~= day.site then
			it.goal = nil
		end
		if not it.goal and not choose() then
			if next(it.been) ~= nil and it.looked < 6 then
				-- They had it wrong somewhere: once more, without what they thought they knew.
				it.been, isReading = {}, false
				return
			end
			over("Nothing")
			return
		end
		it.far += speed * dt
		it.x, it.z = along(it.route, it.far)
		local site = day.sites[day.site]
		local off = math.sqrt((it.x - site.x) ^ 2 + (it.z - site.z) ^ 2)
		local trick = day.trick
		local isClose = (trick.name == "Double" and not trick.isSprung) or trick.name == "Dark"
		local sees = if isClose then Tricks.SEE_CLOSE elseif site.small then Search.SEE_SMALL else Search.SEE_BIG
		if trick.other and not day.isKnown then
			local other = day.sites[trick.other]
			local far = math.sqrt((it.x - other.x) ^ 2 + (it.z - other.z) ^ 2)
			if trick.name == "Double" and far < Tricks.SEE_CLOSE and HuntDay.fooled(day) then
				it.fooled += 1
				it.looked += 1
				it.been[trick.other] = true
				it.goal = nil
				return
			elseif trick.name == "FarMast" and far < Tricks.SEE_MAST then
				-- Down with it first, and then over to the machine.
				HuntDay.seen(day)
				local tries = 3
				while random:NextNumber() > skill.ram do
					tries += 5.5
				end
				it.isCut = true
				it.goal = nil
				it.state = "Mast"
				hooks.later(tries, function()
					it.state = "Drive"
				end)
				return
			end
		end
		if not day.isKnown and off < sees then
			HuntDay.seen(day)
			it.goal = nil
			return
		end
		if day.isKnown and off < (if site.small then Catch.STARTS else 120) then
			HuntDay.seen(day)
			if site.small then
				catch()
			else
				it.state = "Fight"
				hooks.fight(it, 0, over)
			end
		elseif it.far >= it.route.far then
			it.looked += 1
			it.been[it.goal] = true
			it.goal = nil
		end
	end
	it.start = #candidates()
	return it
end

return Players
