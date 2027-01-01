--!strict
-- The big wall on a hunting day: a survey map of the country with EON on it, and
-- only what somebody in the hall has to know. One place for each thing:
--
--   TOP     how far the trace is, a notch for every plug still in, and how many
--           plugs that puts in reach. Up here no desk stands in front of it
--   MAP     the three places, and the small ones that EON slips away to. The red circle
--           is as near as the trace has come: it is somewhere in it. One that is out goes dim, and where EON is there is
--           the only red on the wall, with the road to it. A road that EON has blocked
--           has a cross on it, one that it only watches a ring, and the line goes the
--           other way
--   LEFT    what EON can still do. Struck out once its plug is
--   And what else it has learned (shared/Habits.luau), once it is found: under the
--   trace, what coming with so many plugs in reach means, and on the left which plug
--   is locked
--   RIGHT   who is on duty, for a call, in the only amber. The word is in the code book
--           (CodeBook.luau). Under it how many days are won
--
-- HuntHud.luau reads the round and calls draw. The page is MapWall.luau's, and it
-- is drawn the first time a hunt is on. After that only colours and words change.

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage.Shared.Config)
local Days = require(ReplicatedStorage.Shared.Days)
local HidePlaces = require(ReplicatedStorage.Shared.HidePlaces)
local HuntDay = require(ReplicatedStorage.Shared.HuntDay)
local HuntMap = require(ReplicatedStorage.Shared.HuntMap)
local PlugNames = require(ReplicatedStorage.Shared.PlugNames)
local Search = require(ReplicatedStorage.Shared.Search)
local Tricks = require(ReplicatedStorage.Shared.Tricks)
local Kit = require(script.Parent.ScreenKit)
local TrickWall = require(script.Parent.TrickWall)

local W, H = 1680, 480
local TALL = math.ceil((HuntMap.Z1 - HuntMap.Z0) * HuntMap.SCALE) -- all of the country, of which it shows H

local INK = Color3.fromRGB(5, 8, 11)
local PAPER = Color3.fromRGB(214, 224, 230) -- what is read
local QUIET = Color3.fromRGB(120, 135, 145) -- captions
local GONE = Color3.fromRGB(74, 86, 94) -- what no longer matters
local UNLIT = Color3.fromRGB(28, 36, 42)
local AMBER = Color3.fromRGB(255, 196, 92)
local RED = Color3.fromRGB(255, 58, 44)
local LAND, WATER, SHORE = Color3.fromRGB(17, 24, 25), Color3.fromRGB(10, 27, 39), Color3.fromRGB(38, 72, 90)
local HIGH, HIGH_STRONG = Color3.fromRGB(42, 55, 56), Color3.fromRGB(68, 84, 84)
local ROAD, ROOF = Color3.fromRGB(120, 130, 132), Color3.fromRGB(66, 76, 78)

-- The map's own middle, between the words.
local BAR_X, BAR_Y, BAR_W, BAR_H = 372, 64, 936, 13
local GROUP_GAP, DOT_GAP = 12, 3
local LEFT_X, RIGHT_X, SIDE_W = 44, 1352, 300
local TAG_W, TAG_H = 190, 58

export type State = {
	trace: number,
	most: number,
	ready: number,
	isSilent: boolean?, -- the line is cut: nothing can be traced
	places: { { name: string, mark: "Unknown" | "Out" | "Here" } },
	hasPlug: { [string]: boolean },
	wins: number,
	names: { string },
	prep: Prep?, -- what EON has ready where it is
	isNet: boolean?, -- with the small places of shared/HidePlaces.luau
	fix: Fix?, -- the circle it is in
	heard: string?, -- what was heard there: a key of Search.SOUNDS
	clues: { Tricks.Clue }?, -- with that, all they know about it (TrickWall.luau)
}
export type Fix = { x: number, z: number, r: number }
export type Prep = { watched: string?, shut: string?, count: number?, how: string?, locked: string? }
export type Wall = { draw: (state: State, isNews: boolean) -> (), forget: () -> () }

local HuntWall = {}
HuntWall.AMBER = AMBER

-- What the trace is worth, in words.
function HuntWall.reach(ready: number, isSilent: boolean?): string
	return if isSilent then "NO LINE, NO TRACE" elseif ready <= 0 then "NOT FOUND YET" elseif ready == 1 then "1 PLUG IN REACH" else `{ready} PLUGS IN REACH`
end

