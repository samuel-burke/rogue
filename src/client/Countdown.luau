--!strict
-- The last seconds before something lands. Every light in the hall sinks with
-- each beat, the edges of the picture close in red, and the lens creeps nearer.
-- The beats come faster until it lands, or until somebody stops it, and then it
-- all lets go at once. The sound of it is the music's (Soundtrack.luau), with a
-- heartbeat that rises and races along.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Cinema = require(script.Parent.Cinema)
local Lights = require(script.Parent.Lights)
local Moments = require(script.Parent.Moments)
local Soundtrack = require(script.Parent.Soundtrack)

local YARD, AWAY = Vector3.new(0, 0, 50), 70
local FROM = 8 -- seconds left when it starts
local SLOW, FAST = 0.95, 0.3 -- between beats, at the start and at the end
local RED = Color3.fromRGB(190, 12, 8)
local TIMED: { [string]: boolean } = { Assault = true, Launch = true, Satellite = true, Switch = true }

local player = Players.LocalPlayer
local Countdown = {}

local started = false
function Countdown.start(round: Instance)
	if started then
		return
	end
	started = true

	local gui = Instance.new("ScreenGui")
	gui.Name = "Countdown"
	gui.ResetOnSpawn = false
	gui.ScreenInsets = Enum.ScreenInsets.None
	gui.DisplayOrder = -1
	gui.Enabled = false
	-- One soft edge for each side, thickest at the rim.
	local edges: { Frame } = {}
	for index, side in {
		{ at = UDim2.fromScale(0, 0), size = UDim2.fromScale(0.2, 1), turn = 0 },
		{ at = UDim2.fromScale(0.8, 0), size = UDim2.fromScale(0.2, 1), turn = 180 },
		{ at = UDim2.fromScale(0, 0), size = UDim2.fromScale(1, 0.24), turn = 90 },
		{ at = UDim2.fromScale(0, 0.76), size = UDim2.fromScale(1, 0.24), turn = 270 },
	} do
		local edge = Instance.new("Frame")
		edge.BorderSizePixel = 0
		edge.BackgroundColor3 = RED
		edge.BackgroundTransparency = 1
		edge.Position = side.at
		edge.Size = side.size
		local fade = Instance.new("UIGradient")
		fade.Rotation = side.turn
		fade.Transparency = NumberSequence.new(0, 1)
		fade.Parent = edge
		edge.Parent = gui
		edges[index] = edge
	end
	gui.Parent = player:WaitForChild("PlayerGui")

	local function setEdges(clear: number, seconds: number)
		local info = TweenInfo.new(seconds, Enum.EasingStyle.Sine)
		for _, edge in edges do
			TweenService:Create(edge, info, { BackgroundTransparency = clear }):Play()
		end
	end

	-- Seconds until the next bad thing, whichever clock it is on.
	local function left(): number?
		if not TIMED[round:GetAttribute("State") :: string] or round:GetAttribute("Outcome") ~= "" or player:GetAttribute("InScene") then
			return nil
		end
		local strike = Moments.landing()
		if strike then
			-- Out on a strike, what runs at the base is not over their head.
			local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
			if root and root:IsA("BasePart") and ((root.Position - YARD) * Vector3.new(1, 0, 1)).Magnitude > AWAY then
				strike = nil
			end
		end
		local whole = ((round:GetAttribute("EndsAt") or 0) :: number) - Workspace:GetServerTimeNow()
		-- The rocket leaving is not a bad thing, and it has a film.
		if round:GetAttribute("State") ~= "Launch" and whole > 0 and (not strike or whole < strike) then
			return whole
		end
		return strike
	end

	local isOn = false
	local beatAt, checkAt = 0, 0
	RunService.Heartbeat:Connect(function()
		local clock = os.clock()
		if clock < checkAt then
			return
		end
		checkAt = clock + 0.05
		local seconds = left()
		if not seconds or seconds > FROM then
			if isOn then
				isOn = false
				Soundtrack.race(0)
				setEdges(1, 0.5)
				task.delay(0.55, function()
					gui.Enabled = isOn
				end)
			end
			return
		end
		if not isOn then
			isOn = true
			beatAt = 0
			gui.Enabled = true
		end
		if clock < beatAt then
			return
		end
		local near = 1 - math.clamp(seconds / FROM, 0, 1)
		Soundtrack.race(near)
		local gap = SLOW + (FAST - SLOW) * near
		beatAt = clock + gap
		if GuiService.ReducedMotionEnabled then
			-- Steady, with nothing flashing.
			setEdges(0.6 - 0.3 * near, 0.6)
			return
		end
		setEdges(0.45 - 0.35 * near, 0.07)
		task.delay(0.09, function()
			if isOn then
				setEdges(0.85 - 0.35 * near, gap * 0.8)
			end
		end)
		Lights.beat(0.75 - 0.5 * near, gap)
		Cinema.kick(-0.6 - 1.4 * near)
	end)
end

return Countdown
