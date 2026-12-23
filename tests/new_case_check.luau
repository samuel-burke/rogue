-- Run in Studio on the Server during play. Solves the three newer cases from
-- their screens alone and checks there is exactly one answer. It also checks
-- that skipping one check leads somewhere else.
local Case = require(game.ServerScriptService.Server.Case)
local PLACES = { "POWER", "WATER", "FOOD", "AVIATION", "SILOS" }
local report = {}

local function rows(case, title)
	for _, s in case.screens do
		if s.title == title then
			return s.rows
		end
	end
	error("no screen " .. title)
end

local function minutes(text)
	local h, m = string.match(text, "(%d+):(%d+)")
	return tonumber(h) * 60 + tonumber(m)
end

-- Each solver takes the name of one check to leave out, or nothing.
local solvers, skips = {}, {}

skips.CopiedBadge = { "clocks", "cart", "walk" }
function solvers.CopiedBadge(case, skip)
	local offset = {}
	for _, r in rows(case, "CLOCK CHECK") do
		local n = tonumber(string.match(r[3], "%d+")) or 0
		offset[r[1]] = if string.find(r[3], "SLOW", 1, true) then -n else n
	end
	local swipes = {}
	for _, title in { "WEST DOORS", "EAST DOORS" } do
		for _, r in rows(case, title) do
			local at = minutes(r[1]) - (if skip == "clocks" then 0 else offset[r[2]])
			swipes[r[3]] = swipes[r[3]] or {}
			table.insert(swipes[r[3]], { at = at, door = r[2], owner = r[4] })
		end
	end
	local answers, quickest, best = {}, {}, math.huge
	for badge, pair in swipes do
		assert(#pair == 2, "a badge needs two swipes")
		table.sort(pair, function(a, b)
			return a.at < b.at
		end)
		local first, second = pair[1], pair[2]
		local took = second.at - first.at
		local rode = false
		for _, r in rows(case, "CART LOG") do
			if skip ~= "cart" and r[2] == first.owner and minutes(r[1]) <= first.at and second.at <= minutes(r[4]) then
				rode = true
			end
		end
		local walk
		for _, r in rows(case, "WALKING TIMES") do
			if (r[1] == first.door and r[2] == second.door) or (r[2] == first.door and r[1] == second.door) then
				walk = tonumber(string.match(r[3], "%d+"))
			end
		end
		assert(walk, "no walking time")
		if not rode and took < walk then
			table.insert(answers, badge)
		end
		-- Without the table, the quickest trip looks worst.
		if not rode and took <= best then
			if took < best then
				quickest, best = {}, took
			end
			table.insert(quickest, badge)
		end
	end
	return if skip == "walk" then quickest else answers
end

skips.CleanBackup = { "system", "tests", "shifts" }
function solvers.CleanBackup(case, skip)
	local hit
	for _, r in rows(case, "ALERTS") do
		if r[3] == "FILES LOCKED" then
			assert(not hit, "two locked systems")
			hit = r[2]
		end
	end
	local entry
	for _, r in rows(case, "LOGINS") do
		local atWork = false
		for _, s in rows(case, "WHO WAS AT WORK") do
			if skip ~= "shifts" and s[2] == r[2] and s[1] <= r[1] and r[1] <= s[4] then
				atWork = true
			end
		end
		if r[4] == "GOT IN" and not atWork and (not entry or r[1] < entry) then
			entry = r[1]
		end
	end
	local opens = {}
	for _, r in rows(case, "RESTORE TESTS") do
		opens[r[3]] = r[4] == "OPENS"
	end
	local newest, answers = "", {}
	for _, r in rows(case, "BACKUP LIST") do
		if (skip == "system" or r[2] == hit) and (skip == "tests" or opens[r[3]]) and r[1] < entry and r[1] > newest then
			newest, answers = r[1], { r[3] }
		end
	end
	return answers
end

skips.QuietLeak = { "updates", "results" }
function solvers.QuietLeak(case, skip)
	local explained = {}
	for _, title in { "DAY LOG", "NIGHT LOG" } do
		for _, r in rows(case, title) do
			local times = if r[4] == "SENT TWICE" then 2 elseif r[4] == "FAILED" then 0 else 1
			if skip == "results" then
				times = 1
			end
			explained[r[3]] = (explained[r[3]] or 0) + times * tonumber(string.match(r[2], "%d+"))
		end
	end
	if skip ~= "updates" then
		for _, r in rows(case, "UPDATE DESK") do
			explained[r[3]] += tonumber(string.match(r[2], "%d+"))
		end
	end
	local counted = {}
	for _, r in rows(case, "GATE COUNT") do
		counted[r[1]] = tonumber(string.match(r[3], "%d+"))
	end
	local answers = {}
	for _, r in rows(case, "SOCKET MAP") do
		if counted[r[1]] > explained[r[3]] then
			table.insert(answers, r[3])
		end
	end
	return answers
end

for _, kind in { "CopiedBadge", "CleanBackup", "QuietLeak" } do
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
			for _, s in case.screens do
				assert(#s.headers == 4 and #s.rows <= 7, "screen is the wrong shape")
			end
			assert(#case.solution < 130, "solution too long")

			for _, skip in skips[kind] do
				local left = solvers[kind](case, skip)
				assert(#left ~= 1 or left[1] ~= case.answer, `{skip} check is not needed`)
			end
			sample = `{case.solution} Answer: {case.answer}`
		end)
		if not ok then
			bad += 1
			first = first or `seed {seed}: {problem}`
		end
		if seed % 100 == 0 then
			task.wait()
		end
	end
	table.insert(report, `{kind}: {bad} bad of 1000. {first or ""} e.g. {sample}`)
end
return table.concat(report, "\n")
