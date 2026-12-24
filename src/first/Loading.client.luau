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

local FAMILY = "rbxasset://fonts/families/RobotoCondensed.json" -- as in client/ScreenKit.luau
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

-- Where Menu.luau's `cover` has it, so one becomes the other.
local name = Instance.new("TextLabel")
name.Name = "Title"
name.AnchorPoint = Vector2.new(0, 1)
name.Position = UDim2.fromScale(0, 0.52)
name.Size = UDim2.new(1, 0, 0, 70)
name.BackgroundTransparency = 1
name.TextSize = 64
name.TextColor3 = Color3.fromRGB(225, 242, 255)
name.Text = "ROGUE"
name.Parent = black
pcall(function()
	name.FontFace = Font.new(FAMILY, Enum.FontWeight.Bold)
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
		TweenService:Create(name, info, { TextTransparency = 1 }):Play()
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
