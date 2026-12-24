--!strict
-- Builds and runs the small things that work and have no use (shared/Comforts.luau
-- says where they are): mugs to drink from, the coffee urn, the radio, the chairs, two
-- light switches and four lockers. Everybody sees what somebody does with them.
--
-- They never get in the way:
--   * Only while it is quiet. The round's `Calm` says so. The moment it ends, every mug
--     is put down, everybody in a chair stands up, the radio is off and the lamps are
--     back on.
--   * Their prompts are shown by each client itself, and give way to any other
--     (client/Comforts.luau). The server looks again before it does anything.
--   * A mug is a "prop" to Hands.luau: anything with a use takes its place at once.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Rules = require(ReplicatedStorage.Shared.Comforts)
local ControlRoom = require(script.Parent.ControlRoom)
local Hands = require(script.Parent.Hands)
local Hazards = require(script.Parent.Hazards)
local Items = require(script.Parent.Items)
local Kit = require(script.Parent.DecorKit)
local Moves = require(script.Parent.Moves)
local Props = require(script.Parent.Props)

local STEEL = Color3.fromRGB(74, 79, 84)
local LOCKER = Color3.fromRGB(88, 102, 96) -- as the wall locker (Doors.luau)
local INSIDE = Color3.fromRGB(58, 66, 62)
local FRAME = Color3.fromRGB(48, 52, 57)
local ENAMEL = Color3.fromRGB(186, 185, 177)
local COFFEE = Color3.fromRGB(38, 24, 16)
local CLOTH = Color3.fromRGB(70, 76, 58)
local WOOL = Color3.fromRGB(96, 92, 84)
local LEATHER = Color3.fromRGB(40, 34, 30)
local AMBER = Color3.fromRGB(255, 175, 70)
local UNLIT = Color3.fromRGB(60, 48, 30)
local RED = Color3.fromRGB(190, 52, 38)

local STEP = 0.2
local REST = 0.35 -- between two things one player does
local REST_REACH = 5.5 -- a mug goes back on a desk this close
local SWING = math.rad(108)

local Comforts = {}

type Mug = {
	home: CFrame,
	-- Where it stands. Nil while somebody has it.
	at: CFrame?,
	holder: Player?,
	model: Model?,
	sips: number,
	leftAt: number,
}

type Radio = { point: BasePart, prompt: ProximityPrompt, glow: BasePart? }
-- One piece of something built from blocks.
type Bit = { name: string, size: Vector3, at: CFrame, color: Color3 }

local round: Instance
local folder: Folder
local isCalm = false
local quietSince: number? = nil
local mugs: { Mug } = {}
local rests: { CFrame } = {}
local seats: { Seat } = {}
local radios: { Radio } = {}
local switches: { { bank: string, show: (isOn: boolean) -> () } } = {}
local lastUse: { [Player]: number } = {}
local lastSip: { [Player]: number } = {}

local function part(parent: Instance, name: string, size: Vector3, cframe: CFrame, color: Color3): Part
	return Kit.part(parent, name, size, cframe, color)
end

local function unseen(p: BasePart)
	p.Transparency = 1
	p.CastShadow = false
end

-- WHO MAY USE THEM --------------------------------------------------------------

local function bodyOf(player: Player): (Humanoid?, BasePart?)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if humanoid and humanoid.Health > 0 and root and root:IsA("BasePart") then
		return humanoid, root
	end
	return nil, nil
end

local function mayUse(player: Player, point: Vector3): boolean
	local humanoid, root = bodyOf(player)
	if not isCalm or not humanoid or not root or player:GetAttribute("Load") ~= nil then
		return false
	end
	local seat = humanoid.SeatPart
	if (seat and seat.Name ~= "ChairSeat") or (root.Position - point).Magnitude > Rules.REACH then
		return false
	end
	local now = os.clock()
	if now - (lastUse[player] or 0) < REST then
		return false
	end
	lastUse[player] = now
	return true
end

