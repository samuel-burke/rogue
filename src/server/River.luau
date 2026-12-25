--!strict
-- What happens to whoever falls into the water of the wide map. Nobody is moved: the
-- rules, the numbers and where everything stands are in shared/River.luau.
--
--   River.build(folder)     the ladders, two next to each other, each with a warm lamp
--   River.step(dt, wet)     every frame: the cold, and the car and the truck in it
--   River.isIn(at)          whether somebody whose middle is there is in the water
--   River.shore(at, bank)   where to put something down, on the bank behind the nearest
--                           ladder
--
-- A car that goes in sinks (Sinking.luau). Its people are out after two seconds, in the
-- water, and it is washed up on the bank where the first of them climbs out. On foot
-- both banks can be reached from everywhere, so nobody is ever cut off from it.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HidePlaces = require(ReplicatedStorage.Shared.HidePlaces)
local MapPlan = require(ReplicatedStorage.Shared.MapPlan)
local Props = require(script.Parent.Props)
local Shared = require(ReplicatedStorage.Shared.River)

type Bank = HidePlaces.Bank
type Rider = { player: Player, character: Model?, bank: Bank?, at: Vector3, climbedAt: number, isGone: boolean }
type Plunge = { at: number, from: Bank, riders: { Rider }, spot: Vector3 }
-- Something that drives. Kept by whoever owns it (Sortie.luau).
export type Vehicle = {
	root: () -> BasePart?,
	level: number, -- under this it is in
	seated: () -> { Player },
	sink: () -> (),
	isSunk: () -> boolean, -- not any more: it was fetched home in the meantime
	wash: (at: CFrame, isAnybodyLeft: boolean) -> (),
	onIn: (riders: { Player }) -> (),
	isFree: (at: Vector3) -> boolean,
	plunge: Plunge?,
	dryAt: Vector3?, -- where it last was on land
}

local TOP = MapPlan.TOP
local STEEL = Color3.fromRGB(104, 109, 113)
local DARK = Color3.fromRGB(52, 56, 62)
local WARM = Color3.fromRGB(255, 205, 130)

local River = {}

-- THE LADDERS --------------------------------------------------------------------------

local function part(parent: Instance, name: string, size: Vector3, at: CFrame, color: Color3, material: Enum.Material): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Size = size
	p.CFrame = at
	p.Color = color
	p.Material = material
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local function solid(p: Part)
	p.CanCollide = true
	p.CanQuery = true
end

function River.build(folder: Instance)
	local all = Instance.new("Folder")
	all.Name = "Shore"
	all.Parent = folder
	-- As the ladders of the hideouts (Country.luau), down to the bed.
	local tall = math.ceil((Shared.LADDER_TOP - Shared.FLOOR) / 2) * 2
	for _, ladder in Shared.LADDERS do
		-- Its own space: on the edge at ground height, -Z out over the water.
		local edge = Vector3.new(ladder.x, TOP, ladder.z)
		local at = CFrame.lookAt(edge, edge + Vector3.new(ladder.outX, 0, ladder.outZ))
		local reach = ladder.reach
		-- The wall is one stud thick, inside the edge.
		local out = if reach > 0 then reach + 1 else 2
		for side = -1, 1, 2 do
			local p = Instance.new("TrussPart")
			p.Name = "Ladder"
			p.Anchored = true
			p.CastShadow = false
			p.Size = Vector3.new(2, tall, 2)
			p.CFrame = at * CFrame.new(side, Shared.LADDER_TOP - tall / 2, -out)
			p.Color = STEEL
			p.Material = Enum.Material.Metal
			p.Parent = all
		end
		if reach > 0 then
			local jetty = part(all, "Jetty", Vector3.new(5, 0.6, reach), at * CFrame.new(0, -0.3, -reach / 2), DARK, Enum.Material.DiamondPlate)
			solid(jetty)
			local blocks: { BasePart } = { jetty }
			for side = -1, 1, 2 do
				table.insert(blocks, part(all, "JettyPost", Vector3.new(0.8, -Shared.FLOOR - 0.6, 0.8), at * CFrame.new(side * 2, Shared.FLOOR / 2 - 0.3, -reach + 1), DARK, Enum.Material.CorrodedMetal))
			end
			local model = Props.place("Jetty", all, at)
			if model then
				Props.stretch(model, at, Vector3.new(1, 1, reach / 17))
				Props.hide(blocks)
			end
		end
		-- Beside the head of it, high enough to be seen from down there.
		local foot = at * CFrame.new(3, 0, if reach > 0 then -reach + 0.6 else 0.6)
		if not Props.place("ShoreLamp", all, foot) then
			part(all, "ShorePost", Vector3.new(0.3, 5, 0.3), foot * CFrame.new(0, 2.5, 0), DARK, Enum.Material.Metal)
		end
		local lamp = part(all, "ShoreLamp", Vector3.new(0.7, 0.9, 0.7), foot * CFrame.new(0, 5.3, 0), WARM, Enum.Material.Neon)
		local light = Instance.new("PointLight")
		light.Color = WARM
		light.Range = 20
		light.Brightness = 1.2
		light.Shadows = false
		light.Parent = lamp
	end
