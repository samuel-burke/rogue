--!strict
-- The film of a night or a morning between two days. Which pictures it has, and
-- the words over them, is up to the server (shared/Days.luau). What each picture
-- looks like is in DaysIn.luau and DaysOut.luau, by its name.
--
-- TO CHANGE OR ADD A PICTURE: it is a function that builds what the picture needs
-- and gives back a Types.Picture. It runs behind the black. What it puts in
-- `set.folder` is only seen, and only lit, while the picture is on. The crew
-- and the sky are the film's (DayKit.luau): nobody is in a picture that does not
-- put them there. Then list its sound in SceneCues.PICTURES.
--
-- A picture that breaks is its words on black.

local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DayFilms = require(ReplicatedStorage.Shared.Days)
local Build = require(script.Parent.Build)
local City = require(script.Parent.City)
local DayKit = require(script.Parent.DayKit)
local DaysIn = require(script.Parent.DaysIn)
local DaysOut = require(script.Parent.DaysOut)
local Figures = require(script.Parent.Figures)
local Types = require(script.Parent.Types)

local Days = {}

function Days.find(picture: string): DayKit.Builder?
	return DaysIn[picture] or DaysOut[picture]
end

local function named(list: any): { [string]: boolean }
	local set = {}
	for _, name in if type(list) == "table" then list else {} do
		set[name] = true
	end
	return set
end

-- Everything in it out of sight, or back.
local function setSeen(folder: Folder, isSeen: boolean)
	for _, item in folder:GetDescendants() do
		if item:IsA("BasePart") then
			item.LocalTransparencyModifier = if isSeen then 0 else 1
		elseif item:IsA("Light") then
			item.Enabled = isSeen
		elseif item:IsA("ParticleEmitter") and not isSeen then
			item.Enabled = false
			item:Clear() -- or it hangs over the yard for another few seconds
		end
	end
end

function Days.film(film: DayFilms.Film): Types.Film
	local shots: { [number]: Types.Picture } = {}
	return {
		shots = shots,
		prepare = function(stage)
			local crew: { Figures.Figure }? = nil
			local ok, weak = pcall(function()
				return HttpService:JSONDecode((stage.round:GetAttribute("Scarred") or "[]") :: string)
			end)
			local kit: DayKit.Kit = {
				sky = Build.newSky(stage, DayKit.SKIES),
				dead = named(film.dead),
				weak = if ok then named(weak) else {},
				crew = function()
					local made = crew or Figures.crew(stage)
					crew = made
					return made
				end,
			}
			-- Made now, so that no cut has to wait for eight people to dress.
			kit.crew()
			for index, shot in film.shots do
				local builder = Days.find(shot.picture)
				local folder = Instance.new("Folder")
				folder.Name = shot.picture
				folder.Parent = stage.folder
				local set = table.clone(stage)
				set.folder = folder
				local isBuilt, picture = pcall(function(): Types.Picture
					assert(builder, "nobody has drawn it")
					return builder(kit, set)
				end)
				setSeen(folder, false)
				if not isBuilt then
					warn(`Days: {shot.picture} is words only: {picture}`)
					continue
				end
				shots[index] = {
					camera = picture.camera,
					start = function(own, seconds)
						kit.sky.set("Night")
						Build.parkAll(kit.crew())
						setSeen(folder, true)
						own.own(function()
							setSeen(folder, false)
						end)
						return if picture.start then picture.start(own, seconds) else nil
					end,
				}
			end
			stage.own(City.drop)
		end,
	}
end

return Days
