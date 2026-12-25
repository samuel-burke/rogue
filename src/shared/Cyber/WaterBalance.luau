--!strict
-- The water behind WATER, for one (client/MiniGames/Valves.luau) and for two
-- (ValvesDuo.luau). Nothing from Roblox in it, so it can be tested outside Studio.
--
-- Three pipes out of one main, and never more or less water in all of them together.
-- What a wheel keeps out of its own pipe goes into the two others, half each. Every
-- pipe has a band its pressure must be in, all three at the same time.
--
-- So a wheel that is wound until its own needle is right is wrong again once the next
-- one is touched. The quick way: leave alone the pipe that is neither the fullest nor the
-- emptiest for its band, shut one of the others a little and open the last a little.

export type Water = {
	base: { number }, -- pressures with every wheel where it began
	target: { number }, -- the middle of each band
	turned: { number }, -- turns, to the right is shut. 0 for a pipe with no wheel
	half: number, -- half a band
}

local WaterBalance = {}

WaterBalance.PIPES = 3
WaterBalance.GAIN = 0.2 -- of a gauge, for one turn
WaterBalance.MOST_TURNS = 5 -- either way
WaterBalance.EMPTY = 0.03

-- Park-Miller. Same numbers on every device for the same seed.
function WaterBalance.rng(seed: number): () -> number
	local state = math.floor(seed) % 2147483647
	if state <= 0 then
		state += 2147483646
	end
	return function(): number
		state = (state * 48271) % 2147483647
		return (state - 1) / 2147483646
	end
end

function WaterBalance.pressure(water: Water, pipe: number): number
	local others = 0
	for index, turned in water.turned do
		others += if index == pipe then 0 else turned
	end
	return water.base[pipe] + WaterBalance.GAIN * (others / 2 - water.turned[pipe])
end

-- How far a pipe is from the middle of its band. More than 0 is too much water.
function WaterBalance.off(water: Water, pipe: number): number
	return WaterBalance.pressure(water, pipe) - water.target[pipe]
end

function WaterBalance.isIn(water: Water, pipe: number): boolean
	return math.abs(WaterBalance.off(water, pipe)) <= water.half
end

function WaterBalance.isBalanced(water: Water): boolean
	for pipe = 1, WaterBalance.PIPES do
		if not WaterBalance.isIn(water, pipe) then
			return false
		end
	end
	return true
end

-- Turns to put it right with the wheel of `still` left alone.
function WaterBalance.answer(water: Water, still: number): { number }
	local turns = {}
	for pipe = 1, WaterBalance.PIPES do
		turns[pipe] = (WaterBalance.off(water, pipe) - WaterBalance.off(water, still)) / (1.5 * WaterBalance.GAIN)
	end
	return turns
end

function WaterBalance.wind(water: Water, pipe: number, turns: number)
	local most = WaterBalance.MOST_TURNS
	-- Nothing comes out of an empty pipe: the wheel is at its stop.
	local left = math.max(0, WaterBalance.pressure(water, pipe) - WaterBalance.EMPTY) / WaterBalance.GAIN
	water.turned[pipe] = math.clamp(water.turned[pipe] + math.min(turns, left), -most, most)
end

-- Puts the water out of balance so that it takes two wheels, one of them never enough.
-- `still` is the pipe that is left alone (any, if there is none), and `least` and `most`
-- how far the other two have to go, in turns.
function WaterBalance.upset(water: Water, random: () -> number, least: number, most: number, still: number?)
	local best: { number }? = nil
	for _ = 1, 60 do
		local rest = still or 1 + math.floor(random() * WaterBalance.PIPES)
		local turns = { 0, 0, 0 }
		-- With a pipe of no wheel both can go the same way. With three wheels that would
		-- leave a shorter way, so there it is one each way.
		local sign = if random() < 0.5 then 1 else -1
		for pipe = 1, WaterBalance.PIPES do
			if pipe ~= rest then
				turns[pipe] = sign * (least + (most - least) * random())
				sign = if still and random() < 0.5 then sign else -sign
			end
		end
		local base, fits = {}, true
		for pipe = 1, WaterBalance.PIPES do
			local others = turns[1] + turns[2] + turns[3] - turns[pipe]
			local pressure = water.target[pipe] + WaterBalance.GAIN * (turns[pipe] - others / 2)
			fits = fits and pressure > 0.08 and pressure < 0.9
			-- Whatever the wheels stand at now, this is where the needle goes.
			local at = 0
			for index, turned in water.turned do
				at += if index == pipe then -turned else turned / 2
			end
			base[pipe] = pressure - WaterBalance.GAIN * at
		end
		best = base
		if fits then
			break
		end
	end
	water.base = best :: { number }
end

function WaterBalance.new(random: () -> number, half: number): Water
	-- The bands are never at the same height, and add up to what is in the main.
	local first = 0.36 + 0.1 * random()
	local second = 0.52 + 0.12 * random()
	local target = { first, second, 1.5 - first - second }
	for index = 3, 2, -1 do
		local other = 1 + math.floor(random() * index)
		target[index], target[other] = target[other], target[index]
	end
	return { base = table.clone(target), target = target, turned = { 0, 0, 0 }, half = half }
end

return WaterBalance
