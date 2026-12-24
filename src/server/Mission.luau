--!strict
-- What Sneak.luau, HoldOut.luau and Convoy.luau have in common: what they are given
-- by a strike (Sortie.luau), what they give back, and how they build things. The rules
-- of all three are in shared/Hideouts.luau.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Hideouts = require(ReplicatedStorage.Shared.Hideouts)
local MapPlan = require(ReplicatedStorage.Shared.MapPlan)
local Nest = require(script.Parent.Nest)

-- The strike, for a mission.
export type Strike = {
	folder: Instance, -- to build in
	swarm: Instance, -- what is not in the way of a shot or a look
	car: () -> BasePart,
	crew: () -> number,
	level: number, -- 0 to 3, how ready the place is (HuntDay.place)
	shut: string?, -- the way over the water that EON has blocked, "JUMP" or "ROUND"
	nest: () -> Nest.Nest,
	move: (place: MapPlan.Place) -> (), -- the machine stands there now
	guards: () -> number, -- what the day posts at a machine
	allowed: () -> number, -- plugs that may be pulled this time
	chase: () -> (), -- one more drone after the car
	chasers: () -> number,
	callOff: () -> (), -- those are gone
	charge: (at: Vector3) -> (),
	near: () -> (), -- the car's tank fills
	tell: (what: string, at: Vector3?) -> (), -- to every screen
	say: (text: string, tone: string) -> (),
	gone: () -> (), -- it got away
}
export type Now = {
	people: { Nest.Person }, -- out there and on foot
	riders: { Vector3 }, -- and in the car
	isThere: boolean, -- somebody is past the trench
}
export type Mission = {
	leave: () -> (), -- somebody has driven out
	step: (dt: number, now: Now) -> (),
	mayPull: (pulled: number) -> boolean,
	posted: (more: number, isSeen: boolean) -> (), -- it knew they would come this way (HuntDay.road). `guards` counts them already
	isQuiet: () -> boolean, -- the guards that are up do not know
	called: (count: number) -> boolean, -- the machine wants guards while it fights for a plug. True: it has none to call
	pulled: (count: number) -> (), -- one more plug is out. More guards are its business
	cut: () -> (), -- the core has been lifted
	headStart: () -> number, -- seconds before anything follows it home
	downed: () -> (), -- a drone that was after the car is shot
	help: () -> boolean, -- one less of its own. False if there was none
	wake: () -> boolean, -- and one more
	calm: () -> (), -- they came back with nothing: as it was
	view: () -> Hideouts.View,
	close: () -> (),
}

local Mission = {}

function Mission.part(parent: Instance, name: string, size: Vector3, at: CFrame, color: Color3, material: Enum.Material?): Part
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

function Mission.solid(p: Part): Part
	p.CanCollide = true
	p.CanQuery = true
	return p
end

function Mission.light(parent: Instance, color: Color3, range: number, brightness: number): PointLight
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = range
	light.Brightness = brightness
	light.Shadows = false
	light.Parent = parent
	return light
end

-- Sparks where something breaks, for a moment.
function Mission.sparks(target: BasePart, seconds: number)
	local spark = Instance.new("ParticleEmitter")
	spark.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	spark.Rate = 110
	spark.Lifetime = NumberRange.new(0.25, 0.7)
	spark.Speed = NumberRange.new(9, 22)
	spark.SpreadAngle = Vector2.new(80, 80)
	spark.Acceleration = Vector3.new(0, -50, 0)
	spark.Size = NumberSequence.new(0.4, 0)
	spark.LightEmission = 1
	spark.Color = ColorSequence.new(Color3.fromRGB(255, 240, 210), Color3.fromRGB(255, 140, 50))
	spark.Parent = target
	task.delay(seconds, function()
		spark.Enabled = false
		task.wait(1)
		spark:Destroy()
	end)
end

function Mission.smoke(target: BasePart): ParticleEmitter
	local smoke = Instance.new("ParticleEmitter")
	smoke.Texture = "rbxasset://textures/particles/smoke_main.dds"
	smoke.Rate = 12
	smoke.Lifetime = NumberRange.new(1.5, 2.6)
	smoke.Speed = NumberRange.new(3, 6)
	smoke.Size = NumberSequence.new(1.5, 6)
	smoke.Transparency = NumberSequence.new(0.45, 1)
	smoke.Color = ColorSequence.new(Color3.fromRGB(45, 44, 46))
	smoke.Parent = target
	return smoke
end

return Mission
