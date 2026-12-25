--!strict
-- EON's hold on the road (shared/RoadTrapRules.luau has what and when). The server decides
-- and moves; client/RoadTrapFx.luau makes the noise and turns the street lamps.
--
--   RoadTraps.build(folder)          once: barriers, haulers, poles and signs, all at rest
--   RoadTraps.leave(day, trip)       a strike goes out
--   RoadTraps.tell(info)             ten times a second while it lasts. When it stops, what
--                                    is out goes back
--
-- Shared: a model tagged "RoadTrap" with State. An arm and a hauler are Rest, Tell, Out,
-- Hit and Back. A pole is Rest, Live, Falls and Blown.
--
-- One function builds each: arm, hauler, pole, sign. A model can take the place of any.
--
-- In Studio, on Workspace: HuntChase = true lets every one of them go off each time.
-- Off switch: Config.RoadTraps = false.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local MapPlan = require(ReplicatedStorage.Shared.MapPlan)
local Rules = require(ReplicatedStorage.Shared.RoadTrapRules)
local Credits = require(script.Parent.Credits)
local Facade = require(script.Parent.Facade)
local Helicopter = require(script.Parent.Helicopter)
local Mission = require(script.Parent.Mission)
local Props = require(script.Parent.Props)
local RoadWalkers = require(script.Parent.RoadWalkers)
local Sidearm = require(script.Parent.Sidearm)

export type Info = {
	car: BasePart?, -- with somebody in it, or nil
	riders: { Player },
	isHomeward: boolean,
	isChased: boolean, -- drones after them
	hurt: (amount: number, at: Vector3) -> (),
	near: () -> (),
	drop: (at: Vector3, reach: number) -> (), -- drones that near
}
type Arm = { model: Model, bar: Part, block: Part, side: number, up: CFrame, flat: CFrame }
type Sign = { label: TextLabel }
type Trap = {
	spot: Rules.Spot,
	model: Model,
	state: string,
	since: number,
	lamps: { BasePart },
	sign: Sign?,
	arms: { Arm },
	arm: Arm?, -- the one that is down
	root: Part?, -- of a hauler
	align: AlignPosition?,
	isPassed: boolean,
	isSpent: boolean, -- not again on this trip
	prop: Part?, -- of a pole
	mast: Part?,
	head: Part?,
	hits: number,
	stood: CFrame?,
}

local FRESH = 0.5
local TOP = MapPlan.TOP
local M = Enum.Material
local STEEL = Color3.fromRGB(74, 80, 86)
local DARK = Color3.fromRGB(30, 32, 36)
local WHITE = Color3.fromRGB(206, 206, 200)
local WARN = Color3.fromRGB(196, 58, 40)
local YELLOW = Color3.fromRGB(214, 168, 42)
local TIMBER = Color3.fromRGB(78, 62, 48)
local GREEN = Color3.fromRGB(70, 210, 120)
local RED = Color3.fromRGB(255, 45, 30)
local AMBER = Color3.fromRGB(255, 170, 60)
local HEADLAMP = Color3.fromRGB(255, 240, 214)

local RoadTraps = {}

local traps: { Trap } = {}
local random = Random.new()
local info: Info? = nil
local toldAt = -math.huge
local budget = { out = 0, home = 0 }
local onTrip: { [Player]: boolean } = {}
local hasBeenOut: { [Player]: boolean } = {}
local fastest, fastestAt = 0, 0 -- the car, in the last moment: a crash has stopped it by now

local function isForced(): boolean
	return RunService:IsStudio() and Workspace:GetAttribute("HuntChase") == true
end

-- WHAT IT IS MADE OF -------------------------------------------------------------------------

local function newTrap(parent: Instance, spot: Rules.Spot): Trap
	local model = Instance.new("Model")
	model.Name = "Road" .. spot.kind
	model:SetAttribute("State", "Rest")
	model.Parent = parent
	return { spot = spot, model = model, state = "Rest", since = 0, lamps = {}, arms = {}, isPassed = false, isSpent = false, hits = 0 }
