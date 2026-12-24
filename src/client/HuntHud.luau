--!strict
-- What a player sees of a hunting day (shared/HuntDay.luau) besides the alarms:
--
--   THE STRIP   under the box at the top: how far the trace is, which of EON's
--               three tricks still work, and in a word or two if it can be struck
--   THE NEWS    one line, where command and the crew speak as well
--   THE CALL    somebody who says they are command: trust them, or cut the line
--   THE BOARD   over the command table, with everything a caller has to know
--
-- The server (server/Hunt.luau) decides everything and says it in attributes of
-- the round. The far alarms' line is CrisisHud.luau's, the clock and the base
-- PhaseHud.luau's.

local GuiService = game:GetService("GuiService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local HuntDay = require(ReplicatedStorage.Shared.HuntDay)
local Kit = require(script.Parent.ScreenKit)
local PhaseHud = require(script.Parent.PhaseHud)
local Sounds = require(script.Parent.Sounds)

export type View = {
	stage: string,
	trace: number,
	most: number,
	ready: number,
	place: string?,
	out: { string },
	plugs: { string },
	pulled: { string },
	isSilent: boolean?, -- the line is cut: nothing can be traced
}
type Order = { id: number, name: string, word: string, place: string?, endsAt: number, seconds: number }
type Board = { word: string, names: { string }, shift: number }

-- What a player has to compare, on the phone and on the board: only these words
-- have this colour.
local KEY = Color3.fromRGB(255, 220, 95)
local KEY_HEX = "#FFDC5F"
local WARM = Color3.fromRGB(255, 226, 178)

-- The strip, as drawn for a phone.
local STRIP_W, STRIP_H = 310, 20
local DOTS_X, DOTS_W = 8, 156
local GROUP_GAP, DOT_GAP, DOT_H = 10, 3, 9
local WORD_X = 174

local SAY_SECONDS = 3.5
local SAY_WAIT = 6 -- after that the moment has passed
local SAY_W, SAY_H = 340, 42

local CARD_W, CARD_H = 204, 198
local HINT_CALLS = 2
local GUARD = 0.35 -- a press that was meant for something else

local BOARD_W, BOARD_H, BOARD_PIXELS = 520, 304, 40
-- The two bottom rows of the board: how far the trace is, and what EON can still do.
local TRACE_Y, PLUGS_Y = 224, 262
local STRIP_SECONDS = 4 -- the strip is only there when the trace has moved

local player = Players.LocalPlayer
local HuntHud = {}

local function decode(value: unknown): any
	if type(value) ~= "string" or value == "" then
		return nil
	end
	local ok, result = pcall(function()
		return HttpService:JSONDecode(value)
	end)
	return if ok and type(result) == "table" then result else nil
end

local function number(value: unknown, instead: number): number
	return if type(value) == "number" then value else instead
end

local function list(value: unknown): { string }
	local found: { string } = {}
	if type(value) == "table" then
		for _, item in value :: any do
			table.insert(found, tostring(item))
		end
	end
	return found
end

local function isReduced(): boolean
	return GuiService.ReducedMotionEnabled
end

-- PLAIN RULES (tests_pure/hunt_hud.spec.luau) ---------------------------------------

-- The round's Hunt, with whatever is missing filled in. Nil outside such a day.
function HuntHud.view(value: unknown): View?
	local data = decode(value)
	if not data then
		return nil
	end
	local plugs = if type(data.plugs) == "table" then list(data.plugs) else table.clone(HuntDay.PLUGS) :: any
	return {
		stage = if type(data.stage) == "string" then data.stage else "Hold",
		trace = number(data.trace, 0),
		most = number(data.most, #plugs * HuntDay.DOTS),
		ready = number(data.ready, 0),
		place = if type(data.place) == "string" and data.place ~= "" then data.place else nil,
		out = list(data.out),
		plugs = plugs,
		pulled = list(data.pulled),
		isSilent = data.silent == true,
	}
end

-- The one short word for the choice.
function HuntHud.word(view: View): string
	local plugs = if view.ready == 1 then "1 PLUG" else `{view.ready} PLUGS`
	if view.stage == "Strike" then
		return `STRIKE: {plugs}`
	elseif view.isSilent then
		return "NO LINE, NO TRACE"
	elseif view.place and view.ready > 0 then
		return `{view.place}: {plugs}`
	end
	return "TRACING"
end

-- A place for every dot: x, width and which group it is in. One group for each
-- plug that is still in, so with fewer plugs the dots get wider.
function HuntHud.dots(most: number): { { number } }
	local groups = math.max(1, most // HuntDay.DOTS)
	local wide = (DOTS_W - GROUP_GAP * (groups - 1)) / groups
	local dot = (wide - DOT_GAP * (HuntDay.DOTS - 1)) / HuntDay.DOTS
	local places = {}
	for group = 1, groups do
		for index = 1, HuntDay.DOTS do
			table.insert(places, {
				DOTS_X + (group - 1) * (wide + GROUP_GAP) + (index - 1) * (dot + DOT_GAP),
				dot,
				group,
			})
		end
	end
	return places
end

-- True while EON can still use it. One that is on its way home is out as well.
function HuntHud.isIn(view: View, plug: string): boolean
	return table.find(view.plugs, plug) ~= nil and table.find(view.pulled, plug) == nil
end

export type Mark = { name: string, mark: "Unknown" | "Out" | "Here" }

-- The three places on the board.
function HuntHud.marks(view: View?): { Mark }
	local marks: { Mark } = {}
	for _, site in HuntDay.SITES do
		local mark: "Unknown" | "Out" | "Here" = "Unknown"
		if view and view.place == site.name then
			mark = "Here"
		elseif view and table.find(view.out, site.name) then
			mark = "Out"
		end
		table.insert(marks, { name = site.name, mark = mark })
	end
	return marks
end

-- What the caller says, for a label with RichText.
function HuntHud.call(order: { [string]: any }): string
	local function key(word: unknown): string
		-- These come from the server's own lists, but a label must not break on one.
		local clean = string.gsub(tostring(word or ""), "[<>&]", "")
		return `<font color="{KEY_HEX}" size="17"><b>{clean}</b></font>`
	end
	local lines = { `“This is {key(order.name)} at command.`, `Today's word is {key(order.word)}.` }
	if type(order.place) == "string" and order.place ~= "" then
		table.insert(lines, `Nothing at the {key(order.place)}.`)
	end
	table.insert(lines, "Keep the line open and we help the trace.”")
	return table.concat(lines, "\n")
end

-- Where the call goes on a phone or a small window: at the left, above where the
-- thumb rests, and beside the box and the strip if there is room. All in pixels
-- of its own screen. `free` is the left edge of the box, `under` the line below
-- the strip. Gives x, y and scale.
function HuntHud.cardPlace(size: Vector2, free: number, under: number): (number, number, number)
	local isSmall = size.Y < 500
	local scale = if isSmall then 1 else math.clamp(size.Y / 720, 1, 1.5) * 1.15
	scale = math.min(scale, math.max(0.8, (size.Y - 12) / CARD_H))
	if not isSmall then
		return 14, math.max(under + 10, size.Y * 0.36 - CARD_H * scale / 2), scale
	end
	local y = if 4 + CARD_W * scale <= free - 2 then 4 else under + 2
	return 4, math.max(4, math.min(y, size.Y - CARD_H * scale - 4)), scale
end

-- SMALL THINGS ------------------------------------------------------------------------

local function corner(target: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = target
end

local function layer(name: string, order: number, insets: Enum.ScreenInsets): ScreenGui
	local gui = Instance.new("ScreenGui")
	gui.Name = name
	gui.ResetOnSpawn = false
	gui.ScreenInsets = insets
	gui.DisplayOrder = order
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Enabled = false
	gui.Parent = player:WaitForChild("PlayerGui")
	return gui
end

local function isOn(name: string): boolean
	local gui = player:WaitForChild("PlayerGui"):FindFirstChild(name)
	return gui ~= nil and gui:IsA("ScreenGui") and gui.Enabled
end

local function isBusy(): boolean
	return player:GetAttribute("InPanel") == true or player:GetAttribute("InScene") == true
end

-- THE STRIP ---------------------------------------------------------------------------

-- One line at a time: what the news says, the strip does not say as well.
local saidAt = -math.huge
local hideStrip: () -> ()

local function startStrip(round: Instance)
	local gui = layer("HuntHud", 6, Enum.ScreenInsets.DeviceSafeInsets)
	local strip = Kit.frame(gui, 0, 0, STRIP_W, STRIP_H, Kit.INK, 0.2)
	strip.Name = "Strip"
	strip.AnchorPoint = Vector2.new(0.5, 0)
	corner(strip, 5)
	local scale = Instance.new("UIScale")
	scale.Parent = strip
	-- Behind a group that is full.
	local glows: { Frame } = {}
	for index = 1, #HuntDay.PLUGS do
		local glow = Kit.frame(strip, 0, 3, 10, DOT_H + 6, Kit.GREEN, 0.75)
		glow.Name = "Glow"
		glow.Visible = false
		corner(glow, 5)
		glows[index] = glow
	end
	local dots: { Frame } = {}
	for index = 1, #HuntDay.PLUGS * HuntDay.DOTS do
		local dot = Kit.frame(strip, 0, 6, 8, DOT_H, Kit.ROW)
		dot.Name = `Dot{index}`
		corner(dot, 4)
		dots[index] = dot
	end
	local word = Kit.centered(strip, WORD_X, 0, STRIP_W - WORD_X - 6, STRIP_H, 15, Kit.WHITE)
	word.Name = "Word"
	Kit.fit(word)

	local isAway = true
	local isNews = false -- something on it has just changed
	local shownFor = ""
	local version = 0
	local function put()
		local y, size, isUp = PhaseHud.row("Trace")
		strip.Position = UDim2.new(0.5, 0, 0, y)
		scale.Scale = size
		gui.Enabled = isUp and isNews and not isAway
	end
	PhaseHud.follow(put)
	function hideStrip()
		version += 1
		isNews = false
		PhaseHud.reserve("Trace", 0)
		put()
	end

	local lastTrace, lastMost = 0, 0
	local function read()
		local new = HuntHud.view(round:GetAttribute("Hunt"))
		isAway = new == nil or new.stage == "Over"
		-- It comes up when the trace or the choice changes, and goes again. The
		-- board over the table always has it.
		local now = if new and not isAway then `{new.trace} {new.most} {HuntHud.word(new)}` else ""
		if now ~= shownFor then
			isNews = now ~= "" and shownFor ~= "" and os.clock() - saidAt > 0.5
			shownFor = now
			version += 1
			local mine = version
			if isNews then
				task.delay(STRIP_SECONDS, function()
					if mine == version then
						isNews = false
						PhaseHud.reserve("Trace", 0)
						put()
					end
				end)
			end
		end
		PhaseHud.reserve("Trace", if isNews then STRIP_H else 0)
		put()
		if not new then
			lastTrace, lastMost = 0, 0
			return
		end
		local places = HuntHud.dots(new.most)
		local full = new.trace // HuntDay.DOTS
		local isSame = lastMost == new.most
		for index, dot in dots do
			local at = places[index]
			dot.Visible = at ~= nil
			if not at then
				continue
			end
			local isLit = index <= new.trace
			local color = if not isLit then Kit.ROW elseif at[3] <= full then Kit.GREEN else Kit.CYAN
			dot.Size = UDim2.fromOffset(at[2], DOT_H)
			local rest = UDim2.fromOffset(at[1], 6)
			if isSame and isLit and index > lastTrace then
				-- A new one lands with a short jump.
				dot.BackgroundColor3 = Kit.WHITE
				if not isReduced() then
					dot.Position = UDim2.fromOffset(at[1], 0)
					local delay = (index - lastTrace - 1) * 0.12
					TweenService:Create(dot, TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out, 0, false, delay), { Position = rest }):Play()
				else
					dot.Position = rest
				end
				TweenService:Create(dot, TweenInfo.new(0.6), { BackgroundColor3 = color }):Play()
			elseif isSame and not isLit and index <= lastTrace then
				-- And one that is gone blinks red. One long fade with reduced motion.
				dot.Position = rest
				dot.BackgroundColor3 = Kit.RED
				local info = if isReduced() then TweenInfo.new(1) else TweenInfo.new(0.22, Enum.EasingStyle.Linear, Enum.EasingDirection.In, 2)
				TweenService:Create(dot, info, { BackgroundColor3 = color }):Play()
			else
				dot.Position = rest
				TweenService:Create(dot, TweenInfo.new(0.2), { BackgroundColor3 = color }):Play()
			end
		end
		for index, glow in glows do
			local first, last = places[(index - 1) * HuntDay.DOTS + 1], places[index * HuntDay.DOTS]
			glow.Visible = first ~= nil and last ~= nil and index <= full
			if first and last then
				glow.Position = UDim2.fromOffset(first[1] - 3, 3)
				glow.Size = UDim2.fromOffset(last[1] + last[2] - first[1] + 6, DOT_H + 6)
			end
		end
		word.Text = HuntHud.word(new)
		word.TextColor3 = if new.stage == "Strike" then Kit.CYAN elseif new.place and new.ready > 0 then Kit.GREEN else Kit.DIM
		lastTrace, lastMost = new.trace, new.most
	end
	round:GetAttributeChangedSignal("Hunt"):Connect(read)
	read()
end

-- THE NEWS ----------------------------------------------------------------------------

local TONES: { [string]: Color3 } = { Good = Kit.GREEN, Bad = Kit.RED, Plain = WARM }

local function startNews(round: Instance)
	local gui = layer("HuntSay", 41, Enum.ScreenInsets.DeviceSafeInsets)
	local line = Kit.centered(gui, 0, 0, SAY_W, SAY_H, 18, WARM)
	line.AnchorPoint = Vector2.new(0.5, 0)
	line.TextYAlignment = Enum.TextYAlignment.Top
	local scale = Instance.new("UIScale")
	scale.Parent = line
	local edge = Instance.new("UIStroke")
	edge.Color = Kit.INK
	edge.Thickness = 1.5
	edge.Transparency = 0.2
	edge.Parent = line
	PhaseHud.follow(function()
		local y, size = PhaseHud.row("Say")
		line.Position = UDim2.new(0.5, 0, 0, y + 2)
		scale.Scale = size
	end)
	local function isTaken(): boolean
		return isBusy() or isOn("StoryMessage")
	end
	local version = 0
	local function hide()
		gui.Enabled = false
		PhaseHud.reserve("Say", 0)
	end
	local lastN: number? = nil
	local function read(isOld: boolean)
		local data = decode(round:GetAttribute("HuntSay"))
		if not data then
			lastN = nil
			version += 1
			hide()
			return
		end
		local n = number(data.n, 0)
		if n == lastN or type(data.text) ~= "string" then
			return
		end
		lastN = n
		saidAt = os.clock()
		hideStrip()
		-- Somebody who joins does not hear what was said before.
		if isOld or data.text == "" then
			return
		end
		version += 1
		local mine = version
		local giveUp = os.clock() + SAY_WAIT
		while isTaken() do
			hide()
			task.wait(0.15)
			if mine ~= version or os.clock() > giveUp then
				return
			end
		end
		local color = TONES[data.tone] or WARM
		line.Text = data.text
		line.TextColor3 = color
		line.TextTransparency = 1
		edge.Transparency = 1
		PhaseHud.reserve("Say", SAY_H)
		gui.Enabled = true
		TweenService:Create(line, TweenInfo.new(0.2), { TextTransparency = 0 }):Play()
		TweenService:Create(edge, TweenInfo.new(0.2), { Transparency = 0.2 }):Play()
		if (data.tone == "Good" or data.tone == "Bad") and not data.cue then -- a cue is HuntSound.luau's
			Sounds.play(data.tone)
		end
		-- It gives way to a message, a scene or a mini game.
		-- Two lines take longer to read than one.
		local ends = os.clock() + SAY_SECONDS + math.clamp((#data.text - 40) * 0.05, 0, 2)
		while os.clock() < ends do
			task.wait(0.1)
			if mine ~= version then
				return
			elseif isTaken() then
				hide()
				return
			end
		end
		TweenService:Create(line, TweenInfo.new(0.4), { TextTransparency = 1 }):Play()
		TweenService:Create(edge, TweenInfo.new(0.4), { Transparency = 1 }):Play()
		task.wait(0.45)
		if mine == version then
			hide()
		end
	end
	round:GetAttributeChangedSignal("HuntSay"):Connect(function()
		read(false)
	end)
	read(true)
end

-- THE CALL ----------------------------------------------------------------------------

local seen = 0 -- calls this player has had, this visit

local function startCall(round: Instance)
	-- Under Roblox's own buttons, as the alarm list was.
	local gui = layer("HuntCall", 43, Enum.ScreenInsets.CoreUISafeInsets)
	local card = Kit.frame(gui, 6, 4, CARD_W, CARD_H, Kit.INK, 0.06)
	card.Name = "Card"
	card.Active = true -- a thumb on it does not walk
	corner(card, 6)
	local edge = Kit.stroke(card, Kit.WHITE, 0.3, 2)
	local scale = Instance.new("UIScale")
	scale.Parent = card
	local title = Kit.text(card, 9, 4, 140, 18, 14, Kit.WHITE)
	title.TextWrapped = false
	title.Text = "INCOMING CALL"
	local clock = Kit.text(card, CARD_W - 39, 4, 30, 18, 15, Kit.WHITE)
	clock.TextXAlignment = Enum.TextXAlignment.Right
	local back = Kit.frame(card, 9, 24, CARD_W - 18, 3, Kit.ROW)
	local fill = Kit.frame(back, 0, 0, 0, 3, Kit.WHITE)
	fill.Size = UDim2.fromScale(1, 1)
	local words = Kit.text(card, 9, 31, CARD_W - 13, 95, 13, Kit.WHITE)
	words.Name = "Words"
	words.FontFace = Kit.MEDIUM
	words.RichText = true
	words.TextYAlignment = Enum.TextYAlignment.Top
	local hint = Kit.centered(card, 4, CARD_H - 17, CARD_W - 8, 14, 12, WARM)
	hint.Name = "Hint"
	hint.TextWrapped = false
	hint.Text = "Check the board over the table."

	local order: Order? = nil
	local isAnswered = false
	local isShown = false
	local shownAt = 0
	local version = 0
	local buttons: { [string]: { button: TextButton, stroke: UIStroke } } = {}

	local function label()
		local preferred = UserInputService.PreferredInput
		local isTouch = preferred == Enum.PreferredInput.Touch
		local isPad = preferred == Enum.PreferredInput.Gamepad
		buttons.Trust.button.Text = if isTouch then "TRUST" elseif isPad then "X  TRUST" else "T  TRUST"
		buttons.Cut.button.Text = if isTouch then "CUT IT" elseif isPad then "B  CUT IT" else "C  CUT IT"
	end

	local function answer(isTrusted: boolean)
		local current = order
		local remote = round:FindFirstChild("HuntAnswer")
		if not current or isAnswered or not isShown or not remote then
			return
		end
		isAnswered = true
		Sounds.play("Tap")
		for name, pair in buttons do
			local isIt = (name == "Trust") == isTrusted
			pair.button.Active = false
			pair.button.BackgroundColor3 = if isIt then Kit.WHITE else Kit.ROW
			pair.button.TextColor3 = if isIt then Kit.INK else Kit.DIM
			pair.stroke.Transparency = if isIt then 0 else 0.8
		end
		(remote :: any):FireServer(current.id, isTrusted)
	end
	for index, name in { "Trust", "Cut" } do
		-- Two alike: the look must not say which one is right.
		local button, stroke = Kit.button(card, 8 + (index - 1) * 96, 128, 92, 50, 17, function()
			answer(name == "Trust")
		end)
		button.Name = name
		button.BackgroundTransparency = 0
		corner(button, 6)
		buttons[name] = { button = button, stroke = stroke }
	end

	local function put()
		local bar = PhaseHud.rect()
		local from = gui.AbsolutePosition - PhaseHud.origin()
		-- The line for the far alarms comes after the strip.
		local under = PhaseHud.row("Alarms")
		local top = if bar then bar.Min.Y - 4 else 0
		local free = if bar then bar.Min.X - from.X else math.huge
		local x, y, size = HuntHud.cardPlace(gui.AbsoluteSize, free, under + top - from.Y)
		card.Position = UDim2.fromOffset(x, y)
		scale.Scale = size
	end

	local function refresh()
		local current = order
		local isWanted = current ~= nil
			and not isBusy()
			and round:GetAttribute("State") ~= "Result"
			and Workspace:GetServerTimeNow() < current.endsAt + 1
		if isWanted ~= isShown then
			isShown = isWanted
			gui.Enabled = isWanted
			if isWanted then
				shownAt = os.clock()
				put()
			end
		end
	end

	local function read()
		local data = decode(round:GetAttribute("HuntOrder"))
		if not data or type(data.id) ~= "number" or type(data.endsAt) ~= "number" then
			order = nil
			version += 1
			refresh()
			return
		elseif order and order.id == data.id then
			order = data
			return
		end
		order = data
		isAnswered = false
		seen += 1
		version += 1
		local mine = version
		words.Text = HuntHud.call(data)
		hint.Visible = seen <= HINT_CALLS
		card.Size = UDim2.fromOffset(CARD_W, if hint.Visible then CARD_H else CARD_H - 14)
		for _, pair in buttons do
			pair.button.Active = true
			pair.button.BackgroundColor3 = Kit.ROW
			pair.button.TextColor3 = Kit.WHITE
			pair.stroke.Transparency = 0.3
		end
		label()
		refresh()
		Sounds.play("Ring")
		if not isReduced() then
			edge.Transparency = 1
			TweenService:Create(edge, TweenInfo.new(0.4, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, 3, true), { Transparency = 0.1 }):Play()
			task.delay(3.3, function()
				if mine == version then
					edge.Transparency = 0.3
				end
			end)
		end
		-- Its clock runs only while there is a call.
		while mine == version do
			local left = data.endsAt - Workspace:GetServerTimeNow()
			clock.Text = tostring(math.max(0, math.ceil(left)))
			clock.TextColor3 = if left < 6 then Kit.RED else Kit.WHITE
			fill.Size = UDim2.fromScale(math.clamp(left / math.max(1, number(data.seconds, 20)), 0, 1), 1)
			fill.BackgroundColor3 = if left < 6 then Kit.RED else Kit.WHITE
			refresh()
			if isShown then
				put()
			end
			if left < -1 then
				return
			end
			task.wait(0.1)
		end
	end

	UserInputService.InputBegan:Connect(function(input, processed)
		-- The B that has just closed a panel does not cut the line as well.
		if not isShown or isBusy() or os.clock() - shownAt < GUARD then
			return
		end
		if input.KeyCode == Enum.KeyCode.ButtonX or input.KeyCode == Enum.KeyCode.ButtonB then
			if not player:GetAttribute("InCar") then
				answer(input.KeyCode == Enum.KeyCode.ButtonX)
			end
		elseif not processed and (input.KeyCode == Enum.KeyCode.T or input.KeyCode == Enum.KeyCode.C) then
			answer(input.KeyCode == Enum.KeyCode.T)
		end
	end)
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(label)
	for _, name in { "InPanel", "InScene" } do
		player:GetAttributeChangedSignal(name):Connect(refresh)
	end
	round:GetAttributeChangedSignal("HuntOrder"):Connect(read)
	label()
	task.spawn(read)
end

-- THE BOARD ---------------------------------------------------------------------------

type Lamp = { bulb: Frame, label: TextLabel, strike: Frame }
type Face = {
	gui: SurfaceGui,
	word: TextLabel,
	names: { TextLabel },
	rows: { { back: Frame, name: TextLabel, mark: TextLabel, here: TextLabel, strike: Frame } },
	plugs: { [string]: Lamp },
	dots: { Frame },
}

-- Few and large letters: from 40 studs a stud is about 7 pixels on a phone.
local function makeFace(side: Enum.NormalId): Face
	-- Its part is set when there is one.
	local holder = Instance.new("Part")
	local gui = Kit.screen(holder, BOARD_PIXELS)
	holder:Destroy()
	gui.Name = `HuntBoard{side.Name}`
	gui.Adornee = nil
	gui.Face = side
	gui.Enabled = false
	local back = Kit.backing(gui, BOARD_W, BOARD_H)
	Kit.text(back, 14, 6, 240, 26, 25, Kit.WHITE).Text = "TODAY'S WORD"
	local word = Kit.text(back, 14, 28, 240, 70, 70, KEY)
	word.Name = "Word"
	word.TextWrapped = false
	Kit.fit(word)
	Kit.text(back, 14, 98, 240, 24, 23, Kit.WHITE).Text = "ON DUTY"
	local names: { TextLabel } = {}
	for index = 1, 2 do
		local label = Kit.text(back, 14, 119 + (index - 1) * 48, 240, 50, 50, KEY)
		label.Name = `Name{index}`
		label.TextWrapped = false
		Kit.fit(label)
		names[index] = label
	end
	Kit.frame(back, 262, 10, 2, TRACE_Y - 20, Kit.DIM, 0.4)
	Kit.frame(back, 10, TRACE_Y - 6, BOARD_W - 20, 2, Kit.DIM, 0.4)
	local rows = {}
	for index = 1, #HuntDay.SITES do
		local row = Kit.frame(back, 270, 4 + (index - 1) * 71, 244, 69, Kit.RED, 1)
		row.Name = `Place{index}`
		corner(row, 6)
		local name = Kit.text(row, 10, 8, 186, 52, 46, KEY)
		name.Name = "Name"
		name.TextWrapped = false
		Kit.fit(name)
		local mark = Kit.centered(row, 196, 4, 46, 60, 56, Kit.WHITE)
		mark.Name = "Mark"
		local here = Kit.text(row, 10, 39, 228, 28, 28, Kit.INK)
		here.Name = "Here"
		here.Text = "EON IS HERE"
		local strike = Kit.frame(row, 4, 32, 192, 6, Kit.RED)
		strike.Name = "Strike"
		rows[index] = { back = row, name = name, mark = mark, here = here, strike = strike }
	end
	Kit.text(back, 14, TRACE_Y, 110, 30, 26, Kit.WHITE).Text = "TRACE"
	local dots: { Frame } = {}
	for index = 1, #HuntDay.PLUGS * HuntDay.DOTS do
		local group = (index - 1) // HuntDay.DOTS
		local dot = Kit.frame(back, 122 + (index - 1) * 31 + group * 8, TRACE_Y + 5, 24, 20, Kit.ROW)
		dot.Name = `Dot{index}`
		corner(dot, 5)
		dots[index] = dot
	end
	-- What EON can still do. Struck out once its plug is.
	local plugs: { [string]: Lamp } = {}
	for index, plug in HuntDay.PLUGS do
		local f = Kit.frame(back, 14 + (index - 1) * 168, PLUGS_Y, 160, 40, Kit.INK, 1)
		f.Name = plug
		local bulb = Kit.frame(f, 0, 13, 14, 14, Kit.RED)
		corner(bulb, 7)
		local label = Kit.text(f, 22, 3, 134, 34, 32, Kit.WHITE)
		label.TextWrapped = false
		label.Text = plug
		local strike = Kit.frame(f, 18, 18, if plug == "EYES" then 78 else 104, 4, Kit.RED)
		strike.Name = "Strike"
		plugs[plug] = { bulb = bulb, label = label, strike = strike }
	end
	return { gui = gui, word = word, names = names, rows = rows, plugs = plugs, dots = dots }
end

local function startBoard(room: Instance, round: Instance)
	local faces = { makeFace(Enum.NormalId.Front), makeFace(Enum.NormalId.Back) }
	local part: Instance? = nil

	-- White for a moment, twice, then its own colour.
	local function flash(label: TextLabel)
		label.TextColor3 = Kit.WHITE
		local info = if isReduced() then TweenInfo.new(1.5) else TweenInfo.new(0.5, Enum.EasingStyle.Sine, Enum.EasingDirection.In, 3)
		TweenService:Create(label, info, { TextColor3 = KEY }):Play()
	end
	-- Sets it, and flashes it if that is news.
	local function write(label: TextLabel, text: string, isNews: boolean)
		if label.Text ~= text then
			label.Text = text
			if isNews then
				flash(label)
			end
		end
	end

	local lastShift: number? = nil
	local lastMarks: { [string]: string } = {}
	local function draw()
		local view = HuntHud.view(round:GetAttribute("Hunt"))
		local data = decode(round:GetAttribute("HuntBoard"))
		local isLit = view ~= nil and data ~= nil and part ~= nil
		for _, face in faces do
			face.gui.Enabled = isLit
		end
		if not view or not data then
			lastShift = nil
			table.clear(lastMarks)
			return
		end
		local board: Board = { word = tostring(data.word or ""), names = list(data.names), shift = number(data.shift, 0) }
		local isNews = lastShift ~= nil and lastShift ~= board.shift
		local marks = HuntHud.marks(view)
		for _, face in faces do
			write(face.word, board.word, isNews)
			for index, dot in face.dots do
				dot.Visible = index <= view.most
				dot.BackgroundColor3 = if index > view.trace then Kit.ROW
					elseif index <= view.trace // HuntDay.DOTS * HuntDay.DOTS then Kit.GREEN
					else Kit.CYAN
			end
			for plug, lamp in face.plugs do
				local isIn = HuntHud.isIn(view, plug)
				lamp.bulb.BackgroundColor3 = if isIn then Kit.RED else Kit.ROW
				lamp.label.TextTransparency = if isIn then 0 else 0.5
				lamp.strike.Visible = not isIn
			end
			for index, label in face.names do
				write(label, board.names[index] or "", isNews)
			end
			for index, info in marks do
				local row = face.rows[index]
				local isHere, isOut = info.mark == "Here", info.mark == "Out"
				row.name.Text = info.name
				row.name.Position = UDim2.fromOffset(10, if isHere then 0 else 8)
				row.name.Size = UDim2.fromOffset(if isHere then 226 else 186, if isHere then 41 else 52)
				row.back.BackgroundTransparency = if isHere then 0 else 1
				row.mark.Visible = not isHere
				row.mark.Text = if isOut then "X" else "?"
				row.mark.TextColor3 = if isOut then Kit.RED else Kit.WHITE
				row.here.Visible = isHere
				row.strike.Visible = isOut
				row.name.TextTransparency = if isOut then 0.25 else 0
				local isNew = lastMarks[info.name] ~= nil and lastMarks[info.name] ~= info.mark
				if isHere then
					row.name.TextColor3 = Kit.INK
				elseif isNew then
					flash(row.name)
				elseif lastMarks[info.name] == nil then
					row.name.TextColor3 = KEY
				end
				if isHere and isNew and not isReduced() then
					row.back.BackgroundColor3 = Kit.WHITE
					TweenService:Create(row.back, TweenInfo.new(0.5, Enum.EasingStyle.Sine, Enum.EasingDirection.In, 3), { BackgroundColor3 = Kit.RED }):Play()
				end
			end
		end
		for _, info in marks do
			lastMarks[info.name] = info.mark
		end
		lastShift = board.shift
	end

	-- The server makes the part. It may come late, or never.
	local function attach(child: Instance)
		if child.Name == "HuntBoard" and child:IsA("BasePart") then
			part = child
			for _, face in faces do
				face.gui.Adornee = child
			end
			draw()
		end
	end
	room.ChildAdded:Connect(attach)
	local found = room:FindFirstChild("HuntBoard")
	if found then
		attach(found)
	end
	-- Both change together at the start of a shift.
	local isWaiting = false
	local function drawSoon()
		if not isWaiting then
			isWaiting = true
			task.defer(function()
				isWaiting = false
				draw()
			end)
		end
	end
	round:GetAttributeChangedSignal("Hunt"):Connect(drawSoon)
	round:GetAttributeChangedSignal("HuntBoard"):Connect(drawSoon)
	draw()
end

-- The guards shoot back, so on a day Roblox's own health bar is allowed. It
-- only shows on somebody who is hurt.
local function startHealth(round: Instance)
	local isShown = false
	local function read()
		local isOn = (round:GetAttribute("Hunt") or "") ~= ""
		if isOn ~= isShown then
			isShown = isOn
			pcall(function()
				StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Health, isOn)
			end)
		end
	end
	round:GetAttributeChangedSignal("Hunt"):Connect(read)
	task.delay(3, read) -- after Hud.luau has put all of them away
end

local started = false
function HuntHud.start(room: Instance, round: Instance)
	if started then
		return
	end
	started = true
	startStrip(round)
	startNews(round)
	startCall(round)
	startBoard(room, round)
	startHealth(round)
end

return HuntHud
