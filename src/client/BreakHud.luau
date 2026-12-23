--!strict
-- Between rounds (server/Break.luau): one card with how it went, the score and
-- the clock to the next, and a READY button. Then the next round's number.

local GuiService = game:GetService("GuiService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Kit = require(script.Parent.ScreenKit)

type Info = {
	number: number,
	isWin: boolean,
	wins: number,
	losses: number,
	need: number,
	allowed: number,
	endsAt: number,
	ready: { number },
}

local W, H = 330, 168
local player = Players.LocalPlayer
local BreakHud = {}

local started = false
function BreakHud.start(round: Instance)
	if started then
		return
	end
	started = true
	local remote = round:WaitForChild("BreakReady") :: RemoteEvent
	local gui = Instance.new("ScreenGui")
	gui.Name = "Break"
	gui.ResetOnSpawn = false
	gui.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets
	gui.DisplayOrder = 46
	gui.Enabled = false
	gui.Parent = player:WaitForChild("PlayerGui")
	local card = Kit.frame(gui, 0, 0, W, H, Kit.INK, 0.1)
	card.AnchorPoint = Vector2.new(0.5, 0)
	card.Position = UDim2.new(0.5, 0, 0, 64)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = card
	local edge = Kit.stroke(card, Kit.GREEN, 0.2, 2)
	local title = Kit.centered(card, 10, 10, W - 20, 34, 28, Kit.GREEN)
	Kit.fit(title)
	-- One light for each round won, and one for each lost.
	local held = Kit.text(card, 18, 50, 70, 22, 15, Kit.WHITE)
	held.Text = "HELD"
	local lost = Kit.text(card, 184, 50, 70, 22, 15, Kit.WHITE)
	lost.Text = "LOST"
	local lights: { Frame } = {}
	local clock = Kit.centered(card, 10, 78, W - 20, 26, 19, Kit.WHITE)
	local ready, readyStroke = Kit.button(card, 40, 112, W - 80, 44, 19, function()
		remote:FireServer()
	end)
	local soft = Instance.new("UICorner")
	soft.CornerRadius = UDim.new(0, 5)
	soft.Parent = ready

	local big = Instance.new("ScreenGui")
	big.Name = "RoundTitle"
	big.ResetOnSpawn = false
	big.ScreenInsets = Enum.ScreenInsets.None
	big.DisplayOrder = 45
	big.Parent = player.PlayerGui
	local word = Kit.centered(big, 0, 0, 0, 80, 60, Kit.WHITE)
	word.Size = UDim2.new(1, 0, 0, 80)
	word.AnchorPoint = Vector2.new(0, 0.5)
	word.Position = UDim2.fromScale(0, 0.36)
	word.TextTransparency = 1
	word.TextStrokeTransparency = 1

	local info: Info? = nil
	local function draw()
		local text = round:GetAttribute("Break")
		local ok, new = pcall(function()
			return HttpService:JSONDecode(text :: string)
		end)
		local before = info
		info = if text ~= "" and ok and type(new) == "table" then new else nil
		local now = info
		-- The loop below opens it.
		if not now then
			gui.Enabled = false
			if GuiService.SelectedObject == ready then
				GuiService.SelectedObject = nil
			end
			if before then
				word.Text = `ROUND {before.number + 1}`
				word.TextTransparency, word.TextStrokeTransparency = 0, 0.5
				TweenService:Create(word, TweenInfo.new(1, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0, false, 1.4), {
					TextTransparency = 1,
					TextStrokeTransparency = 1,
				}):Play()
			end
			return
		end
		local color = if now.isWin then Kit.GREEN else Kit.RED
		title.Text = `ROUND {now.number} {if now.isWin then "HELD" else "LOST"}`
		title.TextColor3 = color
		edge.Color = color
		for _, light in lights do
			light:Destroy()
		end
		table.clear(lights)
		local function row(x: number, count: number, most: number, tint: Color3)
			for index = 1, most do
				local light = Kit.frame(card, x + (index - 1) * 21, 54, 15, 15, if index <= count then tint else Kit.ROW)
				Kit.stroke(light, tint, 0.4)
				table.insert(lights, light)
			end
		end
		row(66, now.wins, now.need, Kit.GREEN)
		row(232, now.losses, now.allowed, Kit.RED)
		local isIn = table.find(now.ready, player.UserId) ~= nil
		ready.Visible = now.endsAt > 0
		ready.Text = if isIn then `WAITING  {#now.ready}/{#Players:GetPlayers()}` else "READY"
		ready.BackgroundColor3 = if isIn then Kit.ROW else Kit.AMBER
		ready.BackgroundTransparency = 0
		ready.TextColor3 = if isIn then Kit.WHITE else Kit.INK
		readyStroke.Color = if isIn then Kit.GREEN else Kit.AMBER
		card.Size = UDim2.fromOffset(W, if now.endsAt > 0 then H else 110)
		if isIn and GuiService.SelectedObject == ready then
			GuiService.SelectedObject = nil
		end
	end
	round:GetAttributeChangedSignal("Break"):Connect(draw)
	draw()
	task.spawn(function()
		while true do
			local now = info
			if now then
				-- Not over a scene, and after the cards with who did what.
				local credits = player.PlayerGui:FindFirstChild("Credits")
				local hasCards = credits ~= nil and credits:FindFirstChildWhichIsA("Frame") ~= nil
				gui.Enabled = player:GetAttribute("InScene") ~= true and not hasCards
				if gui.Enabled and ready.Visible and ready.Text == "READY" and UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
					GuiService.SelectedObject = ready
				end
				clock.Text = if now.endsAt > 0
					then `ROUND {now.number + 1} IN {math.max(0, math.ceil(now.endsAt - Workspace:GetServerTimeNow()))}`
					else "CHOOSE ONE TOGETHER"
			end
			task.wait(0.2)
		end
	end)
end

return BreakHud
