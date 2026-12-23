--!strict
-- The Power Plant mystery. The plant crew sees cable tags, gauges and box
-- seals. The base sees the books. Neither side can solve it alone.
--
-- Every wrong move is what you get by skipping one check: a finished rewiring,
-- a cancelled one, a lying gauge, the core heat, or what needs what.
--
-- Everything returned is plain data. Only `plant` and `screens` may be shared
-- while the round runs; `answer` and `solution` stay on the server.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Shared.Config)

export type Screen = { title: string, note: string, headers: { string }, rows: { { string } } }
-- The list position is the breaker's number.
export type Breaker = { tag: string, load: number, box: string }
export type Seal = { box: string, seal: string }
export type Plant = { heat: number, breakers: { Breaker }, seals: { Seal } }
export type Answer = { order: { number }, box: string }
export type Puzzle = {
	brief: string,
	plant: Plant,
	screens: { [string]: Screen },
	answer: Answer,
	solution: string,
}

local TAGS = { "KITE", "LYNX", "OTTER", "RAVEN", "VIPER", "BISON", "HERON", "MOTH" }
local SYSTEMS = { "PUMPS", "FANS", "MILLS", "BOILER", "VALVES", "OILERS" }
local BOXES = { "A", "B", "C", "D" }
local CHORES = { "Paint rails", "Sweep hall", "Oil hinges", "Fix a light" }

local PlantPuzzle = { Boxes = BOXES }

local function shuffled<T>(random: Random, list: { T }): { T }
	local copy = table.clone(list)
	random:Shuffle(copy)
	return copy
end

-- Gives different numbers each time it is called.
local function maker(random: Random, low: number, high: number): () -> number
	local used: { [number]: boolean } = {}
	return function()
		local n
		repeat
			n = random:NextInteger(low, high)
		until not used[n]
		used[n] = true
		return n
	end
end

local function swapped(feeds: { [string]: string }, a: string, b: string): { [string]: string }
	local copy = table.clone(feeds)
	copy[a], copy[b] = feeds[b], feeds[a]
	return copy
end

-- Stops the systems one at a time. A system is free once everything that needs
-- it has stopped. Gives back the breaker numbers in the order pulled.
local function shutDown(
	tags: { string },
	feeds: { [string]: string },
	needs: { [string]: { string } },
	loads: { number },
	biggestFirst: boolean
): { number }
	local order: { number } = {}
	local stopped: { [string]: boolean } = {}
	while #order < #tags do
		local best: number? = nil
		for breaker, tag in tags do
			local system = feeds[tag]
			if stopped[system] then
				continue
			end
			local free = true
			for other, list in needs do
				if not stopped[other] and table.find(list, system) then
					free = false
				end
			end
			if free and (not best or (loads[breaker] > loads[best]) == biggestFirst) then
				best = breaker
			end
		end
		local chosen = best :: number
		stopped[feeds[tags[chosen]]] = true
		table.insert(order, chosen)
	end
	return order
end

local function same(a: { number }, b: { number }): boolean
	return table.concat(a, ",") == table.concat(b, ",")
end

