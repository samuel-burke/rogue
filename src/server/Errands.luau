--!strict
-- Short jobs outside for the quiet between assaults. No console and no reading:
-- run there, use your hands, come back. Each one makes the next assault a
-- little easier:
--
--   1 Masts  two floodlight masts have tripped. Lit, a drone falls to one hit
--            (Upgrades "Shock", lent)
--   2 Crate  haul a crate from the containers to the garage. A repair kit is
--            in it (Items.spawn)
--   3 Dish   wind the roof dish's brake off. The first strike comes later
--            (the first delay given to Crisis.start)
--   4 Gate   wind the yard gate down. The garage door takes half the force
--            (Upgrades "Door", lent)
--
-- Errands.build(room, round)   once. It then runs by itself off the round's state
-- Errands.rest()               waits a little longer if someone is out on one
-- Errands.takeWarning()        seconds the dish has won, once
-- Errands.list()               what is open now, for Duty.luau
-- Errands.reset()              a new game
--
-- In Studio, setting Errand on Workspace to a number opens that one now.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Places = require(ReplicatedStorage.Shared.Places)
local Hands = require(script.Parent.Hands)
local Items = require(script.Parent.Items)
local Props = require(script.Parent.Props)
local Upgrades = require(script.Parent.Upgrades)

export type Kind = "Masts" | "Crate" | "Dish" | "Gate"
export type Open = { key: string, title: string, place: string, at: Vector3, holder: Player? }
type Errand = {
	kind: Kind,
	isForced: boolean,
	isBusy: () -> boolean,
	spots: () -> { Open },
	step: (dt: number) -> boolean, -- true once it is done
	finish: (isDone: boolean) -> (),
	workers: { [Player]: boolean },
}

local KINDS: { Kind } = { "Masts", "Crate", "Dish", "Gate" }
local LENDS: { [Kind]: string } = { Masts = "Shock", Gate = "Door" }
local THANKS: { [Kind]: string } = {
	Masts = "The yard is lit again.",
	Crate = "There is a repair kit in it.",
	Dish = "Now we will see it coming.",
	Gate = "The gate will slow them down.",
}
-- New ones open in these. They stay through the rest of a case.
local OPENS: { [string]: boolean } = { Quiet = true, Order = true, Alert = true, Hunt = true }
local STAYS: { [string]: boolean } = { Quiet = true, Order = true, Alert = true, Hunt = true, Losing = true, Silence = true, Result = true }

local REACH = 11
local PULL_SECONDS = 1.5
local WIND_SECONDS = 5
local UNWIND_SECONDS = 20
local CRATE_WEIGHT = 0.7 -- how fast its carrier moves
local PAD_REACH = 6
local WARNING_SECONDS = 10
local LATE_SECONDS = 25 -- into an assault, for whoever is nearly done
local LATEST_SECONDS = 45
local OPEN_GAP = 12
local REST_SECONDS, REST_GRACE = 28, 4

local ROOF = Config.RoomSize.Y + 1
local GROUND = -0.1
local MASTS = { Vector3.new(-68, 0, 36), Vector3.new(-68, 0, -50) }
local CRATES = { CFrame.new(-58, GROUND, 10), CFrame.new(53.6, GROUND, -44) * CFrame.Angles(0, math.rad(90), 0) }
local PAD = Vector3.new(-9.2, 0, 27.5)
local HALF_CRATE = 0.61

local STEEL = Color3.fromRGB(96, 100, 104)
local DARK = Color3.fromRGB(38, 40, 43)
local OLIVE = Color3.fromRGB(88, 102, 80)
local RED = Color3.fromRGB(170, 44, 34)
local AMBER = Color3.fromRGB(255, 176, 74)
local UNLIT = Color3.fromRGB(48, 40, 30)

local Errands = {}

local round: Instance
local folder: Folder
local random = Random.new()
local live: { Errand } = {}
local bag: { Kind } = {}
local gains: { [Kind]: boolean } = {}
local openers: { [Kind]: (errand: Errand) -> () } = {}
local opened = 0
local nextOpen = 0
local lastState = ""
local assaultAt = 0
local delivered: Model? = nil
local lowerGate: (share: number) -> () = function() end

local function rootOf(player: Player): BasePart?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if humanoid and humanoid.Health > 0 and not humanoid.SeatPart and root and root:IsA("BasePart") then
		return root
	end
	return nil
end

