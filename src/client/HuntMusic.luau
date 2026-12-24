--!strict
-- Which music a hunting day has, for each player on their own: whoever drives
-- out hears the way there, the strike and the way home, and whoever stays hears
-- how the base is doing. Loud stretches only feel loud next to quiet ones, so
-- most of it is quiet. Only the rules, with nothing of Roblox in them
-- (tests_pure/hunt_sound.spec.luau). The tracks are in Soundtrack.luau.

export type Sortie = { stage: string, hasLeft: boolean, isOver: boolean } -- isOver: the car is past the trench
export type Now = {
	isAway: boolean, -- this player is out of the yard
	sortie: Sortie?,
	phase: number,
	integrity: number,
	doomBelow: number,
	left: number, -- seconds of daylight left
	sinceHome: number, -- since a core came home
	isFound: boolean,
	isOver: boolean, -- the day is won or lost
}

local HuntMusic = {}
HuntMusic.HERO_SECONDS = 40 -- after a core is home
-- Seconds of music and then of nothing but the room, over and over. The strike
-- and the way home have none: they are short.
HuntMusic.BREAKS = {
	Rise1 = { on = 40, off = 75 },
	Rise4 = { on = 50, off = 45 },
	Doom = { on = 50, off = 25 },
	Drive = { on = 45, off = 30 },
} :: { [string]: { on: number, off: number } }
HuntMusic.LOUD = { Strike = true, Escape = true, Doom = true, Hero = true } :: { [string]: boolean }
HuntMusic.BREATH = 18 -- after one of those
HuntMusic.CLOSING = 40 -- the night is nearly over, and EON still stands

-- These do not wait for the list before to have had its time.
HuntMusic.AT_ONCE = { [""] = true, Drive = true, Strike = true, Escape = true, Hero = true } :: { [string]: boolean }

local function out(now: Now): string?
	local sortie = now.sortie
	if not now.isAway or not sortie or not sortie.hasLeft then
		return nil
	elseif sortie.stage ~= "Fetch" then
		return "Escape"
	end
	return if sortie.isOver then "Strike" else "Drive"
end

-- The name of the list. "" is no music.
function HuntMusic.list(now: Now): string
	if now.isOver then
		return "" -- that is heard on its own
	end
	local away = out(now)
	if away then
		return away
	elseif now.integrity < now.doomBelow then
		return "Doom"
	elseif now.sinceHome < HuntMusic.HERO_SECONDS then
		return "Hero"
	elseif now.left > 0 and now.left <= HuntMusic.CLOSING then
		return "Doom"
	end
	return if now.phase >= 3 then "Rise4" else "Rise1"
end

-- What is likely next, so that its first track is there when it is wanted.
function HuntMusic.next(now: Now): string?
	if now.isOver then
		return nil
	end
	local away = out(now)
	if away == "Drive" then
		return "Strike"
	elseif away == "Strike" then
		return "Escape"
	elseif away == "Escape" then
		return "Hero"
	end
	return if now.isFound then "Drive" else nil
end

return HuntMusic
