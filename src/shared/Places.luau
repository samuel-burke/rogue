--!strict
-- Which part of the site a point is in, and which doorways lie between two
-- points. Everything joins on to the hall. Used to hand out jobs
-- (server/Duty.luau) and to hint at the way (client/DutyHud.luau).

--
-- With Config.BiggerBase on, all of it comes from shared/Base.luau, which knows
-- the levels: without that, somebody in the basement would be in the hall.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Base = require(ReplicatedStorage.Shared.Base)
local Config = require(ReplicatedStorage.Shared.Config)

export type Zone =
	"HALL" | "WATER" | "SERVER" | "ROOF" | "OUTSIDE" | "CONTROL" | "POWER" | "COOLING" | "FOOD" | "STAIRS" | "BACKSTAIRS"
export type Gate =
	"Garage" | "Water" | "Server" | "Ladder" | "Main" | "MainFoot" | "Back" | "BackFoot" | "Power" | "Food" | "RoofDoor" | "PoleTop" | "Pole"
-- One doorway to pass: where to stand before it, and where it lets you out.
export type Step = { gate: Gate, isLeaving: boolean, near: Vector3, far: Vector3 }

local WALL_X, WALL_Z = 42.3, 34.2
local ROOF_Y = 25

-- `hall` is the hall's side of each.
local GATES: { [Gate]: { hall: Vector3, far: Vector3 } } = {
	Garage = { hall = Vector3.new(0, 3, 30), far = Vector3.new(0, 3, 38) },
	Water = { hall = Vector3.new(39, 3, 4.75), far = Vector3.new(45, 3, 4.75) },
	Server = { hall = Vector3.new(38.5, 3, -14), far = Vector3.new(45, 3, -14) },
	Ladder = { hall = Vector3.new(36, 3, 20), far = Vector3.new(30, 30, 20) },
}
local GATE_OF: { [Zone]: Gate } = { WATER = "Water", SERVER = "Server", ROOF = "Ladder", OUTSIDE = "Garage" }

local Places = {}

function Places.zone(at: Vector3): Zone
	if Config.BiggerBase then
		local place = Base.placeOf(at)
		return if place == "COMMAND" then "HALL" else place :: any
	end
	if math.abs(at.X) <= WALL_X and math.abs(at.Z) <= WALL_Z then
		return if at.Y > ROOF_Y then "ROOF" else "HALL"
	elseif at.X > WALL_X and at.X < 69 and at.Z > -3.5 and at.Z < 23.5 and at.Y < 18 then
		return "WATER"
	elseif at.X > WALL_X and at.X < 84.5 and at.Z > -24.5 and at.Z <= -3.5 and at.Y < 14 then
		return "SERVER"
	end
	return "OUTSIDE"
end

function Places.route(from: Vector3, to: Vector3): { Step }
	if Config.BiggerBase then
		local list: { Step } = {}
		for _, step in (Base.route(from, to)) do
			table.insert(list, { gate = step.door.name :: any, isLeaving = not step.isBack, near = step.near, far = step.far })
		end
		return list
	end
	local a, b = Places.zone(from), Places.zone(to)
	local steps: { Step } = {}
	if a == b then
		return steps
	end
	local out = GATE_OF[a]
	if out then
		local gate = GATES[out]
		table.insert(steps, { gate = out, isLeaving = false, near = gate.far, far = gate.hall })
	end
	local into = GATE_OF[b]
	if into then
		local gate = GATES[into]
		table.insert(steps, { gate = into, isLeaving = true, near = gate.hall, far = gate.far })
	end
	return steps
end

-- Along the doorways, not through the walls.
function Places.distance(from: Vector3, to: Vector3): number
	if Config.BiggerBase then
		local _, studs = Base.route(from, to)
		return studs
	end
	local total, at = 0, from
	for _, step in Places.route(from, to) do
		total += (step.near - at).Magnitude + (step.far - step.near).Magnitude
		at = step.far
	end
	return total + (to - at).Magnitude
end

return Places
