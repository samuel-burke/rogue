--!strict
-- FOOD. The puzzle behind the TAMPERED FOOD screen, with nothing from Roblox in
-- it, so it can be tested outside Studio.
--
-- Each shipment has a fingerprint made from its own fields. The depot signed
-- the fingerprints of what it sent. EON changed a route or a temperature on a
-- few rows, so their fingerprints no longer match anything signed. Later levels
-- add signed lines that look almost the same, and one line with no seal.
-- And while they are being read EON goes on writing in them (Manifest.rewrite).

local function newRng(seed: number)
	local state = math.floor(seed) % 2147483647
	if state <= 0 then
		state += 2147483646
	end
	local rng = {}
	-- Park-Miller. Same numbers on every device for the same seed.
	function rng.next(): number
		state = (state * 48271) % 2147483647
		return (state - 1) / 2147483646
	end
	function rng.int(low: number, high: number): number
		return low + math.floor(rng.next() * (high - low + 1))
	end
	return rng
end

export type Row = {
	batch: string,
	cargo: string,
	route: string,
	temp: number, -- the highest it may get, in C
	print: string, -- worked out from the fields as they are now
	tampered: boolean,
}

export type Line = {
	print: string,
	sealed: boolean, -- false: EON wrote it in, nobody signed it
}

export type Puzzle = {
	level: number,
	rows: { Row },
	ledger: { Line },
	tampered: number,
}

local Manifest = {}

-- How many of each, by level 1 to 5.
Manifest.ROWS = { 6, 6, 7, 7, 7 }
Manifest.BAD = { 2, 2, 2, 3, 3 }
Manifest.LOOKALIKES = { 1, 1, 2, 2, 3 }
Manifest.FORGED = { 0, 1, 1, 1, 1 }
-- Good rows EON changes while the player is at it, and rows it only seems to.
Manifest.REWRITES = { 1, 2, 2, 2, 2 }
Manifest.FEINTS = { 1, 1, 1, 1, 2 }
-- It never spoils more than this leaves, so there is always something to release.
Manifest.FEWEST_GOOD = 2

-- What a load is, and how warm it may get. Steps of 5 for dry goods.
local CARGO = {
	{ name = "GRAIN", temps = { 20, 25, 30 } },
	{ name = "RICE", temps = { 20, 25, 30 } },
	{ name = "FLOUR", temps = { 20, 25 } },
	{ name = "FORMULA", temps = { 20, 25 } },
	{ name = "WATER", temps = { 25, 30, 35 } },
	{ name = "MILK", temps = { 4, 5, 6 } },
	{ name = "EGGS", temps = { 5, 7, 8 } },
	{ name = "CHEESE", temps = { 4, 6, 8 } },
	{ name = "VACCINES", temps = { 2, 5, 8 } },
	{ name = "INSULIN", temps = { 2, 4, 8 } },
	{ name = "MEAT", temps = { -18, -20, -25 } },
}
local PLACES = { "RDU", "CLT", "GSO", "ILM", "AVL", "FAY", "ROA", "CHS" }
local HEX = "0123456789ABCDEF"
-- Pairs that are easy to misread at a glance.
local LOOKS_LIKE: { [string]: string } = {
	["0"] = "D",
	["D"] = "0",
	["8"] = "B",
	["B"] = "8",
	["1"] = "7",
	["7"] = "1",
	["E"] = "F",
	["F"] = "E",
	["3"] = "8",
	["6"] = "B",
	["C"] = "0",
	["5"] = "6",
}

-- Six hex characters from the row's fields. Any change to one character of
-- the fields always changes the result: each step below can be undone.
function Manifest.fingerprint(batch: string, cargo: string, route: string, temp: number): string
	local text = `{batch}|{cargo}|{route}|{temp}`
	local h = 5381
	for index = 1, #text do
		h = (h * 131 + string.byte(text, index)) % 16777216
	end
	h = bit32.bxor(h, bit32.rshift(h, 13))
	h = (h * 2053) % 16777216
	h = bit32.bxor(h, bit32.rshift(h, 9))
	h = (h * 40503) % 16777216
	h = bit32.bxor(h, bit32.rshift(h, 11))
	return string.format("%06X", h)
end

function Manifest.printOf(row: Row): string
	return Manifest.fingerprint(row.batch, row.cargo, row.route, row.temp)
end

