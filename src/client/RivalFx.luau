--!strict
-- EON's roadster as this player sees it (server/Rival.luau). The server says how far behind
-- the car it is and how far to the side. It is drawn beside the car as it is on this
-- screen, so that what looks like a hit is one, however slow the line.
--
--   RivalFx.start()
--
-- Off switch: RivalFx.ENABLED = false, and it is where the server has it, a little late.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Rules = require(ReplicatedStorage.Shared.RivalRules)
local Cinema = require(script.Parent.Cinema)
local Foley = require(script.Parent.Foley)
local Loads = require(script.Parent.Loads)
local SoundSwap = require(script.Parent.SoundSwap)
local WalkerFx = require(script.Parent.WalkerFx)

local RivalFx = { ENABLED = true }

local EASE = 14
local WHINE, WHINE_VOLUME = 9117726024, 1.1 -- the crew's own whine, lower
local LAMPS, LAMPS_TELL = 4, 14
local TURN = 0.45 -- of a wheel in one frame, at the most
local SMOKES = 0.5 -- of its hull

type One = {
	model: Model,
	body: BasePart,
	trail: Rules.Trail,
	gap: number,
	side: number,
	mode: string,
	since: number,
	lean: number,
	lamps: { SpotLight },
	wheels: { { joint: Weld, rest: CFrame, way: number } },
	spin: number,
	whine: AudioPlayer,
	smoke: ParticleEmitter?,
	last: Vector3,
	landed: boolean,
}

local player = Players.LocalPlayer
local ones: { [Model]: One } = {}

local function carNow(): Model?
	local car = CollectionService:GetTagged("ThrusterCar")[1]
	return if car and car:IsA("Model") and car.PrimaryPart then car else nil
end

local function isIn(car: Model): boolean
	return car:GetAttribute("DriverId") == player.UserId or car:GetAttribute("PassengerId") == player.UserId
end

local function wire(from: Instance, to: Instance)
	local new = Instance.new("Wire")
	new.SourceInstance, new.TargetInstance = from, to
	new.Parent = to
end

local function add(model: Instance)
	local body = model:WaitForChild("Body", 10)
	if not model:IsA("Model") or not body or not body:IsA("BasePart") or ones[model] then
		return
	end
	local emitter = Instance.new("AudioEmitter")
	emitter.AudioInteractionGroup = "Rogue"
	emitter.DistanceAttenuationMode = Enum.DistanceAttenuationMode.Inverse
	emitter.DistanceAttenuationBounds = NumberRange.new(30, 300)
	emitter.Parent = body
	local whine = Instance.new("AudioPlayer")
	whine.Looping = true
	whine.Volume = 0
	whine.PlaybackSpeed = 0.6
	whine.Parent = body
	wire(whine, emitter)
	task.spawn(Loads.set, whine, SoundSwap.asset(WHINE))
	local new: One = {
		model = model,
		body = body,
		trail = Rules.trail(),
		gap = (model:GetAttribute("Gap") or Rules.FAR) :: number,
		side = 0,
		mode = "Come",
		since = 0,
		lean = 0,
		lamps = {},
		wheels = {},
		spin = 0,
		whine = whine,
		smoke = nil,
		last = body.Position,
		landed = false,
	}
	for _, item in model:GetDescendants() do
		if item:IsA("SpotLight") then
			table.insert(new.lamps, item)
		elseif item:IsA("Weld") and item.Parent and string.sub(item.Parent.Name, 1, 5) == "Wheel" then
			table.insert(new.wheels, { joint = item, rest = item.C0, way = if item.C0.RightVector.X < 0 then -1 else 1 })
		end
	end
	ones[model] = new
	model:GetAttributeChangedSignal("Mode"):Connect(function()
		new.mode, new.since = model:GetAttribute("Mode") :: string, 0
		local at = body.Position
		if new.mode == "Tell" then
			Foley.at("HaulerWakes", at)
		elseif new.mode == "Wide" then
			Foley.at("TyreChirp", at)
			Foley.at("CarScrape", at)
		elseif new.mode == "Down" then
			Foley.at("CarCrash", at)
			WalkerFx.sparks(at, 40)
			WalkerFx.flash(at, Color3.fromRGB(255, 150, 70))
		end
	end)
	model:GetAttributeChangedSignal("Rams"):Connect(function()
		local car = carNow()
		local root = car and car.PrimaryPart
		if not car or not root then
			return
		end
		local spot = root.Position:Lerp(body.Position, 0.5)
		Foley.at("CarCrash", spot)
		WalkerFx.sparks(spot, 30)
		if isIn(car) then
			Cinema.kick(9)
			Cinema.shake(0.5)
		end
		if car:GetAttribute("DriverId") == player.UserId and not root.Anchored then
			-- Off to the other side. This player's computer has the car.
			local right = new.trail.look:Cross(Vector3.yAxis)
			root.AssemblyLinearVelocity -= right * ((model:GetAttribute("Way") or 1) :: number) * Rules.SHOVE
		end
	end)
	model.Destroying:Once(function()
		ones[model] = nil
	end)
