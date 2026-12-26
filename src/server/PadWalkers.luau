--!strict
-- EON's walkers at the rocket on the last night (the rules are in shared/PadRules.luau).
-- They are a pack of Raid.luau's, which has them turn on people and hit. In here is what
-- they do besides: come, pry at the legs of the launch mount, keep off the lift, and burn.
--
--   local pad = PadWalkers.start()
--   pad.step(dt, clock, left, crew)   often, until it has left. `left` until it does
--   pad.burn()                        the engines are lit
--   pad.stop()                        the night is over

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local PadRules = require(ReplicatedStorage.Shared.PadRules)
local RaidRules = require(ReplicatedStorage.Shared.RaidRules)
local HuntNews = require(script.Parent.HuntNews)
local Raid = require(script.Parent.Raid)
local Ride = require(script.Parent.Ride)

export type Pad = {
	step: (dt: number, clock: number, left: number, crew: number) -> (),
	burn: () -> (),
	stop: () -> (),
}
type Way = { was: Vector3, route: { Vector3 }?, spot: PadRules.Spot, slot: number }

local FLAT = Vector3.new(1, 0, 1)

local PadWalkers = {}

function PadWalkers.start(): Pad
	local folder = Instance.new("Folder")
	folder.Name = "PadWalkers"
	folder.Parent = Workspace
	local pack = Raid.pack(folder, PadRules.MIDDLE, PadRules.RADIUS)
	local ways: { [any]: Way } = {}
	local sent = 0
	local isTold = false

	-- After it has gone for somebody, or found nobody: where it may be, and its work.
	pack.after = function(walker: any, isBusy: boolean, dt: number): string?
		local way = ways[walker]
		if not way then
			return nil
		end
		local mode: string? = nil
		-- Out beyond the field it does not stop for anybody yet.
		if isBusy and PadRules.isOnField(walker.at) then
			way.route = nil
		elseif walker.blowAt == 0 then
			local route = way.route or PadRules.route(walker.at, way.spot)
			way.route = route
			local goal = route[1] or way.spot.leg
			local ahead = (goal - walker.at) * FLAT
			if ahead.Magnitude > 0.05 then
				local turned = walker.look:Lerp(ahead.Unit, math.min(1, 7 * dt))
				walker.look = if turned.Magnitude > 0.05 then turned.Unit else ahead.Unit
			end
			if route[1] then
				local at, isThere = RaidRules.walk(walker.at, goal, RaidRules.SPEED * dt)
				walker.at = Vector3.new(at.X, PadRules.GROUND, at.Z)
				if isThere then
					table.remove(route, 1)
				end
				mode = "Walk"
			else
				mode = "Work"
			end
		end
		-- Two never in one another: the later one waits. And nobody by the lift.
		local isBlocked = PadRules.isByLift(walker.at)
		for other, its in ways do
			if its.slot < way.slot and table.find(pack.list, other) then
				local gap = ((other.at - walker.at) * FLAT).Magnitude
				isBlocked = isBlocked or (gap < RaidRules.APART and gap < ((other.at - way.was) * FLAT).Magnitude)
			end
		end
		if isBlocked then
			walker.at = way.was
		end
		way.was = walker.at
		return mode
	end

	-- Everybody on their feet, as in a raid. Those up at the ship are out of reach.
	local function crowd()
		local list = {}
		for _, player in Players:GetPlayers() do
			local character = player.Character
			local root = character and character:FindFirstChild("HumanoidRootPart")
			local humanoid = character and character:FindFirstChildOfClass("Humanoid")
			if root and root:IsA("BasePart") and humanoid and humanoid.Health > 0 and (not humanoid.SeatPart or Ride.of(humanoid)) then
				table.insert(list, { player = player, root = root })
			end
		end
		return list
	end

	return {
		step = function(dt: number, clock: number, left: number, crew: number)
			if not isTold and clock >= PadRules.TOLD and pack.count() > 0 then
				isTold = true
				HuntNews.say("Something is walking out to the rocket.", "Bad")
			end
			local isCalm = left <= PadRules.CALM
			if not isCalm and sent < PadRules.count(crew) and clock >= PadRules.AT + sent * PadRules.STAGGER then
				sent += 1
				local from = PadRules.FROM[(sent - 1) % #PadRules.FROM + 1]
				pack.send(from, crew)
				local walker = pack.list[#pack.list]
				ways[walker] = { was = walker.at, route = nil, spot = PadRules.SPOTS[sent], slot = sent }
			end
			pack.step(dt, if isCalm then {} else crowd())
		end,
		burn = function()
			while pack.dropOne() do
			end
		end,
		stop = function()
			pack.clear()
			-- What burned still lies there for a few seconds.
			task.delay(8, function()
				folder:Destroy()
			end)
		end,
	}
end

return PadWalkers
