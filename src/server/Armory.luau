--!strict
-- The armory, in the corner of the hall by the crew's locker. Samuel, Dec 26: "You only have
-- limited ammo and have to go to the armory in the base to refill. Refill is 1 button for all
-- weapons." One press, and every gun somebody has is full again (server/Sidearm.luau counts).
--
--   Armory.build(room)

local Kit = require(script.Parent.DecorKit)
local Props = require(script.Parent.Props)
local Sidearm = require(script.Parent.Sidearm)

local AT = CFrame.lookAt(Vector3.new(-40.3, 0, 23), Vector3.new(0, 0, 23)) -- its back to the wall, its front to the hall
local AMBER = Color3.fromRGB(255, 186, 96)
local REACH = 9

local Armory = {}
Armory.AT = AT.Position

function Armory.build(room: Instance)
	local model = Instance.new("Model")
	model.Name = "Armory"
	local case = Kit.part(model, "ArmoryCase", Vector3.new(5, 7.4, 2), AT * CFrame.new(0, 3.7, 0), Kit.DARK)
	case.CanCollide = true
	if Props.place("WeaponLocker", model, AT, AMBER) then
		case.Transparency = 1
	end
	Props.place("SupplyCrateLarge", model, AT * CFrame.new(5.2, 0, -0.4) * CFrame.Angles(0, math.rad(4), 0), AMBER)
	Props.place("SupplyCrateSmall", model, AT * CFrame.new(-4.4, 0, -0.5) * CFrame.Angles(0, math.rad(-9), 0), AMBER)
	-- Painted on a plate over it, as the other places in the hall.
	local plate = Kit.part(model, "ArmorySign", Vector3.new(4.6, 0.9, 0.12), AT * CFrame.new(0, 8.3, 0.9), Kit.DARK)
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 60
	gui.LightInfluence = 0.3
	gui.Parent = plate
	local words = Instance.new("TextLabel")
	words.Size = UDim2.fromScale(1, 1)
	words.BackgroundTransparency = 1
	words.FontFace = Font.fromName("RobotoCondensed", Enum.FontWeight.Bold)
	words.TextSize = 44
	words.TextColor3 = AMBER
	words.Text = "ARMORY"
	words.Parent = gui
	-- A lamp on an arm in front of it: the corner is dark, and this has to be found in a hurry.
	local lamp = Kit.part(model, "ArmoryLamp", Vector3.new(3.4, 0.3, 0.6), AT * CFrame.new(0, 9.9, -2.6) * CFrame.Angles(math.rad(-24), 0, 0), Kit.DARK)
	Kit.part(model, "ArmoryLampArm", Vector3.new(0.18, 0.18, 3.4), AT * CFrame.new(0, 9.9, -0.9), Kit.DARK)
	local tube = Kit.part(model, "ArmoryTube", Vector3.new(3, 0.1, 0.3), lamp.CFrame * CFrame.new(0, -0.18, 0), AMBER)
	tube.Material = Enum.Material.Neon
	local light = Instance.new("SpotLight")
	light.Face = Enum.NormalId.Bottom
	light.Angle = 130
	light.Range = 18
	light.Brightness = 2.6
	light.Color = AMBER
	light.Shadows = false
	light.Parent = lamp

	local spot = Instance.new("Attachment")
	spot.Name = "Refill"
	spot.Position = Vector3.new(0, 0, -1.1)
	spot.Parent = case
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "Refill"
	prompt.ActionText = "Refill"
	prompt.ObjectText = "All ammo"
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = REACH
	prompt.RequiresLineOfSight = false
	prompt.Parent = spot
	prompt.Triggered:Connect(function(player: Player)
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if root and root:IsA("BasePart") and humanoid and humanoid.Health > 0 and (root.Position - case.Position).Magnitude < REACH + 5 then
			Sidearm.fill(player)
		end
	end)
	model.Parent = room
end

return Armory
