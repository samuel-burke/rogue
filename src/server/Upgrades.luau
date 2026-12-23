--!strict
-- The reward for a win: three things rise out of the floor, and the crew
-- stands on the one it wants. Most feet wins. It lasts until the game ends.
--
-- Upgrades.offer(room, seconds)   waits for the choice, gives back its name
-- Upgrades.has(id)                for whatever the upgrade changes
-- Upgrades.lend(id, isOn)         one for a while (Errands.luau). Not shown as owned
-- Upgrades.reset()                a new game

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

type Upgrade = { id: string, name: string, line: string, color: Color3 }
local ALL: { Upgrade } = {
	{ id = "Armor", name = "BLAST PLATING", line = "The base takes a fifth less damage", color = Color3.fromRGB(150, 175, 200) },
	{ id = "Foam", name = "HEAVY FOAM", line = "Extinguishers last twice as long", color = Color3.fromRGB(255, 120, 60) },
	{ id = "Legs", name = "EXO BRACES", line = "Everyone runs faster", color = Color3.fromRGB(120, 230, 120) },
	{ id = "Gloves", name = "HEAT GLOVES", line = "Hold a fuel cell twice as long", color = Color3.fromRGB(255, 195, 70) },
	{ id = "Door", name = "DOOR JACKS", line = "The garage door takes half the force", color = Color3.fromRGB(205, 205, 215) },
	{ id = "Clock", name = "SPARE PROCESSORS", line = "Every console gives you six more seconds", color = Color3.fromRGB(110, 210, 255) },
	{ id = "Shock", name = "HEAVY ROUNDS", line = "One shot takes down a drone", color = Color3.fromRGB(190, 130, 255) },
	{ id = "Medic", name = "REPAIR UNIT", line = "The base mends when nothing is wrong", color = Color3.fromRGB(100, 255, 170) },
}
local SPOTS = { Vector3.new(-9, 0, 15), Vector3.new(0, 0, 18), Vector3.new(9, 0, 15) }
local RADIUS = 3.6
local AGREE_SECONDS = 2.5 -- everyone on one pad for this long settles it

local Upgrades = {}
local random = Random.new()
local owned: { [string]: boolean } = {}
local lent: { [string]: boolean } = {}
local round: Instance

local function share()
	local names = {}
	for _, upgrade in ALL do
		if owned[upgrade.id] then
			table.insert(names, upgrade.name)
		end
	end
	round:SetAttribute("Upgrades", HttpService:JSONEncode(names))
	for _, player in Players:GetPlayers() do
		player:SetAttribute("RunBoost", if owned.Legs then 1.18 else nil)
	end
end

function Upgrades.start(newRound: Instance)
	round = newRound
	share()
	Players.PlayerAdded:Connect(share)
end

function Upgrades.has(id: string): boolean
	return owned[id] == true or lent[id] == true
end

function Upgrades.lend(id: string, isOn: boolean)
	lent[id] = if isOn then true else nil
end

function Upgrades.reset()
	table.clear(owned)
	table.clear(lent)
	share()
end

local function part(parent: Instance, name: string, size: Vector3, cframe: CFrame, color: Color3, material: Enum.Material): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.CastShadow = false
	p.Size = size
	p.CFrame = cframe
	p.Color = color
	p.Material = material
	p.Parent = parent
	return p
end

