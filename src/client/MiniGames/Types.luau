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
}

export type Game = {
	-- One short line shown under the title. A few plain words.
	goal: string,
	-- `area` is an empty 520 x 270 Frame. Everything goes inside it.
	-- `level` is 1 (gentle) to 5 (frantic). `seed` makes the same puzzle for
	-- everyone. Gives back a function that stops everything it started.
	start: (area: Frame, level: number, seed: number, api: Api) -> () -> (),
}

return nil
