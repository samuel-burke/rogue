--!strict
-- The list in the garage by the base (server/Garage.luau has the rest). It opens when you walk
-- in, or stand still in there at the wheel, and is gone when you leave. Nowhere else is there
-- anything of it on the screen. Closed by hand it stays closed until you come in again, or
-- use one of the desks at the back.
--
-- For a mouse, a thumb and a gamepad alike: all of it is buttons. Pointer.luau frees the
-- mouse while they are there, and a gamepad has the selection on the list, B closes it.
--
--   Garage.start(round)

local CollectionService = game:GetService("CollectionService")
local GuiService = game:GetService("GuiService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Rules = require(ReplicatedStorage.Shared.GarageRules)
local Salvage = require(ReplicatedStorage.Shared.Salvage)
local Kit = require(script.Parent.ScreenKit)

local player = Players.LocalPlayer
local Garage = {}

local TALL = 560 -- the screen is always this high to it, as in Rewards.luau
local WIDE, ROW, HEAD = 292, 38, 40
local STANDS = 0.5 -- seconds it has to stand, at the wheel
local SAYS = 3.5 -- seconds a word why not is there
local isStarted = false

export type Row = { kind: string, title: string, note: string, share: number, look: string }

-- What the list says: what they have, and the next one with how far it is. What comes after
-- that is on the main menu. Apart from the drawing, for the tests.
function Garage.rows(rewards: any?, garage: any?): { Row }
	local rows: { Row } = {}
	local tier = if rewards and type(rewards.tier) == "number" then rewards.tier else #Salvage.ORDER
	local hulls = garage and garage.hull or {}
	local lost = garage and garage.lost or {}
	for index, step in Salvage.ORDER do
		if step.kind == "Roadster" then
			continue -- it stands by the base, and there is one for all
		end
		local row: Row = { kind = step.kind, title = step.title, note = "", share = 1, look = "Ready" }
		if index > tier + 1 then
			break
		elseif index > tier then
			row.look = "Locked"
			row.share = if rewards and (rewards.need or 0) > 0 then math.clamp(rewards.got / rewards.need, 0, 1) else 0
			row.note = if rewards and (rewards.need or 0) > 0 then `LOCKED  {rewards.got} / {rewards.need}` else "LOCKED"
		elseif lost[step.kind] then
			row.look, row.note, row.share = "Lost", "BACK TOMORROW", 0
		elseif garage and garage.out == step.kind then
			row.look = "Out"
			row.note = if garage.isHere then "HERE" else "OUT THERE"
			row.share = (garage.now or 100) / 100
		else
			row.share = (hulls[step.kind] or 100) / 100
		end
		table.insert(rows, row)
	end
	return rows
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

local function corner(target: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = target
end

local function hullColor(share: number): Color3
	return if share >= 0.78 then Kit.GREEN elseif share >= 0.4 then Kit.AMBER else Kit.RED
end

-- On foot in there, or at the wheel of something that stands in there.
local function whereAmI(): string?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not root or not root:IsA("BasePart") or not humanoid or humanoid.Health <= 0 or not Rules.isIn(root.Position.X, root.Position.Z) then
		return nil
	end
	local seat = humanoid.SeatPart
	if not seat then
		return "Foot"
	end
	if seat.Name ~= "DriverSeat" then
		return nil
	end
	return if seat.AssemblyLinearVelocity.Magnitude < Rules.MEND_SPEED then "Wheel" else "Rolling"
end

local function build(ask: RemoteEvent): ((boolean) -> (), () -> ())
	local gui = Instance.new("ScreenGui")
	gui.Name = "GarageList"
	gui.DisplayOrder = 60
	gui.ResetOnSpawn = false
	gui.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Enabled = false
	gui.Parent = player:WaitForChild("PlayerGui")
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

	local panel = Kit.frame(area, 0, 0, WIDE, HEAD, Kit.INK, 0.1)
	panel.Name = "Panel"
	panel.AnchorPoint = Vector2.new(1, 0)
	panel.Position = UDim2.new(1, -16, 0, 56)
	corner(panel, 8)
	Kit.stroke(panel, Kit.CYAN, 0.7)
	local title = Kit.text(panel, 14, 10, 150, 20, 17, Kit.WHITE)
	title.Text = "GARAGE"
	local says = Kit.text(panel, 14, 0, WIDE - 28, 18, 13, Kit.AMBER)
	says.TextWrapped = false

	local setOpen: (boolean) -> ()
	local shut = Kit.button(panel, WIDE - 78, 7, 66, 26, 13, function()
		setOpen(false)
	end)
	shut.Name = "Close"
	shut.Text = "CLOSE"

	type Line = { press: TextButton, edge: UIStroke, name: TextLabel, note: TextLabel, back: Frame, fill: Frame, kind: string }
	local lines: { Line } = {}
	for index = 1, #Salvage.ORDER do
		local line: Line
		local press, edge = Kit.button(panel, 10, HEAD + (index - 1) * (ROW + 4), WIDE - 20, ROW, 15, function()
			if line.press.AutoButtonColor then
				ask:FireServer("Take", line.kind)
			end
		end)
		local name = Kit.text(press, 12, 4, 130, 20, 16, Kit.WHITE)
		name.ZIndex, name.TextWrapped = 4, false
		local note = Kit.text(press, 120, 5, WIDE - 152, 18, 13, Kit.DIM)
		note.ZIndex, note.TextWrapped = 4, false
		note.TextXAlignment = Enum.TextXAlignment.Right
		local back = Kit.frame(press, 12, ROW - 10, WIDE - 44, 4, Kit.BACK)
		back.ZIndex = 4
		corner(back, 2)
		local fill = Kit.frame(back, 0, 0, 0, 4, Kit.GREEN)
		fill.ZIndex = 5
		corner(fill, 2)
		line = { press = press, edge = edge, name = name, note = note, back = back, fill = fill, kind = "" }
		lines[index] = line
	end

	local said, saidUntil = "", 0
	local function draw()
		local rows = Garage.rows(decode(player:GetAttribute("Rewards")), decode(player:GetAttribute("Garage")))
		for index, line in lines do
			local row = rows[index]
			line.press.Visible = row ~= nil
			if not row then
				continue
			end
			local isOn = row.look == "Ready" or row.look == "Out"
			line.kind = row.kind
			line.press.Name = row.kind
			line.press.AutoButtonColor = isOn
			line.name.Text, line.note.Text = row.title, row.note
			line.name.TextColor3 = if isOn then Kit.WHITE else Kit.DIM
			line.note.TextColor3 = if row.look == "Out" then Kit.CYAN elseif row.look == "Lost" then Kit.RED else Kit.DIM
			line.edge.Transparency = if row.look == "Out" then 0.1 elseif isOn then 0.55 else 0.85
			line.fill.Size = UDim2.new(row.share, 0, 0, 4)
			line.fill.BackgroundColor3 = if row.look == "Locked" then Kit.AMBER else hullColor(row.share)
		end
		local foot = HEAD + #rows * (ROW + 4)
		says.Text = if os.clock() < saidUntil then said else ""
		says.Position = UDim2.fromOffset(14, foot)
		panel.Size = UDim2.fromOffset(WIDE, foot + (if says.Text ~= "" then 24 else 6))
	end

	setOpen = function(isOpen: boolean)
		if gui.Enabled == isOpen then
			return
		end
		gui.Enabled = isOpen
		saidUntil = 0
		if isOpen then
			draw()
			if UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
				GuiService.SelectedObject = lines[1].press
			end
		elseif GuiService.SelectedObject and GuiService.SelectedObject:IsDescendantOf(gui) then
			GuiService.SelectedObject = nil
		end
	end

	local lastNumber = (decode(player:GetAttribute("GarageSays")) or {}).number or 0
	player:GetAttributeChangedSignal("GarageSays"):Connect(function()
		local news = decode(player:GetAttribute("GarageSays"))
		if news and news.number ~= lastNumber then
			lastNumber = news.number
			said, saidUntil = tostring(news.text), os.clock() + SAYS
		end
	end)
	-- It stands there: the list has done what it is for.
	local function standing(): string
		local own = decode(player:GetAttribute("Garage"))
		return if own and own.isHere then own.out else ""
	end
	local wasHere = standing()
	player:GetAttributeChangedSignal("Garage"):Connect(function()
		local now = standing()
		if now ~= "" and now ~= wasHere then
			setOpen(false)
		end
		wasHere = now
	end)
	UserInputService.InputBegan:Connect(function(input: InputObject)
		if gui.Enabled and input.KeyCode == Enum.KeyCode.ButtonB then
			setOpen(false)
		end
	end)
	return setOpen, function()
		if gui.Enabled then
			draw()
		end
	end
end

function Garage.start(round: Instance)
	if isStarted then
		return
	end
	isStarted = true
	task.spawn(function()
		-- There is none with the test lot, and on a menu server.
		local ask = round:WaitForChild("GarageAsk", 60)
		if not ask then
			return
		end
		local setOpen, draw = build(ask :: RemoteEvent)
		local function welcome(prompt: Instance)
			if prompt:IsA("ProximityPrompt") then
				prompt.Triggered:Connect(function()
					setOpen(true)
				end)
			end
		end
		CollectionService:GetInstanceAddedSignal("GaragePrompt"):Connect(welcome)
		for _, prompt in CollectionService:GetTagged("GaragePrompt") do
			welcome(prompt)
		end
		local isIn, stoodFor = false, 0
		while true do
			local dt = task.wait(0.15)
			local where = if round:GetAttribute("State") == "Result" or player:GetAttribute("InScene") == true then nil else whereAmI()
			stoodFor = if where == "Wheel" then stoodFor + dt else 0
			if where == nil or where == "Rolling" then
				setOpen(false)
				isIn = isIn and where ~= nil
			elseif not isIn and (where == "Foot" or stoodFor >= STANDS) then
				-- Once for each time they come in.
				isIn = true
				setOpen(true)
			end
			draw()
		end
	end)
end

return Garage
