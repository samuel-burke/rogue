--!strict
-- The boxes EON hides its plugs in, on the server. Where they stand and what gives the
-- real ones away is in shared/PlugHide.luau, the seven ways to get one open in
-- shared/PlugWays.luau, how the arms stand in shared/PlugPose.luau, and what is seen and
-- heard in client/PlugFx.luau. Nest.luau has one of these for the machine it builds. Any
-- other place EON sits can have one too (docs/PLUG_FIGHTS.md):
--
--   PlugBoxes.build(options)            nothing stands there yet
--   PlugBoxes.step(boxes, dt, now)      every frame. The first time a plug may come out it
--                                       puts the boxes up
--   PlugBoxes.current(boxes)            the plug whose box is being opened
--   PlugBoxes.at(boxes)                 and where that box is
--   PlugBoxes.guardShot(boxes, a, b)    a drone has fired from there to there
--   PlugBoxes.took(boxes, plug)         it is out. The others move
--   PlugBoxes.stop(boxes)               no plug may come out now. The boxes stay
--   PlugBoxes.clear(boxes)              all of it gone. The next trip finds others
--
-- Shared, on the model it is built in: Trail (JSON, the last light on the trail), Lock
-- (JSON: the box that is being opened, the way, and `view` of the rules) and Voice (JSON).
-- On a box: Door ("Shut", "Open" or "Torn") and Path (JSON, how its cable runs). Times
-- are server times.
--
-- What it looks like is modelled (assets/eon). The parts here are what is bumped into, moved
-- and asked for, and what is seen as long as the models are not uploaded.

local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local PlugHide = require(ReplicatedStorage.Shared.PlugHide)
local PlugNames = require(ReplicatedStorage.Shared.PlugNames)
local PlugPose = require(ReplicatedStorage.Shared.PlugPose)
local PlugWays = require(ReplicatedStorage.Shared.PlugWays)
local Hands = require(script.Parent.Hands)
local DroneBody = require(script.Parent.DroneBody)
local Hazards = require(script.Parent.Hazards)
local HuntNews = require(script.Parent.HuntNews)
local PlugMoreGear = require(script.Parent.PlugMoreGear)
local Props = require(script.Parent.Props)
local Sidearm = require(script.Parent.Sidearm)

export type Person = { player: Player, root: BasePart, humanoid: Humanoid }
export type Hooks = {
	onOut: (plug: string, player: Player) -> (), -- it is theirs. Call `took` if it counts
	onCall: (count: number) -> (), -- it wants guards
	onHurt: (player: Player, way: Vector3) -> (), -- after the damage. `way` is where they fly
	isBlocked: (from: Vector3, to: Vector3) -> boolean, -- something solid in between
	car: (() -> BasePart?)?, -- for the rope
	ignore: (() -> { Instance })?, -- what is not in the way of a box
}
export type Options = {
	model: Model,
	at: () -> CFrame,
	site: PlugHide.Site,
	bag: PlugHide.Bag, -- the same one all game long
	fuse: Vector3, -- where on the machine it sits
	hooks: Hooks,
}
export type Now = {
	people: { Person }, -- out there, on foot
	plugs: { string }, -- still in
	goOn: boolean, -- one more may come out
	isSet: boolean, -- the machine stays where it is: the boxes can stand there, dark
	locked: string?, -- in none of them until another one is out
	start: boolean, -- and a box may be opened: nobody is shooting
	isQuiet: boolean, -- nobody should have to fire a shot
	guards: number,
	pulled: number,
	fury: number,
	level: number?, -- in place of what those two make (Studio)
}
type Stand = { model: Model, frame: CFrame, room: number, door: BasePart, lamps: { BasePart }, light: PointLight, prompt: ProximityPrompt, label: TextLabel, plug: { BasePart }, own: Model?, take: ProximityPrompt, look: string }
type Piece = { gear: PlugWays.Gear, part: BasePart, model: Model?, prompt: ProximityPrompt? }
export type Boxes = {
	options: Options,
	random: Random,
	hide: PlugHide.Hide?,
	stands: { Stand },
	folder: Folder,
	fuse: { model: Model, part: BasePart }?,
	courier: Hazards.Drone?,
	courierHits: number,
	-- The one that is being opened.
	open: number?,
	plug: string?,
	fight: PlugWays.Fight?,
	pieces: { [string]: Piece },
	rope: RopeConstraint?,
	ropeEnd: Attachment?,
	load: Player?, -- who carries something of it
	grip: Weld?,
	hurt: number,
	calls: number,
	now: Now?,
	goesOn: boolean,
	awayFor: number,
	number: number, -- of the last light on the trail
}

local STEEL = Color3.fromRGB(96, 102, 110)
local DARK = Color3.fromRGB(38, 40, 44)
local PAINT = Color3.fromRGB(88, 96, 78) -- worn army green
local ARM = Color3.fromRGB(168, 112, 34) -- worn machine yellow
local RUBBER = Color3.fromRGB(22, 23, 26)
local DEAD = Color3.fromRGB(20, 21, 24)
local IDLE = Color3.fromRGB(235, 225, 205)
local RED = Color3.fromRGB(255, 52, 34)
local AMBER = Color3.fromRGB(255, 158, 58)
local STENCIL = Color3.fromRGB(214, 206, 186)
local FONT = Font.new("rbxasset://fonts/families/RobotoCondensed.json", Enum.FontWeight.Bold)
local LAG, LAG_MOST = 0.04, 0.25
local CABLE = 4 -- how long a piece of it is (assets/eon)
local HEAVY = 0.62 -- how fast somebody with a battery moves, and with the hook
local ROPED = 0.85
local LEFT_ALONE = 6 -- seconds with nobody there, and it waits
local NEAR = 60
local LEAST_ROOM = 6
local COURIER_HIGH = 10.5
local COURIER_HITS = 5
local OUT = CFrame.Angles(0, math.rad(90), 0) -- a cylinder that lies along Z
local UPRIGHT = CFrame.Angles(0, 0, math.rad(90))
local BOX = PlugWays.BOX
local FACE = -BOX.Z / 2

local PlugBoxes = {}
-- Which of its tips command has given. Until that kind has been beaten once.
local known: { [string]: boolean } = {}

-- BUILDING ----------------------------------------------------------------------------------