local function buildPad(parent: Instance, upgrade: Upgrade, spot: Vector3): (Model, TextLabel)
	local model = Instance.new("Model")
	model.Name = "UpgradePad"
	local flat = CFrame.Angles(0, 0, math.rad(90))
	part(model, "Base", Vector3.new(0.3, RADIUS * 2, RADIUS * 2), CFrame.new(spot + Vector3.new(0, 0.12, 0)) * flat, Color3.fromRGB(34, 38, 42), Enum.Material.DiamondPlate).Shape = Enum.PartType.Cylinder
	local ring = part(model, "Ring", Vector3.new(0.34, RADIUS * 1.55, RADIUS * 1.55), CFrame.new(spot + Vector3.new(0, 0.12, 0)) * flat, upgrade.color, Enum.Material.Neon)
	ring.Shape = Enum.PartType.Cylinder
	part(model, "Middle", Vector3.new(0.38, RADIUS * 1.4, RADIUS * 1.4), CFrame.new(spot + Vector3.new(0, 0.12, 0)) * flat, Color3.fromRGB(24, 27, 30), Enum.Material.Metal).Shape = Enum.PartType.Cylinder
	local light = Instance.new("PointLight")
	light.Color = upgrade.color
	light.Range = 12
	light.Brightness = 1.6
	light.Shadows = false
	light.Parent = ring
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromScale(7.4, 3)
	gui.StudsOffsetWorldSpace = Vector3.new(0, 7.2, 0)
	gui.LightInfluence = 0
	gui.AlwaysOnTop = true
	gui.MaxDistance = 90
	gui.Adornee = ring
	local function label(y: number, h: number, color: Color3, text: string): TextLabel
		local l = Instance.new("TextLabel")
		l.Position = UDim2.fromScale(0, y)
		l.Size = UDim2.fromScale(1, h)
		l.BackgroundTransparency = 1
		l.TextColor3 = color
		l.TextStrokeTransparency = 0.3
		l.TextScaled = true
		l.Font = Enum.Font.GothamBold
		l.Text = text
		l.Parent = gui
		return l
	end
	label(0, 0.34, upgrade.color, upgrade.name)
	label(0.36, 0.38, Color3.fromRGB(235, 240, 245), upgrade.line)
	local votes = label(0.76, 0.24, Color3.fromRGB(180, 190, 200), "")
	gui.Parent = ring
	model.Parent = parent
	return model, votes
end

function Upgrades.offer(room: Instance, seconds: number): string?
	local free = {}
	for _, upgrade in ALL do
		if not owned[upgrade.id] then
			table.insert(free, upgrade)
		end
	end
	if #free < 3 then
		return nil
	end
	random:Shuffle(free)
	local pads = {}
	for index, spot in SPOTS do
		local model, votes = buildPad(room, free[index], spot)
		pads[index] = { upgrade = free[index], spot = spot, model = model, votes = votes, count = 0 }
	end
	local giveUp = workspace:GetServerTimeNow() + seconds
	round:SetAttribute("OfferEndsAt", giveUp)
	local agreed = 0
	while workspace:GetServerTimeNow() < giveUp do
		local standing, most = 0, 0
		for _, pad in pads do
			pad.count = 0
			for _, player in Players:GetPlayers() do
				local character = player.Character
				local root = character and character:FindFirstChild("HumanoidRootPart")
				if root and root:IsA("BasePart") and ((root.Position - pad.spot) * Vector3.new(1, 0, 1)).Magnitude < RADIUS + 0.4 then
					pad.count += 1
				end
			end
			standing += pad.count
			most = math.max(most, pad.count)
			pad.votes.Text = if pad.count > 0 then string.rep("●", pad.count) else "STAND HERE"
		end
		agreed = if standing > 0 and most == #Players:GetPlayers() then agreed + 0.1 else 0
		if agreed >= AGREE_SECONDS then
			break
		end
		task.wait(0.1)
	end
	round:SetAttribute("OfferEndsAt", 0)
	-- Nobody chose: the first is as good as any.
	local best = pads[1]
	for _, pad in pads do
		if pad.count > best.count then
			best = pad
		end
	end
	owned[best.upgrade.id] = true
	share()
	round:SetAttribute("Upgraded", HttpService:JSONEncode({ name = best.upgrade.name, line = best.upgrade.line, at = workspace:GetServerTimeNow() }))
	for _, pad in pads do
		for _, p in pad.model:GetDescendants() do
			if p:IsA("BasePart") then
				TweenService:Create(p, TweenInfo.new(if pad == best then 1.4 else 0.4), { Transparency = 1 }):Play()
			elseif p:IsA("BillboardGui") and pad ~= best then
				p.Enabled = false
			end
		end
		task.delay(1.6, function()
			pad.model:Destroy()
		end)
	end
	return best.upgrade.name
end

return Upgrades
