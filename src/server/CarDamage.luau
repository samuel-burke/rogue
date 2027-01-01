--!strict
-- The hull of the car (the numbers are in shared/CarHurt.luau).
--
--   CarDamage.build(car)       once
--   CarDamage.hit(amount, at)  gives back what is left for whatever is in it. `at` is
--                              where it came from: from behind it wears the thrusters
--   CarDamage.jam(seconds)     no boost for so long (the helicopter's dart)
--   CarDamage.drown()          it went into the river: nothing left, and one long go to
--                              get it dry
--   CarDamage.mend(amount)     better by so much, and dry (Garage.luau)
--   CarDamage.isBroken()
--   CarDamage.reset()          as new
--
-- Shared, on the car's model: Hull (0 to 100), Broken, ThrustOut and Jammed. The client that drives it
-- keeps its foot off then (client/CarControls.luau), CarFx.luau shows the smoke.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Shared = game:GetService("ReplicatedStorage").Shared
local Breaks = require(Shared.Breaks)
local CarHurt = require(Shared.CarHurt)
local Credits = require(script.Parent.Credits)

local HOME, HOME_REACH = Vector3.new(0, 0, 50), 45
local HOOD = Vector3.new(0, 0.9, -5.6)
local REACH = 9

local CarDamage = {}

local model: Model? = nil
local prompt: ProximityPrompt? = nil
local hull = CarHurt.FULL
local isWet = false
local rear = 0 -- what its thrusters have taken
local isOut = false
local jammedUntil = 0
local hitAt = -math.huge

local function publish()
	if model then
		local shown = math.ceil(hull)
		if model:GetAttribute("Hull") ~= shown then
			model:SetAttribute("Hull", shown)
		end
		-- Not while it is in the river: nobody can do anything about it there.
		local isBroken = if hull <= 0 and model:GetAttribute("Sunk") ~= true then true else nil
		if model:GetAttribute("Broken") ~= isBroken then
			model:SetAttribute("Broken", isBroken)
		end
		if model:GetAttribute("ThrustOut") ~= (if isOut then true else nil) then
			model:SetAttribute("ThrustOut", if isOut then true else nil)
		end
	end
end

function CarDamage.isBroken(): boolean
	return hull <= 0
end

function CarDamage.isSmoking(): boolean
	return hull < CarHurt.SMOKES
end

local function relight()
	rear = 0
	isOut = false
end

function CarDamage.jam(seconds: number)
	jammedUntil = os.clock() + seconds
	if model then
		model:SetAttribute("Jammed", true)
	end
	task.delay(seconds, function()
		if model and os.clock() >= jammedUntil - 0.05 then
			model:SetAttribute("Jammed", nil)
		end
	end)
end

function CarDamage.hit(amount: number, at: Vector3?): number
	local rest
	local root = model and model.PrimaryPart
	if at and root and CarHurt.isRear(root.CFrame:PointToObjectSpace(at).Z) then
		rear += amount
	end
	hitAt = os.clock()
	hull, rest = CarHurt.take(hull, amount)
	isOut = isOut or rear >= CarHurt.REAR_HOLDS or hull < CarHurt.OUT_BELOW
	publish()
	return rest
end

function CarDamage.drown()
	hull = 0
	isWet = true
	isOut = true
	if prompt then
		prompt.HoldDuration = CarHurt.DRY_SECONDS
	end
	publish()
end

local function dry()
	isWet = false
	if prompt then
		prompt.HoldDuration = CarHurt.MEND_SECONDS
	end
end

local function isSunk(): boolean
	return model ~= nil and model:GetAttribute("Sunk") == true
end

-- Straight through a fence. That alone never breaks it.
function CarDamage.scrape(kind: Breaks.Kind)
	hull = Breaks.hull(hull, kind)
	publish()
end

function CarDamage.reset()
	hull = CarHurt.FULL
	relight()
	jammedUntil = 0
	if model then
		model:SetAttribute("Jammed", nil)
	end
	dry()
	publish()
end

function CarDamage.mend(amount: number)
	hull = math.min(CarHurt.FULL, hull + amount)
	if hull >= CarHurt.LIT_FROM then
		relight()
	end
	dry()
	publish()
end

local function mend(player: Player)
	local root = model and model.PrimaryPart
	local character = player.Character
	local body = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not root or not body or not body:IsA("BasePart") or not humanoid or humanoid.Health <= 0 or humanoid.SeatPart then
		return
	end
	if isSunk() or (hull >= CarHurt.MEND_BELOW and not isOut) or (body.Position - root.CFrame:PointToWorldSpace(HOOD)).Magnitude > REACH + 4 then
		return
	end
	hull = math.min(CarHurt.FULL, hull + CarHurt.MENDS)
	relight()
	dry()
	Credits.add(player, "Mend", 1)
	publish()
end

local function step(dt: number)
	local root = model and model.PrimaryPart
	if not root or not prompt then
		return
	end
	local isStill = root.AssemblyLinearVelocity.Magnitude < 4
	if isStill and os.clock() - hitAt > CarHurt.LEFT_ALONE and (hull < CarHurt.FULL or isOut) and ((root.Position - HOME) * Vector3.new(1, 0, 1)).Magnitude < HOME_REACH then
		hull = math.min(CarHurt.FULL, hull + CarHurt.AT_HOME * dt)
		if isWet then
			dry()
		end
		if hull >= CarHurt.LIT_FROM then
			relight()
		end
		publish()
	end
	local isWanted = isStill and not isSunk() and (hull < CarHurt.MEND_BELOW or isOut) and #Players:GetPlayers() > 0
	if prompt.Enabled ~= isWanted then
		prompt.Enabled = isWanted
	end
end

function CarDamage.build(car: Model)
	local root = car.PrimaryPart :: BasePart
	model = car
	local spot = Instance.new("Attachment")
	spot.Name = "Hood"
	spot.Position = HOOD
	spot.Parent = root
	local made = Instance.new("ProximityPrompt")
	made.Name = "Mend"
	made.ActionText = "Repair"
	made.ObjectText = "Car"
	made.HoldDuration = CarHurt.MEND_SECONDS
	made.MaxActivationDistance = REACH
	made.RequiresLineOfSight = false
	made.Enabled = false
	made.Parent = spot
	made.Triggered:Connect(mend)
	prompt = made
	car:GetAttributeChangedSignal("Sunk"):Connect(publish)
	CarDamage.reset()
	local left = 0
	RunService.Heartbeat:Connect(function(dt: number)
		left += dt
		if left >= 0.1 then
			step(left)
			left = 0
		end
	end)
end

return CarDamage