-- Off from the start: each client turns it on for itself.
local function promptOn(target: BasePart, kind: Rules.Kind, action: string, object: string, move: string?): ProximityPrompt
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "ComfortPrompt"
	prompt.ActionText = action
	prompt.ObjectText = object
	prompt.MaxActivationDistance = Rules.PROMPT_DISTANCE
	prompt.RequiresLineOfSight = false
	prompt.Enabled = false
	prompt:SetAttribute("Comfort", kind)
	if move then
		prompt:SetAttribute("Move", move)
	end
	prompt:AddTag("ComfortPrompt")
	prompt.Parent = target
	return prompt
end

-- MUGS ----------------------------------------------------------------------------

local MUG_TALL = 0.42 * Rules.MUG_SCALE
-- From the hand to the mug's foot. With the forearm level the hand's -Z is up.
local GRIP = CFrame.new(-0.02, -0.42, 0.3) * CFrame.Angles(-math.pi / 2, 0, 0) * CFrame.Angles(0, math.pi, 0)

local takeMug: (Player, Mug) -> ()

-- One unseen block with the mug on it, its foot at `at`.
local function buildMug(at: CFrame): (Model, Part)
	local scale = Rules.MUG_SCALE
	local model = Instance.new("Model")
	model.Name = "Mug"
	local middle = CFrame.new(0, MUG_TALL / 2, 0)
	local body = part(model, "MugBody", Vector3.new(0.5, MUG_TALL, 0.5), at * middle, ENAMEL)
	body.Massless = true
	local prop = Props.wear("Mug", body, middle:Inverse())
	if prop then
		unseen(body)
		for _, mesh in prop:GetChildren() do
			local joint = mesh:FindFirstChildOfClass("Weld")
			if mesh:IsA("BasePart") and joint then
				local from = middle * joint.C0
				local offset = middle:Inverse() * (from.Rotation + from.Position * scale)
				mesh.Size *= scale
				joint.C0 = offset
				mesh.CFrame = body.CFrame * offset
			end
		end
	else
		-- Upright: a cylinder's length is its X.
		body.Shape = Enum.PartType.Cylinder
		body.Size = Vector3.new(MUG_TALL, 0.52, 0.52)
		body.CFrame = at * middle * CFrame.Angles(0, 0, math.pi / 2)
		local extras: { Bit } = {
			{ name = "MugCoffee", size = Vector3.new(0.02, 0.44, 0.44), at = CFrame.new(MUG_TALL / 2, 0, 0), color = COFFEE },
			{ name = "MugEar", size = Vector3.new(0.34, 0.2, 0.1), at = CFrame.new(0, 0.34, 0), color = ENAMEL },
		}
		for _, info in extras do
			local p = part(model, info.name, info.size, body.CFrame * info.at, info.color)
			if info.name == "MugCoffee" then
				p.Shape = Enum.PartType.Cylinder
			end
			p.Anchored = false
			p.Massless = true
			local joint = Instance.new("Weld")
			joint.Part0 = body
			joint.Part1 = p
			joint.C0 = info.at
			joint.Parent = p
		end
	end
	model.PrimaryPart = body
	return model, body
end

local function clearMug(mug: Mug)
	local old = mug.model
	mug.model = nil
	if old then
		old:Destroy()
	end
end

local function standMug(mug: Mug, at: CFrame)
	clearMug(mug)
	mug.holder = nil
	mug.at = at
	mug.leftAt = os.clock()
	local model, body = buildMug(at)
	promptOn(body, "Mug", "Pick it up", "COFFEE", "TapCard").Triggered:Connect(function(player: Player)
		if mug.model == model and mayUse(player, body.Position) then
			takeMug(player, mug)
		end
	end)
	mug.model = model
	model.Parent = folder
end

local function sendHome(mug: Mug)
	mug.sips = Rules.SIPS
	standMug(mug, mug.home)
end

