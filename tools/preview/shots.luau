--!nocheck
-- Draws the two-player mini games from their real code, without Studio. It
-- runs each panel in a pretend Roblox (tests_pure/support/roblox.luau), plays a
-- short scene through the real rules, and writes what is on both screens as
-- JSON. draw.py turns that into pictures:
--
--   lune run tools/preview/shots <out folder> [scene]
--   python3 tools/preview/draw.py <out folder>
--
-- Fonts and glows are close, not exact.

local fs = require("@lune/fs")
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")
local Pretend = require("../../tests_pure/support/roblox")

local out = process.args[1] or "/tmp/preview"
local FPS = 10

local function rgb(color)
	return { math.round(color.R * 255), math.round(color.G * 255), math.round(color.B * 255) }
end

-- Everything visible in a frame, back to front.
local function flatten(top)
	local list = {}
	local function walk(inst, x, y, w, h, clip)
		local isGui = inst:IsA("GuiObject")
		if isGui then
			if inst.Visible == false then
				return
			end
			local size, position, anchor = inst.Size, inst.Position, inst.AnchorPoint
			local iw = size.X.Scale * w + size.X.Offset
			local ih = size.Y.Scale * h + size.Y.Offset
			local ix = x + (if position then position.X.Scale * w + position.X.Offset else 0) - (if anchor then anchor.X * iw else 0)
			local iy = y + (if position then position.Y.Scale * h + position.Y.Offset else 0) - (if anchor then anchor.Y * ih else 0)
			x, y, w, h = ix, iy, iw, ih
			local item = { x = x, y = y, w = w, h = h, rot = inst.Rotation or 0, a = 1 - (inst.BackgroundTransparency or 0), clip = clip }
			item.color = rgb(inst.BackgroundColor3 or roblox.Color3.new(1, 1, 1))
			local corner = inst:FindFirstChildOfClass("UICorner")
			item.radius = if corner then corner.CornerRadius.Offset else 0
			local stroke = inst:FindFirstChildOfClass("UIStroke")
			if stroke and stroke.Transparency < 1 then
				item.stroke = { color = rgb(stroke.Color), a = 1 - stroke.Transparency, w = stroke.Thickness }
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
				item.size = inst.TextSize or 14
				item.ink = rgb(inst.TextColor3)
				item.ta = 1 - (inst.TextTransparency or 0)
				item.alignX = if inst.TextXAlignment then inst.TextXAlignment.Name else "Center"
				item.alignY = if inst.TextYAlignment then inst.TextYAlignment.Name else "Center"
				item.wrap = inst.TextWrapped == true
				item.fit = inst.TextScaled == true
				item.outline = (inst.TextStrokeTransparency or 1) < 1
			end
			table.insert(list, item)
			if inst.ClipsDescendants then
				clip = { x, y, x + w, y + h }
			end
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
			walk(pair[1], x, y, w, h, clip)
		end
	end
	walk(top, 0, 0, 548, 400, nil)
	return list
end

