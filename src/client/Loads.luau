--!strict
-- One line for every sound that has to be fetched. Roblox turns sounds away
-- when too many are asked for at once, and at the start five modules each load
-- their own. Every new file waits here for its turn, GAP seconds after the one
-- before. Another player of the same file waits until the first has it, and then
-- costs nothing: before Jan 1 every copy asked at once, more than a hundred in one go.
--
-- What is turned away stays silent until it is asked for again, so this asks again,
-- less and less often, until the file is there. Samuel, Jan 1: every gun but one was "a
-- tiny little click", and the hits on robots were gone.

local Loads = {}
Loads.GAP = 0.25
Loads.COPY_WAIT = 200 -- a copy goes without the first one after this long
Loads.AGAIN = { 8, 8, 12, 20, 30, 30, 30, 30, 30, 30 } -- seconds until it is asked for once more

local nextAt = 0
local asked: { [string]: AudioPlayer } = {} -- the first player of each file
local watches: { [AudioPlayer]: number } = setmetatable({}, { __mode = "k" }) :: any -- one at a time for each

local function turn(isUrgent: boolean?)
	local now = os.clock()
	local at = if isUrgent then now else math.max(now, nextAt)
	nextAt = math.max(at, nextAt) + Loads.GAP
	if at > now then
		task.wait(at - now)
	end
end

-- Asks again for as long as the player is there and still wants this file.
local function watch(p: AudioPlayer, asset: string)
	local mine = (watches[p] or 0) + 1
	watches[p] = mine
	for _, seconds in Loads.AGAIN do
		task.wait(seconds)
		if watches[p] ~= mine or p.IsReady or p.Asset ~= asset or not p.Parent then
			return
		end
		turn()
		if p.IsReady or p.Asset ~= asset then
			return
		end
		p.Asset = ""
		p.Asset = asset
	end
	if watches[p] == mine and not p.IsReady and p.Asset == asset then
		warn(`Loads: {asset} never came`)
	end
end

-- Gives the player its file, and waits for its turn first. `isUrgent` goes
-- straight away (music that is wanted now, the guns), and the rest moves back for it.
function Loads.set(p: AudioPlayer, asset: string, isUrgent: boolean?)
	local first = asked[asset]
	if not first or first == p then
		asked[asset] = p
		turn(isUrgent)
	elseif not first.IsReady then
		local giveUp = os.clock() + Loads.COPY_WAIT
		local lone = os.clock() + 10 -- the first was thrown away
		while not first.IsReady and os.clock() < giveUp and (first.Parent or os.clock() < lone) do
			task.wait(0.1)
		end
	end
	p.Asset = asset
	task.spawn(watch, p, asset)
end

-- The same file once more, because it did not come. That is a new request.
function Loads.again(p: AudioPlayer, asset: string)
	p.Asset = ""
	asked[asset] = nil
	Loads.set(p, asset)
end

return Loads
