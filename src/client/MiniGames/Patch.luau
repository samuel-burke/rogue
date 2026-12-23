--!strict
-- ZERO DAY. The base's services on the left, the advisories on the right. Patch
-- only the services an advisory really hits, and the ones that face outside
-- and are exploited now go first. A patch on a safe service takes it down.

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Kit = require(script.Parent.Parent.ScreenKit)
local Types = require(script.Parent.Types)
local PatchPuzzle = require(ReplicatedStorage.Shared.Cyber.PatchPuzzle)

type Row = {
	button: TextButton,
	stroke: UIStroke,
	name: TextLabel,
	tag: TextLabel,
	tagStroke: UIStroke,
	outside: boolean,
	down: number, -- seconds it stays down after a wrong patch
	hint: number, -- glows to show it should have gone first
	flash: number,
	flashColor: Color3,
}

local W, H = 520, 270
local LEFT_X, LEFT_W = 8, 254
local RIGHT_X, RIGHT_W = 272, 240
local HEAD_Y, HEAD_H = 2, 24
local LIST_Y = 30
local BOARD_BOTTOM = 236
local TAG_W = 72
local DOWN_SECONDS = 1.2
local HINT_SECONDS = 1.4
local OUTSIDE = Color3.fromRGB(255, 180, 70)
local PATCHED_BACK = Color3.fromRGB(10, 52, 34)
local DOWN_BACK = Color3.fromRGB(80, 14, 12)

local function round(target: GuiObject, radius: number)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = target
end

