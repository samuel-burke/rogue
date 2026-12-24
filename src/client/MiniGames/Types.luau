--!strict
-- What every mini game is given, and what it gives back. CrisisHud opens the
-- panel, draws the title and the clock, and closes it.

export type Api = {
	-- Call once, when the player has done it.
	win: () -> (),
	-- Call on each mistake. It costs time and shakes the panel. The game goes on.
	slip: () -> (),
	-- A short sound: "Tap", "Good", "Bad", "Tick", or one of the systems' own
	-- ("Breaker", "Valve", "Hiss", "Unplug", "Klaxon", "Bolt").
	sound: (name: string) -> (),
	isTouch: boolean,
	isGamepad: boolean,
	-- True on a hunting day (docs/HUNT_DAY.md): the short version, made for
	-- thumbs. When it is not there, the game is what it always was.
	isShort: boolean?,
}

-- One go at a game that has several, one after the other (see inRounds).
export type Play = (area: Frame, level: number, seed: number, api: Api, round: number, rounds: number) -> () -> ()

export type Game = {
	-- One short line shown under the title. A few plain words.
	goal: string,
	-- `area` is an empty 520 x 270 Frame. Everything goes inside it.
	-- `level` is 1 (gentle) to 5 (frantic). `seed` makes the same puzzle for
	-- everyone. Gives back a function that stops everything it started.
	start: (area: Frame, level: number, seed: number, api: Api) -> () -> (),
}

-- The two-person games. Each has a panel at both consoles, and the server plays
-- it: the panels only ask, and draw what comes back.
export type DuoApi = {
	send: (action: string, extra: any?) -> (),
	shake: () -> (),
	sound: (name: string) -> (),
	isGamepad: boolean,
}
-- `draw` gets the server's picture each time it changes (Crisis.luau, shareDuo).
export type DuoView = { draw: (state: any) -> (), stop: () -> () }
export type Duo = {
	-- `side` is 1 at the console that was struck, 2 at the other one.
	start: (area: Frame, side: number, api: DuoApi) -> DuoView,
}

local Types = {}

local BREATH = 0.25 -- between two rounds, to see that one is done

-- Plays one puzzle after another in the same place, and wins after the last.
function Types.inRounds(play: Play, rounds: number, area: Frame, level: number, seed: number, api: Api): () -> ()
	local isStopped = false
	local stopRound: (() -> ())? = nil
	local function go(round: number)
		local own = table.clone(api)
		if round < rounds then
			own.win = function()
				task.delay(BREATH, function()
					if isStopped then
						return
					end
					if stopRound then
						stopRound()
					end
					go(round + 1)
				end)
			end
		end
		stopRound = play(area, level, seed + (round - 1) * 977, own, round, rounds)
	end
	go(1)
	return function()
		isStopped = true
		if stopRound then
			stopRound()
		end
	end
end

return Types
