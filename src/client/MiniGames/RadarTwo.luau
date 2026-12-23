--!strict
-- GHOST FLIGHTS for two. The spotter has the radar: sees the green echoes, so
-- knows which flights are ghosts, and holds the lock on one at a time. The
-- gunner has the launcher: the same tags with no echoes, and two missiles. A
-- missile only hits what is still locked when it gets there, so they have to
-- talk: "Delta 432. Locked. Fire." Without a voice it still works, because the
-- gunner's scope shows which tag is locked after a few seconds.
--
-- The server plays it (shared/Cyber/RadarDuo.luau). This only draws and asks.

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Kit = require(script.Parent.Parent.ScreenKit)
local Types = require(script.Parent.Types)
local Puzzle = require(ReplicatedStorage.Shared.Cyber.RadarPuzzle)
local Rules = require(ReplicatedStorage.Shared.Cyber.RadarDuo)
local Tags = require(ReplicatedStorage.Shared.Cyber.RadarTags)

local W, H = 520, 270
local CX, CY, R = 260, 135, 128
local LEFT_W = 122 -- the words on the left, clear of the scope
local RIGHT_X = 396
local LOCK_SIZE = Tags.LOCK
local PRESS_H = 30 -- a tag is never harder to hit than this
-- The words of the tags stay inside this, clear of what is left and right.
local EDGE: Tags.Box = { x = CX - R - 6, y = 0, w = R * 2 + 12, h = H }
local ECHO_TURNS = 0.6 -- how much of a turn an echo takes to fade
local TRAIL = { 0.35, 0.6, 0.75, 0.88 }
local TRAIL_DOTS = 4
local THREAD_CLEAR = 0.25 -- a little fainter than the name it leads to
local BURST_SECONDS = 0.5
local NOTE_SECONDS = 1.4
local FLAME = Color3.fromRGB(255, 170, 70)

-- The two scopes do not look alike, so nobody wonders which one is theirs.
type Look = { scope: Color3, line: Color3, dim: Color3 }
local LOOKS: { Look } = {
	{ scope = Color3.fromRGB(4, 22, 14), line = Color3.fromRGB(80, 255, 140), dim = Color3.fromRGB(30, 110, 60) },
	{ scope = Color3.fromRGB(24, 15, 6), line = Color3.fromRGB(255, 170, 70), dim = Color3.fromRGB(120, 78, 34) },
}

type Blip = {
	flight: Puzzle.Flight,
	button: TextButton,
	mark: Frame,
	label: TextLabel,
	thread: Frame, -- the thin line from the mark to its callsign
	echo: Frame,
	isEcho: boolean,
	glow: number,
	sweep: number,
	side: number, -- where its callsign is: a place in Tags.SIDES
	gone: number, -- 0 up, 1 faded away
}
type Missile = { body: Frame, trail: { Frame }, side: number }
type Burst = { ring: Frame, stroke: UIStroke, fill: Frame, age: number, size: number }
type Note = { label: TextLabel, age: number }

