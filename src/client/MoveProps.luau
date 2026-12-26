--!strict
-- What answers a blow, a cut or a pull (the cues in shared/MoveData.luau):
-- sparks, pieces that fall and fade, cable ends, an arc from a socket, and a
-- small kick of the camera for whoever did it. Also the tool in their hand.
--
-- It is all made here and thrown away here. Levers, doors and wheels that the
-- game itself moves are left to it, and so are the sounds Foley.luau plays by
-- itself for them.

local Debris = game:GetService("Debris")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Cinema = require(script.Parent.Cinema)
local Foley = require(script.Parent.Foley)
local Sounds = require(script.Parent.Sounds)

local FAR = 90 -- studs from the camera
local PLANT = Vector3.new(300, 0, 0)
local BUTTON_REACH = 2

local STEEL = Color3.fromRGB(120, 124, 130)
local DARK = Color3.fromRGB(34, 35, 38)
local HANDLE = Color3.fromRGB(176, 44, 34)
local GLASS = Color3.fromRGB(190, 215, 222)
local SPARK = Color3.fromRGB(255, 208, 130)
local ARC = Color3.fromRGB(150, 205, 255)

local MoveProps = {}
local folder: Folder? = nil

local function world(): Folder
	local made = folder
	if not made or not made.Parent then
		made = Instance.new("Folder")
		made.Name = "MoveProps"
		made.Parent = Workspace
		folder = made
	end
	return made :: Folder
end

local function piece(name: string, size: Vector3, cframe: CFrame, color: Color3, material: Enum.Material): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cframe
	p.Color = color
	p.Material = material
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.CastShadow = false
	return p
end

local function sparks(at: Vector3, color: Color3, count: number)
	local p = piece("Sparks", Vector3.one * 0.1, CFrame.new(at), color, Enum.Material.SmoothPlastic)
	p.Transparency = 1
	p.Anchored = true
	local e = Instance.new("ParticleEmitter")
	e.Rate = 0
	e.Color = ColorSequence.new(color)
	e.LightEmission = 1
	e.Lifetime = NumberRange.new(0.15, 0.5)
	e.Speed = NumberRange.new(5, 16)
	e.SpreadAngle = Vector2.new(180, 180)
	e.Acceleration = Vector3.new(0, -50, 0)
	e.Drag = 2
	e.Size = NumberSequence.new(0.12, 0)
	e.Orientation = Enum.ParticleOrientation.VelocityParallel
	e.Parent = p
	p.Parent = world()
	e:Emit(count)
	Debris:AddItem(p, 0.8)
end

-- A few bits fly off, land, and fade.
local function chips(at: Vector3, toward: Vector3, color: Color3, material: Enum.Material, count: number, wide: number)
	for _ = 1, count do
		local size = Vector3.new(math.random() * wide + 0.08, math.random() * wide + 0.08, 0.06)
		local turn = CFrame.Angles(math.random() * 6, math.random() * 6, math.random() * 6)
		local p = piece("Chip", size, CFrame.new(at) * turn, color, material)
		p.Transparency = if material == Enum.Material.Glass then 0.4 else 0
		p.CanCollide = true
		p.Parent = world()
		p.AssemblyLinearVelocity = toward * (5 + math.random() * 6)
			+ Vector3.new(math.random() * 8 - 4, 5 + math.random() * 6, math.random() * 8 - 4)
		p.AssemblyAngularVelocity = Vector3.new(math.random() * 30 - 15, math.random() * 30 - 15, 0)
		TweenService:Create(p, TweenInfo.new(0.5, Enum.EasingStyle.Linear, Enum.EasingDirection.In, 0, false, 1), { Transparency = 1 }):Play()
		Debris:AddItem(p, 1.6)
	end
end

-- Jagged and blue, for a moment.
local function arc(from: Vector3, to: Vector3)
	local points = { from }
	for index = 1, 3 do
		local jump = Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * 0.6
		points[index + 1] = from:Lerp(to, index / 4) + jump
	end
	points[5] = to
	for index = 1, 4 do
		local a, b = points[index], points[index + 1]
		local long = (b - a).Magnitude
		if long < 0.02 then
			continue
		end
		local p = piece("Arc", Vector3.new(0.05, 0.05, long), CFrame.lookAt((a + b) / 2, b), ARC, Enum.Material.Neon)
		p.Anchored = true
		p.Parent = world()
		TweenService:Create(p, TweenInfo.new(0.16), { Transparency = 1 }):Play()
		Debris:AddItem(p, 0.2)
	end
