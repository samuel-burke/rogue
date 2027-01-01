--!strict
-- The building of the garage (shared/GarageRules.luau has where it stands): a steel roof on
-- posts over six bays, open to the road, with a low wall behind. Low, so that the camera
-- behind a long vehicle has somewhere to be (client/CarCamera.luau stops at what is solid).
-- All plain parts, in the colours of the base, until there is a model of it.
--
--   GarageHall.build() -> Hall    once

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local MapPlan = require(ReplicatedStorage.Shared.MapPlan)
local Rules = require(ReplicatedStorage.Shared.GarageRules)
local DecorKit = require(script.Parent.DecorKit)
local Props = require(script.Parent.Props)

local GarageHall = {}

export type Bay = { strip: BasePart, sparks: { ParticleEmitter }, sound: Sound }
export type Hall = { folder: Folder, bays: { Bay }, show: (bay: number, look: string) -> () }

local FLOOR = Color3.fromRGB(104, 106, 104)
local LINE = Color3.fromRGB(196, 190, 170)
local LOOKS: { [string]: Color3 } = {
	Free = Color3.fromRGB(190, 196, 200),
	Taken = Color3.fromRGB(92, 98, 102),
	Mend = Color3.fromRGB(255, 176, 64),
}

local function sign(parent: Instance, at: CFrame)
	local board = DecorKit.part(parent, "GarageSign", Vector3.new(26, 3, 0.4), at, DecorKit.BLACK)
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Back
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 30
	gui.LightInfluence = 0
	gui.Brightness = 1.4
	local word = Instance.new("TextLabel")
	word.Size = UDim2.fromScale(1, 1)
	word.BackgroundTransparency = 1
	word.FontFace = Font.new("rbxasset://fonts/families/RobotoCondensed.json", Enum.FontWeight.Bold)
	word.TextColor3 = Color3.fromRGB(255, 214, 160)
	word.TextSize = 76
	word.Text = "GARAGE"
	word.Parent = gui
	gui.Parent = board
end

-- Sparks off what is being mended. Two of them, at its sides.
local function sparksAt(parent: Instance, at: Vector3): ParticleEmitter
	local holder = DecorKit.part(parent, "GarageSparks", Vector3.new(0.4, 0.4, 0.4), CFrame.new(at), DecorKit.DARK)
	holder.Transparency = 1
	local sparks = Instance.new("ParticleEmitter")
	sparks.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	sparks.Color = ColorSequence.new(Color3.fromRGB(255, 226, 160), Color3.fromRGB(255, 140, 50))
	sparks.LightEmission = 1
	sparks.Size = NumberSequence.new(0.22, 0)
	sparks.Lifetime = NumberRange.new(0.25, 0.6)
	sparks.Speed = NumberRange.new(7, 15)
	sparks.SpreadAngle = Vector2.new(70, 70)
	sparks.Acceleration = Vector3.new(0, -40, 0)
	sparks.Rate = 26
	sparks.Enabled = false
	sparks.Parent = holder
	return sparks
end

