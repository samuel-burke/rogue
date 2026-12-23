--!strict
-- How hard a game is, chosen by the crew before it starts. Five steps, DEFCON 5
-- down to 1. Beating one opens the next. Harder ones earn more, and nothing else.
--
-- Threat.offer(room, open, seconds)   pads in the floor, as in Upgrades.luau
-- Threat.get()                        the multipliers for this game

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

export type Tier = {
	level: number, -- DEFCON
	word: string,
	color: Color3,
	gap: number, -- times the seconds between strikes, and between hazards
	extra: number, -- more strikes at once
	damage: number, -- times what the base loses
	seconds: number, -- times the clock of a case
	xp: number,
}

-- The words and colours are the real ones.
local TIERS: { Tier } = {
	{ level = 5, word = "FADE OUT", color = Color3.fromRGB(80, 150, 255), gap = 1, extra = 0, damage = 1, seconds = 1, xp = 1 },
	{ level = 4, word = "DOUBLE TAKE", color = Color3.fromRGB(90, 215, 120), gap = 0.92, extra = 0, damage = 1.1, seconds = 0.95, xp = 1.25 },
	{ level = 3, word = "ROUND HOUSE", color = Color3.fromRGB(250, 210, 70), gap = 0.84, extra = 1, damage = 1.2, seconds = 0.9, xp = 1.5 },
	{ level = 2, word = "FAST PACE", color = Color3.fromRGB(255, 80, 55), gap = 0.76, extra = 1, damage = 1.35, seconds = 0.85, xp = 1.9 },
	{ level = 1, word = "COCKED PISTOL", color = Color3.fromRGB(240, 242, 246), gap = 0.68, extra = 2, damage = 1.5, seconds = 0.8, xp = 2.4 },
}
local GAP, ROW_Z = 8, 19
local RADIUS = 3.4
local AGREE_SECONDS = 2.5 -- everyone on one pad for this long settles it

local Threat = {}
Threat.Count = #TIERS

local step = 1

function Threat.get(): Tier
	return TIERS[step]
end

-- 1 for DEFCON 5, up to 5 for DEFCON 1.
function Threat.step(): number
	return step
end

-- Chosen on the main menu (Lobby.luau).
function Threat.set(index: number)
	step = math.clamp(index, 1, #TIERS)
end

type Pad = { step: number, spot: Vector3, model: Model, votes: TextLabel, count: number }

local function buildPad(parent: Instance, index: number, spot: Vector3): Pad
	local tier = TIERS[index]
	local model = Instance.new("Model")
	model.Name = "ThreatPad"
	local function disc(name: string, height: number, wide: number, color: Color3, material: Enum.Material): Part
		local p = Instance.new("Part")
		p.Name = name
		p.Shape = Enum.PartType.Cylinder
		p.Anchored = true
		p.CanCollide = false
		p.CanTouch = false
		p.CanQuery = false
		p.CastShadow = false
		p.Size = Vector3.new(height, wide, wide)
		p.CFrame = CFrame.new(spot + Vector3.new(0, 0.12, 0)) * CFrame.Angles(0, 0, math.rad(90))
		p.Color = color
		p.Material = material
		p.Parent = model
		return p
	end
	disc("Base", 0.3, RADIUS * 2, Color3.fromRGB(34, 38, 42), Enum.Material.DiamondPlate)
	local ring = disc("Ring", 0.34, RADIUS * 1.55, tier.color, Enum.Material.Neon)
	disc("Middle", 0.38, RADIUS * 1.4, Color3.fromRGB(24, 27, 30), Enum.Material.Metal)
	local light = Instance.new("PointLight")
	light.Color = tier.color
	light.Range = 12
	light.Brightness = 1.4
	light.Shadows = false
	light.Parent = ring

	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromScale(7, 3)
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
	label(0, 0.38, tier.color, `DEFCON {tier.level}`)
	label(0.4, 0.28, Color3.fromRGB(235, 240, 245), `{tier.word}  XP x{tier.xp}`)
	local votes = label(0.74, 0.24, Color3.fromRGB(180, 190, 200), "")
	gui.Parent = ring
	model.Parent = parent
	return { step = index, spot = spot, model = model, votes = votes, count = 0 }
end

-- `open` is how many steps the crew has opened. With one there is nothing to choose.
function Threat.offer(room: Instance, open: number, seconds: number)
	open = math.clamp(open, 1, #TIERS)
	-- Nobody chose: the same as last time, if this crew can.
	step = math.min(step, open)
	if open < 2 then
		return
	end
	local pads: { Pad } = {}
	for index = 1, open do
		pads[index] = buildPad(room, index, Vector3.new((index - (open + 1) / 2) * GAP, 0, ROW_Z))
	end
	local giveUp = os.clock() + seconds
	local agreed = 0
	while os.clock() < giveUp do
		local most = 0
		local crew = Players:GetPlayers()
		for _, pad in pads do
			pad.count = 0
			for _, player in crew do
				local character = player.Character
				local root = character and character:FindFirstChild("HumanoidRootPart")
				if root and root:IsA("BasePart") and ((root.Position - pad.spot) * Vector3.new(1, 0, 1)).Magnitude < RADIUS + 0.4 then
					pad.count += 1
				end
			end
			most = math.max(most, pad.count)
			pad.votes.Text = string.rep("●", pad.count)
		end
		agreed = if most > 0 and most == #crew then agreed + 0.1 else 0
		if agreed >= AGREE_SECONDS then
			break
		end
		task.wait(0.1)
	end
	local best: Pad? = nil
	for _, pad in pads do
		-- A tie goes to the easier one.
		if pad.count > (if best then best.count else 0) then
			best = pad
		end
	end
	if best then
		step = best.step
	end
	for _, pad in pads do
		local isChosen = pad.step == step
		for _, item in pad.model:GetDescendants() do
			if item:IsA("BasePart") then
				TweenService:Create(item, TweenInfo.new(if isChosen then 1.4 else 0.4), { Transparency = 1 }):Play()
			elseif item:IsA("BillboardGui") and not isChosen then
				item.Enabled = false
			end
		end
		task.delay(1.6, function()
			pad.model:Destroy()
		end)
	end
end

return Threat