end

-- A frame at the verge: x points at the road, `off` studs from its edge.
local function verge(spot: Rules.Spot, side: number, off: number): CFrame
	local across = Rules.across(spot) * side
	return CFrame.fromMatrix(Vector3.new(spot.x, TOP, spot.z) + across * (spot.half + off), -across, Vector3.yAxis)
end

local function weldTo(root: BasePart, item: BasePart)
	item.Anchored = false
	item.Massless = true
	local joint = Instance.new("WeldConstraint")
	joint.Part0, joint.Part1 = root, item
	joint.Parent = item
end

-- What is seen of it, from Blender. The blocks named keep their work, unseen.
local function skin(parent: Instance, name: string, at: CFrame, by: Vector3, blocks: { BasePart }, root: BasePart?)
	local mesh = Facade.put(name, parent, at, by)
	if not mesh then
		return
	end
	mesh.CastShadow = true
	mesh.CanCollide, mesh.CanQuery, mesh.CanTouch = false, false, false
	for _, block in blocks do
		block.Transparency = 1
	end
	if root then
		weldTo(root, mesh)
	end
end

-- A message board on two legs, beside the road, as road works have them.
local function buildSign(parent: Instance, at: CFrame): Sign
	local legs: { BasePart } = {}
	for _, x in { -2.6, 2.6 } do
		table.insert(legs, Mission.part(parent, "SignLeg", Vector3.new(0.3, 5, 0.3), at * CFrame.new(x, 2.5, 0.2), STEEL))
	end
	local board = Mission.part(parent, "SignBoard", Vector3.new(7.4, 3, 0.4), at * CFrame.new(0, 6.2, 0), DARK)
	skin(parent, "TrapSign", at, Vector3.one, legs)
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 30
	gui.LightInfluence = 0
	gui.Brightness = 1.6
	gui.MaxDistance = 260
	gui.Parent = board
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(0.94, 0.86)
	label.Position = UDim2.fromScale(0.03, 0.07)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.RobotoMono
	label.TextScaled = true
	label.TextColor3 = AMBER
	label.Text = Rules.PLAIN
	label.Parent = gui
	return { label = label }
end

-- Both verges get a post with an arm: whichever side the car is on comes down.
local function buildArm(parent: Instance, spot: Rules.Spot): Trap
	local trap = newTrap(parent, spot)
	local long = Rules.armLong(spot)
	for _, side in { -1, 1 } do
		local at = verge(spot, side, 2)
		local foot = Mission.part(trap.model, "ArmFoot", Vector3.new(1.8, 0.4, 1.8), at * CFrame.new(-0.3, 0.2, 0), DARK, M.Concrete)
		local post = Mission.part(trap.model, "ArmPost", Vector3.new(1.1, 3.6, 1.1), at * CFrame.new(-0.3, 1.8, 0), YELLOW)
		skin(trap.model, "TrapPost", at * CFrame.new(-0.3, 0, 0), Vector3.one, { foot, post })
		local lamp = Mission.part(trap.model, "TrapLamp", Vector3.new(0.7, 0.7, 0.7), at * CFrame.new(-0.3, 4, 0), GREEN, M.Neon)
		Mission.light(lamp, GREEN, 14, 1.2)
		table.insert(trap.lamps, lamp)
		local one = Instance.new("Model")
		one.Name = "BarrierArm"
		one:SetAttribute("Kind", "Post")
		one.Parent = trap.model
		local hinge = at * CFrame.new(0, 3.1, 0.8)
		local flat = hinge * CFrame.new(long / 2, 0, 0)
		local up = hinge * CFrame.Angles(0, 0, math.rad(84)) * CFrame.new(long / 2, 0, 0)
		local bar = Mission.part(one, "Bar", Vector3.new(long, 0.5, 0.3), up, WHITE)
		local seen: { BasePart } = { bar }
		for index = 1, math.floor(long / 2.4) do
			local stripe = Mission.part(one, "Stripe", Vector3.new(1.1, 0.54, 0.34), up * CFrame.new(index * 2.4 - long / 2 - 0.8, 0, 0), WARN)
			weldTo(bar, stripe)
			table.insert(seen, stripe)
		end
		skin(one, "TrapBar", up, Vector3.new(long / 15, 1, 1), seen, bar)
		local block = Mission.part(one, "ArmBlock", Vector3.new(long, 3.4, 0.8), hinge * CFrame.new(long / 2, -1.4, 0), DARK)
		block.Transparency = 1
		one.PrimaryPart = block
		table.insert(trap.arms, { model = one, bar = bar, block = block, side = side, up = up, flat = flat })
	end
	return trap
