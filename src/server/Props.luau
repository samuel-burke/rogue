--!strict
-- The base's hardware, modelled in Blender (assets/props). Each prop is a few
-- meshes named "<Prop>_<Layer>", kept in Models/Props with their place from the
-- prop's own origin: the floor under its middle, front facing -Z.
--
-- Props.place(name, parent, cframe, glow)   stands one in the world
-- Props.fit(name, target, offset, glow)     welds one to a part that moves
-- Props.wear(name, target, offset, glow)    the same with a joint that holds while the
--                                          part itself is being put in a hand
-- Props.stand(name, parent, cframe, blocks) puts one where plain blocks are
-- Props.swap(name, part)                   a mesh where a part is, with its size and name,
--                                          for what the client moves or stretches
-- Props.run(name, parent, a, b, long, glow) one after another, from there to there
-- All give back the model, or nil if the prop has not been uploaded yet: then the
-- blocks are what you see.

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
	model:SetAttribute("At", at) -- where its origin is, for what is put over it (Fixtures.luau)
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

function Props.wear(name: string, target: BasePart, offset: CFrame, glow: Color3?): Model?
	if not byName[name] then
		return nil
	end
	return copy(name, target, target.CFrame * offset, glow, function(mesh)
		mesh.Anchored = false
		mesh.Massless = true
		local joint = Instance.new("Weld")
		joint.Part0 = target
		joint.Part1 = mesh
		joint.C0 = target.CFrame:ToObjectSpace(mesh.CFrame)
		joint.Parent = mesh
	end)
end

-- Blocks that a model stands in for. What you can bump into stays, unseen, and
-- still stops a shot (`Modelled`). The rest goes.
function Props.hide(blocks: { BasePart })
	for _, p in blocks do
		if p.CanCollide then
			p.Transparency = 1
			p.CastShadow = false
			p:SetAttribute("Modelled", true)
		else
			p:Destroy()
		end
	end
end

function Props.stand(name: string, parent: Instance, at: CFrame, blocks: { BasePart }, glow: Color3?): Model?
	local model = Props.place(name, parent, at, glow)
	if model then
		Props.hide(blocks)
	end
	return model
end

-- Makes a placed one longer, taller or deeper, along its own axes.
function Props.stretch(model: Model?, at: CFrame, by: Vector3)
	if model then
		model:SetAttribute("By", ((model:GetAttribute("By") or Vector3.one) :: Vector3) * by)
	end
	for _, mesh in if model then model:GetChildren() else {} do
		if mesh:IsA("BasePart") then
			local from = at:ToObjectSpace(mesh.CFrame)
			mesh.Size *= by
			mesh.CFrame = at * (from.Rotation + from.Position * by)
		end
	end
end

-- The one mesh of a prop in place of a part. The part itself if there is no such mesh. A
-- mesh without a picture on it takes the part's colour and can be made to glow.
-- (assets/eon: what is made for this is turned round already, so that the CFrame of the
-- part is right for it, now and whenever something else sets it.)
function Props.swap(name: string, p: BasePart): BasePart
	local meshes = byName[name]
	if not meshes then
		return p
	end
	local mesh = meshes[1]:Clone()
	mesh.Name = p.Name
	mesh.Size = p.Size
	mesh.CFrame = p.CFrame
	mesh.Anchored = p.Anchored
	mesh.CanCollide, mesh.CanQuery, mesh.CanTouch = p.CanCollide, p.CanQuery, p.CanTouch
	mesh.CastShadow = p.CastShadow
	mesh.Transparency = p.Transparency
	if not mesh:FindFirstChildOfClass("SurfaceAppearance") then
		mesh.Color, mesh.Material = p.Color, p.Material
	end
	for _, child in p:GetChildren() do
		child.Parent = mesh
	end
	mesh.Parent = p.Parent
	p:Destroy()
	return mesh
end

-- As many of a prop as fit between two points, along its Z. `long` is how long one is. They
-- are pulled a little longer or shorter, so that the last one ends there. Nil if there is
-- no such prop.
function Props.run(name: string, parent: Instance, from: Vector3, to: Vector3, long: number, glow: Color3?): { Model }?
	local way = to - from
	if not byName[name] or way.Magnitude < 0.05 then
		return nil
	end
	local count = math.max(1, math.round(way.Magnitude / long))
	local step = way.Magnitude / count
	local turn = CFrame.lookAt(from, to, if math.abs(way.Unit.Y) > 0.95 then Vector3.xAxis else Vector3.yAxis)
	local list: { Model } = {}
	for index = 1, count do
		local at = turn * CFrame.new(0, 0, (0.5 - index) * step)
		local model = Props.place(name, parent, at, glow) :: Model
		Props.stretch(model, at, Vector3.new(1, 1, step / long))
		table.insert(list, model)
	end
	return list
end

-- One mesh of a prop, by its layer's name.
function Props.layer(model: Model?, name: string): BasePart?
	local mesh = model and model:FindFirstChild(name)
	return if mesh and mesh:IsA("BasePart") then mesh else nil
end

-- Gives a mesh a colour. One with a baked surface takes it over its picture.
function Props.paint(mesh: BasePart, color: Color3)
	local skin = mesh:FindFirstChildOfClass("SurfaceAppearance")
	if skin then
		(skin :: any).Color = color
	else
		mesh.Color = color
	end
end

-- For the client, which cannot see the models: copies in ReplicatedStorage, each
-- mesh in its place from the prop's own origin.
function Props.share(names: { string })
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local folder = Instance.new("Folder")
	folder.Name = "HandModels"
	for _, name in names do
		if byName[name] then
			copy(name, folder, CFrame.identity, nil, function(mesh)
				mesh.Anchored = true
			end)
		end
	end
	folder.Parent = ReplicatedStorage
end

-- The war machines (assets/warmachines), for the same. One whose model is not there yet does
-- not come (War.has).
function Props.shareWar()
	local all = Instance.new("Folder")
	all.Name = "WarModels"
	for _, kind in { "Breacher", "Longshot", "Tracker", "Scorcher", "Volley", "Crusher", "Sapper", "Blackout", "Dropgun", "Overseer", "Rocket", "Mine" } do
		local source = script.Parent.Models:FindFirstChild("War" .. kind)
		if source then
			local copy = source:Clone()
			copy.Name = kind
			copy.Parent = all
		end
	end
	all.Parent = game:GetService("ReplicatedStorage")
end

-- The walking machine, for client/Scenes/Figures.luau.
function Props.shareMachine()
	local source = script.Parent.Models:FindFirstChild("Machine")
	if source then
		local folder = source:Clone()
		folder.Name = "MachineModel"
		-- The gun on its shoulder is one of assets/air, if that is there.
		if byName.AirTurret then
			for _, mesh in folder:GetChildren() do
				if string.sub(mesh.Name, 1, 7) == "Turret_" then
					mesh:Destroy()
				end
			end
			for _, mesh in byName.AirTurret do
				local copy = mesh:Clone()
				copy.Name = "Turret_" .. string.split(mesh.Name, "_")[2]
				copy.Parent = folder
			end
		end
		for _, mesh in folder:GetChildren() do
			if mesh:IsA("BasePart") then
				mesh.Anchored = true
			end
		end
		folder.Parent = game:GetService("ReplicatedStorage")
	end
end

return Props
