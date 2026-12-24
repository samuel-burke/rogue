--!strict
-- The pictures of the days that are seen in the hall, on the big wall, or in a
-- small set over the yard. Storyboards: docs/CUTSCENES.md, "The days". How they
-- are put together: Days.luau.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local SceneCues = require(ReplicatedStorage.Shared.SceneCues)
local Kit = require(script.Parent.Parent.ScreenKit)
local MapWall = require(script.Parent.Parent.MapWall)
local WallScenes = require(script.Parent.Parent.WallScenes)
local Anchor = require(script.Parent.Anchor)
local Build = require(script.Parent.Build)
local City = require(script.Parent.City)
local DayKit = require(script.Parent.DayKit)
local Figures = require(script.Parent.Figures)
local Sets = require(script.Parent.Sets)
local Types = require(script.Parent.Types)

type Stage = Types.Stage

local ramp, part, rod, ball, spot, glow = Build.ramp, Build.part, Build.rod, Build.ball, Build.spot, Build.glow
local look = CFrame.lookAt

local WALL_W, WALL_H = 1680, 480 -- the map wall's canvas
local BLACK = Color3.new()
local RED = Color3.fromRGB(255, 44, 30)
local BLUE = Color3.fromRGB(90, 190, 235)
local WARM = Color3.fromRGB(255, 206, 134)
local AMBER = Color3.fromRGB(255, 181, 71)
local WORK = Color3.fromRGB(255, 232, 200)
local COLD = Color3.fromRGB(176, 204, 240)
local DARK = Color3.fromRGB(44, 47, 50)
local STEEL = Color3.fromRGB(116, 120, 120)
local RUBBER = Color3.fromRGB(26, 27, 29)
local CONCRETE = Color3.fromRGB(84, 87, 90)
local PALE = Color3.fromRGB(206, 214, 220)

-- Over the yard, for what is not in the base. Not further: lights take a second
-- to show when the camera jumps a long way.
local HIGH = CFrame.new(0, 150, 110)
local ACROSS = CFrame.Angles(0, math.pi / 2, 0) -- a cylinder's length along Z
local UPRIGHT = CFrame.Angles(0, 0, math.pi / 2)
local BACK = CFrame.Angles(0, math.pi, 0)

local In: { [string]: DayKit.Builder } = {}

-- When each sound of a picture is heard, so that what is seen is on it.
local function heard(picture: string, sound: string): { number }
	local list = {}
	for _, cue in SceneCues.PICTURES[picture].cues do
		if cue.sound == sound then
			table.insert(list, cue.at)
		end
	end
	return list
end

local function wallOf(set: Stage): BasePart
	local wall = set.room:FindFirstChild("MapWall")
	assert(wall and wall:IsA("BasePart"), "the hall is not there")
	return wall
end

-- A sheet of our own over the whole map wall, for one shot.
local function sheet(stage: Stage, color: Color3): Frame
	local gui = stage.own(Kit.screen(wallOf(stage), 30))
	gui.Name = "SceneSheet"
	gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	gui.CanvasSize = Vector2.new(WALL_W, WALL_H)
	gui.ZOffset = 6
	local back = Kit.frame(gui, 0, 0, WALL_W, WALL_H, color)
	back.ClipsDescendants = true
	return back
end

local function rounded(target: Instance, scale: number)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(scale, 0)
	corner.Parent = target
end

local function disc(parent: Instance, x: number, y: number, radius: number, color: Color3, clear: number?): Frame
	local f = Kit.frame(parent, x - radius, y - radius, radius * 2, radius * 2, color, clear)
	rounded(f, 0.5)
	return f
end