local function round(target: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = target
end

local function toScreen(x: number, y: number): (number, number)
	return CX + x * R, CY + y * R
end

local function crossed(before: number, now: number, at: number): boolean
	return math.floor(before - at) < math.floor(now - at)
end

local function start(area: Frame, side: number, api: Types.DuoApi): Types.DuoView
	local isSpotter = side == 1
	local look = LOOKS[side]
	local root = Kit.layer(area, W, H)
	root.Name = "MiniGame"

	local state: any = nil
	local puzzle: Puzzle.Puzzle? = nil
	local blips: { Blip } = {}
	local missiles: { [number]: Missile } = {}
	local bursts: { Burst } = {}
	local notes: { Note } = {}
	local turns = 0
	local isStopped = false

	local function now(): number
		return Workspace:GetServerTimeNow()
	end

	-- The scope, with its rings and sweep.
	local disc = Kit.frame(root, CX - R, CY - R, R * 2, R * 2, look.scope)
	round(disc, R)
	Kit.stroke(disc, look.line, 0.2, 2)
	for _, part in { 0.33, 0.66 } do
		local ring = Kit.frame(root, CX - R * part, CY - R * part, R * 2 * part, R * 2 * part, look.scope, 1)
		round(ring, R)
		Kit.stroke(ring, look.line, 0.8)
		ring.ZIndex = 2
	end
	Kit.frame(root, CX - R, CY, R * 2, 1, look.dim, 0.5).ZIndex = 2
	Kit.frame(root, CX, CY - R, 1, R * 2, look.dim, 0.5).ZIndex = 2
	local beams: { Frame } = {}
	for index = 0, #TRAIL do
		local beam = Kit.frame(root, CX, CY, R * 2, if index == 0 then 3 else 2, look.line, if index == 0 then 0 else TRAIL[index])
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
	local base = Kit.frame(root, CX - 5, CY - 5, 10, 10, FLAME, 0.1)
	base.Rotation = 45
	base.ZIndex = 5

	-- The bracket round the locked tag.
	local bracket = Kit.frame(root, 0, 0, LOCK_SIZE, LOCK_SIZE, Kit.AMBER, 1)
	bracket.AnchorPoint = Vector2.new(0.5, 0.5)
	bracket.ZIndex = 8
	bracket.Visible = false
	round(bracket, 4)
	local bracketStroke = Kit.stroke(bracket, Kit.AMBER, 0, Tags.LOCK_LINE)

	-- Who you are, and what to do.
	local role = Kit.text(root, 0, 0, LEFT_W, 28, 22, look.line)
	role.Text = if isSpotter then "SPOTTER" else "GUNNER"
	local what = Kit.text(root, 0, 30, LEFT_W, 96, 15, Kit.WHITE)
	what.TextYAlignment = Enum.TextYAlignment.Top
	local partner = Kit.text(root, 0, 222, LEFT_W, 48, 14, Kit.DIM)
	partner.TextYAlignment = Enum.TextYAlignment.Bottom
	if isSpotter then
		-- The key: a tag with an echo under it, and one without.
		for index, isReal in { true, false } do
			local y = 150 + (index - 1) * 34
			if isReal then
				local echo = Kit.frame(root, 4, y, 20, 20, look.line, 0.35)
				round(echo, 10)
			end
			local mark = Kit.frame(root, 14, y + 10, 9, 9, Kit.WHITE)
			mark.AnchorPoint = Vector2.new(0.5, 0.5)
			mark.Rotation = 45
			mark.ZIndex = 2
			local label = Kit.text(root, 32, y - 4, 90, 28, 15, if isReal then look.line else Kit.RED)
			label.Text = if isReal then "REAL PLANE" else "GHOST"
		end
	end

	-- On the right: ghosts left, and the lock.
	local function rightText(y: number, h: number, size: number, color: Color3): TextLabel
		local label = Kit.text(root, RIGHT_X, y, W - RIGHT_X, h, size, color)
		label.TextXAlignment = Enum.TextXAlignment.Right
		return label
	end
	rightText(0, 18, 13, Kit.DIM).Text = "GHOSTS LEFT"
	local count = rightText(16, 40, 38, Kit.WHITE)
	local lockTitle = rightText(196, 34, 13, Kit.DIM)
	lockTitle.TextYAlignment = Enum.TextYAlignment.Bottom
	local lockName = rightText(230, 34, 24, Kit.AMBER)
	Kit.fit(lockName)

	-- The gunner's two missiles.
	local tubes: { { fill: Frame, back: Frame } } = {}
	if not isSpotter then
		for index = 1, Rules.TUBES do
			local back = Kit.frame(root, 6 + (index - 1) * 50, 146, 38, 68, Kit.INK)
			round(back, 6)
			Kit.stroke(back, look.line, 0.4, 2)
			back.ClipsDescendants = true
			local fill = Kit.frame(back, 0, 0, 38, 68, look.line)
			fill.AnchorPoint = Vector2.new(0, 1)
			fill.Position = UDim2.fromOffset(0, 68)
			tubes[index] = { fill = fill, back = back }
		end
	end

	local function note(x: number, y: number, text: string, color: Color3)
		local label = Kit.centered(root, math.clamp(x - 70, CX - R, CX + R - 140), math.clamp(y + 12, 0, H - 18), 140, 18, 14, color)
		label.Text = text
		label.ZIndex = 11
		label.TextStrokeTransparency = 0.3
		table.insert(notes, { label = label, age = 0 })
	end

	local function burst(x: number, y: number, color: Color3, size: number)
		local function circle(transparency: number): Frame
			local f = Kit.frame(root, x, y, 6, 6, color, transparency)
			f.AnchorPoint = Vector2.new(0.5, 0.5)
			f.ZIndex = 9
			round(f, 999)
			return f
		end
		local ring, fill = circle(1), circle(0.2)
		table.insert(bursts, { ring = ring, stroke = Kit.stroke(ring, color, 0, 2), fill = fill, age = 0, size = size })
	end

	local function spotOf(index: number): (number, number)
		local blip = blips[index]
		if not blip then
			return CX, CY
		end
		return toScreen(Puzzle.at(blip.flight, blip.sweep))
	end

	local function isDown(index: number): boolean
		return table.find(state.down, index) ~= nil
	end

	-- Puts every tag where it is now, each callsign on a side where it can be
	-- read. What is shot down fades where it was.
	local function placeAll()
		local up: { Blip } = {}
		local tags: { Tags.Tag } = {}
		for index, blip in blips do
			if not isDown(index) then
				local x, y = toScreen(Puzzle.at(blip.flight, blip.sweep))
				table.insert(up, blip)
				table.insert(tags, { x = x, y = y, text = blip.flight.callsign, side = blip.side })
			end
		end
		for at, side_ in Tags.layout(tags, EDGE) do
			local blip, tag = up[at], tags[at]
			blip.side = side_
			local box = Tags.box(tag, side_)
			-- The press takes in the mark and the words.
			local reach = LOCK_SIZE / 2
			local left, right = math.min(box.x, tag.x - reach), math.max(box.x + box.w, tag.x + reach)
			local top, bottom = math.min(box.y, tag.y - reach), math.max(box.y + box.h, tag.y + reach)
			local more = math.max(0, PRESS_H - (bottom - top)) / 2
			top, bottom = top - more, bottom + more
			blip.button.Position = UDim2.fromOffset(left, top)
			blip.button.Size = UDim2.fromOffset(right - left, bottom - top)
			blip.mark.Position = UDim2.fromOffset(tag.x - left, tag.y - top)
			blip.label.Position = UDim2.fromOffset(box.x - left, box.y - top)
			blip.label.Size = UDim2.fromOffset(box.w, box.h)
			local x1, y1, x2, y2 = Tags.thread(tag, side_)
			blip.thread.Position = UDim2.fromOffset((x1 + x2) / 2, (y1 + y2) / 2)
			blip.thread.Size = UDim2.fromOffset(math.sqrt((x2 - x1) ^ 2 + (y2 - y1) ^ 2), Tags.THREAD)
			blip.thread.Rotation = math.deg(math.atan2(y2 - y1, x2 - x1))
			local across = Tags.SIDES[side_].across
			blip.label.TextXAlignment = if across > 0
				then Enum.TextXAlignment.Left
				elseif across < 0 then Enum.TextXAlignment.Right
				else Enum.TextXAlignment.Center
		end
	end

	-- Echoes are the spotter's. A gunner with nobody at the radar gets them too,
	-- one sweep in two.
	local function showsEchoes(): boolean
		return isSpotter or (not state.manned[1] and math.floor(turns) % 2 == 0)
	end

	local function loaded(): boolean
		for _, readyAt in state.tubes do
			if now() >= readyAt then
				return true
			end
		end
		return false
	end

	local function press(index: number)
		if isStopped or not state or isDown(index) then
			return
		end
		if isSpotter then
			api.sound("Tap")
			api.send("Lock", index)
			return
		end
		for _, shot in state.shots do
			if shot.target == index then
				return
			end
		end
		if loaded() then
			api.send("Fire", index)
		else
			local x, y = spotOf(index)
			note(x, y, "LOADING", Kit.DIM)
			api.sound("Tick")
		end
	end

	local function build(new: any)
		local made = Puzzle.generate(new.seed, new.level)
		puzzle = made
		turns = math.max(0, (now() - new.began) / new.turn)
		for index, flight in made.flights do
			local echo = Kit.frame(root, 0, 0, 16, 16, look.line, 1)
			echo.AnchorPoint = Vector2.new(0.5, 0.5)
			echo.ZIndex = 3
			round(echo, 9)
			local button = Instance.new("TextButton")
			button.Name = flight.callsign
			button.BackgroundTransparency = 1
			button.BorderSizePixel = 0
			button.AutoButtonColor = false
			button.Text = ""
			button.ZIndex = 6
			button.Parent = root
			local mark = Kit.frame(button, 0, 0, 10, 10, Kit.WHITE)
			mark.AnchorPoint = Vector2.new(0.5, 0.5)
			mark.Rotation = 45
			mark.ZIndex = 7
			local label = Kit.text(button, 0, 0, 0, 0, Tags.TEXT, Kit.WHITE)
			label.TextWrapped = false
			label.ZIndex = 7
			label.Text = flight.callsign
			-- Dark round the letters, so they read over the sweep and the echoes.
			label.TextStrokeTransparency = 0.4
			-- Under the bracket and the letters, over the sweep.
			local thread = Kit.frame(root, 0, 0, 0, Tags.THREAD, Kit.WHITE)
			thread.Name = "Thread" .. flight.callsign
			thread.AnchorPoint = Vector2.new(0.5, 0.5)
			thread.ZIndex = 5
			local blip: Blip = {
				flight = flight,
				button = button,
				mark = mark,
				label = label,
				thread = thread,
				echo = echo,
				isEcho = Puzzle.echo(flight, 0) ~= nil,
				glow = 0,
				sweep = Puzzle.sweepAt(flight, turns),
				side = 0,
				gone = 0,
			}
			blips[index] = blip
			button.Activated:Connect(function()
				press(index)
			end)
		end
		placeAll()
		if api.isGamepad then
			GuiService.SelectedObject = blips[1].button
		end
	end

	local function tell(news: any)
		local x, y = spotOf(news.target)
		if news.kind == "Splash" then
			burst(x, y, FLAME, 44)
			note(x, y, "SPLASH", FLAME)
			api.sound("Splash")
			api.sound("Good")
		elseif news.kind == "Abort" then
			burst(x, y, Kit.DIM, 20)
			note(x, y, "ABORT: CIVILIAN", Kit.AMBER)
			api.sound("Bad")
			api.shake()
		else
			burst(x, y, Kit.DIM, 20)
			note(x, y, "NO LOCK: MISSED", Kit.RED)
			api.sound("Hiss")
		end
	end

	local function removeMissile(id: number)
		local missile = missiles[id]
		if missile then
			missiles[id] = nil
			missile.body:Destroy()
			for _, dot in missile.trail do
				dot:Destroy()
			end
		end
	end

	-- The words that change with who is here and what is locked.
	local function words()
		local clock = now()
		local hasPartner = state.manned[3 - side]
		local left = if puzzle then puzzle.ghosts - #state.down else 0
		count.Text = tostring(left)
		count.TextColor3 = if left == 0 then Kit.GREEN else Kit.WHITE
		local target = blips[state.lock]
		local isKnown = isSpotter or clock - state.lockAt >= Rules.LINK_SECONDS or not hasPartner
		if isSpotter then
			what.Text = if not hasPartner
				then (if target then "Keep the lock on until it hits." else "Tap a ghost to lock it. The launcher fires by itself.")
				elseif target then "Say it out loud. Keep the lock on until it hits."
				else "Tap a ghost to lock it. Tell your gunner its name."
			partner.Text = if hasPartner then "GUNNER READY" else "NO GUNNER"
			lockTitle.Text = "LOCKED ON"
			lockName.Text = if target then target.flight.callsign else "NOTHING"
			lockName.TextColor3 = if target then Kit.AMBER else Kit.DIM
		else
			what.Text = if not hasPartner
				then "Watch for the echoes. Shoot what has none."
				elseif target then "Your spotter has one. Tap it to fire."
				else "Ask your spotter which one is a ghost."
			partner.Text = if hasPartner then "SPOTTER READY" else "NO SPOTTER: LOOK FOR YOURSELF"
			lockTitle.Text = if hasPartner then "SPOTTER'S LOCK" else ""
			lockName.Text = if not hasPartner then "" elseif not target then "NONE" elseif isKnown then target.flight.callsign else "WHICH ONE?"
			lockName.TextColor3 = if target then Kit.AMBER else Kit.DIM
		end
		partner.TextColor3 = if hasPartner then Kit.GREEN else Kit.AMBER
		bracket.Visible = target ~= nil and isKnown and hasPartner or (isSpotter and target ~= nil)
		if target then
			local x, y = spotOf(state.lock)
			bracket.Position = UDim2.fromOffset(x, y)
		end
	end

	local function flyTo(shot: any)
		local missile = missiles[shot.id]
		if not missile then
			local body = Kit.frame(root, CX, CY, 6, 6, Kit.WHITE)
			body.AnchorPoint = Vector2.new(0.5, 0.5)
			body.ZIndex = 10
			round(body, 3)
			local trail = {}
			for dot = 1, TRAIL_DOTS do
				local f = Kit.frame(root, CX, CY, 5, 5, FLAME, 0.2 + dot * 0.17)
				f.AnchorPoint = Vector2.new(0.5, 0.5)
				f.ZIndex = 9
				round(f, 3)
				trail[dot] = f
			end
			missile = { body = body, trail = trail, side = if shot.id % 2 == 0 then 1 else -1 }
			missiles[shot.id] = missile
			api.sound("Launch")
		end
		local tx, ty = spotOf(shot.target)
		local dx, dy = tx - CX, ty - CY
		local length = math.max(math.sqrt(dx * dx + dy * dy), 1)
		-- Slow off the rail, then fast, along a bend.
		local function put(frame: Frame, age: number)
			local eased = math.clamp(age / (shot.lands - shot.at), 0, 1) ^ 1.4
			local bend = math.sin(math.pi * eased) * math.min(18, length * 0.25) * missile.side
			frame.Position = UDim2.fromOffset(CX + dx * eased - dy / length * bend, CY + dy * eased + dx / length * bend)
		end
		local age = now() - shot.at
		put(missile.body, age)
		for dot, f in missile.trail do
			put(f, age - dot * 0.05)
		end
	end

	local function paint(dt: number)
		local before = turns
		turns = math.max(0, (now() - state.began) / state.turn)
		for index, beam in beams do
			beam.Rotation = -90 + (turns % 1) * 360 - (index - 1) * 4
		end
		local canSee = showsEchoes()
		local hasMoved = false
		for index, blip in blips do
			local isGone = isDown(index)
			if not isGone then
				local sweep = Puzzle.sweepAt(blip.flight, turns)
				if sweep ~= blip.sweep then
					blip.sweep = sweep
					hasMoved = true
				end
			end
			blip.gone = math.clamp(blip.gone + (if isGone then dt * 2 else -1), 0, 1)
			local ex, ey = Puzzle.echo(blip.flight, blip.sweep)
			if ex and ey and not isGone then
				if crossed(before, turns, Puzzle.turnAt(ex, ey)) and canSee then
					local sx, sy = toScreen(ex, ey)
					blip.echo.Position = UDim2.fromOffset(sx, sy)
					blip.glow = 1
				end
			end
			blip.glow = math.max(0, blip.glow - dt / (state.turn * ECHO_TURNS))
			blip.echo.BackgroundTransparency = 1 - 0.8 * blip.glow ^ 1.5
			blip.echo.Size = UDim2.fromOffset(13 + 7 * blip.glow, 13 + 7 * blip.glow)
			local ink = if isGone then Kit.RED else Kit.WHITE
			blip.label.TextColor3 = ink
			blip.mark.BackgroundColor3 = ink
			blip.label.TextTransparency = blip.gone
			blip.mark.BackgroundTransparency = blip.gone
			blip.thread.BackgroundColor3 = ink
			blip.thread.BackgroundTransparency = THREAD_CLEAR + (1 - THREAD_CLEAR) * blip.gone
			if blip.gone >= 1 and blip.button.Visible then
				local isSelected = GuiService.SelectedObject == blip.button
				blip.button.Visible = false
				blip.thread.Visible = false
				if isSelected then
					for other, each in blips do
						if not isDown(other) then
							GuiService.SelectedObject = each.button
							break
						end
					end
				end
			end
		end
		if hasMoved then
			placeAll()
		end
		for _, shot in state.shots do
			flyTo(shot)
		end
		for index, tube in tubes do
			local left = (state.tubes[index] or 0) - now()
			local part = 1 - math.clamp(left / Rules.RELOAD_SECONDS, 0, 1)
			tube.fill.Size = UDim2.fromOffset(38, 68 * part)
			tube.fill.BackgroundTransparency = if part >= 1 then 0.1 else 0.65
		end
		bracketStroke.Transparency = if GuiService.ReducedMotionEnabled then 0 else 0.25 + 0.25 * math.sin(now() * 7)
		for index = #bursts, 1, -1 do
			local b = bursts[index]
			b.age += dt
			local part = math.clamp(b.age / BURST_SECONDS, 0, 1)
			local size = 6 + (b.size - 6) * (1 - (1 - part) ^ 2)
			b.ring.Size = UDim2.fromOffset(size, size)
			b.fill.Size = UDim2.fromOffset(size * 0.7, size * 0.7)
			b.stroke.Transparency = part
			b.fill.BackgroundTransparency = 0.2 + 0.8 * math.min(1, part * 1.6)
			if part >= 1 then
				b.ring:Destroy()
				b.fill:Destroy()
				table.remove(bursts, index)
			end
		end
		for index = #notes, 1, -1 do
			local n = notes[index]
			n.age += dt
			n.label.TextTransparency = math.clamp((n.age / NOTE_SECONDS - 0.6) / 0.4, 0, 1)
			if n.age >= NOTE_SECONDS then
				n.label:Destroy()
				table.remove(notes, index)
			end
		end
		words()
	end

	local step = RunService.RenderStepped:Connect(function(delta: number)
		if state then
			paint(math.min(delta, 0.1))
		end
	end)

	return {
		draw = function(new: any)
			local old = state
			state = new
			if not old then
				build(new)
				return
			end
			if new.news.n > old.news.n then
				tell(new.news)
			end
			if new.lock ~= old.lock and new.lock > 0 and not isSpotter then
				api.sound("Good")
			end
			local isFlying: { [number]: boolean } = {}
			for _, shot in new.shots do
				isFlying[shot.id] = true
			end
			for id in missiles do
				if not isFlying[id] then
					removeMissile(id)
				end
			end
		end,
		stop = function()
			isStopped = true
			step:Disconnect()
			local selected = GuiService.SelectedObject
			if selected and selected:IsDescendantOf(root) then
				GuiService.SelectedObject = nil
			end
		end,
	}
end

local RadarTwo: Types.Duo = {
	start = start,
}

return RadarTwo
