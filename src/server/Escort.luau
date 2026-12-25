--!strict
-- One of the two white guards goes along with whoever asks it to, round the base, and shoots
-- at what EON has there. How it walks and shoots is Raid.luau's, the numbers are in
-- shared/RaidRules.luau (ESCORT). Asked again, or left behind, it goes back to its post.
--
--   Escort.build()   once, after Hazards.build
--
-- On the guard's model: With, the UserId it follows (client/Walkers.luau looks at them).

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local HuntNews = require(script.Parent.HuntNews)
local Raid = require(script.Parent.Raid)

local STEP = 1 / 20
local NAME = "EscortPrompt"

local Escort = {}
local hasTold = false

local function promptOf(index: number): ProximityPrompt
	local body = Raid.guardBody(index)
	local old = body:FindFirstChild(NAME)
	if old and old:IsA("ProximityPrompt") then
		return old
	end
	local new = Instance.new("ProximityPrompt")
	new.Name = NAME
	new.ObjectText = "GUARD"
	new.ActionText = "With me"
	new.HoldDuration = 0.35
	new.MaxActivationDistance = 8
	new.RequiresLineOfSight = false
	new.Enabled = false
	new.Triggered:Connect(function(player: Player)
		local with, mayAsk = Raid.escortOf(index)
		if not mayAsk or not Raid.day() then
			return
		end
		Raid.follow(index, if with then nil else player)
		if not with and not hasTold then
			hasTold = true
			HuntNews.say("The guard is with you. There is one less at the door.", "Plain")
		end
	end)
	new.Parent = body
	return new
end

local function step(dt: number)
	local isDay = Raid.day() ~= nil
	for index = 1, Raid.guardCount() do
		local prompt = promptOf(index)
		local with, mayAsk = Raid.escortOf(index)
		if with and not Players:FindFirstChild(with.Name) then
			Raid.follow(index, nil)
		end
		local action = if with then "Back to the door" else "With me"
		if prompt.ActionText ~= action then
			prompt.ActionText = action
		end
		if prompt.Enabled ~= (isDay and mayAsk) then
			prompt.Enabled = isDay and mayAsk
		end
	end
	Raid.stepEscort(dt)
end

function Escort.build()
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

return Escort
