--!strict
-- What a crew sees and hears of how EON hides this time (shared/Tricks.luau has the rules,
-- docs/EON_TRICKS.md says why). server/HideSites.luau builds the places and lights the one
-- it is at. This changes what that looks like, and shows the rest:
--
--   Double    another place is lit as well: windows and lamp, no smoke, and dark under the
--             shutter. At its door they have been seen
--   FarMast   a thin red line from its roof to the mast of another place. Its own mast lies
--             on the ground
--   Dark      nothing is lit until somebody is at the door. Until then every player has
--             "Crackle", 0 to 1, how near it is (client/TrickFx.luau)
--   Hop       the red line goes to one place, and then on to the next
--
-- server/Hunt.luau calls begin, step, moved and stop. In Studio, on Workspace:
-- HuntTrick = "Double", "FarMast", "Dark" or "Plain" is how it hides at a small place from
-- now on (set it before EON is found), HuntHop = true makes every move a hop.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local HuntDay = require(ReplicatedStorage.Shared.HuntDay)
local Search = require(ReplicatedStorage.Shared.Search)
local Tricks = require(ReplicatedStorage.Shared.Tricks)
local HideSites = require(script.Parent.HideSites)

local RED = Color3.fromRGB(255, 40, 25)
local DULL = Color3.fromRGB(58, 20, 18)
local GLASS = Color3.fromRGB(24, 30, 38)
local BLINK = 0.6 -- as the real one
local SLOW = 1.1 -- and the head of the far mast
local STEPS = 20 -- of "Crackle": not a new number for every stud

local TrickSites = {}

local shownFor: Tricks.Trick? = nil
local undo: { () -> () } = {}
local beat, isLit = 0, false
local last: { [number]: number }? = nil -- what EON had in the game before this one

local function clear()
	shownFor = nil
	for _, back in undo do
		back()
	end
	table.clear(undo)
end

local function crackle(day: HuntDay.Day?)
	local site = if day and day.trick.name == "Dark" and day.stage == "Strike" and not day.isKnown then Search.SITES[day.site] else nil
	for _, player in Players:GetPlayers() do
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local much: number? = nil
		if site and root and root:IsA("BasePart") then
			local at = root.Position
			much = math.round(Tricks.crackle(math.sqrt((at.X - site.x) ^ 2 + (at.Z - site.z) ^ 2)) * STEPS) / STEPS
		end
		if player:GetAttribute("Crackle") ~= much then
			player:SetAttribute("Crackle", much)
		end
	end
end

-- Only lamps: whoever looks for smoke, or for light on the ground before it, finds none.
local function lamps(index: number)
	local one = HideSites.of(index)
	if not one then
		return
	end
	local function set(isOn: boolean)
		for _, p in one.windows do
			if p.Name ~= "HideGap" then
				p.Color = if isOn then RED else GLASS
				p.Material = if isOn then Enum.Material.Neon else Enum.Material.SmoothPlastic
			end
		end
		one.lamp.Color = DULL
		one.lamp.Material = Enum.Material.SmoothPlastic
		one.light.Enabled = false
	end
	set(true)
	table.insert(undo, function()
		set(false)
		HideSites.again() -- it may have moved right there
	end)
end

-- A line from its roof to the head of the mast that carries it.
local function line(from: number, to: number)
	local a, b = HideSites.of(from), HideSites.of(to)
	local small, own = Search.SITES[to].small, Search.SITES[from].small
	if not a or not b or not small or not own then
		return
	end
	local mast = HideSites.mast(small) -- it stands
	if not mast then
		return
	end
	HideSites.fell(own, a.top - mast.foot)
	local pieces: { Instance } = {}
	local ends: { Attachment } = {}
	for index, at in { a.top + Vector3.new(0, 1, 0), mast.head.Position } do
		local p = Instance.new("Part")
		p.Name = "TrickLine"
		p.Anchored = true
		p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = false, false, false, false
		p.Transparency = 1
		p.Size = Vector3.one
		p.CFrame = CFrame.new(at)
		p.Parent = mast.model.Parent
		ends[index] = Instance.new("Attachment")
		ends[index].Parent = p
		table.insert(pieces, p)
	end
	local beam = Instance.new("Beam")
	beam.Attachment0, beam.Attachment1 = ends[1], ends[2]
	beam.FaceCamera = true
	beam.Segments = 1
	beam.Width0, beam.Width1 = 0.9, 0.9
	beam.LightEmission = 1
	beam.LightInfluence = 0
	beam.Color = ColorSequence.new(RED)
	beam.Transparency = NumberSequence.new(0.25)
	beam.Parent = pieces[1]
	table.insert(undo, function()
		for _, p in pieces do
			p:Destroy()
		end
		mast.head.Color = DULL
		mast.head.Material = Enum.Material.SmoothPlastic
	end)
