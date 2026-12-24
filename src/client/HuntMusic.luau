--!strict
-- Which music a hunting day has, for each player on their own: whoever drives
-- out hears the way there, the strike and the way home, and whoever stays hears
-- how the base is doing. Only the rules, with nothing of Roblox in them
-- (tests_pure/hunt_sound.spec.luau). The tracks are in Soundtrack.luau, all of
-- them ones Samuel had kept already.

export type Sortie = { stage: string, hasLeft: boolean, isOver: boolean } -- isOver: the car is past the trench
export type Now = {
	isAway: boolean, -- this player is out of the yard
	sortie: Sortie?,
	phase: number,
	integrity: number,
	doomBelow: number,
	left: number, -- seconds of night left
	sinceHome: number, -- since a core came home
	isFound: boolean,
	outcome: string,
	sinceOver: number,
	ending: { isWin: boolean, base: number }?, -- the card at the end is up
}

local HuntMusic = {}
HuntMusic.HERO_SECONDS = 40 -- after a core is home
HuntMusic.CLOSING = 40 -- the night is nearly over, and EON still stands
HuntMusic.WIN_AT = 6 -- after the sound of winning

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
	local ending = now.ending
	if ending then
		if ending.isWin then
			return if now.sinceOver < HuntMusic.WIN_AT then "" else "Hero"
		end
		return if ending.base <= 0 then "Dread" else "Uneasy"
	elseif now.outcome ~= "" then
		return "" -- it is over, and that is heard on its own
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
	if now.ending or now.outcome ~= "" then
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
