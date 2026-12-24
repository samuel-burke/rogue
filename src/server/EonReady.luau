--!strict
-- What EON has put out there for a crew it knows (shared/Habits.luau): a block on the
-- road they always take, and a clamp on the plug they always pull first. Everything is
-- built from Parts and models that are uploaded already.
--
--   EonReady.open(parent, part, shut)   with the way to a hideout (Sortie.luau)
--   EonReady.step(...)                  every frame: which way the car goes over the
--                                       water, and whether the block has seen it
--   EonReady.rest(road)                 they came back with nothing: it starts again
--   EonReady.close(road)
--   EonReady.clamp(parent, frame, plug) on a machine that stands there. Destroy it when
--                                       another plug is out
--
-- The block is two containers across the road with an eye like the machine's on top.
-- Its lamps beat slowly, and fast once it has seen somebody.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Habits = require(ReplicatedStorage.Shared.Habits)
local MapPlan = require(ReplicatedStorage.Shared.MapPlan)
local NestRules = require(ReplicatedStorage.Shared.NestRules)
local RoadBlocks = require(ReplicatedStorage.Shared.RoadBlocks)
local Props = require(script.Parent.Props)

export type Road = {
	part: string,
	shut: Habits.Way?,
	way: Habits.Way?, -- the last water the car went over
	hasArrived: boolean,
	hasSeen: boolean,
	parent: Instance,
	block: Model?,
	lamps: { BasePart },
	light: PointLight?,
	beatAt: number,
	isLit: boolean,
}

local TOP = MapPlan.TOP
local RED = Color3.fromRGB(255, 40, 25)
local DULL = Color3.fromRGB(70, 18, 14)
local DARK = Color3.fromRGB(30, 32, 36)
local STEEL = Color3.fromRGB(120, 128, 138)
local COATS = { Color3.fromRGB(112, 74, 56), Color3.fromRGB(70, 82, 74) }
local SLOW_BEAT, FAST_BEAT = 0.8, 0.18
local ROOM = 34 -- nothing is put down on somebody

local EonReady = {}

local function part(parent: Instance, name: string, size: Vector3, at: CFrame, color: Color3, material: Enum.Material?): Part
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
	p.Material = material or Enum.Material.Metal
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local function solid(p: Part): Part
	p.CanCollide = true
	p.CanQuery = true
	return p
end

-- A model with the plain block it is bumped into by.
local function stand(parent: Instance, prop: string, at: CFrame, size: Vector3, color: Color3): Model?
	local block = solid(part(parent, prop, size, at * CFrame.new(0, size.Y / 2, 0), color))
	local model = Props.place(prop, parent, at)
	if model then
		block.Transparency = 1
	else
		block.CastShadow = true
	end
	return model
end

function EonReady.build(parent: Instance, spot: RoadBlocks.Spot): (Model, { BasePart }, PointLight)
	local model = Instance.new("Model")
	model.Name = "RoadBlock"
	-- Its own space: x across the road, the front at -Z.
	local frame = CFrame.new(spot.x, TOP, spot.z) * CFrame.Angles(0, math.rad(spot.degrees), 0)
	for index, turn in { 94, 86 } do
		local at = frame * CFrame.new((index - 1.5) * 1.4, (index - 1) * 9, (index - 1) * 0.5) * CFrame.Angles(0, math.rad(turn), 0)
		local body = Props.layer(stand(model, "Container", at, Vector3.new(9, 9, 22), COATS[index]), "Body")
		if body then
			body.Color = COATS[index]
		end
	end
	for index, x in { -7.4, 0.4, 7.8 } do
		stand(model, "Barrier", frame * CFrame.new(x, 0, -8.6 - index % 2 * 1.3) * CFrame.Angles(0, math.rad(index * 9 - 18), 0), Vector3.new(7.4, 3.6, 2), STEEL)
	end

	-- The eye, as over the machine.
	local eyeAt = frame * CFrame.new(0, RoadBlocks.TALL + 3.4, -2.4)
	part(model, "Stalk", Vector3.new(0.7, 3, 0.7), eyeAt * CFrame.new(0, -2, 0.4), DARK)
	part(model, "EyeRim", Vector3.new(3.6, 3.6, 1.2), eyeAt * CFrame.new(0, 0, 0.7), DARK)
	local eye = part(model, "Eye", Vector3.new(2.8, 2.8, 2.8), eyeAt, RED, Enum.Material.Neon)
	eye.Shape = Enum.PartType.Ball
	local light = Instance.new("PointLight")
	light.Color = RED
	light.Range = 56
	light.Brightness = 3
	light.Shadows = false
	light.Parent = eye
	-- Lamps along both edges of the front, to be seen from the fork.
	local lamps: { BasePart } = { eye }
	for _, high in { 8.7, 17.7 } do
		for _, x in { -9.6, 9.6 } do
			table.insert(lamps, part(model, "BlockLamp", Vector3.new(1.4, 0.8, 0.7), frame * CFrame.new(x, high, -5.2), RED, Enum.Material.Neon))
		end
	end
	model.Parent = parent
	return model, lamps, light
