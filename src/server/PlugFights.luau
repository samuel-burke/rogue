--!strict
-- The fight for each plug, on the server. The rules are in shared/PlugRules.luau, how
-- the arms stand in shared/PlugPose.luau, and what is seen and heard in
-- client/PlugFx.luau. Nest.luau has one of these for the machine it builds. Any other
-- machine with these plugs can have one too (docs/PLUG_FIGHTS.md):
--
--   PlugFights.build(options)             the arms, the light and the cables, asleep
--   PlugFights.step(fights, dt, people, may)   every frame. It turns the prompts on
--                                         and off by itself
--   PlugFights.current(fights)            the plug that is being fought for now
--   PlugFights.took(fights, plug)         it is out
--   PlugFights.stop(fights)               all of it off, and forgotten
--
-- `at` is where the machine is, now, so it may be on something that moves: what is
-- built here is anchored, and whoever moves the machine moves its model.
--
-- Shared, on the model: Fight ("" or JSON { plug, level, isAsleep, isOpen }), Work (0 to
-- 1), LowArm and HighArm (PlugPose.State), Light and Voice (JSON), and on each cable's
-- post Cable: how its lamp looks. Times are server times.

local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local PlugPose = require(ReplicatedStorage.Shared.PlugPose)
local PlugRules = require(ReplicatedStorage.Shared.PlugRules)
local HuntNews = require(script.Parent.HuntNews)
local Sidearm = require(script.Parent.Sidearm)

export type Person = { player: Player, root: BasePart, humanoid: Humanoid }
export type Plug = { body: BasePart, prompt: ProximityPrompt, isOut: boolean }
export type Hooks = {
	onOut: (plug: string, player: Player) -> (), -- it is theirs. Call `took` if it counts
	onCall: (count: number) -> (), -- it wants guards
	onHurt: (player: Player, way: Vector3) -> (), -- after the damage. `way` is where they fly
	isBlocked: (from: Vector3, to: Vector3) -> boolean, -- something solid in between
}
export type Options = {
	model: Model,
	at: () -> CFrame,
	plugs: { [string]: Plug },
	eye: BasePart, -- to shoot at. It is put in a model of its own
	hooks: Hooks,
}
export type May = {
	goOn: boolean, -- one more plug may come out
	start: boolean, -- and it may be begun: nobody is shooting
	level: number, -- 1 to 4 (PlugRules.levelOf)
	locked: string?, -- this one is not to be begun
}
type Post = { part: BasePart, lamp: BasePart, prompt: ProximityPrompt }
export type Fights = {
	options: Options,
	posts: { Post },
	hubs: { [string]: { model: Model, body: BasePart } },
	eye: Model,
	saved: { [string]: PlugRules.Fight }, -- begun and left alone
	fight: PlugRules.Fight?,
	holds: { [Player]: string | number },
	people: { Person },
	may: May,
	random: Random,
	isTracked: boolean,
}

local DARK = Color3.fromRGB(38, 40, 44)
local STEEL = Color3.fromRGB(96, 102, 110)
local PAINT = Color3.fromRGB(168, 112, 34) -- worn machine yellow
local RUBBER = Color3.fromRGB(22, 23, 26)
local DEAD = Color3.fromRGB(20, 21, 24)
local FONT = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.Bold)
local LAMP_AT = Vector3.new(0, 13.6, -2.7) -- where the light comes from
local LAG = 0.04
local LAG_MOST = 0.25

-- What command says until one of that kind has come out.
local TIPS: { [string]: string } = {
	HANDS = "Hold on to it. Jump the low arm, step out from under the high one.",
	EYES = "Stay out of its light. Shoot the eye and it goes blind for a while.",
	VOICE = "Every word is a lie. The live cable is only lit while it talks.",
}
local known: { [string]: boolean } = {}

local PlugFights = {}
PlugFights.LAMP_AT = LAMP_AT

-- BUILDING IT ---------------------------------------------------------------------------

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

local function round(p: Part): Part
	p.Shape = Enum.PartType.Cylinder
	return p
