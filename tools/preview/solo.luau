--!nocheck
-- Draws the games for one player in their real panel (client/CrisisHud.luau), on a
-- screen of a given size, in a pretend Roblox. board.py paints what it writes:
--
--   lune run tools/preview/solo /tmp/b/solo.json 1440x810 [Radar,Valves] [touch]
--   ROGUE_FONT=/tmp/fonts python3 tools/preview/board.py /tmp/b/solo.json scale=1
--
-- Only games for one player. The screens for two are never drawn here.

local fs = require("@lune/fs")
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")
local Pretend = require("../../tests_pure/support/roblox")

local V2, V3, Enum = roblox.Vector2.new, roblox.Vector3.new, roblox.Enum
local out = process.args[1] or "/tmp/solo.json"
local wide, tall = string.match(process.args[2] or "1440x810", "(%d+)x(%d+)")
local W, H = tonumber(wide), tonumber(tall)
local only = if process.args[3] and process.args[3] ~= "all" then string.split(process.args[3], ",") else nil
local isTouch = process.args[4] == "touch"

-- What each one is called and where, as in server/Crisis.luau and HuntDay.luau.
local GAMES = {
	{ kind = "Breakers", title = "OVERLOAD", site = "POWER", level = 3, seed = 11 },
	{ kind = "Valves", title = "PRESSURE", site = "WATER", level = 3, seed = 5 },
	{ kind = "Lockout", title = "REMOTE LAUNCH", site = "SILOS", level = 3, seed = 9 },
	{ kind = "Radar", title = "HIDDEN DRONES", site = "AVIATION", level = 3, seed = 21 },
	{ kind = "Firewall", title = "BREACH", site = "RELAY", level = 3, seed = 4 },
	{ kind = "Isolate", title = "WORM", site = "FUSES", level = 3, seed = 57 },
	{ kind = "Manifest", title = "TAMPERED FOOD", site = "FOOD", level = 4, seed = 8 },
	{ kind = "Pressure", title = "COOLANT SURGE", site = "COOLANT", level = 4, seed = 3 },
}

local function rgb(color)
	return { math.round(color.R * 255), math.round(color.G * 255), math.round(color.B * 255) }
end

