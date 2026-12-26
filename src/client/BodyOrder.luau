--!strict
-- Who writes the joints of people's bodies, one after the other, right after Roblox's own
-- animations. The last one wins, so the order matters: first how they walk and what they do
-- (Moves), then how they sit (SeatFit), then their arms on a gun (Sidearm).
--
-- They each had their own connection to PreSimulation, and Roblox runs those in an order of its
-- own: the walk came last, and everybody fired from the hip with their arms down (Dec 26).
--
--   BodyOrder.add(place, step)   1 comes first

local RunService = game:GetService("RunService")

local BodyOrder = {}
BodyOrder.MOVES, BodyOrder.SEAT, BodyOrder.GUN = 1, 2, 3

type Step = (dt: number) -> ()
local steps: { { place: number, step: Step } } = {}
local isOn = false

function BodyOrder.add(place: number, step: Step)
	table.insert(steps, { place = place, step = step })
	table.sort(steps, function(a, b)
		return a.place < b.place
	end)
	if isOn then
		return
	end
	isOn = true
	RunService.PreSimulation:Connect(function(dt: number)
		for _, item in steps do
			-- One that breaks does not take the others with it.
			local ok, what = pcall(item.step, dt)
			if not ok then
				task.spawn(error, what, 0)
			end
		end
	end)
end

return BodyOrder
