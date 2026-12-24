--!strict
-- The pictures of the days that are seen outside or at the garage door: the five
-- sunrises, the empty road, the roof, and the door that is loaded through or
-- boarded up. Storyboards: docs/CUTSCENES.md, "The days". How they are put
-- together: Days.luau.

local Workspace = game:GetService("Workspace")

local Cinema = require(script.Parent.Parent.Cinema)
local Build = require(script.Parent.Build)
local DayKit = require(script.Parent.DayKit)
local Figures = require(script.Parent.Figures)
local Sets = require(script.Parent.Sets)
local Types = require(script.Parent.Types)

type Stage = Types.Stage
type Kit = DayKit.Kit

local ramp, part, spot, glow = Build.ramp, Build.part, Build.spot, Build.glow
local look = CFrame.lookAt

local WARM = Color3.fromRGB(255, 206, 134)
local WORK = Color3.fromRGB(255, 232, 200)
local EMBER = Color3.fromRGB(255, 128, 66)
local RED = Color3.fromRGB(255, 50, 34)
local TRACK = Color3.fromRGB(66, 64, 64)
local STEEL = Color3.fromRGB(108, 113, 108)
local RIB = Color3.fromRGB(76, 80, 78)
local PLANK = Color3.fromRGB(126, 92, 56)
local GRAY = Color3.fromRGB(168, 176, 184)
local CRATE = Color3.fromRGB(88, 96, 66)

local ROOF = 27 -- its floor
local DOOR_Z = 33.4
local BACK = CFrame.Angles(0, math.pi, 0)

local Out: { [string]: DayKit.Builder } = {}

-- Two lines of tires along these points, a little above the road, with no corner
-- in them: each stretch is four pieces of a curve through its neighbours.
local function tracks(set: Stage, points: { Vector3 })
	local PIECES = 4
	local last: Vector3? = nil
	for index = 1, #points - 1 do
		local a, b = points[index], points[index + 1]
		local before, after = points[index - 1] or a, points[index + 2] or b
		for piece = 0, PIECES do
			local t = piece / PIECES
			local at = 0.5 * (2 * a + (b - before) * t + (2 * before - 5 * a + 4 * b - after) * t ^ 2 + (3 * a - before - 3 * b + after) * t ^ 3)
			if last and piece > 0 then
				local middle = look((last + at) / 2, at)
				for side = -1, 1, 2 do
					part(set, "Track", Vector3.new(0.75, 0.06, (at - last).Magnitude + 0.3), middle * CFrame.new(side * 2.9, 0, 0), TRACK)
				end
			end
			last = at
		end
	end
end
local ON_ROAD = -0.05

-- What somebody left standing in the yard, seen from out here. Only what shows.
local SHOWS = { Body = true, Glass = true, Interior = true, Trim = true, LightsFront = true, LightsRear = true }
local function silverCar(set: Stage, at: CFrame)
	local source = Workspace:FindFirstChild("Car")
	local root = if source and source:IsA("Model") then source.PrimaryPart else nil
	assert(source and root, "there is no car")
	for _, item in source:GetChildren() do
		if not item:IsA("BasePart") or item.Transparency >= 1 or not (SHOWS[item.Name] or string.match(item.Name, "^Wheel%u%u$")) then
			continue
		end
		local copy = item:Clone()
		for _, child in copy:GetChildren() do
			if not child:IsA("SurfaceAppearance") then
				child:Destroy()
			end
		end
		copy.Anchored = true
		copy.CanCollide, copy.CanQuery, copy.CanTouch = false, false, false
		copy.CFrame = at * root.CFrame:ToObjectSpace(item.CFrame)
		copy.Parent = set.folder
	end
end

-- THE SUNRISES -----------------------------------------------------------------------

Out.Dawn2 = function(kit)
	return {
		camera = {
			from = look(Vector3.new(-176, 27, 112), Vector3.new(6, 16, 6)),
			to = look(Vector3.new(-160, 24, 104), Vector3.new(6, 15, 6)),
			view = 42,
		},
		start = function()
			kit.sky.set("Pale")
			return nil
		end,
	}
end

Out.Dawn3 = function(kit, set)
	-- Off the road at the gate, along the fence, and away.
	tracks(set, {
		Vector3.new(196, ON_ROAD, 76),
		Vector3.new(168, ON_ROAD, 75.5),
		Vector3.new(150, ON_ROAD, 74),
		Vector3.new(138, ON_ROAD, 71),
		Vector3.new(127, ON_ROAD, 68.5),
		Vector3.new(114, ON_ROAD, 68),
		Vector3.new(96, ON_ROAD, 69),
		Vector3.new(72, ON_ROAD, 71),
		Vector3.new(40, ON_ROAD, 72),
	})
	return {
		camera = {
			from = look(Vector3.new(137, 3.2, 79), Vector3.new(66, 7.5, 54)),
			to = look(Vector3.new(131, 2.8, 78), Vector3.new(64, 7.9, 53)),
			view = 50,
		},
		start = function()
			kit.sky.set("Dust")
			return nil
		end,
	}
