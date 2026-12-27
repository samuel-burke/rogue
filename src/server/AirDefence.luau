--!strict
-- What the drones on AVIATION's scope are out in the world (client/MiniGames/Radar.luau).
--
--   Won    the gun on the roof brings a real one down. The one behind the car, if
--          somebody is out on a strike with one on their tail. Else the bomber or the
--          spy at the base. Else one far out, that falls burning behind the hills
--   Lost   one has got through: a bomber comes for the base, if one may come now
--
-- AirDefence.setup(round, room)   once
-- AirDefence.won(day, site)       an alarm was beaten, at any console
-- AirDefence.lost(day, site)      or it was not
--
-- Shared, on the round: AirShot, what the gun fires at (client/AirFx.luau draws it).
-- On the model of the drone that is meant: AirShot, the same number.

local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local FireLook = require(ReplicatedStorage.Shared.FireLook)
local AirShots = require(ReplicatedStorage.Shared.AirShots)
local HuntDay = require(ReplicatedStorage.Shared.HuntDay)
local Drones = require(script.Parent.Drones)
local Hazards = require(script.Parent.Hazards)
local HuntNews = require(script.Parent.HuntNews)
local Kit = require(script.Parent.DecorKit)
local Props = require(script.Parent.Props)
local Sortie = require(script.Parent.Sortie)

local SITE = "AVIATION"

local AirDefence = {}

local round: Instance
local random = Random.new()
local number = 0
local lastFall = 0

local function fire(to: Vector3, seconds: number, what: string, fall: number?)
	number += 1
	local clock = Workspace:GetServerTimeNow()
	round:SetAttribute("AirShot", HttpService:JSONEncode({
		n = number,
		what = what,
		x = math.round(to.X),
		y = math.round(to.Y),
		z = math.round(to.Z),
		at = clock,
		lands = clock + seconds,
		fall = fall,
	}))
end

-- It burns all the way down.
local function burn(body: BasePart)
	local flames = Instance.new("ParticleEmitter")
	flames.Name = "Burning"
	flames.Texture = "rbxasset://textures/particles/fire_main.dds"
	flames.Rate = 45
	flames.Lifetime = NumberRange.new(0.4, 0.9)
	flames.Speed = NumberRange.new(1, 4)
	flames.SpreadAngle = Vector2.new(40, 40)
	flames.Size = NumberSequence.new(2.6, 0.4)
	flames.Transparency = NumberSequence.new(0.1, 1)
	flames.Color = ColorSequence.new(Color3.fromRGB(255, 200, 100), Color3.fromRGB(225, 60, 16))
	flames.LightEmission = 0.8
	FireLook.dress(flames, "Rolling", 1.3)
	flames.Parent = body
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 130, 50)
	light.Range = 22
	light.Brightness = 3
	light.Shadows = false
	light.Parent = body
end

-- `fell` brings it down, and gives back its body if it was still up by then.
local function shootAt(model: Model, fell: (model: Model) -> BasePart?)
	local body = model.PrimaryPart
	if not body then
		return
	end
	local seconds = AirShots.seconds((body.Position - AirShots.PIVOT).Magnitude)
	fire(body.Position, seconds, tostring(model:GetAttribute("Kind") or "Drone"))
	model:SetAttribute("AirShot", number)
	task.delay(seconds, function()
		local wreck = fell(model)
		if wreck then
			burn(wreck)
		end
	end)
end

function AirDefence.won(day: HuntDay.Day, site: string)
	if site ~= SITE then
		return
	end
	local chaser = if day.stage == "Strike" then Sortie.mark() else nil
	if chaser then
		shootAt(chaser, Sortie.fell)
		return
	end
	local drone = Drones.mark()
	if drone then
		shootAt(drone, Drones.fell)
		return
	end
	-- Not the same hills twice in a row.
	lastFall = (lastFall + random:NextInteger(1, #AirShots.FALLS - 1) - 1) % #AirShots.FALLS + 1
	local from = AirShots.FALLS[lastFall].from
	fire(from, AirShots.seconds((from - AirShots.PIVOT).Magnitude), "Far", lastFall)
end

function AirDefence.lost(day: HuntDay.Day, site: string)
	-- With its eyes gone EON has no bombers, and one at a time is enough. Nor is one
	-- any use over a base with nobody in it.
	if site ~= SITE or day.hasBomber or day.stage == "Over" or day.base <= 0 or not HuntDay.has(day, "RADAR") or Sortie.isOutAlone() then
		return
	end
	if Hazards.force("Bomber") then
		day.hasBomber = true
		HuntNews.say("One of its drones got through. It is coming for the base.", "Bad")
	end
end

-- Two barrels in a head that tips, in a fork that turns. Each client turns them
-- (AirFx.luau). The model of it is in assets/air: the blocks that can be bumped into stay
-- under it, unseen.
local BARRELS = 0.5 -- how far each is from the middle
local function build(room: Instance)
	local model = Instance.new("Model")
	model.Name = "RoofGun"
	local at, pivot = AirShots.MOUNT, AirShots.PIVOT
	local base = Kit.metal(Kit.solid(Kit.box(model, "GunBase", at.X, at.Y + 0.4, at.Z, 4.4, 0.8, 4.4, Kit.DARK)))
	local post = Kit.metal(Kit.solid(Kit.box(model, "GunPost", at.X, at.Y + 2.2, at.Z, 1.6, 3, 1.6, Kit.TRIM)))
	-- It looks out over the yard, and a little up.
	local ahead = CFrame.lookAt(pivot, pivot + Vector3.zAxis)
	local rest = CFrame.lookAt(pivot, pivot + Vector3.new(0, 0.45, 1))
	local isModelled = Props.has("RoofGunMount") and Props.has("RoofGunYoke") and Props.has("RoofGunHead") and Props.has("RoofGunBarrel")

	local yoke = Instance.new("Model")
	yoke.Name = "Yoke"
	local axis = Kit.part(yoke, "GunAxis", Vector3.one, ahead, Kit.DARK)
	axis.Transparency = 1
	yoke.PrimaryPart = axis
	yoke.Parent = model

	local head = Instance.new("Model")
	head.Name = "Head"
	local block = Kit.metal(Kit.part(head, "GunBlock", Vector3.new(1.9, 1.2, 2.4), rest, Kit.DARK))
	head.PrimaryPart = block

	if isModelled then
		Props.stand("RoofGunMount", model, CFrame.new(at), { base, post })
		Props.place("RoofGunYoke", yoke, ahead)
		Props.place("RoofGunHead", head, rest)
		block.Transparency = 1
	else
		for _, x in { -1.3, 1.3 } do
			Kit.metal(Kit.part(yoke, "GunFork", Vector3.new(0.35, 2, 1.4), ahead * CFrame.new(x, -0.6, 0), Kit.TRIM))
		end
	end
	for _, x in { -BARRELS, BARRELS } do
		if isModelled then
			Props.place("RoofGunBarrel", head, rest * CFrame.new(x, 0.1, 0))
		else
			local barrel = Kit.metal(Kit.part(head, "GunBarrel", Vector3.new(0.34, 0.34, AirShots.BARREL), rest * CFrame.new(x, 0.1, -AirShots.BARREL / 2), Kit.BLACK))
			barrel.CastShadow = true
		end
	end
	head.Parent = model
	model.Parent = room
end

function AirDefence.setup(newRound: Instance, room: Instance)
	round = newRound
	round:SetAttribute("AirShot", "")
	build(room)
end

return AirDefence
