--!strict
-- The dust storm as it looks: a wall of dust that comes over the plain, then sand past the
-- camera and an ochre haze. The numbers are shared/StormRules.luau's. The sky and the light
-- are DaySky.luau's, which asks here how thick it is, and the wind is WorldSounds.luau's.
--
--   Storm.start(round)
--   Storm.thick()   0 to 1, now
--   Storm.air()     the same where the camera is: little of it indoors
--
-- Indoors there is none of it but the haze in the door. Reduced motion leaves the fast sand
-- out. A phone gets half as much.
-- Off switch: Storm.ENABLED = false.

local GuiService = game:GetService("GuiService")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Rules = require(ReplicatedStorage.Shared.StormRules)

local Storm = { ENABLED = true }

local SMOKE = "rbxasset://textures/particles/smoke_main.dds"
-- Its own colour, not the light's: lit by a low sun it came out black.
local DUST, SAND = Color3.fromRGB(196, 146, 92), Color3.fromRGB(222, 184, 134)
local NIGHT = 0.3 -- of that is left in the dark
local RING = 170 -- studs from the camera, while it is here
local INSIDE = 0.25 -- of the haze is seen indoors
local WALL_LONG, WALL_HIGH, PUFFS = 1500, 150, 7
local LOOK_EVERY = 0.25
local BLOW = 70 -- studs a second, past the camera

local round: Instance? = nil
local isOut = true
local airNow = 0

local function current(): Rules.Storm?
	local at = round and round:GetAttribute("StormAt")
	local ends = round and round:GetAttribute("StormEnds")
	if type(at) == "number" and type(ends) == "number" and at > 0 then
		return { at = at, ends = ends }
	end
	return nil
end

function Storm.thick(): number
	return if Storm.ENABLED then Rules.thick(current(), Workspace:GetServerTimeNow()) else 0
end

-- How much of it hangs where the camera is.
function Storm.air(): number
	return airNow
end

local function daylight(): number
	local hour = Lighting.ClockTime
	return math.clamp(math.min((hour - 4.6) / 2, (20.2 - hour) / 2), NIGHT, 1)
end

local function block(name: string, size: Vector3): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Transparency = 1
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	return p
end

local function emitter(parent: Instance, set: { [string]: any }): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Enabled = false
	e.Texture = SMOKE
	e.LightEmission = 0
	e.LightInfluence = 0
	for key, value in set do
		(e :: any)[key] = value
	end
	e.Parent = parent
	return e
end