end

-- One of the army's trucks (the convoy's model), nose to the road.
local function buildHauler(parent: Instance, spot: Rules.Spot): Trap
	local trap = newTrap(parent, spot)
	local at = Rules.haulerAt(spot, 0)
	local size = Rules.HAULER
	local root = Mission.part(trap.model, "Root", Vector3.new(10, 1, 6), at * CFrame.new(0, 2, 0), DARK)
	root.Transparency = 1
	root.CustomPhysicalProperties = PhysicalProperties.new(20, 0.3, 0)
	trap.model.PrimaryPart = root
	-- The model of a truck looks to -Z.
	local prop = Props.place("ArmyTruck", trap.model, at * CFrame.Angles(0, -math.pi / 2, 0), RED)
	local hull = Mission.solid(Mission.part(trap.model, "Hull", size, at * CFrame.new(0, 3.9, 0), Color3.fromRGB(58, 64, 62)))
	if prop then
		hull.Transparency = 1
		hull:SetAttribute("Modelled", true)
	end
	for _, z in { -2.7, 2.7 } do
		local lamp = Mission.part(trap.model, "TrapLamp", Vector3.new(0.3, 0.7, 0.9), at * CFrame.new(size.X / 2 + 0.1, 3.4, z), DARK)
		local light = Instance.new("SpotLight")
		light.Face = Enum.NormalId.Right
		light.Angle = 70
		light.Range = 50
		light.Brightness = 4
		light.Color = HEADLAMP
		light.Shadows = false
		light.Enabled = false
		light.Parent = lamp
		table.insert(trap.lamps, lamp)
	end
	local hold = Instance.new("Attachment")
	hold.Parent = root
	local align = Instance.new("AlignPosition")
	align.Mode = Enum.PositionAlignmentMode.OneAttachment
	align.Attachment0 = hold
	align.ApplyAtCenterOfMass = true
	align.MaxForce = 1e9
	align.MaxVelocity = 60
	align.Responsiveness = 60
	align.Position = root.Position
	align.Parent = root
	local level = Instance.new("AlignOrientation")
	level.Mode = Enum.OrientationAlignmentMode.OneAttachment
	level.Attachment0 = hold
	level.MaxTorque = 1e9
	level.Responsiveness = 40
	level.CFrame = root.CFrame
	level.Parent = root
	for _, item in trap.model:GetDescendants() do
		if item:IsA("BasePart") and item ~= root then
			weldTo(root, item)
		end
	end
	trap.root, trap.align = root, align
	return trap
end

