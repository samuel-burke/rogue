--!strict
-- One short note near the bottom of the screen while EON holds a system: which one,
-- and that it costs the base until somebody takes it back (server/Hunt.luau does the
-- real work). Gone while a mini game or a scene is up, and for whoever is out on a
-- strike.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local RoundState = require(ReplicatedStorage.Shared.RoundState)
local Kit = require(script.Parent.ScreenKit)

local NOTE_W, NOTE_H = 400, 22
local TICK = 0.25
local BASE = 110 -- studs from the middle of the hall that count as home

local player = Players.LocalPlayer
local SystemEffects = {}
local started = false

-- "" when EON has nothing.
function SystemEffects.words(owned: { string }): string
	if #owned == 0 then
		return ""
	elseif #owned == 1 then
		return `EON HAS {owned[1]}. TAKE IT BACK`
	end
	return `EON HAS {table.concat(owned, ", ", 1, #owned - 1)} AND {owned[#owned]}. TAKE THEM BACK`
end

function SystemEffects.start(round: Instance)
	if started then
		return
	end
	started = true

	local gui = Instance.new("ScreenGui")
	gui.Name = "SystemEffects"
	gui.ResetOnSpawn = false
	gui.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets
	gui.DisplayOrder = 5
	gui.Enabled = false
	gui.Parent = player:WaitForChild("PlayerGui")
	-- Above the hazard hints (HazardHud.luau).
	local label = Kit.centered(gui, 0, 0, NOTE_W, NOTE_H, 15, Kit.RED)
	label.AnchorPoint = Vector2.new(0.5, 1)
	label.Position = UDim2.new(0.5, 0, 1, -158)
	label.BackgroundColor3 = Kit.INK
	label.BackgroundTransparency = 0.3
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 4)
	corner.Parent = label

	local function read()
		local ok, list = pcall(function()
			return HttpService:JSONDecode((round:GetAttribute("Owned") or "[]") :: string)
		end)
		label.Text = SystemEffects.words(if ok and type(list) == "table" then list else {})
	end
	round:GetAttributeChangedSignal("Owned"):Connect(read)
	read()

	local tickAt = 0
	RunService.Heartbeat:Connect(function()
		local clock = os.clock()
		if clock < tickAt then
			return
		end
		tickAt = clock + TICK
		local camera = Workspace.CurrentCamera
		gui.Enabled = label.Text ~= ""
			and RoundState.isFight(round:GetAttribute("State"))
			and not player:GetAttribute("InPanel")
			and not player:GetAttribute("InScene")
			and camera ~= nil
			and (camera.CFrame.Position * Vector3.new(1, 0, 1)).Magnitude < BASE
	end)
end

return SystemEffects
