-- Run in Studio on the Server during play. Solves every plant mystery from the
-- shown clues alone, trying every box and every breaker order, and checks that
-- exactly one fits and that neither side could have found it alone.
local HttpService = game:GetService("HttpService")
local PlantPuzzle = require(game.ServerScriptService.Server.PlantPuzzle)
local BOXES = { "A", "B", "C", "D" }
local report = {}

local orders = {}
local function fill(order, left)
	if #left == 0 then table.insert(orders, order) end
	for i, n in left do
		local nextOrder, nextLeft = table.clone(order), table.clone(left)
		table.insert(nextOrder, n)
		table.remove(nextLeft, i)
		fill(nextOrder, nextLeft)
	end
end
fill({}, { 1, 2, 3, 4 })

local function copy(value)
	return HttpService:JSONDecode(HttpService:JSONEncode(value))
end

local function byTitle(screens, title)
	for _, s in screens do
		if s.title == title then return s end
	end
	error("no screen " .. title)
end

-- Every answer that fits what is on show, as "box:order".
local function solve(plant, screens)
	local feeds = {}
	for _, r in byTitle(screens, "CABLE BOOK").rows do feeds[r[2]] = r[3] end
	local jobs = table.clone(byTitle(screens, "WORK ORDERS").rows)
	table.sort(jobs, function(a, b) return a[1] < b[1] end)
	local expected = {}
	for _, r in byTitle(screens, "SEAL LIST").rows do expected[r[1]] = r[2] end
	for _, r in jobs do
		if r[4] ~= "DONE" then continue end
		if r[2] == "Swap cable" then
			local a, b = string.match(r[3], "(%u+) %+ (%u+)")
			feeds[a], feeds[b] = feeds[b], feeds[a]
		elseif r[2] == "New seal" then
			local box, seal = string.match(r[3], "BOX (%u) (S%-%d+)")
			expected[box] = seal
		end
	end
	local needs, normal = {}, {}
	for _, r in byTitle(screens, "PLANT SYSTEMS").rows do
		needs[r[2]] = string.split(r[3], ", ")
		normal[r[2]] = tonumber(r[4])
	end
	local limit = tonumber(string.match(byTitle(screens, "SHUTDOWN RULES").rows[1][2], "%d+"))
	local biggest = plant.heat >= limit

	local found = {}
	for _, hacked in BOXES do
		local fits = true
		for _, s in plant.seals do
			if (s.seal ~= expected[s.box]) ~= (s.box == hacked) then fits = false end
		end
		if not fits then continue end
		local loads = {}
		for i, b in plant.breakers do
			loads[i] = if b.box == hacked then normal[feeds[b.tag]] else b.load
		end
		for _, order in orders do
			local stopped, valid = {}, true
			local function isFree(system)
				for other, list in needs do
					if not stopped[other] and table.find(list, system) then return false end
				end
				return true
			end
			for _, breaker in order do
				for i, b in plant.breakers do
					local system = feeds[b.tag]
					if i ~= breaker and not stopped[system] and isFree(system) then
						local better = if biggest then loads[i] > loads[breaker] else loads[i] < loads[breaker]
						if better then valid = false end
					end
				end
				local system = feeds[plant.breakers[breaker].tag]
				if not isFree(system) then valid = false end
				stopped[system] = true
			end
			if valid then table.insert(found, hacked .. ":" .. table.concat(order, ",")) end
		end
	end
	return found
end

local function add(set, answers)
	for _, a in answers do set[a] = true end
end

local function count(set)
	local n = 0
	for _ in set do n += 1 end
	return n
end

local function boxesIn(set)
	local boxes = {}
	for a in set do boxes[string.sub(a, 1, 1)] = true end
	return count(boxes)
end

-- The base cannot see the plant: try other tags on the breakers and another
-- box opened. The books stay as they are.
local function baseAlone(plant, screens)
	local set = {}
	local expected = {}
	for _, r in byTitle(screens, "SEAL LIST").rows do expected[r[1]] = r[2] end
	for _, r in byTitle(screens, "WORK ORDERS").rows do
		if r[4] == "DONE" and r[2] == "New seal" then
			local box, seal = string.match(r[3], "BOX (%u) (S%-%d+)")
			expected[box] = seal
		end
	end
	for _, hacked in BOXES do
		for _, order in orders do
			local other = copy(plant)
			for i, from in order do other.breakers[i].tag = plant.breakers[from].tag end
			for _, s in other.seals do
				s.seal = if s.box == hacked then "S-000" else expected[s.box]
			end
			add(set, solve(other, screens))
		end
	end
	return set
end

-- The plant cannot see the books: try other cable books and another box
-- opened. The signs, gauges and seals stay as they are.
local function plantAlone(plant, screens)
	local set = {}
	for _, hacked in BOXES do
		for _, order in orders do
			local other = copy(screens)
			local book = byTitle(other, "CABLE BOOK").rows
			local was = byTitle(screens, "CABLE BOOK").rows
			for i, from in order do book[i][3] = was[from][3] end
			for _, r in byTitle(other, "WORK ORDERS").rows do
				if r[2] == "New seal" then r[4] = "CANCELLED" end
			end
			for _, r in byTitle(other, "SEAL LIST").rows do
				for _, s in plant.seals do
					if s.box == r[1] then r[2] = if r[1] == hacked then "S-000" else s.seal end
				end
			end
			add(set, solve(plant, other))
		end
	end
	return set
end

local bad, first, sample = 0, nil, nil
local hackedCount = {}
for seed = 1, 500 do
	local ok, problem = pcall(function()
		local p = PlantPuzzle.new(Random.new(seed))
		local plant, screens = copy(p.plant), copy(p.screens)
		local answers = solve(plant, screens)
		assert(#answers == 1, `{#answers} answers`)
		local wanted = p.answer.box .. ":" .. table.concat(p.answer.order, ",")
		assert(answers[1] == wanted, `solved {answers[1]}, wanted {wanted}`)
		for _, name in { "POWER", "WATER", "FOOD", "AVIATION", "SILOS" } do
			assert(screens[name], "station with nothing to show: " .. name)
			assert(#screens[name].headers == 4 and #screens[name].rows <= 6, "bad screen")
			for _, r in screens[name].rows do assert(#r == 4, "bad row") end
		end
		-- Checking every seed this way is slow, so check some of them.
		if seed % 25 == 0 then
			local base, out = baseAlone(plant, screens), plantAlone(plant, screens)
			assert(count(base) > 1 and boxesIn(base) == 4, "the base can solve it alone")
			assert(count(out) > 1 and boxesIn(out) == 4, "the plant can solve it alone")
		end
		hackedCount[p.answer.box] = (hackedCount[p.answer.box] or 0) + 1
		sample = p
	end)
	if not ok then
		bad += 1
		first = first or `seed {seed}: {problem}`
	end
	if seed % 25 == 0 then task.wait() end
end
table.insert(report, `Plant: {bad} bad of 500. {first or ""}`)
table.insert(report, `Hacked box counts: {HttpService:JSONEncode(hackedCount)}`)
if sample then
	table.insert(report, `e.g. {HttpService:JSONEncode(sample)}`)
end
return table.concat(report, "\n")
