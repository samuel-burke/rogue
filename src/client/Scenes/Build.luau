--!strict
-- What more than one file of shots is made with: plain parts and lamps for this
-- player only, where a crew stands, and the sky a shot is seen under.
-- Sets.luau has the places. Figures.luau has the people.

local Lighting = game:GetService("Lighting")

local Figures = require(script.Parent.Figures)
local Types = require(script.Parent.Types)

type Stage = Types.Stage
type Figure = Figures.Figure

local DARK = Color3.fromRGB(44, 47, 50)

local Build = {}

-- 0 before `from`, 1 after `to`, soft at both ends.
function Build.ramp(t: number, from: number, to: number): number
	local x = math.clamp((t - from) / (to - from), 0, 1)
	return x * x * (3 - 2 * x)
end

function Build.part(stage: Stage, name: string, size: Vector3, at: CFrame, color: Color3, material: Enum.Material?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = false, false, false, false
	p.Size = size
	p.CFrame = at
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.Parent = stage.folder
	return p
end

function Build.rod(stage: Stage, name: string, radius: number, long: number, at: CFrame, color: Color3): Part
	local p = Build.part(stage, name, Vector3.new(long, radius * 2, radius * 2), at, color)
	p.Shape = Enum.PartType.Cylinder
	return p
end

function Build.ball(stage: Stage, name: string, wide: number, at: Vector3, color: Color3): Part
	local p = Build.part(stage, name, Vector3.new(wide, wide, wide), CFrame.new(at), color, Enum.Material.Neon)
	p.Shape = Enum.PartType.Ball
	return p
end

-- Both kinds of lamp start dark.
function Build.lampAt(stage: Stage, at: CFrame): Part
	local p = Build.part(stage, "Lamp", Vector3.new(0.2, 0.2, 0.2), at, DARK)
	p.Transparency = 1
	return p
end

function Build.spot(stage: Stage, from: Vector3, to: Vector3, angle: number, range: number, color: Color3): SpotLight
	local light = Instance.new("SpotLight")
	light.Face = Enum.NormalId.Front
	light.Angle, light.Range, light.Color = angle, range, color
	light.Brightness, light.Shadows = 0, false
	light.Parent = Build.lampAt(stage, CFrame.lookAt(from, to))
	return light
end

function Build.glow(stage: Stage, at: Vector3, range: number, color: Color3): PointLight
	local light = Instance.new("PointLight")
	light.Range, light.Color = range, color
	light.Brightness, light.Shadows = 0, false
	light.Parent = Build.lampAt(stage, CFrame.new(at))
	return light
end

-- For a part that is only seen in some shots.
function Build.show(item: BasePart, isShown: boolean)
	item.Transparency = if isShown then 0 else 1
end

-- THE CREW'S PLACES ------------------------------------------------------------------

local ROW, GAP, ROW_GAP = 4, 2.7, 3.4
Build.ROW = ROW

-- In rows of four around `front`, each row behind the one before.
function Build.inRows(crew: { Figure }, index: number, front: CFrame): CFrame
	local row = (index - 1) // ROW
	local many = math.min(#crew - row * ROW, ROW)
	local x = ((index - 1) % ROW - (many - 1) / 2) * GAP
	if row > 0 and many % 2 == ROW % 2 then
		x += GAP / 2 -- between the shoulders in front
	end
	return front * CFrame.new(x, 0, row * ROW_GAP)
end

function Build.standRows(crew: { Figure }, front: CFrame, up: number)
	for index, one in crew do
		Figures.put(one, Build.inRows(crew, index, front), Figures.stand(up))
	end
end

function Build.parkAll(list: { Figure })
	for _, one in list do
		Figures.park(one)
	end
end

-- THE SKY AND THE AIR ----------------------------------------------------------------

export type Look = { [string]: any }
export type Sky = {
	-- One of `skies`, or "" for the game's own, until the next one.
	set: (name: string) -> (),
	-- What everything is seen by where there are no lamps. `outdoor` is the same
	-- if it is not given. It may be called every frame.
	air: (color: Color3, outdoor: Color3?) -> (),
}
export type Skies = { [string]: { air: Color3, outdoor: Color3, light: Look, haze: Look, grade: Look } }

function Build.newSky(stage: Stage, skies: Skies): Sky
	local now = ""
	local undoSky: { () -> () } = {}
	local undoAir: { () -> () } = {}
	local shown: Color3? = nil
	local function clear(undo: { () -> () })
		for _, back in undo do
			back()
		end
		table.clear(undo)
	end
	local function force(item: Instance?, wanted: Look)
		if item then
			for property, value in wanted do
				table.insert(undoSky, stage.force(item, property, value))
			end
		end
	end
	local function air(color: Color3, outdoor: Color3?)
		-- A fade goes in steps too small to see.
		if shown and math.abs(shown.R - color.R) + math.abs(shown.G - color.G) + math.abs(shown.B - color.B) < 0.02 then
			return
		end
		clear(undoAir)
		shown = color
		table.insert(undoAir, stage.force(Lighting, "Ambient", color))
		table.insert(undoAir, stage.force(Lighting, "OutdoorAmbient", outdoor or color))
	end
	return {
		air = air,
		set = function(name: string)
			if name ~= now then
				now = name
				clear(undoSky)
				local sky = skies[name]
				if sky then
					force(Lighting, sky.light)
					force(Lighting:FindFirstChildOfClass("Atmosphere"), sky.haze)
					force(Lighting:FindFirstChild("Grade"), sky.grade)
				end
			end
			clear(undoAir)
			shown = nil
			local sky = skies[name]
			if sky then
				air(sky.air, sky.outdoor)
			end
		end,
	}
end

return Build
