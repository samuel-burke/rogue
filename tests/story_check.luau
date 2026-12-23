-- Run in Studio on the Server during play. Solves every trap from the shown
-- clues alone, finds the bait from the lore alone, and checks the pieces, the
-- endings and EON's clock. It uses its own folder, so the game is not touched.
local HttpService = game:GetService("HttpService")
local Workspace = game:GetService("Workspace")
local Story = require(game.ServerScriptService.Server.Story)
local Takeover = require(game.ServerScriptService.Server.Takeover)
local report = {}

local function byTitle(screens, title)
	for _, s in screens do
		if s.title == title then return s.rows end
	end
	error("no screen " .. title)
end

local function minutes(text)
	local h, m = string.match(text, "(%d+):(%d+)")
	return tonumber(h) * 60 + tonumber(m)
end

-- `skip` names one check to leave out.
local function solve(screens, skip)
	local shifts, wires, works = {}, {}, {}
	for _, r in byTitle(screens, "WHO WAS IN") do shifts[r[2]] = { minutes(r[1]), minutes(r[4]) } end
	for _, r in byTitle(screens, "LINE MAP") do wires[r[1]] = { r[2], r[3] } end
	for _, r in byTitle(screens, "LINE TEST") do works[r[1]] = r[2] == "WORKS" end

	local place, from = nil, -1
	for _, r in byTitle(screens, "SIGHTINGS") do
		local at, shift = minutes(r[1]), shifts[r[3]]
		local isReal = shift ~= nil and at >= shift[1] and at <= shift[2]
		if (isReal or skip == "shifts") and at > from then place, from = r[2], at end
	end
	assert(place, "no real sighting")
	if skip == "times" then from = -1 end
	if skip ~= "moves" then
		for _, r in byTitle(screens, "LINE LOG") do
			local ends = wires[r[2]]
			if minutes(r[1]) > from and (r[3] == "OPENED" or skip == "failed") then
				if ends[1] == place then place = ends[2] elseif ends[2] == place then place = ends[1] end
			end
		end
	end
	local close = {}
	for name, ends in wires do
		if (ends[1] == place or ends[2] == place) and (works[name] or skip == "dead") then table.insert(close, name) end
	end
	table.sort(close)
	return place, close
end

local function byRole(story, role)
	for _, piece in story.pieces do
		if piece.role == role then return piece.text end
	end
	error("no piece " .. role)
end