-- A desk or the cupboard if there is one at hand. If not, whatever is in front of the
-- player, most often the floor. Nil where there is nothing to put it on.
local function restFor(player: Player): CFrame?
	local _, root = bodyOf(player)
	if not root then
		return nil
	end
	local from = root.Position
	local best: CFrame?, nearest = nil, REST_REACH
	for _, rest in rests do
		local distance = (rest.Position - from).Magnitude
		if distance < nearest then
			local isTaken = false
			for _, other in mugs do
				isTaken = isTaken or (other.at ~= nil and (other.at.Position - rest.Position).Magnitude < 0.4)
			end
			if not isTaken then
				best, nearest = rest, distance
			end
		end
	end
	if best then
		return best
	end

	local ignore: { Instance } = {}
	for _, other in Players:GetPlayers() do
		if other.Character then
			table.insert(ignore, other.Character)
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	params.RespectCanCollide = true
	local look = root.CFrame.LookVector * Vector3.new(1, 0, 1)
	look = if look.Magnitude > 0.05 then look.Unit else -Vector3.zAxis
	local eye = from + Vector3.new(0, 0.8, 0) -- over a desk
	local wall = Workspace:Raycast(eye, look * 2, params)
	local ahead = eye + look * (if wall then math.max(wall.Distance - 0.4, 0) else 1.6)
	local floor = Workspace:Raycast(ahead, Vector3.new(0, -12, 0), params)
	if not floor or not floor.Instance.Anchored then
		return nil
	end
	return CFrame.lookAt(floor.Position, floor.Position + look)
end

local function putDown(player: Player, mug: Mug)
	if mug.holder ~= player then
		return
	end
	player:SetAttribute("Sips", nil)
	local rest = restFor(player)
	if rest then
		standMug(mug, rest)
	else
		sendHome(mug)
	end
end

local function mugOf(player: Player): Mug?
	for _, mug in mugs do
		if mug.holder == player then
			return mug
		end
	end
	return nil
end

-- Gone from the hand without a word: dead, a new body, out of the game.
local function loseMug(player: Player)
	local mug = mugOf(player)
	if mug then
		player:SetAttribute("Sips", nil)
		sendHome(mug)
		Hands.free(player, "Mug")
	end
end

takeMug = function(player: Player, mug: Mug)
	local character = player.Character
	local hand = character and (character:FindFirstChild("RightHand") or character:FindFirstChild("Right Arm"))
	if mug.holder or not character or not hand or not hand:IsA("BasePart") then
		return
	end
	-- One mug is enough. The other goes down first.
	if not Hands.prop(player, "Mug", function()
		putDown(player, mug)
	end) then
		return
	end
	clearMug(mug)
	mug.holder = player
	mug.at = nil
	local model, body = buildMug(hand.CFrame * GRIP)
	body.Anchored = false
	local joint = Instance.new("Weld")
	joint.Name = "Hold"
	joint.Part0 = hand
	joint.Part1 = body
	joint.C0 = hand.CFrame:ToObjectSpace(body.CFrame)
	joint.Parent = body
	mug.model = model
	model.Parent = character
	player:SetAttribute("Sips", mug.sips)
end

local function sip(player: Player)
	local mug = mugOf(player)
	local now = os.clock()
	if not mug or not bodyOf(player) or now - (lastSip[player] or 0) < Rules.SIP_SECONDS * 0.9 then
		return
	end
	lastSip[player] = now
	if mug.sips <= 0 then
		Items.tell(player, "It is empty. The urn is in the corner behind WATER.")
		return
	end
	mug.sips -= 1
	player:SetAttribute("Sips", mug.sips)
	Moves.play(player, "Sip")
end