-- Gives everything its place on the picture, and lists it back to front.
local function layOut(gui, isKept)
	local list = {}
	local function walk(inst, px, py, pw, ph, scale, clip, isShown)
		if inst.ClassName == "Path2D" then
			if isShown and inst.Visible ~= false then
				local points = {}
				for _, point in inst:GetControlPoints() do
					table.insert(points, px + point.Position.X.Scale * pw + point.Position.X.Offset * scale)
					table.insert(points, py + point.Position.Y.Scale * ph + point.Position.Y.Offset * scale)
				end
				table.insert(list, { path = points, wide = (inst.Thickness or 1) * scale, ink = rgb(inst.Color3), pa = 1 - (inst.Transparency or 0), clip = clip })
			end
			return
		end
		local own = inst:FindFirstChildOfClass("UIScale")
		local mine = scale * (if own then own.Scale or 1 else 1)
		local size, at, anchor = inst.Size, inst.Position, inst.AnchorPoint
		local w = size.X.Scale * pw + size.X.Offset * mine
		local h = size.Y.Scale * ph + size.Y.Offset * mine
		local x = px + (if at then at.X.Scale * pw + at.X.Offset * scale else 0) - (if anchor then anchor.X * w else 0)
		local y = py + (if at then at.Y.Scale * ph + at.Y.Offset * scale else 0) - (if anchor then anchor.Y * h else 0)
		if isKept then
			inst.AbsolutePosition, inst.AbsoluteSize = V2(x, y), V2(w, h)
		end
		isShown = isShown and inst.Visible ~= false
		if isShown then
			local item = { x = x, y = y, w = w, h = h, rot = inst.Rotation or 0, a = 1 - (inst.BackgroundTransparency or 0), clip = clip }
			item.color = rgb(inst.BackgroundColor3 or roblox.Color3.new(1, 1, 1))
			local corner = inst:FindFirstChildOfClass("UICorner")
			item.radius = if corner then corner.CornerRadius.Offset * mine + corner.CornerRadius.Scale * math.min(w, h) else 0
			local stroke = inst:FindFirstChildOfClass("UIStroke")
			if stroke and stroke.Transparency < 1 then
				item.stroke = { color = rgb(stroke.Color), a = 1 - stroke.Transparency, w = stroke.Thickness * mine }
			end
			local fade = inst:FindFirstChildOfClass("UIGradient")
			if fade then
				item.turn = fade.Rotation or 0
				if fade.Transparency then
					item.fade = {}
					for _, key in fade.Transparency.Keypoints do
						table.insert(item.fade, { key.Time, 1 - key.Value })
					end
				end
				if fade.Color then
					item.tint = {}
					for _, key in fade.Color.Keypoints do
						table.insert(item.tint, { key.Time, rgb(key.Value) })
					end
				end
			end
			if inst.Text and inst.Text ~= "" then
				item.text, item.size, item.ink = inst.Text, (inst.TextSize or 14) * mine, rgb(inst.TextColor3)
				item.ta = 1 - (inst.TextTransparency or 0)
				item.alignX = if inst.TextXAlignment then inst.TextXAlignment.Name else "Center"
				item.alignY = if inst.TextYAlignment then inst.TextYAlignment.Name else "Center"
				item.wrap, item.fit = inst.TextWrapped == true, inst.TextScaled == true
				item.isMedium = inst.FontFace ~= nil and string.find(tostring(inst.FontFace.Weight), "Medium") ~= nil
			end
			table.insert(list, item)
		end
		if inst.ClipsDescendants then
			clip = { x, y, x + w, y + h }
		end
		local children = {}
		for index, child in inst:GetChildren() do
			if child:IsA("GuiObject") or child.ClassName == "Path2D" then
				table.insert(children, { child, index })
			end
		end
		table.sort(children, function(a, b)
			local za, zb = a[1].ZIndex or 1, b[1].ZIndex or 1
			return if za ~= zb then za < zb else a[2] < b[2]
		end)
		for _, pair in children do
			walk(pair[1], x, y, w, h, mine, clip, isShown)
		end
	end
	for _, child in gui:GetChildren() do
		if child:IsA("GuiObject") then
			walk(child, 0, 0, W, H, 1, nil, true)
		end
	end
	return list
end

-- A player at a console, with the panel of one game open.
local function open(spec, seconds)
	local world = Pretend.new(".")
	local services = world.services
	local me = world.addPlayer("Me", 1)
	world.localPlayer = me
	rawget(services.Players, "_").props.LocalPlayer = me
	services.ProximityPromptService = world.new("ProximityPromptService")
	rawget(services.UserInputService, "_").props.PreferredInput = Enum.PreferredInput[if isTouch then "Touch" else "KeyboardAndMouse"]
	local camera = world.new("Camera")
	camera.ViewportSize, camera.CFrame = V2(W, H), roblox.CFrame.new(0, 5, 0)
	camera.WorldToViewportPoint = function()
		return V3(W / 2, H / 2, 10)
	end
	rawget(services.Workspace, "_").props.CurrentCamera = camera
	world.stubs["src/client/Sounds"] = { play = function() end }
	world.stubs["src/client/PhaseHud"] = {
		follow = function() end,
		origin = function()
			return V2(0, 0)
		end,
		rect = function()
			return nil
		end,
		reserve = function() end,
		row = function()
			return 0, 1, false
		end,
	}
	local round, room = world.new("Folder", "Round"), world.new("Model", "CommandRoom")
	world.new("RemoteEvent", "RequestCrisis").Parent = round
	round:SetAttribute("State", "Assault")
	round:SetAttribute("Hunt", serde.encode("json", { stage = "Hold", trace = 5, most = 12 }))
	local consoles = world.new("Folder", "Consoles")
	consoles.Parent = room
	local marker = world.new("Part", spec.site)
	marker.Position = V3(0, 4, 0)
	world.new("ProximityPrompt", "CrisisPrompt").Parent = marker
	marker.Parent = consoles
	round:SetAttribute("Crises", serde.encode("json", {
		{ id = 1, kind = spec.kind, title = spec.title, site = spec.site, level = spec.level, seed = spec.seed, endsAt = world.clock + seconds, seconds = 26, users = { 1 }, quickAt = world.clock + 10 },
	}))
	world.load("src/client/CrisisHud").start(room, round)
	world.run(0.2, 1 / 30)
	marker.CrisisPrompt.Triggered:Fire()
	local gui = me.PlayerGui.CrisisPanel
	gui.AbsoluteSize = V2(W, H)
	local s = { world = world }
	-- Time, with everything in its place for a hand that points.
	function s.run(much)
		for _ = 1, math.max(1, math.round(much * 30)) do
			world.run(1 / 30, 1 / 30)
		end
		layOut(gui, true)
	end
	function s.key(name, isUp)
		services.UserInputService[if isUp then "InputEnded" else "InputBegan"]:Fire({ KeyCode = Enum.KeyCode[name], UserInputType = Enum.UserInputType.Keyboard, Position = V3(0, 0, 0) })
	end
	function s.all(class, test)
		local found = {}
		for _, inst in gui:GetDescendants() do
			if inst:IsA(class) and (not test or test(inst)) then
				table.insert(found, inst)
			end
		end
		return found
	end
	function s.press(inst, x, y)
		local at, size = inst.AbsolutePosition, inst.AbsoluteSize
		local input = { UserInputType = Enum.UserInputType.MouseButton1, UserInputState = Enum.UserInputState.Begin, Position = V3(x or at.X + size.X / 2, y or at.Y + size.Y / 2, 0) }
		inst.InputBegan:Fire(input)
		inst.Activated:Fire(input)
	end
	function s.look()
		return layOut(gui, true)
	end
	s.run(0.1)
	return s
