--!strict
-- The console in the ship's cabin: what can be seen from orbit, and the two
-- steps of the order. The answer is never sent here. Draws only when the round
-- changes, and is off unless the local player is aboard.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local Kit = require(script.Parent.ScreenKit)

-- The layout's size in pixels, and the smallest console it is made for.
local WIDTH, HEIGHT = 720, 420
local MIN_SIZE = Vector2.new(6, 3.5)
-- Studs from the console that count as aboard. Keep it no larger than the
-- distance the server allows.
local ABOARD = 16
local TICK = 0.5

local ACTIONS = {
	{ id = "PUSH", label = "PUSH DOWN" },
	{ id = "OFF", label = "SHUT OFF" },
	{ id = "BLIND", label = "BLIND IT" },
}
local COLUMNS = {
	{ name = "NO.", x = 12, w = 60 },
	{ name = "HULL", x = 80, w = 130 },
	{ name = "BEACON", x = 220, w = 190 },
	{ name = "SECTOR", x = 424, w = 130 },
	{ name = "FUEL", x = 580, w = 120 },
}

type ShipData = {
	fix: string,
	sun: number,
	lamp: string,
	contacts: { { hull: string, beacon: string, sector: number, fuel: number } },
	keys: { string },
}

local SatelliteScreens = {}

local function findConsole(rocket: Instance): BasePart
	while true do
		for _, item in rocket:GetDescendants() do
			if item.Name == "Console" and item:IsA("BasePart") and item.Size.X >= MIN_SIZE.X and item.Size.Y >= MIN_SIZE.Y then
				return item
			end
		end
		task.wait(1)
	end
end

