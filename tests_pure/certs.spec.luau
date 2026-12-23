--!strict
-- FAKE CERTIFICATE: every bad certificate has a tell a careful reader can see,
-- no good one does, EON's trick shows from level 3, and the same seed always
-- makes the same list.

local Certs = require("../src/shared/Cyber/CertsPuzzle")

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

return function(t)
	t.test("same seed, same puzzle", function()
		for level = 1, 5 do
			for seed = 1, 50 do
				t.ok(same(Certs.generate(seed * 7919, level), Certs.generate(seed * 7919, level)), `seed {seed} level {level} changed`)
			end
		end
	end)

	t.test("different seeds give different lists", function()
		local differ = 0
		for seed = 1, 50 do
			if not same(Certs.generate(seed, 3), Certs.generate(seed + 1, 3)) then
				differ += 1
			end
		end
		t.ok(differ >= 48, `only {differ} of 50 differed`)
	end)

	t.test("sizes follow the level", function()
		for level = 1, 5 do
			for seed = 1, SEEDS do
				local puzzle = Certs.generate(seed, level)
				t.eq(#puzzle.connections, Certs.CONNECTIONS[level], `connections at level {level}`)
				t.eq(#puzzle.trusted, 2, "two trusted issuers")
				t.ok(puzzle.trusted[1] ~= puzzle.trusted[2], "the trusted issuers differ")
				local bad, pinned = 0, 0
				local hosts: { [string]: boolean } = {}
				for _, connection in puzzle.connections do
					if connection.bad then
						bad += 1
					end
					if connection.pinned then
						pinned += 1
					end
					t.ok(not hosts[connection.host], "one connection per host")
					hosts[connection.host] = true
				end
				t.eq(bad, Certs.BAD[level], `bad at level {level}`)
				t.eq(pinned, Certs.PINNED[level], `pinned at level {level}`)
				t.ok(bad < #puzzle.connections, "at least one good connection")
			end
		end
	end)

	t.test("levels outside 1 to 5 are clamped", function()
		t.eq(#Certs.generate(5, 0).connections, Certs.CONNECTIONS[1], "level 0")
		t.eq(#Certs.generate(5, 9).connections, Certs.CONNECTIONS[5], "level 9")
	end)

	t.test("every bad one has a tell, no good one has any", function()
		for level = 1, 5 do
			for seed = 1, SEEDS do
				local puzzle = Certs.generate(seed, level)
				for _, connection in puzzle.connections do
					local tells = Certs.tellsOf(puzzle, connection)
					if connection.bad then
						t.ok(#tells >= 1, `seed {seed} level {level}: bad {connection.host} has no tell`)
						t.ok(table.find(tells, connection.tell) ~= nil, `seed {seed} level {level}: its own tell {connection.tell} is not visible`)
					else
						t.eq(#tells, 0, `seed {seed} level {level}: good {connection.host} has a tell`)
						t.eq(connection.tell, nil, "a good one carries a tell")
					end
				end
			end
		end
	end)

	t.test("a forged certificate never carries the pinned key", function()
		for level = 1, 5 do
			for seed = 1, SEEDS do
				local puzzle = Certs.generate(seed, level)
				for _, connection in puzzle.connections do
					local pinned = connection.pinned
					if pinned and connection.bad and connection.tell ~= "Expired" then
						t.ok(connection.pin ~= pinned, `seed {seed} level {level}: a fake has the pinned key`)
					end
					if pinned and not connection.bad then
						t.eq(connection.pin, pinned, "a good one matches its pin")
					end
				end
			end
		end
	end)

	t.test("the trick: from level 3 one fake passes everything but the pin", function()
		for level = 1, 5 do
			for seed = 1, SEEDS do
				local puzzle = Certs.generate(seed, level)
				local tricks = 0
				for _, connection in puzzle.connections do
					if connection.trick then
						tricks += 1
						local tells = Certs.tellsOf(puzzle, connection)
						t.eq(#tells, 1, "the trick has one tell")
						t.eq(tells[1], "Pin", "and it is the pin")
						t.ok(connection.stamp, "the trick wears the stamp")
						t.ok(Certs.isTrusted(puzzle, connection.issuer), "the trick has a trusted issuer")
						t.eq(connection.subject, connection.host, "the trick has the right host")
					end
				end
				t.eq(tricks, if level >= Certs.TRICK_FROM then 1 else 0, `tricks at level {level}`)
			end
		end
	end)

	t.test("low levels have no stamps and no pins, high levels stamp good ones too", function()
		local stampedGood = 0
		for seed = 1, SEEDS do
			for _, connection in Certs.generate(seed, 2).connections do
				t.ok(not connection.stamp, "a stamp at level 2")
				t.eq(connection.pinned, nil, "a pin at level 2")
			end
			for _, connection in Certs.generate(seed, 4).connections do
				if connection.stamp and not connection.bad then
					stampedGood += 1
				end
			end
		end
		t.ok(stampedGood > 0, "the stamp is only ever on the trick")
	end)

	t.test("look-alikes are close at high levels", function()
		local close, near = 0, 0
		for seed = 1, SEEDS do
			local puzzle = Certs.generate(seed, 5)
			for _, connection in puzzle.connections do
				if connection.tell == "Host" and string.find(connection.subject, connection.host, 1, true) == 1 then
					close += 1
				end
				if connection.trick then
					-- One character apart.
					local diff = 0
					for index = 1, #connection.pin do
						if string.sub(connection.pin, index, index) ~= string.sub(connection.pinned :: string, index, index) then
							diff += 1
						end
					end
					t.eq(diff, 1, `pin {connection.pin} against {connection.pinned}`)
					near += 1
				end
			end
		end
		t.ok(close > 0, "no our-name-first host at level 5")
		t.ok(near > 0, "no trick at level 5")
	end)

	t.test("dates read right and expiry is strict", function()
		t.eq(Certs.dateOf(0), "2031-01-01", "day 0")
		t.eq(Certs.dateOf(31), "2031-02-01", "February")
		t.eq(Certs.dateOf(364), "2031-12-31", "end of year")
		t.eq(Certs.dateOf(365), "2032-01-01", "next year")
		t.eq(Certs.dateOf(365 + 59), "2032-02-29", "leap day")
		t.eq(Certs.dateOf(-1), "2030-12-31", "the year before")
		local puzzle = { today = "2031-05-10", trusted = { "GRIDSAFE CA" }, connections = {} }
		local connection = {
			system = "POWER", host = "grid.ops.base", subject = "grid.ops.base", issuer = "GRIDSAFE CA",
			validUntil = "2031-05-10", pin = "3F:A9:1C:7E", pinned = "3F:A9:1C:7E", stamp = false,
			bad = false, tell = nil, trick = false,
		}
		t.ok(not Certs.isExpired(puzzle :: any, connection :: any), "good through its last day")
		connection.validUntil = "2031-05-09"
		t.ok(Certs.isExpired(puzzle :: any, connection :: any), "one day late")
	end)

	t.test("expired dates sit near today at high levels", function()
		for seed = 1, SEEDS do
			local puzzle = Certs.generate(seed, 5)
			for _, connection in puzzle.connections do
				if connection.tell == "Expired" then
					local month = string.sub(puzzle.today, 1, 7)
					local before = string.sub(connection.validUntil, 1, 7)
					t.ok(connection.validUntil < puzzle.today, "expired")
					t.ok(month >= before, "same month or the one before")
				end
			end
		end
	end)

	t.test("judge and reason", function()
		local puzzle = { today = "2031-05-10", trusted = { "GRIDSAFE CA", "BASE ROOT CA" }, connections = {} }
		local good = {
			system = "POWER", host = "grid.ops.base", subject = "grid.ops.base", issuer = "GRIDSAFE CA",
			validUntil = "2031-09-01", pin = "3F:A9:1C:7E", pinned = "3F:A9:1C:7E", stamp = true,
			bad = false, tell = nil, trick = false,
		}
		t.ok(Certs.judge(good :: any, false), "allowing a good one is right")
		t.ok(not Certs.judge(good :: any, true), "blocking a good one is wrong")
		t.eq(Certs.reason(puzzle :: any, good :: any), "SAFE: EVERY CHECK PASSED", "good reason")

		local trick = table.clone(good)
		trick.bad = true
		trick.pin = "3F:A9:1C:7F"
		t.ok(Certs.judge(trick :: any, true), "blocking a fake is right")
		t.eq(Certs.tellsOf(puzzle :: any, trick :: any)[1], "Pin", "pin found")
		t.eq(Certs.reason(puzzle :: any, trick :: any), "FAKE: KEY IS NOT THE ONE WE PINNED", "pin reason")

		local host = table.clone(good)
		host.subject = "grid.0ps.base"
		t.eq(Certs.tellsOf(puzzle :: any, host :: any)[1], "Host", "host found")
		t.eq(Certs.reason(puzzle :: any, host :: any), "FAKE: ISSUED TO grid.0ps.base", "host reason")

		local self = table.clone(good)
		self.issuer = "grid.ops.base"
		t.eq(Certs.tellsOf(puzzle :: any, self :: any)[1], "Issuer", "self-signed found")
		t.eq(Certs.reason(puzzle :: any, self :: any), "FAKE: IT SIGNED ITSELF", "self-signed reason")

		local stranger = table.clone(good)
		stranger.issuer = "GR1DSAFE CA"
		t.eq(Certs.reason(puzzle :: any, stranger :: any), "FAKE: GR1DSAFE CA IS NOT TRUSTED", "issuer reason")

		local old = table.clone(good)
		old.validUntil = "2031-05-09"
		t.eq(Certs.reason(puzzle :: any, old :: any), "BLOCK: EXPIRED 2031-05-09", "expired reason")

		local unpinned = table.clone(good)
		unpinned.pinned = nil
		unpinned.pin = "00:11:22:33"
		t.eq(#Certs.tellsOf(puzzle :: any, unpinned :: any), 0, "no pin, no pin check")
	end)

	t.test("text stays short enough for a phone", function()
		for level = 1, 5 do
			for seed = 1, SEEDS do
				local puzzle = Certs.generate(seed, level)
				for _, connection in puzzle.connections do
					t.ok(#connection.subject <= 28, `long subject {connection.subject}`)
					t.ok(#connection.issuer <= 16, `long issuer {connection.issuer}`)
					t.eq(#connection.pin, 11, "pin is four pairs")
					t.ok(#Certs.reason(puzzle, connection) <= 44, `long reason {Certs.reason(puzzle, connection)}`)
				end
			end
		end
	end)
end