-- A two-player game on both its screens, played by the real rules.
local function scene(name, kind, rulesPath, seed, level, title, sites, seconds, isPair, play)
	local world = Pretend.new(".")
	world.localPlayer = world.addPlayer("P1", 1)
	world.services.Players.LocalPlayer = world.localPlayer
	local Kit = world.load("src/client/ScreenKit")
	local Rules = world.load(rulesPath)
	local Panel = world.load(`src/client/MiniGames/{kind}`)
	local game_ = Rules.new(seed, level, world.clock)
	local limit = 41
	local endsAt = world.clock + limit
	local screens = {}
	for side = 1, 2 do
		local frame = Kit.frame(world.new("ScreenGui"), 0, 0, 548, 350, Kit.BACK, 0)
		Kit.stroke(frame, Kit.CYAN, 0.3)
		local bar = Kit.frame(frame, 0, 0, 548, 44, Kit.AMBER)
		Kit.text(bar, 14, 0, 340, 44, 22, Kit.INK).Text = `{title}  {sites[side]}`
		local time = Kit.text(bar, 372, 0, 90, 44, 26, Kit.INK)
		time.TextXAlignment = roblox.Enum.TextXAlignment.Right
		local leave = Kit.button(bar, 472, 0, 76, 44, 16, function() end)
		leave.BackgroundColor3 = Kit.INK
		leave.Text = "Q  EXIT"
		Kit.centered(frame, 14, 45, 520, 24, 18, if isPair then Kit.GREEN else Kit.WHITE).Text = `{sites[side]}  +  {sites[3 - side]}`
		local area = Kit.frame(frame, 14, 70, 520, 270, Kit.BACK, 1)
		local view = Panel.start(area, side, {
			send = function() end,
			shake = function() end,
			sound = function() end,
			isGamepad = false,
		})
		screens[side] = { frame = frame, time = time, view = view }
	end
	local function share()
		for _, screen in screens do
			-- Through JSON, as in the game.
			screen.view.draw(serde.decode("json", serde.encode("json", Rules.share(game_))))
		end
	end
	Rules.step(game_, world.clock, true, isPair)
	share()
	local frames = {}
	local acts = play(game_, world, Rules)
	local from = world.clock
	for at = 1, seconds * FPS do
		for index, act in acts do
			if not act.done and world.clock - from >= act.at then
				act.done = true
				acts[index].fn(world.clock)
				share()
			end
		end
		if Rules.step(game_, world.clock, true, isPair) then
			share()
		end
		endsAt -= game_.cost
		game_.cost = 0
		world.run(1 / FPS)
		for _, screen in screens do
			screen.time.Text = tostring(math.ceil(endsAt - world.clock))
		end
		table.insert(frames, { flatten(screens[1].frame), flatten(screens[2].frame) })
	end
	fs.writeFile(`{out}/{name}.json`, serde.encode("json", { w = 548, h = 350, fps = FPS, frames = frames }))
	print(name, #frames, "frames")
end

local Radar = require("../../src/shared/Cyber/RadarPuzzle")

local function radarPlay(game_, _, Rules)
	local ghosts, real = {}, 0
	for index in game_.puzzle.flights do
		if Radar.isGhost(game_.puzzle, index) then
			table.insert(ghosts, index)
		else
			real = index
		end
	end
	local function act(at, side, what, index)
		return { at = at, fn = function(clock)
			Rules.act(game_, side, what, index, clock)
		end }
	end
	return {
		act(2.5, 1, "Lock", ghosts[1]),
		act(4, 2, "Fire", ghosts[1]),
		act(6.5, 1, "Lock", real),
		act(7.3, 2, "Fire", real),
		act(9.5, 1, "Lock", ghosts[2]),
		act(14, 2, "Fire", ghosts[2]),
	}
end

local function wormPlay(game_, _, Rules)
	local net = game_.net
	local function thin(half, isGate)
		for gap = 2, net.cols do
			local found = {}
			for index, link in net.links do
				if link.half == half and link.gap == gap then
					table.insert(found, index)
				end
			end
			if #found == 1 and (gap == net.gate) == isGate then
				return found[1]
			end
		end
		return nil
	end
	local function act(at, side, index)
		return { at = at, fn = function(clock)
			Rules.act(game_, side, "Link", index, clock)
		end }
	end
	local wrong = thin(1, false) or thin(1, true)
	return {
		act(4, 1, wrong), -- a decoy
		act(8, 1, wrong), -- mended
		act(10, 2, thin(2, true)),
		act(13, 1, thin(1, true)),
	}
end

local SCENES = {
	radartwo_play = function(name)
		scene(name, "RadarTwo", "src/shared/Cyber/RadarDuo", 5, 3, "GHOST FLIGHTS", { "AVIATION", "FUSES" }, 16, true, radarPlay)
	end,
	radartwo_hard = function(name)
		scene(name, "RadarTwo", "src/shared/Cyber/RadarDuo", 21, 5, "GHOST FLIGHTS", { "AVIATION", "COOLANT" }, 8, true, radarPlay)
	end,
	isolatetwo_play = function(name)
		scene(name, "IsolateTwo", "src/shared/Cyber/IsolateDuo", 8, 3, "WORM", { "RELAY", "AIR" }, 14, true, wormPlay)
	end,
	isolatetwo_hard = function(name)
		scene(name, "IsolateTwo", "src/shared/Cyber/IsolateDuo", 31, 5, "WORM", { "DOORS", "COOLANT" }, 9, true, wormPlay)
	end,
	radartwo_alone = function(name)
		scene(name, "RadarTwo", "src/shared/Cyber/RadarDuo", 5, 2, "GHOST FLIGHTS", { "AVIATION", "FUSES" }, 5, false, radarPlay)
	end,
	isolatetwo_alone = function(name)
		scene(name, "IsolateTwo", "src/shared/Cyber/IsolateDuo", 8, 2, "WORM", { "RELAY", "AIR" }, 5, false, wormPlay)
	end,
}
for name, run in SCENES do
	if not process.args[2] or process.args[2] == name then
		run(name)
	end
end
