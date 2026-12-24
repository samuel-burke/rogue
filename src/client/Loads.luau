--!strict
-- One line for every sound that has to be fetched. Roblox turns sounds away
-- when too many are asked for at once, and at the start five modules each load
-- their own. Every new file waits here for its turn, GAP seconds after the one
-- before. A file that has been asked for already does not wait again.

local Loads = {}
Loads.GAP = 0.25

local nextAt = 0
local asked: { [string]: boolean } = {}

-- Gives the player its file, and waits for its turn first. `isUrgent` goes
-- straight away (music that is wanted now), and the rest moves back for it.
function Loads.set(p: AudioPlayer, asset: string, isUrgent: boolean?)
	if not asked[asset] then
		asked[asset] = true
		local now = os.clock()
		local at = if isUrgent then now else math.max(now, nextAt)
		nextAt = math.max(at, nextAt) + Loads.GAP
		if at > now then
			task.wait(at - now)
		end
	end
	p.Asset = asset
end

-- The same file once more, because it did not come. That is a new request.
function Loads.again(p: AudioPlayer, asset: string)
	p.Asset = ""
	asked[asset] = nil
	Loads.set(p, asset)
end

return Loads
