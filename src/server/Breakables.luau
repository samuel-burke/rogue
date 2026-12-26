--!strict
-- Things the car goes straight through (the rules are in shared/Breaks.luau).
--
--   Breakables.build(roots, car)    once, after everything that stands there is built
--   Breakables.reset()              all of it stands again
--
-- Each becomes one Model tagged "Breaks", with the block that is bumped into as its
-- PrimaryPart and Kind on it. The client that drives sees it coming, goes through at once
-- and says so ("Smash"); every client throws the pieces (client/Breaking.luau).

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Breaks = require(ReplicatedStorage.Shared.Breaks)
local CarDamage = require(script.Parent.CarDamage)
local VehicleHull = require(script.Parent.VehicleHull)

local SECTION = 8
local REACH = 45 -- from the car, with the way a message takes
local GONE_AFTER = 1 -- by then every client has its pieces

local Breakables = {}

type Down = { model: Model, parent: Instance, at: Vector3, since: number, isAway: boolean }
local down: { Down } = {}
local lit: { [Light]: boolean } = {}
local remote: RemoteEvent

local function inside(block: BasePart, at: Vector3, margin: number): boolean
	local way = block.CFrame:PointToObjectSpace(at)
	-- A trunk lies on its side: whichever axis is up may go on for as far as it likes.
	local half = block.Size / 2 + Vector3.one * margin
	local up = block.CFrame:VectorToObjectSpace(Vector3.yAxis)
	local isTallX, isTallY = math.abs(up.X) > 0.7, math.abs(up.Y) > 0.7
	return (isTallX or math.abs(way.X) <= half.X) and (isTallY or math.abs(way.Y) <= half.Y) and (isTallX or isTallY or math.abs(way.Z) <= half.Z) and (not (isTallX or isTallY) or math.abs(way.Z) <= half.Z)
end

local function group(kind: string, block: BasePart, items: { Instance })
	local model = Instance.new("Model")
	model.Name = "Break" .. kind
	model:SetAttribute("Kind", kind)
	model.Parent = block.Parent
	block.Parent = model
	model.PrimaryPart = block
	for _, item in items do
		item.Parent = model
	end
	CollectionService:AddTag(model, "Breaks")
end

local function block(name: string, parent: Instance, at: CFrame, size: Vector3, isSolid: boolean): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = isSolid
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Transparency = 1
	p.Size = size
	p.CFrame = at
	p.Parent = parent
	return p
end

-- One long wall to bump into becomes one for each length of the fence.
local function splitFence(wall: BasePart, props: { Model })
	local parent = wall.Parent :: Instance
	local found = 0
	for _, prop in props do
		local middle = prop:GetBoundingBox()
		local way = wall.CFrame:PointToObjectSpace(middle.Position)
		if math.abs(way.X) <= wall.Size.X / 2 and math.abs(way.Z) < 1.5 and prop.Parent == parent then
			found += 1
			group("Fence", block("FencePiece", parent, wall.CFrame * CFrame.new(way.X, 0, 0), Vector3.new(SECTION, wall.Size.Y, wall.Size.Z), true), { prop })
		end
	end
	if found > 0 then
		wall:Destroy()
	end
end

local function dress(root: Instance)
	local blocks: { BasePart } = {}
	local props: { Model } = {}
	local signs: { BasePart } = {}
	local loose: { { item: Instance, at: Vector3 } } = {}
	for _, item in root:GetDescendants() do
		if item:IsA("Model") then
			if item.Name == "FenceSectionProp" then
				table.insert(props, item)
			elseif item.Name:sub(-4) == "Prop" then
				local middle = item:GetBoundingBox()
				if Breaks.LOOSE[item.Name] then
					local at, size = item:GetBoundingBox()
					group(Breaks.LOOSE[item.Name], block("LoosePiece", item.Parent :: Instance, at, size, false), { item })
				else
					table.insert(loose, { item = item, at = middle.Position })
				end
			end
		elseif item:IsA("BasePart") then
			if Breaks.BLOCKS[item.Name] and item.CanCollide then
				table.insert(blocks, item)
			elseif item.Name == "RoadSign" then
				table.insert(signs, item)
			elseif not item.CanCollide and item.Parent and not (item.Parent :: Instance):IsA("Model") then
				table.insert(loose, { item = item, at = item.Position })
			end
		end
	end
	local used: { [Instance]: boolean } = {}
	local function around(p: BasePart, margin: number, only: ((Instance) -> boolean)?): { Instance }
		local list: { Instance } = {}
		for _, entry in loose do
			if not used[entry.item] and entry.item.Parent == p.Parent and (not only or only(entry.item)) and inside(p, entry.at, margin) then
				used[entry.item] = true
				table.insert(list, entry.item)
			end
		end
		return list
	end
	for index, p in blocks do
		local kind = Breaks.BLOCKS[p.Name]
		if kind == "Fence" then
			splitFence(p, props)
		else
			local list = around(p, Breaks.KINDS[kind].reach or 1, if kind == "Tree" or kind == "Car" then nil else function(item: Instance)
				return item.Name ~= "Kerb" and item.Name ~= "Drain"
			end)
			if p.Name == "CarBody" then
				local cabin = (p.Parent :: Instance):GetChildren()
				for _, other in cabin do
					if other.Name == "CarCabin" and other:IsA("BasePart") and (other.Position - p.Position).Magnitude < 4 then
						table.insert(list, other)
					end
				end
			end
			group(kind, p, list)
		end
		if index % 40 == 0 then
			task.wait()
		end
	end
	for _, board in signs do
		local size = Vector3.new(board.Size.X, board.Position.Y + board.Size.Y / 2, 1)
		local p = block("SignPiece", board.Parent :: Instance, board.CFrame.Rotation + Vector3.new(board.Position.X, size.Y / 2, board.Position.Z), size, false)
		local list: { Instance } = { board }
		for _, post in around(p, 0.6, function(item: Instance)
			return item.Name == "SignPost"
		end) do
			table.insert(list, post)
		end
		group("Sign", p, list)
	end
