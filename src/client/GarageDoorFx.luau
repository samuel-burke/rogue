--!strict
-- The garage door as it is heard and felt (server/GarageDoor.luau): its motor, every blow on
-- it from outside, and when it falls in.
--
--   GarageDoorFx.start(round)

local Workspace = game:GetService("Workspace")

local Cinema = require(script.Parent.Cinema)
local Foley = require(script.Parent.Foley)

local AT = Vector3.new(0, 5, 34)

local GarageDoorFx = {}

function GarageDoorFx.start(round: Instance)
	local function near(): number
		local camera = Workspace.CurrentCamera
		return if camera then math.clamp(1 - (camera.CFrame.Position - AT).Magnitude / 75, 0, 1) else 0
	end
	round:GetAttributeChangedSignal("DoorBang"):Connect(function()
		Foley.at("Slam", AT, 0.8)
		Cinema.shake(0.16 * near())
	end)
	round:GetAttributeChangedSignal("GarageDoor"):Connect(function()
		if round:GetAttribute("GarageDoor") == "Broken" then
			Foley.at("PryBreak", AT)
			Foley.at("DroneCrash", AT)
			Cinema.shake(0.6 * near())
		else
			Foley.at("MotorDoor", AT, 0.35)
		end
	end)
end

return GarageDoorFx
