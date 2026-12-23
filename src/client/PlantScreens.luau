--!strict
-- Draws the plant's signs, gauges and controls from the round attributes. The
-- answer is never sent here.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local MoveData = require(ReplicatedStorage.Shared.MoveData)

local WHITE = Color3.fromRGB(225, 240, 250)
local DIM = Color3.fromRGB(130, 165, 190)
local AMBER = Color3.fromRGB(255, 175, 70)
local RED = Color3.fromRGB(255, 75, 55)
local GREEN = Color3.fromRGB(110, 235, 150)
local ROW = Color3.fromRGB(28, 36, 46)

-- Studs from a screen at which it can be read, and from a control to use it.
-- Keep USE_DISTANCE no larger than PowerPlant.UseDistance.
local READ_DISTANCE = 13
local USE_DISTANCE = 8
-- Seconds between checks of who is close enough.
local TICK = 0.1
local BOXES = { "A", "B", "C", "D" }

type PlantData = {
	heat: number,
	breakers: { { tag: string, load: number, box: string } },
	seals: { { box: string, seal: string } },
}

local player = Players.LocalPlayer

local PlantScreens = {}

local function screen(target: BasePart): SurfaceGui
	local gui = Instance.new("SurfaceGui")
	gui.Name = "Plant" .. target.Name .. "Gui"
	gui.Adornee = target
	gui.Face = Enum.NormalId.Back
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 60
	gui.LightInfluence = 0
	gui.ResetOnSpawn = false
	gui.Parent = player:WaitForChild("PlayerGui")
	return gui
end

local function style(label: any, y: number, w: number, h: number, size: number, color: Color3)
	label.Position = UDim2.fromOffset(0, y)
	label.Size = UDim2.fromOffset(w, h)
	label.BorderSizePixel = 0
	label.Font = Enum.Font.GothamBold
	label.TextSize = size
	label.TextColor3 = color
	label.Text = ""
end

local function text(parent: Instance, y: number, w: number, h: number, size: number, color: Color3): TextLabel
	local label = Instance.new("TextLabel")
	style(label, y, w, h, size, color)
	label.BackgroundTransparency = 1
	label.Parent = parent
	return label
end

local function button(parent: Instance, y: number, w: number, h: number, size: number, onPress: () -> ()): TextButton
	local b = Instance.new("TextButton")
	style(b, y, w, h, size, RED)
	b.BackgroundColor3 = ROW
	b.Parent = parent
	b.Activated:Connect(onPress)
	return b
end

local function isNear(point: Vector3, distance: number): boolean
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return root ~= nil and root:IsA("BasePart") and (root.Position - point).Magnitude <= distance
end

local function child(parent: Instance, name: string): BasePart
	return parent:WaitForChild(name) :: BasePart
end

-- Where the player stands to work a device: in front of its screen, at
-- standing height. Matches the positions the server checks.
local function standing(face: BasePart): Vector3
	local front = face.Position + face.CFrame:VectorToWorldSpace(Vector3.new(0, 0, 2))
	return Vector3.new(front.X, 3, front.Z)
end

-- They go with the hands on them (client/Moves.luau): the lever down with the
-- pull, the plug out all at once.
local LEVER_GOES = TweenInfo.new(0.28, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0, false, 0.12)
local PLUG_GOES = TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, 0, false, MoveData.beat("PullOut") - 0.04)
local BACK = TweenInfo.new(0.3)
local goals: { [BasePart]: CFrame } = {}
local function glide(part: BasePart, goal: CFrame, how: TweenInfo?)
	if goals[part] ~= goal then
		goals[part] = goal
		TweenService:Create(part, how or BACK, { CFrame = goal }):Play()
	end
end

type Device = {
	gui: SurfaceGui,
	screenPart: BasePart,
	stand: Vector3,
	lines: { TextLabel },
	button: TextButton,
	lamp: BasePart,
}

