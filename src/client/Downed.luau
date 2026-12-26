--!strict
-- Somebody is down for the day (server/Downed.luau). They see it through the eyes of those
-- who are still up, and a click goes to the next. The others see where they lie: a red
-- outline, through walls too, and no label.
--
--   Downed.start()

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local DownRules = require(ReplicatedStorage.Shared.DownRules)
local Kit = require(script.Parent.ScreenKit)

local RED = Color3.fromRGB(255, 60, 45)

local Downed = {}

local function humanoidOf(player: Player): Humanoid?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	return if humanoid and humanoid.Health > 0 then humanoid else nil
end

function Downed.start()
	local me = Players.LocalPlayer :: Player
	local gui = Instance.new("ScreenGui")
	gui.Name = "Downed"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 30
	gui.Enabled = false
	local name = Instance.new("TextLabel")
	name.AnchorPoint = Vector2.new(0.5, 1)
	name.Position = UDim2.new(0.5, 0, 1, -28)
	name.Size = UDim2.fromOffset(320, 26)
	name.BackgroundTransparency = 1
	name.FontFace = Kit.MEDIUM
	name.TextSize = 18
	name.TextColor3 = Color3.new(1, 1, 1)
	name.TextStrokeTransparency = 0.6
	name.Text = ""
	name.Parent = gui
	gui.Parent = me:WaitForChild("PlayerGui")

	local watched: Player? = nil
	local lines: { [Player]: Highlight } = {}

	local function others(): { Player }
		local list = {}
		for _, player in Players:GetPlayers() do
			if player ~= me and humanoidOf(player) then
				table.insert(list, player)
			end
		end
		return list
	end

	UserInputService.InputBegan:Connect(function(input: InputObject, isTaken: boolean)
		local kind = input.UserInputType
		if gui.Enabled and not isTaken and (kind == Enum.UserInputType.MouseButton1 or kind == Enum.UserInputType.Touch or input.KeyCode == Enum.KeyCode.ButtonR1) then
			watched = DownRules.next(others(), watched)
		end
	end)

	RunService.Heartbeat:Connect(function()
		local clock = Workspace:GetServerTimeNow()
		for _, player in Players:GetPlayers() do
			local body = if player ~= me and player:GetAttribute("Down") then player.Character else nil
			local line = lines[player]
			if body and not line then
				line = Instance.new("Highlight")
				line.FillTransparency = 1
				line.OutlineColor = RED
				line.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
				line.Parent = body
				lines[player] = line
			end
			if line and body then
				line.OutlineTransparency = 0.25 + 0.35 * math.abs(math.sin(clock * 2.2))
			elseif line then
				line:Destroy()
				lines[player] = nil
			end
		end
		for player, line in lines do
			if player.Parent ~= Players then
				line:Destroy()
				lines[player] = nil
			end
		end

		local since = me:GetAttribute("Down")
		local camera = Workspace.CurrentCamera
		local isWatching = type(since) == "number" and clock - since >= DownRules.SEES_AFTER and camera ~= nil and camera.CameraType ~= Enum.CameraType.Scriptable
		if isWatching then
			if not watched or watched.Parent ~= Players or not humanoidOf(watched) then
				watched = DownRules.next(others(), nil)
			end
			local humanoid = watched and humanoidOf(watched)
			if humanoid and camera and camera.CameraSubject ~= humanoid then
				camera.CameraSubject = humanoid
				name.Text = (watched :: Player).DisplayName
			end
			gui.Enabled = humanoid ~= nil
		elseif gui.Enabled or watched then
			gui.Enabled, watched = false, nil
			local humanoid = humanoidOf(me)
			if humanoid and camera and camera.CameraType ~= Enum.CameraType.Scriptable then
				camera.CameraSubject = humanoid
			end
		end
	end)
end

return Downed
