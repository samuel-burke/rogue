--!strict
-- The plant, as a mission: hold the yard (shared/Hideouts.luau, HOLD). A blast screen
-- stands before the plugs, and the breaker beside it feeds it. Once that is thrown, the
-- crew has to stay near while EON sends its drones in waves. Every now and then one of
-- them sits on the breaker, and until it is shot nothing moves. From the third wave on a
-- walker comes over the ground as well, after whoever is near (Raid.luau). Held for long enough,
-- the screen drops for one plug, any of them, and comes up again behind it.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Hideouts = require(ReplicatedStorage.Shared.Hideouts)
local RaidRules = require(ReplicatedStorage.Shared.RaidRules)
local Credits = require(script.Parent.Credits)
local Hazards = require(script.Parent.Hazards)
local Mission = require(script.Parent.Mission)
local Nest = require(script.Parent.Nest)
local Props = require(script.Parent.Props)
local Raid = require(script.Parent.Raid)
local Sidearm = require(script.Parent.Sidearm)

type Jammer = { drone: Hazards.Drone, slot: number }

local RULES = Hideouts.HOLD
local STEEL = Color3.fromRGB(86, 92, 100)
local DARK = Color3.fromRGB(38, 41, 46)
local DEAD = Color3.fromRGB(24, 26, 30)
local GREEN = Color3.fromRGB(110, 230, 150)
local AMBER = Color3.fromRGB(255, 165, 70)
local RED = Color3.fromRGB(255, 50, 30)
local LAMPS = 5
local RAISE_AFTER = 1.4 -- from a plug to the screen coming up again
local PROP = Vector3.new(11.96, 10, 0.78) -- the model it is made of

local WALK_REACH = 60 -- studs from the middle of the yard that a walker goes
-- Where it comes from, in the machine's own space: past the ends of the yard.
local WALK_FROM = { Vector3.new(-40, 0, -30), Vector3.new(40, 0, -30) }

local HoldOut = {}