end

-- The two ends of a cut cable drop away from each other.
local function cableEnds(at: Vector3, across: Vector3)
	for _, side in { -1, 1 } do
		local p = piece("CableEnd", Vector3.new(0.7, 0.13, 0.13), CFrame.new(at + across * side * 0.4), DARK, Enum.Material.SmoothPlastic)
		p.Shape = Enum.PartType.Cylinder
		p.Parent = world()
		p.AssemblyLinearVelocity = across * side * 4 + Vector3.new(0, 3, 0)
		p.AssemblyAngularVelocity = Vector3.new(0, 0, side * -9)
		TweenService:Create(p, TweenInfo.new(0.4, Enum.EasingStyle.Linear, Enum.EasingDirection.In, 0, false, 0.5), { Transparency = 1 }):Play()
		Debris:AddItem(p, 1)
	end
end

-- The lift's own button blinks.
local dipped: { [BasePart]: boolean } = {}
local function pressButton(at: Vector3): boolean
	for _, part in Workspace:GetPartBoundsInRadius(at, BUTTON_REACH) do
		if part.Name == "LiftButton" and part.Anchored and not dipped[part] then
			local rest = part.CFrame
			local color = part.Color
			dipped[part] = true
			part.Color = color:Lerp(Color3.new(1, 1, 1), 0.5)
			task.delay(0.18, function()
				dipped[part] = nil
				-- Not if it has moved on in the meantime.
				if part.Parent and part.CFrame == rest then
					part.Color = color
				end
			end)
			return true
		end
	end
	return false
end

local function kick(isOwn: boolean, amount: number)
	if isOwn and not GuiService.ReducedMotionEnabled then
		Cinema.kick(amount)
	end
end

function MoveProps.cue(name: string, target: Vector3?, character: Model, isOwn: boolean)
	local root = character:FindFirstChild("HumanoidRootPart")
	local camera = Workspace.CurrentCamera
	if not root or not root:IsA("BasePart") or not camera then
		return
	end
	local hand = character:FindFirstChild("RightHand")
	local at = target or (if hand and hand:IsA("BasePart") then hand.Position else root.Position)
	if (at - camera.CFrame.Position).Magnitude > FAR then
		return
	end
	-- What is hit is often the middle of something. Its near side is what shows.
	local back = (root.Position - at) * Vector3.new(1, 0, 1)
	local toward = if back.Magnitude > 0.1 then back.Unit else -root.CFrame.LookVector
	local near = at + toward * math.min(0.4, back.Magnitude)

	if name == "Hit" then
		sparks(near, SPARK, 14)
		chips(near, toward, STEEL, Enum.Material.Metal, 3, 0.16)
		Foley.at("DroneHit", near)
		kick(isOwn, -3)
	elseif name == "Glass" then
		chips(near, toward, GLASS, Enum.Material.Glass, 7, 0.4)
		Foley.at("DroneHit", near)
		kick(isOwn, -3)
	elseif name == "Swat" then
		sparks(near, SPARK, 10)
	elseif name == "Creak" then
		sparks(near, SPARK, 4)
		kick(isOwn, -1)
	elseif name == "Break" then
		sparks(near, SPARK, 22)
		chips(near, toward, STEEL, Enum.Material.Metal, 5, 0.3)
		kick(isOwn, 5)
	elseif name == "Lever" then
		sparks(near, SPARK, 6)
		Foley.at("Lever", at)
		kick(isOwn, -2)
	elseif name == "Throw" then
		sparks(near, SPARK, 8)
		kick(isOwn, -2)
	elseif name == "Snip" then
		sparks(near, ARC, 18)
		cableEnds(near, root.CFrame.RightVector)
		if not isOwn or not Players.LocalPlayer:GetAttribute("InPanel") then
			Foley.at("FusePull", near)
		end
		kick(isOwn, -2)
	elseif name == "Spark" then
		sparks(near, ARC, 3)
	elseif name == "PlugIn" then
		arc(at, near)
		sparks(near, ARC, 12)
		-- The live cable's socket in the hall has its own.
		if at.Y > 25 then
			Foley.at("FusePull", at)
		end
		kick(isOwn, -2)
	elseif name == "PlugOut" then
		arc(at, at + toward * 1.4)
		sparks(near, ARC, 16)
		-- A door's fuse box has its own.
		if (at - PLANT).Magnitude < 70 then
			Foley.at("FusePull", at)
		end
		kick(isOwn, 4)
	elseif name == "Press" then
		if pressButton(at) and isOwn then
			Sounds.play("Tap")
		end
	elseif name == "Buckle" and isOwn then
		Sounds.play("Tap")
	end
