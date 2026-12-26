--!strict
-- The game's name as on the store page (assets/store/logo.png, build_bots.py `logo`), which
-- twitches now and then: strips of it jump to the side for a moment, with a ghost behind
-- them, and it is whole again (Samuel, Dec 26: "a nice glitchy little animation", "It can be
-- short").
--
--   Logo.put(parent, wide, z?)      a frame `wide` across. Place it like any other. It stops
--                                   by itself when it is destroyed
--
-- first/Loading.client.luau requires nothing, so it has the picture without the twitch: it
-- has to be the same one.

local RunService = game:GetService("RunService")

local Logo = {}

Logo.IMAGE = "rbxassetid://76955525375144"
Logo.SIZE = Vector2.new(1024, 320)
-- Where the letters are in the picture: the rest is their glow.
Logo.LEFT, Logo.TOP, Logo.WIDE, Logo.TALL = 62, 68, 902, 184

local STRIPS = 16
local LASTS = 0.22 -- seconds
local FRAME = 0.045 -- each jump holds this long
local EVERY = NumberRange.new(3, 6.5)
local GHOST = Color3.fromRGB(70, 225, 255)

local function strip(parent: Instance, index: number, color: Color3?, z: number): ImageLabel
	local tall = Logo.SIZE.Y / STRIPS
	local image = Instance.new("ImageLabel")
	image.BackgroundTransparency = 1
	image.Image = Logo.IMAGE
	image.ImageRectOffset = Vector2.new(0, (index - 1) * tall)
	image.ImageRectSize = Vector2.new(Logo.SIZE.X, tall)
	image.Position = UDim2.fromScale(0, (index - 1) / STRIPS)
	image.Size = UDim2.fromScale(1, 1 / STRIPS)
	image.ZIndex = z
	if color then
		image.ImageColor3 = color
		image.ImageTransparency = 0.45
		image.Visible = false
	end
	image.Parent = parent
	return image
end

function Logo.put(parent: Instance, wide: number, z: number?): Frame
	local layer = z or 1
	local frame = Instance.new("Frame")
	frame.Name = "Logo"
	frame.BackgroundTransparency = 1
	frame.Size = UDim2.fromOffset(wide, wide * Logo.SIZE.Y / Logo.SIZE.X)
	frame.ZIndex = layer
	frame.Parent = parent
	-- Whole while it is quiet: strips show their seams at odd sizes.
	local whole = Instance.new("ImageLabel")
	whole.Name = "Whole"
	whole.BackgroundTransparency = 1
	whole.Size = UDim2.fromScale(1, 1)
	whole.Image = Logo.IMAGE
	whole.ZIndex = layer
	whole.Parent = frame

	local strips: { ImageLabel }, ghosts: { ImageLabel } = {}, {}
	for index = 1, STRIPS do
		ghosts[index] = strip(frame, index, GHOST, layer)
		strips[index] = strip(frame, index, nil, layer)
		strips[index].Visible = false
	end
	local random = Random.new()
	local nextAt = os.clock() + random:NextNumber(1, 2)
	local endsAt, jumpsAt = 0, 0
	local function calm()
		endsAt = 0
		nextAt = os.clock() + random:NextNumber(EVERY.Min, EVERY.Max)
		whole.Visible = true
		for index = 1, STRIPS do
			strips[index].Visible, ghosts[index].Visible = false, false
		end
	end
	local function jump()
		whole.Visible = false
		-- Two or three bands of it go, the rest stays where it is.
		local offs: { number } = table.create(STRIPS, 0)
		for _ = 1, random:NextInteger(2, 3) do
			local from, off = random:NextInteger(4, STRIPS - 3), random:NextNumber(0.012, 0.05) * (if random:NextNumber() < 0.5 then -1 else 1)
			for index = from, math.min(STRIPS, from + random:NextInteger(0, 2)) do
				offs[index] = off
			end
		end
		for index = 1, STRIPS do
			local y, off = (index - 1) / STRIPS, offs[index]
			strips[index].Position = UDim2.fromScale(off, y)
			strips[index].Visible = true
			ghosts[index].Position = UDim2.fromScale(-off * 0.7, y)
			ghosts[index].Visible = off ~= 0
		end
	end
	local link: RBXScriptConnection
	link = RunService.Heartbeat:Connect(function()
		local clock = os.clock()
		if endsAt == 0 then
			if clock >= nextAt then
				endsAt, jumpsAt = clock + LASTS, 0
			end
		elseif clock >= endsAt then
			calm()
		elseif clock >= jumpsAt then
			jumpsAt = clock + FRAME
			jump()
		end
	end)
	frame.Destroying:Connect(function()
		link:Disconnect()
	end)
	return frame
end

return Logo