end

-- One arm at rest. The client moves everything in the folder "Moves" by its name.
local function buildArm(model: Model, frame: CFrame, name: string): { model: Model, body: BasePart }
	local pose = PlugPose.rest(name)
	local hub = Instance.new("Model")
	hub.Name = name .. "Hub"
	local side = CFrame.Angles(0, math.rad(90), 0)
	local upright = CFrame.Angles(0, 0, math.rad(90))
	local from = frame * CFrame.new(pose.shoulder)
	local body: Part
	if name == "Low" then
		round(part(model, "ArmFoot", Vector3.new(0.35, 2.6, 2.6), frame * CFrame.new(PlugRules.LOW_ARM + Vector3.new(0, 0.18, 0)) * upright, DARK, Enum.Material.DiamondPlate))
		round(part(model, "ArmPost", Vector3.new(1.3, 1.5, 1.5), frame * CFrame.new(PlugRules.LOW_ARM + Vector3.new(0, 0.9, 0)) * upright, PAINT))
		body = round(part(hub, "Hub", Vector3.new(1.7, 1.5, 1.5), from, STEEL))
	else
		part(model, "ArmFoot", Vector3.new(2.6, 0.5, 2.6), frame * CFrame.new(PlugRules.HIGH_ARM + Vector3.new(0, -0.75, 1.1)), DARK, Enum.Material.DiamondPlate)
		body = round(part(hub, "Hub", Vector3.new(1.9, 1.4, 1.4), from, STEEL))
	end
	round(part(hub, "Joint", Vector3.new(body.Size.X + 0.24, 0.7, 0.7), from, Color3.fromRGB(255, 70, 40), Enum.Material.Neon))
	hub.PrimaryPart = body
	hub.Parent = model

	local moves = Instance.new("Folder")
	moves.Name = name .. "Moves"
	local function boom(label: string, a: Vector3, b: Vector3, thick: number, color: Color3)
		local at = CFrame.lookAt(frame * ((a + b) / 2), frame * b)
		part(moves, label, Vector3.new(thick, thick * 1.25, (b - a).Magnitude), at, color)
		-- The piston under it.
		round(part(moves, label .. "Rod", Vector3.new((b - a).Magnitude * 0.7, 0.24, 0.24), at * CFrame.new(0, -thick * 0.9, 0) * side, STEEL))
	end
	boom("Upper", pose.shoulder, pose.elbow, 0.85, PAINT)
	boom("Fore", pose.elbow, pose.claw, 0.62, PAINT)
	round(part(moves, "Elbow", Vector3.new(1.3, 1.15, 1.15), frame * CFrame.new(pose.elbow), DARK))
	round(part(moves, "Wrist", Vector3.new(0.9, 0.9, 0.9), frame * CFrame.new(pose.claw), DARK))
	for index = 1, 3 do
		part(moves, `Claw{index}`, Vector3.new(0.28, 0.34, 1.5), frame * CFrame.new(pose.claw), STEEL)
	end
	moves.Parent = model
	return { model = hub, body = body }
end

