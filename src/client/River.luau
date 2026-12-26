--!strict
-- The river (shared/River.luau), on each screen: the current that takes a swimmer along,
-- and what splashes, bubbles and drips. What there is to hear is in WorldSounds.luau.
-- Nothing is written anywhere: the lamps on the ladders say where to go.
--
-- Our own body is ours to move, so the current is done here and not on the server. It
-- only ever acts on somebody who swims, never on a ladder or on land.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local MapPlan = require(ReplicatedStorage.Shared.MapPlan)
local Rules = require(ReplicatedStorage.Shared.River)

local FAR = 260 -- from the camera, for anything to be seen
local DRIPS, CAR_DRIPS = 5, 9 -- seconds
local WALL = 2.2 -- from the middle of a body
local FOAM = Color3.fromRGB(206, 222, 230)
local DROP = Color3.fromRGB(168, 196, 210)

local River = {}

type Wet = { isIn: boolean, drops: ParticleEmitter?, dryAt: number }

local function emitter(name: string, texture: string, color: Color3): ParticleEmitter
	local made = Instance.new("ParticleEmitter")
	made.Name = name
	made.Texture = texture
	made.Color = ColorSequence.new(color)
	made.LightInfluence = 1
	made.Rate = 0
	made.Enabled = false
	return made
end

local SMOKE, SPARKLE = "rbxasset://textures/particles/smoke_main.dds", "rbxasset://textures/particles/sparkles_main.dds"

-- Water that is thrown up and falls back, and a ring of foam that spreads.
local function makeSplash(parent: Instance): (ParticleEmitter, ParticleEmitter)
	local spray = emitter("Spray", SPARKLE, FOAM)
	spray.EmissionDirection = Enum.NormalId.Top
	spray.SpreadAngle = Vector2.new(38, 38)
	spray.Acceleration = Vector3.new(0, -70, 0)
	spray.Lifetime = NumberRange.new(0.5, 1)
	spray.Transparency = NumberSequence.new(0.1, 1)
	spray.Parent = parent
	local foam = emitter("Foam", SMOKE, FOAM)
	foam.EmissionDirection = Enum.NormalId.Top
	foam.SpreadAngle = Vector2.new(80, 80)
	foam.Drag = 3
	foam.Rotation = NumberRange.new(0, 360)
	foam.RotSpeed = NumberRange.new(-20, 20)
	foam.Transparency = NumberSequence.new(0.45, 1)
	foam.Parent = parent
	return spray, foam
end

local function drops(parent: Instance, rate: number): ParticleEmitter
	local made = emitter("Drips", SPARKLE, DROP)
	made.EmissionDirection = Enum.NormalId.Bottom
	made.Speed = NumberRange.new(0, 1.5)
	made.Acceleration = Vector3.new(0, -50, 0)
	made.Lifetime = NumberRange.new(0.35, 0.6)
	made.Size = NumberSequence.new(0.16, 0.08)
	made.Transparency = NumberSequence.new(0.2, 0.7)
	made.Rate = rate
	made.Parent = parent
	return made
end

