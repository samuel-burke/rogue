--!strict
-- What the grind looks like (server/Rewards.luau). Small, and never while there is work:
--
--   the main menu     the next vehicle and how far it is, in the corner. Press it for all
--                     of them in their order, and for the skins. A case waits above it
--   between two days  the same line under the card of the day, with what the day brought
--   the end of a game the same again
--
-- and the sound of an epic or a legendary gun in the hands of whoever has one.
--
--   Rewards.start(round)    before the menu opens (init.client.luau)

local GuiService = game:GetService("GuiService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")

local Shared = game:GetService("ReplicatedStorage").Shared
local Salvage = require(Shared.Salvage)
local Skins = require(Shared.Skins)
local GunSound = require(script.Parent.GunSound)
local Kit = require(script.Parent.ScreenKit)
local Paint = require(script.Parent.Paint)

local TALL = 400 -- as Menu.luau
local WIDE, LINE = 300, 54
local SPIN_SECONDS, SPIN_STEP = 1.5, 0.09

local player = Players.LocalPlayer
local Rewards = {}
local isStarted = false

Rewards.TINT = { Standard = Kit.WHITE, Rare = Kit.CYAN, Epic = Color3.fromRGB(190, 134, 255), Legendary = Kit.AMBER } :: { [string]: Color3 }
local TINT = Rewards.TINT
-- What a slot is called. "Vehicle" is what no salvage opens: the army truck, the town's cars.
local SLOT_NAMES: { [string]: string } = { Sidearm = "SIDEARM", Rifle = "RIFLE", Shotgun = "SHOTGUN", Vehicle = "OTHER CARS" }
for _, step in Salvage.ORDER do
	SLOT_NAMES[step.kind] = step.title
end

-- SOUND ----------------------------------------------------------------------------

-- Recordings the game has and has measured (shared/SoundLevels.luau), at another speed and
-- two at once. NOBODY HAS LISTENED TO THESE YET.
local SHOTS: { [string]: any } = {
	-- The Beretta, slow and big. Metal Impact 3, short and high: it rings
	LastWord = { ids = { 9114692325, 9114693911 }, volume = 0.85, cut = 1.1, speed = 0.7, copies = 2, spare = "Soft" },
	LastWordRing = { ids = { 9116669896 }, volume = 0.16, cut = 0.45, speed = 1.7, copies = 2 },
	-- The silenced one, low. Lightning Flashes Quick Electrical Bursts 11, a tick of it
	Nightjar = { ids = { 138728682241099, 83499239189264 }, volume = 0.75, cut = 0.34, speed = 0.78, copies = 3 },
	NightjarArc = { ids = { 9116276051 }, volume = 0.12, cut = 0.1, speed = 1.7, copies = 3 },
	-- 12 Gauge Shotgun 1, slow. Earthquake Explosion 3 behind it, far off
	Thunderhead = { ids = { 9112910429 }, volume = 1, cut = 1.5, speed = 0.74, copies = 2, spare = "Soft" },
	ThunderheadRoll = { ids = { 9114224432 }, volume = 0.3, cut = 1.9, speed = 0.75, copies = 2 },
}
for name, entry in SHOTS do
	GunSound.SOUNDS[name] = entry
end
require(script.Parent.MoreShots).add(GunSound.SOUNDS)
local LegendaryShots = require(script.Parent.LegendaryShots)
LegendaryShots.add(GunSound.SOUNDS)
task.defer(LegendaryShots.start, player)
local GUNS: { [string]: boolean } = { Sidearm = true, Rifle = true, Shotgun = true }

local play = GunSound.play
GunSound.play = function(name: string, share: number?, speed: number?)
	-- The kite fires the sidearm's sound at a speed of its own (Kite.luau). That is not a gun.
	local skin = if GUNS[name] and speed == nil then Skins.get(player:GetAttribute(Skins.attribute(name))) else nil
	-- Every gun has a file of its own, for all that it does, in every paint.
	local hand = player:GetAttribute("InHand")
	local isShot = GUNS[name] == true
	local kind = if isShot then (if speed == nil then name else nil) elseif type(hand) == "string" and GUNS[hand] then hand else nil
	local held = if kind then Skins.get(player:GetAttribute(Skins.attribute(kind))) else nil
	local look = if held and held.model then held.model else kind
	if LegendaryShots.play(look, name, share, speed, GunSound.isLast) then
		-- What is special about a paint goes over the gun's own shot, which is its second sound
		-- and on. Its first was a short one of its own, and too thin to hear (Samuel, Jan 1).
		if isShot and held and held.sounds and not held.model then
			for index, sound in held.sounds do
				if index > 1 then
					play(sound.name, (share or 1) * (sound.share or 1), sound.speed)
				end
			end
		end
		return
	end
	if not skin or not skin.sounds then
		play(LegendaryShots.of(name, held and held.model), share, speed)
		return
	end
	for _, sound in skin.sounds do
		play(sound.name, (share or 1) * (sound.share or 1), sound.speed)
	end