end

-- Presses one flight after the other until something with this name is on the scope.
local function shootUntil(s, name, more)
	for index = 1, 12 do
		local tags = s.all("TextButton", function(b) return b.ZIndex == 6 end)
		local sheet = s.all("TextButton", function(b) return b.Name == "Sheet" end)[1]
		local tag = tags[(index - 1) % #tags + 1]
		local mark = tag:GetChildren()[1]
		s.press(sheet, mark.AbsolutePosition.X + 5, mark.AbsolutePosition.Y + 5)
		for _ = 1, 60 do
			s.run(1 / 30)
			if #s.all("GuiObject", function(b) return (b.Name == name or b.Text == name) and b.Visible end) > 0 then
				s.run(more)
				return
			end
		end
	end
end

-- What is worth seeing in each: a name, how long the clock has, and how to get there.
local MOMENTS = {
	Breakers = {
		{ "over", 26, function(s) s.run(1) end },
		{ "thrown", 6, function(s) s.run(0.6) s.key("Two") s.run(0.8) end },
	},
	Valves = {
		{ "winding", 24, function(s)
			s.key("Space")
			for _ = 1, 100 do
				s.run(1 / 30)
				if #s.all("UIStroke", function(x) return x.Parent.Size.X.Offset == 132 and x.Color.R > 0.9 end) > 0 then
					break
				end
			end
			s.run(0.1)
		end },
		{ "one shut", 24, function(s) s.key("Space") s.run(4.2) end },
	},
	Lockout = {
		{ "cables", 24, function(s) s.run(0.5) for index = 1, 7 do local button = s.all("TextButton", function(b) return b.ZIndex == 8 end)[index] if index < 4 then s.press(button) s.press(button) end end s.run(0.65) end },
		{ "ready", 24, function(s)
			for _ = 1, 12 do
				for index = 1, 7 do s.key(({ "One", "Two", "Three", "Four", "Five", "Six", "Seven" })[index]) end
				s.run(0.5)
			end
			s.run(0.3)
		end },
		{ "closing", 24, function(s)
			for _ = 1, 12 do
				for index = 1, 7 do s.key(({ "One", "Two", "Three", "Four", "Five", "Six", "Seven" })[index]) end
				s.run(0.5)
			end
			s.key("Space")
			s.run(0.3)
		end },
	},
	Radar = {
		{ "sweep", 24, function(s) s.run(0.9) end },
		{ "shot", 24, function(s)
			s.run(1.6)
			s.press(s.all("TextButton", function(b) return b.ZIndex == 6 end)[2])
			local sheet = s.all("TextButton", function(b) return b.Name == "Sheet" end)[1]
			local tag = s.all("TextButton", function(b) return b.ZIndex == 6 end)[2]
			s.press(sheet, tag.AbsolutePosition.X + 10, tag.AbsolutePosition.Y + 13)
			s.run(0.35)
		end },
		{ "mayday", 24, function(s) shootUntil(s, "CIVILIAN: MAYDAY", 0.25) end },
		{ "falls", 24, function(s) shootUntil(s, "Wreck", 0.2) end },
		{ "dives", 24, function(s) s.run(9.6) end },
	},
	Firewall = {
		{ "busy", 24, function(s)
			for _ = 1, 400 do
				s.run(1 / 30)
				local red = s.all("TextButton", function(b) return b.Text == "!" end)
				local isFriend = #s.all("Frame", function(f) return f.Rotation == -48 and f.Visible end) > 0
				if isFriend and #red > 0 then
					break
				elseif #red > 0 and not isFriend then
					s.run(0.2)
					s.press(red[1])
				end
			end
		end },
	},
	Isolate = {
		{ "map", 24, function(s) s.run(1.2) end },
		{ "cut", 24, function(s)
			s.run(1)
			local knobs = s.all("TextButton", function(b) return b.ZIndex == 4 end)
			local sheet = s.all("TextButton", function(b) return b.ZIndex == 10 end)[1]
			for _, index in { 3, 5, 6 } do
				s.press(sheet, knobs[index].AbsolutePosition.X + 10, knobs[index].AbsolutePosition.Y + 10)
				s.run(0.3)
			end
			s.run(2.6)
		end },
	},
	Manifest = {
		{ "sheet", 24, function(s) s.run(0.5) end },
		{ "held", 5, function(s) for _, name in { "One", "Two", "Three", "Four", "Five", "Six" } do s.key(name) end s.run(0.6) end },
	},
	Pressure = {
		{ "climbing", 24, function(s) s.run(1.6) end },
		{ "venting", 24, function(s)
			local columns = s.all("TextButton", function(b) return b.Size.X.Offset == 118 end)
			for index = 1, 40 do
				local column = columns[(index - 1) % #columns + 1]
				local input = { UserInputType = Enum.UserInputType.Touch }
				column.InputBegan:Fire(input)
				s.run(0.2)
				if index < 22 then
					s.world.services.UserInputService.InputEnded:Fire(input)
				else
					break
				end
			end
		end },
	},
}

local guis = {}
for _, spec in GAMES do
	if only and not table.find(only, spec.kind) then
		continue
	end
	for _, moment in MOMENTS[spec.kind] do
		local s = open(spec, moment[2])
		moment[3](s)
		local items = s.look()
		-- What is behind the panel: a room, not a black page.
		table.insert(items, 1, { x = 0, y = 0, w = W, h = H, rot = 0, a = 1, radius = 0, color = { 74, 77, 78 } })
		table.insert(guis, { name = `{spec.kind}_{string.gsub(moment[1], " ", "_")}`, w = W, h = H, items = items })
	end
end
-- How it ends, on the first game asked for that is easy to win by hand.
if not only or table.find(only, "Breakers") then
	local spec = GAMES[1]
	local s = open({ kind = "Breakers", title = spec.title, site = spec.site, level = 1, seed = 7717 }, 24)
	for _ = 1, 60 do
		for index, plate in s.all("TextButton", function(b) return b.Size.X.Offset == 72 end) do
			s.press(plate)
			s.run(0.5)
			if #s.all("TextLabel", function(l) return string.find(l.Text, "TRACED") or string.find(l.Text, "STOPPED") end) > 0 then
				break
			end
			if index % 2 == 0 then
				s.press(plate)
				s.run(0.5)
			end
		end
		if #s.all("TextLabel", function(l) return string.find(l.Text, "TRACED") or string.find(l.Text, "STOPPED") end) > 0 then
			break
		end
	end
	local items = s.look()
	table.insert(items, 1, { x = 0, y = 0, w = W, h = H, rot = 0, a = 1, radius = 0, color = { 74, 77, 78 } })
	table.insert(guis, { name = "Breakers_won", w = W, h = H, items = items })
end
fs.writeFile(out, serde.encode("json", { guis = guis }))
print(#guis, "screens")
