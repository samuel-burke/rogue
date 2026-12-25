--!strict
-- The cut-off behind the core, in the server room. Once a day it can be pulled: the whole
-- network goes down, and every alarm that is on goes with it. The lights too, for a while,
-- and EON comes back with more (HuntDay.cut). So it is worth the way there, and worth
-- keeping. Its lamp is green as long as it has not been used.
--
--   CoreLever.build(room)          once
--   CoreLever.arm(may, pull)       a day begins. `may` is whether it would do anything now
--   CoreLever.step()               often
--   CoreLever.rest()               the day is over

local TweenService = game:GetService("TweenService")

local Kit = require(script.Parent.DecorKit)
local Props = require(script.Parent.Props)

local BASE = CFrame.new(81.2, 0, -23.45) * CFrame.Angles(0, math.pi, 0) -- looks into the room, from the corner
local SIZE = 0.7
local HOLD = 1.1
local THROW = TweenInfo.new(0.22, Enum.EasingStyle.Back, Enum.EasingDirection.In)
local GREEN, DEAD = Color3.fromRGB(90, 255, 130), Color3.fromRGB(60, 30, 28)
local STEEL, BLACK = Color3.fromRGB(74, 78, 82), Color3.fromRGB(18, 19, 21)

local CoreLever = {}

local prompt: ProximityPrompt? = nil
local lamp: BasePart? = nil
local glow: PointLight? = nil
local handle: { { part: BasePart, up: CFrame, down: CFrame } } = {}
local mayNow: (() -> boolean)? = nil
local onPull: ((Player) -> boolean)? = nil

local function show(isFresh: boolean)
	local bulb, light = lamp, glow
	if bulb and light then
		bulb.Color = if isFresh then GREEN else DEAD
		light.Enabled = isFresh
	end
end

local function throw(isDown: boolean)
	for _, piece in handle do
		TweenService:Create(piece.part, THROW, { CFrame = if isDown then piece.down else piece.up }):Play()
	end
end

function CoreLever.arm(may: () -> boolean, pull: (Player) -> boolean)
	mayNow, onPull = may, pull
	throw(false)
	show(true)
end

function CoreLever.step()
	local it, may = prompt, mayNow
	local isOn = may ~= nil and may()
	if it and it.Enabled ~= isOn then
		it.Enabled = isOn
	end
end

function CoreLever.rest()
	mayNow, onPull = nil, nil
	if prompt then
		prompt.Enabled = false
	end
	show(false)
end

function CoreLever.build(room: Instance)
	local model = Instance.new("Model")
	model.Name = "CoreLever"
	local case = Kit.solid(Kit.metal(Kit.part(model, "Case", Vector3.new(6.2, 8.6, 1.9), BASE * CFrame.new(0, 4.3, -0.95), STEEL)))
	local prop = Props.place("BreakerUnit", model, BASE)
	if prop then
		case.Transparency = 1
		case.CastShadow = false
	end
	local face = Kit.part(model, "Face", Vector3.new(5, 4.2, 0.3), BASE * CFrame.new(0, 6.5, -2.15), BLACK)
	local gui = Kit.face(face, Enum.NormalId.Front, 30, 0.4)
	Kit.lettering(gui, "CORE", 0.08, 0.4, Color3.fromRGB(255, 170, 60))
	Kit.lettering(gui, "CUT-OFF", 0.52, 0.4, Color3.fromRGB(255, 170, 60))
	local bulb = Kit.neon(Kit.part(model, "Lamp", Vector3.new(0.7, 0.7, 0.4), BASE * CFrame.new(0, 9.2, -1.2), GREEN))
	model.WorldPivot = BASE
	model:ScaleTo(SIZE)
	local light = Instance.new("PointLight")
	light.Color = GREEN
	light.Range = 15
	light.Brightness = 1.6
	light.Shadows = false
	light.Parent = bulb
	lamp, glow = bulb, light

	local pivot = BASE * CFrame.new(0, 2.6 * SIZE, -2.05 * SIZE)
	for _, item in if prop then prop:GetChildren() else {} do
		if item:IsA("BasePart") and (item.Name == "Handle" or item.Name == "HandleMetal") then
			local from = pivot:ToObjectSpace(item.CFrame)
			table.insert(handle, { part = item, up = item.CFrame, down = pivot * CFrame.Angles(math.rad(-70), 0, 0) * from })
		end
	end
	local hub = Kit.part(model, "Hub", Vector3.one * 0.4, pivot * CFrame.new(0, 0.9, -0.6), STEEL)
	hub.Transparency = 1
	local new = Instance.new("ProximityPrompt")
	new.Name = "CutPrompt"
	new.ActionText = "Pull"
	new.ObjectText = "CORE CUT-OFF"
	new.HoldDuration = HOLD
	new.MaxActivationDistance = 9
	new.RequiresLineOfSight = false
	new.Enabled = false
	new.Parent = hub
	new.Triggered:Connect(function(player)
		local may, pull = mayNow, onPull
		if may and pull and may() and pull(player) then
			new.Enabled = false
			throw(true)
			show(false)
		end
	end)
	prompt = new
	show(false)
	model.Parent = room
end

return CoreLever
