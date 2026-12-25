--!strict
-- What a drone looks like (Hazards.luau makes them all). Its Body, a block that nobody
-- sees, is what flies and what is hit. On it is one of the models of assets/air once
-- they are there, else the older one of its kind, else plain blocks.
--
-- DroneBody.dress(model, body, look)   `look`: see shared/DroneLook.luau. True if it wears
--                                      a model
-- DroneBody.lens(model, color)         the ring round a spy's lens
-- DroneBody.tint(model, color)         all that is lit on it, for the one that carries a plug
-- DroneBody.kill(model)                its lamps go out and its rotors stand still
--
-- On the model: Look, for client/DroneFigure.luau.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DroneLook = require(ReplicatedStorage.Shared.DroneLook)
local Props = require(script.Parent.Props)

local OLD_SEAT = CFrame.new(0, -0.82, 0) -- the older ones stand on their origin
local BLUR = Color3.fromRGB(96, 100, 106)
local BLACK = Color3.fromRGB(30, 31, 34)
local OLIVE = Color3.fromRGB(66, 72, 62)
local STEEL = Color3.fromRGB(104, 108, 112)

local DroneBody = {}

local function part(parent: Instance, name: string, size: Vector3, at: CFrame, color: Color3, material: Enum.Material?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = at
	p.Color = color
	p.Material = material or Enum.Material.Metal
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

-- What a turning rotor leaves in the air. A cylinder stands along its own X.
local function blur(model: Model, body: BasePart, at: Vector3, wide: number)
	local disc = part(model, "Rotor", Vector3.new(0.02, wide, wide), body.CFrame * CFrame.new(at) * CFrame.Angles(0, 0, math.pi / 2), BLUR, Enum.Material.SmoothPlastic)
	disc.Shape = Enum.PartType.Cylinder
	disc.Transparency = 0.82
end

local function wearNew(model: Model, body: BasePart, look: DroneLook.Look): boolean
	if not Props.has(look.prop) or not Props.has("AirRotor") or not Props.has("AirFan") or (look.claws and not Props.has("AirClaw")) then
		return false
	end
	-- A joint that can be turned holds the gun, and one that cannot the rest.
	local main = if look.gun then Props.wear(look.prop, body, CFrame.identity) else Props.fit(look.prop, body, CFrame.identity)
	if not main then
		return false
	end
	for _, rotor in look.rotors do
		local made = Props.wear(rotor.prop, body, CFrame.new(rotor.at)) :: Model
		for _, mesh in made:GetChildren() do
			if mesh:IsA("BasePart") then
				mesh.Name = "Blades"
				mesh.Size *= rotor.large
				mesh.CastShadow = false
				mesh:SetAttribute("Way", rotor.way)
			end
		end
		blur(model, body, rotor.at + Vector3.new(0, 0.02, 0), DroneLook.SPAN[rotor.prop] * rotor.large)
	end
	for index = 1, look.claws or 0 do
		local made = Props.wear("AirClaw", body, DroneLook.claw(index)) :: Model
		for _, mesh in made:GetChildren() do
			mesh.Name = "Claw"
			mesh:SetAttribute("Index", index)
		end
	end
	model:AddTag(DroneLook.TAG)
	return true
end

function DroneBody.dress(model: Model, body: BasePart, look: string?): boolean
	model:SetAttribute("Look", look or "Ram")
	if wearNew(model, body, DroneLook.of(look)) then
		return true
	end
	local older = (look and Props.fit(look, body, OLD_SEAT)) or Props.fit("Drone", body, OLD_SEAT)
	if older then
		local blades = older:FindFirstChild("Blades") :: BasePart
		blades.Transparency = 1
		return true
	end
	-- A low shape with a bent nose, four round motors, and a ball under its chin.
	local at = body.CFrame
	part(model, "Belly", Vector3.new(0.8, 0.4, 0.8), at * CFrame.new(0, -0.4, 0), STEEL).Shape = Enum.PartType.Ball
	part(model, "Belly", Vector3.new(0.8, 0.2, 1.2), at * CFrame.new(0, 0.33, 0.1), OLIVE)
	part(model, "Belly", Vector3.new(1.1, 0.12, 0.6), at * CFrame.new(0, 0.2, -0.72) * CFrame.Angles(math.rad(-24), 0, 0), OLIVE)
	for _, x in { -1, 1 } do
		for _, z in { -1, 1 } do
			part(model, "Arm", Vector3.new(1.5, 0.12, 0.14), at * CFrame.new(x * 0.8, 0.1, z * 0.8) * CFrame.Angles(0, -x * z * math.rad(45), 0), STEEL)
			local motor = part(model, "Arm", Vector3.new(0.26, 0.24, 0.24), at * CFrame.new(x * 1.3, 0.13, z * 1.3) * CFrame.Angles(0, 0, math.pi / 2), BLACK)
			motor.Shape = Enum.PartType.Cylinder
			local blade = part(model, "Rotor", Vector3.new(0.05, 1.5, 1.5), at * CFrame.new(x * 1.3, 0.28, z * 1.3) * CFrame.Angles(0, 0, math.pi / 2), Color3.fromRGB(120, 124, 130), Enum.Material.SmoothPlastic)
			blade.Shape = Enum.PartType.Cylinder
			blade.Transparency = 0.7
		end
	end
	return false
end

function DroneBody.lens(model: Model, color: Color3)
	for _, name in { "AirSpyProp", "SpyDroneProp" } do
		local look = model:FindFirstChild(name, true)
		local lens = look and look:FindFirstChild("Glow")
		if lens and lens:IsA("BasePart") then
			lens.Color = color
		end
	end
end

-- What is lit on it in another colour. False if it has nothing of the kind to show it.
function DroneBody.tint(model: Model, color: Color3): boolean
	if not model:HasTag(DroneLook.TAG) then
		return false
	end
	for _, p in model:GetDescendants() do
		if p:IsA("BasePart") and p.Name == "Glow" then
			p.Color = color
		end
	end
	return true
end

function DroneBody.kill(model: Model)
	for _, p in model:GetDescendants() do
		if not p:IsA("BasePart") then
			continue
		elseif p.Name == "Glow" or p.Name == "Fuse" then
			p.Color = BLACK
			p.Material = Enum.Material.SmoothPlastic
		elseif p.Name == "Rotor" then
			p.Transparency = 1
		elseif p.Name == "Blades" then
			p.Transparency = 0
		end
	end
end

return DroneBody
