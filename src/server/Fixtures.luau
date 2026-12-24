--!strict
-- Switches, breakers, drawers, telephones and doors that work and have no use. Samuel,
-- Dec 24: "even if they don't always do something", "just a click + sound and animation.
-- No ui needed." So: no prompt, no marker, no word on the screen.
--
--   Fixtures.build()    once, after everything that stands there is built and before
--                       Breakables.build (a lamp post falls over with its switch box)
--
-- What the map already shows is made to move. Then the walls get switches with a lamp
-- over them and boxes with breakers, wherever there is room for one.
--
-- A fixture is a Model tagged "Fixture" with these attributes. client/Fixtures.luau sees
-- what was clicked on and says so ("Fixture"):
--   On                 which way it is. Only the server sets it
--   Hinge, Turn, Slide how its parts go: about Hinge, by Turn (radians), along Slide
--   Seconds, OnSound, OffSound (Foley.luau)
-- client/Fixtures.luau moves the parts. Nothing here touches the round.

local CollectionService = game:GetService("CollectionService")
local Workspace = game:GetService("Workspace")

local HidePlaces = require(game:GetService("ReplicatedStorage").Shared.HidePlaces)
local Kit = require(script.Parent.DecorKit)

local REACH = 18 -- the client asks for less (client/Fixtures.luau); a wagon door is long
local REST = 0.25 -- between two clicks on the same thing
local APART = 13 -- studs between two things put on a wall
local HALL = Color3.fromRGB(9, 10, 12) -- what is behind an open door
local PAINT = Color3.fromRGB(112, 118, 114)
local LIT, UNLIT = Color3.fromRGB(255, 214, 150), Color3.fromRGB(86, 82, 72)
local GREEN, RED = Color3.fromRGB(96, 190, 110), Color3.fromRGB(110, 34, 28)

local Fixtures = {}

type How = {
	turn: Vector3?,
	slide: Vector3?,
	seconds: number?,
	on: string,
	off: string?,
	isOn: boolean?,
	pad: Vector3?, -- something bigger to click on, for small things
	act: ((boolean) -> ())?,
}

local flips: { [Model]: { act: ((boolean) -> ())?, last: number } } = {}

local function flip(player: Player, item: unknown)
	local model = if typeof(item) == "Instance" and item:IsA("Model") then item else nil
	local it = if model then flips[model] else nil
	local root = player.Character and player.Character.PrimaryPart
	if not model or not it or not root or not model.Parent then
		return
	end
	local clock = os.clock()
	local hinge = model:GetAttribute("Hinge") :: CFrame
	if clock - it.last < REST or (root.Position - hinge.Position).Magnitude > REACH then
		return
	end
	it.last = clock
	local isOn = not model:GetAttribute("On")
	model:SetAttribute("On", isOn)
	if it.act then
		it.act(isOn)
	end
end

local function add(parent: Instance, hinge: CFrame, parts: { BasePart }, how: How): Model
	local model = Instance.new("Model")
	model.Name = "SwitchProp"
	model:SetAttribute("Hinge", hinge)
	model:SetAttribute("Turn", how.turn or Vector3.zero)
	model:SetAttribute("Slide", how.slide or Vector3.zero)
	model:SetAttribute("Seconds", how.seconds or 0.12)
	model:SetAttribute("OnSound", how.on)
	model:SetAttribute("OffSound", how.off or how.on)
	model:SetAttribute("On", how.isOn == true)
	model:SetAttribute("Was", how.isOn == true) -- the way its parts were built
	for _, p in parts do
		p.CanQuery = true -- or the mouse goes through it
		p.Parent = model
	end
	if how.pad then
		local pad = Kit.part(model, "Pad", how.pad, hinge, PAINT)
		pad.Transparency = 1
		pad.CanQuery = true
		pad:SetAttribute("Stays", true)
	end
	flips[model] = { act = how.act, last = 0 }
	model.Parent = parent
	CollectionService:AddTag(model, "Fixture")
	return model
end

-- WHAT IS THERE ALREADY -------------------------------------------------------------

