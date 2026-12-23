--!strict
-- AVIATION. A round radar scope. Every flight's transponder puts its callsign
-- where it says it is. As the sweep passes, the radar's own beam shows a faint
-- return under each real plane. EON's ghosts have no return under them, a lone
-- return somewhere else, or hop further than any plane could. Drop the ghosts.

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
	dropAge: number,
	flash: number,
	flashColor: Color3,
}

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

local function start(area: Frame, level: number, seed: number, api: Types.Api): () -> ()
	local old = area:FindFirstChild("MiniGame")
	if old then
		old:Destroy()
	end
	local root = Kit.layer(area, W, H)
	root.Name = "MiniGame"

	local tier = math.clamp(math.floor(level), 1, 5)
	local puzzle = Puzzle.generate(seed, tier)
	local connections: { RBXScriptConnection } = {}
	local stopped, won = false, false
	local dropped: { [number]: boolean } = {}
	local blips: { Blip } = {}
	local turnSeconds = SWEEP_SECONDS[tier]
	local echoSeconds = ECHO_SECONDS[tier]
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
	local keyMark = Kit.frame(root, 14, 26, 9, 9, Kit.WHITE)
	keyMark.AnchorPoint = Vector2.new(0.5, 0.5)
	keyMark.Rotation = 45
	local keyText = Kit.text(root, 26, 12, 150, 30, 12, Kit.WHITE)
	keyText.Text = "WHERE IT SAYS IT IS"
	local keyEcho = Kit.frame(root, 7, 60, 14, 14, PHOSPHOR, 0.2)
	round(keyEcho, 7)
	local echoText = Kit.text(root, 26, 52, 150, 30, 12, PHOSPHOR)
	echoText.Text = "WHAT RADAR SEES"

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

	local function drop(blip: Blip, index: number)
		if stopped or won or blip.dropped then
			return
		end
		sound("Tap")
		if Puzzle.isGhost(puzzle, index) then
			blip.dropped = true
			dropped[index] = true
			blip.strike.Visible = true
			blip.flash = 1
			blip.flashColor = Kit.RED
			if Puzzle.left(puzzle, dropped) == 0 then
				won = true
			end
			drawCount()
			sound("Good")
			if won and not stopped then
				api.win()
			end
		else
			-- A real plane, and now nobody is watching it.
			blip.flash = 1
			blip.flashColor = Kit.AMBER
			sound("Bad")
			if not stopped then
				api.slip()
			end
		end
	end

	for index, flight in puzzle.flights do
		local echo: Frame? = nil
		if Puzzle.echo(flight, 0) then
			local e = Kit.frame(root, 0, 0, 16, 16, PHOSPHOR, 1)
			e.AnchorPoint = Vector2.new(0.5, 0.5)
			e.ZIndex = 3
			round(e, 8)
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
			dropAge = 0,
			flash = 0,
			flashColor = Kit.AMBER,
		}
		blips[index] = blip
		place(blip)
		table.insert(connections, button.Activated:Connect(function()
			drop(blip, index)
		end))
	end

	local turns = 0
	local function draw(blip: Blip, dt: number)
		blip.flash = math.max(0, blip.flash - dt * 2.5)
		blip.glow = math.max(0, blip.glow - dt / echoSeconds)
		local echo = blip.echo
		if echo then
			echo.BackgroundTransparency = 1 - 0.8 * blip.glow ^ 1.5
			echo.Size = UDim2.fromOffset(12 + 6 * blip.glow, 12 + 6 * blip.glow)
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
		blip.label.TextColor3 = ink:Lerp(blip.flashColor, blip.flash)
		blip.marker.BackgroundColor3 = ink:Lerp(blip.flashColor, blip.flash)
	end

	table.insert(connections, RunService.RenderStepped:Connect(function(delta: number)
		local dt = math.min(delta, 0.1)
		local before = turns
		turns += dt / turnSeconds
		for index, beam in beams do
			beam.Rotation = -90 + (turns % 1) * 360 - (index - 1) * 4
		end

		for _, blip in blips do
			if not blip.dropped then
				-- The transponder's new spot comes in as the sweep goes over it.
				local x, y = toScreen(Puzzle.at(blip.flight, blip.sweep))
				if crossed(before, turns, turnAt(x, y)) and turns - blip.movedAt >= 0.5 then
					blip.movedAt = turns
					blip.sweep = math.min(blip.sweep + 1, Puzzle.MAX_SWEEP)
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

local Radar: Types.Game = {
	goal = "Drop the flights radar cannot see",
	start = start,
}

return Radar
