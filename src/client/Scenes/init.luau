--!strict
-- The pictures of the long scenes. One player for all of them: it takes the
-- times from shared/ScenePlan.luau, the same ones the sound goes by, runs each
-- shot through Cinema's camera, and leaves the words and the skipping to
-- StoryScreens, which lies on top.
--
-- TO ADD A SCENE
--   1. Put its shots in a file here, by name:
--        return { ShutDown = { shots = { [1] = picture, [2] = picture } } }
--      The names and the shot numbers are the ones in shared/SceneCues.luau.
--      The types, with what each part is for, are in Types.luau.
--   2. Add the name to FILES below.
-- That is all for the opening and the endings: they start by themselves when
-- the server shares a `Scene`, and their sound does too (SceneSounds.luau).
--
-- A film with no story behind it, like the rocket, is started by hand:
--      Scenes.show("Launch", liftoffAt - 16)     the server time of its shot 1
-- That one also shows the words in SceneCues and plays the sound. Called late,
-- it starts at the shot that is on. Scenes.stop() ends it early.
--
-- A NIGHT OR A MORNING between two days comes from the round's `DayFilm`, which
-- is shared/Days.luau's film as JSON, with a `startsAt` (server/DayFilms.luau). The pictures are in
-- DaysIn.luau and DaysOut.luau, by name. "" ends the one that is on.
--
-- A PICTURE
--      { camera = { from = CFrame, to = CFrame, view = 50 },
--        start = function(stage, seconds)
--            local lamp = stage.own(Instance.new("PointLight"))
--            return function(t) lamp.Brightness = t end
--        end }
--   Everything given to stage.own or stage.force is undone when the shot ends,
--   and so is stage.folder. In `prepare` the same calls last the whole film.
--   Put sets on stage.folder or far from the map. Sets.luau has the wall, the
--   first friendly screen and the dark hall. City.luau has the city.
--
-- A film ends when it is over or skipped, when the round's State changes, or
-- when this player dies. If its file is missing or breaks, the words play on
-- black as they always did. Nobody may see a picture they cannot leave.