end

Out.Dawn4 = function(kit, set)
	-- Two rows across the road to the plant, noses to the base.
	for row = 0, 1 do
		for index = 0, 4 do
			local at = CFrame.new(136 + row * 21, 1.5, 53 + index * 10 + row * 2)
			silverCar(set, at * CFrame.Angles(0, math.pi / 2, 0))
		end
	end
	return {
		camera = {
			from = look(Vector3.new(190, 17, 98), Vector3.new(104, 5, 62)),
			to = look(Vector3.new(182, 14, 94), Vector3.new(100, 6, 62)),
			view = 50,
		},
		start = function()
			kit.sky.set("White")
			return nil
		end,
	}
end

-- A column of smoke that leans with the wind, as six clouds of particles on top of
-- each other, wider and thinner the higher they are. It has been burning for
-- hours, so all of it is there from the first frame. Gives back what starts it.
local PUFF = "rbxasset://textures/particles/smoke_main.dds"
local function smoke(set: Stage, foot: Vector3, tall: number, seed: number): (boolean) -> ()
	local BANDS = 6
	local clouds: { ParticleEmitter } = {}
	for index = 1, BANDS do
		local up = (index - 0.5) / BANDS
		local wide = 8 + 26 * up ^ 1.2
		local box = part(set, "SmokeSource", Vector3.new(wide, tall / BANDS * 1.25, wide), CFrame.new(foot + Vector3.new(34 * up ^ 1.7 + 2 * math.sin(index * 1.9 + seed), tall * up, 0)), TRACK)
		box.Transparency = 1
		local e = Instance.new("ParticleEmitter")
		e.Enabled = false
		e.Texture = PUFF
		e.Shape = Enum.ParticleEmitterShape.Box
		e.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
		e.Rate = 5
		-- Longer than the picture is on.
		e.Lifetime = NumberRange.new(6, 9)
		e.Speed = NumberRange.new(2, 4)
		e.SpreadAngle = Vector2.new(8, 8)
		e.Acceleration = Vector3.new(0.8, 0, 0)
		e.Rotation = NumberRange.new(0, 360)
		e.RotSpeed = NumberRange.new(-9, 9)
		-- Over 10 can only be set by a script, not in Studio's own window.
		e.Size = NumberSequence.new(13 + 17 * up, 20 + 26 * up)
		local clear = 0.03 + 0.42 * up ^ 1.6
		e.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, clear),
			NumberSequenceKeypoint.new(0.6, clear + 0.12),
			NumberSequenceKeypoint.new(1, 1),
		})
		e.Color = ColorSequence.new(Color3.fromRGB(20, 13, 14):Lerp(Color3.fromRGB(66, 36, 33), up))
		-- Its own color, so that it is dark on every phone.
		e.LightInfluence = 0
		e.LightEmission = 0
		e.Parent = box
		clouds[index] = e
	end
	return function(isStill: boolean)
		for _, e in clouds do
			if isStill then
				e.TimeScale = 0.03 -- at 0 nothing would come out
			end
			e:Emit(26)
			e.Enabled = not isStill
		end
	end
end

Out.Dawn5 = function(kit, set)
	local columns = {}
	for index, foot in { Vector3.new(300, 4, -78), Vector3.new(350, 4, -28), Vector3.new(330, 4, 46) } do
		columns[index] = smoke(set, foot, 84 + index * 13, index * 2)
		glow(set, foot + Vector3.new(0, 8, 0), 60, EMBER).Brightness = 3
	end
	return {
		camera = {
			from = look(Vector3.new(-98, 15, 112), Vector3.new(66, 26, -8)),
			to = look(Vector3.new(-90, 15, 106), Vector3.new(74, 27, -8)),
			view = 52,
		},
		start = function(stage)
			kit.sky.set("Red")
			for _, light in columns do
				light(stage.isStill)
			end
			return nil
		end,
	}
end