local started = false
function Storm.start(newRound: Instance)
	if started or not Storm.ENABLED then
		return
	end
	started = true
	round = newRound

	local folder = Instance.new("Folder")
	folder.Name = "DustStorm"
	local share = if UserInputService.PreferredInput == Enum.PreferredInput.Touch then 0.5 else 1

	-- The wall, in pieces: the size of a particle has an end.
	local wall: { { part: Part, puffs: ParticleEmitter, along: number } } = {}
	local side = Rules.WIND:Cross(Vector3.yAxis)
	for index = 1, PUFFS do
		local part = block("Front", Vector3.new(60, WALL_HIGH, WALL_LONG / PUFFS))
		part.Parent = folder
		wall[index] = {
			part = part,
			along = (index - (PUFFS + 1) / 2) * WALL_LONG / PUFFS,
			puffs = emitter(part, {
				Rate = 9 * share,
				Lifetime = NumberRange.new(3, 5),
				Speed = NumberRange.new(4, 12),
				SpreadAngle = Vector2.new(60, 60),
				RotSpeed = NumberRange.new(-12, 12),
				Rotation = NumberRange.new(0, 360),
				Size = NumberSequence.new(90, 130),
				Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.2, 0.3), NumberSequenceKeypoint.new(0.75, 0.45), NumberSequenceKeypoint.new(1, 1) }),
				LockedToPart = true,
			}),
		}
	end

	-- What is in the air here. Both go along with the camera.
	local air = block("Air", Vector3.new(110, 34, 110))
	air.Parent = folder
	local haze = emitter(air, {
		Rate = 26 * share,
		Lifetime = NumberRange.new(1.6, 2.6),
		Speed = NumberRange.new(0),
		RotSpeed = NumberRange.new(-20, 20),
		Rotation = NumberRange.new(0, 360),
		Size = NumberSequence.new(26, 40),
		Acceleration = Rules.WIND * 24,
	})
	local sand: ParticleEmitter? = nil
	if not GuiService.ReducedMotionEnabled then
		sand = emitter(air, {
			Rate = 150 * share,
			Lifetime = NumberRange.new(0.5, 0.9),
			Speed = NumberRange.new(0),
			Orientation = Enum.ParticleOrientation.VelocityParallel,
			Size = NumberSequence.new(0.22),
			Squash = NumberSequence.new(1.6),
			Transparency = NumberSequence.new(0.45, 0.9),
			Acceleration = Rules.WIND * BLOW * 3,
		})
	end

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.RespectCanCollide = true
	local lookAt, shown, lit = 0, -1, -1
	RunService.Heartbeat:Connect(function(dt: number)
		local goal = Storm.thick() * (if isOut then 1 else INSIDE)
		airNow += (goal - airNow) * math.min(dt * 3, 1)
		if airNow < 0.005 and goal == 0 then
			airNow = 0
		end
		local storm = current()
		if not storm then
			if folder.Parent then
				folder.Parent = nil
				shown = -1
			end
			return
		end
		local camera = Workspace.CurrentCamera
		if not camera then
			return
		end
		if not folder.Parent then
			folder.Parent = Workspace
		end
		local now = Workspace:GetServerTimeNow()
		local here = camera.CFrame.Position
		local front = Rules.front(storm, now)
		for _, piece in wall do
			local isComing = front ~= nil and front > RING
			local isOn = isComing or now < storm.ends - Rules.FALLS
			if piece.puffs.Enabled ~= isOn then
				piece.puffs.Enabled = isOn
			end
			if piece.puffs.LockedToPart ~= isComing then
				piece.puffs.LockedToPart = isComing
				piece.puffs.Acceleration = if isComing then Vector3.zero else Rules.WIND * 9
			end
			if not isComing then
				-- It is here: all around, a little further off where it goes to.
				local turn = piece.along / WALL_LONG * 2 * math.pi
				local way = CFrame.Angles(0, turn, 0):VectorToWorldSpace(-Rules.WIND)
				piece.part.CFrame = CFrame.lookAlong(here * Vector3.new(1, 0, 1) + way * RING + Vector3.new(0, WALL_HIGH * 0.42, 0), way:Cross(Vector3.yAxis))
			elseif front then
				local spot = here * Vector3.new(1, 0, 1) - Rules.WIND * front + side * piece.along
				piece.part.CFrame = CFrame.lookAlong(spot + Vector3.new(0, WALL_HIGH * 0.42, 0), side)
			end
		end

		if os.clock() >= lookAt then
			lookAt = os.clock() + LOOK_EVERY
			isOut = Workspace:Raycast(here, Vector3.new(0, 45, 0), params) == nil
		end
		local thick = Rules.thick(storm, now)
		-- A little ahead, where it is looked at.
		air.CFrame = CFrame.new(here + camera.CFrame.LookVector * Vector3.new(30, 0, 30) - Rules.WIND * 14)
		local isBlowing = isOut and thick > 0.05
		if haze.Enabled ~= isBlowing then
			haze.Enabled = isBlowing
			if sand then
				sand.Enabled = isBlowing
			end
			if not isBlowing then
				haze:Clear() -- none of it comes in through a wall
			end
		end
		local day = daylight()
		if math.abs(day - lit) > 0.02 then
			lit = day
			local dust = ColorSequence.new(Color3.new(DUST.R * day, DUST.G * day, DUST.B * day))
			for _, piece in wall do
				piece.puffs.Color = dust
			end
			haze.Color = dust
			if sand then
				sand.Color = ColorSequence.new(Color3.new(SAND.R * day, SAND.G * day, SAND.B * day))
			end
		end
		if math.abs(thick - shown) > 0.03 then
			shown = thick
			haze.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.3, 1 - 0.22 * thick), NumberSequenceKeypoint.new(0.7, 1 - 0.22 * thick), NumberSequenceKeypoint.new(1, 1) })
		end
	end)
end

return Storm
