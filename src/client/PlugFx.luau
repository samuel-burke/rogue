--!strict
-- What is seen and heard of the fight for a plug (server/PlugFights.luau): the two
-- arms, the light of the eye, the lamps on the cables, EON's lies as it says them, and
-- the plug that comes out bit by bit. The server only says what begins when. Every
-- screen moves it by itself, at its own frame rate.
--
-- The one thing on the screen itself is what EON says, as a line under the picture, for
-- whoever is near enough to hear it.

local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local PlugPose = require(ReplicatedStorage.Shared.PlugPose)
local PlugRules = require(ReplicatedStorage.Shared.PlugRules)
local EonVoice = require(script.Parent.EonVoice)
local Foley = require(script.Parent.Foley)
local Kit = require(script.Parent.ScreenKit)

local PlugFx = {}

local FAR = 260 -- the machine further off than this stands still
local HEARD = 70
local OUT = 1 -- studs the plug has come out just before it lets go
local LAMP_AT = Vector3.new(0, 13.6, -2.7)
local PALE = Color3.fromRGB(226, 238, 255)
local RED = Color3.fromRGB(255, 52, 34)
local AMBER = Color3.fromRGB(255, 158, 58)
local DEAD = Color3.fromRGB(20, 21, 24)
local FLICKER = 9 -- a second

local player = Players.LocalPlayer

type Arm = { name: string, state: PlugPose.State?, isSet: boolean, last: PlugPose.Pose, pose: PlugPose.Pose, parts: { [string]: BasePart }, shadow: BasePart?, edge: BasePart?, hasLanded: boolean }
type Light = { mood: string, from: number, ends: number, ax: number, az: number, bx: number, bz: number, radius: number }

local function decode(value: unknown): any
	if type(value) ~= "string" or value == "" then
		return nil
	end
	local ok, result = pcall(function()
		return HttpService:JSONDecode(value)
	end)
	return if ok and type(result) == "table" then result else nil
end

local function ghost(parent: Instance, name: string, size: Vector3, color: Color3, material: Enum.Material): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Size = size
	p.Color = color
	p.Material = material
	p.Parent = parent
	return p
end

-- A flat round spot on the ground.
local function disc(parent: Instance, name: string, radius: number, color: Color3, clear: number): Part
	local p = ghost(parent, name, Vector3.new(0.08, radius * 2, radius * 2), color, Enum.Material.SmoothPlastic)
	p.Shape = Enum.PartType.Cylinder
	p.Transparency = clear
	return p
end

local UPRIGHT = CFrame.Angles(0, 0, math.rad(90))
local ACROSS = CFrame.Angles(0, math.rad(90), 0)

-- WHAT IT SAYS ------------------------------------------------------------------------

local line: TextLabel? = nil
local lineTo = 0

local function showLine(text: string, seconds: number)
	local label = line
	if not label then
		local gui = Instance.new("ScreenGui")
		gui.Name = "PlugVoice"
		gui.ResetOnSpawn = false
		gui.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets
		gui.DisplayOrder = 8
		gui.Parent = player:WaitForChild("PlayerGui")
		local made = Kit.centered(gui, 0, 0, 460, 28, 21, Color3.fromRGB(236, 226, 208))
		made.AnchorPoint = Vector2.new(0.5, 1)
		made.Position = UDim2.new(0.5, 0, 0.8, 0)
		local edge = Instance.new("UIStroke")
		edge.Color = Kit.INK
		edge.Thickness = 1.5
		edge.Transparency = 0.2
		edge.Parent = made
		line = made
		label = made
	end
	if label then
		label.Text = `"{text}"`
		label.Visible = true
	end
	lineTo = os.clock() + seconds
end

local function hideLine()
	if line then
		line.Visible = false
	end
end

-- ONE MACHINE ----------------------------------------------------------------------------