local function buildUrn(at: CFrame)
	local function piece(name: string, size: Vector3, offset: CFrame, color: Color3): Part
		return part(folder, name, size, at * offset, color)
	end
	local up = CFrame.Angles(0, 0, math.pi / 2)
	local body = Kit.metal(piece("UrnBody", Vector3.new(1.25, 0.86, 0.86), CFrame.new(0, 0.77, 0) * up, Kit.METAL))
	body.Shape = Enum.PartType.Cylinder
	local rounds: { Bit } = {
		{ name = "UrnFoot", size = Vector3.new(0.14, 0.94, 0.94), at = CFrame.new(0, 0.07, 0), color = FRAME },
		{ name = "UrnLid", size = Vector3.new(0.12, 0.9, 0.9), at = CFrame.new(0, 1.45, 0), color = STEEL },
		{ name = "UrnKnob", size = Vector3.new(0.12, 0.2, 0.2), at = CFrame.new(0, 1.57, 0), color = FRAME },
	}
	for _, info in rounds do
		Kit.metal(piece(info.name, info.size, info.at * up, info.color)).Shape = Enum.PartType.Cylinder
	end
	for side = -1, 1, 2 do
		piece("UrnGrip", Vector3.new(0.1, 0.34, 0.16), CFrame.new(side * 0.48, 1.05, 0), FRAME)
	end
	-- The front is -Z: a tap over the drip tray, and the lamp that says it is hot.
	Kit.metal(piece("UrnSpout", Vector3.new(0.12, 0.12, 0.3), CFrame.new(0, 0.5, -0.52), STEEL))
	piece("UrnTap", Vector3.new(0.09, 0.22, 0.09), CFrame.new(0, 0.63, -0.6), FRAME)
	Kit.metal(piece("UrnTray", Vector3.new(0.6, 0.05, 0.42), CFrame.new(0, 0.03, -0.6), FRAME))
	Kit.neon(piece("UrnLamp", Vector3.new(0.09, 0.09, 0.04), CFrame.new(0.24, 0.36, -0.37), RED))
	promptOn(body, "Urn", "Fill the mug", "COFFEE", "Press").Triggered:Connect(function(player: Player)
		local mug = mugOf(player)
		if mug and mug.sips < Rules.SIPS and mayUse(player, body.Position) then
			mug.sips = Rules.SIPS
			player:SetAttribute("Sips", mug.sips)
		end
	end)
end

-- CHAIRS --------------------------------------------------------------------------

local function buildChair(at: CFrame)
	local seat = Instance.new("Seat")
	seat.Name = "ChairSeat" -- Hands, View and Sidearm know it by this
	seat.Anchored = true
	-- Nobody sits down by walking into it.
	seat.CanTouch = false
	seat.CanCollide = false
	seat.CanQuery = false
	seat.Size = Vector3.new(1.7, 0.4, 1.6)
	seat.CFrame = at * CFrame.new(0, Rules.SEAT_TOP - 0.2, 0)
	unseen(seat)
	seat.Parent = folder
	table.insert(seats, seat)
	seat:AddTag("ComfortChair") -- it creaks (client/Comforts.luau)
	promptOn(seat, "Chair", "Sit down", "CHAIR").Triggered:Connect(function(player: Player)
		local humanoid = bodyOf(player)
		if not humanoid or humanoid.SeatPart or seat.Occupant or not mayUse(player, seat.Position) then
			return
		end
		for _, item in Items.lying() do
			if (item.at - seat.Position).Magnitude < 1.6 then
				Items.tell(player, "Something is lying on it.")
				return
			end
		end
		seat:Sit(humanoid)
	end)
end

local function standUp()
	for _, seat in seats do
		local occupant = seat.Occupant
		if occupant then
			occupant.Sit = false
		end
	end
end

-- RADIO ---------------------------------------------------------------------------

local function setRadio(radio: Radio, channel: number)
	radio.point:SetAttribute("Channel", channel)
	radio.prompt.ActionText = Rules.RADIO_WORDS[channel]
	local glow = radio.glow
	if glow then
		glow.Color = if channel > 0 then AMBER else UNLIT
	end
end

