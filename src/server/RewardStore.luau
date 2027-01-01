--!strict
-- The save of server/Rewards.luau: salvage, cases and skins. It is a store of its own beside
-- SaveStore.luau, on purpose. That one writes only the fields it knows, so a server of an
-- older version, still running while a new one goes live, would wipe whatever was added to
-- it. A server that does not know this store never touches it.
--
-- The rules are the same: only what was gained is sent, and it is added to whatever is there
-- at that moment. So two servers cannot wipe each other's work (the crew's own server is
-- still saving while the menu's is already reading), and what fails is tried again.
--
--   RewardStore.join(userId, onLoad)   onLoad again each time something newer was read
--   RewardStore.total(own)             what the player has, saved or not
--   RewardStore.gain(own)              add to this
--   RewardStore.leave(userId)          saves and forgets

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

-- Raise it with any change to `Save`. A server with a lower number then leaves the newer
-- saves alone, in place of cutting them down to what it knows.
local VERSION = 1
local TRIES = 4
local SAVE_EVERY = 60
local AGAIN_AFTER = 7 -- seconds. By then the server they came from has saved as well
local CLOSE_SECONDS = 25

export type Marks = { [string]: boolean }
export type Save = {
	v: number,
	salvage: number, -- all there ever was. It only grows
	tier: number, -- the furthest they were in Salvage.ORDER
	won: number, -- cases
	opened: number,
	skins: Marks,
	worn: { [string]: string }, -- by slot. "" is the plain one. The newest counts
	day: number, -- the last date a day was played to its end
	orders: Marks, -- of that date, that were paid
}
export type Own = { userId: number, base: Save, sent: Save?, gain: Save, isLoaded: boolean, isBusy: boolean, isDirty: boolean }

local RewardStore = {}
local owns: { [number]: Own } = {}

local store: DataStore? = nil
do
	-- Tests never touch the real saves.
	local ok, found = pcall(function()
		return DataStoreService:GetDataStore(if RunService:IsStudio() then "RewardsTest" else "Rewards")
	end)
	if ok then
		store = found
	end
end

local function key(userId: number): string
	return `Player_{userId}`
end

local function empty(): Save
	return { v = VERSION, salvage = 0, tier = 0, won = 0, opened = 0, skins = {}, worn = {}, day = 0, orders = {} }
end

local function number(value: unknown): number
	return if type(value) == "number" and value == value and value >= 0 and value < math.huge then value else 0
end

local function marks(value: unknown): Marks
	local result: Marks = {}
	for name, isSet in if type(value) == "table" then value :: { [any]: any } else {} do
		if type(name) == "string" and isSet == true then
			result[name] = true
		end
	end
	return result
end

-- Nil if this version cannot read it. That is left alone.
function RewardStore.clean(value: unknown): Save?
	if value == nil then
		return empty()
	elseif type(value) ~= "table" then
		return nil
	end
	local raw = value :: { [string]: any }
	if number(raw.v) > VERSION then
		return nil
	end
	local worn: { [string]: string } = {}
	for slot, id in if type(raw.worn) == "table" then raw.worn else {} do
		if type(slot) == "string" and type(id) == "string" then
			worn[slot] = id
		end
	end
	return {
		v = VERSION,
		salvage = number(raw.salvage),
		tier = number(raw.tier),
		won = number(raw.won),
		opened = number(raw.opened),
		skins = marks(raw.skins),
		worn = worn,
		day = number(raw.day),
		orders = marks(raw.orders),
	}
end