function PlantScreens.start(round: Instance, plant: Instance)
	local requestBreaker = round:WaitForChild("RequestBreaker") :: RemoteEvent
	local requestUnplug = round:WaitForChild("RequestUnplug") :: RemoteEvent

	local function device(model: Instance, label: string, onPress: () -> ()): Device
		local screenPart = child(model, "Screen")
		local gui = screen(screenPart)
		local w, h = math.floor(screenPart.Size.X * 60), math.floor(screenPart.Size.Y * 60)
		local lines = {
			text(gui, 4, w, 36, 30, WHITE),
			text(gui, 42, w, 40, 34, AMBER),
			text(gui, 86, w, 40, 32, WHITE),
			text(gui, 128, w, 28, 19, DIM),
		}
		local b = button(gui, h - 56, w, 52, 30, onPress)
		b.Text = label
		return {
			gui = gui,
			screenPart = screenPart,
			stand = standing(screenPart),
			lines = lines,
			button = b,
			lamp = child(model, "Lamp"),
		}
	end

	local breakerFolder = plant:WaitForChild("Breakers")
	local breakers: { Device } = {}
	local levers: { { part: BasePart, on: CFrame } } = {}
	for index = 1, 4 do
		local model = breakerFolder:WaitForChild("Breaker" .. index)
		breakers[index] = device(model, "PULL", function()
			requestBreaker:FireServer(index)
		end)
		breakers[index].lines[1].Text = "BREAKER " .. index
		local lever = child(model, "Lever")
		levers[index] = { part = lever, on = lever.CFrame }
	end

	local boxFolder = plant:WaitForChild("Boxes")
	local boxes: { [string]: Device } = {}
	local plugs: { [string]: { part: BasePart, inside: CFrame } } = {}
	for _, name in BOXES do
		local model = boxFolder:WaitForChild("Box" .. name)
		boxes[name] = device(model, "UNPLUG", function()
			requestUnplug:FireServer(name)
		end)
		boxes[name].lines[1].Text = "BOX " .. name
		local plug = child(model, "Plug")
		plugs[name] = { part = plug, inside = plug.CFrame }
	end

	local heatPart = child(plant:WaitForChild("HeatGauge"), "Screen")
	local heatGui = screen(heatPart)
	text(heatGui, 12, 360, 40, 34, WHITE).Text = "CORE HEAT"
	local heatValue = text(heatGui, 56, 360, 110, 100, AMBER)
	text(heatGui, 176, 360, 40, 24, DIM).Text = "HAND GAUGE"

	local signGui = screen(child(plant, "PlantSign"))
	-- The sign's long side runs along Z, so it shows on its left face.
	signGui.Face = Enum.NormalId.Left
	text(signGui, 30, 720, 100, 70, AMBER).Text = "POWER PLANT"

	local function decoded(name: string): any
		local value = round:GetAttribute(name)
		return if type(value) == "string" and value ~= "" then HttpService:JSONDecode(value) else nil
	end

	local function draw()
		local data: PlantData? = decoded("PlantData")
		local pulled: { number } = decoded("PlantPulled") or {}
		local unplugged = round:GetAttribute("PlantUnplugged") or ""

		heatValue.Text = if data then tostring(data.heat) else "---"

		for index, d in breakers do
			local info = if data then data.breakers[index] else nil
			local place = table.find(pulled, index)
			d.lines[2].Text = if info then "CABLE " .. info.tag else ""
			d.lines[3].Text = if not info then "" elseif place then "OFF" else `{info.load} MW`
			d.lines[4].Text = if info then `GAUGE READ BY BOX {info.box}` else ""
			d.button.Visible = info ~= nil and not place
			d.lamp.Color = if place then GREEN elseif info then AMBER else DIM
			local lever = levers[index]
			glide(lever.part, if place then lever.on * CFrame.Angles(math.rad(70), 0, 0) else lever.on, if place then LEVER_GOES else nil)
		end

		local seals: { [string]: string } = {}
		if data then
			for _, entry in data.seals do
				seals[entry.box] = entry.seal
			end
		end
		for name, d in boxes do
			local isOut = unplugged == name
			d.lines[2].Text = if seals[name] then "SEAL" else ""
			d.lines[3].Text = seals[name] or ""
			d.lines[4].Text = if isOut then "NO SIGNAL" else ""
			d.button.Visible = data ~= nil and unplugged == ""
			d.lamp.Color = if isOut then GREEN else DIM
			local plug = plugs[name]
			glide(plug.part, if isOut then plug.inside * CFrame.new(0, 0.7, 0.8) else plug.inside, if isOut then PLUG_GOES else nil)
		end
	end

	-- A new round changes many values at once. Draw once for all of them.
	local isWaiting = false
	local function drawSoon()
		if not isWaiting then
			isWaiting = true
			task.defer(function()
				isWaiting = false
				draw()
			end)
		end
	end
	for _, name in { "PlantData", "PlantPulled", "PlantUnplugged" } do
		round:GetAttributeChangedSignal(name):Connect(drawSoon)
	end
	draw()

	-- Step away from a sign and it goes dark, so the crew has to call it out.
	local sinceTick = TICK
	RunService.Heartbeat:Connect(function(delta)
		sinceTick += delta
		if sinceTick < TICK then
			return
		end
		sinceTick = 0
		for _, list in { breakers :: any, boxes :: any } do
			for _, d in list :: { [any]: Device } do
				d.gui.Enabled = isNear(d.screenPart.Position, READ_DISTANCE)
				local canUse = isNear(d.stand, USE_DISTANCE)
				d.button.Active = canUse
				d.button.TextTransparency = if canUse then 0 else 0.6
			end
		end
		heatGui.Enabled = isNear(heatPart.Position, READ_DISTANCE)
	end)
end

return PlantScreens