local function buildRadio(at: CFrame, glow: BasePart?)
	local point = part(folder, "RadioPoint", Vector3.new(1.6, 0.8, 0.9), at * CFrame.new(0, 0.45, 0), FRAME)
	unseen(point)
	local prompt = promptOn(point, "Radio", "", "RADIO", "Press")
	local radio: Radio = { point = point, prompt = prompt, glow = glow }
	table.insert(radios, radio)
	setRadio(radio, 0)
	prompt.Triggered:Connect(function(player: Player)
		if mayUse(player, point.Position) then
			setRadio(radio, ((point:GetAttribute("Channel") :: number) + 1) % (Rules.CHANNELS + 1))
		end
	end)
	-- Last, so that a client finds its channel on it.
	point:AddTag("ComfortRadio")
end

local function buildFieldRadio(at: CFrame)
	local model = Props.place("FieldRadio", folder, at, UNLIT)
	if model then
		buildRadio(at, Props.layer(model, "Glow"))
		return
	end
	part(folder, "Radio", Vector3.new(1.7, 0.9, 1), at * CFrame.new(0, 0.45, 0), Kit.BLACK)
	Kit.metal(part(folder, "RadioAerial", Vector3.new(0.07, 2.1, 0.07), at * CFrame.new(-0.6, 1.95, 0.3), Kit.METAL))
	buildRadio(at, Kit.neon(part(folder, "RadioLamp", Vector3.new(0.4, 0.12, 0.04), at * CFrame.new(0, 0.6, -0.51), UNLIT)))
end

-- LIGHT SWITCHES --------------------------------------------------------------------

-- Which rows are off, "1", "3" or "13" (client/Lights.luau).
local function setLights(off: string)
	round:SetAttribute("LightsOff", off)
	for _, switch in switches do
		switch.show(string.find(off, switch.bank, 1, true) == nil)
	end
end

local function buildSwitch(info: Rules.Switch)
	local plate = Kit.metal(part(folder, "SwitchPlate", Vector3.new(0.8, 1.15, 0.16), info.at, STEEL))
	part(folder, "SwitchSlot", Vector3.new(0.3, 0.62, 0.04), info.at * CFrame.new(0, 0.08, -0.09), FRAME)
	local lever = part(folder, "SwitchLever", Vector3.new(0.16, 0.34, 0.16), info.at, ENAMEL)
	local lamp = Kit.neon(part(folder, "SwitchLamp", Vector3.new(0.1, 0.1, 0.04), info.at * CFrame.new(0, -0.42, -0.09), AMBER))
	-- The conduit that feeds it.
	Kit.metal(part(folder, "SwitchPipe", Vector3.new(0.14, 1.4, 0.14), info.at * CFrame.new(0, 1.27, 0), FRAME))
	local prompt = promptOn(plate, "Switch", "", info.name, "Press")
	local function show(isOn: boolean)
		lever.CFrame = info.at * CFrame.new(0, if isOn then 0.2 else -0.04, -0.14) * CFrame.Angles(math.rad(if isOn then 28 else -28), 0, 0)
		lamp.Color = if isOn then AMBER else UNLIT
		prompt.ActionText = if isOn then "Lights off" else "Lights on"
	end
	table.insert(switches, { bank = info.bank, show = show })
	prompt.Triggered:Connect(function(player: Player)
		if not mayUse(player, plate.Position) then
			return
		end
		local off = ""
		for _, other in switches do
			local isOff = string.find(round:GetAttribute("LightsOff") :: string, other.bank, 1, true) ~= nil
			if other.bank == info.bank then
				isOff = not isOff
			end
			off ..= if isOff then other.bank else ""
		end
		setLights(off)
	end)
end

-- LOCKERS ---------------------------------------------------------------------------

