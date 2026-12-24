--!strict
-- AVIATION. A round radar scope. Every flight's transponder puts its callsign
-- where it says it is. As the sweep passes, the radar's own beam shows a faint
-- return under each real plane. EON's ghosts have no return under them, a lone
-- return somewhere else, or hop further than any plane could. Drop the ghosts.
--
-- EON fights back. It jams the scope just before a missile lands, and the ghost
-- comes out of it in a real plane's place: look again. And it takes over another
-- plane every so often, whose return then stops. So a slow hand gets more to do.

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Kit = require(script.Parent.Parent.ScreenKit)
local Types = require(script.Parent.Types)
local Puzzle = require(ReplicatedStorage.Shared.Cyber.RadarPuzzle)

local W, H = 520, 270
local CX, CY, R = 260, 135, 128
local SCOPE = Color3.fromRGB(4, 22, 14)
local PHOSPHOR = Color3.fromRGB(80, 255, 140)
local DIM_GREEN = Color3.fromRGB(30, 110, 60)
local TAG_W, TAG_H = 78, 26
-- Seconds for one turn of the sweep, and for a return to fade, by level.
local SWEEP_SECONDS = { 3.0, 2.8, 2.6, 2.3, 2.0 }
local ECHO_SECONDS = { 2.6, 2.3, 1.9, 1.5, 1.2 }
local TRAIL = { 0.35, 0.6, 0.75, 0.88 }
local DROP_SECONDS = 0.6
-- The interceptor: seconds from the launcher to the target, how far along a
-- shot at a real plane is called off, and how long the bursts last.
local MISSILE_SECONDS = 0.55
local ABORT_AT = 0.6
local BURST_SECONDS = 0.5
local PUFF_SECONDS = 0.35
local ABORT_NOTE_SECONDS = 1.1
local TRAIL_DOTS = 4
local FLAME = Color3.fromRGB(255, 170, 70)

-- A hunting day: small skies one after the other, drawn big. The sweep has just
-- been round when each one comes up, so there is nothing to wait for. Each level
-- adds one thing: a second sky, a second ghost, ghosts that hop, then a third
-- ghost in skies that fade fast.
type Short = { skies: number, sky: Puzzle.Sky, sweep: number, echo: number }
-- How EON fights, by level. `dodges`: how many shots it saves a ghost from, in
-- the whole alarm. `every`: seconds until it takes another plane, `most` a sky.
type Fight = { dodges: { number }, every: { number }, most: { number } }
local FIGHT: Fight = { dodges = { 1, 1, 2, 2, 3 }, every = { 14, 12, 10, 9, 8 }, most = { 1, 1, 1, 2, 2 } }
local FIGHT_SHORT: Fight = { dodges = { 1, 1, 1, 1, 1 }, every = { 8, 7.5, 7, 8, 4 }, most = { 1, 1, 1, 1, 1 } }
local JAM_SECONDS = 0.45
local JAM_ROWS = 24
local FEWEST_REAL = 2 -- planes EON never takes
local SHORT: { Short } = {
	{ skies = 1, sky = { flights = 5, ghosts = 1, tricks = { "Silent" }, space = 0.62, sweeps = 8 }, sweep = 1.5, echo = 2.6 },
	{ skies = 2, sky = { flights = 5, ghosts = 1, tricks = { "Stray" }, space = 0.6, sweeps = 8 }, sweep = 1.5, echo = 2.3 },
	{ skies = 2, sky = { flights = 5, ghosts = 2, tricks = { "Silent", "Stray" }, space = 0.6, sweeps = 8 }, sweep = 1.4, echo = 2 },
	{ skies = 2, sky = { flights = 6, ghosts = 2, tricks = { "Jump", "Stray" }, space = 0.6, sweeps = 8 }, sweep = 1.3, echo = 1.7 },
	{ skies = 2, sky = { flights = 6, ghosts = 3, tricks = { "Jump", "Stray", "Silent" }, space = 0.6, sweeps = 8 }, sweep = 1.2, echo = 1.4 },
}
local LOOKS = 6 -- skies to choose from, for the one with the most room
local SHORT_MISSILE = 0.3
local PRESS = 60 -- how near a thumb must come to a flight
local HINT_AFTER = 8