end

-- READING ---------------------------------------------------------------------------------

local function decode(text: unknown): any
	if type(text) ~= "string" or text == "" then
		return nil
	end
	local ok, value = pcall(function()
		return HttpService:JSONDecode(text)
	end)
	return if ok and type(value) == "table" then value else nil
end

-- What the line says. Apart from the drawing, for the tests.
export type Words = { title: string, count: string, share: number, note: string, isGood: boolean }
function Rewards.words(own: any, news: any?): Words
	local opened = if news and type(news.opened) == "table" then news.opened else {}
	local step = Salvage.ORDER[own.tier + 1]
	local notes = {}
	if news and (news.gained or 0) > 0 then
		table.insert(notes, `+{news.gained} SALVAGE`)
	end
	if news and news.case == true then
		table.insert(notes, "A CASE ON THE MENU")
	end
	local title = if #opened > 0 then `{opened[#opened]} UNLOCKED` elseif step then `NEXT: {step.title}` else "EVERY VEHICLE IS YOURS"
	return {
		title = title,
		count = if step then `{own.got} / {own.need}` else "",
		share = if step and own.need > 0 then math.clamp(own.got / own.need, 0, 1) else 1,
		note = table.concat(notes, "   "),
		isGood = #opened > 0,
	}
end

-- What of this slot they have, the plain one first.
function Rewards.choices(own: any, slot: string): { string }
	local list = { "" }
	for _, skin in if slot == "Vehicle" then Skins.OLD else Skins.LIST do
		if skin.slot == slot and type(own.owned) == "table" and table.find(own.owned, skin.id) then
			table.insert(list, skin.id)
		end
	end
	return list
end

-- The vehicles somebody may paint: those they may drive. The cars that are everybody's come
-- last, and only for who has an old skin, because nothing new goes on them.
function Rewards.vehicles(own: any): { string }
	local list = {}
	for index, step in Salvage.ORDER do
		if index <= own.tier then
			table.insert(list, step.kind)
		end
	end
	if #Rewards.choices(own, "Vehicle") > 1 then
		table.insert(list, "Vehicle")
	end
	return list
end

-- What the case says: over the name, and the name.
function Rewards.news(news: any): (string, string)
	local skin = Skins.get(news.id)
	if not skin then
		return `NO NEW {string.upper(tostring(news.rarity))} SKIN FOR NOW`, `+{news.salvage} SALVAGE`
	end
	local name = SLOT_NAMES[skin.slot]
	return `{string.upper(skin.rarity)} {if (skin.sheet or skin.model) and table.find(Skins.GUNS, skin.slot) then name else name .. " PAINT"}`, skin.name
end

-- DRAWING ---------------------------------------------------------------------------------

