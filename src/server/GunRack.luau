--!strict
-- The rack on the front wall, left of the garage as you go out, with two shotguns
-- in it. They are things like any other (Items.luau): one that is left lying far
-- from the base comes back here by itself.
--
-- GunRack.build(room)    once
-- GunRack.stock()        after Items.reset

local Items = require(script.Parent.Items)
local ItemKinds = require(game:GetService("ReplicatedStorage").Shared.ItemKinds)

local AT = CFrame.new(13.9, 0, 33.2) -- on the wall, its front to the hall (-Z)
local GRIP_HIGH = 2.4
local SPREAD = 1.15
local FAR_OFF, LOOK_EVERY = 130, 5
local BACK = Color3.fromRGB(46, 50, 54)
local STEEL = Color3.fromRGB(92, 97, 104)
local RUBBER = Color3.fromRGB(22, 24, 26)
local AMBER = Color3.fromRGB(255, 186, 96)

local GunRack = {}

local function part(parent: Instance, name: string, size: Vector3, at: Vector3, color: Color3, material: Enum.Material): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = AT * CFrame.new(at)
	p.Color = color
	p.Material = material
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

function GunRack.build(room: Instance)
	local model = Instance.new("Model")
	model.Name = "GunRack"
	part(model, "Board", Vector3.new(3, 4, 0.14), Vector3.new(0, 3.2, -0.07), BACK, Enum.Material.Metal)
	for _, y in { 1.2, 5.2 } do
		part(model, "Rim", Vector3.new(3.12, 0.12, 0.24), Vector3.new(0, y, -0.12), STEEL, Enum.Material.Metal)
	end
	for _, x in { -1.5, 1.5 } do
		part(model, "Rim", Vector3.new(0.12, 4, 0.24), Vector3.new(x, 3.2, -0.12), STEEL, Enum.Material.Metal)
	end
	part(model, "Shelf", Vector3.new(2.7, 0.14, 0.6), Vector3.new(0, 1.65, -0.42), STEEL, Enum.Material.DiamondPlate)
	for _, x in { -SPREAD / 2, SPREAD / 2 } do
		-- A fork round the barrel, lined with rubber.
		for _, side in { -0.2, 0.2 } do
			part(model, "Fork", Vector3.new(0.08, 0.12, 0.46), Vector3.new(x + 0.36 + side, 3.9, -0.36), RUBBER, Enum.Material.SmoothPlastic)
		end
	end
	local lamp = part(model, "Lamp", Vector3.new(1.5, 0.08, 0.16), Vector3.new(0, 5.02, -0.3), AMBER, Enum.Material.Neon)
	local light = Instance.new("SpotLight")
	light.Face = Enum.NormalId.Bottom
	light.Angle = 110
	light.Range = 9
	light.Brightness = 1.6
	light.Color = AMBER
	light.Shadows = false
	light.Parent = lamp
	model.Parent = room

	task.spawn(function()
		while true do
			task.wait(LOOK_EVERY)
			Items.bringBack("Shotgun", AT.Position, FAR_OFF)
		end
	end)
end

-- Upright, the barrel up and the side with the port to the hall.
function GunRack.places(): { CFrame }
	local gun = ItemKinds.Kinds.Shotgun.gun
	local list = {}
	for _, x in { -SPREAD / 2, SPREAD / 2 } do
		local at = AT * CFrame.fromMatrix(Vector3.new(x - 0.2, GRIP_HIGH, -0.42), -Vector3.zAxis, Vector3.xAxis, -Vector3.yAxis)
		table.insert(list, at * (if gun then gun.rest:Inverse() else CFrame.identity))
	end
	return list
end

function GunRack.stock()
	for _, at in GunRack.places() do
		Items.spawn("Shotgun", at)
	end
end

return GunRack
