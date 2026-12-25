--!strict
-- The dust storm as it looks: a wall of dust that comes over the plain, then sand past the
-- camera and an ochre haze. The numbers are shared/StormRules.luau's. The sky and the light
-- are DaySky.luau's, which asks here how thick it is, and the wind is WorldSounds.luau's.
--
--   Storm.start(round)
--   Storm.thick()   0 to 1, now
--
-- Indoors there is none of it but the haze in the door. Reduced motion leaves the fast sand
-- out. A phone gets half as much.
-- Off switch: Storm.ENABLED = false.

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Rules = require(ReplicatedStorage.Shared.StormRules)

local Storm = { ENABLED = true }

local SMOKE = "rbxasset://textures/particles/smoke_main.dds"
local DUST = ColorSequence.new(Color3.fromRGB(176, 132, 88), Color3.fromRGB(150, 110, 74))
local SAND = ColorSequence.new(Color3.fromRGB(214, 176, 128))
local WALL_LONG, WALL_HIGH, PUFFS = 1500, 150, 7
local LOOK_EVERY = 0.25
local BLOW = 70 -- studs a second, past the camera

local round: Instance? = nil
local isOut = true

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
	e.LightInfluence = 1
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
				Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.2, 0.35), NumberSequenceKeypoint.new(0.75, 0.5), NumberSequenceKeypoint.new(1, 1) }),
				Color = DUST,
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
		Color = DUST,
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
			Color = SAND,
			Acceleration = Rules.WIND * BLOW * 3,
		})
	end

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.RespectCanCollide = true
	local lookAt, shown = 0, -1
	RunService.Heartbeat:Connect(function()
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
			local isOn = front ~= nil and front > 40
			if piece.puffs.Enabled ~= isOn then
				piece.puffs.Enabled = isOn
			end
			if front then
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
		if math.abs(thick - shown) > 0.03 then
			shown = thick
			haze.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.3, 1 - 0.3 * thick), NumberSequenceKeypoint.new(0.7, 1 - 0.3 * thick), NumberSequenceKeypoint.new(1, 1) })
		end
	end)
end

return Storm