end

local function show(day: HuntDay.Day)
	clear()
	local trick = day.trick
	shownFor = trick
	beat, isLit = 0, false
	if trick.name == "Double" and trick.other then
		lamps(trick.other)
	elseif trick.name == "FarMast" and trick.other then
		line(day.site, trick.other)
	elseif trick.name == "Dark" then
		local one = HideSites.of(day.site)
		if one then
			one.isDark = true
			HideSites.again()
			table.insert(undo, function()
				one.isDark = nil
				HideSites.again()
			end)
		end
	end
end

-- What only has to be looked at now and then.
local function blink(day: HuntDay.Day, dt: number)
	local trick = day.trick
	local other = if trick.other then HideSites.of(trick.other) else nil
	if other and #undo == 0 then
		if trick.name == "FarMast" and other.mast and other.mast.head.Position.Y > 15 then
			show(day) -- they went home, and it is up again
		end
		return
	end
	if not other then
		return
	end
	beat -= dt
	if beat > 0 then
		return
	end
	isLit = not isLit
	if trick.name == "Double" then
		beat = BLINK
		other.lamp.Color = if isLit then RED else DULL
		other.lamp.Material = if isLit then Enum.Material.Neon else Enum.Material.SmoothPlastic
		other.light.Enabled = isLit
	elseif trick.name == "FarMast" then
		beat = SLOW
		local mast = other.mast
		if mast and mast.head.Position.Y < 8 then
			clear() -- somebody has brought it down
			shownFor = trick
		elseif mast and not day.isKnown then
			mast.head.Color = if isLit then RED else DULL -- from then on server/Catch.luau does it
			mast.head.Material = if isLit then Enum.Material.Neon else Enum.Material.SmoothPlastic
		end
	end
end

-- A day begins. What `been` is given is the game's own table, and on its first day it is
-- empty: then it takes over what EON did in the last one, so the next is another.
function TrickSites.begin(number: number?, been: { [number]: number }?)
	if been and (number or 1) == 1 and next(been) == nil then
		for key, count in Tricks.carry(last) do
			been[key] = count
		end
	end
	last = been
end

-- Once a step, while EON moves about. True if somebody is near enough to know where it is.
function TrickSites.step(day: HuntDay.Day, dt: number): boolean
	if RunService:IsStudio() then
		local wanted = Workspace:GetAttribute("HuntTrick")
		Tricks.wanted = if type(wanted) == "string" and wanted ~= "" then wanted else nil
		Tricks.wantsHop = Workspace:GetAttribute("HuntHop") == true
	end
	local trick = day.trick
	if shownFor ~= trick then
		show(day)
	elseif #undo > 0 and ((trick.name == "Dark" and day.isKnown) or trick.isSprung) then
		-- All its lights come on at once. Or those of the false one go out.
		clear()
		shownFor = trick
	end
	blink(day, dt)
	crackle(day)
	local other = trick.other
	if trick.name == "Double" and not trick.isSprung and not day.isKnown then
		if other and HideSites.isSeen(other, Tricks.SEE_CLOSE) then
			HuntDay.fooled(day)
			return false
		end
		return HideSites.isSeen(day.site, Tricks.SEE_CLOSE)
	elseif trick.name == "Dark" and not day.isKnown then
		return HideSites.isSeen(day.site, Tricks.SEE_CLOSE)
	elseif trick.name == "FarMast" and other and not day.isKnown and HideSites.isSeen(other, Tricks.SEE_MAST) then
		return true
	end
	return HideSites.isSeen(day.site)
end

-- It is on its way: the red line in the sky, or two of them, one after the other.
function TrickSites.moved(from: number, to: number, via: number?)
	if not via then
		HideSites.beam(from, to)
		return
	end
	HideSites.beam(from, via)
	task.delay(Tricks.HOP_SECONDS, HideSites.beam, via, to)
end

-- The mast that is not where the machine is, for server/Catch.luau.
function TrickSites.far(day: HuntDay.Day): { index: number, seconds: number }?
	local trick = day.trick
	local small = if trick.name == "FarMast" and trick.other then Search.SITES[trick.other].small else nil
	return if small then { index = small, seconds = trick.seconds or 0 } else nil
end

function TrickSites.stop()
	clear()
	crackle(nil)
end

return TrickSites