end

local function show(it: One, car: Model?, dt: number)
	it.since += dt
	local model, body = it.model, it.body
	local at: CFrame
	if it.mode == "Down" then
		local from, speed = model:GetAttribute("From"), model:GetAttribute("Speed")
		if typeof(from) ~= "CFrame" or type(speed) ~= "number" then
			return
		end
		-- From where it was on this screen.
		at = Rules.wreck(CFrame.new(it.last) * from.Rotation, speed, (model:GetAttribute("Way") or 1) :: number, it.since)
		if not it.landed and it.since > 0.9 then
			it.landed = true
			Foley.at("HeliWreck", at.Position)
			WalkerFx.flash(at.Position, Color3.fromRGB(255, 130, 50))
			WalkerFx.dust(at.Position, 14, 4)
			it.smoke = it.smoke or WalkerFx.smoke(body)
			for _, lamp in it.lamps do
				lamp.Enabled = false
			end
		end
		it.whine.Volume = 0
	else
		local root = car and car.PrimaryPart
		if not root then
			return
		end
		Rules.mark(it.trail, root.Position, root.CFrame.LookVector)
		local ease = math.min(1, dt * EASE)
		local gap, side = (model:GetAttribute("Gap") or it.gap) :: number, (model:GetAttribute("Side") or 0) :: number
		local before = it.side
		it.gap += (gap - it.gap) * ease
		it.side += (side - it.side) * ease
		-- It leans into where it goes, and shakes before it strikes.
		local quick = if dt > 0 then (it.side - before) / dt else 0
		it.lean += (math.clamp(quick / 26, -1, 1) - it.lean) * math.min(1, dt * 8)
		local isTelling = it.mode == "Tell"
		local slide = if it.mode == "Wide" then math.sin(it.since * 5) * 0.5 else 0
		at = Rules.pose(it.trail, it.gap, it.side)
			* CFrame.Angles(0, -it.lean * 0.22 + slide, (if isTelling then math.sin(it.since * 42) * 0.025 else 0) - it.lean * 0.09)
		it.last = at.Position
		for _, lamp in it.lamps do
			lamp.Brightness = if isTelling and it.since % 0.16 < 0.1 then LAMPS_TELL else LAMPS
		end
		local speed = root.AssemblyLinearVelocity.Magnitude
		it.spin = (it.spin + math.min(TURN, speed / 1.4 * dt)) % (math.pi * 2)
		for _, wheel in it.wheels do
			wheel.joint.C0 = wheel.rest * CFrame.Angles(-it.spin * wheel.way, 0, 0)
		end
		if it.whine.IsReady then
			if not it.whine.IsPlaying then
				it.whine:Play()
			end
			it.whine.Volume = WHINE_VOLUME
			it.whine.PlaybackSpeed = 0.55 + 0.3 * math.clamp(speed / 160, 0, 1) + (if isTelling then 0.25 else 0)
		end
		if not it.smoke and ((model:GetAttribute("Health") or 1) :: number) <= SMOKES then
			it.smoke = WalkerFx.smoke(body)
		end
	end
	body.CFrame = at
end

function RivalFx.start()
	if not RivalFx.ENABLED then
		return
	end
	for _, model in CollectionService:GetTagged("Rival") do
		task.spawn(add, model)
	end
	CollectionService:GetInstanceAddedSignal("Rival"):Connect(add)
	RunService.RenderStepped:Connect(function(dt: number)
		if next(ones) then
			local car = carNow()
			for _, it in ones do
				show(it, car, dt)
			end
		end
	end)
end

return RivalFx