-- A timber pole with a transformer on it, half over already, and what holds it up.
local function buildPole(parent: Instance, spot: Rules.Spot): Trap
	local trap = newTrap(parent, spot)
	local side = spot.side or 1
	local foot = verge(spot, side, 6.5)
	-- It leans along the road, and that is how it falls: beside it, never over it.
	local lean = foot * CFrame.Angles(math.rad(14), 0, 0)
	local mast = Mission.part(trap.model, "Mast", Vector3.new(1.1, 22, 1.1), lean * CFrame.new(0, 11, 0), TIMBER, M.Wood)
	mast.CastShadow = true
	local seen: { BasePart } = { mast }
	local function on(name: string, size: Vector3, at: CFrame, color: Color3, material: Enum.Material?): Part
		local p = Mission.part(trap.model, name, size, lean * at, color, material)
		table.insert(seen, p)
		weldTo(mast, p)
		return p
	end
	on("CrossArm", Vector3.new(6, 0.5, 0.5), CFrame.new(0, 19.6, 0), TIMBER, M.Wood)
	for _, x in { -2.5, 0, 2.5 } do
		on("Insulator", Vector3.new(0.4, 0.9, 0.4), CFrame.new(x, 20.3, 0), Color3.fromRGB(116, 74, 60), M.SmoothPlastic)
	end
	local head = on("Transformer", Vector3.new(2.4, 3.6, 2.4), CFrame.new(1.7, 16, 0), STEEL)
	for _, z in { -1.35, 1.35 } do
		on("Fins", Vector3.new(1.8, 2.8, 0.3), CFrame.new(1.7, 16, z), DARK)
	end
	local lamp = on("TrapLamp", Vector3.new(0.5, 0.5, 0.5), CFrame.new(1.7, 13.9, 0), DARK, M.SmoothPlastic)
	Mission.light(lamp, AMBER, 26, 2).Enabled = false
	table.insert(trap.lamps, lamp)
	table.remove(seen) -- the lamp stays
	skin(trap.model, "TrapPole", lean, Vector3.one, seen, mast)
	-- The sawn end, seen once it lies there.
	local sawn = on("PoleEnd", Vector3.new(0.3, 1.24, 1.24), CFrame.new(0, 0.17, 0) * CFrame.Angles(0, 0, math.rad(90)), TIMBER:Lerp(Color3.new(1, 0.9, 0.7), 0.25), M.Wood)
	sawn.Shape = Enum.PartType.Cylinder
	-- The prop: a striped strut from beside the road up to it. All that keeps it standing.
	local from = (verge(spot, side, Rules.PROP_OFF) * CFrame.new(0, 0, 0)).Position
	local to = (lean * CFrame.new(0, 10.5, 0)).Position
	local long = (to - from).Magnitude
	local prop = Mission.part(trap.model, "Prop", Vector3.new(0.6, 0.6, long), CFrame.lookAt((from + to) / 2, to), YELLOW)
	local strut: { BasePart } = { prop }
	for index = 1, 4 do
		local band = Mission.part(trap.model, "PropBand", Vector3.new(0.64, 0.64, long / 10), prop.CFrame * CFrame.new(0, 0, (index / 4 - 0.6) * long), DARK)
		weldTo(prop, band)
		table.insert(strut, band)
	end
	skin(trap.model, "TrapStrut", prop.CFrame, Vector3.new(1, 1, long / 11.6), strut, prop)
	local shoe = Mission.part(trap.model, "PropFoot", Vector3.new(1.8, 0.5, 1.8), CFrame.new(from + Vector3.new(0, 0.25, 0)), YELLOW)
	weldTo(prop, shoe)
	trap.prop, trap.mast, trap.head = prop, mast, head
	trap.stood = mast.CFrame
	return trap
end

-- WHAT IT DOES -------------------------------------------------------------------------------

local function setState(trap: Trap, state: string)
	trap.state = state
	trap.since = 0
	trap.model:SetAttribute("State", state)
end

local function setLamps(trap: Trap, color: Color3, isOn: boolean)
	for _, lamp in trap.lamps do
		lamp.Color = if isOn then color else DARK
		lamp.Material = if isOn then M.Neon else M.SmoothPlastic
		for _, light in lamp:GetChildren() do
			if light:IsA("Light") then
				light.Enabled = isOn
				if trap.spot.kind ~= "Hauler" then
					light.Color = color
				end
			end
		end
	end
end