Out.Dawn6 = function(kit, set)
	-- Along the whole ridge, in a line nobody would draw by hand.
	for index = 0, 25 do
		local x = -250 + index * 21
		local p = Build.ball(set, "Ridge", 3.2, Vector3.new(x, 21 + 8 * math.sin(index * 0.55) + 2 * math.sin(index * 2.1), -104 - 6 * math.cos(index)), RED)
		p.Name = "RidgeLight"
	end
	return {
		camera = {
			from = look(Vector3.new(-66, 13, 176), Vector3.new(4, 20, 0)),
			to = look(Vector3.new(-58, 12, 162), Vector3.new(4, 20, 0)),
			view = 50,
		},
		start = function()
			kit.sky.set("Black")
			return nil
		end,
	}
end

-- The road to the plant, with nobody on it.
Out.Calm3 = function(kit, set)
	tracks(set, {
		Vector3.new(100, ON_ROAD, 76),
		Vector3.new(150, ON_ROAD, 76),
		Vector3.new(182, ON_ROAD, 75),
		Vector3.new(206, ON_ROAD, 71),
		Vector3.new(222, ON_ROAD, 62),
	})
	return {
		camera = {
			from = look(Vector3.new(126, 4.4, 71), Vector3.new(222, 7, 73)),
			to = look(Vector3.new(133, 3.8, 71), Vector3.new(222, 7, 73)),
			view = 44,
		},
		start = function()
			kit.sky.set("Pale")
			return nil
		end,
	}
end

-- THE ROOF ---------------------------------------------------------------------------

