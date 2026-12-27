--!strict
-- Puts a floating marker on the screen, or on its edge when what it marks is off
-- it, clear of everything that has a fixed place there and of the other markers.
-- Used by the alarms (CrisisHud.luau), the trouble in the rooms (HazardHud.luau),
-- the strike (SortieHud.luau), the line (DeadAirHud.luau) and the last night
-- (GoalHud.luau).
--
-- In the bigger base what is wanted can be on another floor. Then a marker is where
-- the way there goes on: at the next doorway, the pole or the stairs
-- (Markers.toward), never through the floor.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Base = require(ReplicatedStorage.Shared.Base)
local Config = require(ReplicatedStorage.Shared.Config)
local PhaseHud = require(script.Parent.PhaseHud)

local player = Players.LocalPlayer
local Markers = {}

-- WHERE A MARKER MAY GO, on the whole picture. Read ten times a second at most.
local TOP = 56 -- below the CREW button (Menu.luau)
local SPEECH = 70 -- down from the box at the top (StoryScreens.luau)
local HOTBAR = 76 -- up from the bottom (ItemsHud.luau)
-- The thumb buttons' block, from the bottom right corner (View.luau, HazardHud.luau).
local THUMBS_SMALL, THUMBS_LARGE = Vector2.new(178, 230), Vector2.new(270, 280)
local safe: ScreenGui? = nil -- empty: as large as the safe part of the screen
local keep = { left = 0, top = TOP, right = 0, bottom = 0, thumbs = nil :: Vector2? }
local keepAt = 0
local NO_BOX = 72
local under = NO_BOX -- the first free line below the box
PhaseHud.follow(function(y)
	under = y
end)

local function isOn(name: string): boolean
	local gui = player:WaitForChild("PlayerGui"):FindFirstChild(name)
	return gui ~= nil and gui:IsA("ScreenGui") and gui.Enabled
end

-- What the camera draws starts inside a phone's notch, and the markers' screen
-- does not: this far apart. Nothing on a screen without one.
local shift = Vector2.zero
local function readKeep(view: Vector2)
	local origin = PhaseHud.origin()
	local from, to = Vector2.zero, view
	if not safe then
		local gui = Instance.new("ScreenGui")
		gui.Name = "MarkersSafe"
		gui.ResetOnSpawn = false
		gui.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets
		gui.Parent = player:WaitForChild("PlayerGui")
		safe = gui
	end
	local area = safe :: ScreenGui
	if area.AbsoluteSize.X > 0 then
		from = area.AbsolutePosition - origin
		to = from + area.AbsoluteSize
	end
	local bar = PhaseHud.rect()
	keep.left, keep.right = from.X + 10, to.X - 10
	shift = from
	-- The line of alarms can be up without the box.
	keep.top = math.max(TOP, if bar then bar.Max.Y + 6 elseif under > NO_BOX then under else 0)
	-- What is being said has the place under the box while it lasts.
	if isOn("StoryMessage") then
		keep.top = math.max(keep.top, under + SPEECH)
	end
	keep.bottom = to.Y - HOTBAR
	keep.thumbs = if UserInputService.PreferredInput == Enum.PreferredInput.Touch
		then to - (if math.min(view.X, view.Y) <= 500 then THUMBS_SMALL else THUMBS_LARGE)
		else nil
end

-- The markers of this frame so far. Emptied before anybody places one.
type Placed = { at: Vector2, half: Vector2 }
local placed: { Placed } = {}
RunService:BindToRenderStep("MarkersClear", Enum.RenderPriority.First.Value, function()
	table.clear(placed)
end)