local function buildPost(model: Model, frame: CFrame, index: number): Post
	local size = PlugRules.POST
	local spot = PlugRules.CABLES[index]
	local at = frame * CFrame.new(spot)
	local box = part(model, "CablePost", size, at * CFrame.new(0, size.Y / 2, 0), DARK)
	box.CanCollide = true
	box.CanQuery = true
	part(model, "PostFoot", Vector3.new(size.X + 0.5, 0.2, size.Z + 0.5), at * CFrame.new(0, 0.1, 0), STEEL, Enum.Material.DiamondPlate)
	local lamp = part(model, "CableLamp", Vector3.new(0.9, 0.3, 0.12), at * CFrame.new(0, size.Y - 0.35, -size.Z / 2 - 0.04), DEAD, Enum.Material.SmoothPlastic)
	-- And one on the back, for whoever comes from the machine.
	part(model, "CableLamp", Vector3.new(0.9, 0.3, 0.12), at * CFrame.new(0, size.Y - 0.35, size.Z / 2 + 0.04), DEAD, Enum.Material.SmoothPlastic)
	for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
		local gui = Instance.new("SurfaceGui")
		gui.Face = face
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 40
		gui.Parent = box
		local label = Instance.new("TextLabel")
		label.Position = UDim2.fromScale(0, 0.3)
		label.Size = UDim2.fromScale(1, 0.55)
		label.BackgroundTransparency = 1
		label.FontFace = FONT
		label.TextSize = 58
		label.TextColor3 = Color3.fromRGB(214, 206, 186) -- stencilled
		label.Text = tostring(index)
		label.Parent = gui
	end
	-- Along the ground, side by side, to the foot of the rack it all comes out of.
	local lane = PlugRules.PLUG_AT.VOICE.X + (2.5 - index) * 0.55
	local ahead = spot.Z + size.Z / 2 + 0.3 + math.abs(index - 3) * 0.42
	local a, b = Vector3.new(spot.X, 0.2, spot.Z + size.Z / 2), Vector3.new(spot.X, 0.2, ahead)
	local c, d = Vector3.new(lane, 0.2, ahead), Vector3.new(lane, 0.2, -1.7)
	for _, ends in { { a, b }, { b, c }, { c, d } } do
		local from, to = frame * ends[1], frame * ends[2]
		round(part(model, "VoiceCable", Vector3.new((to - from).Magnitude + 0.3, 0.34, 0.34), CFrame.lookAt((from + to) / 2, to) * CFrame.Angles(0, math.rad(90), 0), RUBBER, Enum.Material.SmoothPlastic))
	end

	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Cut it"
	prompt.ObjectText = `CABLE {index}`
	prompt.HoldDuration = PlugRules.CUT
	prompt.MaxActivationDistance = PlugRules.CABLE_REACH
	prompt.RequiresLineOfSight = false
	prompt.Enabled = false
	prompt:SetAttribute("MoveHold", "Tug")
	prompt.Parent = box
	box:SetAttribute("Number", index)
	box:SetAttribute("Cable", "")
	return { part = box, lamp = lamp, prompt = prompt }
end

local function hold(fights: Fights, prompt: ProximityPrompt, what: string | number)
	prompt.PromptButtonHoldBegan:Connect(function(player: Player)
		if prompt.Enabled then
			fights.holds[player] = what
		end
	end)
	prompt.PromptButtonHoldEnded:Connect(function(player: Player)
		if fights.holds[player] == what then
			fights.holds[player] = nil
		end
	end)
end

function PlugFights.build(options: Options): Fights
	local model, frame = options.model, options.at()
	-- What the client goes by.
	local base = part(model, "FightFrame", Vector3.one, frame, DARK)
	base.Transparency = 1
	base.CastShadow = false
	local eye = Instance.new("Model")
	eye.Name = "EyeTarget"
	options.eye.Parent = eye
	eye.PrimaryPart = options.eye
	eye.Parent = model
	local posts: { Post } = {}
	for index in PlugRules.CABLES do
		posts[index] = buildPost(model, frame, index)
	end
	local fights: Fights = {
		options = options,
		posts = posts,
		hubs = { Low = buildArm(model, frame, "Low"), High = buildArm(model, frame, "High") },
		eye = eye,
		saved = {},
		fight = nil,
		holds = {},
		people = {},
		may = { goOn = false, start = false, level = 1 },
		random = Random.new(),
		isTracked = false,
	}
	for name, plug in options.plugs do
		plug.prompt.MaxActivationDistance = PlugRules.REACH
		plug.prompt.HoldDuration = PlugRules.SECONDS[name]
		plug.prompt:SetAttribute("MoveHold", "Tug")
		hold(fights, plug.prompt, name)
	end
	for index, post in posts do
		hold(fights, post.prompt, index)
	end
	model:SetAttribute("Fight", "")
	model:SetAttribute("Work", 0)
	for _, name in { "LowArm", "HighArm", "Light", "Voice" } do
		model:SetAttribute(name, "")
	end
	return fights
