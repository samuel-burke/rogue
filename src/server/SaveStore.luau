--!strict
-- Each player's saved progress. Only what was gained is ever sent, and it is
-- added to whatever the store holds at that moment. So nothing is written before
-- the old save has been read, and two servers cannot wipe each other's work.
-- What fails to save is kept and tried again. With no store (a Studio place that
-- is not published) everything lasts as long as the server does.
--
-- SaveStore.join(userId, onLoad)   reads the save, then calls onLoad
-- SaveStore.total(own)             what the player has, saved or not
-- SaveStore.gain(own)              add to this, whatever was earned
-- SaveStore.leave(userId)          saves and forgets

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local VERSION = 1
local TRIES = 4
local SAVE_EVERY = 75
local CLOSE_SECONDS = 25 -- Roblox gives a closing server thirty

export type Counts = { [string]: number }
export type Marks = { [string]: boolean }
-- Orders for one day or one week: how far the crew got, and what was paid.
export type Period = { number: number, count: Counts, paid: Marks }
export type Best = { hold: number, fast: number, threat: number, streak: number }
export type Save = {
	v: number,
	xp: number,
	games: number,
	wins: number,
	streak: number, -- games won in a row
	lost: boolean, -- a game was lost since the last save, so the old streak is over
	jobs: Counts,
	medals: Marks,
	endings: Marks,
	daily: Period,
	weekly: Period,
	best: Best,
	belt: Counts, -- the slot of what everybody has, once the player has moved anything
}
export type Own = {
	userId: number,
	base: Save, -- as the store has it
	sent: Save?, -- on its way there
	gain: Save, -- since then
	isLoaded: boolean,
	isBusy: boolean,
	isDirty: boolean,
}

local SaveStore = {}

local owns: { [number]: Own } = {}

-- Tests never touch the real saves.
local store: DataStore? = nil
do
	local ok, found = pcall(function()
		return DataStoreService:GetDataStore(if RunService:IsStudio() then "RanksTest" else "Ranks")
	end)
	if ok then
		store = found
	end
end

local function key(userId: number): string
	return `Player_{userId}`
end

local function empty(): Save
	return {
		v = VERSION,
		xp = 0,
		games = 0,
		wins = 0,
		streak = 0,
		lost = false,
		jobs = {},
		medals = {},
		endings = {},
		daily = { number = 0, count = {}, paid = {} },
		weekly = { number = 0, count = {}, paid = {} },
		best = { hold = 0, fast = 0, threat = 0, streak = 0 },
		belt = {},
	}
end

-- READING -----------------------------------------------------------------

local function number(value: unknown): number
	return if type(value) == "number" and value == value and value >= 0 and value < math.huge then value else 0
end

local function counts(value: unknown): Counts
	local result: Counts = {}
	if type(value) == "table" then
		for name, amount in value :: { [any]: any } do
			if type(name) == "string" then
				result[name] = number(amount)
			end
		end
	end
	return result
end

local function marks(value: unknown): Marks
	local result: Marks = {}
	if type(value) == "table" then
		for name, isSet in value :: { [any]: any } do
			if type(name) == "string" and isSet == true then
				result[name] = true
			end
		end
	end
	return result
end

local function period(value: unknown): Period
	local raw: { [string]: any } = if type(value) == "table" then value :: any else {}
	return { number = number(raw.number), count = counts(raw.count), paid = marks(raw.paid) }
end

-- Nil if there is something here that this version cannot read. That is left alone.
local function clean(value: unknown): Save?
	if value == nil then
		return empty()
	elseif type(value) ~= "table" then
		return nil
	end
	local raw = value :: { [string]: any }
	if number(raw.v) > VERSION then
		return nil
	end
	local best = counts(raw.best)
	return {
		v = VERSION,
		xp = number(raw.xp),
		games = number(raw.games),
		wins = number(raw.wins),
		streak = number(raw.streak),
		lost = false,
		jobs = counts(raw.jobs),
		medals = marks(raw.medals),
		endings = marks(raw.endings),
		daily = period(raw.daily),
		weekly = period(raw.weekly),
		best = { hold = best.hold or 0, fast = best.fast or 0, threat = best.threat or 0, streak = best.streak or 0 },
		belt = counts(raw.belt),
	}
end

-- ADDING ------------------------------------------------------------------

local function union(a: Marks, b: Marks): Marks
	local result = table.clone(a)
	for name in b do
		result[name] = true
	end
	return result
end

local function mergePeriod(a: Period, b: Period): Period
	if a.number > b.number then
		return a
	elseif b.number > a.number then
		return b
	end
	local count = table.clone(a.count)
	for name, amount in b.count do
		count[name] = math.max(count[name] or 0, amount)
	end
	return { number = a.number, count = count, paid = union(a.paid, b.paid) }
end