local function isNear(player: Player, at: Vector3): boolean
	local root = if player.Parent then rootOf(player) else nil
	return root ~= nil and (root.Position - at).Magnitude <= REACH
end

local function part(parent: Instance, name: string, size: Vector3, cframe: CFrame, color: Color3): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Size = size
	p.CFrame = cframe
	p.Color = color
	p.Material = Enum.Material.Metal
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

-- A small working lamp on each thing. It is on only while the job is open.
local function lampAt(parent: Instance, at: Vector3): (isOn: boolean) -> ()
	local p = part(parent, "Lamp", Vector3.new(0.45, 0.3, 0.45), CFrame.new(at), UNLIT)
	p.Material = Enum.Material.SmoothPlastic
	local light = Instance.new("PointLight")
	light.Color = AMBER
	light.Range = 10
	light.Brightness = 1.2
	light.Shadows = false
	light.Enabled = false
	light.Parent = p
	return function(isOn: boolean)
		light.Enabled = isOn
		p.Color = if isOn then AMBER else UNLIT
		p.Material = if isOn then Enum.Material.Neon else Enum.Material.SmoothPlastic
	end
end

local function promptOn(target: BasePart, action: string, object: string, seconds: number): ProximityPrompt
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = action
	prompt.ObjectText = object
	prompt.HoldDuration = seconds
	prompt.MaxActivationDistance = 9
	prompt.RequiresLineOfSight = false
	prompt.Enabled = false
	prompt.Parent = target
	return prompt
end

-- 1. THE FLOODLIGHT MASTS -----------------------------------------------------

-- Gives back whether it was lit before.
local function lightMast(mast: Vector3, isOn: boolean): boolean
	local outside = Workspace:FindFirstChild("Outside")
	local yard = outside and outside:FindFirstChild("Yard")
	for _, head in if yard then yard:GetChildren() else {} do
		if head.Name == "FloodHead" and head:IsA("BasePart") and ((head.Position - mast) * Vector3.new(1, 0, 1)).Magnitude < 1 then
			local lens = head:FindFirstChildOfClass("SpotLight")
			local lamps = head:FindFirstChild("Glow", true)
			local was = lens ~= nil and lens.Enabled
			if lens then
				lens.Enabled = isOn
			end
			if lamps and lamps:IsA("BasePart") then
				lamps.Material = if isOn then Enum.Material.Neon else Enum.Material.SmoothPlastic
			end
			return was
		end
	end
	return false
end

local function buildMasts()
	type Box = { mast: Vector3, at: Vector3, prompt: ProximityPrompt, lamp: (boolean) -> (), pull: (isUp: boolean) -> () }
	local boxes: { Box } = {}
	for _, mast in MASTS do
		local model = Instance.new("Model")
		model.Name = "MastBreaker"
		-- Beside the mast, facing the base.
		local at = mast + Vector3.new(2.2, 3.7, 0)
		local post = part(model, "Post", Vector3.new(0.4, 2.8, 0.4), CFrame.new(at - Vector3.new(0.2, 2.3, 0)), DARK)
		local cabinet = part(model, "Cabinet", Vector3.new(0.8, 2, 1.5), CFrame.new(at), OLIVE)
		local hinge = CFrame.new(at + Vector3.new(0.5, 0, 0))
		-- Straight up, as the model has its own handle, which is tied to this one.
		local lever = part(model, "Lever", Vector3.new(0.2, 1, 0.3), hinge * CFrame.new(0, 0.5, 0), RED)
		local prop = Props.place("LeverBox", model, CFrame.new(at) * CFrame.Angles(0, -math.pi / 2, 0))
		if prop then
			for _, block in { post, cabinet, lever } do
				block.Transparency = 1
			end
			for _, name in { "Lever", "LeverMetal" } do
				local mesh = Props.layer(prop, name)
				if mesh then
					Props.tie(mesh, lever)
				end
			end
		end
		local function pull(isUp: boolean)
			TweenService:Create(lever, TweenInfo.new(0.15), {
				CFrame = hinge * CFrame.Angles(0, 0, math.rad(if isUp then -24 else -156)) * CFrame.new(0, 0.5, 0),
			}):Play()
		end
		pull(true)
		table.insert(boxes, {
			mast = mast,
			at = at,
			prompt = promptOn(cabinet, "Throw it", "BREAKER", PULL_SECONDS),
			lamp = lampAt(model, at + Vector3.new(0, 1.2, 0)),
			pull = pull,
		})
		model.Parent = folder
	end
	openers.Masts = function(errand: Errand)
		local left: { [number]: boolean } = {}
		local links: { RBXScriptConnection } = {}
		local before: { [number]: boolean } = {}
		for index, item in boxes do
			left[index] = true
			before[index] = lightMast(item.mast, false)
			item.pull(false)
			item.lamp(true)
			item.prompt.Enabled = true
			table.insert(links, item.prompt.Triggered:Connect(function(player: Player)
				if left[index] and isNear(player, item.at) then
					left[index] = nil
					errand.workers[player] = true
					item.prompt.Enabled = false
					item.lamp(false)
					item.pull(true)
					lightMast(item.mast, true)
				end
			end))
		end
		errand.isBusy = function()
			return left[1] == nil or left[2] == nil
		end
		errand.spots = function(): { Open }
			local list: { Open } = {}
			for index in left do
				table.insert(list, { key = `Masts{index}`, title = "FLOODLIGHTS", place = "YARD", at = boxes[index].at })
			end
			return list
		end
		errand.step = function()
			return next(left) == nil
		end
		errand.finish = function()
			for _, link in links do
				link:Disconnect()
			end
			for index in left do
				boxes[index].prompt.Enabled = false
				boxes[index].lamp(false)
				boxes[index].pull(true)
				lightMast(boxes[index].mast, before[index])
			end
		end
	end
