--!strict
-- PHISHING: every fake has a tell a careful reader can see, no real one does,
-- and the same seed always makes the same inbox.

local Phish = require("../src/shared/Cyber/PhishPuzzle")

local SEEDS = 400

local function same(a: any, b: any): boolean
	if type(a) ~= "table" or type(b) ~= "table" then
		return a == b
	end
	for key, value in a do
		if not same(value, b[key]) then
			return false
		end
	end
	for key in b do
		if a[key] == nil then
			return false
		end
	end
	return true
end

local function allMessages(puzzle: any): { any }
	local list = table.clone(puzzle.messages)
	for _, spare in puzzle.spares do
		table.insert(list, spare)
	end
	return list
end

return function(t)
	t.test("same seed, same puzzle", function()
		for level = 1, 5 do
			for seed = 1, 50 do
				t.ok(same(Phish.generate(seed, level), Phish.generate(seed, level)), `seed {seed} level {level} changed`)
			end
		end
	end)

	t.test("different seeds give different inboxes", function()
		local a = Phish.generate(11, 3)
		local b = Phish.generate(12, 3)
		t.ok(not same(a, b), "two seeds made the same inbox")
	end)

	t.test("inbox size follows the level", function()
		for level = 1, 5 do
			for seed = 1, SEEDS do
				local puzzle = Phish.generate(seed, level)
				t.eq(#puzzle.messages, Phish.COUNTS[level], `count at level {level}`)
				t.eq(#puzzle.spares, Phish.SPARES, "spares")
				t.eq(#puzzle.ours, 2, "two domains of ours")
				t.ok(puzzle.ours[1] ~= puzzle.ours[2], "our two domains differ")
			end
		end
	end)

	t.test("levels outside 1 to 5 are clamped", function()
		t.eq(#Phish.generate(5, 0).messages, Phish.COUNTS[1], "level 0")
		t.eq(#Phish.generate(5, 9).messages, Phish.COUNTS[5], "level 9")
	end)

	t.test("always some fakes and some real ones", function()
		for level = 1, 5 do
			for seed = 1, SEEDS do
				local fakes = 0
				local puzzle = Phish.generate(seed, level)
				for _, message in puzzle.messages do
					if message.fake then
						fakes += 1
					end
				end
				t.ok(fakes >= 1 and fakes < #puzzle.messages, `seed {seed} level {level} has {fakes} fakes`)
			end
		end
	end)

	t.test("every fake has a tell, no real message has one", function()
		for level = 1, 5 do
			for seed = 1, SEEDS do
				local puzzle = Phish.generate(seed, level)
				for _, message in allMessages(puzzle) do
					local tells = Phish.tellsOf(puzzle, message)
					if message.fake then
						t.ok(#tells >= 1, `seed {seed} level {level}: fake from {message.fromDomain} has no tell`)
						t.ok(table.find(tells, message.tell) ~= nil, `seed {seed} level {level}: its own tell {message.tell} is not visible`)
					else
						t.eq(#tells, 0, `seed {seed} level {level}: real from {message.fromDomain} has a tell`)
						t.eq(message.tell, nil, "real message carries a tell")
					end
				end
			end
		end
	end)

	t.test("low levels use only the easy tells", function()
		for seed = 1, SEEDS do
			local puzzle = Phish.generate(seed, 1)
			for _, message in allMessages(puzzle) do
				if message.fake then
					t.ok(message.tell == "Sender" or message.tell == "Auth", `level 1 used {message.tell}`)
				end
				t.eq(message.linkReal, message.linkText, "level 1 links never hide")
				-- Urgency matches the fakes, so it is a fair hint at first.
				t.eq(message.urgent, message.fake, "level 1 urgency")
			end
		end
	end)

	t.test("high levels have urgent real orders and calm fakes", function()
		local urgentReal, calmFake, hiddenLink, ourReplyTo = 0, 0, 0, 0
		for seed = 1, SEEDS do
			local puzzle = Phish.generate(seed, 5)
			for _, message in allMessages(puzzle) do
				if message.urgent and not message.fake then
					urgentReal += 1
				end
				if not message.urgent and message.fake then
					calmFake += 1
				end
				if message.linkReal ~= message.linkText then
					hiddenLink += 1
				end
				if not message.fake and message.replyTo then
					ourReplyTo += 1
				end
			end
		end
		t.ok(urgentReal > 0, "no urgent real orders at level 5")
		t.ok(calmFake > 0, "no calm fakes at level 5")
		t.ok(hiddenLink > 0, "no hidden links at level 5")
		t.ok(ourReplyTo > 0, "no real reply-to at another of our domains")
	end)

	t.test("look-alikes are never one of ours", function()
		for level = 1, 5 do
			for seed = 1, SEEDS do
				local puzzle = Phish.generate(seed, level)
				for _, message in allMessages(puzzle) do
					if message.tell == "Sender" then
						t.ok(not Phish.isOurs(puzzle, message.fromDomain), `{message.fromDomain} is ours`)
					end
				end
			end
		end
	end)

	t.test("text stays short enough for a phone", function()
		for level = 1, 5 do
			for seed = 1, SEEDS do
				local puzzle = Phish.generate(seed, level)
				for _, message in allMessages(puzzle) do
					t.ok(#`{message.fromUser}@{message.fromDomain}` <= 28, `long sender {message.fromDomain}`)
					t.ok(#message.linkReal <= 34, `long link {message.linkReal}`)
					t.ok(#message.subject <= 30, `long subject {message.subject}`)
					t.ok(#Phish.reason(puzzle, message) <= 44, `long reason {Phish.reason(puzzle, message)}`)
				end
			end
		end
	end)

	t.test("host reads mail and web addresses", function()
		t.eq(Phish.host("ops@cmd.base"), "cmd.base", "mail")
		t.eq(Phish.host("cmd.base/roster"), "cmd.base", "web")
		t.eq(Phish.host("cmd.base.login.grid/badge"), "cmd.base.login.grid", "nested")
		t.eq(Phish.host("cmd.base"), "cmd.base", "bare")
	end)

	t.test("judge and reason", function()
		local puzzle = { ours = { "cmd.base", "depot.grid" }, messages = {}, spares = {} }
		local real = {
			fromUser = "ops", fromDomain = "cmd.base", replyTo = "duty@depot.grid", authPass = true,
			subject = "Power test tonight", urgent = true, linkText = "cmd.base/power",
			linkReal = "cmd.base/power", fake = false, tell = nil,
		}
		t.ok(Phish.judge(real :: any, false), "trusting a real one is right")
		t.ok(not Phish.judge(real :: any, true), "reporting a real one is wrong")
		t.eq(#Phish.tellsOf(puzzle :: any, real :: any), 0, "real has no tell")
		t.eq(Phish.reason(puzzle :: any, real :: any), "REAL: IT PASSED EVERY CHECK", "real reason")

		local fake = table.clone(real)
		fake.fake = true
		fake.linkReal = "cmd.base.login.grid/power"
		t.ok(Phish.judge(fake :: any, true), "reporting a fake is right")
		t.ok(not Phish.judge(fake :: any, false), "trusting a fake is wrong")
		t.eq(Phish.tellsOf(puzzle :: any, fake :: any)[1], "Link", "hidden link found")
		t.eq(Phish.reason(puzzle :: any, fake :: any), "FAKE: LINK GOES TO cmd.base.login.grid", "link reason")

		local spoofed = table.clone(real)
		spoofed.authPass = false
		t.eq(Phish.tellsOf(puzzle :: any, spoofed :: any)[1], "Auth", "failed check found")

		local lookAlike = table.clone(real)
		lookAlike.fromDomain = "crnd.base"
		t.eq(Phish.tellsOf(puzzle :: any, lookAlike :: any)[1], "Sender", "look-alike found")

		local away = table.clone(real)
		away.replyTo = "ops@cmd-help.base"
		t.eq(Phish.tellsOf(puzzle :: any, away :: any)[1], "ReplyTo", "outside reply-to found")
		t.eq(Phish.reason(puzzle :: any, away :: any), "FAKE: REPLIES GO TO cmd-help.base", "reply-to reason")
	end)
end