-- `b` came after `a`. Changes neither.
function RewardStore.merge(a: Save, b: Save): Save
	local skins, worn = table.clone(a.skins), table.clone(a.worn)
	for id in b.skins do
		skins[id] = true
	end
	for slot, id in b.worn do
		worn[slot] = id
	end
	local orders: Marks
	if a.day == b.day then
		orders = table.clone(a.orders)
		for id in b.orders do
			orders[id] = true
		end
	else
		orders = table.clone(if a.day > b.day then a.orders else b.orders)
	end
	return {
		v = VERSION,
		salvage = a.salvage + b.salvage,
		tier = math.max(a.tier, b.tier),
		won = a.won + b.won,
		opened = a.opened + b.opened,
		skins = skins,
		worn = worn,
		day = math.max(a.day, b.day),
		orders = orders,
	}
end

function RewardStore.total(own: Own): Save
	local sent = own.sent
	return RewardStore.merge(if sent then RewardStore.merge(own.base, sent) else own.base, own.gain)
end

function RewardStore.gain(own: Own): Save
	own.isDirty = true
	return own.gain
end

-- THE STORE ------------------------------------------------------------------------

local function lock(own: Own)
	while own.isBusy do
		task.wait(0.1)
	end
	own.isBusy = true
end

-- Call with the lock held. `isAgain` reads it even if it was read before.
local function read(own: Own, tries: number, isAgain: boolean?): boolean
	if own.isLoaded and not isAgain then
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
			local save = RewardStore.clean(raw)
			if save then
				-- Roblox may give back what it remembers from a moment ago. These only ever grow,
				-- so an older one is easy to tell. With it a case could be opened twice.
				local old = own.base
				if not own.isLoaded or (save.salvage >= old.salvage and save.won >= old.won and save.opened >= old.opened) then
					own.base = save
				end
				own.isLoaded = true
			else
				warn(`The rewards of {own.userId} cannot be read, so they are left alone`)
			end
			return own.isLoaded
		elseif RunService:IsStudio() then
			store = nil -- no access from Studio. Play from memory
			own.isLoaded = true
			return true
		end
		warn(`Could not load the rewards of {own.userId}: {raw}`)
		if try < tries then
			task.wait(2 ^ try)
		end
	end
	return own.isLoaded
end

-- True once nothing is left to save.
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
	own.sent, own.gain, own.isDirty = sent, empty(), false
	local saved: Save? = nil
	for try = 1, tries do
		local ok, result = pcall(function(): any
			return current:UpdateAsync(key(own.userId), function(raw: any): ...any
				local old = RewardStore.clean(raw)
				if not old then
					return nil
				end
				return RewardStore.merge(old, sent), if own.userId > 0 then { own.userId } else nil
			end)
		end)
		if ok then
			saved = if result ~= nil then RewardStore.clean(result) else nil
			break
		end
		warn(`Could not save the rewards of {own.userId}: {result}`)
		if try < tries then
			task.wait(2 ^ try)
		end
	end
	own.sent = nil
	if saved then
		own.base = saved
	else
		own.gain = RewardStore.merge(sent, own.gain)
		own.isDirty = true
	end
	own.isBusy = false
	return not own.isDirty
end

local function forget(own: Own)
	if store and not own.isDirty and not own.isBusy and not Players:GetPlayerByUserId(own.userId) then
		owns[own.userId] = nil
	end
end

function RewardStore.get(userId: number): Own?
	return owns[userId]
end

function RewardStore.join(userId: number, onLoad: (own: Own) -> ()): Own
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
				break
			end
			task.wait(60)
		end
		-- Straight from a won game to the menu: the case may not have been there yet.
		task.wait(AGAIN_AFTER)
		if Players:GetPlayerByUserId(userId) and store then
			lock(mine)
			read(mine, 1, true)
			mine.isBusy = false
			onLoad(mine)
		end
	end)
	return mine
end

function RewardStore.leave(userId: number)
	local own = owns[userId]
	if own then
		flush(own, TRIES)
		forget(own)
	end
end

-- Now, and not in a minute: a case was won or opened.
function RewardStore.save(userId: number)
	local own = owns[userId]
	if own then
		task.spawn(flush, own, 1)
	end
end

local started = false
function RewardStore.start()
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

return RewardStore