-- What somebody left in there. Places are from the middle of the locker's floor, with
-- the door at -Z.
type Piece = (name: string, sx: number, sy: number, sz: number, x: number, y: number, z: number, color: Color3) -> Part
local CONTENTS: { [string]: (piece: Piece) -> () } = {
	-- A field coat on its hanger, and boots.
	Coat = function(piece)
		piece("Coat", 0.95, 2.5, 0.42, 0, 3.35, 0.1, CLOTH).Material = Enum.Material.Fabric
		for side = -1, 1, 2 do
			piece("CoatSleeve", 0.22, 2.1, 0.3, side * 0.55, 3.4, 0.08, CLOTH).Material = Enum.Material.Fabric
			piece("Boot", 0.36, 0.75, 0.4, side * 0.3, 0.6, 0.3, LEATHER)
			piece("BootToe", 0.36, 0.3, 0.42, side * 0.3, 0.38, -0.08, LEATHER)
		end
		piece("CoatSeam", 0.03, 2.4, 0.02, 0, 3.35, -0.12, Kit.BLACK)
	end,
	-- A blanket, a flask, and a picture of somewhere with hills.
	Blanket = function(piece)
		for index = 0, 2 do
			piece("Blanket", 1.15, 0.24, 1.1, 0, 0.42 + index * 0.26, 0.1, if index == 1 then CLOTH else WOOL).Material = Enum.Material.Fabric
		end
		local flask = Kit.metal(piece("Flask", 0.85, 0.34, 0.34, -0.3, 5.42, 0.1, Kit.METAL))
		flask.CFrame *= CFrame.Angles(0, 0, math.pi / 2)
		flask.Shape = Enum.PartType.Cylinder
		piece("Picture", 0.62, 0.46, 0.02, 0.12, 3.6, 0.7, ENAMEL)
		piece("PictureSky", 0.54, 0.24, 0.02, 0.12, 3.67, 0.685, Color3.fromRGB(126, 146, 158))
		piece("PictureHill", 0.54, 0.14, 0.02, 0.12, 3.48, 0.685, Color3.fromRGB(74, 86, 66))
	end,
	-- A helmet over a packed bag.
	Helmet = function(piece)
		local helmet = piece("Helmet", 0.92, 0.8, 0.92, 0, 5.38, 0, CLOTH)
		helmet.Shape = Enum.PartType.Ball
		helmet.Size = Vector3.one * 0.86
		piece("HelmetRim", 0.92, 0.08, 0.94, 0, 5.12, 0, LEATHER)
		piece("Bag", 1.05, 1.7, 0.85, 0, 1.12, 0.15, CLOTH).Material = Enum.Material.Fabric
		piece("BagFlap", 1.1, 0.5, 0.92, 0, 1.85, 0.13, WOOL).Material = Enum.Material.Fabric
		for side = -1, 1, 2 do
			piece("BagStrap", 0.12, 1.5, 0.03, side * 0.28, 1.1, -0.3, LEATHER)
		end
	end,
	-- Cleared out. Only the hanger is left.
	Empty = function() end,
}