-- Two of us between the wall and the silo desk, or one.
local function watchers(kit: DayKit.Kit, up: number)
	local crew = kit.crew()
	for index = 1, math.min(#crew, 2) do
		Figures.put(crew[index], CFrame.new(-15.4 + (index - 1) * 3, 0, -20.4 + index * 0.6), Figures.stand(up))
	end
end

-- THE WALL ---------------------------------------------------------------------------

-- The five systems, one after another with the switches: lit, amber if it came
-- back weak, dark if it is dead.
In.Wall = function(kit, set)
	local light = Sets.wallLight(set, BLUE)
	local times = heard("Wall", "Switches")
	return {
		camera = {
			from = look(Vector3.new(1.6, 11.4, 4), Vector3.new(0.2, 11.6, -33)),
			to = look(Vector3.new(0.4, 11.6, 1), Vector3.new(0, 11.9, -33)),
			view = 58,
		},
		start = function(stage)
			kit.sky.air(Color3.fromRGB(58, 70, 86))
			watchers(kit, 0.24)
			local back = sheet(stage, Kit.BACK)
			local WIDE, GAP, TOP, TALL = 280, 38, 22, 330
			local left = (WALL_W - 5 * WIDE - 4 * GAP) / 2
			type Panel = { at: number, back: Frame, bar: Frame, halo: Frame, dot: Frame, name: TextLabel, note: TextLabel, cross: { Frame }, color: Color3, state: string }
			local panels: { Panel } = {}
			for index, info in Config.Stations do
				local x = left + (index - 1) * (WIDE + GAP)
				local state = if kit.dead[info.name] then "Dead" elseif kit.weak[info.name] then "Weak" else "Lit"
				local color = if state == "Dead" then Kit.RED elseif state == "Weak" then AMBER else info.color
				local box = Kit.frame(back, x, TOP, WIDE, TALL, Color3.fromRGB(8, 12, 16))
				Kit.stroke(box, color, 0.75, 2)
				local bar = Kit.frame(box, 0, 0, WIDE, 14, color)
				local halo = disc(box, WIDE / 2, 124, 94, color, 1)
				local dot = disc(box, WIDE / 2, 124, 54, DARK)
				local cross = {}
				if state == "Dead" then
					for side = -1, 1, 2 do
						local arm = Kit.frame(box, WIDE / 2, 124, 146, 16, Kit.RED)
						arm.AnchorPoint = Vector2.new(0.5, 0.5)
						arm.Rotation = side * 45
						arm.Visible = false
						table.insert(cross, arm)
					end
				end
				local name = Kit.centered(box, 0, 228, WIDE, 46, 46, Kit.DIM)
				name.Text = info.name
				local note = Kit.centered(box, 0, 276, WIDE, 36, 34, color)
				note.Text = if state == "Dead" then "DEAD" elseif state == "Weak" then "WEAK" else ""
				panels[index] = { at = times[index] or 0.2 + index * 0.3, back = box, bar = bar, halo = halo, dot = dot, name = name, note = note, cross = cross, color = color, state = state }
			end
			return function(t)
				local lit = 0
				for _, panel in panels do
					local isOn = t >= panel.at
					local isDead = panel.state == "Dead"
					local up = ramp(t, panel.at, panel.at + 0.25)
					-- A weak one never settles, slowly enough to be no flicker.
					local power = if isDead then 0 elseif panel.state == "Weak" then up * (if stage.isStill then 0.55 else 0.55 + 0.12 * math.sin(t * 5)) else up
					lit += power
					panel.bar.BackgroundTransparency = if isOn then (if isDead then 0.55 else 0) else 0.9
					panel.halo.BackgroundTransparency = 1 - 0.28 * power
					panel.dot.BackgroundColor3 = if isDead then Color3.fromRGB(40, 12, 10) else DARK:Lerp(panel.color, power)
					panel.back.BackgroundColor3 = Color3.fromRGB(8, 12, 16):Lerp(if isDead then Color3.fromRGB(34, 8, 7) else Color3.fromRGB(16, 28, 38), up)
					panel.name.TextColor3 = Kit.DIM:Lerp(if isDead then Color3.fromRGB(190, 80, 70) else Kit.WHITE, up)
					panel.note.TextTransparency = 1 - up
					for _, arm in panel.cross do
						arm.Visible = isOn
					end
				end
				light.Brightness = 0.8 + 0.6 * lit
			end
		end,
	}
end

-- A MORNING OF NEWS --------------------------------------------------------------------

-- Twelve channels, four at a time, until all of them have the same face. People
-- and graphics before that, so that the same face is what is new.
In.News1 = function(kit, set)
	local light = Sets.wallLight(set, BLUE)
	local times = heard("News1", "Switches")
	return {
		camera = {
			from = look(Vector3.new(-3, 13.4, -6), Vector3.new(-0.6, 13.1, -33)),
			to = look(Vector3.new(0, 14, -11), Vector3.new(0, 13.2, -33)),
			view = 54,
		},
		start = function(stage)
			kit.sky.air(Color3.fromRGB(54, 64, 80))
			local back = sheet(stage, BLACK)
			local COLUMNS, ROWS, GAP = 6, 2, 12
			local wide, tall = (WALL_W - GAP * (COLUMNS + 1)) / COLUMNS, (WALL_H - GAP * (ROWS + 1)) / ROWS
			local TONES = { Color3.fromRGB(30, 74, 60), Color3.fromRGB(88, 66, 36), Color3.fromRGB(66, 48, 84), Color3.fromRGB(36, 62, 96), Color3.fromRGB(92, 52, 48) }
			local channels: { { before: Frame, after: Frame, turn: number } } = {}
			-- What was on, besides people: a chart, the weather and a map.
			local function chart(page: Frame)
				for bar = 0, 6 do
					local high = tall * (0.2 + 0.1 * (bar * 5 % 4))
					Kit.frame(page, 24 + bar * (wide - 48) / 7, tall - 58 - high, (wide - 48) / 7 - 8, high, if bar == 5 then AMBER else PALE, 0.35)
				end
			end
			local function weather(page: Frame)
				for day = 0, 3 do
					local column = Kit.frame(page, 14 + day * (wide - 28) / 4, 24, (wide - 28) / 4 - 8, tall - 86, BLACK, 0.7)
					Kit.frame(column, 10, 14 + day * 37 % 3 * 12, (wide - 28) / 4 - 28, 10, AMBER, 0.2)
					Kit.frame(column, 10, 58 + day * 23 % 4 * 10, (wide - 28) / 4 - 28, 10, BLUE, 0.2)
				end
			end
			local function map(page: Frame)
				for line = 1, 4 do
					Kit.frame(page, 0, line * tall / 5, wide, 2, PALE, 0.8)
					Kit.frame(page, line * wide / 5, 0, 2, tall, PALE, 0.8)
				end
				for mark = 0, 4 do
					Kit.frame(page, wide * (0.14 + mark * 0.17), tall * (0.2 + mark * 7 % 5 * 0.1), 12, 12, if mark == 2 then RED else AMBER, 0.1)
				end
			end
			local OTHER = { chart, weather, map }
			for index = 0, COLUMNS * ROWS - 1 do
				local cell = Kit.frame(back, GAP + index % COLUMNS * (wide + GAP), GAP + index // COLUMNS * (tall + GAP), wide, tall, BLACK)
				cell.ClipsDescendants = true
				local before = Kit.frame(cell, 0, 0, wide, tall, TONES[index % #TONES + 1])
				if index % 3 == 1 then
					local who = index // 3 % #Anchor.PEOPLE + 1
					Anchor.on(before, if who % 2 == 0 then wide * 0.12 else -wide * 0.12, 0, wide, tall, Anchor.PEOPLE[who])
				else
					OTHER[(index // 3 + index) % #OTHER + 1](before)
				end
				Kit.frame(before, 16, tall - 40, wide * 0.6, 14, PALE, 0.35)
				-- And what is on now: one face, looking out of all of them.
				local after = Kit.frame(cell, 0, 0, wide, tall, Color3.fromRGB(16, 26, 38))
				Kit.frame(after, wide * 0.14, 0, wide * 0.72, tall, Color3.fromRGB(40, 60, 82), 0.35)
				Anchor.on(after, 0, 0, wide, tall, Anchor.EON)
				Kit.frame(after, 0, tall - 46, wide, 30, Color3.fromRGB(150, 26, 20))
				Kit.frame(after, 14, tall - 36, wide * 0.55, 10, PALE)
				channels[index + 1] = { before = before, after = after, turn = index * 5 % 3 + 1 }
			end
			return function(t)
				local done = 0
				for _, channel in channels do
					local isTaken = t >= (times[channel.turn] or 0)
					channel.before.Visible, channel.after.Visible = not isTaken, isTaken
					done += if isTaken then 1 / #channels else 0
				end
				light.Brightness = 3
				light.Color = BLUE:Lerp(RED, 0.45 * done)
			end
		end,
	}
end

-- One phone, from the middle of its foot.
type Phone = { handset: { { part: Part, at: CFrame } }, lamp: Part, light: PointLight, at: CFrame }
local function phone(set: Stage, at: CFrame): Phone
	local SHELL = Color3.fromRGB(54, 62, 70)
	part(set, "Phone", Vector3.new(1.5, 0.42, 1.25), at * CFrame.new(0, 0.21, 0), SHELL)
	local face = at * CFrame.new(0, 0.52, 0.05) * CFrame.Angles(0.42, 0, 0)
	part(set, "PhoneFace", Vector3.new(1.3, 0.3, 1), face, SHELL)
	local dial = part(set, "Dial", Vector3.new(0.1, 0.72, 0.72), face * CFrame.new(-0.16, 0.18, 0.08) * UPRIGHT, RUBBER)
	dial.Shape = Enum.PartType.Cylinder
	local lamp = part(set, "PhoneLamp", Vector3.new(0.17, 0.08, 0.17), face * CFrame.new(0.44, 0.18, 0.1), AMBER, Enum.Material.Neon)
	local handset = {}
	for _, info in { { Vector3.new(1.7, 0.2, 0.26), CFrame.new(0, 0.98, -0.4) }, { Vector3.new(0.4, 0.34, 0.42), CFrame.new(-0.72, 0.84, -0.4) }, { Vector3.new(0.4, 0.34, 0.42), CFrame.new(0.72, 0.84, -0.4) } } :: { { any } } do
		table.insert(handset, { part = part(set, "Handset", info[1], at * info[2], RUBBER), at = info[2] })
	end
	return { handset = handset, lamp = lamp, light = glow(set, (at * CFrame.new(0.4, 1.3, 0.7)).Position, 5, AMBER), at = at }
end

In.News2 = function(kit, set)
	part(set, "Bench", Vector3.new(16, 0.3, 3), HIGH * CFrame.new(0, -0.15, 0), Color3.fromRGB(74, 66, 56))
	part(set, "BackWall", Vector3.new(40, 16, 0.5), HIGH * CFrame.new(0, 2, -3.4), CONCRETE)
	part(set, "BenchFront", Vector3.new(16, 5, 0.3), HIGH * CFrame.new(0, -2.8, 1.2), DARK)
	part(set, "Floor", Vector3.new(40, 0.5, 30), HIGH * CFrame.new(0, -5.4, 8), CONCRETE:Lerp(BLACK, 0.5))
	part(set, "Rail", Vector3.new(26, 0.3, 0.2), HIGH * CFrame.new(0, 2.6, -3.1), DARK)
	local phones: { Phone } = {}
	for index = 1, 5 do
		phones[index] = phone(set, HIGH * CFrame.new((index - 3) * 2.5, 0, 0.1 * (index % 2)) * CFrame.Angles(0, 0.12 * (index * 7 % 3 - 1), 0))
	end
	local key = spot(set, (HIGH * CFrame.new(2, 7, 4)).Position, (HIGH * CFrame.new(0, 0, 0)).Position, 80, 18, Color3.fromRGB(255, 198, 130))
	return {
		camera = {
			from = HIGH * look(Vector3.new(-3.6, 2.2, 5), Vector3.new(-1.2, 0.5, 0)),
			to = HIGH * look(Vector3.new(-1.4, 2, 4.6), Vector3.new(0.6, 0.5, 0)),
			view = 50,
		},
		start = function(stage)
			kit.sky.air(Color3.fromRGB(88, 80, 74))
			key.Brightness = 3
			return function(t)
				for index, one in phones do
					-- Two rings a time, all of them slightly out of step.
					local at = (t + index * 0.17) % 1.5
					local isRinging = at < 1
					one.lamp.Color = if isRinging then AMBER else Color3.fromRGB(70, 46, 20)
					one.light.Brightness = if isRinging then 1.4 else 0
					local shake = if isRinging and not stage.isStill then 0.028 * math.sin(t * 60 + index) else 0
					for _, piece in one.handset do
						piece.part.CFrame = one.at * CFrame.new(0, math.abs(shake), 0) * CFrame.Angles(0, 0, shake) * piece.at
					end
				end
			end
		end,
	}
end

-- A corridor, and a lock on every door in it. The far ones go first.
In.News3 = function(kit, set)
	local times = heard("News3", "Bolt")
	local LONG, WIDE, TALL = 46, 9, 9
	part(set, "Floor", Vector3.new(WIDE, 0.4, LONG), HIGH * CFrame.new(0, -0.2, -LONG / 2 + 6), CONCRETE:Lerp(BLACK, 0.35))
	part(set, "Ceiling", Vector3.new(WIDE, 0.4, LONG), HIGH * CFrame.new(0, TALL + 0.2, -LONG / 2 + 6), DARK)
	for side = -1, 1, 2 do
		part(set, "Side", Vector3.new(0.4, TALL, LONG), HIGH * CFrame.new(side * (WIDE / 2 + 0.2), TALL / 2, -LONG / 2 + 6), CONCRETE)
	end
	part(set, "EndWall", Vector3.new(WIDE, TALL, 0.4), HIGH * CFrame.new(0, TALL / 2, 6 - LONG), CONCRETE)
	type Lock = { lamps: { Part }, light: PointLight, at: number }
	local locks: { Lock } = {}
	for index = 1, 4 do
		local z = -36 + (index - 1) * 10
		local lamps = {}
		for side = -1, 1, 2 do
			local face = HIGH * CFrame.new(side * (WIDE / 2 - 0.05), 0, z)
			part(set, "Frame", Vector3.new(0.3, 7.4, 5), face * CFrame.new(0, 3.7, 0), DARK)
			part(set, "Door", Vector3.new(0.4, 6.8, 4.2), face * CFrame.new(-side * 0.02, 3.4, 0), STEEL)
			part(set, "DoorBar", Vector3.new(0.5, 0.4, 3.6), face * CFrame.new(-side * 0.08, 3.3, 0), RUBBER)
			table.insert(lamps, part(set, "Lock", Vector3.new(0.3, 0.55, 0.9), face * CFrame.new(-side * 0.18, 5.2, 3.1), Kit.GREEN, Enum.Material.Neon))
			table.insert(lamps, part(set, "LockStrip", Vector3.new(0.3, 0.14, 4.2), face * CFrame.new(-side * 0.18, 7.05, 0), Kit.GREEN, Enum.Material.Neon))
		end
		locks[index] = { lamps = lamps, light = glow(set, (HIGH * CFrame.new(0, 6, z + 1.5)).Position, 13, Kit.GREEN), at = times[index] or index * 0.7 }
	end
	return {
		camera = {
			from = HIGH * look(Vector3.new(0.9, 4.7, 4.6), Vector3.new(0, 4.4, -20)),
			to = HIGH * look(Vector3.new(0.5, 4.6, 2.6), Vector3.new(0, 4.4, -20)),
			view = 62,
		},
		start = function()
			kit.sky.air(Color3.fromRGB(56, 62, 66))
			return function(t)
				for _, lock in locks do
					local isShut = t >= lock.at
					local color = if isShut then RED else Kit.GREEN
					for _, lamp in lock.lamps do
						lamp.Color = color
					end
					lock.light.Color = color
					lock.light.Brightness = if isShut then 2.6 else 1
				end
			end
		end,
	}
end

-- The city from the opening. What was left of it goes with the power-down, and
-- then it stands there in the moonlight: dark, but every tower can be seen.
In.News4 = function(kit, _set)
	local at = City.get().at
	City.park()
	local off = heard("News4", "PowerDown")[1] or 0.8
	return {
		camera = {
			from = at * look(Vector3.new(20, 62, 92), Vector3.new(4, 36, -170)),
			to = at * look(Vector3.new(-14, 57, 78), Vector3.new(-6, 38, -180)),
			view = 54,
		},
		start = function(stage)
			local city = City.get()
			stage.own(City.park)
			kit.sky.set("Moon")
			return function(t)
				-- Most of it went long ago. The last blocks go one after another.
				city.setOut(0.25 + 0.75 * math.clamp((t - off) / 1.6, 0, 1))
			end
		end,
	}
end

-- They were standing in rows. Now all the heads turn, and they step out.
In.News5 = function(kit, set)
	part(set, "Floor", Vector3.new(80, 0.5, 70), HIGH * CFrame.new(0, -0.25, 0), CONCRETE:Lerp(BLACK, 0.4))
	part(set, "BackWall", Vector3.new(80, 24, 0.5), HIGH * CFrame.new(0, 12, -30), DARK)
	for index = -2, 2 do
		part(set, "Truss", Vector3.new(0.6, 0.6, 44), HIGH * CFrame.new(index * 9, 15, -4), RUBBER)
		part(set, "Tube", Vector3.new(5, 0.2, 0.4), HIGH * CFrame.new(index * 9, 14.4, -14), COLD, Enum.Material.Neon)
	end
	local steps = heard("News5", "Machines")
	local machines = {}
	for index = 1, 7 do
		machines[index] = Figures.machine(set)
	end
	local key = spot(set, (HIGH * CFrame.new(-12, 14, 12)).Position, (HIGH * CFrame.new(0, 3, -4)).Position, 80, 44, COLD)
	local red = glow(set, (HIGH * CFrame.new(0, 5, 4)).Position, 24, RED)
	local BEAT = 0.75
	return {
		camera = {
			from = HIGH * look(Vector3.new(-13, 3.2, 14), Vector3.new(-1, 5.8, -12)),
			to = HIGH * look(Vector3.new(-14, 2.6, 13.4), Vector3.new(-2, 6.4, -4)),
			view = 52,
		},
		start = function(stage)
			kit.sky.air(Color3.fromRGB(104, 112, 128))
			key.Brightness, red.Brightness = 5, 1.4
			local pace = Figures.pace(machines[1], BEAT)
			local first = steps[1] or 0.5
			return function(t)
				-- They look first. By the time they have, they are on their way.
				local turn = ramp(t, first, first + 0.9)
				local walked = if stage.isStill then 0 else math.max(0, t - first)
				for index, one in machines do
					local row = (index - 1) // 4
					local x = if row == 0 then (index - 2.5) * 5 else (index - 6) * 5
					local pose = if walked > 0 then Figures.walk(walked, BEAT, 0.14) else Figures.stand(0)
					pose.joints.Head = CFrame.Angles(0, -0.6 * turn, 0)
					Figures.put(one, HIGH * CFrame.new(x + 1, 0, -11 - row * 7 + pace * walked) * BACK, pose)
				end
			end
		end,
	}
end

-- What a dead system did to the world: its film, on the wall, and we go to it.
for _, info in Config.Stations do
	local name = info.name
	In[`Dead{name}`] = function(kit, set)
		local scene = WallScenes.SCENES[`Fall{name}`]
		local light = Sets.wallLight(set, info.color)
		return {
			camera = {
				from = look(Vector3.new(3.5, 11.4, -3), Vector3.new(0.2, 13, -33)),
				to = look(Vector3.new(0.17, 15, -17.6), Vector3.new(0.17, 13.5, -33)),
				view = 50,
			},
			start = function(stage, seconds)
				kit.sky.air(Color3.fromRGB(48, 54, 64))
				WallScenes.stop()
				local page = MapWall.openFeed()
				assert(page and scene, "there is no wall")
				stage.own(MapWall.closeFeed)
				local draw = WallScenes.dress(page, scene, false, stage.isStill)
				light.Brightness = 2
				if stage.isStill then
					draw(scene.still)
					return nil
				end
				return function(t)
					-- A little slower than on the day, and it never fades out.
					draw(math.min(t * scene.seconds / seconds, scene.seconds - 0.25))
					light.Color = info.color:Lerp(RED, ramp(t, 1.2, 2.2))
				end
			end,
		}
	end
end

-- A MORNING WHEN NOTHING FELL ------------------------------------------------------------

-- One light on the real map that turns red, at this place on its canvas.
local function redDot(stage: Stage, x: number, y: number): (share: number) -> ()
	local gui = stage.own(Kit.screen(wallOf(stage), 30))
	gui.Name = "SceneDot"
	gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	gui.CanvasSize = Vector2.new(WALL_W, WALL_H)
	gui.ZOffset = 3
	local ring, dot = disc(gui, x, y, 9, Kit.RED, 1), disc(gui, x, y, 9, Kit.CYAN)
	ring.AnchorPoint = Vector2.new(0.5, 0.5)
	ring.Position = UDim2.fromOffset(x, y)
	return function(share)
		dot.BackgroundColor3 = Kit.CYAN:Lerp(Kit.RED, math.clamp(share * 6, 0, 1))
		local wide = 18 + 110 * (1 - (1 - share) ^ 3)
		ring.Size = UDim2.fromOffset(wide, wide)
		ring.BackgroundTransparency = if share <= 0 then 1 else 0.45 + 0.55 * share
	end
end

In.Calm1 = function(kit, set)
	local light = Sets.wallLight(set, BLUE)
	return {
		camera = {
			from = look(Vector3.new(3.4, 4.6, -3), Vector3.new(0.4, 11.6, -33)),
			to = look(Vector3.new(2.4, 4.9, -5), Vector3.new(0.2, 11.8, -33)),
			view = 62,
		},
		start = function()
			kit.sky.air(Color3.fromRGB(52, 64, 80))
			light.Brightness = 3
			local one = kit.crew()[1]
			if one then
				Figures.put(one, CFrame.new(-3.6, 0, -14.5), Figures.stand(0.34))
			end
			return nil
		end,
	}
end

-- Six posts on a board, and two lamps that go out.
In.Calm2 = function(kit, set)
	part(set, "BackWall", Vector3.new(24, 14, 0.5), HIGH * CFrame.new(0, 3, -2.4), CONCRETE:Lerp(BLACK, 0.3))
	part(set, "Board", Vector3.new(8.4, 4.6, 0.5), HIGH * CFrame.new(0, 3.2, -1.9), DARK)
	part(set, "Bench", Vector3.new(14, 0.3, 3.2), HIGH * CFrame.new(0, -0.15, -0.4), Color3.fromRGB(70, 64, 56))
	-- A radio, its microphone, and a log nobody has filled in yet.
	part(set, "Radio", Vector3.new(2.6, 1.3, 1.4), HIGH * CFrame.new(-4.6, 0.65, -0.9), Color3.fromRGB(78, 84, 70))
	part(set, "RadioFace", Vector3.new(2.3, 0.45, 0.05), HIGH * CFrame.new(-4.6, 0.9, -0.18), AMBER:Lerp(BLACK, 0.35), Enum.Material.Neon)
	rod(set, "MicStem", 0.06, 1, HIGH * CFrame.new(-2.6, 0.5, 0) * UPRIGHT, RUBBER)
	rod(set, "Mic", 0.2, 0.5, HIGH * CFrame.new(-2.6, 1.1, 0.1) * ACROSS, STEEL)
	part(set, "Log", Vector3.new(1.3, 0.05, 1.6), HIGH * CFrame.new(1.2, 0.03, 0.1) * CFrame.Angles(0, 0.2, 0), PALE)
	local lamps: { { lamp: Part, light: PointLight } } = {}
	for index = 1, 6 do
		local column, row = (index - 1) % 3, (index - 1) // 3
		local x, y = (column - 1) * 2.7, 4.1 - row * 1.9
		part(set, "Slot", Vector3.new(2.3, 1.6, 0.1), HIGH * CFrame.new(x, y, -1.62), RUBBER)
		local lamp = ball(set, "PostLamp", 0.5, (HIGH * CFrame.new(x - 0.7, y, -1.5)).Position, Kit.GREEN)
		lamps[index] = { lamp = lamp, light = glow(set, (HIGH * CFrame.new(x - 0.7, y, -1)).Position, 4, Kit.GREEN) }
		local plate = part(set, "Plate", Vector3.new(1.2, 0.5, 0.06), HIGH * CFrame.new(x + 0.35, y, -1.56), DARK)
		local own = set.own(Kit.screen(plate, 100))
		own.Name = "ScenePlate"
		local label = Kit.centered(own, 0, 0, 120, 50, 30, PALE)
		label.TextWrapped = false
		label.Text = `POST {index}`
	end
	local key = spot(set, (HIGH * CFrame.new(-3, 8, 6)).Position, (HIGH * CFrame.new(0, 2, -1)).Position, 70, 20, WARM)
	local times = heard("Calm2", "Switches")
	local GOES = { [5] = times[1] or 1, [3] = times[2] or 1.9 }
	return {
		camera = {
			from = HIGH * look(Vector3.new(1.6, 3.4, 8.4), Vector3.new(0.2, 2.6, -1.6)),
			to = HIGH * look(Vector3.new(1, 3.3, 7.4), Vector3.new(0.1, 2.7, -1.6)),
			view = 48,
		},
		start = function()
			kit.sky.air(Color3.fromRGB(58, 58, 62))
			key.Brightness = 2.6
			local one = kit.crew()[1]
			if one then
				-- Sitting at it, seen from behind.
				Figures.put(one, HIGH * CFrame.new(3.7, -2.7, 2.7) * CFrame.Angles(0, 0.18, 0), Figures.sit(0, 0.3))
			end
			return function(t)
				for index, post in lamps do
					local off = GOES[index]
					local isOut = off ~= nil and t >= off
					post.lamp.Color = if isOut then Color3.fromRGB(52, 26, 22) else Kit.GREEN
					post.lamp.Material = if isOut then Enum.Material.SmoothPlastic else Enum.Material.Neon
					post.light.Brightness = if isOut then 0 else 1
				end
			end
		end,
	}
end

In.Calm4 = function(kit, set)
	local light = Sets.wallLight(set, BLUE)
	local turns = heard("Calm4", "Switch")[1] or 2
	return {
		camera = {
			from = look(Vector3.new(1.5, 12.6, -13), Vector3.new(2.6, 13.2, -33)),
			to = look(Vector3.new(2.6, 12.9, -16.5), Vector3.new(3.6, 13.3, -33)),
			view = 50,
		},
		start = function(stage)
			kit.sky.air(Color3.fromRGB(48, 58, 72))
			light.Brightness = 3
			-- The light over Delhi (MapWall.luau).
			local draw = redDot(stage, 1012, 219)
			return function(t)
				draw(math.clamp((t - turns) / 1.3, 0, 1))
			end
		end,
	}
end

-- A DAY THAT WAS HELD ----------------------------------------------------------------------

local TABLE = Vector3.new(0, 0, -4)
local TABLE_TOP = 3.72

-- Its screen would stand in the way, and it is off duty.
local function clearTable(stage: Stage)
	for _, name in { "TableScreen", "ScreenPost" } do
		local item = stage.room:FindFirstChild(name)
		if item and item:IsA("BasePart") then
			stage.force(item, "LocalTransparencyModifier", 1)
			for _, gui in game:GetService("Players").LocalPlayer.PlayerGui:GetChildren() do
				if gui:IsA("SurfaceGui") and gui.Adornee == item then
					stage.force(gui, "Enabled", false)
				end
			end
		end
	end
end

In.Held1 = function(kit, set)
	local at = CFrame.new(TABLE + Vector3.new(2.5, TABLE_TOP, 2))
	local CUP = Color3.fromRGB(226, 224, 214)
	rod(set, "Cup", 0.34, 0.7, at * CFrame.new(0, 0.35, 0) * UPRIGHT, CUP)
	rod(set, "Cocoa", 0.28, 0.02, at * CFrame.new(0, 0.7, 0) * UPRIGHT, Color3.fromRGB(84, 50, 32))
	part(set, "Ear", Vector3.new(0.12, 0.42, 0.1), at * CFrame.new(0.55, 0.36, 0), CUP)
	for _, y in { 0.16, 0.56 } do
		part(set, "Ear", Vector3.new(0.26, 0.1, 0.1), at * CFrame.new(0.42, y, 0), CUP)
	end
	-- Steam, as three thin wisps that lean and let go.
	local wisps = {}
	for index = 1, 3 do
		local wisp = part(set, "Steam", Vector3.new(0.07, 0.5, 0.07), at, PALE)
		wisp.Transparency = 0.7
		wisps[index] = wisp
	end
	local lamp = glow(set, TABLE + Vector3.new(0.8, 8.4, 3), 26, WARM)
	local near = glow(set, TABLE + Vector3.new(4.6, 6.4, 3), 12, WARM)
	return {
		camera = {
			from = look(TABLE + Vector3.new(12, 6.2, 5.6), TABLE + Vector3.new(-0.5, 4.9, 1.2)),
			to = look(TABLE + Vector3.new(10.4, 5.7, 5.8), TABLE + Vector3.new(-0.5, 4.7, 1.3)),
			view = 46,
		},
		start = function(stage)
			Sets.dim(stage, stage.room)
			Sets.cover(stage, wallOf(stage), 6)
			clearTable(stage)
			kit.sky.air(Color3.fromRGB(74, 62, 52))
			lamp.Brightness, near.Brightness = 3, 1
			local crew = kit.crew()
			-- Around the far side, and all of them have seen it.
			local PLACES = { 1.75, 2.4, 1.15, 3.05, 0.55, 2.08, 1.45, 2.72 }
			return function(t)
				local now = if stage.isStill then 0 else t
				for index, one in crew do
					local turn = PLACES[index] or 0
					local out = CFrame.new(TABLE.X, 0.7, TABLE.Z) * CFrame.Angles(0, turn, 0) * CFrame.new(0, 0, -6.3) * BACK
					local pose = Figures.stand(-0.32)
					-- Then they look at each other, and somebody laughs.
					local laugh = ramp(now, 1.2 + index * 0.25, 2 + index * 0.25)
					pose.joints.Head = CFrame.Angles(-0.32 + 0.3 * laugh, (if index % 2 == 0 then 0.5 else -0.5) * laugh, 0)
					pose.joints.UpperTorso = CFrame.Angles(-0.1 + 0.015 * laugh * math.sin(now * 13 + index), 0, 0)
					pose.joints.LeftUpperArm = CFrame.Angles(0.5, 0, -0.12)
					pose.joints.RightUpperArm = CFrame.Angles(0.5, 0, 0.12)
					Figures.put(one, out, pose)
				end
				for index, wisp in wisps do
					local life = (now * 0.4 + index / 3) % 1
					wisp.CFrame = at * CFrame.new(0.1 * math.sin(life * 6 + index), 0.9 + 1.1 * life, 0) * CFrame.Angles(0, 0, 0.35 * math.sin(life * 5 + index))
					wisp.Transparency = 0.62 + 0.38 * life
				end
			end
		end,
	}
end

-- A DAY THAT WAS LOST ------------------------------------------------------------------------

In.Lost1 = function(kit, set)
	local random = Random.new(12)
	for index = 1, 46 do
		local size = random:NextNumber(0.18, 0.75)
		local spread = random:NextNumber(0, 1) ^ 0.7 * 8.5
		local turn = random:NextNumber(0, 6.28)
		local shard = part(set, "Glass", Vector3.new(size, 0.05, size * random:NextNumber(0.3, 0.9)), CFrame.new(1 + spread * math.cos(turn), 0.05, 15 + 0.6 * spread * math.sin(turn)) * CFrame.Angles(random:NextNumber(-0.12, 0.12), turn, 0), if index % 3 == 0 then Color3.fromRGB(223, 234, 242) else Color3.fromRGB(143, 176, 196), Enum.Material.Glass)
		shard.Transparency = 0.2
		shard.Reflectance = 0.25
	end
	-- What came down with it.
	part(set, "Fallen", Vector3.new(7, 0.3, 0.7), CFrame.new(6.4, 0.5, 11) * CFrame.Angles(0, 0.7, 0.09), DARK)
	part(set, "Fallen", Vector3.new(3, 0.12, 2.2), CFrame.new(-6.4, 0.5, 11.6) * CFrame.Angles(0.25, 0.3, 0.1), STEEL)
	local broom = { part(set, "Broom", Vector3.new(0.16, 5, 0.16), CFrame.new(), Color3.fromRGB(150, 116, 74)), part(set, "BroomHead", Vector3.new(1.9, 0.5, 0.45), CFrame.new(), Color3.fromRGB(96, 72, 44)) }
	type Torch = { lens: Part, body: Part, light: SpotLight, pool: PointLight }
	local torches: { Torch } = {}
	for index = 1, 2 do
		local light = spot(set, Vector3.zero, Vector3.zAxis, 46, 30, WORK)
		torches[index] = {
			lens = ball(set, "Lens", 0.26, Vector3.zero, WORK),
			body = part(set, "Torch", Vector3.new(0.26, 0.26, 0.9), CFrame.new(), RUBBER),
			light = light,
			pool = glow(set, Vector3.zero, 9, WORK),
		}
	end
	local function aim(torch: Torch, from: Vector3, to: Vector3)
		local at = look(from, to)
		torch.body.CFrame = at * CFrame.new(0, 0, -0.3)
		torch.lens.CFrame = at * CFrame.new(0, 0, -0.78)
		local lamp = torch.light.Parent :: BasePart
		lamp.CFrame = at * CFrame.new(0, 0, -0.9)
		torch.light.Brightness = 6
		local pool = torch.pool.Parent :: BasePart
		pool.CFrame = CFrame.new(to + Vector3.new(0, 0.9, 0))
		torch.pool.Brightness = 1.4
	end
	return {
		camera = {
			from = look(Vector3.new(4.6, 2.2, 26), Vector3.new(0.2, 2.9, 13)),
			to = look(Vector3.new(3.4, 2, 24.6), Vector3.new(0, 2.9, 13)),
			view = 54,
		},
		start = function(stage)
			Sets.dim(stage, stage.room)
			Sets.cover(stage, wallOf(stage), 6)
			clearTable(stage)
			kit.sky.air(Color3.fromRGB(44, 48, 58))
			local crew = kit.crew()
			return function(t)
				local now = if stage.isStill then 0 else t
				local sweep = math.sin(now * 2.6)
				local near = Vector3.new(-0.2 + 1.1 * sweep, 0.3, 16.4)
				local one = crew[1]
				if one then
					-- The one with the broom, and a torch on the belt.
					local pose = Figures.stand(-0.4)
					pose.joints.UpperTorso = CFrame.Angles(-0.22, 0.22 * sweep, 0)
					pose.joints.LeftUpperArm = CFrame.Angles(0.75, 0.2, 0.12)
					pose.joints.RightUpperArm = CFrame.Angles(0.95, -0.2, -0.12)
					pose.joints.LeftLowerArm = CFrame.Angles(0.35, 0, 0)
					pose.joints.RightLowerArm = CFrame.Angles(0.55, 0, 0)
					Figures.put(one, CFrame.new(-3.2, 0, 14) * CFrame.Angles(0, -2.2, 0), pose)
					local hand = Figures.spot(one, "RightHand").Position
					local along = look(near, hand)
					broom[1].CFrame = along * CFrame.new(0, 0, -2.5) * CFrame.Angles(math.pi / 2, 0, 0)
					broom[2].CFrame = CFrame.new(near) * CFrame.Angles(0, -2.2 + 0.2 * sweep, 0)
					aim(torches[1], (Figures.spot(one, "LowerTorso") * CFrame.new(0.55, 0.2, -0.5)).Position, near + Vector3.new(1.2, -0.3, 0.6))
				end
				local other = crew[2]
				local from = Vector3.new(6.2, 1.2, 14.4) -- alone, the second torch lies on the rubble
				if other then
					local pose = Figures.stand(-0.3)
					pose.joints.RightUpperArm = CFrame.Angles(0.8, 0, -0.1)
					pose.joints.RightLowerArm = CFrame.Angles(0.4, 0, 0)
					Figures.put(other, CFrame.new(5.4, 0, 13.4) * CFrame.Angles(0, 2.5, 0), pose)
					from = Figures.spot(other, "RightHand").Position
				end
				aim(torches[2], from, Vector3.new(1.4 + 0.5 * math.sin(now * 0.9), 0, 17.4))
				for index = 3, #crew do
					Figures.put(crew[index], CFrame.new(-9 + index * 3.4, 0, 8.5) * CFrame.Angles(0, 2.8, 0), Figures.stand(-0.35))
				end
			end
		end,
	}
end

-- On the floor of the hall, under an eye that is not asleep.
local function lullaby(isLast: boolean): DayKit.Builder
	return function(kit, set)
		local light = Sets.wallLight(set, RED)
		local eye = Sets.eye(set, wallOf(set))
		eye.gui.Enabled = false
		local BEDS = { { -5.4, 13.5, 0.12 }, { 0.6, 14.6, -0.08 }, { 6.2, 13.2, 0.2 }, { -9.8, 15.6, -0.15 }, { 10.6, 15.4, 0.05 }, { -2.6, 20.6, 0.3 }, { 4.2, 21, -0.2 }, { 8.8, 21.4, 0.1 } }
		local function bedOf(index: number): CFrame
			local info = BEDS[index]
			return CFrame.new(info[1], 0, info[2]) * CFrame.Angles(0, info[3], 0)
		end
		return {
			camera = {
				from = look(Vector3.new(-3.6, 9, 31), Vector3.new(0, -0.6, -33)),
				to = look(Vector3.new(-1.6, 8.6, 30), Vector3.new(0, 0.4, -33)),
				view = 62,
			},
			start = function(stage)
				Sets.dim(stage, stage.room)
				clearTable(stage)
				kit.sky.air(if isLast then Color3.fromRGB(96, 34, 30) else Color3.fromRGB(108, 40, 34))
				eye.gui.Enabled = true
				stage.own(function()
					eye.gui.Enabled = false
				end)
				local crew = kit.crew()
				for index, one in crew do
					local bed = bedOf(index)
					part(stage, "Bedroll", Vector3.new(3, 0.22, 6.6), bed * CFrame.new(0, 0.11, 2.6), Color3.fromRGB(58, 64, 52))
					part(stage, "Pillow", Vector3.new(1.7, 0.4, 1), bed * CFrame.new(0, 0.42, 5.4), Color3.fromRGB(92, 94, 86))
					-- Over them, from the feet to the chest.
					local cover = part(stage, "Blanket", Vector3.new(2.7, 0.9, 3.9), bed * CFrame.new(0, 0.86, 1.5) * CFrame.Angles(-0.03, 0, 0), Color3.fromRGB(70, 74, 66):Lerp(Color3.fromRGB(86, 70, 58), index % 2))
					cover.Material = Enum.Material.Fabric
					local pose = Figures.stand(0)
					pose.joints.Head = CFrame.Angles(0, if index % 2 == 0 then 0.6 else -0.45, 0)
					pose.joints.LeftUpperArm = CFrame.Angles(0.2, 0, -0.1)
					Figures.put(one, bed * CFrame.new(0, 0.86, 0) * CFrame.Angles(math.pi / 2, 0, 0), pose)
				end
				return function(t)
					-- The lids come down a little, as if it were tired too. Not on the last.
					local open = if isLast then 0.42 + 0.14 * ramp(t, 0.4, 2) else 0.52 - 0.12 * ramp(t, 0.4, 1.8)
					eye.draw(open, if stage.isStill then 0 else t * 0.5)
					light.Brightness = 5 * open
				end
			end,
		}
	end
end
In.Lullaby1 = lullaby(false)
In.Lullaby2 = lullaby(true)

return In