local function build(round: Instance, console: BasePart, request: RemoteEvent)
	local pixels = math.ceil(math.max(WIDTH / console.Size.X, HEIGHT / console.Size.Y))
	local gui = Kit.screen(console, pixels)
	gui.Name = "SatelliteGui"
	gui.Enabled = false
	local canvasW, canvasH = math.floor(console.Size.X * pixels), math.floor(console.Size.Y * pixels)
	Kit.backing(gui, canvasW, canvasH)
	local root = Kit.layer(gui, WIDTH, HEIGHT, 2)
	root.Position = UDim2.fromOffset((canvasW - WIDTH) // 2, (canvasH - HEIGHT) // 2)

	local header = Kit.header(root, WIDTH, 44, 28)
	header.title.Text = "ORBIT CONSOLE"
	local readings = Kit.centered(root, 0, 46, WIDTH, 28, 24, Kit.AMBER)

	local list = Kit.layer(root, WIDTH, HEIGHT)
	local locked = Kit.layer(root, WIDTH, HEIGHT)
	local buttons: { TextButton } = {}
	local function button(parent: Instance, x: number, y: number, w: number, h: number, size: number, onPress: () -> ())
		local b, line = Kit.button(parent, x, y, w, h, size, onPress)
		table.insert(buttons, b)
		return b, line
	end

	-- Picking is local. Nothing reaches the server until LOCK.
	local picked: number? = nil
	local action: string? = nil
	local draw: () -> ()

	for _, column in COLUMNS do
		Kit.text(list, column.x, 74, column.w, 20, 18, Kit.DIM).Text = column.name
	end
	local rowLines: { UIStroke } = {}
	local cells: { { TextLabel } } = {}
	local rows: { TextButton } = {}
	for index = 1, 5 do
		local row, line = button(list, 4, 96 + (index - 1) * 45, WIDTH - 8, 42, 24, function()
			picked = index
			draw()
		end)
		rows[index] = row
		rowLines[index] = line
		cells[index] = {}
		for number, column in COLUMNS do
			local cell = Kit.text(row, column.x - 4, 0, column.w, 42, 26, Kit.WHITE)
			cell.ZIndex = 4
			cells[index][number] = cell
		end
	end

	local actionLines: { UIStroke } = {}
	for index, info in ACTIONS do
		local b, line = button(list, 4 + (index - 1) * 240, 325, 232, 44, 25, function()
			action = info.id
			draw()
		end)
		b.Text = info.label
		actionLines[index] = line
	end
	local lock = button(list, 4, 373, WIDTH - 8, 46, 28, function()
		if picked and action then
			request:FireServer("Lock", picked, action)
		end
	end)

	local lockedSays = Kit.centered(locked, 0, 78, WIDTH, 46, 30, Kit.RED)
	Kit.fit(lockedSays)
	local keyButtons: { TextButton } = {}
	for index = 1, 10 do
		local column, row = (index - 1) % 2, (index - 1) // 2
		local b: TextButton
		b = button(locked, 8 + column * 356, 128 + row * 48, 348, 44, 27, function()
			request:FireServer("Key", b.Text)
		end)
		keyButtons[index] = b
	end
	local unlock = button(locked, 210, 372, 300, 46, 26, function()
		request:FireServer("Unlock")
	end)
	unlock.Text = "UNLOCK"

	local function decoded(name: string): any
		local value = round:GetAttribute(name)
		return if type(value) == "string" and value ~= "" then HttpService:JSONDecode(value) else nil
	end

	local data: ShipData? = nil

	function draw()
		data = decoded("SatelliteData")
		local held: { contact: number, action: string }? = decoded("SatelliteLock")
		local shipData = data
		if not shipData then
			picked, action = nil, nil
			return
		end
		readings.Text = `FIX {shipData.fix}     SUN IN SECTOR {shipData.sun}     KEY LAMP {shipData.lamp}`
		list.Visible = held == nil
		locked.Visible = held ~= nil

		for index, contact in shipData.contacts do
			local values = { tostring(index), contact.hull, contact.beacon, tostring(contact.sector), `{contact.fuel}%` }
			for number, value in values do
				cells[index][number].Text = value
			end
			rowLines[index].Color = if picked == index then Kit.AMBER else Kit.CYAN
			rowLines[index].Thickness = if picked == index then 3 else 1
			rows[index].BackgroundColor3 = if picked == index then Color3.fromRGB(70, 48, 12) else Kit.ROW
		end
		local label = ""
		for index, info in ACTIONS do
			actionLines[index].Color = if action == info.id then Kit.AMBER else Kit.CYAN
			actionLines[index].Thickness = if action == info.id then 3 else 1
			if action == info.id then
				label = info.label
			end
		end
		lock.Text = if picked and action then `LOCK {picked}: {label}` else "LOCK"
		lock.TextColor3 = if picked and action then Kit.RED else Kit.DIM

		if held then
			local contact = shipData.contacts[held.contact]
			local words = ""
			for _, info in ACTIONS do
				if info.id == held.action then
					words = info.label
				end
			end
			lockedSays.Text = `LOCKED {held.contact}, {contact.hull} HULL: {words}`
			for index, b in keyButtons do
				b.Text = shipData.keys[index] or ""
			end
		end
	end

	-- Only ticks while there is a mystery to show.
	local ticking = false
	local function aboard(): boolean
		local character = Players.LocalPlayer.Character
		local body = character and character:FindFirstChild("HumanoidRootPart")
		return body ~= nil and body:IsA("BasePart") and (body.Position - console.Position).Magnitude <= ABOARD
	end
	local function check()
		local here = data ~= nil and aboard()
		if gui.Enabled ~= here then
			gui.Enabled = here
			for _, b in buttons do
				b.Active = here
			end
		end
		if here then
			local ends = round:GetAttribute("EndsAt")
			local left = if type(ends) == "number" then math.max(0, math.ceil(ends - Workspace:GetServerTimeNow())) else 0
			header.time.Text = string.format("%02d:%02d", left // 60, left % 60)
		end
	end
	local function watch()
		check()
		if data and not ticking then
			ticking = true
			task.spawn(function()
				while data do
					task.wait(TICK)
					check()
				end
				ticking = false
			end)
		end
	end

	-- A new round changes many values at once. Draw once for all of them.
	local isWaiting = false
	local function redraw(name: string)
		if (name == "SatelliteData" or name == "SatelliteLock") and not isWaiting then
			isWaiting = true
			task.defer(function()
				isWaiting = false
				draw()
				watch()
			end)
		end
	end
	round.AttributeChanged:Connect(redraw)
	for _, b in buttons do
		b.Active = false
	end
	draw()
	watch()
end

-- Returns at once. The console is set up when the rocket has one.
function SatelliteScreens.start(round: Instance)
	task.spawn(function()
		local request = round:WaitForChild("RequestSatellite") :: RemoteEvent
		local console = findConsole(Workspace:WaitForChild("Rocket"))
		build(round, console, request)
	end)
end

return SatelliteScreens
