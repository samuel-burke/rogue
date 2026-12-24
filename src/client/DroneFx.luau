--!strict
-- What the drones outside and the failing machines inside look like from here:
-- the bomber's lamp and red line, the blast, the sign that a spy has found you,
-- and the lights that dip in a power surge. The server (Drones.luau,
-- Hazards.luau) says what happens, nothing here changes it.
--
-- The blast is for every Explosion in the game, so a fuel cell and a charge on
-- the road get it as well. Its sound is Foley.luau's.
--
-- Nothing flashes more than twice a second across the screen, and none of it
-- does with reduced motion on.

local Debris = game:GetService("Debris")
local GuiService = game:GetService("GuiService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Cinema = require(script.Parent.Cinema)
local Foley = require(script.Parent.Foley)
local Kit = require(script.Parent.ScreenKit)
local Sounds = require(script.Parent.Sounds)

local FIRE = "rbxasset://textures/particles/fire_main.dds"
local SMOKE = "rbxasset://textures/particles/smoke_main.dds"
local SPARK = "rbxasset://textures/particles/sparkles_main.dds"
local BLAST_FAR = 260 -- not drawn beyond this
local RED = Color3.fromRGB(255, 40, 25)

type Bomber = { model: Model, light: PointLight?, line: Beam?, turn: number }

local player = Players.LocalPlayer
local DroneFx = {}

-- THE BLAST ---------------------------------------------------------------------

local function puff(parent: Instance, texture: string, count: number, set: { [string]: any }): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Texture = texture
	e.Enabled = false
	e.Rotation = NumberRange.new(0, 360)
	for key, value in set do
		(e :: any)[key] = value
	end
	e.Parent = parent
	e:Emit(count)
	return e
end

local function blast(at: Vector3)
	local camera = Workspace.CurrentCamera
	local distance = if camera then (camera.CFrame.Position - at).Magnitude else 0
	if distance > BLAST_FAR then
		return
	end
	local spot = Instance.new("Attachment")
	spot.Name = "Blast"
	spot.WorldPosition = at
	spot.Parent = Workspace.Terrain
	Debris:AddItem(spot, 6)
	-- A white heart for a moment, then fire, then smoke that hangs.
	puff(spot, SPARK, 2, {
		Lifetime = NumberRange.new(0.09, 0.12),
		Speed = NumberRange.new(0),
		Size = NumberSequence.new(16, 24),
		LightEmission = 1,
		Color = ColorSequence.new(Color3.fromRGB(255, 240, 210)),
		Transparency = NumberSequence.new(0.1, 1),
	})
	puff(spot, FIRE, 26, {
		Lifetime = NumberRange.new(0.35, 0.75),
		Speed = NumberRange.new(16, 38),
		Drag = 5,
		SpreadAngle = Vector2.new(180, 180),
		RotSpeed = NumberRange.new(-120, 120),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 4), NumberSequenceKeypoint.new(0.35, 9), NumberSequenceKeypoint.new(1, 2) }),
		LightEmission = 0.8,
		Color = ColorSequence.new(Color3.fromRGB(255, 214, 130), Color3.fromRGB(220, 60, 16)),
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.5, 0.25), NumberSequenceKeypoint.new(1, 1) }),
	})
	puff(spot, SMOKE, 16, {
		Lifetime = NumberRange.new(1.8, 3.4),
		Speed = NumberRange.new(6, 16),
		Drag = 2.5,
		SpreadAngle = Vector2.new(180, 180),
		Acceleration = Vector3.new(0, 5, 0),
		RotSpeed = NumberRange.new(-25, 25),
		Size = NumberSequence.new(5, 17),
		Color = ColorSequence.new(Color3.fromRGB(70, 64, 60), Color3.fromRGB(28, 27, 28)),
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.9), NumberSequenceKeypoint.new(0.15, 0.35), NumberSequenceKeypoint.new(1, 1) }),
	})
	puff(spot, SPARK, 38, {
		Lifetime = NumberRange.new(0.6, 1.5),
		Speed = NumberRange.new(35, 85),
		Drag = 1.2,
		SpreadAngle = Vector2.new(180, 180),
		Acceleration = Vector3.new(0, -70, 0),
		Size = NumberSequence.new(0.55, 0),
		LightEmission = 1,
		Color = ColorSequence.new(Color3.fromRGB(255, 200, 110), Color3.fromRGB(255, 90, 30)),
	})
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 170, 90)
	light.Range = 60
	light.Brightness = 9
	light.Shadows = false
	light.Parent = spot
	TweenService:Create(light, TweenInfo.new(0.7, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Brightness = 0 }):Play()
	-- The ground carries it a little way.
	local near = 1 - math.clamp(distance / 130, 0, 1)
	if near > 0 then
		Cinema.shake(0.75 * near)
		if near > 0.65 then
			Cinema.kick(5 * near)
		end
	end
end

-- THE BOMBER --------------------------------------------------------------------

local bombers: { [Instance]: Bomber } = {}

local function follow(model: Instance)
	if not model:IsA("Model") or model.Name ~= "Drone" then
		return
	end
	-- Its parts and its kind may be a moment behind it.
	task.spawn(function()
		local body = model:WaitForChild("Body", 5)
		local kind = model:GetAttribute("Kind")
		if not body or (kind ~= "Bomber" and kind ~= "Swarm") then
			return
		end
		bombers[model] = {
			model = model,
			light = model:FindFirstChildWhichIsA("PointLight", true) :: PointLight?,
			line = model:FindFirstChildWhichIsA("Beam", true) :: Beam?,
			turn = 0,
		}
	end)