local function moveArm(arm: Arm, frame: CFrame, now: number)
	local state = arm.state
	local pose = if state then PlugPose.at(arm.name, state, arm.last, now) else PlugPose.rest(arm.name)
	arm.pose = pose
	local parts = arm.parts
	local function boom(label: string, a: Vector3, b: Vector3)
		local bone, rod = parts[label], parts[label .. "Rod"]
		local from, to = frame * a, frame * b
		local long = (to - from).Magnitude
		if bone and long > 0.05 then
			local at = CFrame.lookAt((from + to) / 2, to)
			bone.Size = Vector3.new(bone.Size.X, bone.Size.Y, long)
			bone.CFrame = at
			if rod then
				rod.CFrame = at * CFrame.new(0, -bone.Size.X * 0.9, 0) * ACROSS
			end
		end
	end
	boom("Upper", pose.shoulder, pose.elbow)
	boom("Fore", pose.elbow, pose.claw)
	local way = frame:VectorToWorldSpace(pose.claw - pose.elbow)
	local claw = CFrame.lookAt(frame * pose.claw, frame * pose.claw + way)
	if parts.Elbow then
		parts.Elbow.CFrame = CFrame.lookAt(frame * pose.elbow, frame * pose.claw)
	end
	if parts.Wrist then
		parts.Wrist.CFrame = claw
	end
	-- Open while it takes aim, shut as it strikes.
	local open = if state and state.mood == "Tell" then 38 elseif state and state.mood == "Swing" then 12 else 24
	for index = 1, 3 do
		local finger = parts[`Claw{index}`]
		if finger then
			finger.CFrame = claw * CFrame.Angles(0, 0, math.rad(120 * index)) * CFrame.new(0, 0.3, -0.3) * CFrame.Angles(math.rad(open), 0, 0) * CFrame.new(0, 0, -0.75)
		end
	end
	-- Its shadow, where the one from above comes down.
	if arm.shadow and arm.edge then
		local isOver = state ~= nil and arm.name == "High" and (state.mood == "Tell" or (state.mood == "Swing" and now < state.ends + 0.1))
		local share = if state and state.mood == "Tell" then math.clamp((now - state.from) / math.max(0.01, state.ends - state.from), 0, 1) else 1
		arm.shadow.Transparency = if isOver then 0.85 - 0.45 * share else 1
		arm.edge.Transparency = if isOver and arm.isSet then 0.35 else 1
		if isOver and state then
			local spot = Vector3.new(state.x, 0.1, state.z)
			arm.shadow.CFrame = frame * CFrame.new(spot + Vector3.new(0, 0.04, 0)) * UPRIGHT
			arm.edge.CFrame = frame * CFrame.new(spot) * UPRIGHT
		end
	end
end

