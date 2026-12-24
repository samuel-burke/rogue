--!strict
-- Markers for the few places a game sends the crew to that are neither an alarm nor
-- trouble nor the strike: the two boxes of the line (server/Line.luau), the rocket
-- while nobody sits in it yet, and the main switch at the very end
-- (server/LastNight.luau).

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Kit = require(script.Parent.ScreenKit)
local Markers = require(script.Parent.Markers)

export type Goal = { at: Vector3, words: string, level: number?, endsAt: number?, color: Color3 }

local WIDE, TALL = 164, 42
local MOST = 2
local HOME = 60 -- studs from the middle of the hall. Further out, somebody is on the way
local UP = Vector3.new(0, 3, 0)

local player = Players.LocalPlayer
local GoalHud = {}

local function decode(value: unknown): any
	if type(value) ~= "string" or value == "" then
		return nil
	end
	local ok, result = pcall(function()
		return HttpService:JSONDecode(value)
	end)
	return if ok and type(result) == "table" then result else nil
end

-- Plain rules (tests_pure/goal_hud.spec.luau). `line` and `night` are the round's
-- LineJob and LastNight, read. `lift` is where the way up to the ship begins.
function GoalHud.goals(line: any, night: any, lift: Vector3?, from: Vector3, aboard: number, isAboard: boolean): { Goal }
	local goals: { Goal } = {}
	if line and type(line.places) == "table" then
		for _, name in { "Roof", "Yard" } do
			local place = line.places[name]
			if place then
				table.insert(goals, {
					at = Vector3.new(place.x, place.y, place.z),
					words = place.words,
					level = if type(line.levels) == "table" then line.levels[name] else 0,
					endsAt = line.endsAt,
					color = Kit.CYAN,
				})
			end
		end
	end
	if night and night.stage == "Count" and lift and not isAboard then
		-- The rest of them have the base to hold.
		local isOnTheWay = (from * Vector3.new(1, 0, 1)).Magnitude > HOME
		if aboard == 0 or isOnTheWay then
			table.insert(goals, { at = lift, words = "THE ROCKET", color = Kit.CYAN })
		end
	elseif night and night.stage == "Switch" and not isAboard then
		table.insert(goals, { at = Config.CorePanelPosition, words = "MAIN SWITCH", color = Kit.RED })
	end
	return goals
end

local function crewAboard(): (number, boolean)
	local count, isMine = 0, false
	for _, other in Players:GetPlayers() do
		local humanoid = other.Character and other.Character:FindFirstChildOfClass("Humanoid")
		local seat = humanoid and humanoid.SeatPart
		if seat and seat.Name == "CrewSeat" then
			count += 1
			isMine = isMine or other == player
		end
	end
	return count, isMine
end

local started = false
function GoalHud.start(round: Instance)
	if started then
		return
	end
	started = true
	local gui = Instance.new("ScreenGui")
	gui.Name = "GoalMarkers"
	gui.ResetOnSpawn = false
	gui.ScreenInsets = Enum.ScreenInsets.None
	gui.DisplayOrder = 4
	gui.Parent = player:WaitForChild("PlayerGui")
	local markers = {}
	for index = 1, MOST do
		local frame = Kit.frame(gui, 0, 0, WIDE, TALL, Kit.INK, 0.2)
		frame.AnchorPoint = Vector2.new(0.5, 0.5)
		frame.Visible = false
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 5)
		corner.Parent = frame
		local scale = Instance.new("UIScale")
		scale.Parent = frame
		markers[index] = {
			frame = frame,
			scale = scale,
			stroke = Kit.stroke(frame, Kit.CYAN, 0.2, 2),
			words = Kit.centered(frame, 4, 3, WIDE - 8, 20, 17, Kit.WHITE),
			note = Kit.centered(frame, 4, 21, WIDE - 8, 16, 14, Kit.CYAN),
			fill = Kit.frame(frame, 0, TALL - 4, 0, 4, Kit.GREEN),
		}
	end

	local goals: { Goal } = {}
	local readAt = 0
	RunService.RenderStepped:Connect(function()
		local camera = Workspace.CurrentCamera
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local isFree = humanoid ~= nil and humanoid.Health > 0 and not player:GetAttribute("InPanel") and not player:GetAttribute("InScene")
		if not camera or not root or not root:IsA("BasePart") or not isFree then
			for _, marker in markers do
				marker.frame.Visible = false
			end
			return
		end
		if os.clock() > readAt then
			readAt = os.clock() + 0.15
			local lift = round:GetAttribute("LiftAt")
			local aboard, isAboard = crewAboard()
			goals = GoalHud.goals(
				decode(round:GetAttribute("LineJob")),
				decode(round:GetAttribute("LastNight")),
				if typeof(lift) == "Vector3" then lift else nil,
				root.Position,
				aboard,
				isAboard
			)
		end
		local view = camera.ViewportSize
		for index, marker in markers do
			local goal = goals[index]
			marker.frame.Visible = goal ~= nil
			if not goal then
				continue
			end
			marker.scale.Scale = if view.Y < 500 then 0.8 else 1
			marker.words.Text = goal.words
			marker.stroke.Color, marker.note.TextColor3 = goal.color, goal.color
			local studs = tostring(math.round((root.Position - goal.at).Magnitude))
			if goal.endsAt then
				local left = math.max(0, math.ceil(goal.endsAt - Workspace:GetServerTimeNow()))
				marker.note.Text = string.format("%s   %d:%02d", studs, left // 60, left % 60)
			else
				marker.note.Text = studs
			end
			marker.fill.Size = UDim2.fromOffset(WIDE * math.clamp(goal.level or 0, 0, 1), 4)
			local seen = camera:WorldToViewportPoint(Markers.toward(root.Position, goal.at) + UP)
			local way = Vector2.new(seen.X, seen.Y) - view / 2
			if seen.Z < 0 then
				way = -way
				way = (if way.Magnitude < 1 then Vector2.yAxis else way.Unit) * view.Magnitude
			end
			local put = Markers.place(way, Vector2.new(WIDE + 4, TALL + 4) * marker.scale.Scale, view)
			marker.frame.Position = UDim2.fromOffset(put.X, put.Y)
		end
	end)
end

return GoalHud