-- One try. Gives nothing if some check could be skipped without harm.
local function attempt(random: Random): Puzzle?
	local allTags = shuffled(random, TAGS)
	local tags = { allTags[1], allTags[2], allTags[3], allTags[4] }
	local allSystems = shuffled(random, SYSTEMS)
	local systems = { allSystems[1], allSystems[2], allSystems[3], allSystems[4] }

	-- What the old cable book says each cable feeds.
	local book: { [string]: string } = {}
	for index, system in shuffled(random, systems) do
		book[tags[index]] = system
	end

	-- One rewiring was done and one was cancelled.
	local done = shuffled(random, tags)
	local dropped = shuffled(random, tags)
	if (done[1] == dropped[1] or done[1] == dropped[2]) and (done[2] == dropped[1] or done[2] == dropped[2]) then
		return nil
	end
	local feeds = swapped(book, done[1], done[2])

	-- A system only needs ones later in this list, so there are no circles.
	local needs: { [string]: { string } } = {}
	local links = 0
	for index, system in systems do
		needs[system] = {}
		for later = index + 1, 4 do
			if #needs[system] < 2 and random:NextNumber() < 0.45 then
				table.insert(needs[system], systems[later])
				links += 1
			end
		end
	end
	if links < 2 or links > 3 then
		return nil
	end

	local nextLoad = maker(random, 12, 98)
	local normal: { [string]: number } = {}
	for _, system in systems do
		normal[system] = nextLoad()
	end
	local shown: { number } = {}
	for breaker = 1, 4 do
		shown[breaker] = nextLoad()
	end

	local boxOfBreaker = shuffled(random, BOXES)
	local hacked = BOXES[random:NextInteger(1, 4)]
	local lying = table.find(boxOfBreaker, hacked) :: number
	local loads = table.clone(shown)
	loads[lying] = normal[feeds[tags[lying]]]

	local limit = random:NextInteger(40, 60) * 10
	local isHot = random:NextNumber() < 0.5
	local heat = limit + random:NextInteger(6, 60) * (if isHot then 1 else -1)

	local order = shutDown(tags, feeds, needs, loads, isHot)
	local free: { [string]: { string } } = {}
	local mistakes = {
		shutDown(tags, book, needs, loads, isHot),
		shutDown(tags, swapped(feeds, dropped[1], dropped[2]), needs, loads, isHot),
		shutDown(tags, feeds, needs, shown, isHot),
		shutDown(tags, feeds, needs, loads, not isHot),
		shutDown(tags, feeds, free, loads, isHot),
	}
	for _, mistake in mistakes do
		if same(mistake, order) then
			return nil
		end
	end

	-- Seals. One box was rightly resealed and one reseal was cancelled. Who
	-- they are has nothing to do with which box is hacked.
	local nextSeal = maker(random, 101, 989)
	local function seal(): string
		return "S-" .. nextSeal()
	end
	local listed: { [string]: string } = {}
	for _, box in BOXES do
		listed[box] = seal()
	end
	local picked = shuffled(random, BOXES)
	local resealed, notResealed = picked[1], picked[2]
	local newSeal, unusedSeal = seal(), seal()
	local onBox = table.clone(listed)
	onBox[resealed] = newSeal
	local expected = onBox[hacked]
	if hacked == notResealed then
		onBox[hacked] = unusedSeal
	elseif hacked == resealed then
		onBox[hacked] = listed[hacked]
	else
		onBox[hacked] = seal()
	end

	local breakers: { Breaker } = {}
	for breaker = 1, 4 do
		table.insert(breakers, { tag = tags[breaker], load = shown[breaker], box = boxOfBreaker[breaker] })
	end
	local seals: { Seal } = {}
	for _, box in BOXES do
		table.insert(seals, { box = box, seal = onBox[box] })
	end

	local cableRows = {}
	for index, tag in shuffled(random, tags) do
		table.insert(cableRows, { tostring(index), tag, book[tag], "" })
	end

	local jobs = shuffled(random, {
		{ "Swap cable", `{done[1]} + {done[2]}`, "DONE" },
		{ "Swap cable", `{dropped[1]} + {dropped[2]}`, "CANCELLED" },
		{ "New seal", `BOX {resealed} {newSeal}`, "DONE" },
		{ "New seal", `BOX {notResealed} {unusedSeal}`, "CANCELLED" },
		{ "Chore", CHORES[random:NextInteger(1, #CHORES)], "DONE" },
	})
	local jobRows = {}
	local number = random:NextInteger(20, 80)
	for index, job in jobs do
		table.insert(jobRows, { "W-" .. (number + index), job[1], job[2], job[3] })
	end

	local sealRows = {}
	for _, box in BOXES do
		table.insert(sealRows, { box, listed[box], "", "" })
	end

	local systemRows = {}
	for index, system in shuffled(random, systems) do
		local list = table.concat(shuffled(random, needs[system]), ", ")
		table.insert(systemRows, { tostring(index), system, if list == "" then "-" else list, tostring(normal[system]) })
	end

	local ruleRows = {
		{ "1", `HEAT {limit}+`, "Biggest free", "load first" },
		{ "2", `UNDER {limit}`, "Smallest free", "load first" },
		{ "3", "HACKED BOX", "Reports", "what it likes" },
	}

	local screens: { Screen } = {
		{ title = "CABLE BOOK", note = "Drawn before this week's work orders.", headers = { "LINE", "CABLE", "FEEDS", "" }, rows = cableRows },
		{ title = "WORK ORDERS", note = "Swaps are done in pairs. Not every job gets finished.", headers = { "NO.", "JOB", "DETAIL", "STATUS" }, rows = jobRows },
		{ title = "SEAL LIST", note = "As first fitted. Nobody opens a box without breaking its seal.", headers = { "BOX", "SEAL", "", "" }, rows = sealRows },
		{ title = "PLANT SYSTEMS", note = "Pull the floor out from under a system and it burns.", headers = { "NO.", "SYSTEM", "NEEDS", "NORMAL MW" }, rows = systemRows },
		{ title = "SHUTDOWN RULES", note = "Free: nothing still running needs it. Trust gauges you can touch.", headers = { "RULE", "IF", "THEN", "" }, rows = ruleRows },
	}
	local places: { string } = {}
	for _, info in Config.Stations do
		table.insert(places, info.name)
	end
	random:Shuffle(places)
	local byStation: { [string]: Screen } = {}
	for index, screen in screens do
		byStation[places[index]] = screen
	end

	local way = if isHot then "biggest" else "smallest"
	return {
		brief = "Shut the plant down safely. EON is inside one of its boxes.",
		plant = { heat = heat, breakers = breakers, seals = seals },
		screens = byStation,
		answer = { order = order, box = hacked },
		solution = `Box {hacked} was hacked (its seal should read {expected}), so its gauge lied. `
			.. `At heat {heat} the {way} free load stopped first: breakers {table.concat(order, ", ")}.`,
	}
end

function PlantPuzzle.new(random: Random): Puzzle
	while true do
		local puzzle = attempt(random)
		if puzzle then
			return puzzle
		end
	end
end

return PlantPuzzle
