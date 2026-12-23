--!nocheck
-- Draws the whole panel, as client/CrisisHud.luau hosts it, for both players of
-- every game for two: the real strike server, the real host, the real callout
-- buttons, in a pretend Roblox, on a screen of a given size.
--
--   lune run tools/preview/host <out folder> [kind]
--   python3 tools/preview/draw.py <out folder> --at 0
--
-- It also says when something is off the picture or lies over something else.
-- Fonts are close, not exact, and Roblox's own top bar is not drawn.

local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")
local Pretend = require("../../tests_pure/support/roblox")

local out = process.args[1] or "/tmp/preview"
local KINDS = { "RadarTwo", "IsolateTwo", "OverrideTwo", "DecryptTwo", "BackupTwo", "ValvesTwo" }
-- `side` is what a phone's rounded edge takes from the left and the right.
local SCREENS = {
	{ name = "844x390", w = 844, h = 390, side = 0, bottom = 0, isTouch = true },
	{ name = "844x390notch", w = 844, h = 390, side = 47, bottom = 21, isTouch = true },
	{ name = "667x375", w = 667, h = 375, side = 0, bottom = 0, isTouch = true },
	{ name = "900x1080", w = 900, h = 1080, side = 0, bottom = 0, isTouch = false },
	{ name = "1920x1080", w = 1920, h = 1080, side = 0, bottom = 0, isTouch = false },
}
local V2, V3 = roblox.Vector2, roblox.Vector3

local function rgb(color)
	return { math.round(color.R * 255), math.round(color.G * 255), math.round(color.B * 255) }
end

-- Gives everything its place on the picture, and lists it back to front.
local function layOut(world, screen)
	local list = {}
	local function walk(inst, px, py, pw, ph, scale, clip, isShown)
		if not inst:IsA("GuiObject") then
			return
		end
		local own = inst:FindFirstChildOfClass("UIScale")
		local mine = scale * (if own then own.Scale or 1 else 1)
		local size, at, anchor = inst.Size, inst.Position, inst.AnchorPoint
		local w = size.X.Scale * pw + size.X.Offset * mine
		local h = size.Y.Scale * ph + size.Y.Offset * mine
		local x = px + (if at then at.X.Scale * pw + at.X.Offset * scale else 0) - (if anchor then anchor.X * w else 0)
		local y = py + (if at then at.Y.Scale * ph + at.Y.Offset * scale else 0) - (if anchor then anchor.Y * h else 0)
		inst.AbsolutePosition, inst.AbsoluteSize = V2.new(x, y), V2.new(w, h)
		isShown = isShown and inst.Visible ~= false
		if isShown then
			local item = { x = x, y = y, w = w, h = h, rot = inst.Rotation or 0, a = 1 - (inst.BackgroundTransparency or 0), clip = clip }
			item.color = rgb(inst.BackgroundColor3 or roblox.Color3.new(1, 1, 1))
			local corner = inst:FindFirstChildOfClass("UICorner")
			item.radius = if corner then corner.CornerRadius.Offset * mine else 0
			local stroke = inst:FindFirstChildOfClass("UIStroke")
			if stroke and stroke.Transparency < 1 then
				item.stroke = { color = rgb(stroke.Color), a = 1 - stroke.Transparency, w = stroke.Thickness * mine }
			end
			local fade = inst:FindFirstChildOfClass("UIGradient")
			if fade and fade.Transparency then
				item.fade = {}
				for _, key in fade.Transparency.Keypoints do
					table.insert(item.fade, { key.Time, 1 - key.Value })
				end
			end
			if inst.Text and inst.Text ~= "" then
				item.text = inst.Text
				item.size = (inst.TextSize or 14) * mine
				item.ink = rgb(inst.TextColor3)
				item.ta = 1 - (inst.TextTransparency or 0)
				item.alignX = if inst.TextXAlignment then inst.TextXAlignment.Name else "Center"
				item.alignY = if inst.TextYAlignment then inst.TextYAlignment.Name else "Center"
				item.wrap = inst.TextWrapped == true
				item.fit = inst.TextScaled == true
				item.outline = (inst.TextStrokeTransparency or 1) < 1
			end
			table.insert(list, item)
		end
		if inst.ClipsDescendants then
			clip = { x, y, x + w, y + h }
		end
		local children = {}
		for index, child in inst:GetChildren() do
			if child:IsA("GuiObject") then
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
	local guis = {}
	for _, gui in world.localPlayer:FindFirstChild("PlayerGui"):GetChildren() do
		if gui:IsA("ScreenGui") then
			table.insert(guis, gui)
		end
	end
	table.sort(guis, function(a, b)
		return a.DisplayOrder < b.DisplayOrder
	end)
	for _, gui in guis do
		local isWhole = gui.ScreenInsets == roblox.Enum.ScreenInsets.None
		local x = if isWhole then 0 else screen.side
		gui.AbsolutePosition = V2.new(x, 0)
		gui.AbsoluteSize = V2.new(screen.w - x * 2, screen.h - (if isWhole then 0 else screen.bottom))
		for _, child in gui:GetChildren() do
			walk(child, x, 0, gui.AbsoluteSize.X, gui.AbsoluteSize.Y, 1, nil, gui.Enabled ~= false)
		end
	end
	return list