-- `front` is the way out: -Z of the leaf.
local function swingDoor(leaf: BasePart)
	local parent = leaf.Parent :: Instance
	local size = leaf.Size
	local parts: { BasePart } = { leaf }
	for _, other in parent:GetChildren() do
		if other.Name == "DoorGlass" and other:IsA("BasePart") and (other.Position - leaf.Position).Magnitude < 3 then
			table.insert(parts, other) -- but not the light over it
		end
	end
	local hall = Kit.part(parent, "Hall", Vector3.new(size.X - 0.06, size.Y - 0.04, 0.05), leaf.CFrame * CFrame.new(0, 0, -size.Z / 2 + 0.055), HALL)
	hall.CanQuery = true
	local knob = Kit.metal(Kit.part(parent, "Knob", Vector3.new(0.16, 0.36, 0.2), leaf.CFrame * CFrame.new(-size.X / 2 + 0.35, -0.2, -size.Z / 2 - 0.08), Kit.METAL))
	table.insert(parts, knob)
	leaf.CanCollide = false -- the wall behind it is what stops anybody
	add(parent, leaf.CFrame * CFrame.new(size.X / 2, 0, -size.Z / 2), parts, {
		turn = Vector3.new(0, math.rad(-104), 0),
		seconds = 0.7,
		on = "DoorOpen",
		off = "DoorShut",
	})
end

local function wagonDoor(leaf: BasePart)
	local parent = leaf.Parent :: Instance
	local dark = Kit.part(parent, "Hall", leaf.Size - Vector3.new(0.08, 0.1, 0.1), leaf.CFrame, HALL)
	dark.CanQuery = true
	add(parent, leaf.CFrame, { leaf }, {
		slide = Vector3.new(0, 0, leaf.Size.Z * 0.92),
		seconds = 1.3,
		on = "DoorOpen",
		off = "DoorShut",
	})
end

local function near(parent: Instance, name: string, at: Vector3, reach: number): { BasePart }
	local list: { BasePart } = {}
	for _, other in parent:GetChildren() do
		if other.Name == name and other:IsA("BasePart") and (other.Position - at).Magnitude < reach then
			table.insert(list, other)
		end
	end
	return list
end

local function drawer(plate: BasePart)
	local parent = plate.Parent :: Instance
	local size = plate.Size
	local parts = near(parent, "DecorDrawerGrip", plate.Position, size.X / 2 + 0.2)
	table.insert(parts, plate)
	table.insert(parts, Kit.metal(Kit.part(parent, "DrawerBox", Vector3.new(size.X - 0.2, size.Y - 0.14, 0.9), plate.CFrame * CFrame.new(0, 0, -0.5), Kit.DARK)))
	for _, gui in near(parent, "DecorDrawerSlot", plate.Position, 0.6) do
		table.insert(parts, gui)
	end
	add(parent, plate.CFrame, parts, { slide = Vector3.new(0, 0, 0.8), seconds = 0.3, on = "LockerOpen" })
end

local function phone(body: BasePart)
	local parent = body.Parent :: Instance
	local parts = near(parent, "DecorPhoneGrip", body.Position, 0.9)
	for _, ear in near(parent, "DecorPhoneEar", body.Position, 0.9) do
		table.insert(parts, ear)
	end
	if #parts == 0 then
		return
	end
	add(parent, body.CFrame * CFrame.new(-0.19, -0.3, 0.3), parts, {
		turn = Vector3.new(math.rad(16), 0, math.rad(58)),
		slide = Vector3.new(-0.1, 0.1, 0.32),
		seconds = 0.22,
		on = "Denied", -- a receiver off its hook, and on again
		pad = Vector3.new(0.9, 1, 0.5),
	})
end

local function lever(p: BasePart)
	-- They are built tipped to one side or the other: 28 degrees, and 56 to the other.
	local isUp = p.CFrame.LookVector.Y > 0
	add(p.Parent :: Instance, p.CFrame, { p }, {
		turn = Vector3.new(math.rad(if isUp then -56 else 56), 0, 0),
		on = "LightSwitch",
		pad = Vector3.new(0.4, 0.62, 0.3),
	})
end

