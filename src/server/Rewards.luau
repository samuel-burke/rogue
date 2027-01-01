--!strict
-- Reasons to come back (docs/REWARDS.md): salvage for every day played, which opens the
-- vehicles one after another, and a case for every game won. The server decides all of it.
--
-- It follows the round by its attributes and listens to Ranks.ending and Credits.add, so the
-- rest of the game hardly knows it is here:
--
--   Rewards.start(round)     once, after Ranks.start
--
-- And where somebody takes a wheel, shared/Salvage.luau is asked, with the attribute below:
--   Salvage.mayDrive(player:GetAttribute("DriveTier"), kind)
--
-- On each player: DriveTier (how far in Salvage.ORDER), SkinSidearm, SkinPacker and so on for
-- each of Skins.SLOTS (the id of a skin), Rewards (JSON, what the menu shows), RewardNews
-- (JSON, what the last day or game brought) and CaseNews (JSON, what was in the last case).
-- On a vehicle: Paint, what its driver has on. On the round: the remote RewardAsk.

local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = game:GetService("ReplicatedStorage").Shared
local Cases = require(Shared.Cases)
local Salvage = require(Shared.Salvage)
local Skins = require(Shared.Skins)
local Credits = require(script.Parent.Credits)
local Ranks = require(script.Parent.Ranks)
local RewardStore = require(script.Parent.RewardStore)

local PLAYS: { [string]: boolean } = { Assault = true, Launch = true, Satellite = true, Switch = true }
local DAY = 86400
local ASK_GAP = 0.25 -- seconds between two asks of one player
local SETTLE = 0.3 -- until Ranks.luau has counted the day's orders as well

local Rewards = {}
local round: Instance
local random = Random.new()
local isStarted = false

-- Of the day that is on.
local kind: string? = nil
local here: { [Player]: boolean } = {}
local deeds: { [Player]: { [string]: number } } = {}
local revives: { [Player]: number } = {}
local plugs = 0 -- EON's that came home
local left = 0 -- and those it still had when we last looked
-- Of the game.
local served: { [Player]: boolean } = {}
local isNewcomer: { [Player]: boolean } = {}
-- Since the last card.
local fresh: { [Player]: number } = {}
local hasFriend: { [Player]: boolean } = {}
local askedAt: { [Player]: number } = {}
local newsNumber = 0

-- In Studio, on Workspace: RewardsOpen = true lets everybody drive everything.
local function tierOf(save: RewardStore.Save): number
	if RunService:IsStudio() and Workspace:GetAttribute("RewardsOpen") == true then
		return #Salvage.ORDER
	end
	return Salvage.standing(save.salvage, save.tier).tier
end

local function publish(player: Player)
	local own = RewardStore.get(player.UserId)
	if not own or not own.isLoaded then
		return
	end
	local save = RewardStore.total(own)
	local standing = Salvage.standing(save.salvage, save.tier)
	if standing.tier > save.tier then
		RewardStore.gain(own).tier = standing.tier
	end
	player:SetAttribute("DriveTier", tierOf(save))
	local owned = {}
	for _, list in { Skins.LIST, Skins.OLD } do
		for _, skin in list do
			if Skins.has(save.skins, skin) then
				table.insert(owned, skin.id)
			end
		end
	end
	local worn = {}
	for _, slot in Skins.SLOTS do
		local skin = Skins.on(save.worn, save.skins, slot)
		player:SetAttribute(Skins.attribute(slot), if skin then skin.id else nil)
		worn[slot] = if skin then skin.id else ""
	end
	player:SetAttribute("Rewards", HttpService:JSONEncode({
		tier = standing.tier,
		got = standing.got,
		need = standing.need,
		cases = math.max(0, save.won - save.opened),
		owned = owned,
		worn = worn,
	}))
end

-- At once, so that somebody who leaves in the middle of a day keeps it.
local function earn(player: Player, amount: number)
	local own = RewardStore.get(player.UserId)
	if not own or amount <= 0 then
		return
	end
	local much = Salvage.withFriend(amount, hasFriend[player] == true)
	RewardStore.gain(own).salvage += much
	fresh[player] = (fresh[player] or 0) + much
end

