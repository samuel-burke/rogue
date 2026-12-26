--!strict
-- How the player is, in the top right corner, and under it how the thing they sit in is.
-- Samuel, Dec 26: "I also need a players health and car vehicle health bar in the top right
-- of the screen. (Vehicle health only visible while inside the car". The edges of the picture
-- (Hurt.luau) still tell it as well.
--
-- A bar, a word and a number. What was just lost stays pale for a moment. Away in the menu,
-- in scenes, and for whoever is out for the day (Downed.luau has that).

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Kit = require(script.Parent.ScreenKit)

type Bar = { frame: Frame, name: TextLabel, number: TextLabel, fill: Frame, lost: Frame, shown: number, after: number }

local W, H, GAP = 150, 27, 5
local RIGHT, TOP = 10, 8
local BAR_H = 6
local TAGS = { "ThrusterCar", "ArmyTruck", "TownCar" }
local LOW, WORN = 0.25, 0.5

local HealthHud = {}

-- Green-white, amber, red.
function HealthHud.color(share: number): Color3
	return if share <= LOW then Kit.RED elseif share <= WORN then Kit.AMBER else Kit.WHITE
end

-- What somebody in this seat sits in, or nil.
function HealthHud.vehicle(seat: Instance?): Model?
	local at = seat and seat.Parent
	while at and at ~= Workspace do
		for _, tag in TAGS do
			if at:IsA("Model") and at:HasTag(tag) then
				return at
			end
		end
		at = at.Parent
	end
	return nil
end

function HealthHud.title(model: Instance): string
	if model:HasTag("ThrusterCar") then
		return "ROADSTER"
	end
	local kind = model:GetAttribute("Kind")
	return if type(kind) == "string" and kind ~= "Truck" then string.upper(kind) else "TRUCK"
end

local function makeBar(parent: Instance, y: number): Bar
	local frame = Kit.frame(parent, 0, y, W, H, Kit.INK, 0.45)
	local name = Kit.text(frame, 7, 2, 100, 15, 12, Kit.WHITE)
	name.TextTransparency = 0.25
	local number = Kit.text(frame, W - 57, 1, 50, 16, 14, Kit.WHITE)
	number.TextXAlignment = Enum.TextXAlignment.Right
	Kit.frame(frame, 7, H - BAR_H - 4, W - 14, BAR_H, Color3.new(0, 0, 0), 0.4)
	local lost = Kit.frame(frame, 7, H - BAR_H - 4, W - 14, BAR_H, Kit.WHITE, 0.45)
	local fill = Kit.frame(frame, 7, H - BAR_H - 4, W - 14, BAR_H, Kit.WHITE)
	frame.Visible = false
	return { frame = frame, name = name, number = number, fill = fill, lost = lost, shown = -1, after = 1 }
end

local function draw(bar: Bar, title: string, share: number, dt: number)
	share = math.clamp(share, 0, 1)
	bar.after = if bar.after < share then share else math.max(share, bar.after - dt * 0.35)
	bar.lost.Size = UDim2.fromOffset((W - 14) * bar.after, BAR_H)
	-- Never nothing while there is something left.
	local number = math.ceil(share * 100)
	if number ~= bar.shown or bar.name.Text ~= title then
		bar.shown = number
		bar.name.Text = title
		bar.number.Text = tostring(number)
		bar.fill.Size = UDim2.fromOffset((W - 14) * share, BAR_H)
		local color = HealthHud.color(share)
		bar.fill.BackgroundColor3, bar.number.TextColor3 = color, color
	end
	bar.frame.Visible = true
end

local started = false
function HealthHud.start()
	if started then
		return
	end
	started = true
	local player = Players.LocalPlayer
	local gui = Instance.new("ScreenGui")
	gui.Name = "Health"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 3
	gui.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets
	gui.Parent = player:WaitForChild("PlayerGui")
	local box = Kit.frame(gui, 0, 0, W, H * 2 + GAP, Kit.INK, 1)
	box.AnchorPoint = Vector2.new(1, 0)
	box.Position = UDim2.new(1, -RIGHT, 0, TOP)
	local scale = Instance.new("UIScale")
	scale.Parent = box
	local mine, ride = makeBar(box, 0), makeBar(box, H + GAP)

	local riding: Model? = nil
	RunService.RenderStepped:Connect(function(dt: number)
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if not humanoid or humanoid.Health <= 0 or player:GetAttribute("InMenu") or player:GetAttribute("InScene") then
			mine.frame.Visible, ride.frame.Visible = false, false
			return
		end
		local camera = Workspace.CurrentCamera
		if camera then
			scale.Scale = if camera.ViewportSize.Y < 500 then 0.85 else 1.15
		end
		draw(mine, "HEALTH", humanoid.Health / math.max(humanoid.MaxHealth, 1), dt)
		local model = HealthHud.vehicle(humanoid.SeatPart)
		if model then
			local hull = model:GetAttribute("Hull")
			local share = (if type(hull) == "number" then hull else 100) / 100
			if model ~= riding then
				ride.after = share
			end
			draw(ride, HealthHud.title(model), share, dt)
		else
			ride.frame.Visible = false
		end
		riding = model
	end)
end

return HealthHud