local function lookalike(print: string, rng: any, taken: { [string]: boolean }): string?
	local spots: { number } = {}
	for index = 1, #print do
		if LOOKS_LIKE[string.sub(print, index, index)] then
			table.insert(spots, index)
		end
	end
	-- Try the easy-to-misread swaps first, then any one character.
	for _ = 1, #spots do
		local at = table.remove(spots, rng.int(1, #spots)) :: number
		local swapped = string.sub(print, 1, at - 1) .. LOOKS_LIKE[string.sub(print, at, at)] .. string.sub(print, at + 1)
		if not taken[swapped] then
			return swapped
		end
	end
	for _ = 1, 12 do
		local at = rng.int(1, #print)
		local was = string.find(HEX, string.sub(print, at, at), 1, true) :: number
		local now = (was + rng.int(0, 14)) % 16 + 1
		local swapped = string.sub(print, 1, at - 1) .. string.sub(HEX, now, now) .. string.sub(print, at + 1)
		if not taken[swapped] then
			return swapped
		end
	end
	return nil
end

local function shuffle<T>(list: { T }, rng: any)
	for index = #list, 2, -1 do
		local other = rng.int(1, index)
		list[index], list[other] = list[other], list[index]
	end
end

local function tamper(row: Row, rng: any)
	if rng.next() < 0.5 then
		-- Warmer than the load can take, so spoiled food gets through.
		row.temp += if row.temp < 10 then rng.int(2, 4) * 3 else rng.int(1, 3) * 5
	else
		-- Sent somewhere else.
		local from = string.sub(row.route, 1, 3)
		local to = string.sub(row.route, 5, 7)
		local other = to
		while other == to or other == from do
			other = PLACES[rng.int(1, #PLACES)]
		end
		row.route = `{from}>{other}`
	end
	row.tampered = true
	row.print = Manifest.printOf(row)
end

function Manifest.generate(seed: number, level: number): Puzzle
	local tier = math.clamp(math.floor(level), 1, 5)
	local rng = newRng(seed)
	local count, bad = Manifest.ROWS[tier], Manifest.BAD[tier]

	-- Tries until every fingerprint on the screen is different. Almost always
	-- the first try.
	for _ = 1, 50 do
		local rows: { Row } = {}
		local batches: { [string]: boolean } = {}
		for _ = 1, count do
			local batch = ""
			repeat
				batch = `B{rng.int(100, 999)}`
			until not batches[batch]
			batches[batch] = true
			local cargo = CARGO[rng.int(1, #CARGO)]
			local from = PLACES[rng.int(1, #PLACES)]
			local to = from
			while to == from do
				to = PLACES[rng.int(1, #PLACES)]
			end
			local row: Row = {
				batch = batch,
				cargo = cargo.name,
				route = `{from}>{to}`,
				temp = cargo.temps[rng.int(1, #cargo.temps)],
				print = "",
				tampered = false,
			}
			row.print = Manifest.printOf(row)
			table.insert(rows, row)
		end

		local order: { number } = {}
		for index = 1, count do
			order[index] = index
		end
		shuffle(order, rng)
		for pick = 1, bad do
			tamper(rows[order[pick]], rng)
		end

		local taken: { [string]: boolean } = {}
		local isClean = true
		for _, row in rows do
			if taken[row.print] then
				isClean = false
			end
			taken[row.print] = true
		end

		if isClean then
			local ledger: { Line } = {}
			local bads: { Row } = {}
			for _, row in rows do
				if row.tampered then
					table.insert(bads, row)
				else
					table.insert(ledger, { print = row.print, sealed = true })
				end
			end
			-- Signed lines for other loads that look almost like a changed row.
			for pick = 1, Manifest.LOOKALIKES[tier] do
				local near = lookalike(bads[(pick - 1) % #bads + 1].print, rng, taken)
				if near then
					taken[near] = true
					table.insert(ledger, { print = near, sealed = true })
				end
			end
			-- A line that matches a changed row exactly, but nobody signed it.
			for pick = 1, Manifest.FORGED[tier] do
				table.insert(ledger, { print = bads[(pick - 1) % #bads + 1].print, sealed = false })
			end
			-- In order at the gentle levels, which makes it a quick look.
			if tier <= 3 then
				table.sort(ledger, function(a, b)
					return a.print < b.print
				end)
			else
				shuffle(ledger, rng)
			end
			return { level = tier, rows = rows, ledger = ledger, tampered = bad }
		end
	end
	error("ManifestPuzzle could not make a puzzle")
end

-- True if nothing signed matches the row as it is now. Worked out from the
-- ledger, the same way the player has to.
function Manifest.isTampered(puzzle: Puzzle, index: number): boolean
	local row = puzzle.rows[index]
	if not row then
		return false
	end
	local print = Manifest.printOf(row)
	for _, line in puzzle.ledger do
		if line.sealed and line.print == print then
			return false
		end
	end
	return true
end

-- EON writes in a good row, so that its fingerprint is no longer a signed one. The
-- ledger stays as it is, so what to hold back can still be worked out. False when
-- there are too few good rows left, or this is not one.
function Manifest.rewrite(puzzle: Puzzle, index: number, seed: number): boolean
	local row = puzzle.rows[index]
	local good = 0
	for each in puzzle.rows do
		good += if Manifest.isTampered(puzzle, each) then 0 else 1
	end
	if not row or good <= Manifest.FEWEST_GOOD or Manifest.isTampered(puzzle, index) then
		return false
	end
	local taken: { [string]: boolean } = {}
	for _, line in puzzle.ledger do
		taken[line.print] = true
	end
	for _, other in puzzle.rows do
		taken[other.print] = true
	end
	local rng = newRng(seed)
	local route, temp, print = row.route, row.temp, row.print
	for _ = 1, 20 do
		tamper(row, rng)
		if not taken[row.print] then
			puzzle.tampered += 1
			return true
		end
		row.route, row.temp, row.print, row.tampered = route, temp, print, false
	end
	return false
end

-- How many changed rows are not yet held back.
function Manifest.left(puzzle: Puzzle, quarantined: { [number]: boolean }): number
	local left = 0
	for index in puzzle.rows do
		if Manifest.isTampered(puzzle, index) and not quarantined[index] then
			left += 1
		end
	end
	return left
end

-- Safe to release: every changed row held back and no good one with them.
function Manifest.canRelease(puzzle: Puzzle, quarantined: { [number]: boolean }): boolean
	for index in puzzle.rows do
		if (quarantined[index] == true) ~= Manifest.isTampered(puzzle, index) then
			return false
		end
	end
	return true
end

return Manifest
