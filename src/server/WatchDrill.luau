--!strict
-- A strike that is not there, to look at the computer on the middle table alone in Studio
-- (HuntWatch = true on Workspace, see Watch.luau): a car that nobody sees goes round by the
-- mill and through the tunnel, and a helicopter with the real one's brain is after it. It is
-- the second day, and EON has RADAR.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HeliRules = require(ReplicatedStorage.Shared.HeliRules)
local MapPlan = require(ReplicatedStorage.Shared.MapPlan)

local SPEED = 70
local GAP = 4 -- studs between two points of the way
local LURE = "Lure"
local ROUNDS = { MapPlan.ROUTES.FUEL[2], MapPlan.ROUTES.KEYS[2] }

local WatchDrill = {}

local car: Part? = nil
local heli: HeliRules.Heli? = nil
local lured: { at: Vector3, till: number }? = nil
local random = Random.new()
local gone, turn = 0, 1
local way = MapPlan.smooth(ROUNDS[1], 48, GAP)

local function drive(dt: number): Part
	local part = car or Instance.new("Part")
	part.Name = "WatchDrillCar"
	part.Anchored = true
	part.CanCollide = false
	car = part
	gone += SPEED * dt
	if gone >= (#way - 2) * GAP then
		gone, turn = 0, turn % #ROUNDS + 1
		way = MapPlan.smooth(ROUNDS[turn], 48, GAP)
	end
	local index = math.floor(gone / GAP) + 1
	local a, b = way[index], way[index + 1]
	local from, to = Vector3.new(a.x, 3, a.z), Vector3.new(b.x, 3, b.z)
	if (to - from).Magnitude > 0.1 then
		part.CFrame = CFrame.lookAt(from:Lerp(to, gone % GAP / GAP), to + (to - from))
		-- Anchored it does not move by it, but it says so.
		part.AssemblyLinearVelocity = (to - from).Unit * SPEED
	end
	return part
end

local function hunt(part: Part, dt: number)
	local it = heli
	if not it or it.mode == "Gone" then
		it = HeliRules.new(random, part.Position, 1)
		heli = it
	end
	local isHidden = MapPlan.isCovered(part.Position.X, part.Position.Z)
	local lure = lured
	local isLured = lure ~= nil and os.clock() < lure.till and ((lure.at - (it :: HeliRules.Heli).at) * Vector3.new(1, 0, 1)).Magnitude < HeliRules.HEARS
	local preys: { HeliRules.Prey } = { { key = "Car", at = part.Position, vel = part.AssemblyLinearVelocity, isCar = true, isHidden = isHidden, isLoud = not isLured } }
	if lure and isLured then
		table.insert(preys, { key = LURE, at = lure.at, vel = Vector3.zero, isCar = false, isHidden = false, isLoud = true })
	end
	HeliRules.step(it :: HeliRules.Heli, dt, { preys = preys, isAlone = false, isOver = false, place = nil })
end

function WatchDrill.scene(dt: number): any
	local part = drive(dt)
	hunt(part, math.min(dt, 0.1))
	return { id = -1, vehicle = part, out = {}, place = nil, plugs = { "RADAR" }, day = 2, drones = {} }
end

function WatchDrill.lure(at: Vector3, seconds: number)
	lured = { at = at, till = os.clock() + seconds }
end

function WatchDrill.dazzle(at: Vector3, reach: number, seconds: number): boolean
	local it = heli
	if not it or ((at - it.at) * Vector3.new(1, 0, 1)).Magnitude > reach then
		return false
	end
	HeliRules.breathe(it, seconds - HeliRules.REST)
	return true
end

function WatchDrill.state(): { at: Vector3, mode: HeliRules.Mode }?
	return if heli then { at = heli.at, mode = heli.mode } else nil
end

return WatchDrill
