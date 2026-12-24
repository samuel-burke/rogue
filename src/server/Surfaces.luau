--!strict
-- Flat plastic is what every Roblox part starts as, and a big smooth face of it gives
-- the game away. This goes over what was built once, and gives the larger pieces that
-- are still plain plastic the surface they would really have. Colours stay as they are.
-- Small lamps and screens are left alone: some of them change material as they work.
--
-- Off switch: Surfaces.ENABLED = false.

local Surfaces = { ENABLED = true }

local M = Enum.Material

-- By the name of the part.
local REAL: { [string]: Enum.Material } = {
	Land = M.Grass,
	Tower = M.Concrete,
	Apron = M.Concrete,
	BlastPlate = M.Concrete,
	LandingCircle = M.Concrete,
	SubstationPad = M.Concrete,
	TowerMouth = M.Concrete,
	Kerb = M.Concrete,
	Parapet = M.Concrete,
	Ditch = M.Concrete,
	Drain = M.Concrete,
	MountBeam = M.Metal,
	MountLeg = M.Metal,
	GateBeam = M.Metal,
	Mast = M.Metal,
	Dish = M.Metal,
	Pipe = M.Metal,
	PipeBracket = M.Metal,
	Rail = M.Metal,
	RoadSign = M.Metal,
	Walkway = M.DiamondPlate,
	DecorWalkway = M.DiamondPlate,
	DecorServerBeam = M.Metal,
	DecorPlatformLip = M.Metal,
	DecorPipeCollar = M.Metal,
	DecorGarageJamb = M.Metal,
	DecorGarageHeader = M.Metal,
	DecorDoorHeader = M.Metal,
	DecorDuctGrille = M.Metal,
	Ladder = M.Metal,
	CarWheel = M.Rubber,
	CarArch = M.Rubber,
	Cable = M.Rubber,
	DecorCable = M.Rubber,
	DecorPowerCable = M.Rubber,
}
Surfaces.REAL = REAL

-- How many it changed.
function Surfaces.dress(root: Instance): number
	if not Surfaces.ENABLED then
		return 0
	end
	local count = 0
	for _, item in root:GetDescendants() do
		if item:IsA("BasePart") and item.Material == M.SmoothPlastic and item.Transparency < 1 then
			local real = REAL[item.Name]
			if real then
				item.Material = real
				count += 1
			end
		end
	end
	return count
end

return Surfaces
