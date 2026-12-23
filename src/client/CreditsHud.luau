--!strict
-- After an assault: one card for each player with what they did best
-- (server/Credits.luau). They land one after another over the end scene.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Kit = require(script.Parent.ScreenKit)
local Sounds = require(script.Parent.Sounds)

type Credit = { name: string, title: string, line: string, r: number, g: number, b: number }

local WIDE, TALL, GAP = 190, 84, 10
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
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	local shown = 0

	local function clear()
		shown += 1
		gui:ClearAllChildren()
	end

	local function show(list: { Credit })
		clear()
		local mine = shown
		local holder = Kit.frame(gui, 0, 0, #list * (WIDE + GAP) - GAP, TALL, Kit.INK, 1)
		holder.AnchorPoint = Vector2.new(0.5, 0)
		holder.Position = UDim2.fromScale(0.5, 0.15)
		local camera = Workspace.CurrentCamera
		local room = if camera then camera.ViewportSize.X - 30 else 800
		local scale = Instance.new("UIScale")
		scale.Scale = math.min(1, room / holder.Size.X.Offset)
		scale.Parent = holder
		for index, credit in list do
			local color = Color3.fromRGB(credit.r, credit.g, credit.b)
			local x = (index - 1) * (WIDE + GAP)
			local card = Kit.frame(holder, x, 40, WIDE, TALL, Kit.INK, 0.12)
			local corner = Instance.new("UICorner")
			corner.CornerRadius = UDim.new(0, 6)
			corner.Parent = card
			Kit.stroke(card, color, 0.25, 2)
			Kit.centered(card, 6, 8, WIDE - 12, 18, 14, color).Text = credit.name
			Kit.centered(card, 6, 27, WIDE - 12, 26, 21, Kit.WHITE).Text = credit.title
			Kit.centered(card, 6, 56, WIDE - 12, 18, 14, Kit.DIM).Text = credit.line
			card.Visible = false
			task.delay(1.2 + index * 0.45, function()
				if shown ~= mine then
					return
				end
				card.Visible = true
				Sounds.play("Drop")
				TweenService:Create(card, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Position = UDim2.fromOffset(x, 0) }):Play()
			end)
		end
		task.delay(SECONDS, function()
			if shown == mine then
				clear()
			end
		end)
	end

	round:GetAttributeChangedSignal("State"):Connect(function()
		if round:GetAttribute("State") ~= "Result" then
			return -- the cards go when their time is up
		end
		-- Set in the same breath as the state, and may land just after it.
		task.wait(0.1)
		local ok, list = pcall(function()
			return HttpService:JSONDecode((round:GetAttribute("Credits") or "[]") :: string)
		end)
		if ok and type(list) == "table" and #list > 0 then
			show(list)
		end
	end)
end

return CreditsHud
