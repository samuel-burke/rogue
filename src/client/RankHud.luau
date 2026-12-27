--!strict
-- Rank, where people can see it: a small plate over each head, and a card after
-- each round with the XP it earned and the bar filling. server/Ranks.luau does
-- the counting. The card waits for the end scene, and sits just under the crew's
-- own cards (CreditsHud.luau), clear of the bar at the top and of what is carried.

local GuiService = game:GetService("GuiService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Kit = require(script.Parent.ScreenKit)
local RecordScreens = require(script.Parent.RecordScreens)
local Sounds = require(script.Parent.Sounds)

type Step = { name: string, unlock: string, low: number, high: number, from: number, to: number }
type Line = { name: string, xp: number }
type Order = { text: string, count: number, need: number }
type Card = {
	number: number,
	gained: number,
	steps: { Step },
	lines: { Line },
	medals: { string },
	orders: { Order },
}

local PLATE_REACH = 60
local WIDE, TALL = 344, 76
local CREDITS_AT, CREDITS_TALL = 0.15, 84 -- where CreditsHud.luau draws
local ITEMS_TALL = 114 -- and ItemsHud.luau, up from the bottom
local ORDER, OVER_LAST = 58, 171 -- the last screen of a game is at 170
local FILL_SECONDS = 1.6
local NEWS_SECONDS = 1.9
local FIRST_SECONDS = 3.8 -- the crew's cards land first
local LAST_SECONDS = 3

local player = Players.LocalPlayer
local RankHud = {}
local started = false

local function corner(target: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = target
end

local function decode(text: unknown): any
	if type(text) ~= "string" or text == "" then
		return nil
	end
	local ok, value = pcall(function()
		return HttpService:JSONDecode(text)
	end)
	return if ok and type(value) == "table" then value else nil
end

-- PLATES ----------------------------------------------------------------------

type Plate = { gui: BillboardGui, name: TextLabel, title: TextLabel, stroke: UIStroke }

local function buildPlate(parent: Instance): Plate
	local gui = Instance.new("BillboardGui")
	gui.Name = "RankPlate"
	gui.Size = UDim2.fromOffset(96, 34)
	gui.StudsOffsetWorldSpace = Vector3.new(0, 1.9, 0)
	gui.LightInfluence = 0
	gui.MaxDistance = PLATE_REACH
	gui.ResetOnSpawn = false
	gui.Enabled = false
	local back = Kit.frame(gui, 26, 16, 44, 18, Kit.INK, 0.3)
	corner(back, 3)
	local name = Kit.centered(back, 0, 0, 44, 18, 13, Kit.WHITE)
	local title = Kit.centered(gui, 0, 1, 96, 14, 11, Kit.AMBER)
	title.TextStrokeTransparency = 0.5
	title.TextWrapped = false
	gui.Parent = parent
	return { gui = gui, name = name, title = title, stroke = Kit.stroke(back, Kit.CYAN, 0.35) }
end

local function startPlates(round: Instance)
	local playerGui = player:WaitForChild("PlayerGui")
	local plates: { [Player]: Plate } = {}
	local checkAt = 0
	RunService.Heartbeat:Connect(function()
		if os.clock() < checkAt then
			return
		end
		checkAt = os.clock() + 0.15
		local scene = round:GetAttribute("Scene")
		local isHidden = player:GetAttribute("InScene") == true
			or player:GetAttribute("InPanel") == true
			or (type(scene) == "string" and scene ~= "")
		for _, other in Players:GetPlayers() do
			local plate = plates[other]
			if not plate then
				plate = buildPlate(playerGui)
				plates[other] = plate
			end
			local character = other.Character
			local head = character and character:FindFirstChild("Head")
			local humanoid = character and character:FindFirstChildOfClass("Humanoid")
			local short = other:GetAttribute("RankShort")
			local isShown = other ~= player and not isHidden and head ~= nil and humanoid ~= nil and humanoid.Health > 0 and type(short) == "string"
			plate.gui.Enabled = isShown
			if isShown and head and head:IsA("BasePart") then
				plate.gui.Adornee = head
				plate.name.Text = short :: string
				plate.title.Text = (other:GetAttribute("RankTitle") or "") :: string
				local color = other:GetAttribute("CrewColor")
				plate.stroke.Color = if typeof(color) == "Color3" then color else Kit.CYAN
			end
		end
	end)
	Players.PlayerRemoving:Connect(function(other)
		local plate = plates[other]
		if plate then
			plates[other] = nil
			plate.gui:Destroy()
		end
	end)
end

-- THE CARD ----------------------------------------------------------------------

local function startCard(round: Instance)
	local gui = Instance.new("ScreenGui")
	gui.Name = "RankCard"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = ORDER
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Enabled = false
	gui.Parent = player:WaitForChild("PlayerGui")
	local box = Kit.frame(gui, 0, 0, WIDE, TALL, Kit.INK, 0.12)
	box.AnchorPoint = Vector2.new(0.5, 0)
	box.ClipsDescendants = true
	corner(box, 6)
	local stroke = Kit.stroke(box, Kit.CYAN, 0.35, 2)
	local scale = Instance.new("UIScale")
	scale.Parent = box
	local rank = Kit.text(box, 12, 5, 214, 24, 19, Kit.WHITE)
	Kit.fit(rank)
	local gained = Kit.text(box, 226, 5, 106, 24, 20, Kit.GREEN)
	gained.TextXAlignment = Enum.TextXAlignment.Right
	local back = Kit.frame(box, 12, 32, WIDE - 24, 9, Kit.ROW)
	corner(back, 4)
	local fill = Kit.frame(back, 0, 0, 0, 9, Kit.CYAN)
	corner(fill, 4)
	local note = Kit.text(box, 12, 46, 232, 22, 15, Kit.DIM)
	Kit.fit(note)
	local amount = Kit.text(box, 246, 46, 86, 22, 14, Kit.DIM)
	amount.TextXAlignment = Enum.TextXAlignment.Right

	local shown = 0
	local told: { [string]: number } = {} -- how far each order was on the last card
	local function isScene(): boolean
		local scene = round:GetAttribute("Scene")
		-- An open mini game has the screen just as a scene does.
		return player:GetAttribute("InScene") == true or player:GetAttribute("InPanel") == true or (type(scene) == "string" and scene ~= "")
	end

	-- Where the words of the last screen of a game begin (Menu.luau), while that is up.
	local function lastTop(): number?
		local last = player:WaitForChild("PlayerGui"):FindFirstChild("GameOver")
		local holder = last and last:IsA("ScreenGui") and last.Enabled and last:FindFirstChild("Holder", true)
		return if holder and holder:IsA("GuiObject") then holder.AbsolutePosition.Y - gui.AbsolutePosition.Y else nil
	end

	local function place()
		local top = lastTop()
		if top then
			-- Over the title and not on it.
			gui.DisplayOrder = OVER_LAST
			scale.Scale = math.clamp((top - 10) / TALL, 0.5, 1)
			box.Position = UDim2.new(0.5, 0, 0, math.max(2, top - 6 - TALL * scale.Scale))
			return
		end
		gui.DisplayOrder = ORDER
		local tall = gui.AbsoluteSize.Y
		local y = tall * CREDITS_AT + CREDITS_TALL + 6
		-- On a short screen it shrinks to stay above what is carried.
		scale.Scale = math.clamp((tall - ITEMS_TALL - y - 2) / TALL, 0.65, 1)
		box.Position = UDim2.new(0.5, 0, 0, y)
	end

	round:GetAttributeChangedSignal("Over"):Connect(function()
		task.wait() -- the last screen comes up on the same news
		if gui.Enabled then
			place()
		end
	end)

	local function setBar(step: Step, xp: number)
		local isTop = step.high <= step.low
		local done = if isTop then 1 else math.clamp((xp - step.low) / (step.high - step.low), 0, 1)
		fill.Size = UDim2.new(done, 0, 1, 0)
		amount.Text = if isTop then `{math.floor(xp)} XP` else `{math.floor(xp)} / {step.high}`
	end

	local function show(card: Card)
		shown += 1
		local mine = shown
		local began = os.clock()
		-- In a round's result the crew's cards go first. A scene always does.
		local hold = if round:GetAttribute("State") == "Result" then FIRST_SECONDS else 1
		while os.clock() - began < hold or isScene() do
			task.wait(0.1)
			if shown ~= mine then
				return
			end
		end
		task.wait(0.4) -- the scene's last words fade
		if shown ~= mine or #card.steps == 0 then
			return
		end

		place()
		local first = card.steps[1]
		rank.Text = first.name
		rank.TextColor3 = Kit.WHITE
		stroke.Color = Kit.CYAN
		fill.BackgroundColor3 = Kit.CYAN
		gained.Text = "+0 XP"
		setBar(first, first.from)
		note.TextColor3 = Kit.DIM
		local parts = {}
		for _, line in card.lines do
			table.insert(parts, `{line.name} {line.xp}`)
		end
		note.Text = table.concat(parts, "   ")
		gui.Enabled = true

		-- Gives back true while this card is still the one to show.
		local function rest(seconds: number): boolean
			local ends = os.clock() + seconds
			while os.clock() < ends do
				if shown ~= mine or isScene() then
					return false
				end
				task.wait()
			end
			return shown == mine
		end
		local function close()
			if shown == mine then
				gui.Enabled = false
			end
		end

		local climbed = 0
		for index, step in card.steps do
			if index > 1 then
				-- Promoted.
				rank.Text = step.name
				rank.TextColor3 = Kit.AMBER
				stroke.Color = Kit.AMBER
				fill.BackgroundColor3 = Kit.AMBER
				note.TextColor3 = Kit.AMBER
				note.Text = if step.unlock ~= "" then `PROMOTED   {step.unlock}` else "PROMOTED"
				Sounds.play("Clear")
				if not GuiService.ReducedMotionEnabled then
					back.BackgroundColor3 = Kit.WHITE
					TweenService:Create(back, TweenInfo.new(0.6), { BackgroundColor3 = Kit.ROW }):Play()
				end
				setBar(step, step.from)
				if not rest(0.9) then
					close()
					return
				end
			end
			local part = step.to - step.from
			local seconds = math.max(0.35, FILL_SECONDS * part / math.max(1, card.gained))
			local from = os.clock()
			while true do
				local done = math.min(1, (os.clock() - from) / seconds)
				local eased = 1 - (1 - done) * (1 - done)
				setBar(step, step.from + part * eased)
				gained.Text = `+{math.floor(climbed + part * eased)} XP`
				if done >= 1 then
					break
				end
				RunService.Heartbeat:Wait()
				if shown ~= mine or isScene() then
					close()
					return
				end
			end
			climbed += part
		end
		gained.Text = `+{card.gained} XP`

		-- Then what else there is to say, one at a time.
		local news: { { text: string, right: string, color: Color3 } } = {}
		for _, name in card.medals do
			table.insert(news, { text = name, right = "MEDAL", color = Kit.AMBER })
		end
		for index, order in card.orders do
			-- Only what has moved since the last card.
			local isNew = order.count > (told[order.text] or 0)
			told[order.text] = order.count
			if isNew then
				local isDone = order.count >= order.need
				table.insert(news, {
					text = order.text,
					right = if isDone then "DONE" elseif index == #card.orders then `WEEK {order.count}/{order.need}` else `{order.count}/{order.need}`,
					color = if isDone then Kit.GREEN else Kit.WHITE,
				})
			end
		end
		if not rest(NEWS_SECONDS) then
			close()
			return
		end
		local total = amount.Text
		for index = 1, math.min(#news, 5) do
			local item = news[index]
			note.Text, note.TextColor3 = item.text, item.color
			amount.Text = item.right
			if item.right == "MEDAL" then
				Sounds.play("Good")
			end
			if not rest(NEWS_SECONDS) then
				close()
				return
			end
		end
		amount.Text = total
		note.Text, note.TextColor3 = table.concat(parts, "   "), Kit.DIM
		rest(LAST_SECONDS - NEWS_SECONDS)
		close()
	end

	local lastNumber = 0
	player:GetAttributeChangedSignal("XpCard"):Connect(function()
		local card = decode(player:GetAttribute("XpCard"))
		if card and type(card.number) == "number" and card.number ~= lastNumber then
			lastNumber = card.number
			show(card :: Card)
		end
	end)
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(place)
end

function RankHud.start(room: Instance, round: Instance)
	if started then
		return
	end
	started = true
	startPlates(round)
	startCard(round)
	RecordScreens.start(room, round)
end

return RankHud