function HoldOut.start(strike: Mission.Strike): Mission.Mission
	local frame = strike.nest().frame
	local hold = Hideouts.newHold(1)
	local pulled = 0
	local jammers: { Jammer } = {}
	local walkers = Raid.pack(strike.swarm, frame * RULES.MIDDLE, WALK_REACH)
	local isCut = false
	local turn = 0

	local model = Instance.new("Model")
	model.Name = "HoldOut"

	-- THE SCREEN
	local size = RULES.SCREEN
	local upright = frame * CFrame.new(0, 0, RULES.SCREEN_AT)
	local pieces: { { part: BasePart, at: CFrame } } = {}
	local slab = Mission.solid(Mission.part(model, "Screen", size, upright * CFrame.new(0, size.Y / 2, 0), DARK, Enum.Material.DiamondPlate))
	table.insert(pieces, { part = slab, at = slab.CFrame })
	local shutter = Props.place("BlastShutter", model, upright, RED)
	Props.stretch(shutter, upright, Vector3.new(size.X / PROP.X, size.Y / PROP.Y, 1))
	if shutter then
		slab.Transparency = 1
		slab:SetAttribute("Modelled", true)
		for _, mesh in shutter:GetChildren() do
			if mesh:IsA("BasePart") then
				table.insert(pieces, { part = mesh, at = mesh.CFrame })
			end
		end
	end
	for _, side in { -1, 1 } do
		Mission.solid(Mission.part(model, "ScreenPost", Vector3.new(0.6, size.Y + 0.8, 1.2), upright * CFrame.new(side * (size.X / 2 + 0.3), size.Y / 2 + 0.4, 0), STEEL))
	end
	local isUp = true
	local function setScreen(wantsUp: boolean)
		if isUp == wantsUp then
			return
		end
		isUp = wantsUp
		slab.CanCollide = wantsUp
		slab.CanQuery = wantsUp
		for _, piece in pieces do
			local goal = if wantsUp then piece.at else CFrame.new(0, -size.Y - 0.8, 0) * piece.at
			TweenService:Create(piece.part, TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { CFrame = goal }):Play()
		end
		strike.tell("Screen", upright.Position)
	end

	-- THE BREAKER, its lever to the machine's front, and a post of lamps that fills up
	local box = frame * CFrame.new(RULES.BOX)
	local case = Mission.solid(Mission.part(model, "BreakerBox", Vector3.new(1.6, 4.8, 1.2), box * CFrame.new(0, 2.4, 0), STEEL))
	if Props.place("LeverBox", model, box * CFrame.new(0, 3.75, 0), AMBER) then
		case.Transparency = 1
		case:SetAttribute("Modelled", true)
	end
	Mission.part(model, "LampPost", Vector3.new(0.8, 13, 0.8), box * CFrame.new(0, 6.5, 1.1), DARK)
	local lamps: { Part } = {}
	for index = 1, LAMPS do
		lamps[index] = Mission.part(model, "HoldLamp", Vector3.new(1.5, 1, 0.5), box * CFrame.new(0, 5.8 + index * 1.35, 0.6), DEAD, Enum.Material.SmoothPlastic)
	end
	local light = Mission.light(lamps[LAMPS], AMBER, 24, 0)
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Throw it"
	prompt.ObjectText = "BREAKER"
	prompt.HoldDuration = 1.2
	prompt.MaxActivationDistance = 8
	prompt.RequiresLineOfSight = false
	prompt.Enabled = false
	prompt.Parent = case
	model.Parent = strike.folder

	local function showLamps()
		local isJammed = #jammers > 0
		local lit = if Hideouts.isHeld(hold) then LAMPS else math.floor(Hideouts.share(hold) * LAMPS + 0.02)
		for index, lamp in lamps do
			local isLit = hold.isOn and (index <= lit or isJammed)
			local color = if not isLit then DEAD elseif isJammed then RED else GREEN
			if lamp.Color ~= color then
				lamp.Color = color
				lamp.Material = if isLit then Enum.Material.Neon else Enum.Material.SmoothPlastic
			end
		end
		light.Color = if isJammed then RED elseif lit == LAMPS then GREEN else AMBER
		light.Brightness = if hold.isOn then 2 else 0
	end

	-- THE ONES THAT GO FOR THE BREAKER
	local function dropJammer(jammer: Jammer, isShot: boolean)
		local at = table.find(jammers, jammer)
		if not at then
			return
		end
		table.remove(jammers, at)
		if isShot then
			Hazards.dropDrone(jammer.drone)
		else
			Sidearm.drop(jammer.drone.model)
			jammer.drone.model:Destroy()
		end
	end
	local function sendJammer()
		turn += 1
		local drone = Hazards.makeDrone(frame * Vector3.new(if turn % 2 == 0 then 34 else -34, 24, 4), strike.swarm, "Swarm")
		drone.align.MaxVelocity = 40
		drone.align.Responsiveness = 14
		local jammer: Jammer = { drone = drone, slot = turn }
		table.insert(jammers, jammer)
		local needed = RULES.JAM_HITS + (if strike.crew() >= 3 then 1 else 0)
		Sidearm.track(drone.model, drone.body, function(player: Player)
			Credits.add(player, "Swat", 1)
			drone.hits += 1
			if drone.hits >= needed then
				drone.model:SetAttribute("Hits", 2)
				dropJammer(jammer, true)
			else
				drone.model:SetAttribute("Hits", drone.hits / needed)
				drone.model:SetAttribute("Health", 1 - drone.hits / needed)
			end
		end)
	end

	prompt.Triggered:Connect(function(player: Player)
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if not prompt.Enabled or hold.isOn or not root or not root:IsA("BasePart") or (root.Position - box.Position).Magnitude > 14 then
			return
		end
		Hideouts.throwBreaker(hold)
		prompt.Enabled = false
		Nest.wake(strike.nest())
		strike.tell("Breaker", box.Position)
		strike.say("It felt that. Here they come.", "Bad")
	end)

	local function sitting(): number
		local count = 0
		for _, jammer in jammers do
			if (jammer.drone.body.Position - (box.Position + Vector3.new(0, 7.4, 0))).Magnitude < 4 then
				count += 1
			end
		end
		return count
	end
	local jams = 0

	local function step(dt: number, now: Mission.Now)
		local wantsPrompt = now.isThere and not hold.isOn and not isCut
		if prompt.Enabled ~= wantsPrompt then
			prompt.Enabled = wantsPrompt
		end
		for index, jammer in jammers do
			-- Low over the box, where it can be hit from every side.
			jammer.drone.align.Position = box.Position + Vector3.new((index - 1) * 2.6, 7.4 + 0.3 * math.sin(os.clock() * 5 + jammer.slot), 0)
		end
		jams = sitting()
		walkers.step(dt, now.people)
		if isCut then
			return
		end
		local inside = 0
		local middle = frame * RULES.MIDDLE
		for _, person in now.people do
			if ((person.root.Position - middle) * Vector3.new(1, 0, 1)).Magnitude <= RULES.RING then
				inside += 1
			end
		end
		local up, coming = Nest.count(strike.nest())
		for _, event in Hideouts.stepHold(hold, dt, { inside = inside, up = up + coming, jams = jams, pulled = pulled, guards = strike.guards(), crew = strike.crew(), isBusy = Nest.fighting(strike.nest()) ~= nil }) do
			if event.kind == "Wave" then
				Nest.send(strike.nest(), event.size, 0)
				if event.jams then
					sendJammer()
				end
				if RaidRules.isHunt(hold.waves) and walkers.count() < RaidRules.hunters(strike.crew(), strike.level) then
					walkers.send(frame * WALK_FROM[hold.waves // RaidRules.HUNT_EVERY % 2 + 1], strike.crew(), RaidRules.isHeavyHunt(strike.level) and walkers.count() == 0)
					strike.say("One is coming on foot. Do not let it reach you.", "Bad")
				end
				strike.tell("Wave", frame.Position)
			else
				setScreen(false)
				strike.say(if Hideouts.isHeld(hold) then "The screen is down for good. The boxes have power. Clear them out first." else "The screen is down and the boxes have power. Find a plug.", "Good")
			end
		end
		showLamps()
	end

	local function reset()
		hold = Hideouts.newHold(1)
		pulled = 0
		isCut = false
		for _, jammer in table.clone(jammers) do
			dropJammer(jammer, false)
		end
		walkers.clear()
		setScreen(true)
		showLamps()
	end

	local mission: Mission.Mission = {
		leave = function()
			hold.allowed = strike.allowed()
		end,
		step = step,
		mayPull = function(count: number)
			return hold.open > count and #jammers == 0 and walkers.count() == 0
		end,
		called = function()
			return false
		end,
		posted = function() end, -- its waves and its drones ask `guards`
		isQuiet = function()
			return false
		end,
		pulled = function(count: number)
			pulled = count
			if hold.open <= count and not Hideouts.isHeld(hold) then
				task.delay(RAISE_AFTER, function()
					if hold.open <= pulled and not isCut and pulled > 0 then
						setScreen(true)
					end
				end)
			end
		end,
		cut = function()
			isCut = true
			hold.allowed = hold.open
			for _, jammer in table.clone(jammers) do
				dropJammer(jammer, true)
			end
		end,
		headStart = function()
			return 0
		end,
		downed = function() end,
		help = function()
			local jammer = jammers[#jammers]
			if jammer then
				dropJammer(jammer, true)
				return true
			end
			return walkers.dropOne()
		end,
		wake = function()
			-- Before the breaker is thrown there is nothing to send it to.
			return not hold.isOn
		end,
		calm = reset,
		view = function(): Hideouts.View
			local step = if Hideouts.isHeld(hold) or hold.open > pulled then "Open" elseif not hold.isOn then "Shut" elseif jams > 0 then "Jammed" else "Hold"
			return {
				kind = "Hold",
				step = step,
				n = math.max(0, math.ceil((hold.open + 1) * RULES.STEP - hold.done)),
				at = { x = math.round(box.X), y = math.round(box.Y), z = math.round(box.Z) },
			}
		end,
		close = function()
			for _, jammer in table.clone(jammers) do
				dropJammer(jammer, false)
			end
			walkers.clear()
			model:Destroy()
		end,
	}
	return mission
end

return HoldOut