-- Every lamp post has its box, and the box puts its lamp out.
local function lampBox(post: BasePart)
	local parent = post.Parent :: Instance
	local foot = post.Position - Vector3.new(0, post.Size.Y / 2, 0)
	local lights: { Light } = {}
	local glass: { BasePart } = {}
	for _, other in parent:GetChildren() do
		if other.Name:find("RoadLamp") then
			local at = if other:IsA("Model") then other:GetPivot().Position elseif other:IsA("BasePart") then other.Position else foot
			if (Vector3.new(at.X, 0, at.Z) - Vector3.new(foot.X, 0, foot.Z)).Magnitude < 3 then
				local items = other:GetDescendants()
				table.insert(items, other)
				for _, item in items do
					if item:IsA("Light") and item.Enabled then
						table.insert(lights, item)
					elseif item:IsA("BasePart") and item.Material == Enum.Material.Neon and item.Transparency ~= 1 then
						table.insert(glass, item)
					end
				end
			end
		end
	end
	if #lights == 0 then
		return -- a dead lamp
	end
	local at = CFrame.new(foot + Vector3.new(0, 4.1, 0)) * post.CFrame.Rotation * CFrame.new(0, 0, 0.42)
	if math.abs(at.UpVector.Y) < 0.9 then
		at = CFrame.new(foot + Vector3.new(0, 4.1, 0.42))
	end
	Kit.metal(Kit.part(parent, "LampBox", Vector3.new(0.7, 1, 0.34), at, PAINT))
	local arm = Kit.metal(Kit.part(parent, "LampLever", Vector3.new(0.14, 0.5, 0.14), at * CFrame.new(0, 0.18, 0.24) * CFrame.Angles(math.rad(24), 0, 0), Kit.DARK))
	local color = if glass[1] then glass[1].Color else LIT
	add(parent, at * CFrame.new(0, 0, 0.2), { arm }, {
		turn = Vector3.new(math.rad(128), 0, 0),
		on = "Lever",
		isOn = true,
		pad = Vector3.new(0.9, 1.3, 0.7),
		act = function(isOn: boolean)
			for _, light in lights do
				light.Enabled = isOn
			end
			for _, p in glass do
				p.Material = if isOn then Enum.Material.Neon else Enum.Material.Glass
				p.Color = if isOn then color else UNLIT
			end
		end,
	})
end

-- ON THE WALLS ----------------------------------------------------------------------

-- A switch, and the bulkhead lamp over it. `at` is on the wall, +Z out of it.
local function wallLamp(parent: Instance, at: CFrame)
	Kit.metal(Kit.part(parent, "SwitchBox", Vector3.new(0.6, 0.9, 0.18), at * CFrame.new(0, 0, 0.09), PAINT))
	Kit.metal(Kit.part(parent, "Conduit", Vector3.new(0.12, 2.6, 0.12), at * CFrame.new(0, 1.75, 0.07), Kit.METAL))
	Kit.metal(Kit.part(parent, "LampCase", Vector3.new(1.2, 0.6, 0.4), at * CFrame.new(0, 3.2, 0.2), Kit.DARK))
	local glass = Kit.part(parent, "LampGlass", Vector3.new(0.96, 0.38, 0.1), at * CFrame.new(0, 3.2, 0.42), LIT)
	glass.Material = Enum.Material.Neon
	local light = Instance.new("PointLight")
	light.Color = LIT
	light.Range = 11
	light.Brightness = 0.7
	light.Shadows = false
	light.Parent = glass
	local arm = Kit.metal(Kit.part(parent, "WallLever", Vector3.new(0.14, 0.34, 0.12), at * CFrame.new(0, 0.05, 0.24) * CFrame.Angles(math.rad(28), 0, 0), Kit.METAL))
	add(parent, arm.CFrame, { arm }, {
		turn = Vector3.new(math.rad(-56), 0, 0),
		on = "LightSwitch",
		isOn = true,
		pad = Vector3.new(0.9, 1.1, 0.5),
		act = function(isOn: boolean)
			light.Enabled = isOn
			glass.Material = if isOn then Enum.Material.Neon else Enum.Material.SmoothPlastic
			glass.Color = if isOn then LIT else UNLIT
		end,
	})
end