end

-- WHERE ----------------------------------------------------------------------------------

function River.isIn(at: Vector3): boolean
	return at.Y < Shared.IN and MapPlan.isWater(at.X, at.Z)
end

function River.shore(at: Vector3, bank: Bank?): Vector3
	local ladder = Shared.nearest(at.X, at.Z, bank)
	local x, z = Shared.top(ladder)
	return Vector3.new(x, TOP, z)
end

-- THE COLD ----------------------------------------------------------------------------------

type Cold = { character: Model, cold: number, owed: number, hurtAt: number }
local colds: { [Player]: Cold } = {}

local function living(player: Player): (BasePart?, Humanoid?)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if player.Parent and humanoid and humanoid.Health > 0 and root and root:IsA("BasePart") then
		return root, humanoid
	end
	return nil, nil
end

local function stepCold(dt: number)
	local clock = os.clock()
	for player in colds do
		if not player.Parent then
			colds[player] = nil
		end
	end
	for _, player in Players:GetPlayers() do
		local root, humanoid = living(player)
		if not root or not humanoid then
			colds[player] = nil
			continue
		end
		local isIn = humanoid.SeatPart == nil and River.isIn(root.Position)
		local cold = colds[player]
		if not cold or cold.character ~= player.Character then
			if not isIn then
				colds[player] = nil
				continue
			end
			cold = { character = player.Character :: Model, cold = 0, owed = 0, hurtAt = 0 }
			colds[player] = cold
		end
		local hurts
		cold.cold, hurts = Shared.chill(cold.cold, isIn, dt)
		cold.owed += hurts
		-- Once a second, so that each one is felt.
		if cold.owed > 0 and clock - cold.hurtAt >= 1 then
			cold.hurtAt = clock
			humanoid:TakeDamage(cold.owed)
			cold.owed = 0
		end
		if cold.cold <= 0 and not isIn then
			colds[player] = nil
		end
	end
end

-- WHAT DRIVES ------------------------------------------------------------------------------------

local function stepVehicle(vehicle: Vehicle)
	local root = vehicle.root()
	if not root then
		return
	end
	local clock = os.clock()
	local at = root.Position
	if vehicle.plunge and not vehicle.isSunk() then
		vehicle.plunge = nil
	end
	local plunge = vehicle.plunge
	if not plunge then
		if not MapPlan.isWater(at.X, at.Z) then
			vehicle.dryAt = at
		elseif at.Y < vehicle.level then
			local dry = vehicle.dryAt or at
			local riders: { Rider } = {}
			local seated = vehicle.seated()
			for _, player in seated do
				table.insert(riders, { player = player, character = player.Character, bank = nil, at = at, climbedAt = math.huge, isGone = false })
			end
			vehicle.plunge = { at = clock, from = HidePlaces.bank(dry.X, dry.Z), riders = riders, spot = at }
			vehicle.sink()
			vehicle.onIn(seated)
		end
		return
	end

	local first: Rider? = nil
	local rules: { Shared.Rider } = {}
	for _, rider in plunge.riders do
		local body = living(rider.player)
		rider.isGone = rider.isGone or body == nil or rider.player.Character ~= rider.character
		if body and not rider.isGone and rider.bank == nil and body.Position.Y > Shared.OUT then
			rider.bank = HidePlaces.bank(body.Position.X, body.Position.Z)
			rider.at = body.Position
			rider.climbedAt = clock
		end
		if not rider.isGone and rider.bank and (not first or rider.climbedAt < first.climbedAt) then
			first = rider
		end
		table.insert(rules, { bank = rider.bank, isGone = rider.isGone })
	end
	local bank = Shared.decide(clock - plunge.at, rules, if first then first.bank else nil, plunge.from)
	if not bank then
		return
	end
	local by = if first then first.at else plunge.spot
	local spot = Shared.washUp(bank, by.X, by.Z, function(one)
		return vehicle.isFree(Vector3.new(one.x, TOP, one.z))
	end)
	vehicle.plunge = nil
	local place = Vector3.new(spot.x, TOP, spot.z)
	vehicle.dryAt = place
	vehicle.wash(CFrame.lookAt(place, place + Vector3.new(spot.wayX, 0, spot.wayZ)), first ~= nil)
end

function River.step(dt: number, vehicles: { Vehicle })
	stepCold(dt)
	for _, vehicle in vehicles do
		stepVehicle(vehicle)
	end
end

return River