local function corner(target: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = target
end

local function screen(name: string, order: number): (ScreenGui, Frame)
	local gui = Instance.new("ScreenGui")
	gui.Name = name
	gui.DisplayOrder = order
	gui.ResetOnSpawn = false
	gui.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Enabled = false
	gui.Parent = player:WaitForChild("PlayerGui")
	-- Always TALL high to whatever is in it, as the menu is.
	local area = Kit.frame(gui, 0, 0, 0, 0, Kit.BACK, 1)
	local scale = Instance.new("UIScale")
	scale.Scale = 1
	scale.Parent = area
	local function fit()
		local real = gui.AbsoluteSize
		if real.X >= 1 and real.Y >= 1 then
			local by = math.clamp(math.min(real.Y / TALL, real.X / 700), 0.5, 1.8)
			scale.Scale = by
			area.Size = UDim2.fromOffset(real.X / by, real.Y / by)
		end
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	fit()
	return gui, area
end

type Line = { holder: Frame, draw: (Words) -> () }
local function buildLine(parent: Instance): Line
	local holder = Kit.frame(parent, 0, 0, WIDE, LINE, Kit.INK, 0.12)
	corner(holder, 8)
	local edge = Kit.stroke(holder, Kit.CYAN, 0.7)
	local title = Kit.text(holder, 12, 6, WIDE - 110, 20, 16, Kit.WHITE)
	title.TextWrapped = false
	local count = Kit.text(holder, WIDE - 102, 6, 90, 20, 15, Kit.DIM)
	count.TextXAlignment = Enum.TextXAlignment.Right
	local back = Kit.frame(holder, 12, 30, WIDE - 24, 6, Kit.ROW)
	corner(back, 3)
	local fill = Kit.frame(back, 0, 0, 0, 6, Kit.AMBER)
	corner(fill, 3)
	local note = Kit.text(holder, 12, 40, WIDE - 24, 16, 13, Kit.AMBER)
	note.TextWrapped = false
	return {
		holder = holder,
		draw = function(words: Words)
			title.Text, count.Text, note.Text = words.title, words.count, words.note
			title.TextColor3 = if words.isGood then Kit.GREEN else Kit.WHITE
			edge.Color = if words.isGood then Kit.GREEN else Kit.CYAN
			fill.Size = UDim2.new(words.share, 0, 0, 6)
			holder.Size = UDim2.fromOffset(WIDE, if words.note == "" then LINE - 10 else LINE + 6)
		end,
	}
end

-- ON THE MENU --------------------------------------------------------------------------------

local function buildMenu(ask: RemoteEvent)
	local gui, area = screen("RewardsMenu", 151)
	local line = buildLine(area)
	line.holder.AnchorPoint = Vector2.new(1, 1)
	line.holder.Position = UDim2.new(1, -16, 1, -16)
	local isOpen, page = false, "Vehicles"
	local draw: () -> ()

	-- All of the line is the button.
	local press = Instance.new("TextButton")
	press.Name = "Garage"
	press.Size = UDim2.fromScale(1, 1)
	press.BackgroundTransparency = 1
	press.Text = ""
	press.ZIndex = 5
	press.Parent = line.holder
	press.Activated:Connect(function()
		isOpen = not isOpen
		draw()
	end)

	local caseButton, caseStroke = Kit.button(area, 0, 0, WIDE, 44, 18, function()
		ask:FireServer("Open")
	end)
	caseButton.Name = "OpenCase"
	caseButton.AnchorPoint = Vector2.new(1, 1)
	caseStroke.Color = Kit.AMBER

	local panel = Kit.frame(area, 0, 0, WIDE, 306, Kit.INK, 0.08)
	panel.AnchorPoint = Vector2.new(1, 1)
	panel.Position = UDim2.new(1, -16, 1, -16 - LINE)
	corner(panel, 8)
	Kit.stroke(panel, Kit.CYAN, 0.7)
	local tabs: { [string]: UIStroke } = {}
	for index, name in { "Vehicles", "Skins" } do
		local tab, stroke = Kit.button(panel, 12 + (index - 1) * 142, 10, 134, 34, 15, function()
			page = name
			draw()
		end)
		tab.Text = string.upper(name)
		tab.Name = name
		tabs[name] = stroke
	end

	local vehicles = Kit.frame(panel, 0, 52, WIDE, 250, Kit.INK, 1)
	local rows: { { light: Frame, edge: UIStroke, name: TextLabel, count: TextLabel } } = {}
	for index, step in Salvage.ORDER do
		local y = (index - 1) * 22
		local light = Kit.frame(vehicles, 14, y + 5, 11, 11, Kit.ROW)
		local name = Kit.text(vehicles, 36, y, 150, 21, 15, Kit.WHITE)
		name.Text = step.title
		local count = Kit.text(vehicles, WIDE - 114, y, 100, 21, 14, Kit.DIM)
		count.TextXAlignment = Enum.TextXAlignment.Right
		rows[index] = { light = light, edge = Kit.stroke(light, Kit.GREEN, 0.4), name = name, count = count }
	end

	-- One line for each gun, one that says which vehicle, and one for the paint of that.
	local skins = Kit.frame(panel, 0, 52, WIDE, 250, Kit.INK, 1)
	local vehicle: string? = nil -- the newest one, until they look at another
	type Row = { word: TextLabel, name: TextLabel, swatch: Frame, less: TextButton, more: TextButton }
	local function buildRow(index: number, turn: (by: number) -> ()): Row
		local y = (index - 1) * 50
		local less = Kit.button(skins, 12, y, 44, 44, 18, function()
			turn(-1)
		end)
		less.Text = "<"
		local more = Kit.button(skins, WIDE - 56, y, 44, 44, 18, function()
			turn(1)
		end)
		more.Text = ">"
		local word = Kit.centered(skins, 60, y + 3, WIDE - 120, 13, 12, Kit.DIM)
		local name = Kit.centered(skins, 60, y + 16, WIDE - 120, 21, 16, Kit.WHITE)
		word.TextWrapped, name.TextWrapped = false, false
		return { word = word, name = name, swatch = Kit.frame(skins, 64, y + 39, WIDE - 128, 4, Kit.ROW), less = less, more = more }
	end
	-- The one after `id` in a list that goes round.
	local function after(list: { string }, id: string, by: number): string
		return list[((table.find(list, id) or 1) - 1 + by) % #list + 1]
	end
	local function vehicleOf(own: any): string
		local list = Rewards.vehicles(own)
		return if vehicle and table.find(list, vehicle) then vehicle else Salvage.ORDER[own.tier].kind
	end
	local picks: { { row: Row, slot: (own: any) -> string } } = {}
	local function buildPick(index: number, slot: (own: any) -> string)
		local row = buildRow(index, function(by: number)
			local own = decode(player:GetAttribute("Rewards"))
			if own then
				local at = slot(own)
				ask:FireServer("Wear", at, after(Rewards.choices(own, at), own.worn[at] or "", by))
			end
		end)
		table.insert(picks, { row = row, slot = slot })
	end
	for index, gun in Skins.GUNS do
		buildPick(index, function()
			return gun
		end)
	end
	local which = buildRow(4, function(by: number)
		local own = decode(player:GetAttribute("Rewards"))
		if own then
			vehicle = after(Rewards.vehicles(own), vehicleOf(own), by)
			draw()
		end
	end)
	which.word.Text, which.swatch.Visible = "VEHICLE", false
	buildPick(5, vehicleOf)

	-- What was in the case.
	local box = Kit.frame(area, 0, 0, 320, 156, Kit.INK, 0.03)
	box.Name = "Case"
	box.AnchorPoint = Vector2.new(0.5, 0.5)
	box.Position = UDim2.fromScale(0.5, 0.5)
	box.Visible = false
	box.ZIndex = 10
	corner(box, 8)
	local boxEdge = Kit.stroke(box, Kit.WHITE, 0.2, 2)
	local kind = Kit.centered(box, 10, 14, 300, 18, 14, Kit.DIM)
	local won = Kit.centered(box, 10, 34, 300, 42, 34, Kit.WHITE)
	Kit.fit(won)
	local paint = Kit.frame(box, 60, 80, 200, 5, Kit.ROW)
	local wear = Kit.button(box, 20, 100, 136, 42, 16, function() end)
	local shut = Kit.button(box, 164, 100, 136, 42, 16, function()
		box.Visible = false
		draw()
	end)
	shut.Text = "CLOSE"
	local shown: Skins.Skin? = nil
	wear.Text = "PUT IT ON"
	wear.Activated:Connect(function()
		if shown then
			ask:FireServer("Wear", shown.slot, shown.id)
			if not table.find(Skins.GUNS, shown.slot) then
				vehicle = shown.slot
			end
		end
		box.Visible = false
		draw()
	end)

	local spin = 0
	local function reveal(news: any)
		local skin = Skins.get(news.id)
		spin += 1
		local mine = spin
		box.Visible = true
		wear.Visible, shut.Visible = false, false
		kind.Text, won.TextColor3, boxEdge.Color = "CASE", Kit.WHITE, Kit.WHITE
		paint.BackgroundColor3 = Kit.ROW
		draw() -- the button for the next one goes
		if not GuiService.ReducedMotionEnabled then
			local at = 0
			while at < SPIN_SECONDS do
				won.Text = Skins.LIST[math.random(1, #Skins.LIST)].name
				-- Slower and slower.
				local step = SPIN_STEP * (1 + 2 * at / SPIN_SECONDS)
				at += step
				task.wait(step)
				if spin ~= mine then
					return
				end
			end
		end
		local tint = TINT[news.rarity] or Kit.WHITE
		kind.Text, won.Text = Rewards.news(news)
		won.TextColor3, boxEdge.Color = tint, tint
		paint.BackgroundColor3 = if skin then skin.color else Kit.ROW
		shown = skin
		wear.Visible, shut.Visible = skin ~= nil, true
		shut.Position = UDim2.fromOffset(if skin then 164 else 92, 100)
		draw()
	end

	function draw()
		local own = decode(player:GetAttribute("Rewards"))
		line.holder.Visible = own ~= nil
		panel.Visible = own ~= nil and isOpen
		caseButton.Visible = own ~= nil and own.cases > 0 and not isOpen and not box.Visible
		if not own then
			return
		end
		line.draw(Rewards.words(own))
		caseButton.Position = UDim2.new(1, -16, 1, -24 - line.holder.Size.Y.Offset)
		caseButton.Text = if own.cases > 1 then `OPEN A CASE  ({own.cases})` else "OPEN YOUR CASE"
		for name, stroke in tabs do
			stroke.Color = if name == page then Kit.AMBER else Kit.CYAN
		end
		vehicles.Visible, skins.Visible = page == "Vehicles", page == "Skins"
		for index, row in rows do
			local isOwned, isNext = index <= own.tier, index == own.tier + 1
			row.light.BackgroundColor3 = if isOwned then Kit.GREEN else Kit.ROW
			row.edge.Color = if isOwned then Kit.GREEN elseif isNext then Kit.AMBER else Kit.DIM
			row.name.TextColor3 = if isOwned or isNext then Kit.WHITE else Kit.DIM
			row.count.Text = if isOwned then "" elseif isNext then `{own.got} / {own.need}` else tostring(Salvage.ORDER[index].cost)
			row.count.TextColor3 = if isNext then Kit.AMBER else Kit.DIM
		end
		for _, pick in picks do
			local slot, row = pick.slot(own), pick.row
			local skin = Skins.get(own.worn[slot])
			row.word.Text = if table.find(Skins.GUNS, slot) then SLOT_NAMES[slot] else `{SLOT_NAMES[slot]} PAINT`
			row.name.Text = if skin then skin.name else "PLAIN"
			row.name.TextColor3 = if skin then TINT[skin.rarity] else Kit.DIM
			row.swatch.BackgroundColor3 = if skin then skin.color else Kit.ROW
			local hasMore = #Rewards.choices(own, slot) > 1
			row.less.Visible, row.more.Visible = hasMore, hasMore
		end
		which.name.Text = SLOT_NAMES[vehicleOf(own)]
		local hasMore = #Rewards.vehicles(own) > 1
		which.less.Visible, which.more.Visible = hasMore, hasMore
	end

	player:GetAttributeChangedSignal("Rewards"):Connect(draw)
	player:GetAttributeChangedSignal("CaseNews"):Connect(function()
		local news = decode(player:GetAttribute("CaseNews"))
		if news then
			task.spawn(reveal, news)
		end
	end)
	draw()

	return function(isMenu: boolean, isFree: boolean)
		if gui.Enabled ~= (isMenu and isFree) then
			gui.Enabled = isMenu and isFree
			isOpen = false
			draw()
		end
	end
end

-- BETWEEN DAYS AND AT THE END -------------------------------------------------------------------

local function buildNews()
	local gui, area = screen("RewardsNews", 171) -- over the last screen of a game, which is at 170
	local line = buildLine(area)
	line.holder.AnchorPoint = Vector2.new(0.5, 0)
	local function draw()
		local own, news = decode(player:GetAttribute("Rewards")), decode(player:GetAttribute("RewardNews"))
		line.holder.Visible = own ~= nil and news ~= nil
		if own and news then
			line.draw(Rewards.words(own, news))
		end
	end
	player:GetAttributeChangedSignal("RewardNews"):Connect(draw)
	player:GetAttributeChangedSignal("Rewards"):Connect(draw)
	draw()
	-- Just under `at`, whatever that is and however big it is drawn.
	return function(at: GuiObject?)
		gui.Enabled = at ~= nil
		if at then
			local by = (area:FindFirstChildOfClass("UIScale") :: UIScale).Scale
			local y = (at.AbsolutePosition.Y + at.AbsoluteSize.Y - gui.AbsolutePosition.Y) / by + 8
			line.holder.Position = UDim2.new(0.5, 0, 0, math.min(y, area.Size.Y.Offset - LINE - 12))
		end
	end
end

-- STARTING -----------------------------------------------------------------------------------------

local function enabled(name: string): ScreenGui?
	local own = player:FindFirstChild("PlayerGui")
	local gui = own and own:FindFirstChild(name)
	return if gui and gui:IsA("ScreenGui") and gui.Enabled then gui else nil
end

function Rewards.start(round: Instance)
	if isStarted then
		return
	end
	isStarted = true
	Paint.start(decode)
	task.spawn(function()
		local ask = round:WaitForChild("RewardAsk") :: RemoteEvent
		local onMenu, onNews = buildMenu(ask), buildNews()
		while true do
			-- Menu.luau says which of its own drawers is out. They share the corner.
			onMenu(enabled("MainMenu") ~= nil, (player:GetAttribute("MenuDrawer") or "") == "")
			local card: GuiObject? = nil
			local over, rest = enabled("GameOver"), enabled("Break")
			if over then
				card = over:FindFirstChild("Holder", true) :: GuiObject?
			elseif rest then
				card = rest:FindFirstChildWhichIsA("Frame") :: GuiObject?
			end
			onNews(card)
			task.wait(0.2)
		end
	end)
end

return Rewards
