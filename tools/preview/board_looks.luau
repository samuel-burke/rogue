--!nocheck
-- Two looks for the hunt's board, drawn with the game's own building blocks
-- (client/ScreenKit.luau) so that what is on the pictures can be built as it is.

local Plan = require("../../src/shared/MapPlan")

return function(look, s)
	local world, room, gui, view, roblox = s.world, s.room, s.gui, s.moment, s.roblox
	local rgb, V, CF, Enum = roblox.Color3.fromRGB, roblox.Vector3.new, roblox.CFrame, roblox.Enum
	local Kit = world.load("src/client/ScreenKit")

	local INK = rgb(5, 8, 11)
	local PAPER = rgb(214, 224, 230) -- what is read
	local QUIET = rgb(108, 122, 132) -- captions, and what no longer matters
	local LINE = rgb(46, 58, 66)
	local AMBER = rgb(255, 196, 92) -- only what a caller has to know
	local RED = rgb(255, 58, 44) -- only EON
	local PLACES = { { "DEPOT", -560, 30 }, { "STATION", -560, 366 }, { "PLANT", 500, 10 } }

	local function corner(target, radius)
		local c = world.new("UICorner")
		c.CornerRadius = roblox.UDim.new(0, radius)
		c.Parent = target
	end

	-- The country from above, as a survey map: land, heights, water, roads, roofs.
	local LAND, WATER, SHORE = rgb(17, 24, 25), rgb(10, 27, 39), rgb(38, 72, 90)
	local ROAD, ROOF = rgb(120, 130, 132), rgb(66, 76, 78)
	local function lift(x, z)
		-- The flat ground gets a gentle rise and fall, for the eye only.
		local soft = 7 * math.sin(x * 0.0071 + 1.3) * math.cos(z * 0.0093 - 0.6) + 5 * math.sin(x * 0.0137 - z * 0.0119 + 2.1) + 3 * math.sin(x * 0.026 + z * 0.021)
		return Plan.height(x, z) + soft + 9
	end
	local function country(parent, x0, y0, scale, bounds, thick)
		parent.BackgroundColor3 = LAND
		local function px(x)
			return x0 + (x - bounds.x0) * scale
		end
		local function py(z)
			return y0 + (z - bounds.z0) * scale
		end
		for number, level in { 3, 8, 13, 18, 24, 32, 42, 54, 68 } do
			local step = 14
			local segments = {}
			for z = bounds.z0, bounds.z1, step do
				for x = bounds.x0, bounds.x1, step do
					local a, b = lift(x, z) - level, lift(x + step, z) - level
					local c, d = lift(x + step, z + step) - level, lift(x, z + step) - level
					local hits = {}
					local function edge(p, q, ax, az, bx, bz)
						if (p < 0) ~= (q < 0) then
							local t = p / (p - q)
							table.insert(hits, { ax + (bx - ax) * t, az + (bz - az) * t })
						end
					end
					edge(a, b, x, z, x + step, z)
					edge(b, c, x + step, z, x + step, z + step)
					edge(d, c, x, z + step, x + step, z + step)
					edge(a, d, x, z, x, z + step)
					for index = 1, #hits - 1, 2 do
						table.insert(segments, { hits[index], hits[index + 1] })
					end
				end
			end
			-- Joined end to end, so a whole line is one path.
			local function key(p)
				return `{math.round(p[1] * 100)},{math.round(p[2] * 100)}`
			end
			local ends = {}
			for _, segment in segments do
				for side = 1, 2 do
					local k = key(segment[side])
					ends[k] = ends[k] or {}
					table.insert(ends[k], segment)
				end
			end
			local used = {}
			for _, first in segments do
				if used[first] then
					continue
				end
				used[first] = true
				local line = { first[1], first[2] }
				for _ = 1, 2 do
					while true do
						local tip, found = line[#line], nil
						for _, other in ends[key(tip)] or {} do
							if not used[other] then
								found = other
								break
							end
						end
						if not found then
							break
						end
						used[found] = true
						table.insert(line, if key(found[1]) == key(tip) then found[2] else found[1])
					end
					local back = {}
					for index = #line, 1, -1 do
						table.insert(back, line[index])
					end
					line = back
				end
				local points = {}
				for _, p in line do
					table.insert(points, px(p[1]))
					table.insert(points, py(p[2]))
				end
				Kit.path(parent, points, if number % 3 == 0 then rgb(68, 84, 84) else rgb(42, 55, 56), thick)
			end
		end
		for pass = 1, 2 do
			for _, name in { "FUEL", "GUIDANCE", "KEYS" } do
				for _, r in Plan.PITS[name] do
					local grow = if pass == 1 then 2.5 / scale else 0
					local z0 = if r.z0 <= -60 then bounds.z0 - 20 else r.z0
					local z1 = if r.z1 >= 472 then bounds.z1 + 20 else r.z1
					Kit.frame(parent, px(r.x0 - grow), py(z0 - grow), (r.x1 - r.x0 + grow * 2) * scale, (z1 - z0 + grow * 2) * scale, if pass == 1 then SHORE else WATER)
				end
			end
		end
		local function road(points, bend, color, wide)
			local list = {}
			for _, p in Plan.smooth(points, bend, 40) do
				table.insert(list, px(p.x))
				table.insert(list, py(p.z))
			end
			return Kit.path(parent, list, color, wide)
		end
		for _, one in Plan.ROADS do
			road(one.points, one.bend or 0, ROAD, thick * 2)
		end
		road({ { x = -170, z = 175 }, { x = 170, z = 175 }, { x = 170, z = 405 }, { x = -170, z = 405 }, { x = -170, z = 175 } }, 30, ROAD, thick * 2)
		road({ { x = 0, z = 40 }, { x = 0, z = 175 } }, 0, ROAD, thick * 2)
		road({ { x = -10, z = 73 }, { x = 240, z = 73 } }, 0, ROAD, thick * 2)
		for _, house in Plan.HOUSES do
			local turned = math.abs(math.sin(math.rad(house.face or 0))) > 0.7
			local w, d = if turned then house.deep else house.wide, if turned then house.wide else house.deep
			Kit.frame(parent, px(house.x - w / 2), py(house.z - d / 2), w * scale, d * scale, ROOF)
		end
		-- The base, the launch pad and the three hideouts.
		for _, r in { { -42, -34, 84, 68 }, { 42, -24, 42, 20 }, { -24, 270, 48, 48 }, { -600, -34, 50, 24 }, { -540, -10, 60, 34 }, { -536, 384, 44, 22 }, { -500, 350, 26, 26 }, { 440, -50, 56, 30 }, { 520, -30, 46, 46 } } do
			Kit.frame(parent, px(r[1]), py(r[2]), r[3] * scale, r[4] * scale, ROOF)
		end
		return px, py, road
	end
	local ROUTE = { DEPOT = "FUEL", STATION = "GUIDANCE", PLANT = "KEYS" }

	-- The road there, all the way to the mark.
	local function way(name, x, z)
		local points = table.clone(Plan.ROUTES[ROUTE[name]][1])
		table.insert(points, { x = x, z = points[#points].z })
		table.insert(points, { x = x, z = z })
		return points
	end

	local function surface(on, face, scale, w, h)
		local screen = Kit.screen(on, scale)
		screen.Face = face
		return Kit.frame(screen, 0, 0, w, h, INK)
	end
	local function part(name, size, cframe, color, material)
		local p = world.new("Part", name)
		p.Size, p.CFrame, p.Color, p.Material, p.Transparency = size, cframe, color, material or Enum.Material.SmoothPlastic, 0
		p.Parent = room
		return p
	end
	local function out(name)
		return table.find(view.out, name) ~= nil
	end
	local function readyWords()
		return if view.ready == 0 then "SEARCHING" elseif view.ready == 1 then "1 PLUG IN REACH" else `{view.ready} PLUGS IN REACH`
	end

	if look == "wall" then
		-- THE BIG WALL. One picture over the whole of it: the country, and EON on it.
		gui.MapWallGui.Enabled = false
		local W, H = 1680, 480
		local screen = Kit.screen(room.MapWall, 30)
		screen.SizingMode, screen.CanvasSize = Enum.SurfaceGuiSizingMode.FixedSize, roblox.Vector2.new(W, H)
		local back = Kit.frame(screen, 0, 0, W, H, INK)
		back.ClipsDescendants = true
		local map = Kit.frame(back, 0, 0, W, H, INK)
		local bounds = { x0 = -1300, x1 = 1245, z0 = -190, z1 = 537 }
		local px, py, road = country(map, 0, 0, 0.66, bounds, 1.3)
		-- Dark towards the words, and behind the trace.
		local function shade(x, y, w, h, turn, from, to)
			local f = Kit.frame(back, x, y, w, h, INK)
			local fade = world.new("UIGradient")
			fade.Rotation, fade.Transparency = turn, roblox.NumberSequence.new({ roblox.NumberSequenceKeypoint.new(0, from), roblox.NumberSequenceKeypoint.new(0.62, if from < to then from else (from + to) / 2), roblox.NumberSequenceKeypoint.new(1, to) })
			fade.Parent = f
		end
		shade(0, 0, 470, H, 0, 0.04, 1)
		shade(1210, 0, 470, H, 0, 1, 0.04)
		shade(0, 0, W, 120, 90, 0, 1)
		map = Kit.layer(back, W, H)
		road = function(points, bend, color, wide)
			local list = {}
			for _, p in Plan.smooth(points, bend, 40) do
				table.insert(list, px(p.x))
				table.insert(list, py(p.z))
			end
			return Kit.path(map, list, color, wide)
		end
		-- Base.
		Kit.frame(map, px(0) - 8, py(0) - 8, 16, 16, PAPER)
		Kit.text(map, px(0) + 42, py(0) - 16, 90, 30, 28, PAPER).Text = "BASE"
		for _, place in PLACES do
			local name, x, y = place[1], px(place[2]), py(place[3])
			local isHere, isOut = view.place == name, out(name)
			local isLeft = name == "DEPOT"
			if isHere then
				road(way(name, place[2], place[3]), 30, RED, 6)
				local ring = Kit.frame(map, x - 23, y - 23, 46, 46, RED, 0.75)
				corner(ring, 23)
				corner(Kit.frame(map, x - 11, y - 11, 22, 22, RED), 11)
				local tag = Kit.frame(map, if isLeft then x + 36 else x - 226, y - 30, 190, 58, RED)
				Kit.centered(tag, 0, 0, 190, 58, 54, INK).Text = name
			else
				local dot = Kit.frame(map, x - 9, y - 9, 18, 18, INK)
				corner(dot, 9)
				Kit.stroke(dot, if isOut then LINE else PAPER, 0, 3)
				local label = Kit.text(map, if isLeft then x + 20 else x - 220, y - 20, 200, 40, 36, if isOut then rgb(74, 86, 94) else PAPER)
				label.TextXAlignment = if isLeft then Enum.TextXAlignment.Left else Enum.TextXAlignment.Right
				label.Text = name
			end
		end
		-- The trace, over the map where no desk hides it: a notch for every plug still in.
		local groups = view.most // 4
		local wide = (936 - 12 * (groups - 1)) / groups
		for group = 1, groups do
			for index = 1, 4 do
				local isLit = (group - 1) * 4 + index <= view.trace
				Kit.frame(back, 372 + (group - 1) * (wide + 12) + (index - 1) * (wide / 4), 64, wide / 4 - 3, 13, if isLit then PAPER else rgb(28, 36, 42))
			end
		end
		Kit.text(back, 372, 22, 300, 36, 30, QUIET).Text = "TRACE"
		local ready = Kit.text(back, 808, 20, 500, 38, 36, if view.ready > 0 then PAPER else QUIET)
		ready.TextXAlignment = Enum.TextXAlignment.Right
		ready.Text = readyWords()
		-- Left: what EON still has.
		Kit.text(back, 44, 24, 300, 30, 28, QUIET).Text = "EON STILL HAS"
		for index, plug in { "HANDS", "EYES", "VOICE" } do
			local isIn = table.find(view.plugs, plug) ~= nil and table.find(view.pulled, plug) == nil
			local label = Kit.text(back, 44, 50 + (index - 1) * 68, 300, 70, 66, if isIn then PAPER else rgb(52, 62, 69))
			label.Text = plug
			if not isIn then
				Kit.frame(back, 44, 50 + (index - 1) * 68 + 34, 160, 5, rgb(74, 86, 94))
			end
		end
		-- Right: what a real caller knows.
		Kit.text(back, 1352, 24, 300, 30, 28, QUIET).Text = "TODAY'S WORD"
		local word = Kit.text(back, 1352, 50, 300, 84, 80, AMBER)
		Kit.fit(word)
		word.Text = "HARBOR"
		Kit.text(back, 1352, 150, 300, 30, 28, QUIET).Text = "ON DUTY"
		for index, name in { "REYES", "HOLT" } do
			Kit.text(back, 1352, 176 + (index - 1) * 62, 300, 64, 62, AMBER).Text = name
		end
		return
	end

	-- THE TABLE. A long light table in place of the round one, with the country in
	-- glass on it, and one low strip of glass at its far edge. The wall keeps the
	-- world and nothing else.
	for _, item in room:GetDescendants() do
		if item:IsA("BasePart") and (item.Name == "TableScreen" or item.Name == "ScreenPost" or item.Name == "TableTop" or item.Name == "TableBase") then
			item.Transparency = 1
		end
	end
	local decor = room.Decor
	for _, item in decor:GetChildren() do
		if string.find(item.Name, "CommandTable") then
			for _, mesh in item:GetDescendants() do
				if mesh:IsA("BasePart") then
					mesh.Transparency = 1
				end
			end
		end
	end
	gui.TableScreenGui.Enabled = false
	local wall = gui.MapWallGui:FindFirstChildOfClass("Frame")
	for _, item in wall:GetChildren() do
		-- The two columns go, the world stays.
		if item:IsA("GuiObject") and item.Size.X.Offset < 1680 and item.Size.X.Offset > 2 then
			item.Visible = false
		end
	end
	for _, item in wall:GetChildren() do
		if item:IsA("GuiObject") and item.Size.X.Offset == 1680 then
			for _, path in item:GetChildren() do
				if path.ClassName == "Path2D" and #path:GetControlPoints() == 49 then
					path.Visible = false
				end
			end
		end
	end
	local at = CF.new(0, 0.7, -4)
	local STEEL, BLACK = rgb(58, 62, 64), rgb(14, 16, 18)
	part("TableFoot", V(12, 1.4, 5), at * CF.new(0, 0.7, 0), rgb(40, 43, 45), Enum.Material.Metal)
	part("TableBody", V(15, 2.2, 7.2), at * CF.new(0, 2.2, 0), STEEL, Enum.Material.Metal)
	local glass = part("TableGlass", V(14.4, 0.1, 6.6), at * CF.new(0, 3.35, 0), BLACK)
	local SCALE = 60
	local top = surface(glass, Enum.NormalId.Top, SCALE, 864, 396)
	top.ClipsDescendants = true
	local bounds = { x0 = -690, x1 = 632, z0 = -110, z1 = 496 }
	local per = 864 / 1322
	local px, py, road = country(top, 0, 0, per, bounds, 1.8)
	local function over(x, z, y)
		-- Where that is on the glass, in the room.
		return at * CF.new((px(x) / 864 - 0.5) * 14.4, 3.4 + y, (py(z) / 396 - 0.5) * 6.6)
	end
	part("BaseMark", V(0.5, 0.35, 0.4), over(0, 0, 0.17), PAPER)
	for _, place in PLACES do
		local name, x, z = place[1], place[2], place[3] + 20
		local isHere, isOut = view.place == name, out(name)
		local sx, sy = px(x), py(z)
		if isHere then
			road(way(name, x, z), 30, RED, 6)
			corner(Kit.frame(top, sx - 30, sy - 30, 60, 60, RED, 0.7), 30)
			corner(Kit.frame(top, sx - 13, sy - 13, 26, 26, RED), 13)
			local beam = part("Beam", V(0.16, 3.6, 0.16), over(x, z, 1.8), RED, Enum.Material.Neon)
			local light = world.new("PointLight")
			light.Color, light.Brightness, light.Range, light.Parent = RED, 1.4, 14, beam
			local flag = part("Flag", V(3.6, 0.95, 0.1), over(x, z, 3.7) * CF.new(1.7, 0, 0), RED)
			for _, face in { Enum.NormalId.Back, Enum.NormalId.Front } do
				local f = surface(flag, face, 60, 216, 57)
				f.BackgroundColor3 = RED
				Kit.centered(f, 0, 0, 216, 57, 54, INK).Text = name
			end
		else
			local dot = Kit.frame(top, sx - 11, sy - 11, 22, 22, INK)
			corner(dot, 11)
			Kit.stroke(dot, if isOut then LINE else PAPER, 0, 4)
			local label = Kit.text(top, if name == "DEPOT" then sx + 22 else sx - 192, sy - 24, 170, 48, 42, if isOut then rgb(74, 86, 94) else PAPER)
			label.TextXAlignment = if name == "DEPOT" then Enum.TextXAlignment.Left else Enum.TextXAlignment.Right
			label.Text = name
		end
	end
	-- The trace is the edge of the glass, front and back.
	local groups = view.most // 4
	local wide = (14.8 - 0.5 * (groups - 1)) / groups
	for _, side in { 1, -1 } do
		for index = 1, view.most do
			local group = (index - 1) // 4
			local left = -7.4 + group * (wide + 0.5) + ((index - 1) % 4) * (wide / 4)
			local isLit = index <= view.trace
			part("Trace", V(wide / 4 - 0.08, 0.3, 0.12), at * CF.new(side * (left + wide / 8), 3.25, side * 3.63), if isLit then rgb(226, 236, 240) else rgb(24, 28, 31), if isLit then Enum.Material.Neon else nil)
		end
	end
	-- What a real caller knows, on the sloping edge, to both sides. Nothing stands up.
	for _, turn in { 0, math.pi } do
		local edge = part("Edge", V(15.2, 2.2, 0.2), at * CF.Angles(0, turn, 0) * CF.new(0, 2.05, 4.15) * CF.Angles(math.rad(-28), 0, 0), BLACK)
		local f = surface(edge, Enum.NormalId.Back, 60, 912, 132)
		Kit.text(f, 30, 8, 300, 26, 24, QUIET).Text = "TODAY'S WORD"
		Kit.text(f, 30, 32, 400, 92, 88, AMBER).Text = "HARBOR"
		Kit.text(f, 440, 8, 300, 26, 24, QUIET).Text = "ON DUTY"
		local names = Kit.text(f, 440, 32, 460, 92, 88, AMBER)
		names.Text = "REYES HOLT"
		Kit.fit(names)
		local small = part("Edge", V(6.8, 2.2, 0.2), at * CF.Angles(0, turn + math.pi / 2, 0) * CF.new(0, 2.05, 7.9) * CF.Angles(math.rad(-28), 0, 0), BLACK)
		local g = surface(small, Enum.NormalId.Back, 60, 408, 132)
		Kit.text(g, 20, 8, 300, 26, 24, QUIET).Text = "EON STILL HAS"
		for index, plug in { "HANDS", "EYES", "VOICE" } do
			local isIn = table.find(view.plugs, plug) ~= nil and table.find(view.pulled, plug) == nil
			Kit.text(g, 20 + (index - 1) * 130, 44, 130, 60, 42, if isIn then PAPER else LINE).Text = plug
		end
	end
end