end

-- A tool in the right hand, for as long as the move lasts.
function MoveProps.hold(character: Model, tool: string): Instance?
	local hand = character:FindFirstChild("RightHand")
	if (tool ~= "Cutters" and tool ~= "Wrench") or not hand or not hand:IsA("BasePart") then
		return nil
	end
	local model = Instance.new("Model")
	model.Name = tool
	local function add(size: Vector3, offset: CFrame, color: Color3, material: Enum.Material)
		local p = piece("Piece", size, hand.CFrame * offset, color, material)
		p.Massless = true
		local joint = Instance.new("Weld")
		joint.Part0 = hand
		joint.Part1 = p
		joint.C0 = offset
		joint.Parent = p
		p.Parent = model
	end
	if tool == "Wrench" then
		-- A long flat bar in the fist, an open jaw out in front and a ring at the other end.
		local bar = CFrame.new(0, -0.15, -0.35)
		add(Vector3.new(0.09, 0.2, 1.5), bar, STEEL, Enum.Material.Metal)
		add(Vector3.new(0.12, 0.3, 0.7), bar * CFrame.new(0, 0, 0.3), HANDLE, Enum.Material.SmoothPlastic)
		add(Vector3.new(0.13, 0.46, 0.2), bar * CFrame.new(0, 0, -0.8), STEEL, Enum.Material.Metal)
		for _, side in { -1, 1 } do
			add(Vector3.new(0.13, 0.15, 0.36), bar * CFrame.new(0, side * 0.19, -1.02) * CFrame.Angles(math.rad(side * -10), 0, 0), STEEL, Enum.Material.Metal)
			add(Vector3.new(0.13, 0.1, 0.34), bar * CFrame.new(0, side * 0.14, 0.88), STEEL, Enum.Material.Metal)
		end
		add(Vector3.new(0.13, 0.36, 0.1), bar * CFrame.new(0, 0, 1.05), STEEL, Enum.Material.Metal)
		model.Parent = world()
		return model
	end
	-- Two grips in the fist, two short jaws out in front.
	local grip = CFrame.new(0, -0.15, -0.1)
	local shared = ReplicatedStorage:FindFirstChild("HandModels")
	local made = shared and shared:FindFirstChild("CuttersProp")
	if made then
		for _, mesh in made:GetChildren() do
			if mesh:IsA("BasePart") then
				local p = mesh:Clone()
				p.Anchored = false
				p.Massless = true
				p.CFrame = hand.CFrame * grip * mesh.CFrame
				local joint = Instance.new("Weld")
				joint.Part0 = hand
				joint.Part1 = p
				joint.C0 = grip * mesh.CFrame
				joint.Parent = p
				p.Parent = model
			end
		end
		model.Parent = world()
		return model
	end
	for _, side in { -1, 1 } do
		add(Vector3.new(0.1, 0.12, 0.8), grip * CFrame.Angles(0, math.rad(side * 9), 0) * CFrame.new(side * 0.06, 0, 0.1), HANDLE, Enum.Material.SmoothPlastic)
		add(Vector3.new(0.1, 0.1, 0.4), grip * CFrame.Angles(0, math.rad(side * -10), 0) * CFrame.new(side * 0.02, 0, -0.5), STEEL, Enum.Material.Metal)
	end
	model.Parent = world()
	return model
end

return MoveProps
