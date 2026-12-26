--!strict
-- The stairs from the hall to the control room: steel, two flights and a landing hung from
-- the ceiling. Samuel, Dec 26: "There is no proper stairs to the top floor of the base."
-- There was a ladder. Where they go is Base.Rise; the opening is the "Ladder" door's.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Base = require(ReplicatedStorage.Shared.Base)
local Kit = require(script.Parent.DecorKit)

local STEEL = Color3.fromRGB(62, 66, 71)
local TREAD = Color3.fromRGB(96, 100, 104)
local CEILING = 26
local RAIL = 3.4

local HallStairs = {}

local function unseen(p: Part)
	p.Transparency = 1
	p.CastShadow = false
	p.CanQuery = false
end

local function rail(parent: Instance, from: Vector3, to: Vector3)
	local up = Vector3.yAxis
	local length = (to - from).Magnitude
	unseen(Kit.solid(Kit.part(parent, "RailStop", Vector3.new(0.3, RAIL + 0.4, length), CFrame.lookAt((from + to) / 2, to) + up * (RAIL + 0.4) / 2, STEEL)))
	for index, height in { RAIL, RAIL / 2 } do
		Kit.metal(Kit.rod(parent, "Rail", from + up * height, to + up * height, 0.22, if index == 1 then Kit.PAINT else STEEL))
	end
	local count = math.max(1, math.round(length / 4))
	for index = 0, count do
		local foot = from:Lerp(to, index / count)
		Kit.metal(Kit.rod(parent, "RailPost", foot, foot + up * RAIL, 0.22, STEEL))
	end
end

-- A slope to walk on that is not seen, and open treads between two beams.
local function flight(parent: Instance, from: Vector3, to: Vector3)
	local wide = Base.Rise.width
	local length = (to - from).Magnitude
	local lying = CFrame.lookAt((from + to) / 2, to)
	unseen(Kit.solid(Kit.part(parent, "Flight", Vector3.new(wide, 0.6, length), lying * CFrame.new(0, -0.3, 0), STEEL)))
	for side = -1, 1, 2 do
		Kit.metal(Kit.part(parent, "Stringer", Vector3.new(0.3, 1.3, length + 0.4), lying * CFrame.new(side * (wide / 2 - 0.1), -0.45, 0), STEEL))
	end
	local count = 20
	for index = 0, count - 1 do
		local at = from:Lerp(to, (index + 0.5) / count)
		local deep = math.abs(to.Z - from.Z) / count
		local tread = Kit.box(parent, "Tread", at.X, at.Y - 0.12, at.Z, wide - 0.4, 0.16, deep + 0.2, TREAD)
		tread.Material = Enum.Material.DiamondPlate
		Kit.box(parent, "TreadEdge", at.X, at.Y - 0.1, at.Z + (if to.Z < from.Z then 1 else -1) * (deep / 2 + 0.06), wide - 0.4, 0.17, 0.12, Kit.PAINT)
	end
end

function HallStairs.build(room: Instance)
	local model = Instance.new("Model")
	model.Name = "HallStairs"
	local it = Base.Rise
	local half = it.width / 2
	flight(model, it.foot, it.turn)
	flight(model, it.back, it.top)
	local x0, x1 = it.turn.X - half, it.back.X + half
	local y, z0, z1 = it.turn.Y, it.landing, it.turn.Z
	local deck = Kit.solid(Kit.metal(Kit.box(model, "Landing", (x0 + x1) / 2, y - 0.3, (z0 + z1) / 2, x1 - x0, 0.6, z1 - z0, TREAD)))
	deck.Material = Enum.Material.DiamondPlate
	Kit.metal(Kit.box(model, "LandingBeam", (x0 + x1) / 2, y - 0.8, z0 + 0.2, x1 - x0, 0.9, 0.35, STEEL))
	Kit.metal(Kit.box(model, "LandingBeam", (x0 + x1) / 2, y - 0.8, z1 - 0.2, x1 - x0, 0.9, 0.35, STEEL))
	-- It hangs, so that the way to the basement stays clear under it.
	for _, x in { x0 + 0.1, x1 - 0.1 } do
		for _, z in { z0 + 0.1, z1 - 0.3 } do
			Kit.metal(Kit.rod(model, "Hanger", Vector3.new(x, y - 0.4, z), Vector3.new(x, CEILING, z), 0.22, STEEL))
		end
	end
	local up = Vector3.yAxis
	local out = half + 0.1
	for _, side in { -out, out } do
		local off = Vector3.new(side, 0, 0)
		rail(model, it.foot + off, it.turn + off)
		-- Not where the floor above has rails of its own.
		local last = it.back:Lerp(it.top, 0.94)
		rail(model, it.back + off, last + off)
	end
	rail(model, Vector3.new(x0, y, z0), Vector3.new(x1, y, z0))
	rail(model, Vector3.new(x0 - 0.1, y, z0), Vector3.new(x0 - 0.1, y, z1))
	rail(model, Vector3.new(x1 + 0.1, y, z0), Vector3.new(x1 + 0.1, y, z1))
	-- A lamp under the landing and one over the steps.
	for _, spot in { Vector3.new((x0 + x1) / 2, y - 1.35, (z0 + z1) / 2), Vector3.new(it.back.X, y - 1.1, 14) } do
		local lamp = Kit.neon(Kit.part(model, "StairLamp", Vector3.new(2.6, 0.16, 0.4), CFrame.new(spot), Color3.fromRGB(255, 226, 190)))
		Kit.light(lamp, 15, 0.7, Color3.fromRGB(255, 226, 190))
		if spot.Z > z1 then
			Kit.metal(Kit.rod(model, "LampRod", spot, spot + up * 5, 0.1, STEEL))
		end
	end
	model.Parent = room
end

return HallStairs
