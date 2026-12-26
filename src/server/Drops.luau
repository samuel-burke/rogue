--!strict
-- What felled machines leave lying (shared/DropRules.luau).
--
--   Drops.fell(at)      somebody has felled one there
--   Drops.isOn(kind)    whether that still works now
--   Drops.step()        every step of the day: who is standing on one
--   Drops.clear()
--   Drops.build(round, room, onPatch)
--
-- Each is a Model with the tag Drop and the attributes Kind and Till (server time). The
-- attribute DropTaken on the round is where the last one was taken, DropKind what it was.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Rules = require(ReplicatedStorage.Shared.DropRules)
local HuntNews = require(script.Parent.HuntNews)
local Props = require(script.Parent.Props)

type Drop = { kind: Rules.Kind, at: Vector3, till: number, model: Model }

local Drops = {}

local round: Instance
local folder: Folder
local patch: () -> ()
local random = Random.new()
local luck = Rules.new()
local lying: { Drop } = {}
local till: { [string]: number } = {}

local function put(kind: Rules.Kind, at: Vector3)
	local model = Instance.new("Model")
	model.Name = "Drop"
	local spot = Instance.new("Part")
	spot.Name = "Spot"
	spot.Anchored, spot.CanCollide, spot.CanQuery, spot.CanTouch = true, false, false, false
	spot.Transparency = 1
	spot.Size = Vector3.one
	spot.CFrame = CFrame.new(at + Vector3.new(0, 0.9, 0)) * CFrame.Angles(0, random:NextNumber(0, 6), 0)
	spot.Parent = model
	model.PrimaryPart = spot
	local shown = Props.place(Rules.PROPS[kind], model, spot.CFrame)
	if shown then
		-- Lying on the ground, whatever its own middle is.
		local box, size = shown:GetBoundingBox()
		local by = Vector3.new(at.X, at.Y + size.Y / 2 + 0.05, at.Z) - box.Position
		for _, mesh in shown:GetDescendants() do
			if mesh:IsA("BasePart") then
				mesh.CFrame += by
				mesh.CanCollide, mesh.CanQuery = false, false
			end
		end
	end
	model:SetAttribute("Kind", kind)
	model:SetAttribute("Till", Workspace:GetServerTimeNow() + Rules.LIES)
	model:AddTag("Drop")
	model.Parent = folder
	table.insert(lying, { kind = kind, at = at, till = os.clock() + Rules.LIES, model = model })
end

function Drops.fell(at: Vector3)
	if not folder then
		return
	end
	local kind = Rules.roll(luck, random:NextNumber(), random:NextNumber(), #lying)
	if kind then
		put(kind, at)
	end
end

function Drops.isOn(kind: Rules.Kind): boolean
	return (till[kind] or 0) > os.clock()
end

local function take(drop: Drop)
	till[drop.kind] = os.clock() + Rules.SECONDS[drop.kind]
	if drop.kind == "Patch" then
		patch()
	end
	round:SetAttribute("DropKind", drop.kind)
	round:SetAttribute("DropTaken", drop.at)
	HuntNews.say(Rules.SAYS[drop.kind], "Good")
end

function Drops.step()
	local clock = os.clock()
	for index = #lying, 1, -1 do
		local drop = lying[index]
		local isTaken = false
		for _, player in Players:GetPlayers() do
			local character = player.Character
			local root = character and character:FindFirstChild("HumanoidRootPart")
			local humanoid = character and character:FindFirstChildOfClass("Humanoid")
			if root and root:IsA("BasePart") and humanoid and humanoid.Health > 0 and (root.Position - drop.at).Magnitude < Rules.REACH then
				isTaken = true
				break
			end
		end
		if isTaken or clock >= drop.till then
			table.remove(lying, index)
			drop.model:Destroy()
			if isTaken then
				take(drop)
			end
		end
	end
end

function Drops.clear()
	for _, drop in lying do
		drop.model:Destroy()
	end
	table.clear(lying)
	table.clear(till)
end

function Drops.build(newRound: Instance, room: Instance, onPatch: () -> ())
	round, patch = newRound, onPatch
	folder = Instance.new("Folder")
	folder.Name = "Drops"
	folder.Parent = room
end

return Drops
