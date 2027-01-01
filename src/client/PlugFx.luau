--!strict
-- What is seen and heard of the plug boxes (server/PlugBoxes.luau): the light that runs
-- along a cable, the bolts that light up, the arms, the lamp that looks for people, EON's
-- lies as it says them, and the door that swings open. The server only says what begins
-- when. Every screen moves it by itself, at its own frame rate.
--
-- The one thing on the screen itself is what EON says, as a line under the picture, for
-- whoever is near enough to hear it.

local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local PlugMoreFx = require(script.Parent.PlugMoreFx)
local PlugNames = require(ReplicatedStorage.Shared.PlugNames)
local PlugPose = require(ReplicatedStorage.Shared.PlugPose)
local PlugWays = require(ReplicatedStorage.Shared.PlugWays)
local EonVoice = require(script.Parent.EonVoice)
local Foley = require(script.Parent.Foley)
local Kit = require(script.Parent.ScreenKit)

local PlugFx = {}

local FAR = 260 -- the machine further off than this stands still
local HEARD = 70
local PALE = Color3.fromRGB(226, 238, 255)
local RED = Color3.fromRGB(255, 52, 34)
local AMBER = Color3.fromRGB(255, 158, 58)
local DEAD = Color3.fromRGB(20, 21, 24)
local STEEL = Color3.fromRGB(96, 102, 110)
local HOT = Color3.fromRGB(255, 226, 170)
local GREEN = Color3.fromRGB(110, 230, 120)
local FLICKER = 9 -- a second

local player = Players.LocalPlayer

type Arm = { name: string, state: PlugPose.State?, isSet: boolean, last: PlugPose.Pose, pose: PlugPose.Pose, parts: { [string]: BasePart }, shadow: BasePart, edge: BasePart, hasLanded: boolean }

-- What each noise of the server's sounds like (Foley.luau).
local NOISES: { [string]: { string } } = {
	Trap = { "Shock", "Denied" },
	LockOut = { "MotorDoor" },
	DoorFree = { "DoorOpen", "PanelFall" },
	FuseOut = { "Shock", "EyeDark" },
	BoltOff = { "PanelFall" },
	LockShut = { "Denied", "Slam" },
	HookOn = { "ToolDown" },
	RopeTight = { "CarScrape" },
	DoorBend = { "Pry" },
	DoorTear = { "PryBreak", "Smash" },
	CableCut = { "CableCut", "Shock" },
	ArmLimp = { "ArmLimp" },
	SwitchDown = { "Lever" },
	BatteryIn = { "FusePull" },
}
for name, list in PlugMoreFx.NOISES do
	NOISES[name] = list
end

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

-- ONE PLACE ------------------------------------------------------------------------------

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
	do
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