-- `away` is from the middle of the picture to the thing, `size` the marker's.
function Markers.place(away: Vector2, size: Vector2, view: Vector2): Vector2
	if os.clock() - keepAt > 0.1 then
		keepAt = os.clock()
		readKeep(view)
	end
	local middle, half = shift + view / 2, size / 2
	local side = if away.X < 0 then middle.X - keep.left else keep.right - middle.X
	local rise = if away.Y < 0 then middle.Y - keep.top else keep.bottom - middle.Y
	local past = math.max(
		math.abs(away.X) / math.max(20, side - half.X),
		math.abs(away.Y) / math.max(20, rise - half.Y),
		1
	)
	local put = middle + away / past
	local thumbs = keep.thumbs
	if thumbs and put.X + half.X > thumbs.X and put.Y + half.Y > thumbs.Y then
		put = Vector2.new(thumbs.X - half.X - 6, put.Y)
	end
	-- Not on top of one that is already there: under it, or over it at the bottom.
	local step = 1
	for _ = 1, 6 do
		local hit: Placed? = nil
		for _, other in placed do
			if math.abs(other.at.X - put.X) < other.half.X + half.X and math.abs(other.at.Y - put.Y) < other.half.Y + half.Y then
				hit = other
				break
			end
		end
		if not hit then
			break
		end
		local y = hit.at.Y + step * (hit.half.Y + half.Y + 3)
		if step == 1 and y + half.Y > keep.bottom then
			step = -1
			y = hit.at.Y - (hit.half.Y + half.Y + 3)
		end
		put = Vector2.new(put.X, y)
	end
	table.insert(placed, { at = put, half = half })
	return put
end

-- THE WAY TO ANOTHER ROOM -----------------------------------------------------------

local THROUGH = 7 -- studs from a doorway at which it is the far side that counts
local WAY_REST = 0.2
local BLOCK = 4 -- studs. What moves is not looked up again for every step it takes
type Way = { at: number, spot: Vector3? }
local ways: { [Vector3]: Way } = {}

local LANDING = Vector3.new((Base.Rise.turn.X + Base.Rise.back.X) / 2, Base.Rise.turn.Y + 3, (Base.Rise.turn.Z + Base.Rise.landing) / 2)
local FOOT = Base.Rise.foot + Vector3.new(0, 3, 2.5)
local function flat(way: Vector3): number
	return (way * Vector3.new(1, 0, 1)).Magnitude
end

-- Where to go from here to get there: there itself, or the next doorway.
function Markers.next(from: Vector3, to: Vector3): Vector3
	if not Config.BiggerBase then
		return to
	end
	local steps = Base.route(from, to)
	local step = steps[1]
	-- On the stairs in the hall: the landing, and then the end of them.
	local on = Base.onRise(from)
	local isUp = step ~= nil and step.door.name == "Ladder" and not step.isBack
	if on then
		if isUp then
			return if on == "Low" then LANDING else step.far
		end
		return if on == "High" then LANDING else FOOT
	elseif isUp and flat(step.near - from) <= THROUGH then
		return LANDING
	end
	if not step then
		return to
	end
	-- Up to a doorway, and once in front of it, through it: down the pole, up the ladder.
	return if ((step.near - from) * Vector3.new(1, 0, 1)).Magnitude > THROUGH then step.near else step.far
end

-- The same, for every frame: the way is looked up a few times a second.
function Markers.toward(from: Vector3?, to: Vector3): Vector3
	if not Config.BiggerBase or not from then
		return to
	end
	local clock = os.clock()
	local key = (to / BLOCK):Floor()
	local way = ways[key]
	if not way or clock - way.at > WAY_REST then
		-- What has moved on leaves nothing behind.
		for other, old in ways do
			if clock - old.at > 2 then
				ways[other] = nil
			end
		end
		local spot = Markers.next(from, to)
		way = { at = clock, spot = if spot ~= to then spot else nil }
		ways[key] = way
	end
	return (way :: Way).spot or to
end

-- How far it is to go, along the doorways.
function Markers.studs(from: Vector3, to: Vector3): number
	if not Config.BiggerBase then
		return (to - from).Magnitude
	end
	local _, studs = Base.route(from, to)
	return studs
end

return Markers
