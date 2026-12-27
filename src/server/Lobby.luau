--!strict
-- The main menu's server half, and getting crews from there into a game.
--
-- The same place is both. A public server is only the menu: many players, and
-- no game ever starts in it. When a crew goes, it gets a reserved server to
-- itself, and that one only plays. So friends are always together, and nobody
-- drops into a stranger's game.
--
--   "Menu"  a public server, or a private one somebody owns: crews form here
--   "Crew"  a reserved server: one crew plays
--   "Here"  Studio: the menu first, then the game in the same server
--   "Skip"  test builds: straight into the game, as before
--
-- Shared: the round attributes MenuMode, OpenCrews, Waiting and Over, and on
-- each player InMenu, Look and CrewInfo (client/Menu.luau reads them).

local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local MemoryStoreService = game:GetService("MemoryStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SocialService = game:GetService("SocialService")
local TeleportService = game:GetService("TeleportService")
local Workspace = game:GetService("Workspace")

local Crews = require(ReplicatedStorage.Shared.Crews)
local Ranks = require(script.Parent.Ranks)

local ASK_GAP = 0.12
local CODE_GAP = 1
local TRIES = 3
local CODE_SECONDS = 3 * 60 * 60 -- how long a code is good for
local ARRIVE_SECONDS = 35 -- for the rest of a crew, once the first is in
local OVER_SECONDS = 40
local STUCK_SECONDS = 45 -- on the way for this long is not on the way
local TOGETHER_SECONDS = 4 -- for the others who also want the menu
local LAUNCH_DATA_TRIES = 8
local HELD_SECONDS = 5 * 60 -- the place of somebody who dropped out is kept for this long
local REJOIN_AGAIN = 8 -- whether their crew is still in there

export type Mode = "Menu" | "Crew" | "Here" | "Skip"
-- Where a code leads: a menu server, or the crew's own game.
type Place = { job: string?, own: string?, count: number?, who: { number }? }
-- The game somebody was in last, for getting back into it.
type Last = { own: string, code: string }

local Lobby = {}

local mode: Mode = "Menu"
if RunService:IsStudio() then
	local isTest = Workspace:GetAttribute("FastTest") == true and Workspace:GetAttribute("Menu") ~= true
	-- Hunt = true on Workspace: straight into a game, without the menu.
	mode = if isTest or Workspace:GetAttribute("Hunt") == true then "Skip" else "Here"
elseif game.PrivateServerId ~= "" and game.PrivateServerOwnerId == 0 then
	mode = "Crew"
end
Lobby.mode = mode

local random = Random.new()
local board = Crews.board()
local round: Instance? = nil
local say: RemoteEvent
local secret: RemoteEvent
local toldCode: { [Player]: string } = {}
local askedAt: { [Player]: number } = {}
local codeAt: { [Player]: number } = {}
local begun: Crews.Crew? = nil -- "Here": the crew whose game this is
local expected, level = 0, 1 -- "Crew": who is coming, and how hard they want it
local crewCode = ""
local again: { [Player]: boolean } = {}
local leaving: { [Player]: boolean } = {}
local isOver = false
local toMenu: { Player }, toMenuAt = {}, 0 -- after a game: who goes back, together

local function newCode(): string
	return Crews.code(function(most)
		return random:NextInteger(1, most)
	end)
end

-- LOOKS ---------------------------------------------------------------------------

-- Who a player was last time. Its own small store: the ranks only ever add up.
local looks: DataStore? = nil
if not RunService:IsStudio() then
	local ok, store = pcall(function()
		return DataStoreService:GetDataStore("Looks")
	end)
	looks = if ok then store else nil
end
local savedLook: { [Player]: number } = {}

local function isLook(value: unknown): boolean
	return type(value) == "number" and value % 1 == 0 and value >= 1 and value <= Crews.LOOKS
end

local function saveLook(player: Player)
	local store, look = looks, player:GetAttribute("Look")
	if not store or not isLook(look) or savedLook[player] == look then
		return
	end
	savedLook[player] = look :: number
	task.spawn(function()
		pcall(function()
			store:SetAsync(tostring(player.UserId), look, { player.UserId })
		end)
	end)
end

-- CODES ---------------------------------------------------------------------------

local places: MemoryStoreHashMap? = nil
if not RunService:IsStudio() then
	local ok, map = pcall(function()
		return MemoryStoreService:GetHashMap("CrewCodes")
	end)
	places = if ok then map else nil
end

-- One write at a time for each code, so that the last one is the one that stays.
local toWrite: { [string]: Place | false } = {}
local writing: { [string]: boolean } = {}
local noting: { [number]: boolean } = {} -- the same, for who was where
local function isOurs(place: any): boolean
	return type(place) == "table" and (place.job == game.JobId or (place.own ~= nil and place.own == game.PrivateServerId))
end
local function publishCode(code: string, place: Place?)
	local map = places
	if not map or code == "" then
		return
	end
	toWrite[code] = place or false
	if writing[code] then
		return
	end
	writing[code] = true
	task.spawn(function()
		while toWrite[code] ~= nil do
			local new = toWrite[code]
			toWrite[code] = nil
			pcall(function()
				if new then
					map:SetAsync(code, new, CODE_SECONDS)
				elseif isOurs(map:GetAsync(code)) then
					map:RemoveAsync(code)
				end
			end)
		end
		writing[code] = nil
	end)
end
if places then
	game:BindToClose(function()
		local giveUp = os.clock() + 8
		while (next(writing) or next(noting)) and os.clock() < giveUp do
			task.wait(0.1)
		end
		-- What was posted for anybody runs out by itself (AD_SECONDS).
	end)
end

local function findCode(code: string): Place?
	local map = places
	if not map then
		return nil
	end
	local ok, place = pcall(function()
		return map:GetAsync(code)
	end)
	return if ok and type(place) == "table" then place :: any else nil
end

-- BACK INTO THE SAME GAME ---------------------------------------------------------

-- Samuel, Dec 27: "If someone disconnects there needs to be a rejoin squad option when they
-- open back up the game." The game notes who is in it as they come in, and forgets those who
-- leave by the button. The menu asks whether it is still going, with somebody else in it.
local lasts: MemoryStoreHashMap? = nil
if not RunService:IsStudio() then
	local ok, map = pcall(function()
		return MemoryStoreService:GetHashMap("LastGames")
	end)
	lasts = if ok then map else nil
end

local toNote: { [number]: Last | false } = {}
local function note(user: number, last: Last?)
	local map = lasts
	if not map then
		return
	end
	toNote[user] = last or false
	if noting[user] then
		return
	end
	noting[user] = true
	task.spawn(function()
		while toNote[user] ~= nil do
			local new = toNote[user]
			toNote[user] = nil
			pcall(function()
				if new then
					map:SetAsync(tostring(user), new, CODE_SECONDS)
				else
					map:RemoveAsync(tostring(user))
				end
			end)
		end
		noting[user] = nil
	end)
end

local dropped: { [number]: number } = {} -- who went without a word, and when
-- Everybody in this game, and the places that are kept.
local function filled(but: Player?): ({ number }, number)
	local who = {}
	for _, player in Players:GetPlayers() do
		if player ~= but then
			table.insert(who, player.UserId)
		end
	end
	local count = #who
	for user, at in dropped do
		if os.clock() - at > HELD_SECONDS then
			dropped[user] = nil
		else
			count += 1
		end
	end
	return who, math.min(count, Crews.MOST)
end

-- "Crew": the way in here, for as long as somebody is.
local function postGame(but: Player?)
	local who, count = filled(but)
	publishCode(crewCode, if #who > 0 then { own = game.PrivateServerId, count = count, who = who } else nil)
end

-- How many others are in it now, or nil once it is over.
local function othersIn(player: Player, last: Last): number?
	local place = findCode(last.code)
	if not place or place.own ~= last.own then
		return nil
	end
	local count = 0
	for _, user in place.who or {} do
		-- It may not have noticed yet that this one is gone.
		count += if user ~= player.UserId then 1 else 0
	end
	return if count > 0 then count else nil
end

local rejoins: { [Player]: Last } = {}
local function lookBack(player: Player)
	local map = lasts
	if not map then
		return
	end
	local ok, last = pcall(function()
		return map:GetAsync(tostring(player.UserId))
	end)
	if not ok or type(last) ~= "table" or type(last.own) ~= "string" or type(last.code) ~= "string" then
		return
	end
	while player.Parent == Players do
		local others = othersIn(player, last)
		if player.Parent ~= Players then
			return
		end
		rejoins[player] = if others then last else nil
		player:SetAttribute("Rejoin", others)
		if not others then
			return
		end
		task.wait(REJOIN_AGAIN)
	end
end

-- FOR ANYBODY ---------------------------------------------------------------------

-- Open crews in every menu server, and open games with room, the fullest first. Samuel,
-- Dec 26: "Is there pairing with randoms matchmaking?"
type Ad = { own: string?, job: string?, code: string?, count: number }
local AD_SECONDS, AD_AGAIN, AD_STEP = 90, 35, 3
local ads: MemoryStoreSortedMap? = nil
if not RunService:IsStudio() then
	local ok, map = pcall(function()
		return MemoryStoreService:GetSortedMap("OpenCrews")
	end)
	ads = if ok then map else nil
end
local isOpenGame = false -- "Crew": anybody may drop in
local posted: { [string]: { count: number, at: number } } = {}

local function wantedAds(): { [string]: Ad }
	local list = {}
	if mode == "Crew" then
		local _, count = filled()
		if isOpenGame and not isOver and count > 0 and count < Crews.MOST then
			list["game:" .. game.PrivateServerId] = { own = game.PrivateServerId, code = crewCode, count = count }
		end
	elseif mode == "Menu" then
		for _, crew in board.crews do
			if crew.isOpen and not crew.isGone and #crew.members < Crews.MOST then
				list["crew:" .. crew.code] = { job = game.JobId, code = crew.code, count = #crew.members }
			end
		end
	end
	return list
end

-- One after the other, so that the last word is the one that stays.
local function postAds()
	local map = ads
	if not map then
		return
	end
	local list = wantedAds()
	for key in table.clone(posted) do
		if not list[key] then
			posted[key] = nil
			pcall(function()
				map:RemoveAsync(key)
			end)
		end
	end
	for key, ad in list do
		local was = posted[key]
		if not was or was.count ~= ad.count or os.clock() - was.at > AD_AGAIN then
			if pcall(function()
				map:SetAsync(key, ad, AD_SECONDS, ad.count)
			end) then
				posted[key] = { count = ad.count, at = os.clock() }
			end
		end
	end
end

-- Somewhere else, the fullest first.
local function findAd(): Ad?
	local map = ads
	if not map then
		return nil
	end
	local ok, found = pcall(function()
		return map:GetRangeAsync(Enum.SortDirection.Descending, 20)
	end)
	for _, item in if ok and type(found) == "table" then found else {} do
		local ad = item.value
		if type(ad) == "table" and type(ad.count) == "number" and ad.count < Crews.MOST and not posted[item.key] then
			if type(ad.own) == "string" or (type(ad.job) == "string" and ad.job ~= game.JobId and type(ad.code) == "string") then
				return ad
			end
		end
	end
	return nil
end

-- SHARING -------------------------------------------------------------------------

local function share()
	local current = round
	if not current then
		return
	end
	local open = {}
	for _, crew in board.crews do
		local list = {}
		for _, member in crew.members do
			local player = Players:GetPlayerByUserId(member.id)
			table.insert(list, { id = member.id, name = member.name, look = member.look, ready = member.isReady })
			if player then
				if player:GetAttribute("Look") ~= member.look then
					player:SetAttribute("Look", member.look)
				end
			end
		end
		local most = 1
		for _, member in crew.members do
			local player = Players:GetPlayerByUserId(member.id)
			most = math.max(most, if player then Ranks.open(player) else 1)
		end
		crew.level = math.min(crew.level, most)
		local text = HttpService:JSONEncode({
			id = crew.id,
			members = list,
			open = crew.isOpen,
			level = crew.level,
			most = most,
			leavesAt = crew.leavesAt,
			gone = crew.isGone,
		})
		for _, member in crew.members do
			local player = Players:GetPlayerByUserId(member.id)
			if player then
				player:SetAttribute("CrewInfo", text)
				-- Everybody can read everybody's attributes. The code goes to its own.
				if toldCode[player] ~= crew.code then
					toldCode[player] = crew.code
					secret:FireClient(player, crew.code)
				end
			end
		end
		if not crew.isGone and crew ~= begun then
			-- No code in here: only its own members see that.
			local lead = crew.members[1]
			table.insert(open, { id = crew.id, lead = lead.id, name = lead.name, count = #crew.members, open = crew.isOpen })
		end
	end
	current:SetAttribute("OpenCrews", HttpService:JSONEncode(open))
end

local function tell(player: Player, text: string)
	say:FireClient(player, text)
end

-- TRAVEL --------------------------------------------------------------------------

type Trip = { options: TeleportOptions, data: { [string]: any }, tries: number, onFail: (player: Player) -> () }
local trips: { [Player]: Trip } = {}

local function giveUp(player: Player, trip: Trip)
	if trips[player] == trip then
		trips[player] = nil
		trip.onFail(player)
	end
end

-- Now and then nothing happens and nobody says so.
local function watch(player: Player, trip: Trip)
	local tries = trip.tries
	task.delay(STUCK_SECONDS, function()
		if player.Parent == Players and trips[player] == trip and trip.tries == tries then
			giveUp(player, trip)
		end
	end)
end

-- True if they are on their way. `onFail` is for each one who is not, also later.
local function send(players: { Player }, data: { [string]: any }, aim: (options: TeleportOptions) -> (), onFail: (player: Player) -> ()): boolean
	local options = Instance.new("TeleportOptions")
	aim(options)
	options:SetTeleportData(data)
	for _, player in players do
		trips[player] = { options = options, data = data, tries = 0, onFail = onFail }
	end
	for try = 1, TRIES do
		local here = {}
		for _, player in players do
			if player.Parent == Players then
				table.insert(here, player)
			end
		end
		if #here == 0 then
			return false
		end
		local ok, problem = pcall(function()
			TeleportService:TeleportAsync(game.PlaceId, here, options)
		end)
		if ok then
			for _, player in here do
				local trip = trips[player]
				if trip then
					watch(player, trip)
				end
			end
			return true
		end
		warn("Teleport:", problem)
		task.wait(try)
	end
	for _, player in players do
		local trip = trips[player]
		if trip then
			giveUp(player, trip)
		end
	end
	return false
end

-- It can still fail after it seemed to work, one player at a time. The options
-- that come back name the server the rest of the group went to.
TeleportService.TeleportInitFailed:Connect(function(player: Player, result: Enum.TeleportResult, problem: string, _place: number, given: Instance?)
	local trip = trips[player]
	if not trip or not player:IsA("Player") then
		return
	end
	warn("Teleport:", result.Name, problem)
	if given and given:IsA("TeleportOptions") then
		trip = { options = given, data = trip.data, tries = trip.tries, onFail = trip.onFail }
		trips[player] = trip
	end
	local gap = if result == Enum.TeleportResult.Flooded then 12 else 1.5
	while true do
		trip.tries += 1
		if trip.tries >= TRIES or result == Enum.TeleportResult.GameFull then
			giveUp(player, trip)
			return
		end
		task.wait(gap)
		if player.Parent ~= Players or trips[player] ~= trip then
			return
		end
		local ok = pcall(function()
			trip.options:SetTeleportData(trip.data)
			TeleportService:TeleportAsync(game.PlaceId, { player }, trip.options)
		end)
		if ok then
			watch(player, trip)
			return
		end
	end
end)

local function looksOf(players: { Player }): { [string]: number }
	local list = {}
	for _, player in players do
		list[tostring(player.UserId)] = (player:GetAttribute("Look") or 1) :: number
	end
	return list
end

local function goTogether(crew: Crews.Crew)
	local players = {}
	for _, member in crew.members do
		local player = Players:GetPlayerByUserId(member.id)
		if player then
			table.insert(players, player)
			saveLook(player)
		end
	end
	share()
	if mode == "Here" then
		begun = crew
		return
	end
	-- Somebody who was left behind goes after the rest, not to a server of their own.
	local isNew = crew.own == nil
	local own = crew.own or HttpService:GenerateGUID(false)
	crew.own = own
	local code = crew.code
	local isGoing = send(players, { crew = code, size = #players, level = crew.level, open = crew.isOpen, looks = looksOf(players) }, function(options)
		options.ReservedServerId = own
	end, function(player)
		if player.Parent == Players then
			tell(player, "Could not get you out. Try again.")
		end
		if crew.isGone then
			Crews.stay(crew)
			share()
		end
	end)
	if isGoing then
		publishCode(code, { own = own, count = #players })
	elseif isNew and #crew.members > 0 then
		crew.own = nil
		publishCode(code, { job = game.JobId })
	end
end

-- JOINING -------------------------------------------------------------------------

local function moveTo(player: Player, crew: Crews.Crew): boolean
	local before = Crews.of(board, player.UserId)
	local isAlone = before ~= nil and #before.members == 1
	if not Crews.join(board, player.UserId, crew) then
		tell(player, if #crew.members >= Crews.MOST then "That crew is full." else "Too late. They are leaving.")
		return false
	end
	if before and isAlone and before ~= crew then
		publishCode(before.code, nil)
	end
	share()
	return true
end

local function byCode(player: Player, text: unknown)
	local code = Crews.read(text)
	if not code then
		tell(player, "Four letters. Ask them again.")
		return
	end
	local here = Crews.byCode(board, code)
	if here and not here.isGone then
		moveTo(player, here)
		return
	end
	local place = findCode(code)
	if player.Parent ~= Players then
		return
	end
	local fail = function(_: Player)
		if player.Parent == Players then
			tell(player, "Could not reach them.")
		end
	end
	if place and type(place.own) == "string" then
		if (place.count or 0) >= Crews.MOST then
			tell(player, "That crew is full.")
			return
		end
		tell(player, "They are already inside. Going in.")
		send({ player }, { crew = code, size = 0, looks = looksOf({ player }) }, function(options)
			options.ReservedServerId = place.own :: string
		end, fail)
	elseif place and type(place.job) == "string" and place.job ~= game.JobId then
		tell(player, "Found them.")
		send({ player }, { join = code, looks = looksOf({ player }) }, function(options)
			options.ServerInstanceId = place.job :: string
		end, fail)
	else
		tell(player, "Nobody has that code.")
	end
end

local function rejoin(player: Player)
	local last = rejoins[player]
	if not last then
		return
	end
	local others = othersIn(player, last)
	if player.Parent ~= Players then
		return
	elseif not others then
		rejoins[player] = nil
		player:SetAttribute("Rejoin", nil)
		tell(player, "That game is over.")
		return
	elseif others >= Crews.MOST then
		tell(player, "That crew is full.")
		return
	end
	tell(player, "Back to your squad.")
	send({ player }, { crew = last.code, size = 0, looks = looksOf({ player }) }, function(options)
		options.ReservedServerId = last.own
	end, function(_: Player)
		if player.Parent == Players then
			tell(player, "Could not reach them.")
		end
	end)
end

-- Any crew will do: one here, one in another menu, a game with room, or whoever comes next.
local finding: { [Player]: boolean } = {}
local function findCrew(player: Player)
	local own = Crews.of(board, player.UserId)
	if finding[player] or not own or own.isGone or #own.members > 1 then
		return
	end
	local here = Crews.best(board, player.UserId)
	if here then
		moveTo(player, here)
		return
	end
	finding[player] = true
	local ad = findAd()
	finding[player] = nil
	-- That took a moment.
	own = Crews.of(board, player.UserId)
	if player.Parent ~= Players or not own or own.isGone or #own.members > 1 or own.leavesAt > 0 then
		return
	end
	local function wait(_: Player?)
		local crew = Crews.of(board, player.UserId)
		if player.Parent == Players and crew and Crews.act(board, player.UserId, "Open", true, 0, 1) then
			share()
			tell(player, "Nobody yet. Anyone can join you now.")
		end
	end
	if not ad then
		wait()
		return
	end
	tell(player, if ad.own then "Found a crew. Going in." else "Found a crew.")
	local data: { [string]: any } = if ad.own then { crew = ad.code, size = 0, open = true, looks = looksOf({ player }) } else { join = ad.code, looks = looksOf({ player }) }
	send({ player }, data, function(options)
		if ad.own then
			options.ReservedServerId = ad.own
		else
			options.ServerInstanceId = ad.job :: string
		end
	end, wait)
end

local function onAsk(player: Player, action: unknown, value: unknown)
	local clock = os.clock()
	if type(action) ~= "string" or clock - (askedAt[player] or 0) < ASK_GAP then
		return
	end
	askedAt[player] = clock
	if player:GetAttribute("InMenu") ~= true then
		-- In a game: only these two.
		if action == "Menu" and isOver and mode == "Crew" then
			-- Those who go back go together (Lobby.over).
			if not leaving[player] and not table.find(toMenu, player) then
				if #toMenu == 0 then
					toMenuAt = clock
				end
				table.insert(toMenu, player)
				again[player] = nil
				tell(player, "Back to the menu.")
			end
		elseif action == "Menu" then
			Lobby.home({ player })
		elseif action == "Again" and isOver then
			again[player] = true
		end
		return
	end
	if action == "Join" then
		local crew = Crews.byId(board, value)
		local lead = crew and crew.members[1]
		if not crew or not lead then
			return
		end
		local isFriend = false
		if not crew.isOpen then
			pcall(function()
				isFriend = player:IsFriendsWithAsync(lead.id)
			end)
			-- That took a moment. They may be gone.
			crew = Crews.byId(board, value)
			if not crew or player.Parent ~= Players then
				return
			end
		end
		if crew.isOpen or isFriend then
			moveTo(player, crew)
		else
			tell(player, "Ask them for their code.")
		end
	elseif action == "Code" then
		if clock - (codeAt[player] or 0) >= CODE_GAP then
			codeAt[player] = clock
			byCode(player, value)
		end
	elseif action == "Rejoin" then
		if clock - (codeAt[player] or 0) >= CODE_GAP then
			codeAt[player] = clock
			rejoin(player)
		end
	elseif action == "Find" then
		if clock - (codeAt[player] or 0) >= CODE_GAP then
			codeAt[player] = clock
			findCrew(player)
		end
	elseif action == "Leave" then
		local code = newCode()
		if Crews.leave(board, player.UserId, code) then
			publishCode(code, { job = game.JobId })
			share()
		end
	elseif Crews.act(board, player.UserId, action, value, Workspace:GetServerTimeNow(), Ranks.open(player)) then
		share()
	end
end

-- COMING IN -----------------------------------------------------------------------

local function joinData(player: Player): ({ [string]: any }, string)
	local ok, found = pcall(function()
		return player:GetJoinData()
	end)
	if not ok or type(found) ~= "table" then
		return {}, ""
	end
	local data = found.TeleportData
	local launch = found.LaunchData
	-- Only from our own place. Anything in it is still only a wish.
	local isOurs = found.SourcePlaceId == game.PlaceId
	return if isOurs and type(data) == "table" then data else {}, if type(launch) == "string" then launch else ""
end

local regroups: { [string]: number } = {} -- a crew that came back together

local function welcome(player: Player)
	local data = joinData(player)
	local look = if type(data.looks) == "table" then data.looks[tostring(player.UserId)] else nil
	if not isLook(look) then
		look = (player.UserId % Crews.LOOKS) + 1
	end
	if mode == "Crew" or mode == "Skip" then
		-- Everybody in this game is one crew.
		local taken = {}
		for _, other in Players:GetPlayers() do
			local worn = if other ~= player then other:GetAttribute("Look") else nil
			if type(worn) == "number" then
				taken[worn] = true
			end
		end
		look = Crews.freeLook(taken, look :: number)
	end
	player:SetAttribute("Look", look)

	if mode == "Crew" then
		player:SetAttribute("InMenu", false)
		if type(data.size) == "number" and data.size == data.size then
			expected = math.max(expected, math.clamp(math.floor(data.size), 0, Crews.MOST))
		end
		if type(data.level) == "number" and data.level % 1 == 0 then
			level = math.clamp(data.level, 1, 5)
		end
		isOpenGame = isOpenGame or data.open == true
		-- Two found the last place at the same time.
		if #Players:GetPlayers() > Crews.MOST then
			Lobby.home({ player })
			return
		end
		local code = Crews.read(data.crew)
		if code then
			crewCode = code
			if round then
				round:SetAttribute("CrewCode", code)
			end
		end
		dropped[player.UserId] = nil
		note(player.UserId, { own = game.PrivateServerId, code = crewCode })
		postGame()
		return
	elseif mode == "Skip" then
		player:SetAttribute("InMenu", false)
		return
	end

	player:SetAttribute("InMenu", begun == nil)
	local code = newCode()
	local crew = Crews.add(board, player.UserId, player.DisplayName, look :: number, code)
	-- Back from a game: the same people, together again.
	local group = data.back
	if type(group) == "string" then
		local other = regroups[group] and Crews.byId(board, regroups[group])
		if other then
			Crews.join(board, player.UserId, other)
		else
			regroups[group] = crew.id
		end
	end
	-- And friends who came in as one party.
	local party = player.PartyId
	if party ~= "" and type(group) ~= "string" then
		local ok, others = pcall(function()
			return SocialService:GetPlayersByPartyId(party)
		end)
		for _, other in if ok then others else {} do
			local theirs = if other ~= player then Crews.of(board, other.UserId) else nil
			if theirs and theirs ~= crew and Crews.join(board, player.UserId, theirs) then
				break
			end
		end
	end
	share()
	if type(data.back) ~= "string" then
		task.spawn(lookBack, player)
	end
	if Crews.byCode(board, code) then
		publishCode(code, { job = game.JobId })
	end

	-- Who they were last time, unless they have just chosen.
	local store = looks
	if store and type(data.looks) ~= "table" then
		task.spawn(function()
			local ok, saved = pcall(function()
				return store:GetAsync(tostring(player.UserId))
			end)
			if ok and isLook(saved) and player.Parent == Players and player:GetAttribute("Look") == look then
				savedLook[player] = saved
				if Crews.act(board, player.UserId, "Look", saved, 0, 1) then
					share()
				end
			end
		end)
	end
	-- Sent by a friend: through a code, or through Roblox's own invite, which
	-- can take a few seconds to say so.
	if type(data.join) == "string" then
		byCode(player, data.join)
	else
		task.spawn(function()
			for _ = 1, LAUNCH_DATA_TRIES do
				local _, launch = joinData(player)
				local invited = string.match(launch, "^crew:(%a+)$")
				if invited then
					byCode(player, invited)
					return
				end
				task.wait(1)
				if player.Parent ~= Players then
					return
				end
			end
		end)
	end
end

local function goodbye(player: Player)
	local isAsked = leaving[player] == true
	askedAt[player], codeAt[player], trips[player], again[player], leaving[player], finding[player] = nil, nil, nil, nil, nil, nil
	toldCode[player], rejoins[player] = nil, nil
	local at = table.find(toMenu, player)
	if at then
		table.remove(toMenu, at)
	end
	if mode == "Crew" then
		if not isAsked then
			dropped[player.UserId] = os.clock()
		end
		postGame(player)
	else
		saveLook(player)
		local crew = Crews.of(board, player.UserId)
		if crew and #crew.members == 1 and not crew.isGone and not crew.own then
			publishCode(crew.code, nil)
		end
		Crews.remove(board, player.UserId)
		share()
	end
	savedLook[player] = nil
end

-- FOR THE ROUND -------------------------------------------------------------------

-- Back to the menu, all of these together.
function Lobby.home(players: { Player })
	local going = {}
	for _, player in players do
		if not leaving[player] then
			leaving[player] = true
			table.insert(going, player)
			if mode == "Crew" then
				note(player.UserId, nil)
			end
		end
	end
	if #going == 0 or mode == "Skip" then
		return
	end
	if mode == "Here" then
		-- One server for all of it, so everybody goes back or nobody does.
		for _, player in going do
			leaving[player] = nil
			tell(player, "In Studio, stop and play again for the menu.")
		end
		return
	end
	local back = HttpService:GenerateGUID(false)
	task.spawn(send, going, { back = back, looks = looksOf(going) }, function(options: TeleportOptions)
		options.ForcePublicServer = #going == 1
	end, function(player: Player)
		leaving[player] = nil
		if player.Parent == Players then
			if mode == "Crew" then
				note(player.UserId, { own = game.PrivateServerId, code = crewCode })
			end
			tell(player, "Could not get you back. Try again.")
		end
	end)
end

-- For the two-player test.
function Lobby.codeOf(player: Player): string
	return toldCode[player] or ""
end

-- Before any character loads.
function Lobby.prepare()
	if mode == "Menu" or mode == "Here" then
		Players.CharacterAutoLoads = false
	end
end

-- Once, before the round folder is shared.
function Lobby.start(newRound: Instance)
	round = newRound
	newRound:SetAttribute("MenuMode", mode)
	newRound:SetAttribute("OpenCrews", "[]")
	newRound:SetAttribute("Waiting", "")
	newRound:SetAttribute("Over", "")
	newRound:SetAttribute("CrewCode", "")
	local ask = Instance.new("RemoteEvent")
	ask.Name = "CrewAsk"
	ask.Parent = newRound
	ask.OnServerEvent:Connect(onAsk)
	say = Instance.new("RemoteEvent")
	say.Name = "CrewSay"
	say.Parent = newRound
	secret = Instance.new("RemoteEvent")
	secret.Name = "CrewSecret"
	secret.Parent = newRound
	Players.PlayerAdded:Connect(welcome)
	Players.PlayerRemoving:Connect(goodbye)
	for _, player in Players:GetPlayers() do
		task.spawn(welcome, player)
	end
	if ads then
		task.spawn(function()
			while true do
				postAds()
				task.wait(AD_STEP)
			end
		end)
	end
	-- A save that loads late can open a harder step.
	Ranks.Changed:Connect(share)
end

-- Returns when a game should start here, which in a menu server is never.
function Lobby.wait()
	if mode == "Skip" then
		return
	elseif mode == "Crew" then
		local first: number? = nil
		while true do
			local here = 0
			for _, player in Players:GetPlayers() do
				if player.Presence == Enum.PlayerPresence.Connected and player.Character then
					here += 1
				end
			end
			if here > 0 then
				first = first or os.clock()
				if here >= expected or os.clock() - (first :: number) > ARRIVE_SECONDS then
					break
				end
			end
			if round then
				round:SetAttribute("Waiting", `{here}/{math.max(expected, 1)}`)
			end
			task.wait(0.25)
		end
		if round then
			round:SetAttribute("Waiting", "")
		end
		Ranks.setThreat(level)
		return
	end
	while true do
		for _, crew in Crews.leaving(board, Workspace:GetServerTimeNow()) do
			task.spawn(goTogether, crew)
		end
		local crew = begun
		if crew then
			Players.CharacterAutoLoads = true
			Ranks.setThreat(crew.level)
			for _, player in Players:GetPlayers() do
				player:SetAttribute("InMenu", false)
				task.spawn(function()
					player:LoadCharacterAsync()
				end)
			end
			return
		end
		task.wait(0.1)
	end
end

-- A game has ended. Each says whether to go again. Returns when those who want
-- to are the ones who are left.
function Lobby.over(result: string)
	local current = round
	if (mode == "Skip" and Workspace:GetAttribute("Hunt") ~= true) or not current then
		return
	end
	table.clear(again)
	isOver = true
	local endsAt = Workspace:GetServerTimeNow() + OVER_SECONDS
	while true do
		local yes, waiting = {}, 0
		for _, player in Players:GetPlayers() do
			if again[player] then
				table.insert(yes, player.UserId)
			elseif not leaving[player] and not table.find(toMenu, player) then
				waiting += 1
			end
		end
		if #toMenu > 0 and (waiting == 0 or os.clock() - toMenuAt > TOGETHER_SECONDS) then
			local list = toMenu
			toMenu = {}
			Lobby.home(list)
		end
		local text = HttpService:JSONEncode({ result = result, endsAt = endsAt, again = yes })
		if current:GetAttribute("Over") ~= text then
			current:SetAttribute("Over", text)
		end
		if #yes > 0 and waiting == 0 then
			break
		elseif Workspace:GetServerTimeNow() >= endsAt then
			if mode == "Here" or mode == "Skip" then
				break
			elseif #yes > 0 then
				-- Who has not said a word does not play on.
				local silent = {}
				for _, player in Players:GetPlayers() do
					if not again[player] then
						table.insert(silent, player)
					end
				end
				Lobby.home(silent)
				break
			end
			-- Nobody said a word: back to the menu, all of them.
			Lobby.home(Players:GetPlayers())
			task.wait(15)
			endsAt = Workspace:GetServerTimeNow() + OVER_SECONDS
		end
		task.wait(0.2)
	end
	isOver = false
	toMenu = {}
	current:SetAttribute("Over", "")
end

return Lobby