local function buildLocker(info: Rules.Locker)
	local size = Rules.LOCKER_SIZE
	local wide, tall, deep = size.X, size.Y, size.Z
	local model = Instance.new("Model")
	model.Name = "CrewLocker"
	local function piece(name: string, sx: number, sy: number, sz: number, x: number, y: number, z: number, color: Color3): Part
		return part(model, name, Vector3.new(sx, sy, sz), info.at * CFrame.new(x, y, z), color)
	end
	local thick = 0.08
	Kit.metal(piece("LockerBack", wide, tall, thick, 0, tall / 2, deep / 2 - thick / 2, INSIDE))
	for side = -1, 1, 2 do
		Kit.metal(piece("LockerSide", thick, tall, deep, side * (wide - thick) / 2, tall / 2, 0, LOCKER))
	end
	Kit.metal(piece("LockerTop", wide, thick, deep, 0, tall - thick / 2, 0, LOCKER))
	Kit.metal(piece("LockerFoot", wide, 0.24, deep - 0.1, 0, 0.12, 0.05, FRAME))
	Kit.metal(piece("LockerShelf", wide - 0.16, 0.06, deep - 0.3, 0, 4.96, 0.1, INSIDE))
	Kit.metal(piece("LockerRail", wide - 0.16, 0.08, 0.08, 0, 4.72, 0.1, Kit.METAL))
	Kit.metal(piece("Hanger", 0.8, 0.05, 0.05, 0, 4.6, 0.1, Kit.METAL))
	CONTENTS[info.holds](piece)
	-- One unseen block to bump into.
	unseen(Kit.solid(piece("LockerCase", wide, tall, deep, 0, tall / 2, 0, LOCKER)))

	-- The door and what is on it, which swings about its left edge.
	local front = -deep / 2 - 0.05
	local door = Kit.metal(piece("LockerDoor", wide - 0.06, tall - 0.34, 0.1, 0, tall / 2 + 0.11, front, LOCKER))
	local leaf = { door }
	for index = 0, 3 do
		table.insert(leaf, piece("LockerVent", 0.7, 0.06, 0.03, 0, tall - 0.95 - index * 0.17, front - 0.05, FRAME))
	end
	table.insert(leaf, Kit.metal(piece("LockerGrip", 0.1, 0.6, 0.14, wide / 2 - 0.24, 3.3, front - 0.1, Kit.METAL)))
	local tag = piece("LockerTag", 0.9, 0.24, 0.03, 0, tall - 1.95, front - 0.06, if info.name ~= "" then ENAMEL else Kit.DARK)
	if info.name ~= "" then
		Kit.lettering(Kit.face(tag, Enum.NormalId.Front, 80, 1), info.name, 0.08, 0.84, Color3.fromRGB(42, 43, 42))
	end
	table.insert(leaf, tag)

	local hinge = info.at * CFrame.new(-wide / 2, 0, front)
	local shut: { [BasePart]: CFrame } = {}
	for _, p in leaf do
		shut[p] = p.CFrame
	end
	local prompt = promptOn(door, "Locker", "Open", "LOCKER", "OpenLocker")
	door:SetAttribute("Open", false)
	door:AddTag("ComfortLocker")
	prompt.Triggered:Connect(function(player: Player)
		if not mayUse(player, info.at.Position + Vector3.new(0, 3, 0)) then
			return
		end
		local isOpen = not door:GetAttribute("Open")
		door:SetAttribute("Open", isOpen)
		prompt.ActionText = if isOpen then "Close" else "Open"
		-- In a few steps, or the middle of the door would cut the corner.
		local from = if isOpen then 0 else SWING
		local to = SWING - from
		task.spawn(function()
			for step = 1, 4 do
				if door:GetAttribute("Open") ~= isOpen then
					return
				end
				local turn = hinge * CFrame.Angles(0, from + (to - from) * step / 4, 0) * hinge:Inverse()
				for p, closed in shut do
					TweenService:Create(p, TweenInfo.new(0.11, Enum.EasingStyle.Linear), { CFrame = turn * closed }):Play()
				end
				task.wait(0.1)
			end
		end)
	end)
	model.Parent = folder
end

local function buildCupboard(at: CFrame)
	local blocks: { BasePart } = {
		Kit.metal(Kit.solid(part(folder, "Cupboard", Vector3.new(2.4, 2.7, 1.8), at * CFrame.new(0, 1.35, 0), STEEL))),
		part(folder, "CupboardTop", Vector3.new(2.46, 0.12, 1.9), at * CFrame.new(0, 2.76, 0), FRAME),
	}
	for side = -1, 1, 2 do
		table.insert(blocks, part(folder, "CupboardDoor", Vector3.new(1.1, 2.1, 0.08), at * CFrame.new(side * 0.58, 1.4, -0.92), Kit.DARK))
		table.insert(blocks, part(folder, "CupboardGrip", Vector3.new(0.08, 0.5, 0.12), at * CFrame.new(side * 0.16, 1.7, -0.98), Kit.METAL))
	end
	Props.stand("Cupboard", folder, at, blocks)
end

-- QUIET OR NOT -----------------------------------------------------------------------

local function isQuiet(): boolean
	return Hazards.count() == 0 and Rules.isQuiet(function(name)
		return round:GetAttribute(name)
	end, Workspace:GetServerTimeNow())
