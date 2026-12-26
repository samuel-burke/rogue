--!strict
-- A round is a day. This keeps count of them, and plays the short film at night
-- and the one in the morning (shared/Days.luau says which, client/Scenes shows
-- them). It never changes the round: with this file unplugged the game is as it
-- was before there were days.
--
-- Shared on the round folder:
--   Day      which day it is, from 1. 0 between games
--   DayFilm  JSON of the film that is on, with `startsAt` and an `id`, or ""
--
-- In the round loop (init.server.luau):
--   DayFilms.newGame()              a new game, before the opening
--   DayFilms.finish(facts)          a round has been counted
--   DayFilms.night()                waits it out. The break goes after it
--   DayFilms.morning()              waits it out, and it is the next day
--   DayFilms.stop()                 the game is over
-- Both waits end early when everybody has skipped, and are nothing if there is
-- no film, so they can always be called.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Days = require(ReplicatedStorage.Shared.Days)

-- A round that has been counted. The rest of Days.Facts is kept here.
export type Result = { isWin: boolean, wins: number, losses: number, stage: number, dead: { string } }

local DayFilms = {}

local round: Instance? = nil
local day = 0
local stageBefore = 0
local shown: Days.Shown = {}
local waiting: { night: Days.Film?, morning: Days.Film? } = {}

-- Once, before the round folder is shared.
function DayFilms.setup(folder: Instance)
	round = folder
	folder:SetAttribute("Day", 0)
	folder:SetAttribute("DayFilm", "")
end

local function shareDay(new: number)
	day = new
	if round then
		round:SetAttribute("Day", new)
	end
end

function DayFilms.newGame()
	stageBefore = 0
	shown = {}
	waiting = {}
	shareDay(1)
end

function DayFilms.stop()
	waiting = {}
	shareDay(0)
end

-- Both films are picked now. The morning is about the day that ended, even if
-- somebody mends a system in the break.
function DayFilms.finish(result: Result)
	if day < 1 then
		return -- no newGame, no days
	end
	local facts: Days.Facts = {
		day = day,
		isWin = result.isWin,
		wins = result.wins,
		losses = result.losses,
		stage = result.stage,
		-- What EON takes in a break counts for the day after it.
		stageBefore = stageBefore,
		dead = table.clone(result.dead),
		roll = math.random(),
	}
	stageBefore = result.stage
	waiting = if Days.hasNext(facts) then { night = Days.night(facts, shown), morning = Days.morning(facts, shown) } else {}
end

-- Gives back how long it took.
local function play(film: Days.Film?): number
	local remote = round and round:FindFirstChild("SkipScene")
	if not film or not round or not remote or not remote:IsA("RemoteEvent") then
		return 0
	end
	local id = `{film.kind}{film.day}`
	local skipped: { [Player]: boolean } = {}
	local connection = remote.OnServerEvent:Connect(function(player: Player, which: unknown)
		if which == id then
			skipped[player] = true
		end
	end)
	local shared = table.clone(film) :: any
	shared.id, shared.startsAt = id, Workspace:GetServerTimeNow()
	round:SetAttribute("DayFilm", HttpService:JSONEncode(shared))
	local began = os.clock()
	local ends = began + (if Workspace:GetAttribute("FastTest") == true then 1 else Days.length(film))
	while os.clock() < ends do
		task.wait(0.2)
		local left = 0
		local here = Players:GetPlayers()
		for _, player in here do
			left += if skipped[player] then 0 else 1
		end
		if left == 0 and #here > 0 then
			break
		end
	end
	connection:Disconnect()
	round:SetAttribute("DayFilm", "")
	return os.clock() - began
end

function DayFilms.night(): number
	local film = waiting.night
	waiting.night = nil
	return play(film)
end

function DayFilms.morning(): number
	local film = waiting.morning
	waiting.morning = nil
	if film then
		shareDay(film.day)
	end
	return play(film)
end

return DayFilms