-- Two of us on a pair of crates by the dish, counting cities.
Out.Held2 = function(kit, set)
	local SEATS = { Vector3.new(-19.6, ROOF, -13.5), Vector3.new(-16.6, ROOF, -14.2) }
	for index, at in SEATS do
		part(set, "RoofCrate", Vector3.new(2.3, 1.75, 1.7), CFrame.new(at + Vector3.new(0, 0.875, 0.15)) * CFrame.Angles(0, 0.12 * (index * 2 - 3), 0), CRATE)
	end
	local lantern = part(set, "Lantern", Vector3.new(0.5, 0.7, 0.5), CFrame.new(-14.4, ROOF + 0.35, -13), WARM, Enum.Material.Neon)
	local warm = glow(set, lantern.Position + Vector3.new(0, 0.8, 0.6), 13, WARM)
	local key = spot(set, Vector3.new(-30, 42, 2), Vector3.new(-17, 30, -14), 60, 44, Color3.fromRGB(170, 194, 240))
	return {
		camera = {
			from = look(Vector3.new(-20.5, 32.4, 6.5), Vector3.new(-15.2, 33.4, -34)),
			to = look(Vector3.new(-19.6, 32, 4.5), Vector3.new(-14.6, 33.8, -34)),
			view = 46,
		},
		start = function(stage)
			kit.sky.set("Stars")
			key.Brightness, warm.Brightness = 1.4, 1.6
			local crew = kit.crew()
			return function(t)
				for index = 1, math.min(#crew, 2) do
					local pose = Figures.sit(0, 0)
					local nod = if stage.isStill then 0 else 0.05 * math.sin(t * 1.1 + index)
					pose.joints.Head = CFrame.Angles(0.14 + nod, if index == 1 then -0.3 else 0.1, 0)
					pose.joints.LeftUpperArm = CFrame.Angles(0.35, 0, -0.1)
					pose.joints.RightUpperArm = CFrame.Angles(0.35, 0, 0.1)
					if index == 1 then
						-- One points at it, and the other looks.
						local up = ramp(t, 1, 1.7) * (1 - ramp(t, 3, 3.7))
						pose.joints.RightUpperArm = CFrame.Angles(0.35 + 1.35 * up, 0, 0.1)
						pose.joints.RightLowerArm = CFrame.Angles(0.75 - 0.65 * up, 0, 0)
					end
					Figures.put(crew[index], CFrame.new(SEATS[index]), pose)
				end
			end
		end,
	}
end

-- THE GARAGE DOOR --------------------------------------------------------------------

-- The shutter, from its foot at `open` studs up to the top of the doorway.
type Shutter = { set: (open: number, push: number) -> () }
local function shutter(set: Stage): Shutter
	local slats: { Part } = {}
	for index = 0, 6 do
		slats[index + 1] = part(set, "Slat", Vector3.new(12.2, 1.42, 0.35), CFrame.new(0, -90, 0), if index % 2 == 0 then STEEL else STEEL:Lerp(RIB, 0.4))
	end
	local foot = part(set, "ShutterFoot", Vector3.new(12.2, 0.4, 0.6), CFrame.new(0, -90, 0), RIB)
	return {
		set = function(open, push)
			for index, slat in slats do
				-- What has gone up is rolled away over the door.
				local y = math.min(open + 0.4 + (index - 0.5) * 1.45, 10.6)
				slat.CFrame = CFrame.new(0, y, DOOR_Z - push * math.sin(math.clamp(y / 10, 0, 1) * math.pi))
			end
			foot.CFrame = CFrame.new(0, open + 0.2, DOOR_Z - push * 0.3)
		end,
	}
end

local function crate(set: Stage): { Part }
	return {
		part(set, "Crate", Vector3.new(2, 1.2, 1.4), CFrame.new(0, -90, 0), CRATE),
		part(set, "CrateBand", Vector3.new(0.2, 1.24, 1.44), CFrame.new(0, -90, 0), RIB),
		part(set, "CrateBand", Vector3.new(0.2, 1.24, 1.44), CFrame.new(0, -90, 0), RIB),
	}
end
local function putCrate(box: { Part }, at: CFrame)
	for index, piece in box do
		piece.CFrame = at * CFrame.new(({ 0, -0.6, 0.6 })[index], 0, 0)
	end
end

local function carry(pose: Figures.Pose): Figures.Pose
	for _, side in { "Left", "Right" } do
		pose.joints[side .. "UpperArm"] = CFrame.Angles(0.55, 0, 0)
		pose.joints[side .. "LowerArm"] = CFrame.Angles(0.95, 0, 0)
	end
	return pose
end

Out.Held3 = function(kit, set)
	-- The army truck, backed up to the door.
	local truck = Workspace:FindFirstChild("Truck")
	local root = if truck and truck:IsA("Model") then truck.PrimaryPart else nil
	local parked = CFrame.new(-0.4, 2.3, 46) * BACK
	if truck and root then
		for _, item in truck:GetDescendants() do
			if item:IsA("BasePart") and item.Transparency < 1 then
				local copy = item:Clone()
				for _, child in copy:GetChildren() do
					if not child:IsA("SurfaceAppearance") then
						child:Destroy()
					end
				end
				copy.Anchored = true
				copy.CanCollide, copy.CanQuery, copy.CanTouch = false, false, false
				copy.CFrame = parked * root.CFrame:ToObjectSpace(item.CFrame)
				copy.Parent = set.folder
			end
		end
	end
	local door = shutter(set)
	local held, waiting = crate(set), crate(set)
	putCrate(crate(set), CFrame.new(8.2, 0.6, 29) * CFrame.Angles(0, 0.3, 0))
	putCrate(waiting, CFrame.new(8, 1.8, 29.2) * CFrame.Angles(0, 0.1, 0))
	local lamp = glow(set, Vector3.new(-5, 9, 26), 34, WARM)
	local bed = glow(set, Vector3.new(0, 5.6, 40), 18, WARM)
	local bulb = part(set, "WorkLamp", Vector3.new(1.8, 0.3, 0.6), CFrame.new(-7.6, 9.2, 32.4), WORK, Enum.Material.Neon)
	bulb.CastShadow = false
	return {
		camera = {
			from = look(Vector3.new(6.4, 4.8, 10), Vector3.new(0.2, 4.7, 34)),
			to = look(Vector3.new(5, 4.5, 12), Vector3.new(0, 4.9, 34)),
			view = 52,
		},
		start = function(stage)
			Sets.dim(stage, stage.room)
			kit.sky.air(Color3.fromRGB(96, 84, 72))
			lamp.Brightness, bed.Brightness = 2.6, 2.8
			local crew = kit.crew()
			local beat = 0.6
			return function(t)
				-- Up to half way, with its motor (0.5 to 3.5 seconds).
				door.set(if stage.isStill then 7 else 3.4 + 3.6 * ramp(t, 0.5, 2.9), 0)
				local one = crew[1]
				if one then
					local pace = Figures.pace(one, beat)
					local gone = if stage.isStill then 1.8 else t
					local at = CFrame.new(1.6, 0, 22.5 + pace * gone * 0.72) * BACK
					Figures.put(one, at, carry(if stage.isStill then Figures.stand(0) else Figures.walk(t, beat, 0)))
					local chest = Figures.spot(one, "UpperTorso")
					putCrate(held, CFrame.new(chest.Position + Vector3.new(0, -0.4, 1.6)))
				end
				for index = 2, math.min(#crew, 3) do
					local spots = { CFrame.new(-5.4, 0, 30.5) * CFrame.Angles(0, -1.9, 0), CFrame.new(6, 0, 31.4) * CFrame.Angles(0, 1.7, 0) }
					local pose = Figures.stand(-0.1)
					pose.joints.Head = CFrame.Angles(-0.1, 0.25 * math.sin(if stage.isStill then 0 else t * 0.8 + index), 0)
					Figures.put(crew[index], spots[index - 1], pose)
				end
			end
		end,
	}
end

-- Planks across it, and somebody still nailing. Something on the other side
-- tries it once (SceneCues: the hit is at 1.8).
local HIT_AT = 1.8
Out.Lost2 = function(kit, set)
	local door = shutter(set)
	local planks: { { part: Part, at: CFrame } } = {}
	for _, info in { { 2.4, -0.06, 0 }, { 4.7, 0.11, -0.25 }, { 7.2, -0.13, 0 } } do
		local at = CFrame.new(info[3], info[1], DOOR_Z - 0.6) * CFrame.Angles(0, 0, info[2])
		table.insert(planks, { part = part(set, "Plank", Vector3.new(14.6, 1.15, 0.35), at, PLANK:Lerp(RIB, 0.07 * info[1] - 0.1), Enum.Material.Wood), at = at })
		for side = -1, 1, 2 do
			for _, up in { -0.25, 0.25 } do
				local nail = at * CFrame.new(side * 6.8, up, -0.2)
				table.insert(planks, { part = part(set, "Nail", Vector3.new(0.14, 0.14, 0.08), nail, GRAY), at = nail })
			end
		end
	end
	local hammer = { part(set, "Hammer", Vector3.new(0.18, 1.5, 0.18), CFrame.new(), PLANK), part(set, "Hammer", Vector3.new(0.4, 0.4, 0.95), CFrame.new(), GRAY) }
	-- What is out there is on fire.
	local leaks = {}
	for index, info in { { 0, 0.12, 11.6, 0.2 }, { -6.1, 5, 0.14, 9.6 }, { 6.1, 5, 0.14, 9.6 } } do
		leaks[index] = part(set, "Leak", Vector3.new(info[3], info[4], 0.1), CFrame.new(info[1], info[2], DOOR_Z + 0.1), EMBER, Enum.Material.Neon)
	end
	local ember = glow(set, Vector3.new(0, 1.5, 31.5), 18, EMBER)
	local key = spot(set, Vector3.new(-9, 9, 14), Vector3.new(0, 4.5, 33), 62, 40, WORK)
	return {
		camera = {
			from = look(Vector3.new(1.8, 5.6, 14.5), Vector3.new(0, 4.7, 34)),
			to = look(Vector3.new(1, 5.4, 16.5), Vector3.new(0, 4.8, 34)),
			view = 50,
		},
		start = function(stage)
			Sets.dim(stage, stage.room)
			kit.sky.air(Color3.fromRGB(70, 66, 70))
			ember.Brightness, key.Brightness = 2, 2.4
			local crew = kit.crew()
			local isHit = false
			return function(t)
				local since = t - HIT_AT
				local push = if since < 0 or stage.isStill then 0 else 0.55 * math.exp(-7 * since)
				if since >= 0 and not isHit then
					isHit = true
					if since < 0.3 then
						Cinema.shake(0.35)
					end
				end
				door.set(0, push)
				for _, item in planks do
					item.part.CFrame = CFrame.new(0, 0, -push * 0.8) * item.at
				end
				for index = 1, math.min(#crew, 2) do
					local one = crew[index]
					local pose = Figures.stand(0.08)
					-- Both of them stop when it is hit.
					local work = if stage.isStill then 0.4 else 0.5 + 0.5 * math.sin(math.min(t, HIT_AT) * 7.4 + index)
					if index == 1 then
						pose.joints.RightUpperArm = CFrame.Angles(1.75 - 0.35 * work, 0, 0.1)
						pose.joints.RightLowerArm = CFrame.Angles(0.35 + 0.75 * work, 0, 0)
						pose.joints.LeftUpperArm = CFrame.Angles(1.35, 0, -0.1)
					else
						pose.joints.LeftUpperArm = CFrame.Angles(1.7, 0, -0.15)
						pose.joints.RightUpperArm = CFrame.Angles(1.7, 0, 0.15)
					end
					local flinch = push * 1.4
					pose.joints.UpperTorso = CFrame.Angles(0.12 * flinch, 0, 0)
					Figures.put(one, CFrame.new(if index == 1 then 5 else -5.4, 0, 30.9 - flinch * 0.5) * BACK, pose)
				end
				if crew[1] then
					local hand = Figures.spot(crew[1], "RightHand")
					hammer[1].CFrame = hand * CFrame.new(0, -0.1, -0.55) * CFrame.Angles(-math.pi / 2, 0, 0)
					hammer[2].CFrame = hand * CFrame.new(0, -0.35, -1.25) * CFrame.Angles(math.pi / 2, 0, 0)
				end
			end
		end,
	}
end

return Out