-- What it means to come with as many as they always do.
function HuntWall.warning(prep: Prep?): string
	if not prep or not prep.count then
		return ""
	end
	local with = if prep.count == 1 then "GO WITH 1" else `GO WITH {prep.count}`
	return `{with}: {if prep.how == "Gone" then "IT RUNS" elseif prep.how == "Sealed" then "ONE IS SEALED" else "MORE GUARDS"}`
end

-- A place for every dot of the trace: x and width. One group for each plug that is
-- still in, so with fewer plugs the dots get wider.
function HuntWall.dots(most: number): { { number } }
	local groups = math.max(1, most // HuntDay.DOTS)
	local wide = (BAR_W - GROUP_GAP * (groups - 1)) / groups
	local step = (wide + DOT_GAP) / HuntDay.DOTS
	local places = {}
	for group = 0, groups - 1 do
		for index = 0, HuntDay.DOTS - 1 do
			table.insert(places, { BAR_X + group * (wide + GROUP_GAP) + index * step, step - DOT_GAP })
		end
	end
	return places
end

local function round(target: Instance)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = target
end

local function disc(parent: Instance, x: number, y: number, radius: number, color: Color3, clear: number?): Frame
	local f = Kit.frame(parent, x - radius, y - radius, radius * 2, radius * 2, color, clear)
	round(f)
	return f
end

local function line(parent: Instance, studs: { number }, color: Color3, thickness: number)
	for _, piece in HuntMap.split(studs) do
		local points = table.create(#piece)
		for index = 1, #piece, 2 do
			points[index], points[index + 1] = HuntMap.toWall(piece[index], piece[index + 1])
		end
		Kit.path(parent, points, color, thickness)
	end
end

local function box(parent: Instance, b: HuntMap.Box, grow: number, color: Color3)
	local x, y = HuntMap.toWall(b.x - b.wide / 2, b.z - b.deep / 2)
	Kit.frame(parent, x - grow, y - grow, b.wide * HuntMap.SCALE + grow * 2, b.deep * HuntMap.SCALE + grow * 2, color)
end

-- The country, once. Without the wide map there is none, only the way to each place.
local function drawCountry(parent: Instance)
	local land = Kit.layer(parent, W, TALL, 1)
	if Config.WideMap then
		for _, height in HuntMap.heights() do
			line(land, height.points, if height.isStrong then HIGH_STRONG else HIGH, 1.3)
		end
		for _, water in HuntMap.water() do
			box(land, water, 2, SHORE)
		end
		for _, water in HuntMap.water() do
			box(land, water, 0, WATER)
		end
	end
	local roads = Kit.layer(parent, W, TALL, 2)
	if Config.WideMap then
		for _, road in HuntMap.roads() do
			line(roads, road, ROAD, 2.6)
		end
		for _, house in HuntMap.houses() do
			box(roads, house, 0, ROOF)
		end
	else
		for _, mark in HuntMap.MARKS do
			line(roads, HuntMap.route(mark), ROAD, 2.6)
		end
	end
end

-- Dark over one edge of the map, so that words can be read on it.
local function shade(parent: Instance, x: number, y: number, w: number, h: number, turn: number, from: number, to: number)
	local f = Kit.frame(parent, x, y, w, h, INK)
	f.ZIndex = 3
	local fade = Instance.new("UIGradient")
	fade.Rotation = turn
	fade.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, from),
		NumberSequenceKeypoint.new(0.62, if from < to then from else (from + to) / 2),
		NumberSequenceKeypoint.new(1, to),
	})
	fade.Parent = f
end

local function isReduced(): boolean
	return GuiService.ReducedMotionEnabled
end

-- White for a moment, three times, then its own colour.
local function flash(label: TextLabel, color: Color3)
	label.TextColor3 = Color3.new(1, 1, 1)
	local info = if isReduced() then TweenInfo.new(1.5) else TweenInfo.new(0.5, Enum.EasingStyle.Sine, Enum.EasingDirection.In, 3)
	TweenService:Create(label, info, { TextColor3 = color }):Play()
end

type Place = { ways: { [string]: { route: Frame, shut: Frame, watched: Frame } }, name: TextLabel, ring: Frame, edge: UIStroke, here: Frame, halo: Frame, tag: Frame, last: string }

