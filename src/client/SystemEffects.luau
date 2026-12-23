--!strict
-- What FOOD and AVIATION do to the crew, as short notes near the bottom of the
-- screen. The server (server/Crisis.luau) does the real work: these only say
-- what is going on, so nobody wonders why a clock jumped or the next target
-- went blank. Off unless Config.FiveSystems is on.
--
--   Ration     FOOD given up: every mistake in a mini game costs triple
--   Grounded   AVIATION given up: nobody is told where EON goes next
--   Owned      FOOD held: each lost strike hurts the base more.
--              AVIATION held: drones come again and again.
--   Scarred    won back but weak: strikes there have less time

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Kit = require(script.Parent.ScreenKit)

local FOOD = Color3.fromRGB(110, 235, 150)
local AVIATION = Color3.fromRGB(190, 150, 255)
local NOTE_W, NOTE_H = 400, 22
local TICK = 0.2
-- Below this screen height an open mini game panel reaches down to the notes.
local SHORT_SCREEN = 800

type Note = { label: TextLabel, show: (time: number, owned: { [string]: boolean }) -> string? }

local player = Players.LocalPlayer
local SystemEffects = {}
local started = false

function SystemEffects.start(round: Instance)
	if started or not Config.FiveSystems then
		return
	end
	started = true

	local gui = Instance.new("ScreenGui")
	gui.Name = "SystemEffects"
	gui.ResetOnSpawn = false
	gui.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets
	gui.DisplayOrder = 5
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Enabled = false
	gui.Parent = player:WaitForChild("PlayerGui")

	-- Above the hazard hints (HazardHud.luau), growing upwards.
	local holder = Instance.new("Frame")
	holder.BackgroundTransparency = 1
	holder.AnchorPoint = Vector2.new(0.5, 1)
	holder.Position = UDim2.new(0.5, 0, 1, -150)
	holder.Size = UDim2.fromOffset(NOTE_W, NOTE_H * 5 + 16)
	holder.Parent = gui
	local list = Instance.new("UIListLayout")
	list.FillDirection = Enum.FillDirection.Vertical
	list.VerticalAlignment = Enum.VerticalAlignment.Bottom
	list.HorizontalAlignment = Enum.HorizontalAlignment.Center
	list.Padding = UDim.new(0, 4)
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Parent = holder

	local function leftOf(name: string, time: number): number
		return ((round:GetAttribute(name) or 0) :: number) - time
	end

	local notes: { Note } = {}
	local function note(color: Color3, show: (time: number, owned: { [string]: boolean }) -> string?)
		local label = Kit.centered(holder, 0, 0, NOTE_W, NOTE_H, 15, color)
		label.BackgroundColor3 = Kit.INK
		label.BackgroundTransparency = 0.3
		label.LayoutOrder = #notes + 1
		label.Visible = false
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 4)
		corner.Parent = label
		table.insert(notes, { label = label, show = show })
	end
	note(FOOD, function(time)
		local left = leftOf("Ration", time)
		return if left > 0 then `SHORT RATIONS: MISTAKES COST TRIPLE  {math.ceil(left)}` else nil
	end)
	note(AVIATION, function(time)
		local left = leftOf("Grounded", time)
		return if left > 0 then `FLIGHTS GROUNDED: NO NEXT TARGET  {math.ceil(left)}` else nil
	end)
	note(Kit.RED, function(_, owned)
		return if owned.FOOD then "EON HOLDS FOOD: EVERY LOSS HURTS MORE" else nil
	end)
	note(Kit.RED, function(_, owned)
		return if owned.AVIATION then "EON HOLDS AVIATION: MORE DRONES" else nil
	end)

	note(Kit.AMBER, function(time)
		if round:GetAttribute("State") ~= "Assault" then
			return nil
		end
		local ok, scars = pcall(function()
			return HttpService:JSONDecode((round:GetAttribute("Scarred") or "[]") :: string)
		end)
		local weak: { string } = {}
		for name, untilTime in if ok and type(scars) == "table" then scars else {} do
			if type(name) == "string" and type(untilTime) == "number" and untilTime > time then
				table.insert(weak, name)
			end
		end
		table.sort(weak)
		return if #weak > 0 then `STILL WEAK, LESS TIME THERE: {table.concat(weak, ", ")}` else nil
	end)

	local owned: { [string]: boolean } = {}
	local function readOwned()
		table.clear(owned)
		local ok, value = pcall(function()
			return HttpService:JSONDecode((round:GetAttribute("Owned") or "[]") :: string)
		end)
		if ok and type(value) == "table" then
			for _, name in value do
				if type(name) == "string" then
					owned[name] = true
				end
			end
		end
	end
	round:GetAttributeChangedSignal("Owned"):Connect(readOwned)
	readOwned()

	local tickAt = 0
	RunService.Heartbeat:Connect(function()
		local clock = os.clock()
		if clock < tickAt then
			return
		end
		tickAt = clock + TICK
		local camera = Workspace.CurrentCamera
		local isShort = camera ~= nil and camera.ViewportSize.Y < SHORT_SCREEN
		local isHidden = player:GetAttribute("InScene") == true
			or round:GetAttribute("State") == "Result"
			or (isShort and player:GetAttribute("InPanel") == true)
		local time = Workspace:GetServerTimeNow()
		local isAny = false
		for _, each in notes do
			local text = each.show(time, owned)
			each.label.Visible = text ~= nil
			if text then
				each.label.Text = text
				isAny = true
			end
		end
		gui.Enabled = isAny and not isHidden
	end)
end

return SystemEffects