local GuiService = game:GetService("GuiService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local DayFilms = require(ReplicatedStorage.Shared.Days)
local SceneCues = require(ReplicatedStorage.Shared.SceneCues)
local ScenePlan = require(ReplicatedStorage.Shared.ScenePlan)
local Cinema = require(script.Parent.Cinema)
local SceneSounds = require(script.Parent.SceneSounds)
local StoryScreens = require(script.Parent.StoryScreens)
local Types = require(script.Types)

-- Which file has which scene. A name whose file is not there yet is fine.
local FILES: { [string]: string } = {
	Opening = "Opening",
	ShutDown = "Endings",
	Overrun = "Endings",
	LetYouWin = "Endings",
	Trapped = "Endings",
	Blackout = "Endings",
	LastWar = "LastWar",
	Launch = "Launch",
}

local player = Players.LocalPlayer
local Scenes = {}

local started = false
local shown = 0 -- counts the films with no story behind them, downward

local function find(name: string): Types.Film?
	local file = script:FindFirstChild(FILES[name] or "None")
	if not file then
		return nil
	end
	local ok, films = pcall(function(): any
		return (require :: any)(file)
	end)
	if not ok then
		warn(`Scenes: {file.Name} did not load: {films}`)
		return nil
	end
	return (films :: any)[name]
end

-- The film of a night or a morning. Its shots are the server's own list.
local function findDay(day: DayFilms.Film): Types.Film?
	local ok, made = pcall(function(): any
		return (require :: any)(script:FindFirstChild("Days")).film(day)
	end)
	if not ok then
		warn(`Scenes: Days did not load: {made}`)
		return nil
	end
	return made
end

-- STAGES ---------------------------------------------------------------------------

local function newStage(name: string, lines: { SceneCues.Line }, room: Instance, round: Instance): (Types.Stage, () -> ())
	local bag: { () -> () } = {}
	local folder = Instance.new("Folder")
	folder.Name = "Scene" .. name
	folder.Parent = Workspace

	local function own(item: any): any
		table.insert(bag, function()
			if type(item) == "function" then
				item()
			elseif typeof(item) == "RBXScriptConnection" then
				item:Disconnect()
			else
				item:Destroy()
			end
		end)
		return item
	end
	own(folder)

	local function force(item: Instance, property: string, value: any): () -> ()
		local thing = item :: any
		local was = thing[property]
		thing[property] = value
		local link = item:GetPropertyChangedSignal(property):Connect(function()
			if thing[property] ~= value then
				was = thing[property]
				thing[property] = value
			end
		end)
		return own(function()
			if link.Connected then
				link:Disconnect()
				thing[property] = was
			end
		end)
	end

	local stage: Types.Stage = {
		name = name,
		lines = lines,
		room = room,
		round = round,
		isStill = GuiService.ReducedMotionEnabled,
		folder = folder,
		own = own :: any,
		force = force,
	}
	return stage, function()
		for index = #bag, 1, -1 do
			local ok, message = pcall(bag[index])
			if not ok then
				warn(`Scenes: {name} did not clean up: {message}`)
			end
		end
		table.clear(bag)
	end
end

-- THE PLAYER -----------------------------------------------------------------------

local function play(scene: StoryScreens.Scene, room: Instance, round: Instance)
	local day = scene.day
	local name = if day then day.kind else scene.film or SceneCues.nameOf(scene.kind, scene.lines)
	local film = if day then findDay(day) elseif name then find(name) else nil
	if not name or not film then
		return
	end
	local steps = if day then ScenePlan.day(day) else ScenePlan.of(name, if scene.film then {} else scene.lines)
	-- The story's own sound follows the server. These have to be told.
	local isOwn = day ~= nil or scene.film ~= nil
	local state = round:GetAttribute("State")
	local isDead = false
	local function isLive(): boolean
		return StoryScreens.isOn(scene.number) and not isDead and round:GetAttribute("State") == state
	end
	local function now(): number
		return Workspace:GetServerTimeNow() - scene.startsAt
	end

	local stage, clearFilm = newStage(name, scene.lines, room, round)
	local isReady, problem = pcall(function()
		if film.prepare then
			film.prepare(stage)
		end
	end)
	if not isReady then
		warn(`Scenes: {name} is words only: {problem}`)
	end
	local release = if isReady and isLive() then Cinema.hold() else nil
	if not release then
		clearFilm()
		return
	end
	local body = player.Character
	local humanoid = body and body:FindFirstChildOfClass("Humanoid")
	local links = { player.CharacterRemoving:Connect(function()
		isDead = true
	end) }
	if humanoid then
		table.insert(links, humanoid.Died:Connect(function()
			isDead = true
		end))
	end
	stage.own(function()
		for _, link in links do
			link:Disconnect()
		end
	end)

	for _, step in steps do
		-- Somebody who joins late starts at the shot that is on.
		if not isLive() then
			break
		elseif now() > step.at + step.seconds - 0.1 then
			continue
		end
		while isLive() and now() < step.at do
			RunService.RenderStepped:Wait()
		end
		if day then
			SceneSounds.day(day.shots, step.shot)
		elseif scene.film then
			SceneSounds.shot(name, step.shot)
		end
		local picture = film.shots[step.shot]
		local set, clearShot = newStage(name, scene.lines, room, round)
		local update: ((number) -> ())? = nil
		local shot: Cinema.Shot? = nil
		if picture then
			local ok, message = pcall(function()
				update = if picture.start then picture.start(set, step.seconds) else nil
				local camera = picture.camera
				local frame = if type(camera) == "function" then camera(set, step.seconds) else camera
				local made = table.clone(frame) :: any
				made.seconds = step.seconds
				shot = made
			end)
			if not ok then
				warn(`Scenes: {name} shot {step.shot} is words only: {message}`)
				shot = nil
			end
		end
		if shot then
			local began = os.clock() - (now() - step.at)
			local isFirst = true
			Cinema.shoot(shot, began, isLive, function(t: number)
				if update then
					local ok, message = pcall(update, t)
					if not ok then
						warn(`Scenes: {name} shot {step.shot} stopped moving: {message}`)
						update = nil
					end
				end
				if isFirst then
					isFirst = false
					StoryScreens.setPicture(true)
				end
			end)
		else
			StoryScreens.setPicture(false)
			while isLive() and now() < step.at + step.seconds do
				RunService.RenderStepped:Wait()
			end
		end
		-- The last picture stays up until the black is over it.
		if shot and (step == steps[#steps] or not isLive()) then
			stage.own(clearShot)
		else
			clearShot()
		end
	end

	-- Under the black, everything goes back to the player.
	if isDead then
		StoryScreens.setPicture(false) -- the rest of the words, on black
	else
		StoryScreens.close(scene.number)
	end
	task.wait(StoryScreens.DIP)
	release()
	clearFilm()
	StoryScreens.setPicture(false)
	if isOwn then
		SceneSounds.stop()
		return
	end
	-- The sound of the shots after the last words does not look for a skip.
	local last = steps[#steps]
	local over = last.at + last.seconds
	local wordsEnd = 0
	for _, line in scene.lines do
		wordsEnd += line.seconds
	end
	while now() > wordsEnd - 0.6 and now() < over - 0.3 do
		SceneSounds.stop(0.4)
		task.wait(0.1)
	end
end

-- A film with no story behind it. False if there are no pictures for it.
function Scenes.show(name: string, startsAt: number): boolean
	if not started or not find(name) then
		return false
	end
	shown -= 1
	local lines = {}
	for _, shot in SceneCues.SCENES[name].shots do
		table.insert(lines, { text = shot.eon or shot.words or "", seconds = shot.seconds, voice = if shot.eon then "Eon" else nil })
	end
	StoryScreens.play({ number = shown, kind = name, lines = lines, startsAt = startsAt, film = name })
	return true
end

function Scenes.stop()
	StoryScreens.close(shown)
end

-- A night or a morning. Called late, it starts at the shot that is on.
function Scenes.day(film: DayFilms.Film, startsAt: number, id: string?)
	shown -= 1
	local lines = {}
	for _, shot in film.shots do
		table.insert(lines, { text = shot.eon or shot.words or "", seconds = shot.seconds, voice = if shot.eon then "Eon" else nil, title = shot.title })
	end
	StoryScreens.play({ number = shown, kind = "Day", lines = lines, startsAt = startsAt, day = film, id = id })
end

local function followDays(round: Instance)
	local now = 0 -- the number of the one the server asked for last
	local function apply()
		local shared = round:GetAttribute("DayFilm")
		if type(shared) ~= "string" or shared == "" then
			if now < 0 then
				StoryScreens.close(now)
			end
			return
		end
		local ok, film = pcall(function()
			return HttpService:JSONDecode(shared)
		end)
		if not ok or type(film) ~= "table" or type(film.shots) ~= "table" or type(film.startsAt) ~= "number" then
			return
		end
		-- Somebody who joins as it ends has missed it.
		if film.startsAt + DayFilms.length(film) - Workspace:GetServerTimeNow() > 1 then
			Scenes.day(film, film.startsAt, film.id)
			now = shown
		end
	end
	round:GetAttributeChangedSignal("DayFilm"):Connect(apply)
	-- Somebody who joins during one.
	task.spawn(function()
		while not StoryScreens.isReady() do
			task.wait(0.2)
		end
		if now == 0 then
			apply()
		end
	end)
end

function Scenes.start(room: Instance, round: Instance)
	if started then
		return
	end
	started = true
	StoryScreens.onScene(function(scene)
		play(scene, room, round)
	end)
	followDays(round)
end

return Scenes