type Blip = {
	flight: Puzzle.Flight,
	button: TextButton,
	marker: Frame,
	label: TextLabel,
	strike: Frame,
	echo: Frame?,
	sweep: number, -- how many sweeps it has had
	movedAt: number,
	glow: number,
	dropped: boolean,
	targeted: boolean, -- a missile is on its way to it
	dropAge: number,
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
	trail: { Frame },
	past: { { number } }, -- its last few spots, for the trail
	done: boolean,
}

-- A ring that grows and fades: the burst of a hit, or the puff of a recall.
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
	local short = if api.isShort then SHORT[tier] else nil
	local puzzle = if short then roomy(seed, tier, short.sky) else Puzzle.generate(seed, tier)
	local lastSweep = if short then short.sky.sweeps else Puzzle.MAX_SWEEP
	local missileSeconds = if short then SHORT_MISSILE else MISSILE_SECONDS
	local echoSize = if short then 34 else 12
	local connections: { RBXScriptConnection } = {}
	local stopped, won = false, false
	local fight = if short then FIGHT_SHORT else FIGHT
	-- The last skies are the ones it fights over, or the only one.
	local dodgesLeft = if rounds == 1 then fight.dodges[tier] elseif rounds - round_ < fight.dodges[tier] then 1 else 0
	local takesLeft, takeIn = fight.most[tier], fight.every[tier]
	local jam, alert = 0, 0
	local looks = Random.new(seed)
	local dropped: { [number]: boolean } = {}
	local blips: { Blip } = {}
	local turnSeconds = if short then short.sweep else SWEEP_SECONDS[tier]
	local echoSeconds = if short then short.echo else ECHO_SECONDS[tier]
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
	if short then
		-- Drawn as they look: a plane has its return round it, a ghost has not.
		for index, look in { { "PLANE", Kit.GREEN }, { "GHOST", Kit.RED } } do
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
	else
		local keyMark = Kit.frame(root, 14, 26, 9, 9, Kit.WHITE)
		keyMark.AnchorPoint = Vector2.new(0.5, 0.5)
		keyMark.Rotation = 45
		local keyText = Kit.text(root, 26, 12, 150, 30, 12, Kit.WHITE)
		keyText.Text = "WHERE IT SAYS IT IS"
		local keyEcho = Kit.frame(root, 7, 60, 14, 14, PHOSPHOR, 0.2)
		round(keyEcho, 7)
		local echoText = Kit.text(root, 26, 52, 150, 30, 12, PHOSPHOR)
		echoText.Text = "WHAT RADAR SEES"
	end

	-- The count, on the right.
	local countTitle = Kit.text(root, 404, 206, 112, 18, 12, Kit.DIM)
	countTitle.TextXAlignment = Enum.TextXAlignment.Right
	countTitle.Text = "GHOSTS LEFT"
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

	-- A tag reads to the right of its mark, or to the left when it would
	-- cross the scope's right rim.
	local function place(blip: Blip)
		local x, y = toScreen(Puzzle.at(blip.flight, blip.sweep))
		local rise = math.min(math.abs(y - CY) + TAG_H / 2, R)
		local rim = CX + math.sqrt(R * R - rise * rise)
		local flip = x > CX and x + TAG_W - 10 > rim
		blip.button.Position = UDim2.fromOffset(if flip then x - (TAG_W - 10) else x - 10, y - TAG_H / 2)
		blip.marker.Position = UDim2.fromOffset(if flip then TAG_W - 10 else 10, TAG_H / 2)
		blip.label.Position = UDim2.fromOffset(if flip then 0 else 18, 0)
		blip.label.TextXAlignment = if flip then Enum.TextXAlignment.Right else Enum.TextXAlignment.Left
	end

	-- The launcher, in the middle of the scope.
	local launcher = Kit.frame(root, CX - 5, CY - 5, 10, 10, FLAME, 0.1)
	launcher.Rotation = 45
	launcher.ZIndex = 5
	Kit.stroke(launcher, Kit.WHITE, 0.3)

	local missiles: { Missile } = {}
	local bursts: { Burst } = {}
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

	-- Where a tag's diamond is on the screen right now.
	local function markAt(blip: Blip): (number, number)
		return toScreen(Puzzle.at(blip.flight, blip.sweep))
	end

	local function hit(blip: Blip, index: number)
		blip.dropped = true
		dropped[index] = true
		blip.strike.Visible = true
		blip.flash = 1
		blip.flashColor = FLAME
		local x, y = markAt(blip)
		burst(x, y, FLAME, 6, 40, BURST_SECONDS)
		sound("Splash")
		if Puzzle.left(puzzle, dropped) == 0 then
			won = true
		end
		drawCount()
		sound("Good")
		if won and not stopped then
			api.win()
		end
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

	-- EON saves a ghost: static, and it trades places with a real plane. The
	-- returns are gone with it, so it takes a sweep to see who is who again.
	local function dodge(blip: Blip): boolean
		local real: { Blip } = {}
		for _, other in blips do
			if not other.flight.isGhost and not other.dropped and not other.targeted then
				table.insert(real, other)
			end
		end
		if dodgesLeft <= 0 or #real == 0 then
			return false
		end
		dodgesLeft -= 1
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

	-- It takes over a real plane. The return under it stops, and that is all
	-- there is to see, apart from the count.
	local function take()
		local real: { Blip } = {}
		for _, each in blips do
			if not each.flight.isGhost and not each.targeted then
				table.insert(real, each)
			end
		end
		if #real <= FEWEST_REAL then
			return
		end
		takesLeft -= 1
		local flight = real[looks:NextInteger(1, #real)].flight
		flight.isGhost = true
		flight.trick = "Silent"
		alert = 1
		drawCount()
		sound("Tick")
	end

	local function recall(missile: Missile, x: number, y: number)
		local blip = missile.blip
		blip.targeted = false
		-- A real plane, and now nobody is watching it.
		blip.flash = 1
		blip.flashColor = Kit.AMBER
		burst(x, y, Kit.DIM, 4, 16, PUFF_SECONDS)
		local tx, ty = markAt(blip)
		local note = Kit.centered(root, tx - 50, ty + 12, 100, 16, 11, Kit.AMBER)
		note.Text = "ABORT: CIVILIAN"
		note.ZIndex = 9
		table.insert(notes, { label = note, age = 0 })
		sound("Bad")
		if not stopped then
			api.slip()
		end
	end

	local function drop(blip: Blip, index: number)
		if stopped or won or jam > 0 or blip.dropped or blip.targeted then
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
			local progress = math.clamp(missile.age / missileSeconds, 0, 1)
			-- Slow off the rail, then fast. It homes on where the tag is now.
			local eased = progress ^ 1.4
			local tx, ty = markAt(missile.blip)
			local dx, dy = tx - CX, ty - CY
			local length = math.max(math.sqrt(dx * dx + dy * dy), 1)
			local bend = math.sin(math.pi * eased) * math.min(18, length * 0.25) * missile.side
			local x = CX + dx * eased - dy / length * bend
			local y = CY + dy * eased + dx / length * bend
			missile.body.Position = UDim2.fromOffset(x, y)
			table.insert(missile.past, 1, { x, y })
			if #missile.past > TRAIL_DOTS * 2 then
				table.remove(missile.past)
			end
			for dot, f in missile.trail do
				local spot = missile.past[dot * 2] or missile.past[#missile.past]
				f.Position = UDim2.fromOffset(spot[1], spot[2])
			end
			local isOver = false
			if not missile.isGhost and progress >= ABORT_AT then
				recall(missile, x, y)
				isOver = true
			elseif missile.isGhost and progress >= ABORT_AT and dodge(missile.blip) then
				burst(x, y, Kit.DIM, 4, 16, PUFF_SECONDS)
				isOver = true
			elseif progress >= 1 then
				if not missile.blip.dropped then
					hit(missile.blip, missile.index)
				end
				isOver = true
			end
			if isOver then
				missile.done = true
				missile.body:Destroy()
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
			local note = notes[index]
			note.age += dt
			note.label.TextTransparency = math.clamp((note.age - ABORT_NOTE_SECONDS * 0.6) / (ABORT_NOTE_SECONDS * 0.4), 0, 1)
			if note.age >= ABORT_NOTE_SECONDS then
				note.label:Destroy()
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
			round(e, if short then 20 else 8)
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
		label.Text = flight.callsign
		if short then
			-- On a phone the mark is what counts, and a name only covers others.
			marker.Size = UDim2.fromOffset(15, 15)
			label.Text = ""
		end
		local strike = Kit.frame(button, 2, TAG_H / 2 - 1, TAG_W - 4, 3, Kit.RED)
		strike.ZIndex = 8
		strike.Visible = false

		local blip: Blip = {
			flight = flight,
			button = button,
			marker = marker,
			label = label,
			strike = strike,
			echo = echo,
			sweep = 0,
			movedAt = -1,
			glow = 0,
			dropped = false,
			targeted = false,
			dropAge = 0,
			flash = 0,
			flashColor = Kit.AMBER,
		}
		blips[index] = blip
		place(blip)
		if short and echo then
			-- The sweep has just been over it.
			local ex, ey = Puzzle.echo(flight, 0)
			local sx, sy = toScreen(ex :: number, ey :: number)
			echo.Position = UDim2.fromOffset(sx, sy)
			blip.glow = 1
		end
		table.insert(connections, button.Activated:Connect(function(input: InputObject)
			local kind = input and input.UserInputType
			-- In the short game fingers and mice go through the sheet on top.
			if not short or (kind ~= Enum.UserInputType.MouseButton1 and kind ~= Enum.UserInputType.Touch) then
				drop(blip, index)
			end
		end))
	end

	-- A thumb takes the flight nearest to it, so it needs no aim.
	if short then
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
				if not blip.dropped and gap < bestGap then
					best, bestGap = index, gap
				end
			end
			if best > 0 then
				drop(blips[best], best)
			end
		end))
	end

	local turns = 0
	local shownFor = 0
	local function draw(blip: Blip, dt: number)
		blip.flash = math.max(0, blip.flash - dt * 2.5)
		blip.glow = math.max(0, blip.glow - dt / echoSeconds)
		local echo = blip.echo
		if echo then
			echo.BackgroundTransparency = 1 - 0.8 * blip.glow ^ 1.5
			echo.Size = UDim2.fromOffset(echoSize + 6 * blip.glow, echoSize + 6 * blip.glow)
		end
		if blip.dropped then
			blip.dropAge += dt
			local gone = math.clamp(blip.dropAge / DROP_SECONDS, 0, 1)
			blip.label.TextTransparency = gone
			blip.marker.BackgroundTransparency = gone
			blip.strike.BackgroundTransparency = gone
			if gone >= 1 and blip.button.Visible then
				blip.button.Visible = false
				local selected = GuiService.SelectedObject
				if selected == blip.button then
					-- Hand the highlight to a tag still up.
					GuiService.SelectedObject = nil
					for _, other in blips do
						if not other.dropped then
							GuiService.SelectedObject = other.button
							break
						end
					end
				end
			end
		end
		local ink = if blip.dropped then Kit.RED else Kit.WHITE
		-- The first level gives itself away after a while.
		if short and tier == 1 and shownFor > HINT_AFTER and blip.flight.isGhost and not blip.dropped then
			ink = Kit.WHITE:Lerp(Kit.RED, 0.5 + 0.5 * math.sin(shownFor * 9))
		end
		blip.label.TextColor3 = ink:Lerp(blip.flashColor, blip.flash)
		blip.marker.BackgroundColor3 = ink:Lerp(blip.flashColor, blip.flash)
	end

	table.insert(connections, RunService.RenderStepped:Connect(function(delta: number)
		local dt = math.min(delta, 0.1)
		local before = turns
		turns += dt / turnSeconds
		shownFor += dt
		if jam > 0 then
			jam -= dt
			shownFor = 0
			static.Visible = jam > 0
			for _, bar in snow do
				bar.BackgroundColor3 = SCOPE:Lerp(PHOSPHOR, looks:NextNumber() ^ 2)
			end
		elseif not won and takesLeft > 0 then
			takeIn -= dt
			if takeIn <= 0 then
				takeIn = fight.every[tier]
				take()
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
			if not blip.dropped then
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
	if api.isShort then
		return Types.inRounds(play, SHORT[math.clamp(math.floor(level), 1, 5)].skies, area, level, seed, api)
	end
	return play(area, level, seed, api, 1, 1)
end

local Radar: Types.Game = {
	goal = "Shoot down the flights radar cannot see",
	start = start,
}

return Radar