-- The file whose value, in the list, is the one the other piece talks about.
local function findBait(story, baits)
	local key, check = byRole(story, "Key"), byRole(story, "Check")
	local value = string.match(key, "Day (%d+)") or string.match(key, "unit (%d+)")
		or string.match(key, "(%d%d:%d%d)") or string.match(key, "(%d+) pages")
	assert(value, "no value in the key piece")
	local found = {}
	for _, bait in baits do
		local row = string.match(check, bait .. ": Day (%d+)") or string.match(check, "Unit (%d+): " .. bait)
			or string.match(check, "(%d%d:%d%d), " .. bait) or string.match(check, bait .. ", (%d+) pages")
		if row == value then table.insert(found, bait) end
	end
	assert(#found == 1, `{#found} files fit the lore`)
	return found[1]
end

local function countWords(text)
	local n = 0
	for _ in string.gmatch(text, "%S+") do n += 1 end
	return n
end

-- Stories, lore and traps
local bad, first, sample = 0, nil, nil
local places, stories, longest = {}, {}, 0
local started = os.clock()
for seed = 1, 400 do
	local ok, problem = pcall(function()
		local id = Story.Ids[seed % #Story.Ids + 1]
		local story = Story.new(Random.new(seed), id)
		assert(story.id == id, "wrong storyline")
		assert(#story.pieces == 8, "not eight pieces")
		local near, far = 0, 0
		for _, piece in story.pieces do
			local n = countWords(piece.text)
			longest = math.max(longest, n)
			assert(n <= 35, `{piece.id} has {n} words`)
			assert(not string.find(piece.text .. piece.title, "[{}]"), piece.id .. " has a gap")
			if piece.role ~= "Twist" then
				if piece.isFar then far += 1 else near += 1 end
			end
		end
		assert(near == 6 and far == 1, `{near} near and {far} far`)

		local trap = story.trap
		local screens = HttpService:JSONDecode(HttpService:JSONEncode(trap.screens))
		local answer = trap.answer
		for _, name in { "POWER", "WATER", "FOOD", "AVIATION", "SILOS" } do
			assert(screens[name], "station with nothing to show: " .. name)
			assert(#screens[name].headers == 4 and #screens[name].rows <= 7, "bad screen")
			for _, r in screens[name].rows do assert(#r == 4, "bad row") end
		end

		local bait = findBait(story, trap.panel.baits)
		assert(bait == answer.bait, "the lore names another file")
		assert(not string.find(byRole(story, "Lie"), bait), "the lie tells the truth")
		assert(#trap.panel.baits == 5 and #trap.panel.lines == 7, "bad panel")

		local place, close = solve(screens)
		assert(place == answer.place, `solved {place}, wanted {answer.place}`)
		assert(Story.Trap.check(trap, place, bait, close), "the right answer is refused")
		for _, skip in { "shifts", "failed", "times", "moves" } do
			assert(solve(screens, skip) ~= place, "skipping this changes nothing: " .. skip)
		end
		local _, all = solve(screens, "dead")
		assert(#all > #close, "no dead line to notice")

		-- Exactly one of every possible try is right.
		local right, tries = 0, 0
		for _, p in { "POWER", "WATER", "FOOD", "AVIATION", "SILOS" } do
			for _, b in trap.panel.baits do
				for set = 0, 127 do
					local closed = {}
					for index, name in trap.panel.lines do
						if bit32.btest(set, bit32.lshift(1, index - 1)) then table.insert(closed, name) end
					end
					tries += 1
					if Story.Trap.check(trap, p, b, closed) then right += 1 end
				end
			end
		end
		assert(right == 1, `{right} of {tries} tries are right`)

		-- Reading counts once, and both pieces are needed.
		for _, piece in story.pieces do
			if piece.role == "Key" then
				assert(story.read(piece.id) and not story.read(piece.id), "read twice")
			end
		end
		assert(story.found() == 1 and not story.knowsTruth(), "half the truth counts as all")
		for _, piece in story.pieces do story.read(piece.id) end
		assert(story.found() == 8 and story.knowsTruth(), "everything was read")

		places[answer.place] = (places[answer.place] or 0) + 1
		stories[id] = (stories[id] or 0) + 1
		sample = trap
	end)
	if not ok then
		bad += 1
		first = first or `seed {seed}: {problem}`
	end
	if seed % 10 == 0 then task.wait() end
end
table.insert(report, `Stories: {bad} bad of 400 in {math.floor((os.clock() - started) * 10) / 10}s, longest piece {longest} words. {first or ""}`)
table.insert(report, `Places: {HttpService:JSONEncode(places)} Storylines: {HttpService:JSONEncode(stories)}`)

-- Endings
local story = Story.new(Random.new(5))
local function facts(changes)
	local result = {
		drive = "Unused", driveAt = nil, holder = nil, coreCut = true, copyDestroyed = true, stage = 3,
		wins = 3, losses = 1, falseOrders = 0, loreFound = 8, knowsTruth = true,
	}
	for name, value in changes do result[name] = value end
	return result
end
local cases = {
	{ "Trapped", { drive = "Trapped", driveAt = "WATER", holder = "Sam", stage = 6, falseOrders = 3 } },
	{ "ShutDown", {} },
	{ "ShutDown", { drive = "Elsewhere", stage = 5 } },
	{ "LetYouWin", { knowsTruth = false } },
	{ "LetYouWin", { copyDestroyed = false } },
	{ "LetYouWin", { drive = "Wrong", stage = 6 } },
	{ "Blackout", { stage = 6 } },
	{ "Blackout", { stage = 5, copyDestroyed = false } },
	{ "Overrun", { coreCut = false } },
	{ "Overrun", { coreCut = false, stage = 5, falseOrders = 1 } },
	{ "LastWar", { coreCut = false, falseOrders = 1 } },
	{ "LastWar", { coreCut = false, stage = 6, falseOrders = 2 } },
}
local wrong, seen = 0, 0
for number, c in cases do
	local ending = story.ending(facts(c[2]))
	local seconds = 0
	for _, line in ending.lines do seconds += line.seconds end
	if ending.id ~= c[1] or seconds < 12 or seconds > 32 or ending.lines[#ending.lines].voice ~= "Title" then
		wrong += 1
		table.insert(report, `Ending {number}: wanted {c[1]}, got {ending.id} in {seconds}s`)
	end
	seen = Story.unlock(-1, ending.id)
end
local seconds = 0
for _, line in story.opening.lines do seconds += line.seconds end
table.insert(report, `Endings: {wrong} bad of {#cases}, {seen} of {Story.EndingCount} seen. Opening {seconds}s.`)

-- EON's clock, on a folder of its own
local folder = Instance.new("Folder")
folder:SetAttribute("State", "Quiet")
folder:SetAttribute("EndsAt", 0)
folder:SetAttribute("Broken", '["WATER"]')
folder:SetAttribute("Losses", 1)
local taken = {}
local slow = Takeover.new(folder, Random.new(1))
slow.StageTaken:Connect(function(stage) table.insert(taken, stage) end)
slow:add(0.22)
assert(slow:getStage() == 2, "0.22 should be stage 2")
slow:add(-1)
assert(slow:getStage() == 2 and slow:getProgress() == Takeover.Stages[2], "a stage was given back")
slow:add(5)
assert(slow:getStage() == 6 and slow:getProgress() == 1, "it never gets everything")
task.wait(0.2)
assert(table.concat(taken, "") == "123456", "stages came as " .. table.concat(taken, ","))
assert(folder:GetAttribute("TakeoverStage") == 6, "the stage is not shared")

-- Forty times faster: about eight minutes of moments in twelve seconds.
local kinds, open, overlaps, unfair = {}, 0, 0, 0
local fast = Takeover.new(folder, Random.new(2), 40)
fast.Moment:Connect(function(kind, data)
	kinds[kind] = (kinds[kind] or 0) + 1
	open += 1
	if open > 1 then overlaps += 1 end
	if kind == "StationDark" and data.station == "WATER" then unfair += 1 end
end)
fast.MomentEnded:Connect(function() open -= 1 end)
fast:add(1)
folder:SetAttribute("State", "Alert")
folder:SetAttribute("EndsAt", Workspace:GetServerTimeNow() + 1000)
fast:start()
task.wait(12)
fast:stop()
task.wait(0.2)
table.insert(report, `Moments: {HttpService:JSONEncode(kinds)}, {overlaps} at once, {open} left open, {unfair} unfair`)
folder:Destroy()

if sample then
	table.insert(report, `e.g. {HttpService:JSONEncode(sample)}`)
end
return table.concat(report, "\n")