-- A box with a door, and four breakers in it.
local function breakerBox(parent: Instance, at: CFrame)
	local steel = function(name: string, size: Vector3, where: CFrame, color: Color3): Part
		local p = Kit.metal(Kit.part(parent, name, size, at * where, color))
		p.CanQuery = true -- nobody reaches a breaker through the side
		return p
	end
	steel("BoxBack", Vector3.new(1.8, 2.4, 0.1), CFrame.new(0, 0, 0.05), Kit.DARK)
	for side = -1, 1, 2 do
		steel("BoxSide", Vector3.new(0.1, 2.4, 0.5), CFrame.new(side * 0.85, 0, 0.25), PAINT)
		steel("BoxSide", Vector3.new(1.8, 0.1, 0.5), CFrame.new(0, side * 1.15, 0.25), PAINT)
	end
	steel("Conduit", Vector3.new(0.2, 1.8, 0.2), CFrame.new(0.5, 2.1, 0.12), Kit.METAL)
	for index = 0, 3 do
		local x, y = (index % 2 - 0.5) * 0.76, 0.42 - index // 2 * 0.95
		local lamp = Kit.part(parent, "BreakerLamp", Vector3.new(0.12, 0.12, 0.04), at * CFrame.new(x, y + 0.42, 0.12), GREEN)
		lamp.Material = Enum.Material.Neon
		steel("BreakerSlot", Vector3.new(0.4, 0.6, 0.08), CFrame.new(x, y, 0.13), Kit.BLACK)
		local arm = steel("BreakerArm", Vector3.new(0.26, 0.2, 0.2), CFrame.new(x, y + 0.14, 0.25), Kit.METAL)
		add(parent, at * CFrame.new(x, y, 0.2), { arm }, {
			slide = Vector3.new(0, -0.28, 0),
			seconds = 0.07,
			on = "Lever",
			isOn = true,
			pad = Vector3.new(0.6, 0.8, 0.3),
			act = function(isOn: boolean)
				lamp.Color = if isOn then GREEN else RED
			end,
		})
	end
	local door = steel("BoxDoor", Vector3.new(1.7, 2.3, 0.08), CFrame.new(0, 0, 0.53), PAINT)
	local grip = steel("BoxGrip", Vector3.new(0.12, 0.4, 0.12), CFrame.new(0.68, 0, 0.62), Kit.DARK)
	add(parent, at * CFrame.new(-0.85, 0, 0.53), { door, grip }, {
		turn = Vector3.new(0, math.rad(-116), 0),
		seconds = 0.45,
		on = "LockerOpen",
	})
end

-- Not on these, whatever their size.
local NOT_ON = { "Glass", "Door", "Window", "Pane", "Screen", "Board", "Cover", "Car", "Truck", "Wagon", "Sign", "Hall", "Trunk", "Panel", "Console" }

local function wallAt(from: Vector3, way: Vector3, reach: number): (CFrame?, BasePart?)
	local params = RaycastParams.new()
	params.RespectCanCollide = true
	local hit = Workspace:Raycast(from, way * reach, params)
	if not hit or not hit.Instance:IsA("BasePart") or hit.Instance:IsA("Terrain") or not hit.Instance.Anchored then
		return nil, nil
	end
	local wall = hit.Instance
	if math.abs(hit.Normal.Y) > 0.02 or wall.Size.Y < 6 or math.max(wall.Size.X, wall.Size.Z) < 6 then
		return nil, nil
	end
	for _, word in NOT_ON do
		if wall.Name:find(word) then
			return nil, nil
		end
	end
	-- At the height of a hand over whatever floor is in front of it.
	local floor = Workspace:Raycast(hit.Position + hit.Normal * 1.5, Vector3.new(0, -14, 0), params)
	if not floor then
		return nil, nil
	end
	local spot = Vector3.new(hit.Position.X, floor.Position.Y + 4.4, hit.Position.Z)
	local at = CFrame.lookAlong(spot, -hit.Normal) -- +Z comes out of the wall
	-- The wall has to go on behind all of it, and nothing may hang or stand there.
	for _, corner in { Vector3.new(-1.2, -1.4, 0.6), Vector3.new(1.2, -1.4, 0.6), Vector3.new(-1.2, 3.7, 0.6), Vector3.new(1.2, 3.7, 0.6) } do
		local back = Workspace:Raycast(at * corner, hit.Normal * -1, params)
		if not back or math.abs(back.Distance - 0.6) > 0.05 then
			return nil, nil
		end
	end
	local look = OverlapParams.new()
	look.MaxParts = 8
	for _, p in Workspace:GetPartBoundsInBox(at * CFrame.new(0, 1.1, 1.6), Vector3.new(2.6, 5, 2.9), look) do
		if p ~= wall then
			return nil, nil
		end
	end
	-- What cannot be bumped into is not found by that: pipes, posters, screens.
	return at, wall
end

