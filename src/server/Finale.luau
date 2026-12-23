--!strict
-- The last puzzle: five cables on the core, cut in the right order. Each
-- station shows one fact about the order. Only all five together settle it.

export type Finale = { order: { string }, clues: { string } }

type Fact = { text: string, holds: ({ [string]: number }) -> boolean }

local COLORS = { "RED", "BLUE", "GREEN", "GOLD", "WHITE" }

local Finale = { Colors = COLORS }

local function placesOf(order: { string }): { [string]: number }
	local places = {}
	for place, color in order do
		places[color] = place
	end
	return places
end

-- Every order the five cables could go in.
local everyOrder: { { [string]: number } } = {}
local function fill(order: { string }, left: { string })
	if #left == 0 then
		table.insert(everyOrder, placesOf(order))
	end
	for index, color in left do
		local nextOrder, nextLeft = table.clone(order), table.clone(left)
		table.insert(nextOrder, color)
		table.remove(nextLeft, index)
		fill(nextOrder, nextLeft)
	end
end
fill({}, COLORS)

-- Every fact we could state. None of them names a place outright.
local facts: { Fact } = {}
for i, a in COLORS do
	table.insert(facts, {
		text = `{a} is not first and not last.`,
		holds = function(p)
			return p[a] ~= 1 and p[a] ~= 5
		end,
	})
	for j, b in COLORS do
		if i ~= j then
			table.insert(facts, {
				text = `{a} is cut some time before {b}.`,
				holds = function(p)
					return p[a] < p[b]
				end,
			})
		end
		if i < j then
			table.insert(facts, {
				text = `{a} and {b} are cut one right after the other. We do not know which is first.`,
				holds = function(p)
					return math.abs(p[a] - p[b]) == 1
				end,
			})
			table.insert(facts, {
				text = `Exactly one cable is cut between {a} and {b}.`,
				holds = function(p)
					return math.abs(p[a] - p[b]) == 2
				end,
			})
			table.insert(facts, {
				text = `{a} and {b} are never cut back to back.`,
				holds = function(p)
					return math.abs(p[a] - p[b]) > 1
				end,
			})
		end
	end
end

local function countOrders(chosen: { Fact }, skip: number?): number
	local count = 0
	for _, places in everyOrder do
		local fits = true
		for index, fact in chosen do
			if index ~= skip and not fact.holds(places) then
				fits = false
				break
			end
		end
		if fits then
			count += 1
		end
	end
	return count
end

function Finale.new(random: Random): Finale
	while true do
		local order = table.clone(COLORS)
		random:Shuffle(order)
		local places = placesOf(order)
		local truths: { Fact } = {}
		for _, fact in facts do
			if fact.holds(places) then
				table.insert(truths, fact)
			end
		end

		for _ = 1, 60 do
			random:Shuffle(truths)
			local chosen = { truths[1], truths[2], truths[3], truths[4], truths[5] }
			local isGood = countOrders(chosen) == 1
			-- Every fact has to matter, so no station can be skipped.
			for index = 1, 5 do
				isGood = isGood and countOrders(chosen, index) > 1
			end
			if isGood then
				local clues = {}
				for _, fact in chosen do
					table.insert(clues, fact.text)
				end
				return { order = order, clues = clues }
			end
		end
	end
end

return Finale