end

-- One player's whole client, with the server and the other player beside it.
local function setup(screen, side, count)
	local world = Pretend.new(".")
	local services = world.services
	world.stubs["src/server/Hazards"] = { force = function() end }
	world.stubs["src/server/Props"] = { place = function() return false end }
	world.stubs["src/server/Ranks"] = { cleared = function() end }
	world.stubs["src/server/Upgrades"] = { has = function() return false end }
	world.stubs["src/server/WaterRoom"] = { CONSOLE = roblox.CFrame.new(-60, 0, 20) }
	world.stubs["src/client/Sounds"] = { play = function() end }
	world.stubs["src/client/DutyHud"] = {
		setList = function() end,
		size = function() return 1 end,
		place = function(away, _, view)
			return V2.new(math.clamp(view.X / 2 + away.X, 90, view.X - 90), math.clamp(view.Y / 2 + away.Y, 120, view.Y - 90))
		end,
	}
	world.stubs["src/client/PhaseHud"] = {
		origin = function() return V2.zero end,
		rect = function() return roblox.Rect.new(screen.w / 2 - 170, 4, screen.w / 2 + 170, 58) end,
	}
	services.ProximityPromptService = world.new("ProximityPromptService")
	services.Players.GetPlayerByUserId = function(_, id)
		for _, player in world.players do
			if player.UserId == id then
				return player
			end
		end
		return nil
	end
	services.UserInputService.PreferredInput = roblox.Enum.PreferredInput[if screen.isTouch then "Touch" else "KeyboardAndMouse"]
	local camera = world.new("Camera")
	camera.ViewportSize = V2.new(screen.w, screen.h)
	camera.CFrame = roblox.CFrame.new(0, 5, 0)
	camera.WorldToViewportPoint = function(_, at)
		return V3.new(screen.w / 2 + at.X * 9, screen.h / 2 - at.Z * 5, 10)
	end
	services.Workspace.CurrentCamera = camera

	local crew = {}
	for index = 1, count do
		crew[index] = world.addPlayer("P" .. index, index)
		crew[index].Character.Humanoid.Died = world.new("BindableEvent").Event
	end
	world.localPlayer = crew[math.min(side, count)]
	services.Players.LocalPlayer = world.localPlayer
	local round = world.new("Folder", "Round")
	for name, value in { Wins = 1, Losses = 0, State = "Assault" } do
		round:SetAttribute(name, value)
	end
	local room = world.new("Model", "CommandRoom")
	local Crisis = world.load("src/server/Crisis")
	Crisis.build(room, round)
	-- The host needs two things the pretend Roblox has not got.
	local env = table.clone(getfenv(world.load("src/client/ScreenKit").frame))
	env.Rect = roblox.Rect
	services.RunService.Heartbeat.Wait = function()
		return env.task.wait()
	end
	local function at(path)
		return setmetatable({ path = path }, { __index = function(_, key)
			return at(`{path}/{key}`)
		end })
	end
	env.script = { Parent = at("src/client") }
	env.require = function(what)
		return world.load(what.path)
	end
	local Hud = luau.load(fs.readFile("src/client/CrisisHud.luau"), { debugName = "CrisisHud", environment = env })()
	Hud.start(room, round)
	local s = { world = world, round = round, crew = crew, Crisis = Crisis, room = room, me = world.localPlayer }
	function s.start(level)
		Crisis.start({ level = level, gap = 1e6, atOnce = 0, onFail = function() end, onClear = function() end }, 1e6)
	end
	function s.run(seconds)
		for _ = 1, math.ceil(seconds / 0.1) do
			world.run(0.1, 1 / 30)
			Crisis.step()
			s.items = layOut(world, screen)
		end
	end
	function s.goTo(player, site)
		player.Character.HumanoidRootPart.Position = room.Consoles:FindFirstChild(site).Position + V3.new(0, 0, 2)
	end
	function s.ask(player, action, id, extra)
		round.RequestCrisis.OnServerEvent:Fire(player, action, id, extra)
	end
	function s.press(site)
		room.Consoles:FindFirstChild(site).CrisisPrompt.Triggered:Fire()
	end
	function s.find(name)
		for _, inst in world.localPlayer.PlayerGui:GetDescendants() do
			if inst.Name == name then
				return inst
			end
		end
		return nil
	end
	return s
