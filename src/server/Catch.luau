--!strict
-- A small hiding place, as a mission (shared/Catch.luau has the rules). EON starts to
-- send itself out through its mast the moment somebody comes near. Rammed with the car or
-- shot in time, the mast goes down and it is stuck: a guard or two, and one plug. Too
-- late, and the crew goes straight on after it (Sortie.follow).
--
-- The mast itself is HideSites.luau's. Its head blinks, faster and faster.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Hideouts = require(ReplicatedStorage.Shared.Hideouts)
local Rules = require(ReplicatedStorage.Shared.Catch)
local HideSites = require(script.Parent.HideSites)
local Mission = require(script.Parent.Mission)
local Nest = require(script.Parent.Nest)
local Sidearm = require(script.Parent.Sidearm)

local RED = Color3.fromRGB(255, 40, 25)
local DULL = Color3.fromRGB(58, 20, 18)
local FLAT = Vector3.new(1, 0, 1)
local SLOW, FAST = 0.5, 0.12

local Catch = {}

-- `index` is the place in HidePlaces.LIST, `runs` how often it has got away on this trip.
-- `ran` is told when it does again. `far`: the mast is at another place (Tricks.luau), and it
-- can be brought down before anybody is near the machine.
function Catch.start(strike: Mission.Strike, index: number, runs: number, ran: () -> (), far: { index: number, seconds: number }?): Mission.Mission
	local mastAt = if far then far.index else index
	local function new(): Rules.Catch
		local it = Rules.new(strike.crew(), math.min(strike.level, 2), runs)
		if far then
			it.left += far.seconds - Rules.SECONDS
			it.isFar = true
		end
		return it
	end
	local it = new()
	local mast = HideSites.mast(mastAt)
	local isClosed, isTracked = false, false
	local extra = 0 -- guards that were waiting for them
	local beat, isLit = 0, false
	local carWas: Vector3? = nil

	local function setHead(isOn: boolean)
		if not mast then
			return
		end
		mast.head.Color = if isOn then RED else DULL
		mast.head.Material = if isOn then Enum.Material.Neon else Enum.Material.SmoothPlastic
		local light = mast.head:FindFirstChildOfClass("PointLight")
		if light then
			light.Enabled = isOn
		end
	end

	local function untrack()
		if isTracked and mast then
			isTracked = false
			Sidearm.drop(mast.model)
		end
	end

	-- It cannot get out any more.
	local function stuck(way: Vector3?)
		untrack()
		setHead(false)
		if way and mast then
			HideSites.fell(mastAt, way)
			Mission.sparks(mast.head, 1.6)
			strike.tell("Mast", mast.foot)
			strike.say("It is cut off. It has only this one place now.", "Good")
		end
		HideSites.open(true)
		Nest.wake(strike.nest())
		Nest.send(strike.nest(), strike.guards() + extra, 0)
		extra = 0
	end

	local function track()
		if not mast then
			return
		end
		isTracked = true
		Sidearm.track(mast.model, mast.head, function(player: Player)
			local character = player.Character
			local from = if character then character:GetPivot().Position else mast.foot
			mast.model:SetAttribute("Hits", (it.hits + 1) / it.needed)
			if Rules.hit(it) then
				stuck(mast.foot - from)
			end
		end)
	end

	local function step(dt: number, now: Mission.Now)
		if it.stage == "Gone" or isClosed then
			return
		end
		local middle = strike.nest().frame.Position
		if it.stage == "Waits" or it.stage == "Sends" then
			local near = math.huge
			for _, person in now.people do
				near = math.min(near, ((person.root.Position - middle) * FLAT).Magnitude)
			end
			for _, at in now.riders do
				near = math.min(near, ((at - middle) * FLAT).Magnitude)
			end
			local event = Rules.step(it, dt, near, mast ~= nil and Rules.canRun(runs))
			if event == "Sends" then
				if not isTracked then
					track()
				end
				strike.say(if far then "It is sending itself out, over there." else "It is sending itself out, up the mast.", "Bad")
				strike.tell("Sends", middle)
			elseif event == "Stuck" then
				strike.say("It has nowhere left to go.", "Good")
				stuck(nil)
			elseif event == "Gone" then
				untrack()
				setHead(false)
				strike.tell("Gone", middle)
				ran()
				return
			end
		end
		if (it.stage == "Sends" or (far and it.stage == "Waits")) and mast then
			beat -= dt
			if beat <= 0 then
				isLit = not isLit
				setHead(isLit)
				beat = FAST + (SLOW - FAST) * math.clamp(it.left / Rules.SECONDS, 0, 1)
			end
			-- A fast car is past it between two steps: the way it came counts.
			local car = strike.car()
			local at = car.Position * FLAT
			local was = carWas or at
			carWas = at
			local foot = mast.foot * FLAT
			local way = at - was
			local along = if way.Magnitude > 0.01 and way.Magnitude < 30 then math.clamp((foot - was):Dot(way) / way:Dot(way), 0, 1) else 1
			local speed = car.AssemblyLinearVelocity * FLAT
			if #now.riders > 0 and Rules.ram(it, (was + way * along - foot).Magnitude, speed.Magnitude) then
				strike.near()
				stuck(speed)
			end
		end
	end

	local mission: Mission.Mission = {
		leave = function()
			-- Whoever has come this far has the machine in sight.
			HideSites.open(false)
			if far and not isTracked then
				track()
			end
		end,
		step = step,
		mayPull = function()
			return it.stage == "Stuck"
		end,
		posted = function(more: number)
			if it.stage == "Stuck" then
				Nest.send(strike.nest(), more, 0)
			end -- `guards` counts them already
		end,
		isQuiet = function()
			return false
		end,
		called = function()
			return false
		end,
		pulled = function() end, -- one is all there is here
		cut = function() end,
		headStart = function()
			return 0
		end,
		downed = function() end,
		help = function()
			if it.stage == "Sends" then
				it.left += 3
				return true
			end
			return false
		end,
		wake = function()
			-- What the crew at home loses makes it faster.
			if it.stage == "Sends" then
				it.left = math.max(3, it.left - 2)
				return true
			end
			return it.stage == "Waits"
		end,
		calm = function()
			untrack()
			setHead(false)
			HideSites.open(false)
			it = new()
			mast = HideSites.mast(mastAt)
			carWas = nil
		end,
		view = function(): Hideouts.View
			return {
				kind = "Catch",
				step = it.stage,
				n = if it.stage == "Sends" then math.max(0, math.ceil(it.left)) else nil,
				-- Not the far one: the line in the sky leads there.
				at = if mast and not far then { x = math.round(mast.foot.X), y = 14, z = math.round(mast.foot.Z) } else nil,
			}
		end,
		close = function()
			isClosed = true
			HideSites.open(false)
			untrack()
			setHead(false)
		end,
	}
	return mission
end

return Catch