-- `b` came after `a`. Changes neither.
local function merge(a: Save, b: Save): Save
	local jobs = table.clone(a.jobs)
	for name, amount in b.jobs do
		jobs[name] = (jobs[name] or 0) + amount
	end
	local streak = if b.lost then b.streak else a.streak + b.streak
	local fast = if a.best.fast == 0 then b.best.fast elseif b.best.fast == 0 then a.best.fast else math.min(a.best.fast, b.best.fast)
	return {
		v = VERSION,
		xp = a.xp + b.xp,
		games = a.games + b.games,
		wins = a.wins + b.wins,
		streak = streak,
		lost = a.lost or b.lost,
		jobs = jobs,
		medals = union(a.medals, b.medals),
		endings = union(a.endings, b.endings),
		daily = mergePeriod(a.daily, b.daily),
		weekly = mergePeriod(a.weekly, b.weekly),
		best = {
			hold = math.max(a.best.hold, b.best.hold),
			fast = fast,
			threat = math.max(a.best.threat, b.best.threat),
			streak = math.max(a.best.streak, b.best.streak, streak),
		},
		belt = if next(b.belt) then b.belt else a.belt,
	}
end

function SaveStore.total(own: Own): Save
	local sent = own.sent
	return merge(if sent then merge(own.base, sent) else own.base, own.gain)
end

function SaveStore.gain(own: Own): Save
	own.isDirty = true
	return own.gain
end

-- THE STORE ---------------------------------------------------------------

local function lock(own: Own)
	while own.isBusy do
		task.wait(0.1)
	end
	own.isBusy = true
end

-- Call with the lock held.
local function read(own: Own, tries: number): boolean
	if own.isLoaded then
		return true
	end
	for try = 1, tries do
		local current = store
		if not current then
			own.isLoaded = true
			return true
		end
		local ok, raw = pcall(function()
			return current:GetAsync(key(own.userId))
		end)
		if ok then
			local save = clean(raw)
			if save then
				own.base = save
				own.isLoaded = true
			else
				warn(`The save of {own.userId} cannot be read, so it is left alone`)
			end
			return own.isLoaded
		elseif RunService:IsStudio() then
			-- Studio has no access to the store. Play from memory.
			store = nil
		else
			warn(`Could not load {own.userId}: {raw}`)
			if try < tries then
				task.wait(2 ^ try)
			end
		end
	end
	if not store then
		own.isLoaded = true
	end
	return own.isLoaded
end

-- Gives back true once nothing is left to save.
local function flush(own: Own, tries: number): boolean
	lock(own)
	if not own.isDirty then
		own.isBusy = false
		return true
	end
	if not read(own, tries) or not store then
		own.isBusy = false
		return false
	end
	local current = store :: DataStore
	local sent = own.gain
	own.sent = sent
	own.gain = empty()
	own.isDirty = false
	local saved: Save? = nil
	for try = 1, tries do
		local ok, result = pcall(function(): any
			return current:UpdateAsync(key(own.userId), function(raw: any): ...any
				local old = clean(raw)
				if not old then
					return nil
				end
				local new = merge(old, sent)
				new.lost = false
				return new, if own.userId > 0 then { own.userId } else nil
			end)
		end)
		if ok then
			-- Nothing comes back if the save could not be read after all.
			saved = if result ~= nil then clean(result) else nil
			break
		end
		warn(`Could not save {own.userId}: {result}`)
		if try < tries then
			task.wait(2 ^ try)
		end
	end
	own.sent = nil
	if saved then
		own.base = saved
	else
		own.gain = merge(sent, own.gain)
		own.isDirty = true
	end
	own.isBusy = false
	return not own.isDirty
end

-- Forgets somebody who left, unless something is still waiting to be saved.
local function forget(own: Own)
	if store and not own.isDirty and not own.isBusy and not Players:GetPlayerByUserId(own.userId) then
		owns[own.userId] = nil
	end
end

function SaveStore.get(userId: number): Own?
	return owns[userId]
end

function SaveStore.join(userId: number, onLoad: (own: Own) -> ()): Own
	local own = owns[userId]
	if not own then
		own = { userId = userId, base = empty(), sent = nil, gain = empty(), isLoaded = false, isBusy = false, isDirty = false }
		owns[userId] = own
	end
	local mine = own :: Own
	task.spawn(function()
		while Players:GetPlayerByUserId(userId) do
			lock(mine)
			local isLoaded = read(mine, TRIES)
			mine.isBusy = false
			if isLoaded then
				onLoad(mine)
				return
			end
			task.wait(60)
		end
	end)
	return mine
end

function SaveStore.leave(userId: number)
	local own = owns[userId]
	if own then
		flush(own, TRIES)
		forget(own)
	end
end

local started = false
function SaveStore.start()
	if started then
		return
	end
	started = true
	task.spawn(function()
		while true do
			task.wait(SAVE_EVERY)
			for _, own in table.clone(owns) do
				task.spawn(function()
					flush(own, 1)
					forget(own)
				end)
			end
		end
	end)
	game:BindToClose(function()
		local left = 0
		for _, own in table.clone(owns) do
			left += 1
			task.spawn(function()
				flush(own, 3)
				left -= 1
			end)
		end
		local giveUp = os.clock() + CLOSE_SECONDS
		while left > 0 and os.clock() < giveUp do
			task.wait(0.1)
		end
	end)
end

return SaveStore