end

-- Something worth looking at in each game.
local PLAYS = {
	RadarTwo = function(s, item)
		local Radar = require("../../src/shared/Cyber/RadarPuzzle")
		for index in item.duo.puzzle.flights do
			if Radar.isGhost(item.duo.puzzle, index) then
				s.ask(s.crew[1], "Lock", item.id, index)
				s.run(3)
				s.ask(s.crew[2] or s.crew[1], "Fire", item.id, index)
				s.run(0.8)
				return
			end
		end
	end,
	IsolateTwo = function(s, item)
		for index, link in item.duo.net.links do
			if link.half == 1 and link.gap == item.duo.net.gate then
				s.ask(s.crew[1], "Link", item.id, index)
				break
			end
		end
		s.run(8)
	end,
	OverrideTwo = function(s, item)
		local Rules = require("../../src/shared/Cyber/OverrideDuo")
		s.ask(s.crew[2] or s.crew[1], "Key", item.id, Rules.code(item.seed, item.level, 1)[1])
		s.run(0.4)
	end,
	DecryptTwo = function(s)
		s.run(0.5)
	end,
	BackupTwo = function(s, item)
		s.ask(s.crew[1], "Sign", item.id, item.duo.servers[1].answer)
		s.run(0.4)
	end,
	ValvesTwo = function(s, item)
		for _ = 1, 40 do
			s.ask(s.crew[1], "Wind", item.id, 0.1)
			s.run(0.1)
			if item.duo.wheels[2].mode == "Warn" then
				break
			end
		end
		s.run(0.3)
	end,
}

local problems = 0
local function complain(what)
	problems += 1
	print("  PROBLEM", what)
end

local function boxOf(inst)
	local at, size = inst.AbsolutePosition, inst.AbsoluteSize
	return { at.X, at.Y, at.X + size.X, at.Y + size.Y }
end
local function meets(a, b)
	return a[1] < b[3] - 0.5 and b[1] < a[3] - 0.5 and a[2] < b[4] - 0.5 and b[2] < a[4] - 0.5
end

