--!strict
-- RANSOMWARE for two. One player's scanner shows which backups are scrambled.
-- The other's vault shows which are damaged. The newest one that is neither
-- brings the server back, and both have to sign it. Then they swap.
--
-- The server plays it (shared/Cyber/BackupDuo.luau). This only draws and asks.

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Kit = require(script.Parent.Parent.ScreenKit)
local Types = require(script.Parent.Types)
local Puzzle = require(ReplicatedStorage.Shared.Cyber.BackupPuzzle)
local Rules = require(ReplicatedStorage.Shared.Cyber.BackupDuo)

local W, H = 520, 270
local TOP = 44
local COLUMN_H = 196
local BAR_Y, BAR_H = 38, 100 -- one pixel a point of scramble
local SIGN_Y = 166
local NOTE_SECONDS = 2.4
local BAR = Color3.fromRGB(150, 205, 235)
local WHY = {
	Infected = "is scrambled",
	Damaged = "is damaged",
	Older = "is good, but there is a newer one",
}

type Column = {
	button: TextButton,
	stroke: UIStroke,
	bar: Frame,
	whole: TextLabel,
	mine: TextLabel,
	theirs: TextLabel,
	cross: TextLabel,
}

local function round(target: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = target
end

local function start(area: Frame, side: number, api: Types.DuoApi): Types.DuoView
	local root = Kit.layer(area, W, H)
	root.Name = "MiniGame"

	local state: any = nil
	local servers: { Rules.Server } = {}
	local columns: { Column } = {}
	local board: Frame? = nil
	local note = 0
	local isStopped = false

	local role = Kit.text(root, 4, 0, 330, 22, 18, Kit.CYAN)
	local serverText = Kit.text(root, 336, 0, 180, 22, 15, Kit.DIM)
	serverText.TextXAlignment = Enum.TextXAlignment.Right
	local help = Kit.text(root, 4, 21, W - 8, 20, 16, Kit.WHITE)
	local foot = Kit.centered(root, 0, TOP + COLUMN_H + 4, W, 24, 17, Kit.WHITE)

	local function isAlone(): boolean
		return not state.manned[3 - side]
	end
	local function hasScanner(): boolean
		return isAlone() or Rules.scanner(state.round) == side
	end
	local function hasVault(): boolean
		return isAlone() or Rules.scanner(state.round) ~= side
	end

	local function press(index: number)
		if isStopped or not state then
			return
		end
		if state.tried[index] ~= "" then
			api.sound("Bad")
			return
		end
		api.sound("Tap")
		api.send("Sign", index)
	end

	-- The row of backups, made again for each server.
	local function build()
		if board then
			board:Destroy()
		end
		table.clear(columns)
		local layer = Kit.layer(root, W, H)
		board = layer
		local list = servers[state.round].puzzle.snapshots
		local pitch = W / #list
		local width = pitch - 6
		for index, snapshot in list do
			local button, stroke = Kit.button(layer, (index - 1) * pitch + 3, TOP, width, COLUMN_H, 18, function()
				press(index)
			end)
			button.Name = "Backup" .. index
			button.AutoButtonColor = false
			round(button, 5)
			local name = Kit.centered(button, 0, 2, width, 22, 22, Kit.WHITE)
			name.Text = Rules.NAMES[index]
			local age = Kit.centered(button, 0, 22, width, 14, 12, Kit.DIM)
			age.Text = if snapshot.hoursAgo == 0 then "NOW" else `{snapshot.hoursAgo} H AGO`
			local well = Kit.frame(button, width / 2 - 11, BAR_Y, 22, BAR_H, Kit.INK)
			round(well, 2)
			local bar = Kit.frame(well, 0, BAR_H - snapshot.entropy, 22, snapshot.entropy, BAR)
			if snapshot.entropy >= Puzzle.LINE then
				bar.BackgroundColor3 = Kit.RED
			end
			local whole = Kit.centered(button, 1, BAR_Y + BAR_H + 2, width - 2, 22, 13, Kit.WHITE)
			Kit.fit(whole)
			whole.Text = if snapshot.checksumOk then "WHOLE" else "DAMAGED"
			whole.TextColor3 = if snapshot.checksumOk then Kit.GREEN else Kit.RED
			local mine = Kit.centered(button, 1, SIGN_Y, width - 2, 14, 12, Kit.CYAN)
			mine.Text = "YOU"
			local theirs = Kit.centered(button, 1, SIGN_Y + 14, width - 2, 14, 12, Kit.AMBER)
			theirs.Text = "THEM"
			local cross = Kit.centered(button, 0, BAR_Y + 26, width, 48, 44, Kit.RED)
			cross.Text = "X"
			cross.ZIndex = 6
			for _, label in { name, age, whole, mine, theirs } do
				label.ZIndex = 5
			end
			columns[index] = { button = button, stroke = stroke, bar = well, whole = whole, mine = mine, theirs = theirs, cross = cross }
		end
		for index, column in columns do
			if index > 1 then
				column.button.NextSelectionLeft = columns[index - 1].button
			end
			if index < #columns then
				column.button.NextSelectionRight = columns[index + 1].button
			end
		end
		if api.isGamepad then
			GuiService.SelectedObject = columns[#columns].button
		end
	end

	local function write()
		local puzzle = servers[state.round].puzzle
		serverText.Text = `SERVER {state.round} OF {Rules.ROUNDS}`
		if isAlone() then
			role.Text, help.Text = "SCANNER AND VAULT", `Pick the newest one that is not red and not damaged.`
		elseif hasScanner() then
			role.Text, help.Text = "YOU HAVE THE SCANNER", "Red is scrambled. Your partner sees which are damaged."
		else
			role.Text, help.Text = "YOU HAVE THE VAULT", "You see what is damaged. Your partner sees what is scrambled."
		end
		for index, column in columns do
			local mine, theirs = state.picks[side] == index, not isAlone() and state.picks[3 - side] == index
			column.bar.Visible = hasScanner()
			column.whole.Visible = hasVault()
			column.mine.Visible = mine
			column.theirs.Visible = theirs
			column.cross.Visible = state.tried[index] ~= ""
			column.stroke.Color = if mine and theirs then Kit.GREEN elseif mine then Kit.CYAN elseif theirs then Kit.AMBER else Kit.DIM
			column.stroke.Thickness = if mine or theirs then 3 else 1
			column.stroke.Transparency = if mine or theirs then 0 else 0.5
		end
		if note > 0 then
			return
		end
		foot.TextColor3 = Kit.WHITE
		if state.agreedAt > 0 then
			foot.Text, foot.TextColor3 = `RESTORING {Rules.NAMES[state.picks[side]]}`, Kit.GREEN
		elseif isAlone() then
			foot.Text = `{puzzle.server}: press one to restore it.`
		elseif state.picks[side] > 0 and state.picks[3 - side] == 0 then
			foot.Text = "Waiting for your partner to sign the same one."
		elseif state.picks[3 - side] > 0 and state.picks[side] == 0 then
			foot.Text, foot.TextColor3 = `Your partner signed {Rules.NAMES[state.picks[3 - side]]}. Is it right?`, Kit.AMBER
		elseif state.picks[side] > 0 then
			foot.Text, foot.TextColor3 = "You signed different ones.", Kit.AMBER
		else
			foot.Text = "Agree on the newest good one, then both press it."
		end
	end

	local typed = UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
		if processed or not state then
			return
		end
		-- The letters on the keyboard are the letters on the backups.
		for index = 1, #columns do
			if input.KeyCode == (Enum.KeyCode :: any)[Rules.NAMES[index]] then
				press(index)
			end
		end
	end)

	local step = RunService.RenderStepped:Connect(function(delta: number)
		if note > 0 then
			note -= delta
			if note <= 0 and state then
				note = 0
				write()
			end
		end
	end)

	return {
		draw = function(new: any)
			local old = state
			state = new
			if not old then
				servers = Rules.generate(new.seed, new.level)
			end
			if not old or new.round ~= old.round then
				build()
			end
			if old then
				if new.news.n > old.news.n then
					local name = Rules.NAMES[new.news.index]
					note = NOTE_SECONDS
					if new.news.verdict == "Right" then
						foot.Text, foot.TextColor3 = `{name} brought it back. One more server, and you swap.`, Kit.GREEN
						api.sound("Good")
					else
						foot.Text, foot.TextColor3 = `{name} {(WHY :: any)[new.news.verdict]}.`, Kit.RED
						api.sound("Bad")
						api.shake()
					end
				elseif new.picks[3 - side] ~= old.picks[3 - side] and not isAlone() then
					api.sound("Tick")
				end
			end
			write()
		end,
		stop = function()
			isStopped = true
			step:Disconnect()
			typed:Disconnect()
			local selected = GuiService.SelectedObject
			if selected and selected:IsDescendantOf(root) then
				GuiService.SelectedObject = nil
			end
		end,
	}
end

local BackupTwo: Types.Duo = {
	start = start,
}

return BackupTwo
