--!strict
-- Writes on the two boards over the garage door (server/RecordBoard.luau). The
-- crew's board is the same for everyone. The service record is this player's own.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")

local Kit = require(script.Parent.ScreenKit)

type Result = { value: number, name: string }
type Order = { text: string, count: number, need: number }
type Crew = {
	hold: Result,
	fast: Result,
	streak: Result,
	threat: Result,
	twist: string,
	orders: { Order },
	weekly: Order,
}
type Job = { name: string, count: number, need: number, step: number }
type Medal = { name: string, line: string, got: boolean }
type Service = { low: number, wins: number, jobs: { Job }, medals: { Medal } }

local PIXELS = 50 -- to a stud
local W, H = 580, 360
local PAGE = 4 -- medals at a time
local PAGE_SECONDS = 6
local MEDAL_SLOTS = 27
local METALS = { Color3.fromRGB(205, 132, 74), Color3.fromRGB(205, 212, 220), Color3.fromRGB(240, 190, 70) }

local player = Players.LocalPlayer
local RecordScreens = {}
local started = false

local function decode(text: unknown): any
	if type(text) ~= "string" or text == "" then
		return nil
	end
	local ok, value = pcall(function()
		return HttpService:JSONDecode(text)
	end)
	return if ok and type(value) == "table" then value else nil
end

