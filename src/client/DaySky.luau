--!strict
-- The sky goes through a day while the crew fights through it: first light when
-- a day begins, dusk as EON gets close, dark by the end. How late it is comes
-- from Days.hour. Between days, in the finale and in every story scene it is the
-- night this game has always had.
--
-- This sets the sun, the haze and how bright the sun is. How far the picture
-- opens up under the open sky is Lights.luau's, which asks here (look).
--
-- Off switch: DaySky.ENABLED = false, and it is always night again.

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Days = require(ReplicatedStorage.Shared.Days)

local DaySky = { ENABLED = true }

export type Look = { bright: number, exposure: number, sky: Color3, haze: Color3, decay: Color3 }

local NIGHT_HOUR = 2.2 -- as in default.project.json
-- Starting guesses: nobody has seen these in the game. The night's haze is
-- whatever the place has, and its other three are what Lights.luau had.
local NIGHT: Look = {
	bright = 4,
	exposure = 0.55,
	sky = Color3.fromRGB(150, 172, 214),
	haze = Color3.fromRGB(96, 124, 170),
	decay = Color3.fromRGB(40, 56, 84),
}
local KEYS: { { at: number, look: Look } } = {
	{ at = 4.8, look = NIGHT },
	{ at = 6.4, look = { bright = 2.2, exposure = 0.35, sky = Color3.fromRGB(150, 156, 176), haze = Color3.fromRGB(214, 186, 166), decay = Color3.fromRGB(140, 122, 128) } },
	{ at = 9, look = { bright = 2.8, exposure = 0.08, sky = Color3.fromRGB(172, 178, 188), haze = Color3.fromRGB(200, 208, 216), decay = Color3.fromRGB(166, 178, 190) } },
	{ at = 14.5, look = { bright = 2.8, exposure = 0.05, sky = Color3.fromRGB(174, 176, 180), haze = Color3.fromRGB(202, 204, 206), decay = Color3.fromRGB(172, 176, 182) } },
	{ at = 16.8, look = { bright = 2.6, exposure = 0.14, sky = Color3.fromRGB(180, 166, 148), haze = Color3.fromRGB(226, 198, 160), decay = Color3.fromRGB(178, 144, 114) } },
	{ at = 18.2, look = { bright = 2, exposure = 0.32, sky = Color3.fromRGB(160, 126, 122), haze = Color3.fromRGB(222, 134, 98), decay = Color3.fromRGB(118, 68, 70) } },
	{ at = 19.2, look = { bright = 2.6, exposure = 0.5, sky = Color3.fromRGB(130, 134, 172), haze = Color3.fromRGB(112, 104, 136), decay = Color3.fromRGB(60, 58, 88) } },
	{ at = 20.4, look = NIGHT },
}

local FIGHTS = { Assault = true, Plant = true, Alert = true, Hunt = true, Losing = true, Silence = true }
local MORNING_HOUR = 7 -- after a hunting day that was won (server/Hunt.luau)
-- One long night, from the last fight to the ending.
local LAST = { Finale = true, Launch = true, Satellite = true, Trap = true }
local BEAT = 0.2
local RATE = 1.5 -- hours a second, when the sky has some catching up to do
local DAWN_SECONDS = 6 -- from whatever hour it was won to the morning
local TOLD_AFTER = 0.15 -- Lights hears of it this often, in hours

function DaySky.at(hour: number): Look
	local before = KEYS[1]
	if hour <= before.at then
		return before.look
	end
	for index = 2, #KEYS do
		local key = KEYS[index]
		if hour < key.at then
			local x = (hour - before.at) / (key.at - before.at)
			local a, b = before.look, key.look
			return {
				bright = a.bright + (b.bright - a.bright) * x,
				exposure = a.exposure + (b.exposure - a.exposure) * x,
				sky = a.sky:Lerp(b.sky, x),
				haze = a.haze:Lerp(b.haze, x),
				decay = a.decay:Lerp(b.decay, x),
			}
		end
		before = key
	end
	return before.look
end

local now = NIGHT_HOUR
local listeners: { () -> () } = {}

-- What the open sky is like at this moment.
function DaySky.look(): Look
	return DaySky.at(now)
end

-- Called whenever it has changed enough to see.
function DaySky.follow(listener: () -> ())
	table.insert(listeners, listener)
end

-- Goes on from `from` to `to`, forward only: time does not run back because a
-- clock was changed. `isHidden` is when nobody can see it jump.
function DaySky.step(from: number, to: number, seconds: number, isHidden: boolean): number
	local ahead = (to - from) % 24
	if ahead > 16 and not isHidden then
		return from -- a little early is where we are already
	elseif isHidden or ahead <= RATE * seconds then
		return to
	end
	return (from + RATE * seconds) % 24
end

local started = false
function DaySky.start(round: Instance)
	if started or not DaySky.ENABLED then
		return
	end
	started = true
	local haze = Lighting:FindFirstChildOfClass("Atmosphere")
	if haze then
		NIGHT.haze, NIGHT.decay = haze.Color, haze.Decay
	end
	NIGHT.bright = Lighting.Brightness

	local over = 0 -- the last day that has had its result
	local wasLast = false
	local fightDay, total = 0, 0
	local sawQuiet = false

	local function filled(name: string): boolean
		local value = round:GetAttribute(name)
		return type(value) == "string" and value ~= ""
	end
	local function goal(): number
		local day = (round:GetAttribute("Day") or 0) :: number
		local state = (round:GetAttribute("State") or "") :: string
		if state ~= "Result" then
			wasLast = LAST[state] == true
		end
		if round:GetAttribute("Dawn") == true then
			return MORNING_HOUR
		elseif day < 1 or wasLast or filled("Scene") then
			sawQuiet = sawQuiet or day < 1
			return NIGHT_HOUR
		elseif state == "Result" then
			over = day
			return Days.hour(day, 1)
		elseif FIGHTS[state] then
			local left = ((round:GetAttribute("EndsAt") or 0) :: number) - Workspace:GetServerTimeNow()
			if fightDay ~= day then
				fightDay = day
				-- Whoever joins in the middle only knows how long it usually is.
				local usual = if state == "Assault" then Config.AssaultSeconds elseif state == "Plant" then Config.PlantSeconds else Config.AttackSeconds
				total = math.max(if sawQuiet then left else usual, 1)
			end
			return Days.hour(day, if round:GetAttribute("LastWave") == true then 1 else 1 - left / total)
		end
		sawQuiet = true
		return if over == day then NIGHT_HOUR else Days.hour(day, 0)
	end

	local told = now
	local function apply()
		local look = DaySky.at(now)
		Lighting.ClockTime = now
		Lighting.Brightness = look.bright
		if haze then
			haze.Color, haze.Decay = look.haze, look.decay
		end
		if math.abs(now - told) >= TOLD_AFTER then
			told = now
			for _, listener in listeners do
				task.spawn(listener)
			end
		end
	end
	local dawnRate: number? = nil -- hours a second
	task.spawn(function()
		while true do
			local to = goal()
			local new
			if round:GetAttribute("Dawn") == true then
				-- All the way round, however early it was won.
				dawnRate = dawnRate or ((to - now) % 24) / DAWN_SECONDS
				local ahead = (to - now) % 24
				new = if ahead <= dawnRate * BEAT then to else (now + dawnRate * BEAT) % 24
			else
				dawnRate = nil
				new = DaySky.step(now, to, BEAT, filled("DayFilm") or filled("Scene"))
			end
			if new ~= now then
				now = new
				apply()
			end
			task.wait(BEAT)
		end
	end)
end

return DaySky