function GarageHall.build(): Hall
	local folder = Instance.new("Folder")
	folder.Name = "Garage"
	local top = MapPlan.TOP
	local long, wide = Rules.LONG, Rules.EAST - Rules.WEST
	local midX, midZ = (Rules.EAST + Rules.WEST) / 2, (Rules.NORTH + Rules.SOUTH) / 2
	local box, metal, solid, part = DecorKit.box, DecorKit.metal, DecorKit.solid, DecorKit.part

	-- The ground carries everything. What lies on it is only to be seen.
	box(folder, "GarageFloor", midX, top + 0.01, midZ, wide, 0.1, long, FLOOR).Material = Enum.Material.Concrete
	for line = 0, Rules.BAYS do
		box(folder, "GarageLine", Rules.EAST - line * Rules.WIDE, top + 0.08, midZ, 0.4, 0.04, long - 2, LINE)
	end
	box(folder, "GarageSill", midX, top + 0.08, Rules.SOUTH - 0.6, wide, 0.04, 1, DecorKit.HAZARD)

	-- The roof, its edge over the road, and the walls: two ends and a low one behind.
	local roof = solid(metal(box(folder, "GarageRoof", midX, Rules.TALL + 0.3, midZ, wide + 2, 0.6, long + 2, DecorKit.DARK)))
	roof.CanTouch = false
	for _, z in { Rules.SOUTH + 0.6, Rules.NORTH - 0.6 } do
		metal(box(folder, "GarageHeader", midX, Rules.TALL - 0.5, z, wide + 2, 1.6, 0.8, DecorKit.TRIM))
	end
	for line = 1, Rules.BAYS - 1 do
		metal(box(folder, "GarageBeam", Rules.EAST - line * Rules.WIDE, Rules.TALL - 0.4, midZ, 0.6, 0.9, long, DecorKit.TRIM))
	end
	local back = solid(box(folder, "GarageBack", midX, 1.5, Rules.NORTH - 0.4, wide + 2, 3.2, 0.8, DecorKit.PALE))
	back.Material = Enum.Material.Concrete
	for _, x in { Rules.EAST + 0.5, Rules.WEST - 0.5 } do
		local wall = solid(box(folder, "GarageEnd", x, Rules.TALL / 2, midZ, 1, Rules.TALL, long + 1.6, DecorKit.PALE))
		wall.Material = Enum.Material.Concrete
	end
	-- Posts: behind at every line, in front at every second one, so that there is room to turn in.
	for line = 1, Rules.BAYS - 1 do
		local x = Rules.EAST - line * Rules.WIDE
		solid(metal(box(folder, "GaragePost", x, Rules.TALL / 2, Rules.NORTH + 0.4, 0.8, Rules.TALL, 0.8, DecorKit.TRIM)))
		if line % 2 == 0 then
			solid(metal(box(folder, "GaragePost", x, Rules.TALL / 2, Rules.SOUTH - 0.4, 0.8, Rules.TALL, 0.8, DecorKit.TRIM)))
			box(folder, "GarageStripe", x, 2, Rules.SOUTH - 0.4, 0.9, 4, 0.9, DecorKit.HAZARD)
		end
	end
	sign(folder, CFrame.new(Rules.EAST - 15, Rules.TALL + 1.9, Rules.SOUTH + 0.7))
	-- And on the end that is seen on the way from the gate.
	sign(folder, CFrame.new(Rules.EAST + 1.25, Rules.TALL - 3.4, midZ) * CFrame.Angles(0, math.pi / 2, 0))

	-- Light: one lamp for two bays, and no shadows from it.
	for pair = 1, Rules.BAYS / 2 do
		local x = Rules.EAST - (pair * 2 - 1) * Rules.WIDE
		local lamp = box(folder, "GarageLamp", x, Rules.TALL - 1, midZ, 10, 0.2, 0.8, Color3.fromRGB(214, 220, 224))
		DecorKit.neon(lamp)
		local light = Instance.new("SpotLight")
		light.Face = Enum.NormalId.Bottom
		light.Angle, light.Range, light.Brightness = 130, 34, 2.2
		light.Color = Color3.fromRGB(255, 240, 214)
		light.Shadows = false
		light.Parent = lamp
	end

	local bays: { Bay } = {}
	for bay = 1, Rules.BAYS do
		local x, z = Rules.middle(bay)
		-- Over the way in: white when it is free, amber while it mends.
		local strip = DecorKit.neon(box(folder, "GarageStrip", x, Rules.TALL - 0.6, Rules.SOUTH + 1.05, 8, 0.3, 0.1, LOOKS.Free))
		local sound = Instance.new("Sound")
		sound.Name = "Mend"
		sound.SoundId = "rbxassetid://9118046160" -- Ratchet Wrench Gear Winding 1, as in Foley.luau
		sound.Volume = 0.3
		sound.RollOffMinDistance, sound.RollOffMaxDistance = 12, 90
		sound.Parent = strip
		bays[bay] = { strip = strip, sound = sound, sparks = { sparksAt(folder, Vector3.new(x - 4.6, 2.2, z - 5)), sparksAt(folder, Vector3.new(x + 4.6, 2.2, z + 4)) } }
	end

	-- A desk behind every second line: for whoever closed the list and wants it back.
	for pair = 1, Rules.BAYS / 2 do
		local x = Rules.EAST - (pair * 2 - 1) * Rules.WIDE
		local desk = solid(metal(box(folder, "GarageDesk", x, 1.7, Rules.NORTH + 1.6, 2.2, 3.6, 1.2, DecorKit.DARK)))
		DecorKit.neon(part(folder, "GarageScreen", Vector3.new(1.7, 1, 0.1), CFrame.new(x, 3.2, Rules.NORTH + 2.3) * CFrame.Angles(math.rad(-20), 0, 0), Color3.fromRGB(60, 130, 156)))
		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = "GaragePrompt"
		prompt.ActionText = "Vehicles"
		prompt.ObjectText = "Garage"
		prompt.MaxActivationDistance = 7
		prompt.RequiresLineOfSight = false
		prompt.Parent = desk
		prompt:AddTag("GaragePrompt") -- each client opens its own list (client/Garage.luau)
	end
	for _, info in { { Rules.EAST - 2.6, 90 }, { Rules.WEST + 2.6, 90 } } do
		Props.place("SupplyCrateLarge", folder, CFrame.new(info[1], top, Rules.NORTH + 3.4) * CFrame.Angles(0, math.rad(info[2]), 0))
	end
	folder.Parent = Workspace

	-- A tree that stands there makes room. The woods are planted after this is built.
	task.spawn(function()
		for _ = 1, 40 do
			for _, item in Workspace:GetPartBoundsInBox(CFrame.new(midX, 5, midZ), Vector3.new(wide + 8, 9, long + 10)) do
				local tree = item.Parent
				if tree and tree.Name == "BreakTree" then
					tree:Destroy()
				end
			end
			task.wait(1)
		end
	end)

	local looks: { string } = {}
	return {
		folder = folder,
		bays = bays,
		show = function(bay: number, look: string)
			if look == "Mend" and #Players:GetPlayers() > 0 and not bays[bay].sound.IsPlaying then
				bays[bay].sound:Play()
			end
			if looks[bay] == look then
				return
			end
			looks[bay] = look
			bays[bay].strip.Color = LOOKS[look]
			for _, sparks in bays[bay].sparks do
				sparks.Enabled = look == "Mend"
			end
		end,
	}
end

return GarageHall