-- What the card between two days says, and the one at the end of a game.
local function tell(player: Player, hasCase: boolean)
	local own = RewardStore.get(player.UserId)
	local gained = fresh[player] or 0
	fresh[player] = nil
	if not own or not own.isLoaded then
		return
	end
	local save = RewardStore.total(own)
	local after = Salvage.standing(save.salvage, save.tier)
	local opened = {}
	for index = math.max(1, save.tier) + 1, after.tier do
		table.insert(opened, Salvage.ORDER[index].title)
	end
	newsNumber += 1
	player:SetAttribute("RewardNews", HttpService:JSONEncode({
		number = newsNumber,
		gained = gained,
		got = after.got,
		need = after.need,
		next = if after.next then after.next.title else "",
		opened = opened,
		case = hasCase,
	}))
	publish(player)
end

-- THE DAY -----------------------------------------------------------------------------

local function decode(text: unknown): any
	local ok, value = pcall(function()
		return HttpService:JSONDecode(text :: string)
	end)
	return if ok and type(value) == "table" then value else nil
end

-- EON's plugs, off what the big wall is told (Hunt.luau): fewer than before means some came
-- home. A new day starts with all of them again.
local function onHunt()
	local hunt = decode(round:GetAttribute("Hunt"))
	local list = hunt and hunt.plugs
	local now = if type(list) == "table" then #list else 0
	if hunt and kind and now < left then
		plugs += left - now
	end
	left = now
end

local function payOrders(player: Player, own: RewardStore.Own, today: number)
	local record = decode(round:GetAttribute("CrewRecord"))
	local orders = record and record.orders
	if type(orders) ~= "table" then
		return
	end
	local save = RewardStore.total(own)
	local paid = if save.day == today then save.orders else {}
	for index, order in orders do
		local id = `Order{index}`
		if type(order) == "table" and type(order.count) == "number" and type(order.need) == "number" and order.need > 0 and order.count >= order.need and not paid[id] then
			RewardStore.gain(own).orders[id] = true
			earn(player, Salvage.PAY.order)
		end
	end
end

local function finish(what: string, isHeld: boolean, home: number)
	local today = os.time() // DAY
	for player in here do
		local own = RewardStore.get(player.UserId)
		if not own or not player.Parent then
			continue
		end
		served[player] = true
		local pay = Salvage.PAY
		local sum = Salvage.work(deeds[player] or {}) + home * pay.plug
		sum += if what == "Assault" then pay.day + (if isHeld then pay.held else 0) else pay.night
		if own.isLoaded then
			if RewardStore.total(own).day < today then
				RewardStore.gain(own).day = today
				sum += pay.today
			end
			payOrders(player, own, today)
		end
		earn(player, sum)
		tell(player, false)
	end
end

local function onState()
	local state = round:GetAttribute("State")
	if state == "Result" and kind then
		local what, home = kind :: string, plugs
		kind = nil
		task.delay(SETTLE, finish, what, round:GetAttribute("Outcome") == "Win", home)
	elseif type(state) == "string" and PLAYS[state] then
		if not kind then
			table.clear(here)
			table.clear(deeds)
			table.clear(revives)
			plugs = 0
			for _, player in Players:GetPlayers() do
				here[player] = true
				if isNewcomer[player] == nil then
					isNewcomer[player] = (player:GetAttribute("GamesPlayed") or 0) == 0
				end
			end
		end
		kind = state
	elseif state ~= "Result" then
		kind = nil
	end
end

local function listen()
	local add = Credits.add
	Credits.add = function(player: Player, what: string, amount: number)
		add(player, what, amount)
		if not kind then
			return
		end
		here[player] = true -- somebody who came late, and helped
		if what == "Revive" then
			local count = (revives[player] or 0) + 1
			revives[player] = count
			if count <= Salvage.REVIVES then
				earn(player, Salvage.PAY.revive)
			end
			return
		end
		local own = deeds[player] or {}
		deeds[player] = own
		own[what] = (own[what] or 0) + amount
	end

	local ending = Ranks.ending
	Ranks.ending = function(id: string, isWin: boolean)
		ending(id, isWin)
		-- After what the last night pays, if that is still on its way.
		task.delay(SETTLE * 2, function()
			for player in served do
				local own = RewardStore.get(player.UserId)
				if not own or not player.Parent then
					continue
				end
				for other in served do
					if other ~= player and isNewcomer[other] and not isNewcomer[player] then
						earn(player, Salvage.PAY.newcomer)
						break
					end
				end
				if isWin then
					earn(player, Salvage.PAY.won)
					RewardStore.gain(own).won += 1
				end
				tell(player, isWin)
				RewardStore.save(player.UserId)
			end
			table.clear(served)
			table.clear(isNewcomer)
		end)
	end