local function watchNest(model: Instance)
	if not model:IsA("Model") then
		return
	end
	local base = model:WaitForChild("FightFrame", 10)
	if not base or not base:IsA("BasePart") then
		return
	end
	local mine = Instance.new("Folder") -- what only this screen has
	mine.Name = "PlugFx"
	mine.Parent = model
	local links: { RBXScriptConnection } = {}

	-- THE ARMS
	local arms: { Arm } = {}
	for _, name in { "Low", "High" } do
		local rest = PlugPose.rest(name)
		local arm: Arm = { name = name, state = nil, isSet = false, last = rest, pose = rest, parts = {}, shadow = nil, edge = nil, hasLanded = true }
		local moves = model:WaitForChild(name .. "Moves", 10)
		for _, item in if moves then moves:GetChildren() else {} do
			if item:IsA("BasePart") then
				arm.parts[item.Name] = item
			end
		end
		if name == "High" then
			arm.edge = disc(mine, "ArmEdge", PlugRules.HIGH_RADIUS + 0.25, AMBER, 1)
			arm.shadow = disc(mine, "ArmShadow", PlugRules.HIGH_RADIUS, Color3.new(0, 0, 0), 1)
		end
		table.insert(arms, arm)
		local function read()
			local new = decode(model:GetAttribute(name .. "Arm"))
			local old = arm.state
			if not new then
				arm.state = if old then { mood = "Rest", from = Workspace:GetServerTimeNow(), ends = 0, x = 0, z = 0 } else nil
				arm.last = arm.pose
				return
			end
			if not old or old.mood ~= new.mood then
				arm.last = arm.pose
				arm.hasLanded = false
				local spot = base.CFrame * arm.pose.claw
				if new.mood == "Tell" then
					Foley.at("ArmWind", spot)
				elseif new.mood == "Swing" and name == "Low" then
					Foley.at("ArmSweep", spot)
				elseif new.mood == "Limp" then
					Foley.at("ArmLimp", spot)
				end
			end
			arm.state = new
			arm.isSet = new.isSet == true
		end
		table.insert(links, model:GetAttributeChangedSignal(name .. "Arm"):Connect(read))
		read()
	end

	-- THE LIGHT: a cone of it in the air, a pool on the ground, and a real one.
	local lamp = ghost(mine, "EyeLamp", Vector3.new(0.4, 0.4, 0.4), PALE, Enum.Material.SmoothPlastic)
	lamp.Transparency = 1
	local pool = disc(mine, "EyePool", 1, PALE, 1)
	local from, to = Instance.new("Attachment"), Instance.new("Attachment")
	from.Parent = lamp
	to.Parent = pool
	local cone = Instance.new("Beam")
	cone.Name = "EyeBeam"
	cone.Attachment0, cone.Attachment1 = from, to
	cone.FaceCamera = true
	cone.LightEmission = 0.8
	cone.LightInfluence = 0
	cone.Segments = 1
	cone.Width0 = 0.9
	cone.Transparency = NumberSequence.new(0.55, 0.88)
	cone.Enabled = false
	cone.Parent = lamp
	local spot = Instance.new("SpotLight")
	spot.Name = "EyeSpot"
	spot.Face = Enum.NormalId.Front
	spot.Range = 40
	spot.Brightness = 9
	spot.Shadows = true
	spot.Enabled = false
	spot.Parent = lamp
	local light: Light? = nil
	local function readLight()
		local new = decode(model:GetAttribute("Light")) :: Light?
		local old = light
		light = new
		if new and (not old or old.mood ~= new.mood) then
			local at = base.CFrame * LAMP_AT
			if new.mood == "Look" then
				Foley.at("EyeDark", at)
			elseif new.mood == "Stare" then
				Foley.at("EyeOpen", at)
			elseif new.mood == "Red" then
				Foley.at("EyeSeen", at)
			elseif new.mood == "Blind" then
				Foley.at("Shock", at)
			end
		end
	end
	table.insert(links, model:GetAttributeChangedSignal("Light"):Connect(readLight))
	readLight()

	local function moveLight(now: number)
		local current = light
		local isLit = current ~= nil and (current.mood == "Sweep" or current.mood == "Turn" or current.mood == "Stare" or current.mood == "Red")
		cone.Enabled = isLit
		spot.Enabled = isLit
		pool.Transparency = if isLit then 0.72 else 1
		if not current or not isLit then
			return
		end
		local long = current.ends - current.from
		local share = if long <= 0 then 1 else math.clamp((now - current.from) / long, 0, 1)
		if current.mood == "Red" then
			share = math.min(1, share * 8) -- on them at once
		end
		local at = Vector3.new(current.ax + (current.bx - current.ax) * share, 0.1, current.az + (current.bz - current.az) * share)
		local color = if current.mood == "Red" then RED else PALE
		local high, low = base.CFrame * LAMP_AT, base.CFrame * at
		lamp.CFrame = CFrame.lookAt(high, low)
		pool.Size = Vector3.new(0.08, current.radius * 2, current.radius * 2)
		pool.CFrame = CFrame.new(low) * UPRIGHT
		pool.Color = color
		cone.Color = ColorSequence.new(color)
		cone.Width1 = current.radius * 2
		spot.Color = color
		spot.Angle = math.clamp(math.deg(math.atan(current.radius / math.max(1, (low - high).Magnitude))) * 2 + 4, 10, 90)
	end

	-- THE CABLES
	local talksTo = 0
	type Post = { box: BasePart, lamps: { BasePart }, how: string, seed: number }
	local posts: { Post } = {}
	for _, item in model:GetChildren() do
		if item.Name == "CablePost" and item:IsA("BasePart") then
			local post: Post = { box = item, lamps = {}, how = "", seed = #posts * 7.3 }
			for _, other in model:GetChildren() do
				if other.Name == "CableLamp" and other:IsA("BasePart") and (other.Position - item.Position).Magnitude < 2 then
					table.insert(post.lamps, other)
				end
			end
			table.insert(posts, post)
			local function read()
				local how = item:GetAttribute("Cable")
				local new = if type(how) == "string" then how else ""
				if new == "Cut" and post.how ~= "Cut" then
					Foley.at("CableCut", item.Position)
					Foley.at("Shock", item.Position)
				end
				post.how = new
			end
			table.insert(links, item:GetAttributeChangedSignal("Cable"):Connect(read))
			read()
		end
	end
	local function lightPosts(now: number)
		for _, post in posts do
			local isOn = false
			local beat = math.noise(now * FLICKER, post.seed, 0.5)
			if post.how == "Steady" then
				isOn = true
			elseif post.how == "Loose" then
				isOn = beat > -0.05 -- all the time, whether it talks or not
			elseif post.how == "Voice" then
				isOn = now < talksTo and beat > -0.12
			end
			for _, lampPart in post.lamps do
				lampPart.Color = if isOn then AMBER else DEAD
				lampPart.Material = if isOn then Enum.Material.Neon else Enum.Material.SmoothPlastic
			end
		end
	end

	-- WHAT IT SAYS
	local function isNear(far: number): boolean
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		return root ~= nil and root:IsA("BasePart") and (root.Position - base.Position).Magnitude < far
	end
	local lastN = 0
	table.insert(links, model:GetAttributeChangedSignal("Voice"):Connect(function()
		local said = decode(model:GetAttribute("Voice"))
		if not said then
			talksTo = 0
			lastN = 0
			hideLine()
			EonVoice.stop("Plug")
			return
		elseif said.n == lastN then
			return
		end
		lastN = said.n
		talksTo = said.ends
		if isNear(HEARD) then
			showLine(said.text, said.ends - Workspace:GetServerTimeNow() + 0.7)
			EonVoice.say(said.text, { key = "Plug", within = 0.7 })
			Foley.at("VoiceHiss", base.CFrame * PlugRules.PLUG_AT.VOICE)
		end
	end))
	-- Its lines, spoken ahead of time, once somebody has driven out.
	local isReady = false
	local function prepare()
		if not isReady and ((model:GetAttribute("Allowed") or 0) :: number) > 0 then
			isReady = true
			for _, text in PlugRules.LINES do
				EonVoice.prepare(text)
			end
		end
	end
	table.insert(links, model:GetAttributeChangedSignal("Allowed"):Connect(prepare))
	prepare()

	-- THE PLUG, a little further out with the work.
	type Bit = { part: BasePart, at: CFrame }
	local bits: { [string]: { Bit } } = {}
	for _, item in model:GetChildren() do
		local name = item:GetAttribute("PlugOf")
		if type(name) == "string" and item:IsA("BasePart") then
			local list = bits[name] or {}
			table.insert(list, { part = item, at = base.CFrame:ToObjectSpace(item.CFrame) })
			bits[name] = list
		end
	end
	local out: { [string]: number } = {}
	local function movePlugs(now: number, dt: number)
		local fight = decode(model:GetAttribute("Fight"))
		local work = model:GetAttribute("Work")
		for name, list in bits do
			local goal = if fight and fight.plug == name and type(work) == "number" then (if fight.isOpen then 0.35 else work) else 0
			local was = out[name] or 0
			local is = was + (goal - was) * math.min(1, dt * 12)
			if math.abs(is - was) > 0.0005 or is > 0.01 then
				out[name] = is
				-- It fights back.
				local shake = if goal > was + 0.002 then math.noise(now * 24, 3) * 0.06 else 0
				for _, bit in list do
					bit.part.CFrame = base.CFrame * CFrame.new(shake, 0, -is * OUT) * bit.at
				end
			end
		end
	end

	local isMoving = false
	table.insert(links, RunService.RenderStepped:Connect(function(dt: number)
		local camera = Workspace.CurrentCamera
		local isClose = camera ~= nil and (camera.CFrame.Position - base.Position).Magnitude < FAR
		if not isClose and not isMoving then
			return
		end
		isMoving = isClose
		local now = Workspace:GetServerTimeNow()
		for _, arm in arms do
			local state = arm.state
			moveArm(arm, base.CFrame, now)
			if state and state.mood == "Swing" and arm.name == "High" and not arm.hasLanded and now >= state.ends then
				arm.hasLanded = true
				Foley.at("ArmSlam", base.CFrame * arm.pose.claw)
			end
		end
		moveLight(now)
		lightPosts(now)
		movePlugs(now, dt)
		if lineTo > 0 and os.clock() > lineTo then
			lineTo = 0
			hideLine()
		end
	end))
	model.Destroying:Connect(function()
		for _, link in links do
			link:Disconnect()
		end
		hideLine()
	end)
end

local started = false
function PlugFx.start(round: Instance)
	if started then
		return
	end
	started = true
	task.spawn(function()
		local signal = round:WaitForChild("SortieAction") :: RemoteEvent
		signal.OnClientEvent:Connect(function(what: unknown, way: unknown)
			if what ~= "Knock" or typeof(way) ~= "Vector3" then
				return
			end
			local character = player.Character
			local root = character and character:FindFirstChild("HumanoidRootPart")
			if root and root:IsA("BasePart") and way.Magnitude > 0.05 then
				root.AssemblyLinearVelocity = way.Unit * 32 + Vector3.new(0, 20, 0)
			end
		end)
	end)
	CollectionService:GetInstanceAddedSignal("Nest"):Connect(function(model: Instance)
		task.spawn(watchNest, model)
	end)
	for _, model in CollectionService:GetTagged("Nest") do
		task.spawn(watchNest, model)
	end
end

return PlugFx