local function clock(seconds: number): string
	return string.format("%d:%02d", seconds // 60, seconds % 60)
end

local function right(label: TextLabel): TextLabel
	label.TextXAlignment = Enum.TextXAlignment.Right
	return label
end

local function header(gui: Instance, title: string): TextLabel
	Kit.frame(gui, 0, 0, W, H, Kit.BACK)
	Kit.frame(gui, 0, 0, W, 42, Kit.AMBER)
	Kit.text(gui, 14, 0, 330, 42, 31, Kit.INK).Text = title
	return right(Kit.text(gui, 344, 0, 222, 42, 25, Kit.INK))
end

local function startCrew(target: BasePart, round: Instance)
	local gui = Kit.screen(target, PIXELS)
	local threat = header(gui, "CREW RECORD")
	local results: { { value: TextLabel, name: TextLabel } } = {}
	for index, name in { "LONGEST HOLD", "FASTEST VICTORY", "WINS IN A ROW", "HIGHEST THREAT" } do
		local y = 48 + (index - 1) * 33
		Kit.text(gui, 14, y, 230, 32, 25, Kit.DIM).Text = name
		local who = Kit.text(gui, 392, y, 174, 32, 23, Kit.WHITE)
		who.TextWrapped = false
		who.TextTruncate = Enum.TextTruncate.AtEnd
		results[index] = { value = Kit.text(gui, 246, y, 140, 32, 27, Kit.WHITE), name = who }
	end
	Kit.frame(gui, 14, 185, W - 28, 2, Kit.DIM)
	Kit.text(gui, 14, 190, 180, 32, 25, Kit.AMBER).Text = "DAILY ORDERS"
	local twist = right(Kit.text(gui, 194, 190, 372, 32, 25, Kit.AMBER))
	local orders: { { text: TextLabel, count: TextLabel } } = {}
	for index = 1, 4 do
		-- The last is for the whole week, and stands apart.
		local y = 222 + (index - 1) * 31 + (if index == 4 then 9 else 0)
		orders[index] = {
			text = Kit.text(gui, 14, y, 430, 31, 24, Kit.WHITE),
			count = right(Kit.text(gui, 446, y, 120, 31, 24, Kit.WHITE)),
		}
		orders[index].text.TextWrapped = false
	end
	Kit.frame(gui, 14, 319, W - 28, 2, Kit.DIM)

	local function draw()
		local level = round:GetAttribute("Threat")
		threat.Text = if type(level) == "number" then `DEFCON {level}` else ""
		local crew = decode(round:GetAttribute("CrewRecord")) :: Crew?
		if not crew then
			return
		end
		local values = {
			{ crew.hold, if crew.hold.value > 0 then clock(crew.hold.value) else "" },
			{ crew.fast, if crew.fast.value > 0 then clock(crew.fast.value) else "" },
			{ crew.streak, if crew.streak.value > 0 then tostring(crew.streak.value) else "" },
			{ crew.threat, if crew.threat.value > 0 then `DEFCON {crew.threat.value}` else "" },
		} :: { { any } }
		for index, row in results do
			local text = values[index][2] :: string
			row.value.Text = if text ~= "" then text else "--"
			row.name.Text = values[index][1].name
		end
		twist.Text = crew.twist
		local function put(index: number, order: Order, prefix: string)
			local isDone = order.count >= order.need
			local row = orders[index]
			row.text.Text = prefix .. order.text
			row.count.Text = if isDone then "DONE" else `{order.count}/{order.need}`
			row.text.TextColor3 = if isDone then Kit.GREEN else Kit.WHITE
			row.count.TextColor3 = row.text.TextColor3
		end
		for index = 1, math.min(3, #crew.orders) do
			put(index, crew.orders[index], "")
		end
		put(4, crew.weekly, "WEEK  ")
	end
	round:GetAttributeChangedSignal("CrewRecord"):Connect(draw)
	round:GetAttributeChangedSignal("Threat"):Connect(draw)
	draw()
end

local function startService(target: BasePart)
	local gui = Kit.screen(target, PIXELS)
	header(gui, "SERVICE RECORD").Text = player.DisplayName
	-- Left: rank and jobs.
	local rank = Kit.text(gui, 14, 46, 256, 32, 26, Kit.WHITE)
	Kit.fit(rank)
	local back = Kit.frame(gui, 14, 82, 256, 8, Kit.ROW)
	local fill = Kit.frame(back, 0, 0, 0, 8, Kit.CYAN)
	local games = Kit.text(gui, 14, 93, 256, 26, 21, Kit.DIM)
	local jobs: { { patch: Frame, name: TextLabel, count: TextLabel } } = {}
	for index = 1, 6 do
		local y = 124 + (index - 1) * 38
		local patch = Kit.frame(gui, 14, y + 5, 24, 24, Kit.ROW)
		local round = Instance.new("UICorner")
		round.CornerRadius = UDim.new(0, 4)
		round.Parent = patch
		Kit.stroke(patch, Kit.DIM, 0.3, 2)
		local name = Kit.text(gui, 48, y, 132, 34, 22, Kit.WHITE)
		Kit.fit(name)
		jobs[index] = { patch = patch, name = name, count = right(Kit.text(gui, 180, y, 90, 34, 20, Kit.DIM)) }
	end
	Kit.frame(gui, 284, 52, 2, H - 64, Kit.DIM)
	-- Right: a ribbon for each medal, and what they are, a few at a time.
	local ribbons: { Frame } = {}
	for index = 1, MEDAL_SLOTS do
		local column, row = (index - 1) % 9, (index - 1) // 9
		ribbons[index] = Kit.frame(gui, 298 + column * 30, 52 + row * 19, 27, 15, Kit.ROW)
		ribbons[index].Visible = false
	end
	local lines: { { name: TextLabel, line: TextLabel } } = {}
	for index = 1, PAGE do
		local y = 114 + (index - 1) * 60
		local name = Kit.text(gui, 298, y, 268, 30, 24, Kit.WHITE)
		Kit.fit(name)
		local line = Kit.text(gui, 298, y + 28, 268, 24, 19, Kit.DIM)
		Kit.fit(line)
		lines[index] = { name = name, line = line }
	end

	local service: Service? = nil
	local page = 0
	local function drawPage()
		local current = service
		for index, row in lines do
			local medal = if current then current.medals[page * PAGE + index] else nil
			row.name.Text = if medal then medal.name else ""
			row.line.Text = if medal then medal.line else ""
			row.name.TextColor3 = if medal and medal.got then Kit.AMBER else Kit.DIM
			row.line.TextColor3 = if medal and medal.got then Kit.WHITE else Kit.DIM
		end
	end
	local function draw()
		local current = decode(player:GetAttribute("Service")) :: Service?
		service = current
		rank.Text = (player:GetAttribute("RankName") or "") :: string
		local xp = (player:GetAttribute("Xp") or 0) :: number
		local nextXp = (player:GetAttribute("NextXp") or 0) :: number
		if not current then
			return
		end
		local done = if nextXp > current.low then (xp - current.low) / (nextXp - current.low) else 1
		fill.Size = UDim2.new(math.clamp(done, 0, 1), 0, 1, 0)
		games.Text = `{player:GetAttribute("GamesPlayed") or 0} GAMES   {current.wins} WON`
		for index, row in jobs do
			local job = current.jobs[index]
			if job then
				row.name.Text = job.name
				row.count.Text = if job.need > 0 then `{job.count}/{job.need}` else tostring(job.count)
				row.patch.BackgroundColor3 = METALS[job.step] or Kit.ROW
			end
		end
		for index, ribbon in ribbons do
			local medal = current.medals[index]
			ribbon.Visible = medal ~= nil
			if medal then
				ribbon.BackgroundColor3 = if medal.got then METALS[(index - 1) % #METALS + 1] else Kit.ROW
			end
		end
		drawPage()
	end
	player:GetAttributeChangedSignal("Service"):Connect(draw)
	draw()
	task.spawn(function()
		while true do
			task.wait(PAGE_SECONDS)
			local current = service
			if current and #current.medals > 0 then
				page = (page + 1) % math.ceil(#current.medals / PAGE)
				drawPage()
			end
		end
	end)
end

function RecordScreens.start(room: Instance, round: Instance)
	if started then
		return
	end
	started = true
	task.spawn(function()
		local boards = room:WaitForChild("RecordBoards")
		local crew = boards:WaitForChild("CrewRecord")
		local own = boards:WaitForChild("ServiceRecord")
		if crew:IsA("BasePart") and own:IsA("BasePart") then
			startCrew(crew, round)
			startService(own)
		end
	end)
end

return RecordScreens