end

-- 2. THE SUPPLY CRATE -----------------------------------------------------------

local function floorUnder(from: Vector3, body: Instance): Vector3?
	local ignore: { Instance } = { body }
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(ignore, player.Character)
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	params.RespectCanCollide = true
	local hit = Workspace:Raycast(from + Vector3.new(0, 1, 0), Vector3.new(0, -60, 0), params)
	return if hit then hit.Position else nil
end

local function buildCrate()
	local padLamp = lampAt(folder, PAD + Vector3.new(-2, 0.15, 2.5))
	openers.Crate = function(errand: Errand)
		local home = CRATES[random:NextInteger(1, #CRATES)] * CFrame.new(0, HALF_CRATE, 0)
		local model = Instance.new("Model")
		model.Name = "SupplyCrate"
		local body = part(model, "Body", Vector3.new(2.1, HALF_CRATE * 2, 2.4), home, OLIVE)
		if Props.fit("SupplyCrateSmall", body, CFrame.new(0, -HALF_CRATE, 0)) then
			body.Transparency = 1
		end
		model.PrimaryPart = body
		local prompt = promptOn(body, "Take it", "SUPPLY CRATE", 0.4)
		prompt.Enabled = true
		local light = Instance.new("PointLight")
		light.Color = AMBER
		light.Range = 9
		light.Brightness = 1
		light.Shadows = false
		light.Parent = body
		model.Parent = folder
		padLamp(true)

		local holder: Player? = nil
		local grip: Weld? = nil
		local lastAt = home.Position
		local function letGo()
			local player = holder
			holder = nil
			if grip then
				grip:Destroy()
				grip = nil
			end
			-- A fuel cell in the same hands has set its own.
			if player and player:GetAttribute("HeldSince") == nil then
				player:SetAttribute("Burden", nil)
			end
			body.Anchored = true
			body.Massless = false
		end
		local function putDown()
			letGo()
			local floor = floorUnder(lastAt, model)
			body.CFrame = if floor then CFrame.new(floor + Vector3.new(0, HALF_CRATE, 0)) else home
			prompt.Enabled = true
		end
		prompt.Triggered:Connect(function(player: Player)
			local root = rootOf(player)
			local character = player.Character
			local torso = character and character:FindFirstChild("UpperTorso")
			if holder or not root or not torso or not torso:IsA("BasePart") or not isNear(player, body.Position) then
				return
			end
			if player:GetAttribute("Burden") then
				Items.tell(player, "Your hands are full.")
				return
			end
			Hands.load(player, "CRATE", function()
				if holder == player then
					putDown()
				end
			end)
			holder = player
			errand.workers[player] = true
			prompt.Enabled = false
			lastAt = root.Position
			local offset = CFrame.new(0, -0.3, -2)
			body.CFrame = torso.CFrame * offset
			body.Massless = true
			local joint = Instance.new("Weld")
			joint.Part0 = torso
			joint.Part1 = body
			joint.C0 = offset
			joint.Parent = body
			grip = joint
			body.Anchored = false
			player:SetAttribute("Burden", CRATE_WEIGHT)
		end)
		errand.isBusy = function()
			return holder ~= nil
		end
		errand.spots = function(): { Open }
			local at = if holder then PAD else body.Position
			return {
				{ key = "Crate", title = "SUPPLIES", place = if holder then "GARAGE" else "YARD", at = at, holder = holder },
			}
		end
		errand.step = function()
			local player = holder
			if not player then
				return false
			end
			local root = if player.Parent then rootOf(player) else nil
			if not root or player:GetAttribute("HeldSince") ~= nil then
				putDown()
				return false
			end
			lastAt = root.Position
			local flat = (root.Position - PAD) * Vector3.new(1, 0, 1)
			return flat.Magnitude < PAD_REACH and Places.zone(root.Position) == "HALL"
		end
		errand.finish = function(isDone: boolean)
			padLamp(false)
			letGo()
			prompt:Destroy()
			light:Destroy()
			if isDone then
				-- It stays there, under its kit, until the next one or a new game.
				body.CFrame = CFrame.new(PAD + Vector3.new(0, HALF_CRATE, 0))
				if delivered then
					delivered:Destroy()
				end
				delivered = model
				Items.spawn("RepairKit", CFrame.new(PAD + Vector3.new(0, HALF_CRATE * 2 + 0.02, 0)))
			else
				model:Destroy()
			end
		end
	end
end

-- 3 AND 4. WHEELS TO WIND ---------------------------------------------------------

type Wheel = { at: Vector3, prompt: ProximityPrompt, lamp: (boolean) -> (), turn: (share: number) -> () }

-- `at` is the back of the wheel, and looks (-Z) at whoever turns it.
local function buildWheel(name: string, at: CFrame, foot: number, object: string): Wheel
	local model = Instance.new("Model")
	model.Name = name
	local middle = at * CFrame.new(0, 0, -1.5)
	local tall = at.Position.Y - foot + 0.8
	local post = part(model, "Post", Vector3.new(1, tall, 0.6), CFrame.new(at.Position.X, foot + tall / 2, at.Position.Z) * at.Rotation * CFrame.new(0, 0, 0.3), STEEL)
	post.CanCollide = true
	local hub = part(model, "Hub", Vector3.new(0.5, 0.5, 0.5), middle, RED)
	local turns = Instance.new("Model")
	turns.Name = "Turns"
	turns.Parent = model
	local prop = Props.place("ValveWheel", model, at)
	local rim = prop and prop:FindFirstChild("Wheel")
	if rim then
		hub.Transparency = 1
		rim.Parent = turns
	else
		for index = 0, 2 do
			part(turns, "Spoke", Vector3.new(3, 0.3, 0.25), middle * CFrame.Angles(0, 0, index / 3 * math.pi), RED)
		end
	end
	turns.WorldPivot = middle
	-- It never triggers: the server counts how long it is held.
	local prompt = promptOn(hub, "Wind it", object, 60)
	local lamp = lampAt(model, Vector3.new(at.Position.X, foot + tall + 0.15, at.Position.Z))
	model.Parent = folder
	return {
		at = middle.Position,
		prompt = prompt,
		lamp = lamp,
		turn = function(share: number)
			turns:PivotTo(middle * CFrame.Angles(0, 0, -share * math.pi * 5))
		end,
	}
end

local function winder(kind: Kind, title: string, place: string, wheel: Wheel, onTurn: (share: number) -> (), onEnd: (isDone: boolean) -> ())
	local turning: { [Player]: boolean } = {}
	wheel.prompt.PromptButtonHoldBegan:Connect(function(player: Player)
		turning[player] = true
	end)
	wheel.prompt.PromptButtonHoldEnded:Connect(function(player: Player)
		turning[player] = nil
	end)
	openers[kind] = function(errand: Errand)
		table.clear(turning)
		local share = 0
		wheel.prompt.Enabled = true
		wheel.lamp(true)
		errand.isBusy = function()
			return share > 0.1
		end
		errand.spots = function(): { Open }
			return { { key = kind, title = title, place = place, at = wheel.at } }
		end
		errand.step = function(dt: number)
			local hands = 0
			for player in turning do
				if isNear(player, wheel.at) then
					hands += 1
					errand.workers[player] = true
				else
					turning[player] = nil
				end
			end
			local before = share
			if hands > 0 then
				share = math.min(1, share + dt / WIND_SECONDS * (if hands > 1 then 1.5 else 1))
			else
				share = math.max(0, share - dt / UNWIND_SECONDS)
			end
			if share ~= before then
				wheel.turn(share)
				onTurn(share)
			end
			return share >= 1
		end
		errand.finish = function(isDone: boolean)
			wheel.prompt.Enabled = false
			wheel.lamp(false)
			wheel.turn(if isDone then 1 else 0)
			onEnd(isDone)
		end
	end
end

local function buildDish(room: Instance)
	-- In front of the mount, on the open side of the roof.
	local on = Vector3.new(-6, ROOF + 3, -3)
	local wheel = buildWheel("DishBrake", CFrame.lookAt(on, on + Vector3.zAxis), ROOF, "BRAKE WHEEL")
	winder("Dish", "ROOF DISH", "ROOF", wheel, function() end, function(isDone: boolean)
		local dish = room:FindFirstChild("Dish", true)
		if isDone and dish and dish:IsA("BasePart") then
			TweenService:Create(dish, TweenInfo.new(4, Enum.EasingStyle.Sine), { CFrame = dish.CFrame * CFrame.Angles(math.rad(75), 0, 0) }):Play()
		end
	end)
end

local function buildGate()
	-- By the arm in Outside.luau, which stands stuck up over the gate line.
	local on = Vector3.new(100.9, 3.3, 38.6)
	local wheel = buildWheel("GateWinch", CFrame.lookAt(on, on - Vector3.xAxis), GROUND, "GATE WINCH")
	local hinge = CFrame.new(102.6, 0, 40) * CFrame.Angles(0, math.pi / 2, 0) * CFrame.new(0, 3.4, -0.75)
	local arm: { [BasePart]: CFrame } = {}
	local outside = Workspace:FindFirstChild("Outside")
	local gate = outside and outside:FindFirstChild("GateArmProp", true)
	for _, name in { "Arm", "ArmDark", "ArmAccent", "ArmRubber" } do
		local mesh = gate and gate:FindFirstChild(name)
		if mesh and mesh:IsA("BasePart") then
			arm[mesh] = mesh.CFrame
		end
	end
	-- It comes to rest on the road blocks, not quite level.
	lowerGate = function(share: number)
		local down = hinge * CFrame.Angles(0, 0, math.rad(69) * share) * hinge:Inverse()
		for mesh, raised in arm do
			mesh.CFrame = down * raised
		end
	end
	winder("Gate", "YARD GATE", "YARD", wheel, function(share: number)
		lowerGate(share)
	end, function(isDone: boolean)
		lowerGate(if isDone then 1 else 0)
	end)
end

-- RUNNING THEM ---------------------------------------------------------------------

local function isLive(kind: Kind): boolean
	for _, errand in live do
		if errand.kind == kind then
			return true
		end
	end
	return false
end

local function open(kind: Kind, isForced: boolean)
	local errand: Errand = {
		kind = kind,
		isForced = isForced,
		isBusy = function()
			return false
		end,
		spots = function()
			return {}
		end,
		step = function()
			return true
		end,
		finish = function() end,
		workers = {},
	}
	openers[kind](errand)
	table.insert(live, errand)
end

local function close(errand: Errand, isDone: boolean)
	local at = table.find(live, errand)
	if at then
		table.remove(live, at)
	end
	errand.finish(isDone)
	if not isDone then
		return
	end
	gains[errand.kind] = true
	local lent = LENDS[errand.kind]
	if lent then
		Upgrades.lend(lent, true)
	end
	for player in errand.workers do
		if player.Parent then
			Items.tell(player, THANKS[errand.kind])
		end
	end
	nextOpen = os.clock() + OPEN_GAP
end

-- Takes back what a finished errand gave.
local function giveBack(kind: Kind)
	gains[kind] = nil
	local lent = LENDS[kind]
	if lent then
		Upgrades.lend(lent, false)
	end
	if kind == "Gate" then
		lowerGate(0)
	end
end

-- The last crate's kit is still lying on it: no need for another.
local function isKitLeft(): boolean
	for _, item in Items.lying() do
		if item.kind == "RepairKit" and (item.at - PAD).Magnitude < 4 then
			return true
		end
	end
	return false
end

-- Goes through them all in a random order before any comes back. Skips what the
-- crew already has.
local function choose(): Kind?
	for _ = 1, 2 do
		for index, kind in bag do
			local lent = LENDS[kind]
			local isHad = gains[kind] or (lent ~= nil and Upgrades.has(lent)) or (kind == "Crate" and isKitLeft())
			if not isLive(kind) and not isHad then
				table.remove(bag, index)
				return kind
			end
		end
		bag = table.clone(KINDS)
		random:Shuffle(bag)
	end
	return nil
end

local function step(dt: number)
	local state = (round:GetAttribute("State") or "") :: string
	local clock = os.clock()
	if state ~= lastState then
		if state == "Assault" then
			assaultAt = clock
			opened = 0
		elseif lastState == "Assault" then
			-- The dish keeps until an assault has used it.
			for _, kind in { "Masts", "Crate", "Gate" } :: { Kind } do
				if gains[kind] then
					giveBack(kind)
				end
			end
		end
		lastState = state
	end

	for _, errand in table.clone(live) do
		if errand.step(dt) then
			close(errand, true)
		elseif not errand.isForced and not STAYS[state] then
			local late = clock - assaultAt
			local isAllowed = state == "Assault" and (late < LATE_SECONDS or (errand.isBusy() and late < LATEST_SECONDS))
			if not isAllowed then
				close(errand, false)
			end
		end
	end

	local wanted = if RunService:IsStudio() then Workspace:GetAttribute("Errand") else nil
	if wanted ~= nil then
		Workspace:SetAttribute("Errand", nil)
		local kind = KINDS[tonumber(wanted) or 0]
		if kind and not isLive(kind) then
			if gains[kind] then
				giveBack(kind)
			end
			open(kind, true)
		end
	end

	-- A crew's first assault comes before any of this.
	local played = ((round:GetAttribute("Wins") or 0) :: number) + ((round:GetAttribute("Losses") or 0) :: number)
	local isOffer = ((round:GetAttribute("OfferEndsAt") or 0) :: number) > Workspace:GetServerTimeNow()
	if not OPENS[state] or played == 0 or isOffer or clock < nextOpen or (round:GetAttribute("Scene") or "") ~= "" then
		return
	end
	local atOnce = if #Players:GetPlayers() >= 3 then 2 else 1
	local most = if state == "Quiet" then atOnce else atOnce + 2
	while #live < atOnce and opened < most do
		local kind = choose()
		if not kind then
			break
		end
		opened += 1
		open(kind, false)
	end
end

function Errands.list(): { Open }
	local list: { Open } = {}
	for _, errand in live do
		for _, spot in errand.spots() do
			table.insert(list, spot)
		end
	end
	return list
end

-- Too far out for the next assault. In the bigger base the basement is not: that
-- is where the crew belongs.
local function isAway(at: Vector3): boolean
	local zone = Places.zone(at)
	if Config.BiggerBase then
		return zone == "OUTSIDE" or zone == "ROOF"
	end
	return zone ~= "HALL"
end

-- The quiet lasts a little longer while somebody is out there on one.
function Errands.rest()
	if Workspace:GetAttribute("FastTest") == true then
		return
	end
	local start = os.clock()
	while #live > 0 and os.clock() - start < REST_SECONDS do
		local isOut = os.clock() - start < REST_GRACE
		for _, errand in live do
			isOut = isOut or errand.isBusy()
		end
		for _, player in Players:GetPlayers() do
			local root = rootOf(player)
			isOut = isOut or (root ~= nil and isAway(root.Position))
		end
		if not isOut then
			break
		end
		task.wait(0.25)
	end
end

function Errands.takeWarning(): number
	if gains.Dish then
		gains.Dish = nil
		return WARNING_SECONDS
	end
	return 0
end

function Errands.reset()
	for _, errand in table.clone(live) do
		close(errand, false)
	end
	for _, kind in KINDS do
		giveBack(kind)
	end
	if delivered then
		delivered:Destroy()
		delivered = nil
	end
	opened = 0
	nextOpen = 0
end

-- After Outside.build: it needs the gate and the masts.
function Errands.build(room: Instance, newRound: Instance)
	round = newRound
	folder = Instance.new("Folder")
	folder.Name = "Errands"
	folder.Parent = Workspace
	buildMasts()
	buildCrate()
	buildDish(room)
	buildGate()
	task.spawn(function()
		local last = os.clock()
		while true do
			task.wait(0.1)
			local clock = os.clock()
			step(math.min(clock - last, 0.5))
			last = clock
		end
	end)
end

return Errands
