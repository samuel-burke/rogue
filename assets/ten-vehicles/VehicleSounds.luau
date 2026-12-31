--!strict
-- What each of the ten sounds like, for EngineVoice.luau. All are recordings in Roblox's own library (Pro Sound Effects), they play by number.
-- NOBODY HAS LISTENED TO THEM YET. `at` (the revs of the recording), `from` and `to` are guesses until somebody has.
local JEEP, PICKUP, DIESEL, HAULER = 9112983180, 9112988132, 9112735637, 9112736299
local START = 9112971190 -- 130 s: starts, idles, off
local function take(id: number, at: number, from: number, to: number, volume: number)
	return { id = id, at = at, from = from, to = to, volume = volume }
end
return {
	-- electric
	Packer = { pull = take(9114239378, 5500, 3, 7, 0.28), whine = take(9117726024, 5000, 0, 60, 0.30), start = { id = 9114240506, from = 0, to = 2 }, shift = "Click", pops = false, pulse = 0 },
	Anvil = { pull = take(9114239439, 7000, 3, 7, 0.40), whine = take(9117726024, 8500, 0, 60, 0.34), start = { id = 9114240536, from = 0, to = 2 }, shift = "Clunk", pops = false, pulse = 0 },
	Unit07 = { pull = take(9114239276, 7000, 3, 7, 0.26), whine = take(9117726024, 5200, 0, 60, 0.42), start = { id = 9117882503, from = 0, to = 3 }, stop = { id = 9117872810, from = 0, to = 3 }, shift = "Click", pops = false, pulse = 0 },
	-- petrol
	Ridgeback = { idle = take(9125345489, 850, 2, 4.5, 0.42), pull = take(JEEP, 2300, 4, 8, 0.52), start = { id = 9112983172, from = 0, to = 2.1 }, stop = { id = JEEP, from = 9.4, to = 11.4 }, shift = "Clunk", pops = true, pulse = 0.8 },
	Outrider = { idle = take(9125349929, 700, 20, 40, 0.34), pull = take(PICKUP, 1900, 8, 16, 0.44), start = { id = 9125350177, from = 0, to = 3 }, shift = "Click", pops = false, pulse = 0.3 },
	Bandit = { idle = take(9125346606, 900, 2, 5, 0.50), pull = take(JEEP, 2000, 4, 8, 0.62), start = { id = 9125346573, from = 0, to = 5.1 }, stop = { id = JEEP, from = 9.4, to = 11.4 }, shift = "Clunk", pops = true, pulse = 1 },
	-- diesel
	Drover = { idle = take(9125349929, 760, 20, 40, 0.42), pull = take(PICKUP, 1500, 8, 16, 0.52), start = { id = 9125349929, from = 0, to = 3 }, shift = "Clunk", pops = false, pulse = 0.6 },
	Bulwark = { idle = take(START, 650, 40, 80, 0.50), pull = take(DIESEL, 1500, 20, 50, 0.60), start = { id = START, from = 0, to = 5 }, stop = { id = START, from = 124, to = 130 }, shift = "Air", pops = false, pulse = 0.7 },
	Longhaul = { idle = take(START, 600, 40, 80, 0.46), pull = take(HAULER, 1450, 10, 34, 0.58), start = { id = START, from = 0, to = 5 }, stop = { id = START, from = 124, to = 130 }, shift = "Air", pops = false, pulse = 0.7 },
	Goliath = { idle = take(START, 700, 40, 80, 0.60), pull = take(DIESEL, 1750, 20, 50, 0.72), start = { id = START, from = 0, to = 5 }, stop = { id = START, from = 124, to = 130 }, shift = "Air", pops = false, pulse = 0.9 },
} :: { [string]: any }
