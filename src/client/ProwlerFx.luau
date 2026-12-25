--!strict
-- While something is in the dark hall (server/Prowler.luau): the server hears where this
-- player's flashlight points, and the first time the light finds it there is a sound.
--
--   ProwlerFx.start(round)

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Rules = require(ReplicatedStorage.Shared.ProwlRules)
local Foley = require(script.Parent.Foley)

local ProwlerFx = {}

local EVERY = 0.1
local FOUND_AGAIN = 6 -- seconds out of the light until it is a fright once more

function ProwlerFx.start(round: Instance)
	local remote = round:WaitForChild("Beam") :: UnreliableRemoteEvent
	local player = Players.LocalPlayer
	local waits = 0
	local seenAt: { [Instance]: number } = {}
	RunService.Heartbeat:Connect(function(dt: number)
		local ends = round:GetAttribute("Prowl")
		if type(ends) ~= "number" or ends < Workspace:GetServerTimeNow() or player:GetAttribute("InHand") ~= "Flashlight" then
			return
		end
		waits -= dt
		local camera = Workspace.CurrentCamera
		if waits > 0 or not camera then
			return
		end
		waits = EVERY
		local way = camera.CFrame.LookVector
		remote:FireServer(way)
		for _, model in CollectionService:GetTagged("Walker") do
			local body = if model:GetAttribute("Prowls") then model:FindFirstChild("Body") else nil
			if body and body:IsA("BasePart") and Rules.isLit(camera.CFrame.Position, way, body.Position) then
				if os.clock() - (seenAt[model] or -100) > FOUND_AGAIN then
					Foley.at("HeliSeen", body.Position)
				end
				seenAt[model] = os.clock()
			end
		end
	end)
end

return ProwlerFx