local function inspect(s, screen, where)
	local gui = s.me.PlayerGui:FindFirstChild("CrisisPanel")
	if not gui then
		complain(`{where}: no panel`)
		return
	end
	local frame = gui:FindFirstChildOfClass("Frame")
	local boxes = { { "the panel", boxOf(frame) } }
	local calls = gui:FindFirstChild("Callouts")
	for _, button in if calls and calls.Visible then calls:GetChildren() else {} do
		table.insert(boxes, { button.Text, boxOf(button) })
	end
	if (#boxes == 1) ~= (#s.crew == 1) then
		complain(`{where}: callouts for nobody, or none for a partner`)
	end
	for index, box in boxes do
		local b = box[2]
		if b[1] < screen.side or b[2] < 0 or b[3] > screen.w - screen.side or b[4] > screen.h then
			complain(`{where}: {box[1]} is off the picture: {math.round(b[1])},{math.round(b[2])} to {math.round(b[3])},{math.round(b[4])}`)
		end
		for other = index + 1, #boxes do
			if meets(b, boxes[other][2]) then
				complain(`{where}: {box[1]} lies over {boxes[other][1]}`)
			end
		end
	end
	for _, row in s.me.PlayerGui.CrisisList:GetChildren()[1]:GetChildren() do
		if row.Visible and row:IsA("Frame") then
			for _, box in boxes do
				if meets(boxOf(row), box[2]) then
					complain(`{where}: the list lies under {box[1]}`)
				end
			end
		end
	end
end

local function save(name, screen, views)
	fs.writeFile(`{out}/{name}.json`, serde.encode("json", { w = screen.w, h = screen.h, fps = 1, frames = { views } }))
end

for _, screen in SCREENS do
	for _, kind in KINDS do
		if process.args[2] and process.args[2] ~= kind then
			continue
		end
		for _, count in { 2, 1 } do
			local views = {}
			for side = 1, 2 do
				local s = setup(screen, side, count)
				s.start(3)
				local item = s.Crisis.force(kind, 3)
				local sites = { item.site.name, item.partner.name }
				local mine = if count == 2 then side else 2 - (side % 2)
				-- With one player, both ends are tried in turn by the same one.
				s.goTo(s.me, sites[side])
				if count == 2 then
					s.goTo(s.crew[3 - mine], sites[3 - side])
					s.ask(s.crew[3 - mine], "Open", item.id)
				end
				s.run(0.5)
				s.press(sites[side])
				s.run(0.5)
				PLAYS[kind](s, item)
				if count == 2 and table.find(s.Crisis.peek(), item) then
					s.ask(s.crew[3 - mine], "Call", item.id, 1)
					s.run(0.3)
				end
				inspect(s, screen, `{kind} {screen.name} side {side} of {count}`)
				views[side] = s.items
			end
			save(`{screen.name}_{kind}_{if count == 2 then "pair" else "alone"}`, screen, views)
		end
	end
	-- Walking about: the list and the markers, then with somebody at one end.
	if not process.args[2] then
		local views = {}
		for step = 1, 2 do
			local s = setup(screen, 1, 2)
			s.start(3)
			local item = s.Crisis.force("RadarTwo", 3)
			s.Crisis.force("Splice", 3)
			s.Crisis.force("ValvesTwo", 3)
			if step == 2 then
				s.goTo(s.crew[2], item.site.name)
				s.ask(s.crew[2], "Open", item.id)
			end
			s.run(0.6)
			views[step] = s.items
		end
		save(`{screen.name}_markers`, screen, views)
	end
	print(screen.name, "done")
end

-- THE HOST'S OWN RULES --------------------------------------------------------

local function check(name, ok)
	if ok then
		print("  ok", name)
	else
		complain(name)
	end
end
local function lineAt(s, site)
	-- Markers are made by site, and only the list of consoles knows which.
	for _, inst in s.me.PlayerGui.CrisisMarkers:GetDescendants() do
		if inst.ClassName == "TextLabel" and inst.Text == site then
			return inst
		end
	end
	return nil
end
for _, kind in KINDS do
	local s = setup(SCREENS[1], 1, 2)
	s.start(1)
	local item = s.Crisis.force(kind, 1)
	s.run(0.3)
	check(`{kind}: the marker asks for two`, lineAt(s, "NEEDS TWO") ~= nil)
	s.goTo(s.crew[2], item.partner.name)
	s.ask(s.crew[2], "Open", item.id)
	s.run(0.4)
	check(`{kind}: then for one more, at this end`, lineAt(s, "NEEDS ONE MORE") ~= nil and lineAt(s, "SOMEONE IS ON IT") ~= nil)
	s.goTo(s.me, item.site.name)
	s.press(item.site.name)
	s.run(0.5)
	check(`{kind}: both are on it`, item.duo.manned[1] and item.duo.manned[2])
	-- The partner's game shuts down.
	s.world.services.Players.PlayerRemoving:Fire(s.crew[2])
	table.remove(s.world.players, 2)
	s.run(0.6)
	check(`{kind}: the panel stays, and says so`, s.find("Area") ~= nil and (function()
		for _, inst in s.me.PlayerGui.CrisisPanel:GetDescendants() do
			if inst.Text == "YOUR PARTNER LEFT. KEEP GOING" then
				return true
			end
		end
		return false
	end)())
	check(`{kind}: one end is empty`, item.duo.manned[1] and not item.duo.manned[2])
	-- Now this one dies.
	s.me.Character.Humanoid.Died:Fire()
	s.run(0.3)
	check(`{kind}: the panel closes on death`, s.me.PlayerGui:FindFirstChild("CrisisPanel") == nil and next(item.users) == nil)
	check(`{kind}: alone, the marker does not ask for two`, lineAt(s, "NEEDS TWO") == nil)
end
print(if problems == 0 then "no problems" else `{problems} problems`)
