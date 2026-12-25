--!strict
-- One of the two white guards by the garage goes over to EON (shared/TurncoatRules.luau has
-- the rules). The guard itself, how it walks and hits, is Raid.luau's; here is when, and
-- the hand on its battery.
--
--   Turncoat.build(round)   once, after Hazards.build
--
-- On the guard's model: Turned, "Flicker" or "Red", for client/Walkers.luau.
-- In Studio, on Workspace: HuntTurn = true begins one now.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Rules = require(ReplicatedStorage.Shared.TurncoatRules)
local HuntNews = require(script.Parent.HuntNews)
local Raid = require(script.Parent.Raid)

local STEP = 1 / 20

local Turncoat = {}

local random = Random.new()
local state: Rules.State? = nil
local which: number? = nil -- of Raid's guards
local battery: Attachment? = nil -- with the prompt in it

local function rootOf(player: Player): BasePart?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if humanoid and humanoid.Health > 0 and root and root:IsA("BasePart") then root else nil
end

local function isSomebodyHome(): boolean
	for _, player in Players:GetPlayers() do
		local root = rootOf(player)
		if root and (root.Position - Rules.MIDDLE).Magnitude < Rules.NEAR_HOME then
			return true
		end
	end
	return false
end

local function putAway()
	if battery then
		battery:Destroy()
		battery = nil
	end
end

local function pull(player: Player)
	local current, index = state, which
	local root = rootOf(player)
	if not current or not index or not root then
		return
	end
	local at, look = Raid.guardAt(index)
	if not Rules.mayPull(current.mood, at, look, root.Position) then
		return
	end
	putAway()
	current.mood = "Home"
	Raid.giveBack(index, player)
	HuntNews.say("The guard is ours again. EON will not get into that one twice.", "Good")
end

local function offer(index: number)
	putAway()
	local new = Instance.new("ProximityPrompt")
	new.Name = "BatteryPrompt"
	new.ActionText = "Pull"
	new.ObjectText = "BATTERY"
	new.HoldDuration = Rules.HOLD
	new.MaxActivationDistance = Rules.REACH
	new.RequiresLineOfSight = false
	local spot = Instance.new("Attachment")
	spot.Name = "Battery"
	spot.CFrame = CFrame.new(0, -0.6, 1.5) -- on its back
	spot.Parent = Raid.guardBody(index)
	new.Parent = spot
	new.Triggered:Connect(pull)
	battery = spot
end

local function step(dt: number)
	local round = Raid.day()
	if not round then
		if state then
			state, which = nil, nil
			putAway()
			Raid.resetGuards()
		end
		return
	end
	local current = state
	if not current or current.day ~= round then
		putAway()
		Raid.resetGuards()
		current = Rules.new(round, random:NextNumber())
		state, which = current, nil
	end
	assert(current)
	if RunService:IsStudio() and Workspace:GetAttribute("HuntTurn") == true and current.mood == "Quiet" then
		Workspace:SetAttribute("HuntTurn", nil)
		current.left, current.times = 0, 0
	end
	local free = if current.mood == "Quiet" and current.left <= dt then Raid.freeGuards() else {}
	local what = Rules.step(current, dt, #free > 0 and isSomebodyHome())
	if what == "Flicker" then
		local index = free[random:NextInteger(1, #free)]
		which = index
		Raid.flicker(index)
		offer(index)
		HuntNews.say("One of our guards by the garage does not answer.", "Bad")
	elseif what == "Turn" and which then
		if Raid.turnGuard(which, #Players:GetPlayers(), current.day >= Rules.GUN_FROM) then
			HuntNews.say("EON has the guard.", "Bad")
		else
			putAway()
			Rules.over(current, random:NextNumber())
		end
	end
	if which and (current.mood == "Turned" or current.mood == "Home") then
		local how = Raid.stepGuard(which, dt)
		if how == "Gone" then
			HuntNews.say("The guard is down, and will not get up today.", "Plain")
		end
		if how then
			putAway()
			which = nil
			Rules.over(current, random:NextNumber())
		end
	end
end

function Turncoat.build(_round: Instance)
	local left = 0
	RunService.Heartbeat:Connect(function(dt: number)
		left += dt
		if left >= STEP then
			local passed = math.min(left, 0.2)
			left = 0
			step(passed)
		end
	end)
end

return Turncoat