end

-- Hands free, on their feet, lights on.
local function clearAway()
	for _, player in Players:GetPlayers() do
		if mugOf(player) then
			Hands.away(player)
		end
	end
	standUp()
	for _, radio in radios do
		setRadio(radio, 0)
	end
	setLights("")
end

local function look()
	local now = os.clock()
	if not isQuiet() then
		quietSince = nil
		if isCalm then
			isCalm = false
			round:SetAttribute("Calm", false)
			clearAway()
		end
	elseif not quietSince then
		quietSince = now
	elseif not isCalm and now - quietSince >= Rules.CALM_AFTER then
		isCalm = true
		round:SetAttribute("Calm", true)
	end
end

-- A mug that was left somewhere, with nobody near to see it go.
local function tidy()
	local now = os.clock()
	for _, mug in mugs do
		local at = mug.at
		if not at or at == mug.home or now - mug.leftAt < Rules.LEFT_SECONDS then
			continue
		end
		local isSeen = false
		for _, player in Players:GetPlayers() do
			local _, root = bodyOf(player)
			isSeen = isSeen or (root ~= nil and (root.Position - at.Position).Magnitude < 12)
		end
		if not isSeen then
			sendHome(mug)
		end
	end
end

local function watch(player: Player)
	local function arrive(character: Model)
		local humanoid = character:WaitForChild("Humanoid", 20)
		if humanoid and humanoid:IsA("Humanoid") then
			humanoid.Died:Connect(function()
				loseMug(player)
			end)
		end
	end
	player.CharacterAdded:Connect(arrive)
	player.CharacterRemoving:Connect(function()
		loseMug(player)
	end)
	if player.Character then
		task.spawn(arrive, player.Character)
	end
end

local started = false

-- Once, after the room and before the round folder is shared.
function Comforts.build(room: Instance, newRound: Instance)
	if started then
		return
	end
	started = true
	round = newRound
	round:SetAttribute("Calm", false)
	folder = Instance.new("Folder")
	folder.Name = "Comforts"

	for _, at in Rules.CUPBOARDS do
		buildCupboard(at)
	end
	buildUrn(Rules.URN)
	buildFieldRadio(Rules.RADIO)
	for _, info in Rules.SWITCHES do
		buildSwitch(info)
	end
	setLights("")
	for _, info in Rules.LOCKERS do
		buildLocker(info)
	end
	for _, at in Rules.chairs() do
		buildChair(at)
	end
	local places = Rules.mugs(if Props.has("StationConsole") then 2.97 else 3.15)
	rests = places.rests
	local homes = places.homes
	if Config.BiggerBase then
		-- The control room has a chair and a radio of its own.
		local up = ControlRoom.comforts()
		buildChair(up.chair)
		buildRadio(up.radio, nil)
		table.insert(homes, up.mug)
		table.insert(rests, up.mug)
	end
	for _, home in homes do
		local mug: Mug = { home = home, at = nil, holder = nil, model = nil, sips = Rules.SIPS, leftAt = 0 }
		table.insert(mugs, mug)
		standMug(mug, home)
	end
	folder.Parent = room

	local remote = Instance.new("RemoteEvent")
	remote.Name = "ComfortSip"
	remote.Parent = ReplicatedStorage
	remote.OnServerEvent:Connect(sip)

	Players.PlayerAdded:Connect(watch)
	for _, player in Players:GetPlayers() do
		watch(player)
	end
	Players.PlayerRemoving:Connect(function(player: Player)
		loseMug(player)
		lastUse[player] = nil
		lastSip[player] = nil
	end)

	-- Trouble counts at once. Calm is looked for a few times a second.
	for _, name in { "Crises", "Hazards", "Blind", "State", "Outcome", "HuntOrder" } do
		round:GetAttributeChangedSignal(name):Connect(look)
	end
	task.spawn(function()
		while true do
			task.wait(STEP)
			look()
			tidy()
		end
	end)
end

return Comforts