end

-- WHAT EVERY SCREEN KNOWS -----------------------------------------------------------------

local function share(fights: Fights, name: string, value: { [string]: any }?)
	local text = if value then HttpService:JSONEncode(value) else ""
	if fights.options.model:GetAttribute(name) ~= text then
		fights.options.model:SetAttribute(name, text)
	end
end

local function hundredth(value: number): number
	return math.round(value * 100) / 100
end

local function shareFight(fights: Fights)
	local fight = fights.fight
	share(fights, "Fight", if fight then { plug = fight.plug, level = fight.level, isAsleep = fight.isAsleep, isOpen = fight.isOpen } else nil)
end

-- The fight has a clock of its own. This is what to add for the server's.
local function ahead(fight: PlugRules.Fight): number
	return Workspace:GetServerTimeNow() - fight.clock
end

local function shareArm(fights: Fights, fight: PlugRules.Fight, arm: PlugRules.Arm)
	local more = ahead(fight)
	share(fights, arm.name .. "Arm", { mood = arm.mood, from = hundredth(arm.from + more), ends = hundredth(arm.ends + more), x = hundredth(arm.spot.X), z = hundredth(arm.spot.Z), isSet = arm.isSet })
end

local function shareLight(fights: Fights, fight: PlugRules.Fight)
	local light, more = fight.light, ahead(fight)
	share(fights, "Light", {
		mood = light.mood,
		from = hundredth(light.from + more),
		ends = hundredth(light.ends + more),
		ax = hundredth(light.a.X),
		az = hundredth(light.a.Z),
		bx = hundredth(light.b.X),
		bz = hundredth(light.b.Z),
		radius = light.radius,
	})
end

-- The lamps: a steady one, one with a loose wire, and the one it talks through.
local function sharePosts(fights: Fights)
	local fight = fights.fight
	for index, post in fights.posts do
		local how = ""
		if fight and fight.plug == "VOICE" and fight.isOpen and not fight.isAsleep then
			local state = fight.cables[index].state
			how = if state == "Live" then "Voice" elseif state == "Dead" then (if fight.level >= 2 then "Loose" else "Steady") else state
		end
		if post.part:GetAttribute("Cable") ~= how then
			post.part:SetAttribute("Cable", how)
		end
	end
end

-- WHAT CAN BE SHOT --------------------------------------------------------------------------

local onEvents: (fights: Fights, fight: PlugRules.Fight, events: { PlugRules.Event }) -> ()

local function bar(model: Model, hits: number, most: number)
	model:SetAttribute("Health", math.clamp(1 - hits / most, 0, 1))
end

local function untrack(fights: Fights)
	if fights.isTracked then
		fights.isTracked = false
		for _, hub in fights.hubs do
			Sidearm.drop(hub.model)
		end
		Sidearm.drop(fights.eye)
	end
end

local function track(fights: Fights, fight: PlugRules.Fight)
	untrack(fights)
	if fight.plug == "HANDS" then
		fights.isTracked = true
		for name, hub in fights.hubs do
			Sidearm.track(hub.model, hub.body, function(_: Player, blow: any)
				local events: { PlugRules.Event } = {}
				if fights.fight == fight and PlugRules.shootArm(fight, name, blow.much, events) then
					for _, arm in fight.arms do
						if arm.name == name then
							bar(hub.model, arm.hits, PlugRules.ARM_HITS)
						end
					end
					onEvents(fights, fight, events)
				end
			end, { weak = "Joint", takesBlow = true })
		end
	elseif fight.plug == "EYES" then
		fights.isTracked = true
		Sidearm.track(fights.eye, fights.options.eye, function(player: Player, blow: any)
			local events: { PlugRules.Event } = {}
			if fights.fight == fight and PlugRules.shootEye(fight, player.UserId, blow.much, events) then
				bar(fights.eye, fight.light.hits, PlugRules.EYE_HITS)
				onEvents(fights, fight, events)
			end
		end, { takesBlow = true })
	end
