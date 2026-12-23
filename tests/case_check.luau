-- Run in Studio on the Server during play. Solves every case from its screens
-- alone, the way players do, and checks there is exactly one answer.
local Case = require(game.ServerScriptService.Server.Case)
local Order = require(game.ServerScriptService.Server.Order)
local PLACES = { "POWER", "WATER", "FOOD", "AVIATION", "SILOS" }
local report = {}

local function byTitle(case, word)
	local found = {}
	for _, s in case.screens do
		if string.find(s.title, word, 1, true) then
			table.insert(found, s)
		end
	end
	return found
end

local solvers = {}
function solvers.StolenKey(case)
	local at, key
	for _, r in byTitle(case, "ORDERS")[1].rows do
		if r[4] == "NO RECORD" then
			assert(not key, "two unapproved orders")
			at, key = r[1], r[2]
		end
	end
	local left = {}
	for _, r in byTitle(case, "KEY")[1].rows do
		if r[1] == key then
			for i = 2, 4 do left[r[i]] = true end
		end
	end
	for _, title in { "DOOR", "KITCHEN" } do
		for _, r in byTitle(case, title)[1].rows do
			if r[1] <= at and at <= r[4] then left[r[2]] = nil end
		end
	end
	local answers = {}
	for _, r in byTitle(case, "DESK")[1].rows do
		if left[r[2]] then table.insert(answers, r[3]) end
	end
	return answers
end
function solvers.LongWayIn(case)
	local at, relay, size
	for _, r in byTitle(case, "EVENTS")[1].rows do
		if string.find(r[3], "Shut off", 1, true) then at, relay, size = r[1], r[2], r[4] end
	end
	for _ = 1, 10 do
		local from = {}
		for _, s in byTitle(case, "TRAFFIC") do
			for _, r in s.rows do
				if r[3] == relay and r[4] == size and r[1] < at then table.insert(from, r) end
			end
		end
		if #from == 0 then break end
		assert(#from == 1, "two possible senders")
		at, relay = from[1][1], from[1][2]
	end
	local answers = {}
	for _, r in byTitle(case, "ADDRESSES")[1].rows do
		if r[2] == relay then table.insert(answers, r[3]) end
	end
	return answers
end
function solvers.NoteToItself(case)
	local words, times = {}, {}
	for _, r in byTitle(case, "MESSAGE")[1].rows do
		words[tonumber(string.match(r[3], "%d"))] = r[2]
		table.insert(times, r[1])
	end
	local live = {}
	for _, r in byTitle(case, "DUTY")[1].rows do
		local all = true
		for _, t in times do all = all and r[1] <= t and t < r[4] end
		if all then table.insert(live, r[2]) end
	end
	local answers = {}
	for _, name in live do
		local digit = {}
		for _, r in byTitle(case, name .. " CODE")[1].rows do digit[r[2]] = r[3] end
		table.insert(answers, digit[words[1]] .. digit[words[2]] .. "-" .. digit[words[3]] .. digit[words[4]])
	end
	return answers
end

for _, kind in { "StolenKey", "LongWayIn", "NoteToItself" } do
	local bad, first, sample = 0, nil, nil
	for seed = 1, 1000 do
		local ok, problem = pcall(function()
			local case = Case.new(Random.new(seed), kind, PLACES)
			local answers = solvers[kind](case)
			assert(#answers == 1, `{#answers} answers`)
			assert(answers[1] == case.answer, `solved {answers[1]}, wanted {case.answer}`)
			assert(#case.choices >= 5 and #case.choices <= 6, `{#case.choices} choices`)
			local seen = {}
			for _, c in case.choices do
				assert(not seen[c], "same choice twice")
				seen[c] = true
			end
			assert(seen[case.answer], "answer not offered")
			for _, s in case.screens do assert(#s.rows <= 7, "too many rows") end
			sample = case.solution
		end)
		if not ok then
			bad += 1
			first = first or `seed {seed}: {problem}`
		end
		if seed % 200 == 0 then task.wait() end
	end
	table.insert(report, `{kind}: {bad} bad of 1000. {first or ""} e.g. {sample}`)
end

local wrong, tricks = 0, 0
for seed = 1, 1000 do
	local o = Order.new(Random.new(seed), 0.6)
	local isReal = false
	for _, l in o.directory do
		if l.name == o.target and l.number == o.line and l.status == "ON AIR" then isReal = true end
	end
	if isReal == o.isTrick then wrong += 1 end
	if o.isTrick then tricks += 1 end
end
table.insert(report, `Order: {wrong} bad of 1000, {tricks / 10}% tricks`)

local Finale = require(game.ServerScriptService.Server.Finale)
local started, sample = os.clock(), nil
for seed = 1, 60 do
	local f = Finale.new(Random.new(seed))
	assert(#f.order == 5 and #f.clues == 5, "finale is missing parts")
	sample = table.concat(f.order, ",") .. " from: " .. table.concat(f.clues, " / ")
	task.wait()
end
table.insert(report, `Finale: 60 made in {math.floor((os.clock() - started) * 100) / 100}s. e.g. {sample}`)
return table.concat(report, "\n")