end

function EonReady.open(parent: Instance, name: string, shut: Habits.Way?): Road
	return {
		part = name,
		shut = if Config.WideMap then shut else nil,
		way = nil,
		hasArrived = false,
		hasSeen = false,
		parent = parent,
		block = nil,
		lamps = {},
		light = nil,
		beatAt = 0,
		isLit = true,
	}
end

local function beat(road: Road, clock: number)
	if clock < road.beatAt then
		return
	end
	road.beatAt = clock + (if road.hasSeen then FAST_BEAT else SLOW_BEAT)
	road.isLit = not road.isLit
	for index, lamp in road.lamps do
		if index > 1 then -- the eye never shuts
			lamp.Color = if road.isLit then RED else DULL
		end
	end
	if road.light then
		road.light.Brightness = if road.isLit then (if road.hasSeen then 6 else 3) else 1.6
	end
end

-- `isClear` says whether there is room around a spot. `isOut` once somebody has left for
-- the place, `isAcross` when the car is on its side of the water. Gives back the way the
-- car has just come over by, or the way that is shut and true when the block saw it.
function EonReady.step(road: Road, at: Vector3, isOut: boolean, isAcross: boolean, isClear: (at: Vector3, room: number) -> boolean): (Habits.Way?, boolean)
	if not Config.WideMap then
		return nil, false
	end
	local spot = if road.shut then RoadBlocks.SPOTS[road.part][road.shut] else nil
	if spot then
		if road.block then
			beat(road, os.clock())
		elseif isClear(Vector3.new(spot.x, 0, spot.z), ROOM) then
			road.block, road.lamps, road.light = EonReady.build(road.parent, spot)
		end
	end
	if not isOut then
		road.way = nil
		return nil, false
	end
	if spot and road.block and not road.hasSeen and not road.hasArrived and RoadBlocks.isSeen(spot, at.X, at.Z) then
		road.hasSeen = true
		return road.shut, true
	end
	road.way = RoadBlocks.over(at.X, at.Z) or road.way
	if isAcross and road.way and not road.hasArrived then
		road.hasArrived = true
		return road.way, false
	end
	return nil, false
end

function EonReady.rest(road: Road)
	road.way, road.hasArrived, road.hasSeen = nil, false, false
end

function EonReady.close(road: Road)
	if road.block then
		road.block:Destroy()
		road.block = nil
	end
	table.clear(road.lamps)
end

-- Two steel jaws over a plug, with a lamp. Gone as soon as another plug is out.
function EonReady.clamp(parent: Instance, frame: CFrame, plug: string): Model
	local model = Instance.new("Model")
	model.Name = "PlugClamp"
	local at = frame * CFrame.new(NestRules.PLUG_X[plug], NestRules.PLUG_HIGH, NestRules.FACE - 1.35)
	for side = -1, 1, 2 do
		part(model, "Jaw", Vector3.new(0.5, 2.9, 2.5), at * CFrame.new(side * 1.45, 0, 0), STEEL, Enum.Material.DiamondPlate)
		part(model, "JawBar", Vector3.new(3.4, 0.45, 0.45), at * CFrame.new(0, side * 0.95, -1.15), DARK)
	end
	local lamp = part(model, "ClampLamp", Vector3.new(0.7, 0.7, 0.35), at * CFrame.new(0, 0, -1.3), RED, Enum.Material.Neon)
	part(model, "ClampPlate", Vector3.new(1.3, 1.5, 0.3), at * CFrame.new(0, 0, -1.1), DARK)
	local light = Instance.new("PointLight")
	light.Color = RED
	light.Range = 9
	light.Brightness = 1.6
	light.Shadows = false
	light.Parent = lamp
	model.Parent = parent
	return model
end

return EonReady