end

local function stepBombers(dt: number)
	for model, bomber in bombers do
		if model.Parent == nil or model:GetAttribute("Hits") == 2 then
			bombers[model] = nil
			if bomber.line then
				bomber.line.Enabled = false
			end
			continue
		end
		-- A small lamp far off, so it may blink as fast as it likes.
		bomber.turn += dt * ((model:GetAttribute("Blink") or 1) :: number)
		local isLit = bomber.turn % 1 < 0.5
		if bomber.light then
			bomber.light.Brightness = if isLit then 5 else 0.4
		end
		if bomber.line then
			local wide = if isLit then 0.34 else 0.14
			bomber.line.Width0 = wide * 0.6
			bomber.line.Width1 = wide * 1.6
		end
	end
end

-- FOUND -------------------------------------------------------------------------

local function makeSign(): (Frame, TextLabel)
	local gui = Instance.new("ScreenGui")
	gui.Name = "Spied"
	gui.ResetOnSpawn = false
	gui.ScreenInsets = Enum.ScreenInsets.None
	gui.DisplayOrder = 3
	gui.Parent = player:WaitForChild("PlayerGui")
	local frame = Instance.new("Frame")
	frame.Size = UDim2.fromScale(1, 1)
	frame.BackgroundTransparency = 1
	frame.Visible = false
	frame.Parent = gui
	-- Only the edges, so nothing is covered.
	for _, info in { { 0, 0, 1, 0.13, 90 }, { 0, 0.87, 1, 0.13, -90 }, { 0, 0, 0.07, 1, 0 }, { 0.93, 0, 0.07, 1, 180 } } do
		local edge = Instance.new("Frame")
		edge.Position = UDim2.fromScale(info[1], info[2])
		edge.Size = UDim2.fromScale(info[3], info[4])
		edge.BackgroundColor3 = RED
		edge.BorderSizePixel = 0
		edge.Parent = frame
		local fade = Instance.new("UIGradient")
		fade.Rotation = info[5]
		fade.Transparency = NumberSequence.new(0.62, 1)
		fade.Parent = edge
	end
	local label = Kit.centered(frame, 0, 0, 320, 26, 20, Color3.fromRGB(255, 120, 100))
	label.AnchorPoint = Vector2.new(0.5, 0)
	label.Position = UDim2.new(0.5, 0, 0.2, 72) -- under the top box and the lines people say, also on a phone
	label.TextStrokeTransparency = 0.45
	label.Text = "EON SEES YOU"
	return frame, label
end

-- FAILING MACHINES -----------------------------------------------------------------

local function crackle(source: Instance)
	if source.Name ~= "Failing" or not source:IsA("BasePart") then
		return
	end
	task.spawn(function()
		Foley.at("Shock", source.Position)
		while source.Parent do
			task.wait(0.9 + math.random() * 1.1)
			local sparks = source:FindFirstChild("Sparks")
			if not source.Parent or not sparks or not (sparks :: ParticleEmitter).Enabled then
				return
			end
			Foley.at("Shock", source.Position, 0.35)
		end
	end)
end

local started = false
function DroneFx.start(room: Instance, round: Instance)
	if started then
		return
	end
	started = true

	Workspace.ChildAdded:Connect(function(child: Instance)
		if child:IsA("Explosion") then
			blast(child.Position)
		end
	end)

	local world = room:WaitForChild("Hazards")
	world.ChildAdded:Connect(function(child: Instance)
		follow(child)
		crackle(child)
	end)
	for _, child in world:GetChildren() do
		follow(child)
		crackle(child)
	end

	-- Two dips of the light, half a second apart, and back.
	local dip = Instance.new("ColorCorrectionEffect")
	dip.Name = "Surge"
	dip.Parent = Lighting
	round:GetAttributeChangedSignal("Surge"):Connect(function()
		local at = round:GetAttribute("Surge")
		if type(at) ~= "number" or Workspace:GetServerTimeNow() - at > 3 then
			return
		end
		if GuiService.ReducedMotionEnabled then
			return
		end
		task.spawn(function()
			for _, deep in { -0.22, -0.13 } do
				dip.Brightness = deep
				TweenService:Create(dip, TweenInfo.new(0.42, Enum.EasingStyle.Quad), { Brightness = 0 }):Play()
				task.wait(0.55)
			end
		end)
	end)

	local sign, label = makeSign()
	local shown = 0
	player:GetAttributeChangedSignal("Spied"):Connect(function()
		if player:GetAttribute("Spied") then
			Sounds.play("Tick")
		end
	end)
	RunService.RenderStepped:Connect(function(dt: number)
		stepBombers(dt)
		local isOn = player:GetAttribute("Spied") == true and player:GetAttribute("InScene") ~= true and player:GetAttribute("InPanel") ~= true
		shown = math.clamp(shown + (if isOn then dt / 0.25 else -dt / 0.4), 0, 1)
		sign.Visible = shown > 0
		if shown > 0 then
			-- It breathes, slowly.
			local breath = if GuiService.ReducedMotionEnabled then 0 else 0.12 * math.sin(os.clock() * 3)
			for _, child in sign:GetChildren() do
				if child:IsA("Frame") then
					child.BackgroundTransparency = 1 - shown * (0.8 + breath)
				end
			end
			label.TextTransparency = 1 - shown
		end
	end)
end

return DroneFx
