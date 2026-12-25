--!strict
-- The computer on the middle table while somebody is out on a strike (server/Watch.luau).
-- Its screen has the country on it then, for everybody in the hall. Whoever uses it has the
-- same map in front of them, with the sirens, lamps and shutters out there to click on.
-- The pointer over one shows how far it reaches, and one that has to load again fills up.
-- Nothing is explained, and what the server says is on the map is all there is to know:
-- that some of it is a lie, and how it can be told, is for them to find out.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage.Shared.Config)
local WatchRules = require(ReplicatedStorage.Shared.WatchRules)
local Kit = require(script.Parent.ScreenKit)
local Sounds = require(script.Parent.Sounds)
local WatchMap = require(script.Parent.WatchMap)

local W, BAR = 1120, 34
local H = BAR + math.ceil(W * WatchMap.SHAPE)
local BUTTON = 34
local LOADING = Color3.fromRGB(58, 84, 100)

type Tool = { draw: (frame: any) -> () }
type Panel = { gui: ScreenGui, map: WatchMap.Map, tools: { Tool } }

local player = Players.LocalPlayer
local Watch = {}

-- Walking, jumping and the prompts stop while it is open, as in CrisisHud.
local function setBusy(isBusy: boolean)
	player:SetAttribute("InPanel", if isBusy then true else nil)
	ProximityPromptService.Enabled = not isBusy
	task.spawn(function()
		local scripts = player:FindFirstChild("PlayerScripts")
		local module = scripts and scripts:FindFirstChild("PlayerModule")
		if module and module:IsA("ModuleScript") then
			local controls = (require(module) :: any):GetControls()
			if isBusy then
				controls:Disable()
			else
				controls:Enable()
			end
		end
	end)
end

local function circle(item: GuiObject)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(1, 0)
	corner.Parent = item
end

-- What it is, out of a few bars: a horn, a lamp and its light, the slats of a shutter.
local function picture(parent: Instance, kind: WatchRules.Kind): { Frame }
	local parts: { Frame } = {}
	local function bar(x: number, y: number, w: number, h: number, turn: number?): Frame
		local item = Kit.frame(parent, x, y, w, h, Kit.CYAN)
		item.Rotation = turn or 0
		item.ZIndex = 4
		table.insert(parts, item)
		return item
	end
	if kind == "Horn" then
		for index, tall in { 6, 6, 12, 18, 24 } do
			bar(4 + index * 4, 17 - tall / 2, 3, tall)
		end
	elseif kind == "Flood" then
		circle(bar(12, 12, 10, 10))
		for turn = 0, 7 do
			local angle = turn / 8 * math.pi * 2
			bar(17 + math.cos(angle) * 11 - 3, 17 + math.sin(angle) * 11 - 1, 6, 2, math.deg(angle))
		end
	else
		for index = 0, 4 do
			bar(7, 7 + index * 4.5, 20, 3)
		end
	end
	return parts
end

local function newTool(map: WatchMap.Map, site: WatchRules.Site, use: (string) -> ()): Tool
	local x, y = map.spot(site.x, site.z)
	local reach = WatchRules.REACH[site.kind] * map.scale * 2
	local ring = Kit.frame(map.frame, x - reach / 2, y - reach / 2, reach, reach, Kit.CYAN, 0.94)
	ring.Name = "Reach"
	ring.ZIndex = 2
	ring.Visible = false
	circle(ring)
	Kit.stroke(ring, Kit.CYAN, 0.5)

	-- No button on top of another: the horn above the station's lamp moves up.
	for _, other in WatchRules.SITES do
		local ox, oy = map.spot(other.x, other.z)
		if other.kind ~= site.kind and y < oy and math.abs(ox - x) < BUTTON and oy - y < BUTTON + 2 then
			y = oy - BUTTON - 2
		end
	end
	local isReady = true
	local button, edge = Kit.button(map.frame, x - BUTTON / 2, y - BUTTON / 2, BUTTON, BUTTON, 10, function()
		if isReady then
			use(site.id)
		end
	end)
	button.Name = site.id
	button.ClipsDescendants = true
	button.ZIndex = 5
	local fill = Kit.frame(button, 0, 0, BUTTON, BUTTON, Kit.CYAN, 0.8)
	fill.Name = "Loaded"
	local parts = picture(button, site.kind)
	local function point(isOver: boolean)
		return function()
			ring.Visible = isOver
		end
	end
	button.MouseEnter:Connect(point(true))
	button.MouseLeave:Connect(point(false))
	button.SelectionGained:Connect(point(true))
	button.SelectionLost:Connect(point(false))
	return {
		draw = function(frame)
			local left = frame.ready[site.kind] or 0
			local on = frame.on[site.id]
			isReady = left <= 0
			local share = 1 - math.clamp(left / WatchRules.REST[site.kind], 0, 1)
			fill.Size = UDim2.fromOffset(BUTTON, BUTTON * share)
			fill.Position = UDim2.fromOffset(0, BUTTON * (1 - share))
			local color = if on then Kit.WHITE elseif isReady then Kit.CYAN else LOADING
			for _, item in parts do
				item.BackgroundColor3 = color
			end
			edge.Color = color
			-- It had the helicopter in its light.
			button.BackgroundColor3 = if on == 2 then Kit.WHITE else Kit.ROW
		end,
	}
