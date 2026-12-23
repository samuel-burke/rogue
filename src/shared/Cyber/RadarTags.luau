--!strict
-- Where the callsigns go on the scope of GHOST FLIGHTS for two. Each one sits
-- beside its own mark, clear of the lock bracket, and moves to another side when
-- it would lie on top of a neighbour. Nothing from Roblox in it, so it can be
-- tested outside Studio. Drawn by client/MiniGames/RadarTwo.luau.
--
-- All in pixels on the panel. A mark's place is its middle, a box's is its top
-- left corner.

export type Box = { x: number, y: number, w: number, h: number }
export type Tag = {
	x: number,
	y: number,
	text: string,
	side: number, -- which of SIDES it has, or 0 for a new one
}

local RadarTags = {}

RadarTags.TEXT = 18 -- the size of the words
RadarTags.HEIGHT = 20
RadarTags.LOCK = 22 -- the bracket round a locked mark, without its line
RadarTags.LOCK_LINE = 3
-- From the middle of the mark to the words: past the bracket and its line.
RadarTags.GAP = RadarTags.LOCK / 2 + RadarTags.LOCK_LINE + 2
RadarTags.THREAD = 2 -- how thick the line from a plane to its name is
local THREAD_FROM = 7 -- it starts this far from the middle of the mark, at its corner
local AIR = 5 -- from the edge of the box of the words to the letters, above and below
local LETTER = 10.6 -- how wide a letter of the words can be
local MARK = 8 -- how far a neighbour's mark reaches

-- Where the words can go: beside the mark, then beside and a little up or down,
-- then over or under it. The first ones read best. `across` is 1 for right of
-- the mark, -1 for left, 0 for centred.
local SIDES = {
	{ across = 1, down = 0 },
	{ across = -1, down = 0 },
	{ across = 1, down = -12 },
	{ across = 1, down = 12 },
	{ across = -1, down = -12 },
	{ across = -1, down = 12 },
	{ across = 1, down = -20 },
	{ across = 1, down = 20 },
	{ across = -1, down = -20 },
	{ across = -1, down = 20 },
	{ across = 0, down = -(RadarTags.GAP + RadarTags.HEIGHT / 2) },
	{ across = 0, down = RadarTags.GAP + RadarTags.HEIGHT / 2 },
}
RadarTags.SIDES = SIDES

function RadarTags.width(text: string): number
	return math.ceil(#text * LETTER) + 2
end

-- The box of the words on one side of the mark.
function RadarTags.box(tag: Tag, side: number): Box
	local place = SIDES[side]
	local w = RadarTags.width(tag.text)
	local x = if place.across > 0 then tag.x + RadarTags.GAP elseif place.across < 0 then tag.x - RadarTags.GAP - w else tag.x - w / 2
	return { x = x, y = tag.y + place.down - RadarTags.HEIGHT / 2, w = w, h = RadarTags.HEIGHT }
end

-- The thin line that joins a mark to its words: where it starts and where it
-- ends. It goes the short way, to the nearest part of the letters.
function RadarTags.thread(tag: Tag, side: number): (number, number, number, number)
	local box = RadarTags.box(tag, side)
	local across = SIDES[side].across
	local toX = if across > 0 then box.x - 1 elseif across < 0 then box.x + box.w + 1 else tag.x
	local toY = math.clamp(tag.y, box.y + AIR, box.y + box.h - AIR)
	if across == 0 then
		-- Over or under: up to the letters, not into them.
		toY = if box.y > tag.y then box.y + AIR - 2 else box.y + box.h - AIR + 2
	end
	local dx, dy = toX - tag.x, toY - tag.y
	local part = THREAD_FROM / math.max(math.sqrt(dx * dx + dy * dy), THREAD_FROM)
	return tag.x + dx * part, tag.y + dy * part, toX, toY
end

-- How much two boxes share, in square pixels.
function RadarTags.shared(a: Box, b: Box): number
	local w = math.min(a.x + a.w, b.x + b.w) - math.max(a.x, b.x)
	local h = math.min(a.y + a.h, b.y + b.h) - math.max(a.y, b.y)
	return if w > 0 and h > 0 then w * h else 0
end

-- True if the line to the words would run into a neighbour's mark.
local function isCrossing(tag: Tag, side: number, other: Tag): boolean
	local x1, y1, x2, y2 = RadarTags.thread(tag, side)
	local dx, dy = x2 - x1, y2 - y1
	local along = math.clamp(((other.x - x1) * dx + (other.y - y1) * dy) / math.max(dx * dx + dy * dy, 1), 0, 1)
	return math.sqrt((x1 + dx * along - other.x) ^ 2 + (y1 + dy * along - other.y) ^ 2) < MARK
end

local function markBox(tag: Tag): Box
	return { x = tag.x - MARK, y = tag.y - MARK, w = MARK * 2, h = MARK * 2 }
end

-- Picks a side for every tag. `edge` is what the words must stay inside. A tag
-- keeps the side it had unless another is clearly better, so they do not jump
-- about.
function RadarTags.layout(tags: { Tag }, edge: Box): { number }
	local sides: { number } = {}
	for index, tag in tags do
		sides[index] = if tag.side > 0 then tag.side else 1
	end
	local function cost(index: number, side: number): number
		local tag = tags[index]
		local box = RadarTags.box(tag, side)
		local total = side * 3 + (if side == tag.side then -30 else 0)
		-- Off the scope is as bad as on top of another.
		total += (box.w * box.h - RadarTags.shared(box, edge)) * 3
		for other, each in tags do
			if other ~= index then
				total += RadarTags.shared(box, RadarTags.box(each, sides[other])) * 3
				total += RadarTags.shared(box, markBox(each)) * 4
				total += if isCrossing(tag, side, each) then 600 else 0
			end
		end
		return total
	end
	local function settle()
		-- A few rounds: moving one can make room for another.
		for _ = 1, 4 do
			local hasMoved = false
			for index in tags do
				local best, least = sides[index], cost(index, sides[index])
				for side = 1, #SIDES do
					local this = cost(index, side)
					if this < least then
						best, least = side, this
					end
				end
				hasMoved = hasMoved or best ~= sides[index]
				sides[index] = best
			end
			if not hasMoved then
				return
			end
		end
	end
	settle()
	-- Two still on top of each other: neither could get clear by itself, so move
	-- both at once.
	for a = 1, #tags do
		for b = a + 1, #tags do
			if RadarTags.shared(RadarTags.box(tags[a], sides[a]), RadarTags.box(tags[b], sides[b])) > 0 then
				local bestA, bestB, least = sides[a], sides[b], math.huge
				for sideA = 1, #SIDES do
					for sideB = 1, #SIDES do
						sides[a], sides[b] = sideA, sideB
						local this = cost(a, sideA) + cost(b, sideB)
						if this < least then
							bestA, bestB, least = sideA, sideB, this
						end
					end
				end
				sides[a], sides[b] = bestA, bestB
				settle()
			end
		end
	end
	return sides
end

return RadarTags