local decor: { Vector3 } = {}
local function isBare(at: CFrame): boolean
	local middle = at * Vector3.new(0, 1.1, 0.3)
	for _, spot in decor do
		if (spot - middle).Magnitude < 3 then
			return false
		end
	end
	return true
end

-- Where to look for a wall from: the middle of a room, or beside a building.
local ROOMS = {
	Vector3.new(0, 5, 0), Vector3.new(-26, 5, 22), Vector3.new(24, 5, 22), Vector3.new(26, 5, -22), Vector3.new(-26, 5, -22),
	Vector3.new(0, -15, 0), Vector3.new(-20, -15, -16), Vector3.new(20, -15, 14), Vector3.new(-30, -15, 6), Vector3.new(20, -15, -20),
	Vector3.new(-20, -15, 20), Vector3.new(26, 30, 14), Vector3.new(26, 30, -10), Vector3.new(4, 5, 62), Vector3.new(-60, 5, 0),
	Vector3.new(66, 5, 0), Vector3.new(76, 5, 134), Vector3.new(314, 5, 0), Vector3.new(314, 5, 34), Vector3.new(280, 5, 0),
	Vector3.new(350, 5, -40), Vector3.new(-80, 5, 254),
}

local function hangOnWalls()
	local folder = Instance.new("Folder")
	folder.Name = "WallSwitches"
	folder.Parent = Workspace
	local used: { Vector3 } = {}
	local count = 0
	local function try(from: Vector3, reach: number, most: number)
		local found = 0
		for turn = 0, 15 do
			if found >= most then
				return
			end
			local angle = turn * math.rad(157.5) -- not one after the other round the room
			local at = wallAt(from, Vector3.new(math.cos(angle), 0, math.sin(angle)), reach)
			if at and isBare(at) then
				local isFree = true
				for _, other in used do
					if (other - at.Position).Magnitude < APART then
						isFree = false
						break
					end
				end
				if isFree then
					found += 1
					count += 1
					table.insert(used, at.Position);
					(if count % 2 == 0 then breakerBox else wallLamp)(folder, at)
				end
			end
		end
	end
	for _, from in ROOMS do
		try(from, 34, 3)
	end
	task.wait()
	for _, place in HidePlaces.LIST do
		try(Vector3.new(place.x, 5, place.z), 40, 2)
	end
	for _, house in Workspace:GetDescendants() do
		if house.Name == "House" and house:IsA("Model") then
			local middle, size = house:GetBoundingBox()
			local out = math.max(size.X, size.Z) / 2 + 8
			for side = 0, 3 do
				local angle = side * math.pi / 2 + 0.2
				local way = Vector3.new(math.cos(angle), 0, math.sin(angle))
				local foot = Vector3.new(middle.X, middle.Y - size.Y / 2 + 5, middle.Z)
				local at = wallAt(foot + way * out, -way, out)
				if at and isBare(at) then
					count += 1;
					(if count % 2 == 0 then breakerBox else wallLamp)(folder, at)
					break
				end
			end
		end
	end
end

function Fixtures.build()
	local remote = Instance.new("RemoteEvent")
	remote.Name = "Fixture"
	remote.Parent = game:GetService("ReplicatedStorage")
	remote.OnServerEvent:Connect(flip)
	local found: { [string]: { BasePart } } = {}
	for _, item in Workspace:GetDescendants() do
		if item:IsA("BasePart") then
			local list = found[item.Name]
			if not list then
				list = {}
				found[item.Name] = list
			end
			table.insert(list, item)
			if not item.CanCollide and item.Transparency ~= 1 and math.max(item.Size.X, item.Size.Y, item.Size.Z) < 14 then
				table.insert(decor, item.Position)
			end
		end
	end
	local function each(name: string, make: (BasePart) -> (), under: string?)
		for _, p in found[name] or {} do
			if not under or (p.Parent and p.Parent.Name == under) then
				make(p)
			end
		end
	end
	hangOnWalls()
	each("Door", swingDoor, "House")
	each("HouseDoor", swingDoor, "Station")
	each("WagonDoor", wagonDoor)
	each("DecorDrawer", drawer, "Cabinet")
	each("DecorPhone", phone)
	each("DecorSwitch", lever)
	each("LampPost", lampBox)
	each("DecorLampPost", lampBox)
	table.clear(decor)
end

return Fixtures
