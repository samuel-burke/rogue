--!strict
-- What a rank and the job patches look like on the base clothes: small plain
-- parts welded over the jacket (Crew.luau). The arm band keeps the crew colour,
-- because that is how people tell each other apart. Never on the space suit.

local Service = require(script.Parent.Service)

local RIBBONS = {
	{ Color3.fromRGB(120, 34, 34), Color3.fromRGB(214, 206, 180), Color3.fromRGB(38, 56, 96) },
	{ Color3.fromRGB(64, 92, 58), Color3.fromRGB(206, 168, 60), Color3.fromRGB(64, 92, 58) },
	{ Color3.fromRGB(38, 56, 96), Color3.fromRGB(190, 196, 204), Color3.fromRGB(120, 34, 34) },
}
local CLOTH = Color3.fromRGB(44, 48, 44)
local PALE = Color3.fromRGB(198, 190, 160)
local BRASS = Color3.fromRGB(226, 176, 62)
local PREFIX = "Rank_"

local Insignia = {}

-- `patches` holds 0 to 3 for each job, in the order of Service.Jobs.
function Insignia.dress(character: Model, gear: Model, rank: number, patches: { number })
	for _, old in gear:GetChildren() do
		if string.sub(old.Name, 1, #PREFIX) == PREFIX then
			old:Destroy()
		end
	end
	-- Sizes and places are in studs from the middle of a body part. -Z is ahead.
	local function pin(limb: string, name: string, size: Vector3, at: CFrame, color: Color3, material: Enum.Material?)
		local base = character:FindFirstChild(limb)
		if not base or not base:IsA("BasePart") then
			return
		end
		local p = Instance.new("Part")
		p.Name = PREFIX .. name
		p.Size = size
		p.CFrame = base.CFrame * at
		p.Color = color
		p.Material = material or Enum.Material.SmoothPlastic
		p.CanCollide = false
		p.CanTouch = false
		p.CanQuery = false
		p.CastShadow = false
		p.Massless = true
		local joint = Instance.new("Weld")
		joint.Part0 = base
		joint.Part1 = p
		joint.C0 = at
		joint.Parent = p
		p.Parent = gear
	end
	local METAL = Enum.Material.Metal
	local look = Service.lookFor(rank)

	for side, sign in { Left = -1, Right = 1 } do
		if look.band then
			pin(side .. "UpperArm", "Band", Vector3.new(1.01, 0.07, 1.02), CFrame.new(0, 0.175, 0), look.band, METAL)
		end
		if look.boards then
			pin(side .. "UpperArm", "Board", Vector3.new(0.72, 0.06, 0.46), CFrame.new(0, 0.565, 0), CLOTH)
			pin(side .. "UpperArm", "BoardLine", Vector3.new(0.09, 0.08, 0.48), CFrame.new(sign * 0.3, 0.565, 0), look.boards, METAL)
			local stars = look.stars or 0
			for index = 1, stars do
				local x = (index - (stars + 1) / 2) * 0.13 - sign * 0.06
				pin(side .. "UpperArm", "Star", Vector3.new(0.08, 0.04, 0.08), CFrame.new(x, 0.61, 0) * CFrame.Angles(0, math.rad(45), 0), BRASS, METAL)
			end
		end
		if look.cuffs then
			pin(side .. "LowerArm", "Cuff", Vector3.new(1.04, 0.08, 1.05), CFrame.new(0, -0.12, 0), look.cuffs, METAL)
		end
		if look.tabs then
			pin("UpperTorso", "Tab", Vector3.new(0.13, 0.2, 0.03), CFrame.new(sign * 0.56, 0.78, -0.535), look.tabs, METAL)
		end
	end
	for index = 1, look.stripes or 0 do
		pin("RightUpperArm", "Stripe", Vector3.new(0.03, 0.06, 0.52), CFrame.new(0.487, -0.12 - index * 0.12, 0), PALE)
	end
	-- Above the pass card, on the left of the chest.
	for row = 1, look.ribbons or 0 do
		for index, color in RIBBONS[(row - 1) % #RIBBONS + 1] do
			pin("UpperTorso", "Ribbon", Vector3.new(0.14, 0.08, 0.03), CFrame.new(-0.72 + (index - 2) * 0.14, 0.26 + row * 0.1, -0.535), color)
		end
	end
	if look.buckle then
		pin("LowerTorso", "Buckle", Vector3.new(0.34, 0.22, 0.05), CFrame.new(0, 0.069, -0.61), look.buckle, METAL)
	end
	if look.cord then
		local from, to = Vector3.new(0.92, 0.84, -0.545), Vector3.new(0.54, 0.12, -0.545)
		local at = CFrame.lookAt((from + to) / 2, to)
		pin("UpperTorso", "Cord", Vector3.new(0.06, 0.05, (to - from).Magnitude), at, look.cord)
	end
	-- Two rows of three on the outside of the left sleeve.
	for index = 1, #Service.Jobs do
		local step = patches[index] or 0
		if step > 0 then
			local column, row = (index - 1) % 3, (index - 1) // 3
			pin("LeftUpperArm", "Patch", Vector3.new(0.03, 0.18, 0.18), CFrame.new(-0.487, -0.2 - row * 0.23, (column - 1) * 0.23), Service.Metals[step], METAL)
		end
	end
end

return Insignia
