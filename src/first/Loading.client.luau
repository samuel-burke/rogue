--!strict
-- The first thing a player sees: black, the name, and a thin line that fills while the
-- game comes in. It takes the place of Roblox's own loading screen and goes when there
-- is something to look at: the menu with the crew in it, or the game itself for
-- somebody who joins one that is on.
--
-- It stands alone. It requires nothing, so nothing that breaks can break it, and it
-- goes by itself after a while whatever happens: a player who is stuck behind black is
-- worse off than one who sees the room fill up.

local Players = game:GetService("Players")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local LONGEST = 60 -- seconds, however slowly it loads
local GRACE = 12 -- once it has loaded, for our own scripts to say they are up
local FIGURES = 3 -- and the menu's people get this long to walk in
local FADE = 0.9
local WIDE = 120

local startedAt = os.clock()

local player = Players.LocalPlayer
while not player do
	task.wait()
	player = Players.LocalPlayer
end

local gui = Instance.new("ScreenGui")
gui.Name = "Loading"
gui.ResetOnSpawn = false
gui.ScreenInsets = Enum.ScreenInsets.None
gui.DisplayOrder = 1000
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

local black = Instance.new("Frame")
black.Size = UDim2.fromScale(1, 1)
black.BackgroundColor3 = Color3.fromRGB(3, 8, 12)
black.BorderSizePixel = 0
black.Parent = gui

-- Where Menu.luau's `cover` has it, so one becomes the other. The picture is client/Logo.luau's.
local LOGO = "rbxassetid://76955525375144"
local name = Instance.new("ImageLabel")
name.Name = "Title"
name.AnchorPoint = Vector2.new(0.5, 1)
name.Position = UDim2.fromScale(0.5, 0.54)
name.Size = UDim2.fromOffset(420, 131)
name.BackgroundTransparency = 1
name.Image = LOGO
name.Parent = black
-- In letters until the picture is here.
local plain = Instance.new("TextLabel")
plain.Name = "Plain"
plain.Size = UDim2.fromScale(1, 1)
plain.BackgroundTransparency = 1
plain.TextSize = 64
plain.TextColor3 = Color3.fromRGB(225, 242, 255)
plain.Text = "ROGUE"
plain.Parent = name
pcall(function()
	plain.FontFace = Font.new("rbxasset://fonts/families/RobotoCondensed.json", Enum.FontWeight.Bold)
end)

local track = Instance.new("Frame")
track.Name = "Line"
track.AnchorPoint = Vector2.new(0.5, 0)
track.Position = UDim2.fromScale(0.5, 0.56)
track.Size = UDim2.fromOffset(WIDE, 1)
track.BackgroundColor3 = Color3.fromRGB(100, 140, 170)
track.BackgroundTransparency = 0.75
track.BorderSizePixel = 0
track.Parent = black
local fill = Instance.new("Frame")
fill.Name = "Fill"
fill.Size = UDim2.fromScale(0, 1)
fill.BackgroundColor3 = Color3.fromRGB(225, 242, 255)
fill.BackgroundTransparency = 0.2
fill.BorderSizePixel = 0
fill.Parent = track

local isGone = false
-- A strip of it jumps to the side for a moment, now and then.
local slip = Instance.new("ImageLabel")
slip.Name = "Slip"
slip.BackgroundTransparency = 1
slip.Image = LOGO
slip.ImageColor3 = Color3.fromRGB(70, 225, 255)
slip.ImageTransparency = 0.25
slip.ImageRectSize = Vector2.new(1024, 40)
slip.Size = UDim2.fromScale(1, 40 / 320)
slip.Visible = false
slip.Parent = name
task.spawn(function()
	while not isGone do
		task.wait(1.4 + math.random() * 2.5)
		for _ = 1, 4 do
			local y = math.random(4, 18) * 10
			slip.ImageRectOffset = Vector2.new(0, y)
			slip.Position = UDim2.fromScale((math.random() - 0.5) * 0.08, y / 320)
			slip.Visible = not isGone and name.IsLoaded
			task.wait(0.05)
		end
		slip.Visible = false
	end
end)

local function go()
	if isGone then
		return
	end
	isGone = true
	task.delay(FADE + 0.1, function()
		gui:Destroy()
	end)
	-- Nothing under it has to wait for the end of the fade.
	black.Active = false
	pcall(function()
		local info = TweenInfo.new(FADE, Enum.EasingStyle.Sine, Enum.EasingDirection.Out)
		TweenService:Create(black, info, { BackgroundTransparency = 1 }):Play()
		TweenService:Create(name, info, { ImageTransparency = 1 }):Play()
		TweenService:Create(plain, info, { TextTransparency = 1 }):Play()
		TweenService:Create(track, info, { BackgroundTransparency = 1 }):Play()
		TweenService:Create(fill, info, { BackgroundTransparency = 1 }):Play()
	end)
end
-- Set before anything here can go wrong or wait.
task.delay(LONGEST, go)

gui.Parent = player:WaitForChild("PlayerGui")
pcall(function()
	ReplicatedFirst:RemoveDefaultLoadingScreen()
end)

local loadedAt: number? = nil
local upAt: number? = nil
while not isGone do
	local now = os.clock()
	plain.Visible = not name.IsLoaded
	if not loadedAt and game:IsLoaded() then
		loadedAt = now
	end
	if not upAt and player:GetAttribute("ClientUp") == true then
		upAt = now
	end
	if loadedAt and upAt then
		-- The people in the menu come in one by one, a moment after it.
		local isMenu = player.PlayerGui:FindFirstChild("MainMenu") ~= nil
		if not isMenu or Workspace:FindFirstChild("MenuCrew") or now - math.max(loadedAt, upAt) > FIGURES then
			fill.Size = UDim2.fromScale(1, 1)
			go()
		end
	elseif loadedAt and now - loadedAt > GRACE then
		go()
	end
	if not isGone then
		-- It cannot know how much is left, so it only ever slows down.
		local goal = (if loadedAt then 0.6 else 0) + (if upAt then 0.3 else 0)
		local share = math.max(goal, 1 - math.exp(-(now - startedAt) / 14))
		fill.Size = UDim2.fromScale(math.min(share, 0.95), 1)
		task.wait(0.05)
	end
end