end

local function open(use: (string) -> (), leave: () -> ()): Panel
	local gui = Instance.new("ScreenGui")
	gui.Name = "WatchPanel"
	gui.DisplayOrder = 50
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets
	local frame = Kit.frame(gui, 0, 0, W, H, Kit.BACK)
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Position = UDim2.fromScale(0.5, 0.5)
	frame.Active = true
	Kit.stroke(frame, Kit.DIM, 0.3)
	local scale = Instance.new("UIScale")
	scale.Parent = frame
	local function fit()
		local size = gui.AbsoluteSize
		scale.Scale = math.clamp(math.min((size.X - 24) / W, (size.Y - 24) / H), 0.4, 1.5)
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)

	Kit.frame(frame, 0, 0, W, BAR, Kit.DIM)
	local out = Kit.button(frame, W - 90, 0, 90, BAR, 16, leave)
	out.Name = "Leave"
	out.BackgroundColor3 = Kit.INK
	out.Selectable = false
	out.Modal = true -- frees the mouse, even in first person
	local preferred = UserInputService.PreferredInput
	out.Text = if preferred == Enum.PreferredInput.Touch then "LEAVE" elseif preferred == Enum.PreferredInput.Gamepad then "B  EXIT" else "Q  EXIT"

	local map = WatchMap.new(frame, 0, BAR, W)
	local tools = {}
	for _, site in WatchRules.SITES do
		table.insert(tools, newTool(map, site, use))
	end
	gui.Parent = player:WaitForChild("PlayerGui")
	fit()
	if preferred == Enum.PreferredInput.Gamepad then
		GuiService.SelectedObject = map.frame:FindFirstChild(WatchRules.SITES[1].id) :: GuiObject?
	end
	return { gui = gui, map = map, tools = tools }
end

-- On the screen in the hall, between its bar and the line along the bottom. The missiles
-- (Screens.luau) go before it.
local function onTable(): (WatchMap.Map?, () -> boolean)
	local gui = player:WaitForChild("PlayerGui"):WaitForChild("TableScreenGui", 30)
	local back = gui and gui:FindFirstChildWhichIsA("Frame")
	if not back then
		return nil, function()
			return false
		end
	end
	local map = WatchMap.new(back, 0, 38, 560)
	map.frame.Size = UDim2.fromOffset(560, 282)
	map.frame.ZIndex = 4
	map.frame.Visible = false
	local missiles = back:FindFirstChild("LaunchTime")
	return map, function()
		return missiles == nil or not (missiles :: TextLabel).Visible
	end
end

function Watch.start(round: Instance)
	if not Config.WideMap then
		return
	end
	local remote = round:WaitForChild("WatchDesk") :: RemoteEvent
	local panel: Panel? = nil
	local small: WatchMap.Map?, isFree = nil, function()
		return false
	end
	local isOn = false
	task.spawn(function()
		small, isFree = onTable()
	end)

	local function close(isAsked: boolean)
		local p = panel
		if not p then
			return
		end
		panel = nil
		p.gui:Destroy()
		GuiService.SelectedObject = nil
		setBusy(false)
		if isAsked then
			remote:FireServer("Leave")
		end
	end
	local function leave()
		close(true)
	end

	remote.OnClientEvent:Connect(function(what: string, frame: any)
		if what == "Open" then
			if panel then
				return
			elseif player:GetAttribute("InPanel") or player:GetAttribute("InScene") then
				remote:FireServer("Leave")
				return
			end
			panel = open(function(id: string)
				Sounds.play("Breaker")
				remote:FireServer("Use", id)
			end, leave)
			setBusy(true)
			Sounds.play("Open")
		elseif what == "Close" then
			close(false)
		elseif what == "Off" then
			isOn = false
			close(false)
		elseif what == "Frame" then
			isOn = true
			if small then
				small.draw(frame)
			end
			if panel then
				panel.map.draw(frame)
				for _, tool in panel.tools do
					tool.draw(frame)
				end
			end
		end
	end)
	UserInputService.InputBegan:Connect(function(input: InputObject)
		if panel and not UserInputService:GetFocusedTextBox() and (input.KeyCode == Enum.KeyCode.Q or input.KeyCode == Enum.KeyCode.ButtonB) then
			leave()
		end
	end)
	player.CharacterRemoving:Connect(leave)
	-- A scene takes the whole picture, and the camera with it.
	player:GetAttributeChangedSignal("InScene"):Connect(function()
		if player:GetAttribute("InScene") then
			leave()
		end
	end)
	RunService.Heartbeat:Connect(function(dt: number)
		if small then
			local isShown = isOn and isFree()
			if small.frame.Visible ~= isShown then
				small.frame.Visible = isShown
			end
			if isShown and not panel then
				small.step(dt)
			end
		end
		if panel then
			panel.map.step(dt)
		end
	end)
end

return Watch