end

-- THE FIGHT ------------------------------------------------------------------------------------

local function byId(fights: Fights, id: number): Person?
	for _, person in fights.people do
		if person.player.UserId == id then
			return person
		end
	end
	return nil
end

-- Off all the way, with nothing left moving.
local function close(fights: Fights)
	local fight = fights.fight
	fights.fight = nil
	untrack(fights)
	if fight then
		for _, name in { "LowArm", "HighArm", "Light", "Voice" } do
			share(fights, name, nil)
		end
		fights.options.model:SetAttribute("Work", 0)
	end
	shareFight(fights)
	sharePosts(fights)
end

onEvents = function(fights: Fights, fight: PlugRules.Fight, events: { PlugRules.Event })
	local hooks = fights.options.hooks
	for _, event in events do
		if fights.fight ~= fight then
			return -- it was over in the middle of this
		elseif event.kind == "Arm" then
			shareArm(fights, fight, event.arm)
			if event.arm.mood == "Rest" then
				bar(fights.hubs[event.arm.name].model, event.arm.hits, PlugRules.ARM_HITS)
			end
		elseif event.kind == "Light" then
			shareLight(fights, fight)
			if fight.light.mood ~= "Blind" then
				bar(fights.eye, fight.light.hits, PlugRules.EYE_HITS)
			end
		elseif event.kind == "Hit" then
			local person = byId(fights, event.id)
			if person and person.humanoid.Health > 0 then
				person.humanoid:TakeDamage(event.damage)
				hooks.onHurt(person.player, fights.options.at():VectorToWorldSpace(event.way))
			end
		elseif event.kind == "Call" then
			hooks.onCall(event.count)
		elseif event.kind == "Shout" then
			local more = ahead(fight)
			share(fights, "Voice", { n = event.shout.n, text = event.shout.text, from = hundredth(event.shout.from + more), ends = hundredth(event.shout.ends + more) })
		elseif event.kind == "Open" or event.kind == "Wrong" or event.kind == "Jumped" then
			share(fights, "Voice", nil)
			shareFight(fights)
			sharePosts(fights)
		elseif event.kind == "Asleep" then
			untrack(fights)
			share(fights, "Light", nil)
			share(fights, "Voice", nil)
			shareFight(fights)
			sharePosts(fights)
		elseif event.kind == "Awake" then
			track(fights, fight)
			shareFight(fights)
			sharePosts(fights)
		elseif event.kind == "Out" then
			local person = byId(fights, event.id)
			fights.saved[fight.plug] = nil
			table.clear(fights.holds)
			close(fights)
			if person then
				hooks.onOut(fight.plug, person.player)
			end
			return
		end
	end
end