local function part(parent: Instance, name: string, size: Vector3, at: CFrame, color: Color3, material: Enum.Material?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = true
	p.Size = size
	p.CFrame = at
	p.Color = color
	p.Material = material or Enum.Material.Metal
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

-- What is modelled shows itself (assets/eon). What is on it stays: words, light, a prompt.
local function unseen(...: BasePart)
	for _, p in { ... } do
		p.Transparency = 1
		p.CastShadow = false
	end
end

local function round(p: Part): Part
	p.Shape = Enum.PartType.Cylinder
	return p
end

local function solid(p: Part): Part
	p.CanCollide = true
	p.CanQuery = true
	return p
end

local function write(plate: BasePart, face: Enum.NormalId, text: string, size: number, color: Color3): TextLabel
	local gui = Instance.new("SurfaceGui")
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	gui.LightInfluence = 0.6
	gui.Parent = plate
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.FontFace = FONT
	label.TextSize = size
	label.TextColor3 = color
	label.Text = text
	label.Parent = gui
	return label
end

local function press(parent: BasePart, words: string, about: string, reach: number, onPress: (Player) -> ()): ProximityPrompt
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = words
	prompt.ObjectText = about
	prompt.HoldDuration = 0 -- never held: nothing here is won by waiting
	prompt.MaxActivationDistance = reach
	prompt.RequiresLineOfSight = false
	prompt.Enabled = false
	prompt.Parent = parent
	prompt.Triggered:Connect(function(player: Player)
		if prompt.Enabled then
			onPress(player)
		end
	end)
	return prompt
end

-- A cable along the ground, from the machine round to the back of a box: how it runs, in
-- the machine's own space.
local function pathOf(from: Vector3, box: CFrame, index: number): { Vector3 }
	local back = box * Vector3.new(0, 0.2, BOX.Z / 2)
	local behind = box * Vector3.new(0, 0.2, BOX.Z / 2 + 1.6)
	local lane = from + Vector3.new((index % 4 - 1.5) * 0.7, 0.2, -1 - index * 0.35)
	local corner = Vector3.new(lane.X + (behind.X - lane.X) * 0.45, 0.2, lane.Z + (behind.Z - lane.Z) * 0.2)
	return { from + Vector3.new(0, 0.2, 0), lane, corner, behind, back }
end

-- The same as a model, dark: only the light that runs along it may be seen on it.
local function darkCable(parent: Instance, a: Vector3, b: Vector3): boolean
	local run = Props.run("EonCable", parent, a, b, CABLE, DEAD)
	for _, piece in run or {} do
		local line = Props.layer(piece, "Glow")
		if line then
			line:Destroy()
		end
	end
	return run ~= nil
end

local function buildCable(parent: Instance, frame: CFrame, path: { Vector3 })
	for index = 1, #path - 1 do
		local a, b = frame * path[index], frame * path[index + 1]
		local long = (b - a).Magnitude
		if long > 0.05 and not darkCable(parent, a, b) then
			local p = round(part(parent, "TrailCable", Vector3.new(long + 0.2, 0.36, 0.36), CFrame.lookAt((a + b) / 2, b) * OUT, RUBBER, Enum.Material.SmoothPlastic))
			p.CastShadow = false
		end
	end
end

local onOpen: (boxes: Boxes, index: number, player: Player) -> ()
local onTake: (boxes: Boxes, index: number, player: Player) -> ()

-- Open ground before a door, as far as that. A wall, a mast or a car stops it, and then
-- only a way that fits in there comes up (PlugWays.NEEDS).
local function roomAt(boxes: Boxes, frame: CFrame, most: number): number
	local room = LEAST_ROOM
	while room < most and PlugBoxes.isClear(boxes, frame * CFrame.new(0, 2.8, FACE - room - 1), Vector3.new(5, 4, 1.8)) do
		room += 2
	end
	return math.min(room, most)
end

local function buildStand(boxes: Boxes, index: number, spot: PlugHide.Spot, hasCable: boolean): Stand
	local base = boxes.options.at()
	local own = PlugHide.frame(spot)
	local frame = base * own
	local model = Instance.new("Model")
	model.Name = "PlugBox"
	model:SetAttribute("Number", index)
	model:SetAttribute("Door", "Shut")
	local mark = part(model, "BoxFrame", Vector3.one, frame, DARK)
	mark.Transparency = 1
	mark.CastShadow = false
	model.PrimaryPart = mark
	local blocks: { BasePart } = {}
	local function block(p: Part): Part
		table.insert(blocks, p)
		return p
	end
	part(model, "Pad", Vector3.new(BOX.X + 1.2, 0.3, BOX.Z + 1.2), frame * CFrame.new(0, 0.1, 0), Color3.fromRGB(112, 114, 116), Enum.Material.Concrete)
	local thick = 0.35
	local high = BOX.Y / 2 + 0.2
	block(solid(part(model, "Back", Vector3.new(BOX.X, BOX.Y, thick), frame * CFrame.new(0, high, BOX.Z / 2 - thick / 2), PAINT)))
	for _, side in { -1, 1 } do
		block(solid(part(model, "Side", Vector3.new(thick, BOX.Y, BOX.Z), frame * CFrame.new(side * (BOX.X / 2 - thick / 2), high, 0), PAINT)))
		-- Ribs, and a vent.
		block(part(model, "Rib", Vector3.new(0.12, BOX.Y - 0.6, 0.3), frame * CFrame.new(side * (BOX.X / 2 + 0.05), high, 0.8), PAINT))
		block(part(model, "Vent", Vector3.new(0.1, 1.1, 1.3), frame * CFrame.new(side * (BOX.X / 2 + 0.03), high + 1.8, -0.4), DARK, Enum.Material.DiamondPlate))
	end
	block(solid(part(model, "Roof", Vector3.new(BOX.X + 0.3, 0.35, BOX.Z + 0.3), frame * CFrame.new(0, BOX.Y + 0.2, 0), PAINT)))
	block(part(model, "Floor", Vector3.new(BOX.X - 0.5, 0.3, BOX.Z - 0.4), frame * CFrame.new(0, 0.4, 0), DARK))
	block(part(model, "Inside", Vector3.new(BOX.X - 0.8, BOX.Y - 0.8, 0.1), frame * CFrame.new(0, high, 0.9), DARK))
	local door = solid(part(model, "Door", Vector3.new(BOX.X - 0.3, BOX.Y - 0.3, 0.3), frame * CFrame.new(0, high, FACE - 0.05), PAINT))
	door:SetAttribute("Home", door.CFrame)
	local number = part(model, "Number", Vector3.new(2.2, 1.5, 0.05), frame * CFrame.new(0, high + 1.6, FACE - 0.23), PAINT)
	number.Transparency = 1
	write(number, Enum.NormalId.Front, tostring(index), 62, STENCIL)
	-- What it turns out to be is written over the door.
	local head = part(model, "Head", Vector3.new(BOX.X - 0.4, 0.95, 0.3), frame * CFrame.new(0, BOX.Y + 0.85, FACE + 0.3), DEAD)
	local label = write(head, Enum.NormalId.Front, "", 34, STENCIL)
	-- A lamp that can be seen from all round.
	block(round(part(model, "LampFoot", Vector3.new(0.3, 1.2, 1.2), frame * CFrame.new(0, BOX.Y + 0.5, 0.7) * UPRIGHT, DARK)))
	local lamp = round(part(model, "BoxLamp", Vector3.new(0.9, 0.85, 0.85), frame * CFrame.new(0, BOX.Y + 1.1, 0.7) * UPRIGHT, IDLE, Enum.Material.Neon))
	lamp.CastShadow = false
	local light = Instance.new("PointLight")
	light.Color = IDLE
	light.Range = 13
	light.Brightness = 1.2
	light.Shadows = false
	light.Parent = lamp
	-- The plug, behind the door.
	local plug = round(part(model, "Plug", Vector3.new(1.3, 1.6, 1.6), frame * CFrame.new(PlugWays.PLUG) * OUT, DARK, Enum.Material.Neon))
	local handle = part(model, "Handle", Vector3.new(1.9, 0.4, 0.4), frame * CFrame.new(PlugWays.PLUG + Vector3.new(0, 0, -0.85)), DARK)
	plug.Transparency, handle.Transparency = 1, 1
	local lamps: { BasePart } = { lamp }
	local look = Props.stand("EonBox", model, frame, blocks)
	if look then
		-- The words over the door stay, and the lamp stays for its light.
		unseen(head, lamp)
		local glass = Props.layer(look, "Lamp")
		if glass then
			glass.Color = IDLE
			table.insert(lamps, glass)
		end
	end
	if Props.fit("EonDoor", door, CFrame.identity) then
		unseen(door)
	end
	if hasCable then
		local path = pathOf(boxes.options.site.from, own, index)
		buildCable(model, base, path)
		local list = {}
		for step, p in path do
			list[step] = { math.round(p.X * 100) / 100, math.round(p.Y * 100) / 100, math.round(p.Z * 100) / 100 }
		end
		model:SetAttribute("Path", HttpService:JSONEncode(list))
	end
	model.Parent = boxes.folder
	return {
		model = model,
		frame = frame,
		room = roomAt(boxes, frame, spot.room),
		door = door,
		lamps = lamps,
		light = light,
		prompt = press(door, "Open it", `BOX {index}`, PlugHide.REACH, function(player: Player)
			onOpen(boxes, index, player)
		end),
		label = label,
		plug = { plug, handle },
		own = nil,
		take = press(plug, "Take it", "", PlugWays.TAKE_REACH, function(player: Player)
			onTake(boxes, index, player)
		end),
		look = "Idle",
	}
end

local function setLamp(stand: Stand, look: string)
	if stand.look == look then
		return
	end
	stand.look = look
	local name = PlugNames.BY[look]
	local color = if name then name.color elseif look == "Idle" then IDLE elseif look == "Alarm" then RED else DEAD
	for _, lamp in stand.lamps do
		lamp.Color = color
		lamp.Material = if look == "Off" then Enum.Material.SmoothPlastic else Enum.Material.Neon
	end
	stand.light.Enabled = look ~= "Off"
	stand.light.Color = color
	stand.light.Range = if look == "Idle" then 13 else 24
	stand.light.Brightness = if look == "Idle" then 1.2 else 4
end

-- The plug hangs there in its colour, or there is none.
local function setPlug(stand: Stand, color: Color3?)
	if stand.own then
		stand.own:Destroy()
		stand.own = nil
	end
	local isShown = color ~= nil
	if color then
		stand.plug[1].Color = color
		stand.own = Props.place("EonPlug", stand.model, stand.frame * CFrame.new(PlugWays.PLUG), color)
		isShown = stand.own == nil
	end
	for _, p in stand.plug do
		p.Transparency = if isShown then 0 else 1
	end
end

local function setDoor(stand: Stand, how: string)
	stand.model:SetAttribute("Door", how)
	stand.door.CanCollide = how == "Shut"
	stand.door.CanQuery = how == "Shut"
end

-- WHAT EVERY SCREEN KNOWS --------------------------------------------------------------------

local function share(boxes: Boxes, name: string, value: { [string]: any }?)
	local text = if value then HttpService:JSONEncode(value) else ""
	if boxes.options.model:GetAttribute(name) ~= text then
		boxes.options.model:SetAttribute(name, text)
	end
end

local function hundredth(value: number): number
	return math.round(value * 100) / 100
end

local function shareLock(boxes: Boxes)
	local fight = boxes.fight
	if not fight or not boxes.open then
		share(boxes, "Lock", nil)
		return
	end
	share(boxes, "Lock", {
		box = boxes.open,
		plug = boxes.plug,
		way = fight.way,
		isFree = fight.isFree,
		zero = hundredth(Workspace:GetServerTimeNow() - fight.clock), -- when its clock was at 0
		view = PlugWays.view(fight),
	})
end

local function sound(boxes: Boxes, name: string, at: Vector3)
	boxes.number += 1
	share(boxes, "Noise", { n = boxes.number, name = name, x = hundredth(at.X), y = hundredth(at.Y), z = hundredth(at.Z) })
end

-- WHAT EACH WAY NEEDS -------------------------------------------------------------------------

-- One arm at rest. The client moves everything in the folder "Moves" by its name.
local function buildArm(parent: Instance, frame: CFrame, name: string): (Model, BasePart)
	local pose = PlugPose.rest(name)
	local hub = Instance.new("Model")
	hub.Name = name .. "Hub"
	local from = frame * CFrame.new(pose.shoulder)
	local body: BasePart
	if name == "Low" then
		local foot = round(part(parent, "ArmFoot", Vector3.new(0.35, 2.6, 2.6), frame * CFrame.new(PlugWays.LOW_ARM + Vector3.new(0, 0.18, 0)) * UPRIGHT, DARK, Enum.Material.DiamondPlate))
		local post = round(part(parent, "ArmPost", Vector3.new(1.3, 1.5, 1.5), frame * CFrame.new(PlugWays.LOW_ARM + Vector3.new(0, 0.9, 0)) * UPRIGHT, ARM))
		Props.stand("EonArm", parent, frame * CFrame.new(PlugWays.LOW_ARM), { foot, post })
		body = Props.swap("EonLowHub", round(part(hub, "Hub", Vector3.new(1.7, 1.5, 1.5), from, STEEL)))
	else
		local foot = part(parent, "ArmFoot", Vector3.new(2.6, 0.9, 2), frame * CFrame.new(PlugWays.HIGH_ARM + Vector3.new(0, -0.9, 0.5)), DARK, Enum.Material.DiamondPlate)
		-- The same foot, flatter, on the roof.
		local at = frame * CFrame.new(PlugWays.HIGH_ARM + Vector3.new(0, -1.1, 0))
		Props.stretch(Props.stand("EonArm", parent, at, { foot }), at, Vector3.new(0.9, 0.7, 0.9))
		body = Props.swap("EonHighHub", round(part(hub, "Hub", Vector3.new(1.9, 1.4, 1.4), from, STEEL)))
	end
	round(part(hub, "Joint", Vector3.new(body.Size.X + 0.24, 0.7, 0.7), from, RED, Enum.Material.Neon))
	hub.PrimaryPart = body
	hub.Parent = parent

	local moves = Instance.new("Folder")
	moves.Name = name .. "Moves"
	local function boom(label: string, a: Vector3, b: Vector3, thick: number)
		local at = CFrame.lookAt(frame * ((a + b) / 2), frame * b)
		Props.swap("Eon" .. label, part(moves, label, Vector3.new(thick, thick * 1.25, (b - a).Magnitude), at, ARM))
		-- The piston under it.
		round(part(moves, label .. "Rod", Vector3.new((b - a).Magnitude * 0.7, 0.24, 0.24), at * CFrame.new(0, -thick * 0.9, 0) * OUT, STEEL))
	end
	boom("Upper", pose.shoulder, pose.elbow, 0.85)
	boom("Fore", pose.elbow, pose.claw, 0.62)
	Props.swap("EonElbow", round(part(moves, "Elbow", Vector3.new(1.3, 1.15, 1.15), frame * CFrame.new(pose.elbow), DARK)))
	Props.swap("EonWrist", round(part(moves, "Wrist", Vector3.new(0.9, 0.9, 0.9), frame * CFrame.new(pose.claw), DARK)))
	for index = 1, 3 do
		Props.swap("EonClaw", part(moves, `Claw{index}`, Vector3.new(0.28, 0.34, 1.5), frame * CFrame.new(pose.claw), STEEL))
	end
	moves.Parent = parent
	return hub, body
end

local function buildBolt(parent: Instance, frame: CFrame, gear: PlugWays.Gear): (Model, BasePart)
	local model = Instance.new("Model")
	model.Name = gear.key
	local at = frame * CFrame.new(gear.at)
	Props.stand("EonBolt", model, at, { round(part(model, "Ring", Vector3.new(0.2, 1.5, 1.5), at * CFrame.new(0, 0, 0.12) * OUT, DARK)) })
	local body = Props.swap("EonBoltHead", round(part(model, "Bolt", Vector3.new(0.5, 1.05, 1.05), at * OUT, STEEL, Enum.Material.Neon)))
	model.PrimaryPart = body
	model.Parent = parent
	return model, body
end

local function buildEye(parent: Instance, frame: CFrame, gear: PlugWays.Gear): (Model, BasePart)
	local at = frame * CFrame.new(gear.at)
	local mast = part(parent, "EyeMast", Vector3.new(0.5, 1.9, 0.5), at * CFrame.new(0, -1.3, 0.5), DARK)
	local model = Instance.new("Model")
	model.Name = "EyeTarget"
	local rim = round(part(model, "EyeRim", Vector3.new(0.9, 2.5, 2.5), at * CFrame.new(0, 0, 0.35) * OUT, DARK))
	-- The eye of the machine, smaller, and this one has its own glass.
	local back = at * CFrame.new(0, 0, 0.6)
	local head = Props.stand("EonEye", model, back, { rim, mast })
	Props.stretch(head, back, Vector3.one * 0.85)
	local own = Props.layer(head, "Glow")
	if own then
		own:Destroy()
	end
	local body = Props.swap("EonLens", round(part(model, "Eye", Vector3.new(0.7, 1.9, 1.9), at * OUT, PlugNames.BY.RADAR.color, Enum.Material.Neon)))
	model.PrimaryPart = body
	model.Parent = parent
	return model, body
end

local function buildSwitch(parent: Instance, frame: CFrame, gear: PlugWays.Gear): BasePart
	local at = frame * CFrame.new(gear.at)
	local foot = part(parent, "SwitchFoot", Vector3.new(1.7, 0.2, 1.7), at * CFrame.new(0, 0.1, 0), STEEL, Enum.Material.DiamondPlate)
	local post = solid(part(parent, "SwitchPost", Vector3.new(0.9, 2.7, 0.9), at * CFrame.new(0, 1.4, 0), DARK))
	Props.stand("EonSwitch", parent, at, { foot, post })
	local top = Props.swap("EonBoltHead", round(part(parent, "Switch", Vector3.new(0.5, 1.1, 1.1), at * CFrame.new(0, 3, 0) * UPRIGHT, RED, Enum.Material.Neon)))
	top:SetAttribute("Key", gear.key)
	return top
end

local function buildCablePost(parent: Instance, frame: CFrame, gear: PlugWays.Gear, index: number): BasePart
	local at = frame * CFrame.new(gear.at)
	local box = solid(part(parent, "CablePost", Vector3.new(1.4, 3.1, 1.1), at * CFrame.new(0, 1.55, 0), DARK))
	local foot = part(parent, "PostFoot", Vector3.new(1.9, 0.2, 1.6), at * CFrame.new(0, 0.1, 0), STEEL, Enum.Material.DiamondPlate)
	local model = Props.stand("EonPost", parent, at, { box, foot })
	local lamp = part(parent, "CableLamp", Vector3.new(1, 0.34, 0.14), at * CFrame.new(0, 2.7, -0.58), DEAD, Enum.Material.SmoothPlastic)
	lamp.CastShadow = false
	lamp:SetAttribute("Cable", index)
	local plate = part(parent, "CableNumber", Vector3.new(1.3, 1.5, 0.05), at * CFrame.new(0, 1.6, -0.56), DARK)
	write(plate, Enum.NormalId.Front, tostring(index), 58, STENCIL)
	if model then
		unseen(plate)
	end
	-- Out of its back, and into the box.
	local a, b = frame * (gear.at + Vector3.new(0, 0.5, 0.5)), frame * Vector3.new(math.sign(gear.at.X) * BOX.X / 2, 1 + index * 0.35, 0.6)
	if not darkCable(parent, a, b) then
		round(part(parent, "VoiceCable", Vector3.new((b - a).Magnitude, 0.34, 0.34), CFrame.lookAt((a + b) / 2, b) * OUT, RUBBER, Enum.Material.SmoothPlastic)):SetAttribute("Cable", index)
	end
	return box
end

local function buildBattery(parent: Instance, frame: CFrame, gear: PlugWays.Gear, bars: number): BasePart
	local at = frame * CFrame.new(gear.at) * CFrame.new(0, 0.85, 0) * CFrame.Angles(0, math.rad(math.round(gear.at.X * 37) % 360), 0)
	local body = part(parent, gear.key, Vector3.new(2.2, 1.6, 1.2), at, DARK, Enum.Material.SmoothPlastic)
	body.Massless = true
	if Props.fit("EonBattery", body, CFrame.identity) then
		unseen(body)
	end
	-- The gauge, on one side only: it has to be looked at.
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	gui.LightInfluence = 0
	gui.Parent = body
	for index = 1, 4 do
		local bar = Instance.new("Frame")
		bar.Name = `Bar{index}`
		bar.BorderSizePixel = 0
		bar.Size = UDim2.fromOffset(13, 34)
		bar.Position = UDim2.fromOffset(9 + (index - 1) * 18, 15)
		bar.BackgroundColor3 = if index > bars then Color3.fromRGB(48, 50, 54) elseif bars >= 4 then Color3.fromRGB(110, 230, 120) else RED
		bar.Parent = gui
	end
	return body
end

local function attach(target: BasePart, at: Vector3): Attachment
	local a = Instance.new("Attachment")
	a.Position = at
	a.Parent = target
	return a
end

-- THE LOCK ----------------------------------------------------------------------------------------

local onEvents: (boxes: Boxes, fight: PlugWays.Fight, events: { PlugWays.Event }) -> ()

local function byId(boxes: Boxes, id: number): Person?
	for _, person in if boxes.now then boxes.now.people else {} do
		if person.player.UserId == id then
			return person
		end
	end
	return nil
end

local function isTracked(piece: Piece): boolean
	return piece.model ~= nil and piece.gear.kind == "Shoot"
end

-- Out of somebody's hands, without asking the rules.
local function letGo(boxes: Boxes)
	local player = boxes.load
	boxes.load = nil
	if boxes.grip then
		local held = boxes.grip.Part1
		boxes.grip:Destroy()
		boxes.grip = nil
		if held then
			held.Anchored = true
			-- Down on the ground, and not on its side.
			local at = held.Position
			held.CFrame = CFrame.new(at.X, boxes.options.at().Y + 0.85, at.Z)
		end
	end
	if player then
		player:SetAttribute("Burden", nil)
	end
end

-- The rope goes to whoever has the hook, or to the car.
local function tie(boxes: Boxes, target: BasePart?, at: Vector3, long: number)
	if boxes.ropeEnd then
		boxes.ropeEnd:Destroy()
		boxes.ropeEnd = nil
	end
	local rope = boxes.rope
	if not rope then
		return
	end
	rope.Enabled = target ~= nil
	rope.Visible = target ~= nil
	if target then
		boxes.ropeEnd = attach(target, at)
		rope.Attachment1 = boxes.ropeEnd
		rope.Length = long
	end
end

local function carOf(boxes: Boxes): BasePart?
	local get = boxes.options.hooks.car
	return if get then get() else nil
end

-- Everything of the way, gone. The box stays.
local function closeLock(boxes: Boxes)
	local fight = boxes.fight
	boxes.fight = nil
	boxes.open = nil
	boxes.plug = nil
	letGo(boxes)
	tie(boxes, nil, Vector3.zero, 0)
	boxes.rope = nil
	for _, piece in boxes.pieces do
		if piece.model and isTracked(piece) then
			Sidearm.drop(piece.model)
		end
	end
	table.clear(boxes.pieces)
	local gear = boxes.folder:FindFirstChild("LockGear")
	if gear then
		gear:Destroy()
	end
	if fight then
		share(boxes, "Voice", nil)
	end
	shareLock(boxes)
end

local function events(boxes: Boxes, fight: PlugWays.Fight, run: ({ PlugWays.Event }) -> boolean): boolean
	local list: { PlugWays.Event } = {}
	local isDone = run(list)
	onEvents(boxes, fight, list)
	return isDone
end

local function bodiesOf(boxes: Boxes, stand: Stand, fight: PlugWays.Fight): { PlugWays.Body }
	local lamp = stand.frame * PlugWays.LAMP_AT
	local list: { PlugWays.Body } = {}
	for _, person in if boxes.now then boxes.now.people else {} do
		local at = person.root.Position
		table.insert(list, {
			id = person.player.UserId,
			at = stand.frame:PointToObjectSpace(at),
			lag = LAG + math.clamp(person.player:GetNetworkPing(), 0, LAG_MOST),
			isHidden = ((fight.way == "Light" and PlugWays.isLit(fight.light)) or (fight.way == "Shutters" and fight.more.tell ~= nil)) and boxes.options.hooks.isBlocked(lamp, at),
		})
	end
	return list
end

-- Into somebody's arms: the hook, or a battery.
local function carry(boxes: Boxes, fight: PlugWays.Fight, player: Player, piece: Piece)
	local character = player.Character
	local torso = character and character:FindFirstChild("UpperTorso")
	if not torso or not torso:IsA("BasePart") then
		return
	end
	Hands.load(player, if fight.way == "Tow" then "HOOK" else "BATTERY", function()
		if boxes.load == player then
			local at = if boxes.open and boxes.stands[boxes.open] then boxes.stands[boxes.open].frame:PointToObjectSpace(torso.Position) else nil
			letGo(boxes)
			if boxes.fight == fight then
				events(boxes, fight, function(list)
					PlugWays.drop(fight, at, list)
					return true
				end)
				tie(boxes, nil, Vector3.zero, 0)
			end
		end
	end)
	boxes.load = player
	player:SetAttribute("Burden", if fight.way == "Tow" then ROPED else HEAVY)
	if fight.way == "Tow" then
		tie(boxes, torso, Vector3.new(0, -0.4, -1.2), PlugWays.ROPE_MOST + 8)
	else
		local held = piece.part
		local offset = CFrame.new(0, -0.1, -1.7)
		held.CFrame = torso.CFrame * offset
		local joint = Instance.new("Weld")
		joint.Part0 = torso
		joint.Part1 = held
		joint.C0 = offset
		joint.Parent = held
		boxes.grip = joint
		held.Anchored = false
	end
end

local function begin(boxes: Boxes, index: number, plug: string)
	local now, hide = boxes.now, boxes.hide
	if not now or not hide then
		return
	end
	local stand = boxes.stands[index]
	local site = { hasCar = hide.site.hasCar and carOf(boxes) ~= nil, hasSky = hide.site.hasSky, isQuiet = now.isQuiet or hide.site.isQuiet }
	-- In Studio, on Workspace: PlugWay = "Tow" and so on makes every box that one.
	local forced = Workspace:GetAttribute("PlugWay")
	local way = if type(forced) == "string" and table.find(PlugWays.ALL, forced)
		then forced
		else PlugHide.takeWay(boxes.options.bag, PlugWays.ALL, boxes.random, function(name: string): boolean
			return PlugWays.fits(name, stand.room, site)
		end) or "Liar"
	local level = now.level or PlugHide.levelOf(now.pulled, now.fury, boxes.options.bag.form)
	local fight = PlugWays.new(way, level, #now.people, stand.room, boxes.random, function(at: Vector3): boolean
		-- isClear does not see the other boxes.
		for other, one in boxes.stands do
			if other ~= index and (one.frame:PointToObjectSpace(stand.frame * at) * Vector3.new(1, 0, 1)).Magnitude < BOX.X / 2 + 1.8 then
				return false
			end
		end
		return PlugBoxes.isClear(boxes, stand.frame * CFrame.new(at + Vector3.new(0, 2.2, 0)), Vector3.new(2.2, 3.2, 2.2))
	end)
	boxes.open, boxes.plug, boxes.fight = index, plug, fight
	boxes.hurt, boxes.awayFor = 0, 0
	stand.label.Text = PlugNames.BY[plug].sign
	stand.label.TextColor3 = PlugNames.BY[plug].color

	local gear = Instance.new("Folder")
	gear.Name = "LockGear"
	gear.Parent = boxes.folder
	for order, one in PlugWays.gear(fight) do
		local model: Model?, body: BasePart
		if fight.way == "Arms" then
			model, body = buildArm(gear, stand.frame, one.key)
		elseif fight.way == "Bolts" then
			model, body = buildBolt(gear, stand.frame, one)
		elseif one.key == "Eye" then
			model, body = buildEye(gear, stand.frame, one)
		elseif fight.way == "Light" then
			body = buildSwitch(gear, stand.frame, one)
		elseif fight.way == "Liar" then
			body = buildCablePost(gear, stand.frame, one, order)
		elseif fight.way == "Battery" then
			body = buildBattery(gear, stand.frame, one, PlugWays.view(fight).batteries[order].bars)
		elseif fight.more then
			local a, b = PlugMoreGear.build(gear, stand.frame, fight, one, order)
			model, body = a, b :: BasePart
		else
			body = round(part(gear, "Hook", Vector3.new(0.4, 1.5, 1.5), stand.frame * CFrame.new(one.at) * UPRIGHT, AMBER))
			-- A rope that is wound up on the door until somebody takes it.
			round(part(gear, "Coil", Vector3.new(0.7, 2.4, 2.4), stand.frame * CFrame.new(one.at + Vector3.new(0, 0, 0.2)) * OUT, RUBBER, Enum.Material.Fabric))
		end
		local piece: Piece = { gear = one, part = body, model = model, prompt = nil }
		if one.kind == "Press" then
			local about = PlugMoreGear.ABOUT[fight.way] or if fight.way == "Liar" then `CABLE {order}` elseif fight.way == "Light" then "SWITCH" elseif fight.way == "Tow" then "ROPE" else "BATTERY"
			piece.prompt = press(body, one.words or "Press it", about, if fight.way == "Tow" then 8 else 6, function(player: Player)
				if boxes.fight ~= fight or not Hands.canTake(player) then
					return
				end
				local isDone = events(boxes, fight, function(list)
					return PlugWays.press(fight, player.UserId, one.key, list)
				end)
				if isDone and boxes.fight == fight and (fight.way == "Tow" or fight.way == "Battery") then
					carry(boxes, fight, player, piece)
				end
			end)
		elseif model then
			local target = model
			Sidearm.track(target, body, function(player: Player, blow: any)
				if boxes.fight == fight then
					events(boxes, fight, function(list)
						local from = if blow.from then stand.frame:PointToObjectSpace(blow.from) else nil
						return PlugWays.shoot(fight, one.key, blow.much, bodiesOf(boxes, stand, fight), list, from, player.UserId)
					end)
				end
			end, { weak = if fight.way == "Arms" then "Joint" else nil, takesBlow = true })
		end
		boxes.pieces[one.key] = piece
	end
	if fight.way == "Tow" then
		local rope = Instance.new("RopeConstraint")
		rope.Attachment0 = attach(stand.door, Vector3.new(0, -0.4, -0.3))
		rope.Thickness = 0.24
		rope.Color = BrickColor.new("Black")
		rope.Restitution = 0
		rope.Enabled = false
		rope.Parent = gear
		boxes.rope = rope
	elseif fight.way == "Crossfire" then
		-- Plates over the door, that only their guns get through.
		for row = 1, 3 do
			Props.swap("EonPlate", part(gear, "Plate", Vector3.new(BOX.X - 0.1, 2, 0.35), stand.frame * CFrame.new(0, 0.2 + (row - 0.5) * 2.3, FACE - 0.4), STEEL, Enum.Material.DiamondPlate)):SetAttribute("Row", row)
		end
	end
	if not known[fight.way] then
		HuntNews.say(PlugNames.WAY_TIPS[fight.way], "Plain")
	end
	sound(boxes, "LockOut", stand.frame.Position)
	shareLock(boxes)
end

-- WHAT COMES BACK OF THE RULES --------------------------------------------------------------------

local function openUp(boxes: Boxes, fight: PlugWays.Fight)
	local index = boxes.open
	local stand = if index then boxes.stands[index] else nil
	if not stand or not index then
		return
	end
	known[fight.way] = true
	PlugHide.judge(boxes.options.bag, fight.clock, boxes.hurt)
	for _, piece in boxes.pieces do
		if piece.prompt then
			piece.prompt.Enabled = false
		end
		if piece.model and isTracked(piece) then
			Sidearm.drop(piece.model)
		end
	end
	tie(boxes, nil, Vector3.zero, 0)
	setDoor(stand, if fight.way == "Tow" then "Torn" else "Open")
	-- What hung on the door goes with it.
	local gear = boxes.folder:FindFirstChild("LockGear")
	for _, name in { "Hook", "Coil", "Plate" } do
		local item = gear and gear:FindFirstChild(name)
		while item and gear do
			item:Destroy()
			item = gear:FindFirstChild(name)
		end
	end
	local color = PlugNames.BY[boxes.plug :: string].color
	setPlug(stand, color)
	stand.take.ObjectText = PlugNames.BY[boxes.plug :: string].sign
	share(boxes, "Voice", nil)
	sound(boxes, "DoorFree", stand.frame.Position)
	shareLock(boxes)
end

onEvents = function(boxes: Boxes, fight: PlugWays.Fight, list: { PlugWays.Event })
	local hooks = boxes.options.hooks
	local isNew = false
	for _, event in list do
		local stand = if boxes.open then boxes.stands[boxes.open] else nil
		if boxes.fight ~= fight or not stand then
			return -- it was over in the middle of this
		elseif event.kind == "Show" then
			isNew = true
		elseif event.kind == "Hit" then
			local person = byId(boxes, event.id)
			if person and person.humanoid.Health > 0 then
				boxes.hurt += event.damage
				person.humanoid:TakeDamage(event.damage)
				hooks.onHurt(person.player, stand.frame:VectorToWorldSpace(event.way))
			end
		elseif event.kind == "Call" then
			hooks.onCall(event.count)
		elseif event.kind == "Voice" then
			boxes.number += 1
			share(boxes, "Voice", { n = boxes.number, text = event.text, ends = hundredth(Workspace:GetServerTimeNow() + event.seconds) })
		elseif event.kind == "Tell" then
			HuntNews.say((PlugNames.SAY :: any)[event.what], "Plain")
		elseif event.kind == "Sound" then
			sound(boxes, event.name, stand.frame * event.at)
		elseif event.kind == "Drop" then
			letGo(boxes)
			if fight.way == "Tow" then
				local car = if fight.isHooked then carOf(boxes) else nil
				tie(boxes, car, Vector3.new(0, 0.6, 5), fight.rope)
			end
		elseif event.kind == "Free" then
			openUp(boxes, fight)
		end
	end
	if isNew then
		shareLock(boxes)
	end
end

-- THE BOXES -----------------------------------------------------------------------------------------

-- Nothing solid in there, and ground under it. A pit has none.
function PlugBoxes.isClear(boxes: Boxes, at: CFrame, size: Vector3): boolean
	local ignore: { Instance } = { boxes.folder }
	for _, item in if boxes.options.hooks.ignore then boxes.options.hooks.ignore() else {} do
		table.insert(ignore, item)
	end
	local over = OverlapParams.new()
	over.FilterType = Enum.RaycastFilterType.Exclude
	over.FilterDescendantsInstances = ignore
	over.RespectCanCollide = true
	if #Workspace:GetPartBoundsInBox(at, size, over) > 0 then
		return false
	end
	local down = RaycastParams.new()
	down.FilterType = Enum.RaycastFilterType.Exclude
	down.FilterDescendantsInstances = ignore
	down.RespectCanCollide = true
	local ground = boxes.options.at().Y
	local found = Workspace:Raycast(at.Position, Vector3.new(0, ground - 1.2 - at.Position.Y, 0), down)
	return found ~= nil and math.abs(found.Position.Y - ground) < 0.9
end

local function trail(boxes: Boxes, kind: string, box: number, plug: string?, isBack: boolean, seconds: number)
	boxes.number += 1
	local now = Workspace:GetServerTimeNow()
	share(boxes, "Trail", { n = boxes.number, kind = kind, box = box, plug = plug, isBack = isBack, from = hundredth(now), ends = hundredth(now + seconds) })
end

local function sendCourier(boxes: Boxes, index: number, plug: string?, seconds: number)
	local stand = boxes.stands[index]
	local goal = stand.frame.Position + Vector3.new(0, COURIER_HIGH, 0)
	local drone = boxes.courier
	if not drone then
		drone = Hazards.makeDrone(boxes.options.at() * (boxes.options.site.from + Vector3.new(0, 14, 0)), boxes.folder, "Swarm")
		drone.model.Name = "Courier"
		drone.align.Responsiveness = 20
		boxes.courier = drone
		boxes.courierHits = 0
		Sidearm.track(drone.model, drone.body, function(_: Player, blow: any)
			if boxes.courier ~= drone or not boxes.hide then
				return
			end
			boxes.courierHits += blow.much
			drone.model:SetAttribute("Health", math.clamp(1 - boxes.courierHits / COURIER_HITS, 0, 1))
			if boxes.courierHits >= COURIER_HITS and PlugHide.shootCourier(boxes.hide) then
				boxes.courier = nil
				Hazards.dropDrone(drone)
			end
		end, { takesBlow = true })
	end
	drone.align.MaxVelocity = math.max(14, (goal - drone.body.Position).Magnitude / seconds)
	drone.align.Position = goal
	local color = if plug then PlugNames.BY[plug].color else Color3.fromRGB(90, 92, 96)
	for _, item in drone.model:GetDescendants() do
		if item.Name == "Eye" and item:IsA("BasePart") then
			item.Color = color
			item.Transparency = if DroneBody.tint(drone.model, color) then 1 else 0
		elseif item:IsA("PointLight") then
			item.Color = color
			item.Range = 20
			item.Enabled = plug ~= nil
		end
	end
	trail(boxes, "Fly", index, plug, false, seconds)
end

local function dropCourier(boxes: Boxes)
	local drone = boxes.courier
	boxes.courier = nil
	if drone then
		Sidearm.drop(drone.model)
		drone.model:Destroy()
	end
end

local function setFuse(boxes: Boxes, isWhole: boolean)
	local fuse = boxes.fuse
	if fuse then
		fuse.part.Color = if isWhole then RED else DEAD
		fuse.part.Material = if isWhole then Enum.Material.Neon else Enum.Material.SmoothPlastic
	end
end

local function buildFuse(boxes: Boxes)
	local at = boxes.options.at() * CFrame.new(boxes.options.fuse)
	local model = Instance.new("Model")
	model.Name = "Fuse"
	Props.stand("EonFuse", model, at, { part(model, "FuseBox", Vector3.new(2, 2.8, 0.7), at * CFrame.new(0, 0, 0.4), DARK) })
	local body = part(model, "FuseCore", Vector3.new(1.1, 1.9, 0.5), at, RED, Enum.Material.Neon)
	local light = Instance.new("PointLight")
	light.Color = RED
	light.Range = 18
	light.Brightness = 2.5
	light.Parent = body
	model.PrimaryPart = body
	model.Parent = boxes.folder
	boxes.fuse = { model = model, part = body }
	Sidearm.track(model, body, function()
		local hide = boxes.hide
		if hide and boxes.goesOn and not boxes.fight and PlugHide.shootFuse(hide) then
			sound(boxes, "FuseOut", body.Position)
			setFuse(boxes, false)
			light.Enabled = false
			task.delay(hide.fuseAt - hide.clock, function()
				if boxes.fuse and boxes.fuse.part == body then
					setFuse(boxes, true)
					light.Enabled = true
				end
			end)
		end
	end)
end

local function levelNow(boxes: Boxes, now: Now): number
	return now.level or PlugHide.levelOf(now.pulled, now.fury, boxes.options.bag.form)
end

local function putUp(boxes: Boxes, now: Now)
	local site = table.clone(boxes.options.site)
	site.isQuiet = site.isQuiet or now.isQuiet
	local forced = Workspace:GetAttribute("PlugTrail")
	local kind = if type(forced) == "string" and table.find(PlugHide.TRAILS, forced) then forced else PlugHide.takeTrail(boxes.options.bag, site, boxes.random)
	local level = levelNow(boxes, now)
	local function isFree(spot: PlugHide.Spot): boolean
		local at = boxes.options.at() * PlugHide.frame(spot)
		return PlugBoxes.isClear(boxes, at * CFrame.new(0, 3.9, 0), Vector3.new(BOX.X + 1, BOX.Y - 1, BOX.Z + 1))
			and PlugBoxes.isClear(boxes, at * CFrame.new(0, 2.8, -4.5), Vector3.new(4, 4, 5))
	end
	local plugs: { string } = {}
	for _, name in now.plugs do
		if name ~= now.locked or #now.plugs == 1 then
			table.insert(plugs, name)
		end
	end
	local hide = PlugHide.draw(plugs, site, level, boxes.random, kind, isFree)
	if #hide.boxes < math.min(3, #plugs + 1) then
		-- No room at all? Then wherever.
		hide = PlugHide.draw(plugs, site, level, boxes.random, kind)
	end
	boxes.hide = hide
	for index, box in hide.boxes do
		boxes.stands[index] = buildStand(boxes, index, box.spot, kind == "Cables")
	end
	if kind == "Blackout" then
		buildFuse(boxes)
	end
end

-- What to look for, the first time in a game that it comes up.
local function tip(kind: string)
	if not known[kind] then
		known[kind] = true
		HuntNews.say(PlugNames.TRAIL_TIPS[kind], "Plain")
	end
end

onOpen = function(boxes: Boxes, index: number, player: Player)
	local hide, now = boxes.hide, boxes.now
	if not hide or not now or boxes.fight or not boxes.goesOn or not hide.boxes[index].isShut or hide.boxes[index].isDead or PlugHide.isShut(hide) then
		return
	end
	local stand = boxes.stands[index]
	local plug = PlugHide.open(hide, index)
	if plug then
		begin(boxes, index, plug)
		return
	end
	-- A trap.
	sound(boxes, "Trap", stand.frame.Position)
	HuntNews.say(PlugNames.SAY.decoy, "Bad")
	local person = byId(boxes, player.UserId)
	if person and person.humanoid.Health > 0 then
		person.humanoid:TakeDamage(PlugHide.TRAP_DAMAGE)
		boxes.options.hooks.onHurt(player, stand.frame.LookVector)
	end
	boxes.options.hooks.onCall(if now and #now.people >= 3 then 2 else 1)
end

onTake = function(boxes: Boxes, index: number, player: Player)
	local fight, plug = boxes.fight, boxes.plug
	if boxes.open == index and fight and fight.isFree and plug and boxes.goesOn then
		boxes.options.hooks.onOut(plug, player)
	end
end

-- FROM OUTSIDE -----------------------------------------------------------------------------------------

function PlugBoxes.build(options: Options): Boxes
	local folder = Instance.new("Folder")
	folder.Name = "PlugBoxes"
	folder.Parent = options.model
	for _, name in { "Lock", "Trail", "Voice", "Noise" } do
		options.model:SetAttribute(name, "")
	end
	local boxes: Boxes = {
		options = options,
		random = Random.new(),
		hide = nil,
		stands = {},
		folder = folder,
		fuse = nil,
		courier = nil,
		courierHits = 0,
		open = nil,
		plug = nil,
		fight = nil,
		pieces = {},
		rope = nil,
		ropeEnd = nil,
		load = nil,
		grip = nil,
		hurt = 0,
		calls = 0,
		now = nil,
		goesOn = false,
		awayFor = 0,
		number = 0,
	}
	return boxes
end

-- Its door is open and the plug hangs there.
function PlugBoxes.isFree(boxes: Boxes): boolean
	return boxes.fight ~= nil and boxes.fight.isFree
end

function PlugBoxes.current(boxes: Boxes): string?
	return if boxes.fight then boxes.plug else nil
end

function PlugBoxes.at(boxes: Boxes): Vector3?
	return if boxes.fight and boxes.open then boxes.stands[boxes.open].frame.Position else nil
end

function PlugBoxes.guardShot(boxes: Boxes, from: Vector3, to: Vector3)
	local fight = boxes.fight
	if fight and boxes.open then
		local frame = boxes.stands[boxes.open].frame
		events(boxes, fight, function(list)
			return PlugWays.guardShot(fight, frame:PointToObjectSpace(from), frame:PointToObjectSpace(to), list)
		end)
	end
end

-- It is in their hands. EON moves the ones that are left.
function PlugBoxes.took(boxes: Boxes, plug: string)
	local hide = boxes.hide
	local index = boxes.open
	if not hide then
		return
	end
	if index and boxes.plug == plug then
		closeLock(boxes)
		local stand = boxes.stands[index]
		hide.boxes[index].isShut = false
		setPlug(stand, nil)
		stand.take.Enabled = false
		stand.label.TextColor3 = DEAD
	end
	local left: { string } = {}
	for _, name in if boxes.now then boxes.now.plugs else {} do
		if name ~= plug then
			table.insert(left, name)
		end
	end
	local now = boxes.now
	PlugHide.move(hide, left, if now then math.min(PlugHide.LEVELS, levelNow(boxes, now) + 1) else hide.level)
end

function PlugBoxes.stop(boxes: Boxes)
	if boxes.open and boxes.fight then
		-- Whatever was begun: shut again, as if nobody had been there.
		local stand = boxes.stands[boxes.open]
		setDoor(stand, "Shut")
		stand.label.Text = ""
		stand.take.Enabled = false
		setPlug(stand, nil)
	end
	closeLock(boxes)
	dropCourier(boxes)
	boxes.goesOn = false
	for _, stand in boxes.stands do
		stand.prompt.Enabled = false
		stand.take.Enabled = false
		setLamp(stand, "Off")
	end
end

function PlugBoxes.clear(boxes: Boxes)
	PlugBoxes.stop(boxes)
	if boxes.fuse then
		Sidearm.drop(boxes.fuse.model)
		boxes.fuse = nil
	end
	boxes.hide = nil
	table.clear(boxes.stands)
	boxes.folder:ClearAllChildren()
	share(boxes, "Trail", nil)
end

-- What this game's crews have seen counts for this game.
function PlugBoxes.forget()
	table.clear(known)
end

local function setPrompt(prompt: ProximityPrompt?, isOn: boolean)
	if prompt and prompt.Enabled ~= isOn then
		prompt.Enabled = isOn
	end
end

local function stepLock(boxes: Boxes, fight: PlugWays.Fight, stand: Stand, dt: number, now: Now)
	if fight.isFree then
		return
	end
	local bodies = bodiesOf(boxes, stand, fight)
	local car = carOf(boxes)
	local isThere = fight.isHooked
	for _, body in bodies do
		isThere = isThere or (body.at * Vector3.new(1, 0, 1)).Magnitude <= NEAR
	end
	boxes.awayFor = if isThere then 0 else boxes.awayFor + dt
	if boxes.awayFor >= LEFT_ALONE then
		return -- it waits for them
	end
	events(boxes, fight, function(list)
		for _, event in PlugWays.step(fight, dt, {
			bodies = bodies,
			car = if car then { at = stand.frame:PointToObjectSpace(car.Position), speed = stand.frame:VectorToObjectSpace(car.AssemblyLinearVelocity) } else nil,
			guards = now.guards,
		}) do
			table.insert(list, event)
		end
		return true
	end)
end

function PlugBoxes.step(boxes: Boxes, dt: number, now: Now)
	boxes.now = now
	if not boxes.hide and now.isSet and not now.goOn then
		-- They stand there before anybody comes, and do nothing yet.
		putUp(boxes, now)
		PlugBoxes.stop(boxes)
	end
	if not now.goOn then
		if boxes.goesOn or boxes.fight then
			PlugBoxes.stop(boxes)
		end
		return
	end
	if not boxes.hide then
		putUp(boxes, now)
	end
	local hide = boxes.hide :: PlugHide.Hide
	if not boxes.goesOn then
		boxes.goesOn = true
		if #now.people > 0 then
			tip(hide.trail)
		end
	end
	local fight = boxes.fight
	if fight and boxes.open then
		stepLock(boxes, fight, boxes.stands[boxes.open], dt, now)
	else
		for _, event in PlugHide.step(hide, dt) do
			if event.kind == "Pulse" then
				trail(boxes, "Pulse", event.box, event.plug, event.isBack, event.seconds)
			elseif event.kind == "Fly" then
				sendCourier(boxes, event.box, event.plug, event.seconds)
			end
		end
	end
	fight = boxes.fight
	for index, stand in boxes.stands do
		local box = hide.boxes[index]
		local isMine = boxes.open == index
		if isMine then
			setLamp(stand, boxes.plug or "Idle")
		elseif fight then
			setLamp(stand, if box.isShut and not box.isDead then "Idle" else "Off")
		else
			setLamp(stand, PlugHide.lamp(hide, index))
		end
		setPrompt(stand.prompt, fight == nil and not PlugHide.isShut(hide) and now.start and box.isShut and not box.isDead)
		setPrompt(stand.take, isMine and fight ~= nil and fight.isFree)
	end
	if fight then
		for key, piece in boxes.pieces do
			setPrompt(piece.prompt, PlugWays.isOn(fight, key))
		end
		-- A battery that is in the slot is seen no more.
		for index, one in fight.batteries do
			local piece = boxes.pieces[`Battery{index}`]
			if one.isGone and piece and piece.part.Parent and boxes.load == nil then
				piece.part.Parent = nil
			end
		end
	end
end

return PlugBoxes