local SWING = TweenInfo.new(0.7, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
local FALL = TweenInfo.new(0.55, Enum.EasingStyle.Quad, Enum.EasingDirection.In)

-- Its door, and how its cable runs.
local function watchBox(model: Instance, links: { RBXScriptConnection })
	local door, frame = model:WaitForChild("Door", 5), model:WaitForChild("BoxFrame", 5)
	if not door or not door:IsA("BasePart") or not frame or not frame:IsA("BasePart") then
		return
	end
	local home = door.CFrame
	local wide = door.Size.X / 2
	-- Its number is painted on it, and goes with it.
	local number = model:FindFirstChild("Number")
	local painted = if number and number:IsA("BasePart") then home:ToObjectSpace(number.CFrame) else CFrame.identity
	local function turn(info: TweenInfo, goal: CFrame)
		TweenService:Create(door, info, { CFrame = goal }):Play()
		if number and number:IsA("BasePart") then
			TweenService:Create(number, info, { CFrame = goal * painted }):Play()
		end
	end
	local function read()
		local how = model:GetAttribute("Door")
		if how == "Open" then
			turn(SWING, home * CFrame.new(-wide, 0, 0) * CFrame.Angles(0, math.rad(-112), 0) * CFrame.new(wide, 0, 0))
		elseif how == "Torn" then
			-- On its back, a few steps out.
			turn(FALL, frame.CFrame * CFrame.new(2.6, 0.35, -9) * CFrame.Angles(math.rad(90), 0, math.rad(24)))
		else
			door.CFrame = home
			if number and number:IsA("BasePart") then
				number.CFrame = home * painted
			end
		end
	end
	table.insert(links, model:GetAttributeChangedSignal("Door"):Connect(read))
	if model:GetAttribute("Door") ~= "Shut" then
		read()
	end
end

local function watchNest(model: Instance)
	if not model:IsA("Model") then
		return
	end
	local folder = model:WaitForChild("PlugBoxes", 10)
	local base = model:WaitForChild("Lines", 10) -- it stands where the machine does
	if not folder or not base or not base:IsA("BasePart") then
		return
	end
	local mine = Instance.new("Folder") -- what only this screen has
	mine.Name = "PlugFx"
	mine.Parent = model
	local links: { RBXScriptConnection } = {}
	local stands: { [number]: Instance } = {}
	local function addBox(item: Instance)
		local number = item:GetAttribute("Number")
		if item.Name == "PlugBox" and type(number) == "number" then
			stands[number] = item
			task.spawn(watchBox, item, links)
		end
	end
	table.insert(links, folder.ChildAdded:Connect(addBox))
	for _, item in folder:GetChildren() do
		addBox(item)
	end

	local function isNear(far: number): boolean
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		return root ~= nil and root:IsA("BasePart") and (root.Position - base.Position).Magnitude < far
	end

	-- NOISES
	local lastNoise = 0
	table.insert(links, model:GetAttributeChangedSignal("Noise"):Connect(function()
		local noise = decode(model:GetAttribute("Noise"))
		if noise and noise.n ~= lastNoise then
			lastNoise = noise.n
			for _, name in NOISES[noise.name] or {} do
				Foley.at(name, Vector3.new(noise.x, noise.y, noise.z))
			end
		end
	end))

	-- THE LIGHT ON A CABLE: a bright piece that runs along it.
	local spark = ghost(mine, "Pulse", Vector3.new(3.4, 0.6, 0.6), PALE, Enum.Material.Neon)
	spark.Shape = Enum.PartType.Cylinder
	spark.Transparency = 1
	local glow = Instance.new("PointLight")
	glow.Range = 16
	glow.Brightness = 5
	glow.Shadows = false
	glow.Enabled = false
	glow.Parent = spark
	type Pulse = { path: { Vector3 }, long: number, from: number, ends: number, isBack: boolean }
	local pulse: Pulse? = nil
	local function readTrail()
		pulse = nil
		local new = decode(model:GetAttribute("Trail"))
		local stand = if new and new.kind == "Pulse" then stands[new.box] else nil
		local list = if stand then decode(stand:GetAttribute("Path")) else nil
		if not list then
			return
		end
		local path: { Vector3 }, long = {}, 0
		for index, p in list do
			path[index] = Vector3.new(p[1], p[2] + 0.12, p[3])
			long += if index > 1 then (path[index] - path[index - 1]).Magnitude else 0
		end
		local name = if new.plug then PlugNames.BY[new.plug] else nil
		local color = if name then name.color else PALE
		spark.Color, glow.Color = color, color
		pulse = { path = path, long = long, from = new.from, ends = new.ends, isBack = new.isBack == true }
	end
	table.insert(links, model:GetAttributeChangedSignal("Trail"):Connect(readTrail))
	readTrail()
	local function movePulse(now: number)
		local one = pulse
		local share = if one then (now - one.from) / math.max(0.1, one.ends - one.from) else -1
		local isOn = one ~= nil and share >= 0 and share <= 1
		spark.Transparency = if isOn then 0 else 1
		glow.Enabled = isOn
		if not one or not isOn then
			return
		end
		local left = (if one.isBack then 1 - share else share) * one.long
		for index = 2, #one.path do
			local a, b = one.path[index - 1], one.path[index]
			local step = (b - a).Magnitude
			if left <= step or index == #one.path then
				local at = a:Lerp(b, math.clamp(left / math.max(0.01, step), 0, 1))
				spark.CFrame = base.CFrame * CFrame.lookAt(at, at + (b - a)) * ACROSS
				return
			end
			left -= step
		end
	end

	-- THE LOCK: whatever way it is that the open box asks for.
	local lock: any = nil
	local frame = base.CFrame
	local gear: { [string]: Instance } = {}
	local lamps: { BasePart } = {}
	local plates: { BasePart } = {}
	local switches: { BasePart } = {}
	local arms: { [string]: Arm } = {}
	local more = PlugMoreFx.new(mine)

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

	local function newArm(name: string): Arm?
		local moves = gear[name .. "Moves"]
		if not moves then
			return nil
		end
		local rest = PlugPose.rest(name)
		local arm: Arm = {
			name = name,
			state = nil,
			isSet = false,
			last = rest,
			pose = rest,
			parts = {},
			shadow = disc(mine, "ArmShadow", PlugWays.HIGH_RADIUS, Color3.new(0, 0, 0), 1),
			edge = disc(mine, "ArmEdge", PlugWays.HIGH_RADIUS + 0.25, AMBER, 1),
			hasLanded = true,
		}
		for _, item in moves:GetChildren() do
			if item:IsA("BasePart") then
				arm.parts[item.Name] = item
			end
		end
		return arm
	end

	local function readArm(new: any)
		local arm = arms[new.name] or newArm(new.name)
		if not arm then
			return
		end
		arms[new.name] = arm
		local old = arm.state
		if not old or old.mood ~= new.mood then
			arm.last = arm.pose
			arm.hasLanded = false
			local at = frame * arm.pose.claw
			if new.mood == "Tell" then
				Foley.at("ArmWind", at)
			elseif new.mood == "Swing" and new.name == "Low" then
				Foley.at("ArmSweep", at)
			end
		end
		arm.state = { mood = new.mood, from = new.from + lock.zero, ends = new.ends + lock.zero, x = new.at[1], z = new.at[3] }
		arm.isSet = new.isSet == true
	end

	local function know(item: Instance)
		if gear[item.Name] == item then
			return
		end
		gear[item.Name] = item
		if item:IsA("BasePart") then
			local list = if item.Name == "CableLamp" then lamps elseif item.Name == "Plate" then plates elseif item.Name == "Switch" then switches else nil
			if list and not table.find(list, item) then
				table.insert(list, item)
			end
		end
	end

	local function forget()
		PlugMoreFx.clear(more)
		table.clear(gear)
		table.clear(lamps)
		table.clear(plates)
		table.clear(switches)
		for _, arm in arms do
			arm.shadow:Destroy()
			arm.edge:Destroy()
		end
		table.clear(arms)
		cone.Enabled, spot.Enabled = false, false
		pool.Transparency = 1
	end

	local lastMood = ""
	local function readLock()
		local new = decode(model:GetAttribute("Lock"))
		if not new then
			lock = nil
			forget()
			return
		end
		if not lock or lock.box ~= new.box or lock.way ~= new.way then
			forget()
			lastMood = ""
		end
		lock = new
		local stand = stands[new.box]
		local mark = stand and stand:FindFirstChild("BoxFrame")
		if mark and mark:IsA("BasePart") then
			frame = mark.CFrame
		end
		if not next(gear) then
			for _, item in if folder:FindFirstChild("LockGear") then (folder:FindFirstChild("LockGear") :: Instance):GetChildren() else {} do
				know(item)
			end
		end
		if new.isFree then
			cone.Enabled, spot.Enabled = false, false
			pool.Transparency = 1
			PlugMoreFx.stop(more, gear)
			-- Whatever they were about to do, they hang now.
			for _, arm in arms do
				local old = arm.state
				if old and old.mood ~= "Limp" then
					local now = Workspace:GetServerTimeNow()
					arm.last = arm.pose
					arm.state = { mood = "Limp", from = now, ends = now + 1, x = old.x, z = old.z }
				end
			end
			return
		end
		if new.way == "Arms" then
			for _, one in new.view.arms or {} do
				readArm(one)
			end
		elseif new.way == "Light" then
			local mood = new.view.mood
			if mood ~= lastMood then
				local at = frame * PlugWays.LAMP_AT
				if mood == "Look" then
					Foley.at("EyeDark", at)
				elseif mood == "Stare" then
					Foley.at("EyeOpen", at)
				elseif mood == "Red" then
					Foley.at("EyeSeen", at)
				elseif mood == "Blind" then
					Foley.at("Shock", at)
				end
				lastMood = mood
			end
		end
	end
	table.insert(links, model:GetAttributeChangedSignal("Lock"):Connect(readLock))
	-- What is built for it can come a moment later.
	table.insert(links, folder.DescendantAdded:Connect(function(item: Instance)
		if item.Parent and item.Parent.Name == "LockGear" then
			know(item)
			if lock and lock.way == "Arms" then
				readLock()
			end
		end
	end))
	readLock()

	local function moveLight(now: number)
		local view = lock.view
		local isLit = view.mood ~= "Look" and view.mood ~= "Blind"
		cone.Enabled, spot.Enabled = isLit, isLit
		pool.Transparency = if isLit then 0.72 else 1
		local eye = gear.EyeTarget and gear.EyeTarget:FindFirstChild("Eye")
		if eye and eye:IsA("BasePart") then
			eye.Color = if view.mood == "Red" then RED elseif isLit then PlugNames.BY.RADAR.color else DEAD
		end
		if not isLit then
			return
		end
		local long = view.ends - view.from
		local share = if long <= 0 then 1 else math.clamp((now - lock.zero - view.from) / long, 0, 1)
		if view.mood == "Red" then
			share = math.min(1, share * 8) -- on them at once
		end
		local at = Vector3.new(view.a[1] + (view.b[1] - view.a[1]) * share, 0.1, view.a[3] + (view.b[3] - view.a[3]) * share)
		local color = if view.mood == "Red" then RED else PALE
		local high, low = frame * PlugWays.LAMP_AT, frame * at
		lamp.CFrame = CFrame.lookAt(high, low)
		pool.Size = Vector3.new(0.08, view.radius * 2, view.radius * 2)
		pool.CFrame = CFrame.new(low) * UPRIGHT
		pool.Color = color
		cone.Color = ColorSequence.new(color)
		cone.Width1 = view.radius * 2
		spot.Color = color
		spot.Angle = math.clamp(math.deg(math.atan(view.radius / math.max(1, (low - high).Magnitude))) * 2 + 4, 10, 90)
	end

	local function paint(item: Instance?, color: Color3, isLit: boolean)
		if item and item:IsA("BasePart") then
			item.Color = color
			item.Material = if isLit then Enum.Material.Neon else Enum.Material.Metal
		end
	end
	local function lightBolts(now: number)
		local view = lock.view
		local step = (now - lock.zero - view.from) / view.beat
		for place, index in view.order do
			local item = gear[`Bolt{index}`]
			local bolt = item and item:FindFirstChild("Bolt")
			if bolt and bolt:IsA("BasePart") then
				local isOff = view.phase == "Shoot" and place <= view.got
				bolt.Transparency = if isOff then 1 else 0
				if view.phase == "Show" then
					local isLit = math.floor(step) == place - 1 and step % 1 < 0.78
					paint(bolt, if isLit then HOT else STEEL, isLit)
				elseif view.phase == "Shoot" then
					paint(bolt, AMBER, true)
				else
					paint(bolt, RED:Lerp(STEEL, 0.55), false)
				end
			end
		end
	end
	local function lightCables(now: number)
		local view = lock.view
		local isTalking = now - lock.zero < view.talksTo
		for _, item in lamps do
			local index = item:GetAttribute("Cable")
			local state = if type(index) == "number" then view.cables[index] else nil
			local beat = math.noise(now * FLICKER, (if type(index) == "number" then index else 0) * 7.3, 0.5)
			local isOn = if state == "Live" then isTalking and beat > -0.12
				elseif state == "Dead" then not view.isLoose or beat > -0.05 -- all the time, whether it talks or not
				else false
			paint(item, if isOn then AMBER else DEAD, isOn)
		end
	end
	local function showLock(now: number)
		if not lock or lock.isFree or not lock.view then
			return
		end
		local way, view = lock.way, lock.view
		if PlugMoreFx.step(more, way, view, frame, gear, now - lock.zero) then
			return
		elseif way == "Bolts" and view.order then
			lightBolts(now)
		elseif way == "Liar" and view.cables then
			lightCables(now)
		elseif way == "Light" and view.a then
			moveLight(now)
			for _, item in switches do
				local key = item:GetAttribute("Key")
				local index = if type(key) == "string" then tonumber(string.match(key, "%d+")) else nil
				if index then
					paint(item, if view.down[index] then GREEN elseif view.isOut then DEAD else RED, not view.isOut or view.down[index])
				end
			end
		elseif way == "Arms" then
			for _, arm in arms do
				moveArm(arm, frame, now)
				local state = arm.state
				if state and state.mood == "Swing" and arm.name == "High" and not arm.hasLanded and now >= state.ends then
					arm.hasLanded = true
					Foley.at("ArmSlam", frame * arm.pose.claw)
				end
			end
		elseif way == "Crossfire" and view.need then
			for _, item in plates do
				local row = item:GetAttribute("Row")
				if type(row) == "number" then
					item.Transparency = if row <= math.floor(view.done / view.need * 3 + 0.01) then 1 else 0
				end
			end
		end
	end

	-- WHAT IT SAYS
	local lastN = 0
	table.insert(links, model:GetAttributeChangedSignal("Voice"):Connect(function()
		local said = decode(model:GetAttribute("Voice"))
		if not said then
			lastN = 0
			hideLine()
			EonVoice.stop("Plug")
			return
		elseif said.n == lastN then
			return
		end
		lastN = said.n
		if isNear(HEARD) then
			showLine(said.text, said.ends - Workspace:GetServerTimeNow() + 0.7)
			EonVoice.say(said.text, { key = "Plug", within = 0.7 })
			Foley.at("VoiceHiss", frame * PlugWays.PLUG)
		end
	end))
	-- Its lines, spoken ahead of time, once somebody has driven out.
	local isReady = false
	local function prepare()
		if not isReady and ((model:GetAttribute("Allowed") or 0) :: number) > 0 then
			isReady = true
			for _, text in PlugWays.SPOKEN do
				EonVoice.prepare(text)
			end
		end
	end
	table.insert(links, model:GetAttributeChangedSignal("Allowed"):Connect(prepare))
	prepare()

	table.insert(links, RunService.RenderStepped:Connect(function()
		if lineTo > 0 and os.clock() > lineTo then
			lineTo = 0
			hideLine()
		end
		local camera = Workspace.CurrentCamera
		if not camera or (camera.CFrame.Position - base.Position).Magnitude > FAR then
			return
		end
		local now = Workspace:GetServerTimeNow()
		movePulse(now)
		showLock(now)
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