local function setSign(trap: Trap, isEon: boolean)
	local sign = trap.sign
	if sign then
		sign.label.Text = if isEon then Rules.WORDS[random:NextInteger(1, #Rules.WORDS)] else Rules.PLAIN
		sign.label.TextColor3 = if isEon then RED else AMBER
	end
end

local function swing(arm: Arm, isDown: boolean, seconds: number)
	-- Round its hinge: half way there first, so that it does not cut the corner.
	local hinge = arm.flat * CFrame.new(-arm.bar.Size.X / 2, 0, 0)
	local value = Instance.new("NumberValue")
	value.Value = if isDown then 84 else 0
	value.Changed:Connect(function(degrees: number)
		arm.bar.CFrame = hinge * CFrame.Angles(0, 0, math.rad(degrees)) * CFrame.new(arm.bar.Size.X / 2, 0, 0)
	end)
	local tween = TweenService:Create(value, TweenInfo.new(seconds, Enum.EasingStyle.Quad, if isDown then Enum.EasingDirection.In else Enum.EasingDirection.InOut), { Value = if isDown then 0 else 84 })
	tween:Play()
	tween.Completed:Once(function()
		arm.bar.CFrame = if isDown then arm.flat else arm.up
		value:Destroy()
	end)
end

local function fire(trap: Trap, at: Vector3)
	trap.isSpent = true
	trap.isPassed = false
	setLamps(trap, if trap.spot.kind == "Hauler" then HEADLAMP else RED, true)
	setSign(trap, true)
	if trap.spot.kind == "Arm" then
		local side = Rules.sideOf(trap.spot, at)
		for _, arm in trap.arms do
			if arm.side == side then
				trap.arm = arm
			end
		end
	end
	setState(trap, "Tell")
end

local function moveHauler(trap: Trap, share: number)
	local root, align = trap.root :: Part, trap.align :: AlignPosition
	if root.Anchored then
		root.Anchored = false
		if root:CanSetNetworkOwnership() then
			root:SetNetworkOwner(nil)
		end
	end
	align.Position = (Rules.haulerAt(trap.spot, math.clamp(share, 0, 1)) * CFrame.new(0, 2, 0)).Position
end

local function rest(trap: Trap)
	setLamps(trap, GREEN, trap.spot.kind == "Arm")
	setSign(trap, false)
	trap.arm = nil
	if trap.root then
		trap.root.Anchored = true
		trap.root.CFrame = Rules.haulerAt(trap.spot, 0) * CFrame.new(0, 2, 0)
	end
	setState(trap, "Rest")
end

local function stepArm(trap: Trap)
	local arm = trap.arm
	if not arm then
		return
	end
	if trap.state == "Tell" and trap.since >= Rules.ARM_TELL then
		swing(arm, true, Rules.ARM_FALLS)
		setState(trap, "Out")
	elseif trap.state == "Out" then
		-- Not in the way before it is really down.
		if trap.since >= Rules.ARM_FALLS * 0.85 and not arm.model:HasTag("Breaks") and not arm.model:GetAttribute("Down") then
			arm.model:AddTag("Breaks")
		end
		if trap.since >= Rules.ARM_FALLS + Rules.ARM_STAYS then
			arm.model:RemoveTag("Breaks")
			swing(arm, false, 1.6)
			setState(trap, "Back")
		end
	elseif trap.state == "Back" and trap.since >= 1.8 then
		rest(trap)
	end
end

local function stepHauler(trap: Trap, told: Info?)
	local hull = Rules.HAULER
	if trap.state == "Tell" and trap.since >= Rules.HAULER_TELL then
		setState(trap, "Out")
	elseif trap.state == "Out" then
		moveHauler(trap, trap.since / Rules.HAULER_GOES)
		local car = told and told.car
		if told and car then
			local at = Rules.haulerAt(trap.spot, trap.since / Rules.HAULER_GOES) * CFrame.new(0, 3, 0)
			if fastest > Rules.HARD and Rules.touches(at, hull, car.CFrame) then
				told.hurt(Rules.HAULER_HARM, car.Position:Lerp(at.Position, 0.4))
				setLamps(trap, HEADLAMP, false)
				setState(trap, "Hit")
				return
			end
		end
		if trap.since >= Rules.HAULER_GOES + Rules.HAULER_STAYS then
			setState(trap, "Back")
		end
	elseif trap.state == "Hit" and trap.since >= Rules.HAULER_STAYS then
		setState(trap, "Back")
	elseif trap.state == "Back" then
		-- Not with somebody behind it.
		moveHauler(trap, 1 - trap.since / 3)
		if trap.since >= 3.4 then
			rest(trap)
		end
	end
end

-- They got past it: close and fast is worth something.
local function stepPast(trap: Trap, told: Info, car: BasePart)
	if trap.isPassed or (trap.state ~= "Out" and trap.state ~= "Tell") then
		return
	end
	local spot = trap.spot
	local along = Rules.along(spot)
	local way = (car.Position - Vector3.new(spot.x, 0, spot.z)):Dot(along) * math.sign(car.AssemblyLinearVelocity:Dot(along))
	if way > 6 then
		trap.isPassed = true
		if trap.state == "Out" and fastest > Rules.CLOSE_SPEED and way < 40 then
			told.near()
		end
	end
end

local function blow(trap: Trap, told: Info?)
	local head, mast = trap.head :: Part, trap.mast :: Part
	local at = head.Position
	setLamps(trap, AMBER, false)
	setState(trap, "Blown")
	if told then
		told.drop(at, Rules.POLE_REACH)
	end
	Helicopter.stun(at, Rules.POLE_BLINDS)
	head.Color = DARK
	Mission.sparks(head, 2.2)
	local smoke = Mission.smoke(head)
	task.delay(20, function()
		smoke:Destroy()
	end)
	mast.CanQuery = false
end

local function showProp(trap: Trap, isShown: boolean)
	local isModel = trap.model:FindFirstChild("TrapStrut") ~= nil
	for _, item in trap.model:GetChildren() do
		if item.Name == "PropFoot" or item.Name == "TrapStrut" or not isModel and (item == trap.prop or item.Name == "PropBand") then
			(item :: BasePart).Transparency = if isShown then 0 else 1
		end
	end
end

-- Its prop is gone: over it goes, along the verge.
local function topple(trap: Trap, player: Player?)
	if trap.state ~= "Live" then
		return
	end
	Sidearm.drop(trap.model)
	if player then
		Credits.add(player, "Swat", 1)
	end
	local mast = trap.mast :: Part
	showProp(trap, false)
	setState(trap, "Falls")
	local foot = verge(trap.spot, trap.spot.side or 1, 6.5)
	TweenService:Create(mast, TweenInfo.new(Rules.POLE_CREAKS, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
		CFrame = foot * CFrame.Angles(math.rad(87), 0, 0) * CFrame.new(0, 11, 0) + Vector3.new(0, 0.6, 0),
	}):Play()
end

local function standUp(trap: Trap)
	Sidearm.drop(trap.model)
	local mast, head = trap.mast :: Part, trap.head :: Part
	showProp(trap, true)
	mast.CFrame = trap.stood :: CFrame
	head.Color = STEEL
	trap.hits = 0
	setLamps(trap, AMBER, false)
	setState(trap, "Rest")
end

local function stepPole(trap: Trap, told: Info?, isAfter: boolean)
	if trap.state == "Rest" and isAfter then
		setState(trap, "Live")
		setLamps(trap, AMBER, true)
		Sidearm.track(trap.model, trap.head :: Part, function(player: Player)
			trap.hits += 1
			if trap.hits >= Rules.POLE_HITS then
				topple(trap, player)
			end
		end)
	elseif trap.state == "Live" then
		local car = told and told.car
		if car and fastest > Rules.PROP_LEAST then
			local side = trap.spot.side or 1
			local foot = verge(trap.spot, side, Rules.PROP_OFF + 0.6) * CFrame.new(0, 1.5, 0)
			if Rules.touches(foot, Vector3.new(1.8, 3, 1.2), car.CFrame) then
				topple(trap, (told :: Info).riders[1])
			end
		elseif not told then
			standUp(trap)
		end
	elseif trap.state == "Falls" and trap.since >= Rules.POLE_CREAKS then
		blow(trap, told)
	end
end

-- Nobody meets one on their very first drive.
local function areUsedToIt(riders: { Player }): boolean
	for _, player in riders do
		if not hasBeenOut[player] then
			return false
		end
	end
	return true
end

local function step(dt: number)
	local clock = os.clock()
	local told = if clock - toldAt < FRESH then info else nil
	local car = told and told.car
	if car then
		local speed = (car.AssemblyLinearVelocity * Vector3.new(1, 0, 1)).Magnitude
		if speed > fastest or clock - fastestAt > 0.4 then
			fastest, fastestAt = speed, clock
		end
	else
		fastest = 0
	end
	local seen = Helicopter.look()
	local isAfter = told ~= nil and (told.isChased or (seen ~= nil and seen.stage > 0) or isForced())
	for _, trap in traps do
		trap.since += dt
		if trap.spot.kind == "Pole" then
			stepPole(trap, told, isAfter)
			continue
		end
		if trap.state == "Rest" and told and car then
			local way = if told.isHomeward then "home" else "out"
			local isOpen = isForced() or ((budget :: any)[way] > 0 and not trap.isSpent and areUsedToIt(told.riders))
			if isOpen and isAfter and not RoadWalkers.isNear(trap.spot.x, trap.spot.z) and Rules.mayFire(trap.spot, car.Position, car.AssemblyLinearVelocity) then
				(budget :: any)[way] -= 1
				fire(trap, car.Position)
			end
		end
		if trap.spot.kind == "Arm" then
			stepArm(trap)
			-- Broken ones are stood up again by Breakables.luau, solid. Up it must not be.
			for _, arm in trap.arms do
				if arm.block.CanCollide then
					arm.block.CanCollide = false
				end
			end
		else
			stepHauler(trap, told)
		end
		if told and car then
			stepPast(trap, told, car)
		end
	end
	if told then
		for _, player in told.riders do
			onTrip[player] = true
		end
	end
end

-- FOR THE STRIKE -------------------------------------------------------------------------------

function RoadTraps.leave(day: number, trip: number)
	for player in onTrip do
		hasBeenOut[player] = true
	end
	table.clear(onTrip)
	budget = Rules.budget(day, trip, random:NextNumber())
	for _, trap in traps do
		trap.isSpent = false
		if trap.spot.kind == "Pole" and trap.state ~= "Rest" then
			standUp(trap)
		end
	end
end

function RoadTraps.tell(new: Info)
	info = new
	toldAt = os.clock()
end

function RoadTraps.build(parent: Instance)
	if not Config.RoadTraps then
		return
	end
	local folder = Instance.new("Folder")
	folder.Name = "RoadTraps"
	folder.Parent = parent
	for _, spot in Rules.SPOTS do
		local trap = if spot.kind == "Arm" then buildArm(folder, spot) else buildHauler(folder, spot)
		if spot.kind == "Arm" then
			local toBase = if spot.alongX then Vector3.new(-math.sign(spot.x), 0, 0) else Vector3.new(0, 0, -1)
			local side = verge(spot, 1, 5).Position
			trap.sign = buildSign(trap.model, CFrame.lookAt(side + toBase * 12, side + toBase * 60))
		end
		table.insert(traps, trap)
		rest(trap)
	end
	for _, spot in Rules.POLES do
		table.insert(traps, buildPole(folder, spot))
	end
	for _, trap in traps do
		CollectionService:AddTag(trap.model, "RoadTrap")
	end
	Players.PlayerRemoving:Connect(function(player: Player)
		onTrip[player] = nil
		hasBeenOut[player] = nil
	end)
	local left = 0
	RunService.Heartbeat:Connect(function(dt: number)
		left += dt
		if left >= 1 / 30 then
			step(math.min(left, 0.1))
			left = 0
		end
	end)
end

return RoadTraps