local function start(area: Frame, level: number, seed: number, api: Types.Api): () -> ()
	local old = area:FindFirstChild("MiniGame")
	if old then
		old:Destroy()
	end
	local root = Kit.layer(area, W, H)
	root.Name = "MiniGame"

	local tier = math.clamp(math.floor(level), 1, 5)
	local puzzle = PatchPuzzle.generate(tier, seed)
	local connections: { RBXScriptConnection } = {}
	local stopped, won = false, false
	local patched: PatchPuzzle.Set = {}
	local total = PatchPuzzle.total(puzzle)

	-- Headings.
	local servicesHead = Kit.text(root, LEFT_X + 2, HEAD_Y, 120, HEAD_H, 14, Kit.DIM)
	servicesHead.Text = "SERVICES"
	local countText = Kit.text(root, LEFT_X + 100, HEAD_Y, LEFT_W - 102, HEAD_H, 14, Kit.WHITE)
	countText.TextXAlignment = Enum.TextXAlignment.Right
	local boardHead = Kit.text(root, RIGHT_X + 2, HEAD_Y, RIGHT_W, HEAD_H, 14, Kit.DIM)
	boardHead.Text = "ADVISORIES"

	-- The services.
	local count = #puzzle.services
	local pitch = math.min(44, (H - 4 - LIST_Y) / count)
	local rows: { Row } = {}
	for index, service in puzzle.services do
		local button = Instance.new("TextButton")
		button.Position = UDim2.fromOffset(LEFT_X, LIST_Y + (index - 1) * pitch)
		button.Size = UDim2.fromOffset(LEFT_W, pitch - 4)
		button.BackgroundColor3 = Kit.ROW
		button.BorderSizePixel = 0
		button.AutoButtonColor = false
		button.Text = ""
		button.Parent = root
		round(button, 4)
		local name = Kit.text(button, 10, 0, LEFT_W - TAG_W - 18, pitch - 4, 16, Kit.WHITE)
		name.Text = `{service.product} {service.version}`
		Kit.fit(name)
		local tagPlate = Kit.frame(button, LEFT_W - TAG_W - 5, 4, TAG_W, pitch - 12, Kit.INK)
		round(tagPlate, 3)
		local tagStroke = Kit.stroke(tagPlate, if service.outside then OUTSIDE else Kit.DIM, 0.2)
		local tag = Kit.centered(tagPlate, 0, 0, TAG_W, pitch - 12, 12, if service.outside then OUTSIDE else Kit.DIM)
		tag.Text = if service.outside then "OUTSIDE" else "INSIDE"
		rows[index] = {
			button = button,
			stroke = Kit.stroke(button, Kit.CYAN, 0.7),
			name = name,
			tag = tag,
			tagStroke = tagStroke,
			outside = service.outside,
			down = 0,
			hint = 0,
			flash = 0,
			flashColor = Kit.WHITE,
		}
	end

	-- The advisory board. A withdrawn one is struck through.
	local cards = #puzzle.advisories
	local cardPitch = math.min(60, (BOARD_BOTTOM - LIST_Y) / cards)
	for index, advisory in puzzle.advisories do
		local y = LIST_Y + (index - 1) * cardPitch
		local card = Kit.frame(root, RIGHT_X, y, RIGHT_W, cardPitch - 4, Kit.INK)
		round(card, 4)
		local stateText, stateColor = "NO ATTACKS SEEN", Kit.DIM
		if advisory.withdrawn then
			stateText = "WITHDRAWN"
		elseif advisory.exploited then
			stateText, stateColor = "EXPLOITED NOW", Kit.RED
		end
		Kit.stroke(card, if advisory.exploited and not advisory.withdrawn then Kit.RED else Kit.DIM, 0.5)
		local id = Kit.text(card, 8, 2, 80, 18, 13, Kit.DIM)
		id.Text = advisory.id
		local state = Kit.text(card, 84, 2, RIGHT_W - 92, 18, 13, stateColor)
		state.TextXAlignment = Enum.TextXAlignment.Right
		state.Text = stateText
		local body = Kit.text(card, 8, 20, RIGHT_W - 16, cardPitch - 26, 15, Kit.WHITE)
		body.RichText = true
		local text = PatchPuzzle.describe(advisory)
		if advisory.withdrawn then
			body.Text = `<s>{text}</s>`
			body.TextTransparency = 0.45
		else
			body.Text = text
		end
		Kit.fit(body)
	end

	-- Why the last press went wrong.
	local status = Kit.text(root, RIGHT_X + 2, BOARD_BOTTOM + 2, RIGHT_W - 2, H - BOARD_BOTTOM - 4, 13, Kit.AMBER)
	Kit.fit(status)
	local statusLeft = 0

	local function sound(name: string)
		if not stopped then
			api.sound(name)
		end
	end

	local function drawCount()
		local done = total - PatchPuzzle.remaining(puzzle, patched)
		countText.Text = if won then "ALL PATCHED" else `PATCHED {done} / {total}`
		countText.TextColor3 = if won then Kit.GREEN else Kit.WHITE
	end

	local function say(text: string, color: Color3)
		status.Text = text
		status.TextColor3 = color
		statusLeft = 3
	end

	-- After a patch the gamepad moves on to the next open row.
	local function focusNext(from: number)
		if not api.isGamepad or stopped or won then
			return
		end
		for offset = 1, count do
			local index = (from - 1 + offset) % count + 1
			if not patched[index] then
				GuiService.SelectedObject = rows[index].button
				return
			end
		end
	end

	local function press(index: number)
		if stopped or won then
			return
		end
		local row = rows[index]
		if row.down > 0 then
			return
		end
		local why = PatchPuzzle.why(puzzle, patched, index)
		local result = PatchPuzzle.press(puzzle, patched, index)
		if result == "Already" then
			return
		elseif result == "Patched" then
			row.flash = 1
			row.flashColor = Kit.GREEN
			row.button.Selectable = false
			row.tag.Text = "PATCHED"
			row.tag.TextColor3 = Kit.GREEN
			row.tagStroke.Color = Kit.GREEN
			if PatchPuzzle.done(puzzle, patched) then
				won = true
				say("Every hit service is patched", Kit.GREEN)
			else
				statusLeft = math.min(statusLeft, 0.4)
			end
			drawCount()
			focusNext(index)
			sound("Good")
			if won and not stopped then
				api.win()
			end
			return
		end
		if result == "NotAffected" then
			-- It was safe, and now it is down for a moment.
			row.down = DOWN_SECONDS
			row.flash = 1
			row.flashColor = Kit.RED
			say(`Not hit. {why}`, Kit.RED)
		else
			row.flash = 1
			row.flashColor = Kit.AMBER
			for other, each in rows do
				if not patched[other] and PatchPuzzle.urgent(puzzle, other) then
					each.hint = HINT_SECONDS
				end
			end
			say(why, Kit.AMBER)
		end
		sound("Bad")
		if not stopped then
			api.slip()
		end
	end

	for index, row in rows do
		table.insert(connections, row.button.Activated:Connect(function()
			press(index)
		end))
	end

	local clock = 0

	local function paint(dt: number)
		for index, row in rows do
			row.flash = math.max(0, row.flash - dt * 2.5)
			local wasDown = row.down > 0
			row.down = math.max(0, row.down - dt)
			row.hint = math.max(0, row.hint - dt)
			local back, edge, edgeClear = Kit.ROW, Kit.CYAN, 0.7
			if patched[index] then
				back, edge, edgeClear = PATCHED_BACK, Kit.GREEN, 0.3
				row.name.TextColor3 = Kit.GREEN
			elseif row.down > 0 then
				back, edge, edgeClear = DOWN_BACK, Kit.RED, 0
				row.tag.Text = "DOWN"
				row.tag.TextColor3 = Kit.RED
				row.tagStroke.Color = Kit.RED
				row.name.TextColor3 = Kit.DIM
			else
				if wasDown then
					row.tag.Text = if row.outside then "OUTSIDE" else "INSIDE"
					row.tag.TextColor3 = if row.outside then OUTSIDE else Kit.DIM
					row.tagStroke.Color = if row.outside then OUTSIDE else Kit.DIM
					row.name.TextColor3 = Kit.WHITE
				end
				if row.hint > 0 then
					local pulse = 0.5 + 0.5 * math.sin(clock * 14)
					edge, edgeClear = Kit.AMBER, 0.6 * (1 - pulse)
				end
			end
			row.button.BackgroundColor3 = back:Lerp(row.flashColor, row.flash * 0.35)
			row.stroke.Color = edge:Lerp(row.flashColor, row.flash)
			row.stroke.Transparency = edgeClear * (1 - row.flash)
			row.stroke.Thickness = if row.hint > 0 or row.flash > 0.3 then 2 else 1
		end
		if statusLeft > 0 then
			statusLeft -= dt
			status.TextTransparency = math.clamp(1 - statusLeft * 2, 0, 1)
		end
	end

	table.insert(connections, RunService.RenderStepped:Connect(function(delta: number)
		local dt = math.min(delta, 0.1)
		clock += dt
		paint(dt)
	end))

	drawCount()
	status.TextTransparency = 1
	if api.isGamepad then
		GuiService.SelectedObject = rows[1].button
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
		if won then
			for _, row in rows do
				row.flash = 0
				row.hint = 0
			end
			paint(0)
			status.TextTransparency = 0
		end
		local selected = GuiService.SelectedObject
		if selected and selected:IsDescendantOf(root) then
			GuiService.SelectedObject = nil
		end
	end
end

local Patch: Types.Game = {
	goal = "Patch what is hit. Outside and exploited first",
	start = start,
}

return Patch
