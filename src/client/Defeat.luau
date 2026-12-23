--!strict
-- When a round is lost: the breakers go one after another, and then EON opens
-- its eye on the big wall. The times are shared, so the lights (Lights.luau),
-- the music (Soundtrack.luau) and the camera (Cinema.luau) keep to them. All
-- are seconds from the moment the result comes in.

local GuiService = game:GetService("GuiService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Kit = require(script.Parent.ScreenKit)
local Moments = require(script.Parent.Moments)
local Pack = require(script.Parent.Pack)

local Defeat = {
	DARK_AT = { 1.2, 2.1, 3 }, -- one for each bank of lights
	EYE_AT = 4.5,
	CUT_AT = 9.8, -- to black
	BACK_AT = 11,
}

local W, H = 1680, 480
local HELL = Color3.fromRGB(190, 16, 10)
local BLACK = Color3.fromRGB(8, 2, 2)
local GLOW = Color3.fromRGB(255, 44, 30)
local EYE = Vector2.new(W / 2, 196) -- high enough to clear the command table
local RISE = 0.8 -- the pack's phase sound rises this long before its hit

type Eye = { gui: SurfaceGui, lids: { Frame }, pupil: Frame, light: SurfaceLight }

local made: Eye? = nil
local turn = 0

local function circle(parent: Instance, radius: number): Frame
	local f = Kit.frame(parent, EYE.X, EYE.Y, radius * 2, radius * 2, BLACK)
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0.5, 0)
	c.Parent = f
	return f
end

-- Made the first time a round is lost.
local function build(room: Instance): Eye
	local gui = Kit.screen(room:WaitForChild("MapWall") :: BasePart, 30)
	gui.Name = "DefeatGui"
	gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	gui.CanvasSize = Vector2.new(W, H)
	gui.ZOffset = 5 -- over the map and the news
	gui.Enabled = false
	local back = Kit.frame(gui, 0, 0, W, H, HELL)
	back.ClipsDescendants = true
	for _, radius in { 330, 178, 126 } do
		local ring = circle(back, radius)
		ring.BackgroundTransparency = 1
		Kit.stroke(ring, BLACK, 0, 18)
	end
	local pupil = circle(back, 50)
	for y = 0, H, 16 do
		Kit.frame(back, 0, y, W, 4, BLACK, 0.6).ZIndex = 5
	end
	local lids: { Frame } = {}
	for index = 1, 2 do
		local lid = Kit.frame(back, 0, 0, W, H, BLACK)
		lid.ZIndex = 6
		lids[index] = lid
	end

	-- What the wall throws on the crew. A wall screen gives off no light itself.
	local lamp = Instance.new("Part")
	lamp.Name = "DefeatLight"
	lamp.Anchored = true
	lamp.CanCollide = false
	lamp.CanQuery = false
	lamp.CanTouch = false
	lamp.CastShadow = false
	lamp.Transparency = 1
	lamp.Size = Vector3.new(40, 12, 0.2)
	lamp.Position = Vector3.new(0, 13, -31.5)
	local light = Instance.new("SurfaceLight")
	light.Face = Enum.NormalId.Back
	light.Angle = 120
	light.Range = 60
	light.Brightness = 0
	light.Color = GLOW
	light.Shadows = false
	light.Parent = lamp
	lamp.Parent = Workspace
	return { gui = gui, lids = lids, pupil = pupil, light = light }
end

local function shut(eye: Eye)
	eye.lids[1].Position = UDim2.fromOffset(0, EYE.Y - H)
	eye.lids[2].Position = UDim2.fromOffset(0, EYE.Y)
	eye.pupil.Size = UDim2.fromOffset(100, 100)
	eye.light.Brightness = 0
end

local function open(eye: Eye)
	shut(eye)
	eye.gui.Enabled = true
	local isReduced = GuiService.ReducedMotionEnabled
	local info = TweenInfo.new(if isReduced then 1.5 else 0.4, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
	TweenService:Create(eye.lids[1], info, { Position = UDim2.fromOffset(0, -H) }):Play()
	TweenService:Create(eye.lids[2], info, { Position = UDim2.fromOffset(0, H) }):Play()
	TweenService:Create(eye.light, info, { Brightness = 5 }):Play()
	-- It takes a good look.
	local slow = TweenInfo.new(5, Enum.EasingStyle.Sine)
	TweenService:Create(eye.pupil, slow, { Size = UDim2.fromOffset(190, 190) }):Play()
end

local started = false
function Defeat.start(room: Instance, round: Instance)
	if started then
		return
	end
	started = true
	Moments.start(round)

	Moments.Happened:Connect(function(name: string)
		if name ~= "Lost" then
			return
		end
		turn += 1
		local mine = turn
		local function at(seconds: number, run: () -> ())
			task.delay(seconds, function()
				if mine == turn then
					run()
				end
			end)
		end
		for index, seconds in Defeat.DARK_AT do
			at(seconds, function()
				Pack.play("Breaker")
				if index == #Defeat.DARK_AT then
					Pack.play("Thunk")
				end
			end)
		end
		at(Defeat.EYE_AT - RISE, function()
			Pack.play("Phase")
		end)
		at(Defeat.EYE_AT, function()
			local eye = made or build(room)
			made = eye
			open(eye)
		end)
	end)
	round:GetAttributeChangedSignal("State"):Connect(function()
		if round:GetAttribute("State") ~= "Result" then
			turn += 1
			local eye = made
			if eye then
				eye.gui.Enabled = false
				eye.light.Brightness = 0
			end
		end
	end)
end

return Defeat