function HuntWall.new(page: Frame): Wall
	page.BackgroundColor3 = LAND
	page.ClipsDescendants = true
	-- Two sheets that move together when EON is far in the south: the country, and what is
	-- marked on it. The words beside it stay where they are.
	local country = Kit.layer(page, W, TALL, 1)
	country.Name = "Country"
	drawCountry(country)
	local marked = Kit.layer(page, W, TALL, 4)
	marked.Name = "Marked"
	shade(page, 0, 0, 470, H, 0, 0.04, 1)
	shade(page, W - 470, 0, 470, H, 0, 1, 0.04)
	shade(page, 0, 0, W, 120, 90, 0, 1)
	local top = Kit.layer(page, W, H, 6)
	local pins = Kit.layer(marked, W, TALL, 1)
	local red = Kit.layer(marked, W, TALL, 2)

	local baseX, baseY = HuntMap.toWall(HuntMap.BASE.x, HuntMap.BASE.z)
	Kit.frame(pins, baseX - 8, baseY - 8, 16, 16, PAPER)
	Kit.text(pins, baseX + 38, baseY - 16, 90, 32, 28, PAPER).Text = "BASE"

	local places: { [string]: Place } = {}
	for _, mark in HuntMap.MARKS do
		local x, y = HuntMap.toWall(mark.x, mark.z)
		local ring = disc(pins, x, y, 9, INK)
		local edge = Kit.stroke(ring, PAPER, 0, 3)
		local name = Kit.text(pins, if mark.isNameLeft then x - 224 else x + 20, y - 20, 204, 40, 36, PAPER)
		name.Name = mark.name
		name.TextXAlignment = if mark.isNameLeft then Enum.TextXAlignment.Right else Enum.TextXAlignment.Left
		name.Text = mark.name
		local here = Kit.layer(red, W, TALL)
		here.Name = `Here{mark.name}`
		here.Visible = false
		local ways: { [string]: { route: Frame, shut: Frame, watched: Frame } } = {}
		for _, way in if Config.WideMap then { "JUMP", "ROUND" } else { "JUMP" } do
			local route, shut, watched = Kit.layer(here, W, TALL), Kit.layer(here, W, TALL), Kit.layer(here, W, TALL)
			route.Name, shut.Name, watched.Name = `Route{way}`, `Shut{way}`, `Watched{way}`
			route.Visible, shut.Visible, watched.Visible = way == "JUMP", false, false
			line(route, HuntMap.route(mark, way == "ROUND"), RED, 6)
			if Config.WideMap then
				local at = HuntMap.crossing(mark, way)
				for _, bar in HuntMap.cross(at, 20) do
					line(shut, bar, INK, 15)
				end
				for _, bar in HuntMap.cross(at, 20) do
					line(shut, bar, RED, 8)
				end
				local px, py = HuntMap.toWall(at.x, at.z)
				Kit.stroke(disc(watched, px, py, 13, INK, 1), RED, 0, 4)
			end
			ways[way] = { route = route, shut = shut, watched = watched }
		end
		local halo = disc(here, x, y, 23, RED, 0.75)
		disc(here, x, y, 11, RED)
		local tag = Kit.frame(here, if mark.isNameLeft then x - 36 - TAG_W else x + 36, y - TAG_H / 2 - (mark.lift or 0), TAG_W, TAG_H, RED)
		local label = Kit.centered(tag, 6, 0, TAG_W - 12, TAG_H, 52, INK)
		Kit.fit(label)
		label.Text = mark.name
		places[mark.name] = { ways = ways, name = name, ring = ring, edge = edge, here = here, halo = halo, tag = tag, last = "" }
	end

	-- The small ones: a dot, and the name under it.
	local others = Kit.layer(pins, W, TALL)
	others.Name = "Others"
	others.Visible = false
	for _, info in if Config.WideMap then HidePlaces.LIST else {} do
		local x, y = HuntMap.toWall(info.x, info.z)
		local ring = disc(others, x, y, 6, INK)
		local edge = Kit.stroke(ring, PAPER, 0, 2.5)
		local name = Kit.centered(others, x - 90, y + 9, 180, 28, 25, PAPER)
		name.Name = info.name
		name.TextWrapped = false
		name.Text = info.name
		local here = Kit.layer(red, W, TALL)
		here.Name = `Here{info.name}`
		here.Visible = false
		local halo = disc(here, x, y, 23, RED, 0.75)
		disc(here, x, y, 11, RED)
		local wide = 28 + 21 * #info.name
		local tag = Kit.frame(here, math.min(x - wide / 2, RIGHT_X - wide - 12), y - 28 - TAG_H, wide, TAG_H, RED)
		local label = Kit.centered(tag, 6, 0, wide - 12, TAG_H, 46, INK)
		Kit.fit(label)
		label.Text = info.name
		places[info.name] = { ways = {}, name = name, ring = ring, edge = edge, here = here, halo = halo, tag = tag, last = "" }
	end
	-- As near as the trace has come.
	local circle = disc(pins, 0, 0, 10, RED, 0.9)
	circle.Name = "Circle"
	circle.Visible = false
	Kit.stroke(circle, RED, 0, 5)

	Kit.text(top, BAR_X, 22, 300, 36, 30, QUIET).Text = "TRACE"
	local reach = Kit.text(top, BAR_X + BAR_W - 520, 20, 520, 38, 36, PAPER)
	reach.Name = "Reach"
	reach.TextXAlignment = Enum.TextXAlignment.Right
	local dots: { Frame } = {}
	for index = 1, #HuntDay.PLUGS * HuntDay.DOTS do
		local dot = Kit.frame(top, 0, BAR_Y, 10, BAR_H, UNLIT)
		dot.Name = `Dot{index}`
		dots[index] = dot
	end

	local warning = Kit.text(top, BAR_X, BAR_Y + BAR_H + 5, 400, 32, 28, PAPER)
	warning.Name = "Warning"
	warning.TextWrapped = false
	local showClues = TrickWall.new(top, pins, BAR_X, BAR_Y + BAR_H + 5, BAR_W)

	Kit.text(top, LEFT_X, 24, SIDE_W, 30, 28, QUIET).Text = "EON STILL HAS"
	local plugs: { [string]: { label: TextLabel, strike: Frame, lock: TextLabel } } = {}
	for index, plug in HuntDay.PLUGS do
		local y = 50 + (index - 1) * 68
		local label = Kit.text(top, LEFT_X, y, SIDE_W, 70, 66, PAPER)
		label.Name = plug
		label.Text = PlugNames.BY[plug].sign
		local strike = Kit.frame(top, LEFT_X - 4, y + 33, 34 * #PlugNames.BY[plug].sign + 8, 5, GONE)
		strike.Name = `Strike{plug}`
		local lock = Kit.text(top, LEFT_X + (if plug == "RADAR" then 148 else 204), y + 23, 120, 28, 24, PAPER)
		lock.Name = `Lock{plug}`
		lock.TextWrapped = false
		lock.Text = "NOT FIRST"
		lock.Visible = false
		plugs[plug] = { label = label, strike = strike, lock = lock }
	end

	Kit.text(top, RIGHT_X, 24, SIDE_W, 30, 28, QUIET).Text = "ON DUTY"
	local names: { TextLabel } = {}
	for index = 1, 2 do
		local label = Kit.text(top, RIGHT_X, 50 + (index - 1) * 68, SIDE_W, 70, 66, AMBER)
		label.Name = `Name{index}`
		label.TextWrapped = false
		Kit.fit(label)
		names[index] = label
	end
	Kit.text(top, RIGHT_X, 200, SIDE_W, 30, 28, QUIET).Text = "DAYS WON"
	local wins = Kit.text(top, RIGHT_X, 226, SIDE_W, 70, 66, PAPER)
	wins.Name = "Wins"

	for _, item in page:GetDescendants() do
		if item:IsA("TextLabel") then
			item.FontFace = Kit.WALL
		end
	end

	local lastTrace, lastMost = -1, -1
	local wasFixed = false
	local looksAt = 0
	local function write(label: TextLabel, text: string, isNews: boolean)
		if label.Text ~= text then
			label.Text = text
			if isNews then
				flash(label, AMBER)
			end
		end
	end

	local wall = {}
	function wall.draw(state: State, isNews: boolean)
		wins.Text = `{state.wins} OF {Days.WINS_NEEDED}`
		for index, label in names do
			write(label, state.names[index] or "", isNews)
		end
		local prep = state.prep
		for plug, one in plugs do
			local isIn = state.hasPlug[plug] == true
			one.label.TextColor3 = if isIn then PAPER else GONE
			one.strike.Visible = not isIn
			one.lock.Visible = isIn and prep ~= nil and prep.locked == plug
		end
		showClues(state.clues)
		warning.Text = if state.clues then "" elseif state.heard and not prep then `HEARD: {string.upper((string.gsub(Search.SOUNDS[state.heard], "%.$", "")))}` else HuntWall.warning(prep)

		reach.Text = HuntWall.reach(state.ready, state.isSilent)
		reach.TextColor3 = if state.ready > 0 then PAPER else QUIET
		local spots = HuntWall.dots(state.most)
		local isSame = lastMost == state.most
		for index, dot in dots do
			local spot = spots[index]
			dot.Visible = spot ~= nil
			if not spot then
				continue
			end
			dot.Position = UDim2.fromOffset(spot[1], BAR_Y)
			dot.Size = UDim2.fromOffset(spot[2], BAR_H)
			local isLit = index <= state.trace
			if isSame and not isLit and index <= lastTrace then
				-- One that is gone is red for a moment.
				dot.BackgroundColor3 = RED
				TweenService:Create(dot, TweenInfo.new(1), { BackgroundColor3 = UNLIT }):Play()
			else
				dot.BackgroundColor3 = if isLit then PAPER else UNLIT
			end
		end
		lastTrace, lastMost = state.trace, state.most
		-- Under the dots of the plug it is about.
		local first = if prep and prep.count then spots[(prep.count - 1) * HuntDay.DOTS + 1] else nil
		if first then
			local isLast = first[1] + 400 > BAR_X + BAR_W
			warning.TextXAlignment = if isLast then Enum.TextXAlignment.Right else Enum.TextXAlignment.Left
			warning.Position = UDim2.fromOffset(if isLast then BAR_X + BAR_W - 400 else first[1], BAR_Y + BAR_H + 5)
		end

		if not first then
			warning.TextXAlignment = Enum.TextXAlignment.Left
			warning.Position = UDim2.fromOffset(BAR_X, BAR_Y + BAR_H + 5)
		end

		others.Visible = state.isNet == true
		local fix = state.fix
		local look = if fix and Config.WideMap then HuntMap.look(fix.z, fix.r) else 0
		for _, info in state.places do
			if info.mark == "Here" then
				for _, place in if Config.WideMap then HidePlaces.LIST else {} do
					if place.name == info.name then
						look = HuntMap.look(place.z, 0)
					end
				end
			end
		end
		if look ~= looksAt then
			looksAt = look
			for _, sheet in { country, marked } do
				local goal = { Position = UDim2.fromOffset(0, -look) }
				if isReduced() then
					sheet.Position = goal.Position
				else
					TweenService:Create(sheet, TweenInfo.new(1.6, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut), goal):Play()
				end
			end
		end
		circle.Visible = fix ~= nil
		if fix then
			local x, y = HuntMap.toWall(fix.x, fix.z)
			local r = fix.r * HuntMap.SCALE
			local goal = { Position = UDim2.fromOffset(x - r, y - r), Size = UDim2.fromOffset(r * 2, r * 2) }
			if wasFixed and not isReduced() then
				TweenService:Create(circle, TweenInfo.new(0.8, Enum.EasingStyle.Quad), goal):Play()
			else
				circle.Position, circle.Size = goal.Position, goal.Size
			end
		end
		wasFixed = fix ~= nil

		for _, info in state.places do
			local place = places[info.name]
			if place and info.mark == "Here" then
				local shut = if prep then prep.shut else nil
				for way, one in place.ways do
					one.shut.Visible = shut == way
					one.watched.Visible = prep ~= nil and prep.watched == way
					one.route.Visible = if way == "JUMP" then shut ~= "JUMP" else shut == "JUMP"
				end
			end
			if not place or place.last == info.mark then
				continue
			end
			local isHere, isOut = info.mark == "Here", info.mark == "Out"
			local isNew = place.last ~= ""
			place.last = info.mark
			place.here.Visible = isHere
			place.name.Visible = not isHere
			place.ring.Visible = not isHere
			place.edge.Color = if isOut then GONE else PAPER
			if isNew and not isHere then
				flash(place.name, if isOut then GONE else PAPER)
			else
				place.name.TextColor3 = if isOut then GONE else PAPER
			end
			if isHere and isNew then
				-- It is found: the name comes out of white, and the mark beats three times.
				place.tag.BackgroundColor3 = Color3.new(1, 1, 1)
				local info_ = if isReduced() then TweenInfo.new(1.5) else TweenInfo.new(0.5, Enum.EasingStyle.Sine, Enum.EasingDirection.In, 3)
				TweenService:Create(place.tag, info_, { BackgroundColor3 = RED }):Play()
				if not isReduced() then
					place.halo.BackgroundTransparency = 0
					TweenService:Create(place.halo, info_, { BackgroundTransparency = 0.75 }):Play()
				end
			end
		end
	end
	-- The next day starts clean, with nothing to flash about.
	function wall.forget()
		lastTrace, lastMost = -1, -1
		for _, place in places do
			place.last = ""
		end
	end
	return wall
end

return HuntWall