local started = false
function River.start()
	if started or not Config.WideMap then
		return
	end
	started = true
	local me = Players.LocalPlayer :: Player

	-- One place for the splashes of people, moved to where each one is.
	local holder = Instance.new("Part")
	holder.Name = "SplashSpot"
	holder.Anchored = true
	holder.CanCollide, holder.CanQuery, holder.CanTouch, holder.CastShadow = false, false, false, false
	holder.Transparency = 1
	holder.Size = Vector3.new(2, 0.2, 2)
	holder.Parent = Workspace
	local spray, foam = makeSplash(holder)

	local function isNear(at: Vector3): boolean
		local camera = Workspace.CurrentCamera
		return camera ~= nil and (camera.CFrame.Position - at).Magnitude < FAR
	end

	-- `much` is 1 for a body.
	local function splash(at: Vector3, much: number)
		if not isNear(at) then
			return
		end
		holder.Size = Vector3.new(2 * much, 0.2, 2 * much)
		holder.CFrame = CFrame.new(at.X, Rules.SURFACE + 0.2, at.Z)
		spray.Size = NumberSequence.new(0.5 * much, 0.15)
		spray.Speed = NumberRange.new(12 + 4 * much, 20 + 8 * much)
		foam.Size = NumberSequence.new(1 * much, 3.2 * much)
		foam.Speed = NumberRange.new(3 * much, 6 * much)
		foam.Lifetime = NumberRange.new(0.6, 0.8 + 0.3 * much)
		spray:Emit(math.floor(18 * much))
		foam:Emit(math.floor(7 * much))
	end

	-- PEOPLE ------------------------------------------------------------------------------

	local wets: { [Model]: Wet } = setmetatable({}, { __mode = "k" }) :: any
	local function people()
		local clock = os.clock()
		for _, player in Players:GetPlayers() do
			local character = player.Character
			local root = character and character:FindFirstChild("HumanoidRootPart")
			local humanoid = character and character:FindFirstChildOfClass("Humanoid")
			if not character or not humanoid or not root or not root:IsA("BasePart") then
				continue
			end
			local at = root.Position
			local isIn = at.Y < Rules.IN and humanoid.SeatPart == nil and MapPlan.isWater(at.X, at.Z)
			local wet = wets[character]
			if not wet then
				if not isIn then
					continue
				end
				wet = { isIn = false, drops = nil, dryAt = 0 }
				wets[character] = wet
			end
			if isIn and not wet.isIn then
				splash(at, 1)
			elseif wet.isIn and not isIn then
				wet.dryAt = clock + DRIPS
				wet.drops = wet.drops or drops(root, 26)
			end
			wet.isIn = isIn
			if wet.drops then
				wet.drops.Enabled = not isIn and clock < wet.dryAt and isNear(at)
			end
		end
	end

	-- THE CURRENT ----------------------------------------------------------------------------

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.RespectCanCollide = true
	params.IgnoreWater = true
	-- While they swim against a ladder they are not swimmers, and so they climb it.
	local held: Humanoid? = nil
	local function reach(humanoid: Humanoid, root: BasePart): boolean
		local at, way = root.Position, humanoid.MoveDirection
		local isUp = held == humanoid
		local isReaching = at.Y < Rules.OUT and (isUp or humanoid:GetState() == Enum.HumanoidStateType.Swimming) and Rules.isReaching(at.X, at.Z, way.X, way.Z)
		if isReaching ~= isUp then
			held = if isReaching then humanoid else nil
			humanoid:SetStateEnabled(Enum.HumanoidStateType.Swimming, not isReaching)
			if isReaching then
				-- Upright and onto the rungs: lying flat, no body finds them.
				local x, z, ladder = Rules.grip(at.X, at.Z)
				local grip = Vector3.new(x, math.max(at.Y, Rules.SURFACE + 0.5), z)
				root.CFrame = CFrame.lookAt(grip, grip - Vector3.new(ladder.outX, 0, ladder.outZ))
				humanoid:ChangeState(Enum.HumanoidStateType.Climbing)
			end
		end
		return isReaching
	end

	local function drift(dt: number)
		local character = me.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if not character or not humanoid or not root or not root:IsA("BasePart") or root.Anchored then
			return
		end
		if reach(humanoid, root) then
			return
		end
		if humanoid.Health <= 0 or humanoid.SeatPart or humanoid:GetState() ~= Enum.HumanoidStateType.Swimming then
			return
		end
		local x, z = Rules.flow(root.Position.X, root.Position.Z)
		local way = Vector3.new(x, 0, z) * math.min(dt, 1 / 20)
		if way.Magnitude < 0.001 then
			return
		end
		params.FilterDescendantsInstances = { character }
		if not Workspace:Raycast(root.Position, way.Unit * (WALL + way.Magnitude), params) then
			root.CFrame += way
		end
	end

	-- WHAT DRIVES ------------------------------------------------------------------------------

	local function watch(model: Instance)
		if not model:IsA("Model") then
			return
		end
		local turn = 0
		local under: ParticleEmitter? = nil
		model:GetAttributeChangedSignal("Sunk"):Connect(function()
			turn += 1
			local mine = turn
			if model:GetAttribute("Sunk") ~= true then
				-- On the bank again, with the river running out of it.
				local root = model.PrimaryPart
				if root then
					local made = under or drops(root, 90)
					under = made
					made.Enabled = true
					task.delay(CAR_DRIPS, function()
						if turn == mine then
							made.Enabled = false
						end
					end)
				end
				return
			end
			if under then
				under.Enabled = false
			end
			splash(model:GetPivot().Position, 4)
			-- And air that comes up, for as long as it is down there.
			task.spawn(function()
				local since = os.clock()
				task.wait(0.35)
				splash(model:GetPivot().Position, 2.5)
				while turn == mine and model.Parent and os.clock() - since < 14 do
					task.wait(0.3)
					local at = model:GetPivot().Position
					if turn == mine and isNear(at) then
						splash(at + Vector3.new(math.random() * 4 - 2, 0, math.random() * 6 - 3), if os.clock() - since < 5 then 0.9 else 0.4)
					end
				end
			end)
		end)
	end
	for _, tag in { "ThrusterCar", "ArmyTruck", "TownCar" } do
		CollectionService:GetInstanceAddedSignal(tag):Connect(watch)
		for _, model in CollectionService:GetTagged(tag) do
			watch(model)
		end
	end

	RunService.PreSimulation:Connect(drift)
	RunService.RenderStepped:Connect(people)
end

return River
