--!strict
-- The moments worth a jolt, worked out once from what the server shares, so the
-- camera, the lights, the music and the screens all move together.
--
-- Moments.Happened fires (name, value):
--   Taken    a system fell to EON (its name)
--   Freed    a system was won back (its name)
--   Struck   any other strike got through
--   Low      the base dropped under 25 percent
--   Steady   it is back over that, or the assault is over
--   Last     ten seconds left on the clock that matters now
--   Second   5, 4, 3, 2, 1
--   LastWave everything comes at once
--   Lost     the round is lost
--
-- In Studio, setting Moment on Workspace to one of the names plays that one.
-- Only the look and sound of it: nothing in the round changes.

local HttpService = game:GetService("HttpService")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local LOW = 25
local STEADY = 30 -- a little higher, so it does not flicker between the two
local SETTLE = 0.08 -- a round's news comes in one breath, in any order
local TICK = 0.1
local ARM_AT = 11.5
local LAST_AT = 10
local COUNT_AT = 5

-- States with a clock that ends in something bad.
local TIMED: { [string]: boolean } = { Assault = true, Losing = true, Plant = true, Finale = true, Trap = true, Satellite = true }
local PEACE: { [string]: boolean } = { Quiet = true, Order = true, Launch = true, Result = true }
-- Trouble in the room that ends in a bang. The rest end well, or have no clock.
local BLOWS: { [string]: boolean } = { Cell = true, Flood = true }

local Moments = {}
local happened = Instance.new("BindableEvent")
Moments.Happened = happened.Event

local ends: { [string]: { number } } = { Crises = {}, Hazards = {}, Wave = {} }
local isLow = false

function Moments.isLow(): boolean
	return isLow
end

-- Seconds until the next strike lands, or nil. A false alarm counts: nobody
-- should hear which ones are false.
function Moments.landing(): number?
	local now = Workspace:GetServerTimeNow()
	local soonest: number? = nil
	for _, list in ends do
		for _, at in list do
			local left = at - now
			if left > 0 and (not soonest or left < soonest) then
				soonest = left
			end
		end
	end
	return soonest
end

local started = false
function Moments.start(round: Instance)
	if started then
		return
	end
	started = true

	local function read(name: string): { any }
		local ok, list = pcall(function()
			return HttpService:JSONDecode(round:GetAttribute(name) :: string)
		end)
		return if ok and type(list) == "table" then list else {}
	end
	-- The fight is on, and nobody has won or lost it yet.
	local function isOn(): boolean
		return round:GetAttribute("Outcome") == "" and not PEACE[round:GetAttribute("State") :: string]
	end

	local function readOwned(): { [string]: boolean }
		local set: { [string]: boolean } = {}
		for _, name in read("Owned") do
			set[name] = true
		end
		return set
	end
	local owned = readOwned()
	local takenAt = -100
	round:GetAttributeChangedSignal("Owned"):Connect(function()
		local before = owned
		local fresh = readOwned()
		owned = fresh
		task.wait(SETTLE)
		if not isOn() then
			return
		end
		for name in fresh do
			if not before[name] then
				takenAt = os.clock()
				happened:Fire("Taken", name)
			end
		end
		for name in before do
			if not fresh[name] then
				happened:Fire("Freed", name)
			end
		end
	end)
	round:GetAttributeChangedSignal("Struck"):Connect(function()
		-- A system falling is the bigger news of the two.
		task.wait(SETTLE * 2)
		if isOn() and os.clock() - takenAt > 0.5 then
			happened:Fire("Struck")
		end
	end)

	local function setLow(value: boolean)
		if value ~= isLow then
			isLow = value
			happened:Fire(if value then "Low" else "Steady")
		end
	end
	round:GetAttributeChangedSignal("Integrity"):Connect(function()
		task.wait(SETTLE)
		local left = (round:GetAttribute("Integrity") or 100) :: number
		if round:GetAttribute("State") == "Assault" and isOn() and left < LOW then
			setLow(true)
		elseif left >= STEADY then
			setLow(false)
		end
	end)
	round:GetAttributeChangedSignal("LastWave"):Connect(function()
		if round:GetAttribute("LastWave") == true then
			happened:Fire("LastWave")
		end
	end)
	round:GetAttributeChangedSignal("State"):Connect(function()
		local state = round:GetAttribute("State")
		if state ~= "Assault" then
			setLow(false)
		end
		if state == "Result" and round:GetAttribute("Outcome") ~= "Win" then
			happened:Fire("Lost")
		end
	end)

	-- The end of an assault's clock is when everything comes at once.
	local function noteWave()
		local isComing = round:GetAttribute("State") == "Assault" and round:GetAttribute("LastWave") ~= true
		ends.Wave = if isComing then { round:GetAttribute("EndsAt") :: number } else {}
	end
	for _, name in { "State", "LastWave", "EndsAt" } do
		round:GetAttributeChangedSignal(name):Connect(noteWave)
	end
	noteWave()
	for _, name in { "Crises", "Hazards" } do
		local function note()
			local list: { number } = {}
			for _, item in read(name) do
				if not item.retake and item.endsAt > 0 and (name == "Crises" or BLOWS[item.kind]) then
					table.insert(list, item.endsAt)
				end
			end
			ends[name] = list
		end
		round:GetAttributeChangedSignal(name):Connect(note)
		note()
	end

	local tickAt = 0
	local isArmed, isCounting = false, false
	local second = 0
	RunService.Heartbeat:Connect(function()
		local clock = os.clock()
		if clock < tickAt then
			return
		end
		tickAt = clock + TICK
		if not TIMED[round:GetAttribute("State") :: string] or round:GetAttribute("Outcome") ~= "" then
			isArmed, isCounting = false, false
			return
		end
		local left = (round:GetAttribute("EndsAt") :: number) - Workspace:GetServerTimeNow()
		if left > ARM_AT then
			isArmed, isCounting = true, false
		elseif left <= 0 then
			isArmed, isCounting = false, false
		elseif left <= LAST_AT and isArmed then
			isArmed, isCounting, second = false, true, 0
			happened:Fire("Last")
		end
		if isCounting and left <= COUNT_AT and math.ceil(left) ~= second then
			second = math.ceil(left)
			happened:Fire("Second", second)
		end
	end)

	if RunService:IsStudio() then
		Workspace:GetAttributeChangedSignal("Moment"):Connect(function()
			local name = Workspace:GetAttribute("Moment")
			if type(name) == "string" and name ~= "" and name ~= "Lost" then
				happened:Fire(name, if name == "Second" then 3 else "POWER")
			end
		end)
	end
end

return Moments
