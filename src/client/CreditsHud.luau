--!strict
-- After an assault: one card for each player with what they did best
-- (server/Credits.luau). They land one after another over the end scene.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local player = Players.LocalPlayer

local Kit = require(script.Parent.ScreenKit)
local Sounds = require(script.Parent.Sounds)

type Credit = { name: string, title: string, line: string, r: number, g: number, b: number }

local WIDE, GAP = 190, 8
local TALL = 96 -- with what they did
local SHORT = 60 -- name and title only, when there are rows of them
local SECONDS = 11

local CreditsHud = {}
local started = false

function CreditsHud.start(round: Instance)
	if started then
		return
	end
	started = true
	local gui = Instance.new("ScreenGui")
	gui.Name = "Credits"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 60
	gui.Parent = player:WaitForChild("PlayerGui")
	local shown = 0

	local function clear()
		shown += 1
		gui:ClearAllChildren()
	end

	local function show(list: { Credit })
		clear()
		local mine = shown
		-- Never over an open mini game. They land once it is shut.
		local giveUp = os.clock() + SECONDS
		while player:GetAttribute("InPanel") do
			task.wait(0.1)
			if shown ~= mine or os.clock() > giveUp then
				return
			end
		end
		-- Up to four in one row, five to eight in two, and always two across
		-- where the screen is too narrow for more.
		local camera = Workspace.CurrentCamera
		local view = if camera then camera.ViewportSize else Vector2.new(1280, 720)
		local room = gui.AbsoluteSize.X - 20 -- inside the notch
		local across = if #list <= 4 then #list else math.ceil(#list / 2)
		if room < 540 then
			across = math.min(across, 2)
		end
		local down = math.ceil(#list / across)
		local tall = if down > 1 then SHORT else TALL
		local wide = across * (WIDE + GAP) - GAP
		local holder = Kit.frame(gui, 0, 0, wide, down * (tall + GAP) - GAP, Kit.INK, 1)
		holder.AnchorPoint = Vector2.new(0.5, 0)
		-- One opened while they are up covers them.
		local link = player:GetAttributeChangedSignal("InPanel"):Connect(function()
			holder.Visible = not player:GetAttribute("InPanel")
		end)
		holder.Destroying:Once(function()
			link:Disconnect()
		end)
		-- High up on a phone, clear of the scene's title at the bottom.
		holder.Position = if view.Y < 500 then UDim2.new(0.5, 0, 0, 6) else UDim2.fromScale(0.5, 0.15)
		local scale = Instance.new("UIScale")
		scale.Scale = math.min(room / wide, math.clamp(view.Y / 830, 1, 1.3))
		scale.Parent = holder
		for index, credit in list do
			local color = Color3.fromRGB(credit.r, credit.g, credit.b)
			local row = (index - 1) // across
			local inRow = math.min(across, #list - row * across)
			-- A row that is not full sits in the middle.
			local x = (wide - inRow * (WIDE + GAP) + GAP) / 2 + (index - 1) % across * (WIDE + GAP)
			local y = row * (tall + GAP)
			local card = Kit.frame(holder, x, y + 40, WIDE, tall, Kit.INK, 0.12)
			local corner = Instance.new("UICorner")
			corner.CornerRadius = UDim.new(0, 6)
			corner.Parent = card
			Kit.stroke(card, color, 0.25, 2)
			local name = Kit.centered(card, 6, 7, WIDE - 12, 18, 15, color)
			name.TextWrapped = false
			name.TextTruncate = Enum.TextTruncate.AtEnd
			name.Text = credit.name
			Kit.centered(card, 6, 27, WIDE - 12, 26, 21, Kit.WHITE).Text = credit.title
			if down == 1 then
				Kit.centered(card, 6, 55, WIDE - 12, 34, 14, Kit.DIM).Text = credit.line
			end
			card.Visible = false
			task.delay(1.2 + index * math.min(0.45, 2 / #list), function()
				if shown ~= mine then
					return
				end
				card.Visible = true
				Sounds.play("Drop")
				TweenService:Create(card, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Position = UDim2.fromOffset(x, y) }):Play()
			end)
		end
		task.delay(SECONDS, function()
			if shown == mine then
				clear()
			end
		end)
	end

	round:GetAttributeChangedSignal("Over"):Connect(function()
		if round:GetAttribute("Over") ~= "" then
			clear()
		end
	end)
	round:GetAttributeChangedSignal("State"):Connect(function()
		if round:GetAttribute("State") ~= "Result" then
			-- The cards go when their time is up, or when the next round is on.
			if round:GetAttribute("State") == "Assault" then
				clear()
			end
			return
		end
		-- Set in the same breath as the state, and may land just after it.
		task.wait(0.1)
		local ok, list = pcall(function()
			return HttpService:JSONDecode((round:GetAttribute("Credits") or "[]") :: string)
		end)
		if ok and type(list) == "table" and #list > 0 then
			-- The loss scene has the screen to itself (Defeat.luau).
			if round:GetAttribute("Outcome") ~= "Win" then
				task.wait(11.4)
				if round:GetAttribute("State") == "Assault" or (round:GetAttribute("Over") or "") ~= "" then
					return
				end
			end
			show(list)
		end
	end)
end

return CreditsHud
