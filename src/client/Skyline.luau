--!strict
-- The far city by day. The server builds it for the night (World.luau and
-- RoofDecor.luau): navy blocks, a few lit floors and a glow behind them. While the
-- sun is up the blocks turn into concrete and brick with rows of windows, the lit
-- floors go out one by one, and the glow behind them takes the color of the haze.
--
-- It goes by Lighting's own clock and nothing else, so it is right for the sky
-- during a day (DaySky.luau), for every scene that sets a sky of its own, and
-- for the night it goes back to afterwards.

local Lighting = game:GetService("Lighting")
local Workspace = game:GetService("Workspace")

local Skyline = {}

-- When it gets light, and when it gets dark again.
local MORNING, EVENING = { 5.4, 6.5 }, { 18, 19.4 }
local STEP = 0.04 -- of the way, before anything is touched again
-- How far the windows stand off a wall. Closer would flicker from this far away.
local OUT = 0.3
local STONE = {
	Color3.fromRGB(150, 150, 148), Color3.fromRGB(134, 122, 112), Color3.fromRGB(116, 130, 142),
	Color3.fromRGB(168, 162, 150), Color3.fromRGB(108, 112, 118), Color3.fromRGB(142, 134, 128),
}
local GLASS = Color3.fromRGB(62, 76, 90)
local GLASS_OUT = Color3.fromRGB(74, 88, 102) -- a lit floor, once its light is off
local BANDS = 9 -- of windows on a block. A NumberSequence holds 20 points

-- 0 at night, 1 by day.
function Skyline.daylight(hour: number): number
	local up = math.clamp((hour - MORNING[1]) / (MORNING[2] - MORNING[1]), 0, 1)
	local down = math.clamp((hour - EVENING[1]) / (EVENING[2] - EVENING[1]), 0, 1)
	return up * (1 - down)
end

type Block = { part: BasePart, night: Color3, day: Color3 }
type Front = { gui: SurfaceGui, frames: { Frame } }
type Floor = { part: BasePart, night: Color3, at: number }

-- Bands of windows, as a frame with holes in it. Two of them make a tower.
local BANDED: NumberSequence
do
	local points = { NumberSequenceKeypoint.new(0, 1) }
	for band = 1, BANDS do
		local from = (band - 0.55) / BANDS
		table.insert(points, NumberSequenceKeypoint.new(from, if band % 2 == 1 then 0 else 1))
		table.insert(points, NumberSequenceKeypoint.new(from + 0.01, if band % 2 == 1 then 0 else 1))
	end
	table.insert(points, NumberSequenceKeypoint.new(1, 1))
	BANDED = NumberSequence.new(points)
end

local function dress(tower: BasePart, face: Enum.NormalId, stone: Color3): Front
	local gui = Instance.new("SurfaceGui")
	gui.Name = "DayWindows"
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	gui.CanvasSize = Vector2.new(64, 256)
	gui.LightInfluence = 1
	gui.MaxDistance = 5000
	gui.ZOffset = OUT
	gui.Enabled = false
	-- No CanvasGroup: forty of those are a lot of memory on a phone.
	local frames: { Frame } = {}
	local function frame(x: number, y: number, wide: number, tall: number, color: Color3): Frame
		local f = Instance.new("Frame")
		f.BorderSizePixel = 0
		f.BackgroundColor3 = color
		f.Position = UDim2.fromScale(x, y)
		f.Size = UDim2.fromScale(wide, tall)
		f.Parent = gui
		table.insert(frames, f)
		return f
	end
	for half = 0, 1 do
		local fade = Instance.new("UIGradient")
		fade.Rotation = 90
		fade.Transparency = BANDED
		fade.Parent = frame(0.05, 0.02 + half * 0.47, 0.9, 0.47, GLASS)
	end
	for pier = 1, 4 do
		frame(pier / 5 - 0.015, 0.02, 0.03, 0.94, stone)
	end
	gui.Parent = tower
	return { gui = gui, frames = frames }
end

local started = false
function Skyline.start()
	if started then
		return
	end
	started = true
	local blocks: { Block } = {}
	local floors: { Floor } = {}
	local nightGuis: { SurfaceGui } = {}
	local dayGuis: { Front } = {}
	local glows: { { fill: Frame, night: Color3 } } = {}
	local shown = 0

	local function draw()
		local day = Skyline.daylight(Lighting.ClockTime)
		if math.abs(day - shown) < STEP and not (day ~= shown and (day == 0 or day == 1)) then
			return
		end
		shown = day
		for _, block in blocks do
			block.part.Color = block.night:Lerp(block.day, day)
		end
		for _, floor in floors do
			local isLit = day < floor.at
			floor.part.Material = if isLit then Enum.Material.Neon else Enum.Material.SmoothPlastic
			floor.part.Color = if isLit then floor.night else GLASS_OUT
		end
		for _, gui in nightGuis do
			gui.Enabled = day < 0.5
		end
		for _, one in dayGuis do
			one.gui.Enabled = day > 0.05
			for _, f in one.frames do
				f.BackgroundTransparency = 1 - day
			end
		end
		local haze = Lighting:FindFirstChildOfClass("Atmosphere")
		for _, glow in glows do
			glow.fill.BackgroundColor3 = if haze then glow.night:Lerp(haze.Color, day) else glow.night
			glow.fill.BackgroundTransparency = 0.45 * day
		end
	end

	-- The land comes in with everything else the server built.
	local function add(item: Instance)
		if not item:IsA("BasePart") then
			return
		end
		local home = item.Parent
		local isFar = home ~= nil and home.Name == "World"
		if item.Name == (if isFar then "Tower" else "DecorTower") then
			local pick = math.floor(math.abs(item.Position.X * 1.7 + item.Position.Z * 2.3)) % #STONE + 1
			local windows = item:FindFirstChildOfClass("SurfaceGui")
			if windows then
				table.insert(nightGuis, windows)
			end
			table.insert(blocks, { part = item, night = item.Color, day = STONE[pick] })
			table.insert(dayGuis, dress(item, if isFar then Enum.NormalId.Front else Enum.NormalId.Back, STONE[pick]))
		elseif item.Name == "Window" and isFar then
			-- In a random order that is the same every day.
			local at = 0.2 + 0.7 * (math.floor(math.abs(item.Position.X * 13 + item.Position.Y * 5)) % 10) / 10
			table.insert(floors, { part = item, night = item.Color, at = at })
		elseif item.Name == "Horizon" then
			local gui = item:FindFirstChildOfClass("SurfaceGui")
			local fill = gui and gui:FindFirstChildOfClass("Frame")
			if fill then
				table.insert(glows, { fill = fill, night = fill.BackgroundColor3 })
			end
		end
	end
	local outside = Workspace:WaitForChild("Outside", 30)
	local world = outside and outside:WaitForChild("World", 30)
	local room = Workspace:FindFirstChild("CommandRoom")
	for _, folder in { world, room and room:FindFirstChild("Decor") } :: { Instance? } do
		if folder then
			for _, item in folder:GetChildren() do
				add(item)
			end
		end
	end

	-- A scene sets the hour and then the haze, so both are looked at once it is
	-- done with them.
	local isWaiting = false
	local function soon()
		if not isWaiting then
			isWaiting = true
			task.defer(function()
				isWaiting = false
				draw()
			end)
		end
	end
	Lighting:GetPropertyChangedSignal("ClockTime"):Connect(soon)
	draw()
end

return Skyline
