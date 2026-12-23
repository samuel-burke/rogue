--!strict
-- The base's hardware, modelled in Blender (assets/props). Each prop is a few
-- meshes named "<Prop>_<Layer>", kept in Models/Props with their place from the
-- prop's own origin: the floor under its middle, front facing -Z.
--
-- Props.place(name, parent, cframe, glow)   stands one in the world
-- Props.fit(name, target, offset, glow)     welds one to a part that moves
-- Both give back the model, or nil if the prop has not been made yet.

local Props = {}

local byName: { [string]: { MeshPart } } = {}
do
	local folder = script.Parent.Models:FindFirstChild("Props")
	for _, mesh in if folder then folder:GetChildren() else {} do
		if mesh:IsA("MeshPart") then
			local name = string.split(mesh.Name, "_")[1]
			byName[name] = byName[name] or {}
			table.insert(byName[name], mesh)
		end
	end
end

function Props.has(name: string): boolean
	return byName[name] ~= nil
end

local function copy(name: string, parent: Instance, at: CFrame, glow: Color3?, each: (MeshPart) -> ()): Model?
	local meshes = byName[name]
	if not meshes then
		return nil
	end
	local model = Instance.new("Model")
	model.Name = name .. "Prop"
	for _, source in meshes do
		local mesh = source:Clone()
		-- "Glow", "Body" and so on, for whoever wants to change one.
		mesh.Name = string.split(source.Name, "_")[2]
		mesh.CFrame = at * source.CFrame
		mesh.CastShadow = mesh.Name == "Body" or mesh.Name == "Dark"
		if mesh.Name == "Body" and mesh.Material == Enum.Material.Metal then
			mesh.MaterialVariant = "ArmorPaint"
		end
		if glow and mesh.Name == "Glow" then
			mesh.Color = glow
		end
		each(mesh)
		mesh.Parent = model
	end
	model.Parent = parent
	return model
end

function Props.place(name: string, parent: Instance, at: CFrame, glow: Color3?): Model?
	return copy(name, parent, at, glow, function(mesh)
		mesh.Anchored = true
	end)
end

-- Ties one placed mesh to a part, so it goes wherever the part goes.
function Props.tie(mesh: BasePart, target: BasePart)
	mesh.Anchored = false
	mesh.Massless = true
	local joint = Instance.new("WeldConstraint")
	joint.Part0 = target
	joint.Part1 = mesh
	joint.Parent = mesh
end

function Props.fit(name: string, target: BasePart, offset: CFrame, glow: Color3?): Model?
	return copy(name, target, target.CFrame * offset, glow, function(mesh)
		Props.tie(mesh, target)
	end)
end

return Props
