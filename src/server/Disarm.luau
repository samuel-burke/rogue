--!strict
-- The device EON leaves in a console. Whoever stands at it sees the wires. Only
-- the page at another console says which one to cut, and the page never matches
-- the last one. So one player describes and another reads.

local COLORS = { "RED", "BLUE", "GREEN", "GOLD", "WHITE" }
local MARKS = { "STAR", "MOON", "KEY", "BELL", "WAVE", "CROWN" }
local PLACES = { "first", "second", "third", "fourth", "fifth" }

export type Device = { wires: { string }, mark: string, number: number, lamp: string }
export type Puzzle = { device: Device, page: { string }, answer: number }
-- Each part is a number: how many eyes, and which hat, mouth and head.
export type Face = { eyes: number, top: number, mouth: number, head: number }
export type Faces = {
	page: { { face: Face, pad: number } }, -- every face, and the pad it wants
	order: { number }, -- the faces the bomb shows, one after another
	at: number,
	done: number,
	need: number,
	wrong: number,
	pressedAt: number,
}

type Rule = { text: string, test: (Device) -> boolean }

local Disarm = {}

local function count(device: Device, color: string): number
	local n = 0
	for _, wire in device.wires do
		n += if wire == color then 1 else 0
	end
	return n
end

local function pick<T>(random: Random, from: { T }): T
	return from[random:NextInteger(1, #from)]
end

local function makeDevice(random: Random, wires: number): Device
	local all = {}
	for index = 1, wires do
		all[index] = pick(random, COLORS)
	end
	return {
		wires = all,
		mark = pick(random, MARKS),
		number = random:NextInteger(10, 99),
		lamp = if random:NextNumber() < 0.5 then "ON" else "OFF",
	}
end

local function makeRule(random: Random, kind: number): Rule
	if kind == 1 then
		local color = pick(random, COLORS)
		return {
			text = `there is no {color} wire`,
			test = function(d)
				return count(d, color) == 0
			end,
		}
	elseif kind == 2 then
		local mark, other = pick(random, MARKS), pick(random, MARKS)
		return {
			text = if mark == other then `the mark is a {mark}` else `the mark is a {mark} or a {other}`,
			test = function(d)
				return d.mark == mark or d.mark == other
			end,
		}
	elseif kind == 3 then
		local isEven = random:NextNumber() < 0.5
		return {
			text = `the number is {if isEven then "even" else "odd"}`,
			test = function(d)
				return (d.number % 2 == 0) == isEven
			end,
		}
	elseif kind == 4 then
		local color = pick(random, COLORS)
		return {
			text = `there are two or more {color} wires`,
			test = function(d)
				return count(d, color) >= 2
			end,
		}
	elseif kind == 5 then
		local color = pick(random, COLORS)
		return {
			text = `the last wire is {color}`,
			test = function(d)
				return d.wires[#d.wires] == color
			end,
		}
	end
	local isOn = random:NextNumber() < 0.5
	return {
		text = `the lamp is {if isOn then "on" else "off"}`,
		test = function(d)
			return (d.lamp == "ON") == isOn
		end,
	}
end

-- Four rules, read from the top. The first true one names the wire.
function Disarm.new(random: Random, level: number): Puzzle
	local wires = if level >= 3 then 5 else 4
	-- Which line the answer is on, so it is not always the last one.
	local wanted = random:NextInteger(1, 4)
	local puzzle: Puzzle? = nil
	for attempt = 1, 200 do
		local device = makeDevice(random, wires)
		local kinds = { 1, 2, 3, 4, 5, 6 }
		random:Shuffle(kinds)
		local page: { string } = {}
		local answer, answerLine = 0, 0
		for line = 1, 3 do
			local rule = makeRule(random, kinds[line])
			local cut = random:NextInteger(1, wires)
			table.insert(page, `{if line == 1 then "If" else "If not, and"} {rule.text}, cut the {PLACES[cut]} wire.`)
			if answer == 0 and rule.test(device) then
				answer, answerLine = cut, line
			end
		end
		local last = random:NextInteger(1, wires)
		table.insert(page, `If none of these, cut the {PLACES[last]} wire.`)
		if answer == 0 then
			answer, answerLine = last, 4
		end
		puzzle = { device = device, page = page, answer = answer }
		if answerLine == wanted or attempt == 200 then
			break
		end
	end
	return puzzle :: Puzzle
end

-- The bomb with a face. The page at the other console is a gallery of faces,
-- each with a pad to press. They differ by a part or two, so a quick word is
-- not enough: one player has to describe, and the other has to look.
function Disarm.newFaces(random: Random, level: number): Faces
	local count = if level >= 3 then 8 else 6
	local function change(face: Face)
		local which = random:NextInteger(1, 4)
		if which == 1 then
			face.eyes = random:NextInteger(1, 4)
		elseif which == 2 then
			face.top = random:NextInteger(1, 4)
		elseif which == 3 then
			face.mouth = random:NextInteger(1, 4)
		else
			face.head = random:NextInteger(1, 3)
		end
	end
	local pads: { number } = {}
	local order: { number } = {}
	for index = 1, count do
		pads[index] = (index - 1) % 4 + 1
		order[index] = index
	end
	random:Shuffle(pads)
	random:Shuffle(order)
	local page: { { face: Face, pad: number } } = {}
	local taken: { [string]: boolean } = {}
	local from: Face = {
		eyes = random:NextInteger(1, 4),
		top = random:NextInteger(1, 4),
		mouth = random:NextInteger(1, 4),
		head = random:NextInteger(1, 3),
	}
	while #page < count do
		local face = table.clone(from)
		change(face)
		change(face)
		local key = `{face.eyes}{face.top}{face.mouth}{face.head}`
		if not taken[key] then
			taken[key] = true
			table.insert(page, { face = face, pad = pads[#page + 1] })
			from = page[random:NextInteger(1, #page)].face
		end
	end
	return { page = page, order = order, at = 1, done = 0, need = 3, wrong = 0, pressedAt = 0 }
end

return Disarm