end

local function fall(model: Model, velocity: Vector3)
	local p = model.PrimaryPart :: BasePart
	p.CanCollide = false
	for _, item in model:GetDescendants() do
		if item:IsA("BasePart") then
			if item.CanCollide then
				item.CanCollide = false
				item:SetAttribute("WasSolid", true)
			end
		elseif item:IsA("Light") and item.Enabled then
			item.Enabled = false
			lit[item] = true
		end
	end
	p:SetAttribute("WasSolid", if p.Name == "SignPiece" or p.Name == "LoosePiece" then nil else true)
	model:SetAttribute("Down", true)
	table.insert(down, { model = model, parent = model.Parent :: Instance, at = p.Position, since = os.clock(), isAway = false })
	remote:FireAllClients(model, velocity)
end

local function stand(entry: Down)
	for _, item in entry.model:GetDescendants() do
		if item:IsA("BasePart") and item:GetAttribute("WasSolid") then
			item.CanCollide = true
			item:SetAttribute("WasSolid", nil)
		elseif item:IsA("Light") and lit[item] then
			item.Enabled = true
			lit[item] = nil
		end
	end
	entry.model:SetAttribute("Down", nil)
	entry.model.Parent = entry.parent
end

function Breakables.reset()
	for _, entry in down do
		stand(entry)
	end
	table.clear(down)
end

local function isSomebodyNear(at: Vector3): boolean
	for _, player in Players:GetPlayers() do
		local root = player.Character and player.Character.PrimaryPart
		if root and (root.Position - at).Magnitude < Breaks.CLEAR then
			return true
		end
	end
	return false
end

local function step()
	local clock = os.clock()
	for index = #down, 1, -1 do
		local entry = down[index]
		if not entry.isAway and clock - entry.since > GONE_AFTER then
			entry.isAway = true
			entry.model.Parent = nil -- `down` still has it
		elseif clock - entry.since > Breaks.BACK and not isSomebodyNear(entry.at) then
			table.remove(down, index)
			stand(entry)
		end
	end
end

function Breakables.build(roots: { Instance }, car: Model)
	remote = Instance.new("RemoteEvent")
	remote.Name = "Smash"
	remote.Parent = ReplicatedStorage
	remote.OnServerEvent:Connect(function(player: Player, model: unknown)
		if typeof(model) ~= "Instance" or not model:IsA("Model") or not CollectionService:HasTag(model, "Breaks") or model:GetAttribute("Down") then
			return
		end
		local root, p = car.PrimaryPart, model.PrimaryPart
		local isOurs = car:GetAttribute("DriverId") == player.UserId
		local driven: Instance = car
		if not isOurs then
			root = nil
			for _, tag in { "TownCar", "ArmyTruck" } do
				for _, other in CollectionService:GetTagged(tag) do
					if other:GetAttribute("Seat1") == player.UserId then
						root = (other :: Model).PrimaryPart
						driven = other
					end
				end
			end
		end
		if not root or not p then
			return
		end
		if (root.Position - p.Position).Magnitude > REACH + p.Size.Magnitude / 2 then
			return
		end
		local kind = Breaks.KINDS[model:GetAttribute("Kind") :: string]
		fall(model, root.AssemblyLinearVelocity)
		if isOurs then
			CarDamage.scrape(kind)
		else
			VehicleHull.scrape(driven, kind)
		end
	end)
	for _, root in roots do
		dress(root)
	end
	local left = 0
	RunService.Heartbeat:Connect(function(dt: number)
		left += dt
		if left > 0.5 then
			left = 0
			step()
		end
	end)
end

return Breakables