local function begin(fights: Fights, plug: string)
	local fight = fights.saved[plug]
	if not fight then
		fight = PlugRules.new(plug :: any, fights.may.level, #fights.people, fights.random)
		fights.saved[plug] = fight
	end
	close(fights)
	fights.fight = fight
	track(fights, fight)
	if plug == "EYES" then
		shareLight(fights, fight)
	end
	shareFight(fights)
	sharePosts(fights)
	if not known[plug] then
		HuntNews.say(TIPS[plug], "Plain")
	end
end

function PlugFights.current(fights: Fights): string?
	local fight = fights.fight
	return if fight and not fight.isAsleep then fight.plug else nil
end

function PlugFights.took(fights: Fights, plug: string)
	known[plug] = true
	fights.saved[plug] = nil
end

function PlugFights.stop(fights: Fights)
	table.clear(fights.holds)
	close(fights)
	table.clear(fights.saved)
	for _, plug in fights.options.plugs do
		plug.prompt.Enabled = false
	end
	for _, post in fights.posts do
		post.prompt.Enabled = false
	end
end

local function setPrompt(prompt: ProximityPrompt, isOn: boolean, seconds: number?)
	-- What is left of the work is what it takes to hold. Not while somebody does.
	if seconds and not prompt.Enabled and isOn then
		prompt.HoldDuration = math.max(0.5, seconds + 0.3)
	end
	if prompt.Enabled ~= isOn then
		prompt.Enabled = isOn
	end
end

local function setPrompts(fights: Fights)
	local fight, may = fights.fight, fights.may
	local isOn = fight ~= nil and not fight.isAsleep
	for name, plug in fights.options.plugs do
		local isMine = fight ~= nil and fight.plug == name
		local isShown = may.goOn and not plug.isOut and name ~= may.locked
		if isOn and fight then
			isShown = isShown and isMine and not fight.isOpen and not PlugRules.isShut(fight)
		else
			isShown = isShown and may.start and not (isMine and fight ~= nil and fight.isOpen)
		end
		local saved = fights.saved[name]
		local seconds = if saved then PlugRules.left(saved) else PlugRules.SECONDS[name] / PlugRules.pace(1, #fights.people)
		-- Somebody has let go: the ring starts from what is done.
		if isShown and plug.prompt.Enabled and not next(fights.holds) and math.abs(plug.prompt.HoldDuration - seconds - 0.3) > 0.25 then
			plug.prompt.HoldDuration = math.max(0.5, seconds + 0.3)
		end
		setPrompt(plug.prompt, isShown, seconds)
	end
	for index, post in fights.posts do
		local state = if fight and fight.plug == "VOICE" then fight.cables[index].state else "None"
		local isShown = isOn and fight ~= nil and may.goOn and fight.isOpen and not PlugRules.isShut(fight) and (state == "Live" or state == "Dead")
		setPrompt(post.prompt, isShown, if fight and isShown then PlugRules.left(fight, index) else nil)
	end
end

function PlugFights.step(fights: Fights, dt: number, people: { Person }, may: May)
	fights.people = people
	fights.may = may
	if not may.goOn then
		if fights.fight or next(fights.saved) then
			PlugFights.stop(fights)
		end
		setPrompts(fights)
		return
	end
	local frame = fights.options.at()
	-- Whoever has let go without a word: down, gone, or too far away.
	for player, what in fights.holds do
		local isThere = false
		for _, person in people do
			if person.player == player then
				local spot = if type(what) == "number" then PlugRules.CABLES[what] + Vector3.new(0, 1.3, 0) else PlugRules.PLUG_AT[what]
				local reach = if type(what) == "number" then PlugRules.CABLE_REACH else PlugRules.REACH
				isThere = (frame:PointToObjectSpace(person.root.Position) - spot).Magnitude <= reach + 2
			end
		end
		local prompt = if type(what) == "number" then fights.posts[what].prompt else fights.options.plugs[what].prompt
		if not isThere or not prompt.Enabled then
			fights.holds[player] = nil
		end
	end
	local now = PlugFights.current(fights)
	if not now then
		for _, what in fights.holds do
			if type(what) == "string" and may.start and (not fights.fight or fights.fight.plug ~= what) then
				begin(fights, what)
				break
			end
		end
	end
	local fight = fights.fight
	if fight then
		local lamp = frame * LAMP_AT
		local bodies: { PlugRules.Body } = {}
		for _, person in people do
			local at = person.root.Position
			local what = fights.holds[person.player]
			table.insert(bodies, {
				id = person.player.UserId,
				at = frame:PointToObjectSpace(at),
				holds = if type(what) == "number" then what elseif what == fight.plug then "Plug" else nil,
				lag = LAG + math.clamp(person.player:GetNetworkPing(), 0, LAG_MOST),
				isHidden = fight.plug == "EYES" and PlugRules.isLit(fight.light) and fights.options.hooks.isBlocked(lamp, at),
			})
		end
		onEvents(fights, fight, PlugRules.step(fight, dt, bodies))
		if fights.fight == fight then
			local work = math.round(fight.work * 50) / 50
			if fights.options.model:GetAttribute("Work") ~= work then
				fights.options.model:SetAttribute("Work", work)
			end
		end
	end
	setPrompts(fights)
end

return PlugFights
