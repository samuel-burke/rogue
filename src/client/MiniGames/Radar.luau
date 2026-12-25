--!strict
-- AVIATION. A round radar scope. Every flight's transponder puts its callsign
-- where it says it is. As the sweep passes, the radar's own beam shows a faint
-- return under each real plane. EON's drones fly under stolen callsigns: they have
-- no return under them, a lone return somewhere else, or hop further than any
-- plane could. Called out, a drone loses its callsign, a missile runs to it from
-- the base, and it falls.
--
-- They fight back, from the first level on:
--   it turns away as the missile comes (that is only for the eye)
--   it jams the scope just before one lands, and comes out of it in a real plane's
--     place: look again. Once, in the last sky
--   another takes a real plane's callsign every so often, whose return then stops
--   left alone, one drops its callsign and dives at the base. There it costs time
--     and the launcher is out for a moment, and another flies where it was
--   from the third level on, one shot down makes the next jam its own quarter
--
-- A shot at a real plane goes off beside it: it calls mayday, time is lost, and
-- the launcher is held.

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Kit = require(script.Parent.Parent.ScreenKit)
local RadarFx = require(script.Parent.RadarFx)
local Types = require(script.Parent.Types)
local Puzzle = require(ReplicatedStorage.Shared.Cyber.RadarPuzzle)

local W, H = 520, 270
local CX, CY, R = 260, 135, 128
local SCOPE = Color3.fromRGB(4, 22, 14)
local PHOSPHOR = Color3.fromRGB(80, 255, 140)
local DIM_GREEN = Color3.fromRGB(30, 110, 60)
local TAG_W, TAG_H = 78, 26
local TRAIL = { 0.35, 0.6, 0.75, 0.88 }
local ECHO_SIZE = 34
-- The interceptor: seconds from the launcher to the target, how far along the
-- drone shows itself, tries to get away or a real plane is hit, and how long the
-- bursts last.
local MISSILE_SECONDS = 0.4
local BARE_AT = 0.2
local DODGE_AT = 0.6
local CIVILIAN_AT = 0.8
local BURST_SECONDS = 0.5
local PUFF_SECONDS = 0.35
local NOTE_SECONDS = 1.6
local JINK = 9 -- how far to the side it turns away, in pixels
local DONE_SECONDS = 0.3 -- to see the last one fall
-- The launcher does nothing for so long after a real plane, or a drone, was hit by
-- it or came down on it.
local HOLD_CIVILIAN, HOLD_STRUCK = 1.6, 1.1
local TRAIL_DOTS = 4
local FLAME = Color3.fromRGB(255, 170, 70)

-- Small skies one after the other, drawn big. The sweep has just
-- been round when each one comes up, so there is nothing to wait for. Each level
-- adds one thing: a second sky, a second drone, drones that hop, then a third
-- drone in skies that fade fast.
type Tune = { skies: number, sky: Puzzle.Sky, sweep: number, echo: number }
local TUNES: { Tune } = {
	{ skies = 1, sky = { flights = 5, ghosts = 1, tricks = { "Silent" }, space = 0.62, sweeps = 8 }, sweep = 1.5, echo = 2.6 },
	{ skies = 2, sky = { flights = 5, ghosts = 1, tricks = { "Stray" }, space = 0.6, sweeps = 8 }, sweep = 1.5, echo = 2.3 },
	{ skies = 2, sky = { flights = 5, ghosts = 2, tricks = { "Silent", "Stray" }, space = 0.6, sweeps = 8 }, sweep = 1.4, echo = 2 },
	{ skies = 2, sky = { flights = 6, ghosts = 2, tricks = { "Jump", "Stray" }, space = 0.6, sweeps = 8 }, sweep = 1.3, echo = 1.7 },
	{ skies = 2, sky = { flights = 6, ghosts = 3, tricks = { "Jump", "Stray", "Silent" }, space = 0.6, sweeps = 8 }, sweep = 1.2, echo = 1.4 },
}
-- How EON fights, by level. It saves one drone from one shot, in the last sky,
-- and every so often takes another plane, once a sky.
local TAKE_EVERY = { 8, 7.5, 7, 8, 4 } -- seconds
local JAM_SECONDS = 0.45
local JAM_ROWS = 24
local FEWEST_REAL = 2 -- planes EON never takes
local LOOKS = 6 -- skies to choose from, for the one with the most room
local PRESS = 60 -- how near a thumb must come to a flight
-- One left alone for so long comes down on the base, and takes so long to do it.
local DIVE_AFTER = { 6.5, 7.5, 7.5, 8, 7.5 }
local DIVE_SECONDS = { 6, 5.5, 5, 4.5, 4 }
local DIVE_REACH = 0.93 -- how near the middle it waits for a missile that is on its way
local SECTOR_FROM = 3 -- the level
local SECTOR_SECONDS = 0.8
local SECTOR_ROWS = 12