end

-- CASES AND SKINS -----------------------------------------------------------------------

local function open(player: Player, own: RewardStore.Own)
	local save = RewardStore.total(own)
	if save.won - save.opened < 1 then
		return
	end
	local result = Cases.roll(random, save.skins, tierOf(save))
	local gain = RewardStore.gain(own)
	gain.opened += 1
	local skin = result.skin
	if skin then
		gain.skins[skin.id] = true
	end
	gain.salvage += result.salvage
	newsNumber += 1
	player:SetAttribute("CaseNews", HttpService:JSONEncode({ number = newsNumber, id = if skin then skin.id else "", rarity = result.rarity, salvage = result.salvage }))
	publish(player)
	RewardStore.save(player.UserId)
end

local function onAsk(player: Player, action: unknown, slot: unknown, id: unknown)
	local own = RewardStore.get(player.UserId)
	local clock = os.clock()
	if not own or not own.isLoaded or clock - (askedAt[player] or -ASK_GAP) < ASK_GAP then
		return
	end
	askedAt[player] = clock
	if action == "Open" then
		open(player, own)
	elseif action == "Wear" and type(slot) == "string" and type(id) == "string" and table.find(Skins.SLOTS, slot :: any) then
		local skin = Skins.get(id)
		if id == "" or (skin and skin.slot == slot and Skins.has(RewardStore.total(own).skins, skin)) then
			RewardStore.gain(own).worn[slot] = id
			publish(player)
		end
	end
end

-- THE VEHICLES ------------------------------------------------------------------------------

-- Whoever takes the wheel brings their paint. It stays on until somebody else does.
local function watch(model: Instance)
	if not model:IsA("Model") or model:GetAttribute("Painted") then
		return
	end
	model:SetAttribute("Painted", true)
	for _, seat in model:GetDescendants() do
		if seat.Name == "DriverSeat" and (seat:IsA("Seat") or seat:IsA("VehicleSeat")) then
			seat:GetPropertyChangedSignal("Occupant"):Connect(function()
				local humanoid = (seat :: Seat).Occupant
				local player = humanoid and humanoid.Parent and Players:GetPlayerFromCharacter(humanoid.Parent :: Model)
				if player then
					local kind = if model:HasTag("ThrusterCar") then "Roadster" else tostring(model:GetAttribute("Kind"))
					model:SetAttribute("Paint", Skins.paint(player, kind))
				end
			end)
		end
	end
end

-- STARTING ------------------------------------------------------------------------------------

local function findFriends(player: Player)
	for _, other in Players:GetPlayers() do
		if other ~= player and not (hasFriend[player] and hasFriend[other]) then
			task.spawn(function()
				local ok, isFriend = pcall(function()
					return player:IsFriendsWithAsync(other.UserId)
				end)
				if ok and isFriend and player.Parent and other.Parent then
					hasFriend[player], hasFriend[other] = true, true
				end
			end)
		end
	end
end

local function join(player: Player)
	RewardStore.join(player.UserId, function()
		publish(player)
	end)
	findFriends(player)
end

function Rewards.start(newRound: Instance)
	if isStarted then
		return
	end
	isStarted = true
	round = newRound
	RewardStore.start()
	listen()
	local remote = Instance.new("RemoteEvent")
	remote.Name = "RewardAsk"
	remote.Parent = round
	remote.OnServerEvent:Connect(onAsk)
	round:GetAttributeChangedSignal("State"):Connect(onState)
	round:GetAttributeChangedSignal("Hunt"):Connect(onHunt)
	for _, tag in { "TownCar", "ThrusterCar" } do
		CollectionService:GetInstanceAddedSignal(tag):Connect(watch)
		for _, model in CollectionService:GetTagged(tag) do
			watch(model)
		end
	end
	Players.PlayerAdded:Connect(join)
	for _, player in Players:GetPlayers() do
		join(player)
	end
	Players.PlayerRemoving:Connect(function(player: Player)
		for _, list in { here, deeds, revives, served, isNewcomer, fresh, hasFriend, askedAt } :: { any } do
			list[player] = nil
		end
		-- Whose friend was that? Ask again.
		table.clear(hasFriend)
		for _, other in Players:GetPlayers() do
			if other ~= player then
				findFriends(other)
			end
		end
		RewardStore.leave(player.UserId)
	end)
end

return Rewards