type Blip = {
	flight: Puzzle.Flight,
	button: TextButton,
	marker: Frame,
	label: TextLabel,
	drone: Frame, -- what it is without its callsign
	isBare: boolean,
	isHurt: boolean, -- a real plane that was shot at
	dive: number?, -- seconds since it broke off for the base
	jink: number,
	echo: Frame?,
	sweep: number, -- how many sweeps it has had
	movedAt: number,
	glow: number,
	dropped: boolean,
	targeted: boolean, -- a missile is on its way to it
	flash: number,
	flashColor: Color3,
}

type Missile = {
	blip: Blip,
	index: number,
	isGhost: boolean,
	age: number,
	side: number, -- which way its path bends
	body: Frame,
	track: Frame,
	trail: { Frame },
	past: { { number } }, -- its last few spots, for the trail
	done: boolean,
}

-- A ring that grows and fades: the burst of a hit, or the puff of a miss.
type Burst = { ring: Frame, fill: Frame, age: number, seconds: number, from: number, to: number }

local function round(target: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = target
end

local function ring(parent: Instance, radius: number, transparency: number)
	local f = Kit.frame(parent, CX - radius, CY - radius, radius * 2, radius * 2, SCOPE, 1)
	round(f, radius)
	Kit.stroke(f, PHOSPHOR, transparency)
	f.ZIndex = 2
	return f
end

-- Where the sweep is, as a part of a turn, for a point on the screen. The
-- sweep starts straight up and goes clockwise.
local function turnAt(x: number, y: number): number
	local degrees = math.deg(math.atan2(y - CY, x - CX))
	return ((degrees + 90) % 360) / 360
end

local function crossed(before: number, now: number, at: number): boolean
	return math.floor(before - at) < math.floor(now - at)
end

-- The nearest any two flights ever come.
local function room(puzzle: Puzzle.Puzzle, sweeps: number): number
	local least = math.huge
	for k = 0, sweeps do
		for index, flight in puzzle.flights do
			local ax, ay = Puzzle.at(flight, k)
			for other = index + 1, #puzzle.flights do
				local bx, by = Puzzle.at(puzzle.flights[other], k)
				least = math.min(least, (ax - bx) ^ 2 + (ay - by) ^ 2)
			end
		end
	end
	return least
end

local function roomy(seed: number, tier: number, sky: Puzzle.Sky): Puzzle.Puzzle
	local best, bestRoom = Puzzle.generate(seed, tier, sky), 0
	bestRoom = room(best, sky.sweeps)
	for look = 2, LOOKS do
		local puzzle = Puzzle.generate(seed + look * 131, tier, sky)
		local around = room(puzzle, sky.sweeps)
		if around > bestRoom then
			best, bestRoom = puzzle, around
		end
	end
	return best
end

local function play(area: Frame, level: number, seed: number, api: Types.Api, round_: number, rounds: number): () -> ()
	local old = area:FindFirstChild("MiniGame")
	if old then
		old:Destroy()
	end
	local root = Kit.layer(area, W, H)
	root.Name = "MiniGame"

	local tier = math.clamp(math.floor(level), 1, 5)
	local tune = TUNES[tier]
	local puzzle = roomy(seed, tier, tune.sky)
	local lastSweep = tune.sky.sweeps
	local connections: { RBXScriptConnection } = {}
	local stopped, won = false, false
	local canDodge, canTake = round_ == rounds, true
	local takeIn = TAKE_EVERY[tier]
	local jam, alert, hold, red, sector = 0, 0, 0, 0, 0
	local diveIn = DIVE_AFTER[tier]
	local doneIn = DONE_SECONDS
	local hasTold = false
	local looks = Random.new(seed)
	local dropped: { [number]: boolean } = {}
	local blips: { Blip } = {}
	local turnSeconds = tune.sweep
	local echoSeconds = tune.echo
	-- Moving a highlight between moving tags takes longer than pointing.
	if api.isGamepad then
		turnSeconds *= 1.25
		echoSeconds *= 1.5
	end

	local function sound(name: string)
		if not stopped then
			api.sound(name)
		end
	end

	-- The scope: a dark disc, range rings and a cross.
	local disc = Kit.frame(root, CX - R, CY - R, R * 2, R * 2, SCOPE)
	round(disc, R)
	Kit.stroke(disc, PHOSPHOR, 0.2, 2)
	ring(root, R * 0.33, 0.8)
	ring(root, R * 0.66, 0.8)
	Kit.frame(root, CX - R, CY, R * 2, 1, DIM_GREEN, 0.5).ZIndex = 2
	Kit.frame(root, CX, CY - R, 1, R * 2, DIM_GREEN, 0.5).ZIndex = 2

	-- The sweep, with a fading trail behind it. A line through the middle that
	-- only shows on one side, so it turns about the centre.
	local beams: { Frame } = {}
	for index = 0, #TRAIL do
		local beam = Kit.frame(root, CX, CY, R * 2, if index == 0 then 3 else 2, PHOSPHOR, if index == 0 then 0 else TRAIL[index])
		beam.AnchorPoint = Vector2.new(0.5, 0.5)
		beam.ZIndex = 4
		local fade = Instance.new("UIGradient")
		fade.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.5, 1),
			NumberSequenceKeypoint.new(0.501, 0.6),
			NumberSequenceKeypoint.new(1, 0),
		})
		fade.Parent = beam
		beams[index + 1] = beam
	end

	-- The key, on the left.
	-- Drawn as they look: a plane has its return round it, a drone has not.
	for index, look in { { "PLANE", Kit.GREEN }, { "DRONE", Kit.RED } } do
		local y = index * 52 - 26
		if index == 1 then
			local glow = Kit.frame(root, 8, y - 17, 34, 34, PHOSPHOR, 0.35)
			round(glow, 17)
		end
		local mark = Kit.frame(root, 25, y, 15, 15, Kit.WHITE)
		mark.AnchorPoint = Vector2.new(0.5, 0.5)
		mark.Rotation = 45
		mark.ZIndex = 2
		Kit.text(root, 50, y - 14, 80, 28, 20, look[2] :: Color3).Text = look[1] :: string
	end
	local skyText = Kit.text(root, 404, 6, 112, 26, 20, Kit.WHITE)
	skyText.TextXAlignment = Enum.TextXAlignment.Right
	skyText.Text = if rounds > 1 then `SKY {round_} / {rounds}` else ""

	-- The count, on the right.
	local countTitle = Kit.text(root, 404, 206, 112, 18, 12, Kit.DIM)
	countTitle.TextXAlignment = Enum.TextXAlignment.Right
	countTitle.Text = "DRONES LEFT"
	local countText = Kit.text(root, 404, 222, 112, 44, 40, Kit.WHITE)
	countText.TextXAlignment = Enum.TextXAlignment.Right

	local function drawCount()
		local left = Puzzle.left(puzzle, dropped)
		if won then
			countTitle.Text = "SKY CLEAR"
			countText.Text = "0"
			countText.TextColor3 = Kit.GREEN
		else
			countText.Text = tostring(left)
		end
	end

	local function toScreen(x: number, y: number): (number, number)
		return CX + x * R, CY + y * R
	end

	-- Where a flight is on the screen right now.
	local function markAt(blip: Blip): (number, number)
		local x, y = Puzzle.at(blip.flight, blip.sweep)
		local dive = blip.dive
		if dive then
			local left = 1 - math.min((dive / DIVE_SECONDS[tier]) ^ 1.3, DIVE_REACH)
			x, y = x * left, y * left
		end
		local sx, sy = toScreen(x, y)
		if blip.jink > 0 then
			-- Across the missile's way.
			local dx, dy = sx - CX, sy - CY
			local far = math.max(math.sqrt(dx * dx + dy * dy), 1)
			local off = math.sin(blip.jink * 13) * JINK
			sx, sy = sx - dy / far * off, sy + dx / far * off
		end
		return sx, sy
	end

	-- A tag reads to the right of its mark, or to the left when it would
	-- cross the scope's right rim.
	local function place(blip: Blip)
		local x, y = markAt(blip)
		local rise = math.min(math.abs(y - CY) + TAG_H / 2, R)
		local rim = CX + math.sqrt(R * R - rise * rise)
		local flip = x > CX and x + TAG_W - 10 > rim
		blip.button.Position = UDim2.fromOffset(if flip then x - (TAG_W - 10) else x - 10, y - TAG_H / 2)
		blip.drone.Position = UDim2.fromOffset(if flip then TAG_W - 10 else 10, TAG_H / 2)
		blip.marker.Position = UDim2.fromOffset(if flip then TAG_W - 10 else 10, TAG_H / 2)
		blip.label.Position = UDim2.fromOffset(if flip then 0 else 18, 0)
		blip.label.TextXAlignment = if flip then Enum.TextXAlignment.Right else Enum.TextXAlignment.Left
	end

	-- Its callsign goes, and there is the drone. Or it has one again.
	local function setBare(blip: Blip, isBare: boolean)
		blip.isBare = isBare
		blip.marker.Visible = not isBare
		blip.drone.Visible = isBare
		blip.label.Text = if isBare then "DRONE" else ""
	end

	-- The launcher, in the middle of the scope.
	local launcher = Kit.frame(root, CX - 5, CY - 5, 10, 10, FLAME, 0.1)
	launcher.Rotation = 45
	launcher.ZIndex = 5
	Kit.stroke(launcher, Kit.WHITE, 0.3)

	local holdText = Kit.centered(root, CX - 60, CY + 10, 120, 20, 14, Kit.RED)
	holdText.Text = "LAUNCHER DOWN"
	holdText.TextStrokeTransparency = 0.3
	holdText.ZIndex = 9
	holdText.Visible = false
	-- The whole scope goes red for a moment: something has gone wrong.
	local alarm = Kit.frame(root, CX - R, CY - R, R * 2, R * 2, Kit.RED, 1)
	alarm.ZIndex = 9
	round(alarm, R)

	local missiles: { Missile } = {}
	local bursts: { Burst } = {}
	local wrecks = RadarFx.wrecks(root, 9)
	local notes: { { label: TextLabel, age: number } } = {}

	local function burst(x: number, y: number, color: Color3, from: number, to: number, seconds: number)
		local circle = Kit.frame(root, x, y, from, from, color, 1)
		circle.AnchorPoint = Vector2.new(0.5, 0.5)
		circle.ZIndex = 9
		round(circle, 999)
		Kit.stroke(circle, color, 0, 2)
		local fill = Kit.frame(root, x, y, from, from, color, 0.2)
		fill.AnchorPoint = Vector2.new(0.5, 0.5)
		fill.ZIndex = 9
		round(fill, 999)
		table.insert(bursts, { ring = circle, fill = fill, age = 0, seconds = seconds, from = from, to = to })
	end

	local function note(x: number, y: number, words: string, color: Color3)
		local label = Kit.centered(root, x - 60, y + 12, 120, 18, 14, color)
		label.Text = words
		label.TextStrokeTransparency = 0.3
		label.ZIndex = 9
		table.insert(notes, { label = label, age = 0 })
	end

	local function goRed(seconds: number)
		hold = seconds
		red = 1
	end

	-- One quarter of the scope, for those who know where the next one is.
	local sectorLayer = Kit.layer(root, W, H)
	sectorLayer.Name = "Sector"
	sectorLayer.ZIndex = 9
	sectorLayer.Visible = false
	local sectorSnow: { Frame } = {}
	for row = 1, SECTOR_ROWS do
		local bar = Kit.frame(sectorLayer, CX, CY, 1, 1, PHOSPHOR)
		bar.ZIndex = 9
		sectorSnow[row] = bar
	end
	local function jamSector()
		local next_: Blip? = nil
		for _, each in blips do
			if each.flight.isGhost and not each.dropped and not each.isBare then
				next_ = each
			end
		end
		if tier < SECTOR_FROM or not next_ then
			return
		end
		sector = SECTOR_SECONDS
		local x, y = markAt(next_)
		local tall = R / SECTOR_ROWS
		for row, bar in sectorSnow do
			local from = (row - 0.5) * tall
			local wide = math.sqrt(R * R - from * from)
			bar.Position = UDim2.fromOffset(if x < CX then CX - wide else CX, (if y < CY then CY - from else CY + from) - tall / 2)
			bar.Size = UDim2.fromOffset(wide, tall + 1)
		end
	end

	-- Puts the highlight on a flight still up, if it was on one that is not.
	local function handOn(gone: TextButton)
		if GuiService.SelectedObject ~= gone then
			return
		end
		GuiService.SelectedObject = nil
		for _, other in blips do
			if not other.dropped and not other.isHurt then
				GuiService.SelectedObject = other.button
				break
			end
		end
	end

	local function hit(blip: Blip, index: number)
		local x, y = markAt(blip)
		blip.dropped = true
		blip.dive = nil
		blip.jink = 0
		dropped[index] = true
		blip.button.Visible = false
		handOn(blip.button)
		burst(x, y, FLAME, 6, 46, BURST_SECONDS)
		wrecks.fall(x, y)
		sound("Splash")
		if Puzzle.left(puzzle, dropped) == 0 then
			won = true
		else
			jamSector()
		end
		drawCount()
		sound("Good")
	end

	-- The static, one bar for each row of the scope.
	local static = Kit.layer(root, W, H)
	static.Name = "Static"
	static.ZIndex = 11
	static.Visible = false
	local snow: { Frame } = {}
	for row = 1, JAM_ROWS do
		local tall = R * 2 / JAM_ROWS
		local y = -R + (row - 0.5) * tall
		local wide = math.sqrt(R * R - y * y)
		local bar = Kit.frame(static, CX - wide, CY + y - tall / 2, wide * 2, tall + 1, PHOSPHOR)
		bar.ZIndex = 11
		snow[row] = bar
	end
	local jamText = Kit.centered(static, CX - 90, CY - 20, 180, 40, 30, Kit.RED)
	jamText.Text = "JAMMED"
	jamText.ZIndex = 12

	-- EON saves a drone: static, and it trades places with a real plane. The
	-- returns are gone with it, so it takes a sweep to see who is who again.
	local function dodge(blip: Blip): boolean
		local real: { Blip } = {}
		for _, other in blips do
			if not other.flight.isGhost and not other.dropped and not other.targeted and not other.isHurt then
				table.insert(real, other)
			end
		end
		if not canDodge or #real == 0 or blip.dive then
			return false
		end
		canDodge = false
		local other = real[looks:NextInteger(1, #real)]
		local a, b = blip.flight, other.flight
		local ax, ay = Puzzle.at(a, blip.sweep)
		-- Its tricks were laid out for where it was, so from here it is a silent one.
		a.trick = "Silent"
		a.x, a.y = Puzzle.at(b, other.sweep)
		b.x, b.y = ax, ay
		a.vx, a.vy, b.vx, b.vy = b.vx, b.vy, a.vx, a.vy
		-- Both paths count from here on.
		a.x -= a.vx * blip.sweep
		a.y -= a.vy * blip.sweep
		b.x -= b.vx * other.sweep
		b.y -= b.vy * other.sweep
		blip.targeted = false
		blip.jink = 0
		setBare(blip, false)
		diveIn = math.max(diveIn, turnSeconds * 2)
		place(blip)
		place(other)
		for _, each in blips do
			each.glow = 0
		end
		jam = JAM_SECONDS
		static.Visible = true
		sound("Bad")
		return true
	end

	-- Another has a real plane's callsign. The return under it stops, and that is all
	-- there is to see, apart from the count.
	local function take()
		local real: { Blip } = {}
		for _, each in blips do
			if not each.flight.isGhost and not each.targeted and not each.isHurt then
				table.insert(real, each)
			end
		end
		if #real <= FEWEST_REAL then
			return
		end
		canTake = false
		local flight = real[looks:NextInteger(1, #real)].flight
		flight.isGhost = true
		flight.trick = "Silent"
		alert = 1
		drawCount()
		sound("Tick")
	end

	-- It goes off beside a real plane, which has to come down where it can.
	local function shootCivilian(missile: Missile, x: number, y: number)
		local blip = missile.blip
		blip.targeted = false
		blip.isHurt = true
		blip.flash = 1
		blip.flashColor = Kit.RED
		handOn(blip.button)
		burst(x, y, Kit.AMBER, 6, 34, BURST_SECONDS)
		local tx, ty = markAt(blip)
		note(tx, ty, "CIVILIAN: MAYDAY", Kit.AMBER)
		goRed(HOLD_CIVILIAN)
		sound("Splash")
		sound("Bad")
		if not stopped then
			api.slip()
		end
	end

	-- One has had enough of waiting.
	local function breakOff()
		for _, blip in blips do
			if blip.flight.isGhost and not blip.dropped and not blip.targeted then
				blip.dive = 0
				setBare(blip, true)
				sound("Tick")
				return
			end
		end
	end

	local function isDiving(): boolean
		for _, blip in blips do
			if blip.dive then
				return true
			end
		end
		return false
	end

	-- It is down on the base, and the next one is already where it was.
	local function strike(blip: Blip)
		blip.dive = nil
		setBare(blip, false)
		place(blip)
		diveIn = DIVE_AFTER[tier]
		burst(CX, CY, FLAME, 10, 90, BURST_SECONDS)
		goRed(HOLD_STRUCK)
		sound("Splash")
		sound("Bad")
		if not stopped then
			api.slip()
		end
	end

	local function drop(blip: Blip, index: number)
		if stopped or won or jam > 0 or blip.dropped or blip.targeted or blip.isHurt then
			return
		elseif hold > 0 then
			sound("Tick")
			return
		end
		blip.targeted = true
		sound("Launch")
		local body = Kit.frame(root, CX, CY, 5, 5, Kit.WHITE)
		body.AnchorPoint = Vector2.new(0.5, 0.5)
		body.ZIndex = 8
		round(body, 3)
		local trail = {}
		for dot = 1, TRAIL_DOTS do
			local f = Kit.frame(root, CX, CY, 4, 4, FLAME, 0.2 + dot * 0.18)
			f.AnchorPoint = Vector2.new(0.5, 0.5)
			f.ZIndex = 7
			round(f, 2)
			trail[dot] = f
		end
		table.insert(missiles, {
			blip = blip,
			index = index,
			isGhost = Puzzle.isGhost(puzzle, index),
			age = 0,
			side = if #missiles % 2 == 0 then 1 else -1,
			body = body,
			track = RadarFx.track(root, 6),
			trail = trail,
			past = {},
			done = false,
		})
	end

	local function fly(dt: number)
		for _, missile in missiles do
			if missile.done then
				continue
			end
			missile.age += dt
			local progress = math.clamp(missile.age / MISSILE_SECONDS, 0, 1)
			-- Slow off the rail, then fast. It homes on where the tag is now.
			local eased = progress ^ 1.4
			local blip = missile.blip
			if missile.isGhost and progress >= BARE_AT then
				if not blip.isBare then
					setBare(blip, true)
				end
				blip.jink += dt
				place(blip)
			end
			local tx, ty = markAt(blip)
			local dx, dy = tx - CX, ty - CY
			local length = math.max(math.sqrt(dx * dx + dy * dy), 1)
			local bend = math.sin(math.pi * eased) * math.min(18, length * 0.25) * missile.side
			local x = CX + dx * eased - dy / length * bend
			local y = CY + dy * eased + dx / length * bend
			missile.body.Position = UDim2.fromOffset(x, y)
			RadarFx.stretch(missile.track, CX, CY, x, y)
			table.insert(missile.past, 1, { x, y })
			if #missile.past > TRAIL_DOTS * 2 then
				table.remove(missile.past)
			end
			for dot, f in missile.trail do
				local spot = missile.past[dot * 2] or missile.past[#missile.past]
				f.Position = UDim2.fromOffset(spot[1], spot[2])
			end
			local isOver = false
			if not missile.isGhost and progress >= CIVILIAN_AT then
				shootCivilian(missile, x, y)
				isOver = true
			elseif missile.isGhost and progress >= DODGE_AT and dodge(blip) then
				burst(x, y, Kit.DIM, 4, 16, PUFF_SECONDS)
				isOver = true
			elseif progress >= 1 then
				if not blip.dropped then
					hit(blip, missile.index)
				end
				isOver = true
			end
			if isOver then
				missile.done = true
				missile.body:Destroy()
				missile.track:Destroy()
				for _, f in missile.trail do
					f:Destroy()
				end
			end
		end
		for index = #missiles, 1, -1 do
			if missiles[index].done then
				table.remove(missiles, index)
			end
		end
		for index = #bursts, 1, -1 do
			local b = bursts[index]
			b.age += dt
			local t = math.clamp(b.age / b.seconds, 0, 1)
			local size = b.from + (b.to - b.from) * (1 - (1 - t) ^ 2)
			b.ring.Size = UDim2.fromOffset(size, size)
			b.fill.Size = UDim2.fromOffset(size * 0.7, size * 0.7)
			local stroke = b.ring:FindFirstChildOfClass("UIStroke")
			if stroke then
				stroke.Transparency = t
			end
			b.fill.BackgroundTransparency = 0.2 + 0.8 * math.min(1, t * 1.6)
			if t >= 1 then
				b.ring:Destroy()
				b.fill:Destroy()
				table.remove(bursts, index)
			end
		end
		for index = #notes, 1, -1 do
			local one = notes[index]
			one.age += dt
			one.label.TextTransparency = math.clamp((one.age - NOTE_SECONDS * 0.6) / (NOTE_SECONDS * 0.4), 0, 1)
			if one.age >= NOTE_SECONDS then
				one.label:Destroy()
				table.remove(notes, index)
			end
		end
	end

	for index, flight in puzzle.flights do
		local echo: Frame? = nil
		if Puzzle.echo(flight, 0) then
			local e = Kit.frame(root, 0, 0, 16, 16, PHOSPHOR, 1)
			e.AnchorPoint = Vector2.new(0.5, 0.5)
			e.ZIndex = 3
			round(e, 20)
			echo = e
		end

		local button = Instance.new("TextButton")
		button.Name = flight.callsign
		button.Size = UDim2.fromOffset(TAG_W, TAG_H)
		button.BackgroundColor3 = SCOPE
		button.BackgroundTransparency = 1
		button.BorderSizePixel = 0
		button.AutoButtonColor = false
		button.Text = ""
		button.ZIndex = 6
		button.Parent = root
		local marker = Kit.frame(button, 10, TAG_H / 2, 9, 9, Kit.WHITE)
		marker.AnchorPoint = Vector2.new(0.5, 0.5)
		marker.Rotation = 45
		marker.ZIndex = 7
		local label = Kit.text(button, 18, 0, TAG_W - 18, TAG_H, 14, Kit.WHITE)
		label.TextWrapped = false
		label.ZIndex = 7
		label.Text = ""
		-- On a phone the mark is what counts, and a name only covers others.
		marker.Size = UDim2.fromOffset(15, 15)
		label.TextStrokeTransparency = 0.4
		local drone = RadarFx.drone(button, 17, 8)
		drone.Visible = false

		local blip: Blip = {
			flight = flight,
			button = button,
			marker = marker,
			label = label,
			drone = drone,
			isBare = false,
			isHurt = false,
			dive = nil,
			jink = 0,
			echo = echo,
			sweep = 0,
			movedAt = -1,
			glow = 0,
			dropped = false,
			targeted = false,
			flash = 0,
			flashColor = Kit.AMBER,
		}
		blips[index] = blip
		place(blip)
		if echo then
			-- The sweep has just been over it.
			local ex, ey = Puzzle.echo(flight, 0)
			local sx, sy = toScreen(ex :: number, ey :: number)
			echo.Position = UDim2.fromOffset(sx, sy)
			blip.glow = 1
		end
		table.insert(connections, button.Activated:Connect(function(input: InputObject)
			local kind = input and input.UserInputType
			-- Fingers and mice go through the sheet on top.
			if kind ~= Enum.UserInputType.MouseButton1 and kind ~= Enum.UserInputType.Touch then
				drop(blip, index)
			end
		end))
	end

	-- A thumb takes the flight nearest to it, so it needs no aim.
	local sheet = Instance.new("TextButton")
	sheet.Name = "Sheet"
	sheet.Position = UDim2.fromOffset(CX - R - 10, 0)
	sheet.Size = UDim2.fromOffset(R * 2 + 20, H)
	sheet.BackgroundTransparency = 1
	sheet.BorderSizePixel = 0
	sheet.AutoButtonColor = false
	sheet.Selectable = false
	sheet.Text = ""
	sheet.ZIndex = 10
	sheet.Parent = root
	table.insert(connections, sheet.InputBegan:Connect(function(input: InputObject)
		local kind = input.UserInputType
		if kind ~= Enum.UserInputType.MouseButton1 and kind ~= Enum.UserInputType.Touch then
			return
		end
		local scale = math.max(root.AbsoluteSize.X / W, 0.01)
		local x = (input.Position.X - root.AbsolutePosition.X) / scale
		local y = (input.Position.Y - root.AbsolutePosition.Y) / scale
		local best, bestGap = 0, PRESS
		for index, blip in blips do
			local bx, by = markAt(blip)
			local gap = math.sqrt((bx - x) ^ 2 + (by - y) ^ 2)
			-- One on its way down is what a thumb near it means.
			if blip.dive then
				gap *= 0.6
			end
			if not blip.dropped and not blip.isHurt and gap < bestGap then
				best, bestGap = index, gap
			end
		end
		if best > 0 then
			drop(blips[best], best)
		end
	end))

	local turns = 0
	local function draw(blip: Blip, dt: number)
		blip.flash = math.max(0, blip.flash - dt * 2.5)
		blip.glow = math.max(0, blip.glow - dt / echoSeconds)
		local echo = blip.echo
		if echo then
			echo.BackgroundTransparency = 1 - 0.8 * blip.glow ^ 1.5
			echo.Size = UDim2.fromOffset(ECHO_SIZE + 6 * blip.glow, ECHO_SIZE + 6 * blip.glow)
		end
		local ink = if blip.isBare then Kit.RED elseif blip.isHurt then Kit.AMBER else Kit.WHITE
		blip.label.TextColor3 = ink:Lerp(blip.flashColor, blip.flash)
		blip.marker.BackgroundColor3 = ink:Lerp(blip.flashColor, blip.flash)
	end

	table.insert(connections, RunService.RenderStepped:Connect(function(delta: number)
		local dt = math.min(delta, 0.1)
		local before = turns
		turns += dt / turnSeconds
		hold = math.max(0, hold - dt)
		holdText.Visible = hold > 0
		launcher.BackgroundColor3 = if hold > 0 then Kit.RED else FLAME
		red = math.max(0, red - dt * 1.6)
		alarm.BackgroundTransparency = 1 - 0.45 * red
		sector = math.max(0, sector - dt)
		sectorLayer.Visible = sector > 0 and not won
		if sectorLayer.Visible then
			for _, bar in sectorSnow do
				bar.BackgroundColor3 = SCOPE:Lerp(PHOSPHOR, looks:NextNumber() ^ 2)
			end
		end
		if won and not hasTold then
			doneIn -= dt
			if doneIn <= 0 then
				hasTold = true
				api.win()
				return
			end
		end
		if jam > 0 then
			jam -= dt
			static.Visible = jam > 0
			for _, bar in snow do
				bar.BackgroundColor3 = SCOPE:Lerp(PHOSPHOR, looks:NextNumber() ^ 2)
			end
		elseif not won then
			takeIn -= dt
			if canTake and takeIn <= 0 then
				takeIn = TAKE_EVERY[tier]
				take()
			end
			if not isDiving() then
				diveIn -= dt
				if diveIn <= 0 then
					diveIn = DIVE_AFTER[tier]
					breakOff()
				end
			end
		end
		if alert > 0 then
			alert = math.max(0, alert - dt * 1.2)
			if not won then
				countText.TextColor3 = Kit.WHITE:Lerp(Kit.RED, alert)
			end
		end
		for index, beam in beams do
			beam.Rotation = -90 + (turns % 1) * 360 - (index - 1) * 4
		end

		for _, blip in blips do
			local dive = blip.dive
			if dive and jam <= 0 then
				blip.dive = dive + dt
				if dive >= DIVE_SECONDS[tier] and not blip.targeted then
					strike(blip)
				else
					place(blip)
				end
			elseif not blip.dropped and not blip.isBare then
				-- The transponder's new spot comes in as the sweep goes over it.
				local x, y = toScreen(Puzzle.at(blip.flight, blip.sweep))
				if crossed(before, turns, turnAt(x, y)) and turns - blip.movedAt >= 0.5 then
					blip.movedAt = turns
					blip.sweep = math.min(blip.sweep + 1, lastSweep)
					place(blip)
				end
				-- And the radar's own return, wherever it really is.
				local echo = blip.echo
				local ex, ey = Puzzle.echo(blip.flight, blip.sweep)
				if echo and ex and ey then
					local sx, sy = toScreen(ex, ey)
					if crossed(before, turns, turnAt(sx, sy)) then
						echo.Position = UDim2.fromOffset(sx, sy)
						blip.glow = 1
					end
				end
			end
			draw(blip, dt)
		end
		fly(dt)
		wrecks.step(dt)
	end))

	drawCount()
	if api.isGamepad then
		GuiService.SelectedObject = blips[1].button
	end

	-- The last picture stays up; whoever owns the area clears it.
	return function()
		if stopped then
			return
		end
		stopped = true
		for _, connection in connections do
			connection:Disconnect()
		end
		table.clear(connections)
		local selected = GuiService.SelectedObject
		if selected and selected:IsDescendantOf(root) then
			GuiService.SelectedObject = nil
		end
	end
end

local function start(area: Frame, level: number, seed: number, api: Types.Api): () -> ()
	return Types.inRounds(play, TUNES[math.clamp(math.floor(level), 1, 5)].skies, area, level, seed, api)
end

local Radar: Types.Game = {
	goal = "EON's drones, under stolen callsigns",
	start = start,
}

return Radar
