--!nocheck
-- The real server/Lobby.luau against pretend Roblox services: a crew going to
-- its own server and back, and everything that can go wrong on the way. Studio
-- cannot teleport, so this is the only place it is tried before it is live.
-- Time is pretend (support/roblox.luau). What Roblox itself does with a
-- teleport is guessed from its docs, not checked here.

local fs = require("@lune/fs")
local luau = require("@lune/luau")
local serde = require("@lune/serde")
local Pretend = require("./support/roblox")

local PLACE = 777
local JOB = "job-menu"
local NOT_OUT = "Could not get you out. Try again."

local RESULT = {}
for _, name in { "Success", "Failure", "GameNotFound", "GameEnded", "GameFull", "Unauthorized", "Flooded", "IsTeleporting" } do
	RESULT[name] = { Name = name }
end
local PRESENCE = { Loading = { Name = "Loading" }, Connected = { Name = "Connected" } }

-- `server` is the PrivateServerId of a crew's own server, or nil for a menu.
local function setup(server: string?)
	local world = Pretend.new(".")
	world.isStudio = false
	local services = world.services
	local s = {
		world = world,
		calls = {}, -- each TeleportAsync: at, ids, options, own, data, ok
		throws = function(_call) -- true for a TeleportAsync that throws
			return false
		end,
		said = {}, -- [player]: what CrewSay told them
		secrets = {}, -- every CrewSecret: player, code
		codes = {}, -- the memory store
		lasts = {}, -- who was in which game
		ads = {}, -- and what is open for anybody
		writes = {}, -- and all that was done to it: code, place or false
		warnings = {},
		closing = {},
	}

	-- TIME: the pretend world's queue, with a `task` of our own on it.
	local order = 1e6
	local function push(at, thread, ...)
		order += 1
		table.insert(world.queue, { at = at, id = order, thread = thread, args = table.pack(...) })
	end
	local task_ = {
		spawn = world.spawn,
		delay = function(seconds, fn, ...)
			push(world.clock + (seconds or 0), coroutine.create(fn), ...)
		end,
		wait = function(seconds)
			local from = world.clock
			push(from + math.max(seconds or 0, 1 / 60), coroutine.running())
			coroutine.yield()
			return world.clock - from
		end,
	}
	s.task = task_
	function s.run(seconds)
		world.run(seconds, 0.05)
	end

	-- SERVICES
	function services.Players:GetPlayerByUserId(id)
		for _, player in world.players do
			if player.UserId == id then
				return player
			end
		end
		return nil
	end
	local guid = 0
	function services.HttpService:GenerateGUID()
		guid += 1
		return `guid-{guid}`
	end
	services.SocialService = {
		GetPlayersByPartyId = function()
			return {}
		end,
	}
	services.DataStoreService = {
		GetDataStore = function()
			return {
				GetAsync = function()
					task_.wait(0.05)
					return nil
				end,
				SetAsync = function()
					task_.wait(0.05)
				end,
			}
		end,
	}
	local map = {}
	function map:GetAsync(code)
		task_.wait(0.05)
		return s.codes[code]
	end
	function map:SetAsync(code, place, seconds)
		task_.wait(0.05)
		assert(type(seconds) == "number" and seconds > 0, "a code needs a time to live")
		s.codes[code] = table.clone(place)
		table.insert(s.writes, { code = code, place = place })
	end
	function map:RemoveAsync(code)
		task_.wait(0.05)
		s.codes[code] = nil
		table.insert(s.writes, { code = code, place = false })
	end
	services.MemoryStoreService = {
		GetHashMap = function(_, name)
			if name ~= "LastGames" then
				return map
			end
			return {
				GetAsync = function(_, user)
					task_.wait(0.05)
					return s.lasts[user]
				end,
				SetAsync = function(_, user, last, seconds)
					task_.wait(0.05)
					assert(seconds > 0, "it needs a time to live")
					s.lasts[user] = table.clone(last)
				end,
				RemoveAsync = function(_, user)
					task_.wait(0.05)
					s.lasts[user] = nil
				end,
			}
		end,
		GetSortedMap = function()
			return {
				SetAsync = function(_, key, ad, seconds, rank)
					task_.wait(0.05)
					assert(seconds > 0 and rank == ad.count, "an ad needs a time to live and a rank")
					s.ads[key] = table.clone(ad)
				end,
				RemoveAsync = function(_, key)
					task_.wait(0.05)
					s.ads[key] = nil
				end,
				GetRangeAsync = function(_, _, most)
					task_.wait(0.05)
					local list = {}
					for key, ad in s.ads do
						table.insert(list, { key = key, value = ad })
					end
					table.sort(list, function(a, b)
						return a.value.count > b.value.count
					end)
					return table.move(list, 1, math.min(most, #list), 1, {})
				end,
			}
		end,
	}
	local failed = world.new("BindableEvent").Event
	services.TeleportService = {
		TeleportInitFailed = failed,
		TeleportAsync = function(_, place, players, options)
			assert(place == PLACE, "to another place")
			assert(#players > 0, "TeleportAsync with nobody")
			assert(options:IsA("TeleportOptions"), "no options")
			local ids = {}
			for _, player in players do
				assert(player.Parent == services.Players, "somebody who has left")
				table.insert(ids, player.UserId)
			end
			table.sort(ids)
			local call = { at = world.clock, ids = table.concat(ids, " "), options = options, own = options.ReservedServerId, data = options:GetTeleportData() }
			table.insert(s.calls, call)
			call.ok = not s.throws(#s.calls)
			task_.wait(0.2)
			if not call.ok then
				error("HTTP 500 (pretend)")
			end
		end,
	}
	-- One player's teleport fails after it seemed to work. Returns the options
	-- that came with it: a new instance, as Roblox hands over.
	function s.fail(player, result, own)
		local given = s.newInstance("TeleportOptions")
		given.ReservedServerId = own
		failed:Fire(player, RESULT[result or "Failure"], "pretend", PLACE, given)
		return given
	end

	-- INSTANCES
	function s.newInstance(class)
		local inst = world.new(class)
		if class == "RemoteEvent" then
			-- In front of the one that support/roblox.luau has.
			local front = {}
			function front:FireClient(player, ...)
				assert(player.Parent == services.Players, `{self.Name} to somebody who has left`)
				if self.Name == "CrewSay" then
					s.said[player] = s.said[player] or {}
					table.insert(s.said[player], (...))
				elseif self.Name == "CrewSecret" then
					table.insert(s.secrets, { player = player, code = (...) })
				end
			end
			return setmetatable(front, { __index = inst, __newindex = inst })
		elseif class == "TeleportOptions" then
			local data
			function inst:SetTeleportData(new)
				data = new
			end
			function inst:GetTeleportData()
				return data
			end
		end
		return inst
	end

	-- MODULES
	local Ranks = {
		Changed = world.new("BindableEvent").Event,
		open = function()
			return 1
		end,
		setThreat = function() end,
	}
	local modules = {}
	services.ReplicatedStorage.Shared = { Crews = modules }
	local Crews = world.load("src/shared/Crews")
	local seed = 41
	local env = {
		task = task_,
		warn = function(...)
			table.insert(s.warnings, { ... })
		end,
		os = { clock = function()
			return world.clock
		end },
		game = {
			PlaceId = PLACE,
			JobId = if server then "job-crew" else JOB,
			PrivateServerId = server or "",
			PrivateServerOwnerId = 0,
			GetService = function(_, name)
				return services[name] or error(`no pretend {name}`)
			end,
			BindToClose = function(_, fn)
				table.insert(s.closing, fn)
			end,
		},
		Instance = { new = s.newInstance },
		Enum = { TeleportResult = RESULT, PlayerPresence = PRESENCE, SortDirection = { Ascending = "Ascending", Descending = "Descending" } },
		Random = {
			new = function()
				return {
					NextInteger = function(_, low, high)
						seed = (seed * 48271) % 2147483647
						return low + seed % (high - low + 1)
					end,
				}
			end,
		},
		script = { Parent = { Ranks = Ranks } },
		require = function(what)
			return if what == modules then Crews else what
		end,
	}
	local file = "src/server/Lobby.luau"
	s.lobby = luau.load(fs.readFile(file), { debugName = file, environment = env })()
	s.round = world.new("Folder", "Round")
	s.lobby.prepare()
	s.lobby.start(s.round)
	if not server then
		task_.spawn(s.lobby.wait)
	end

	-- PEOPLE
	function s.join(name, id, data)
		local player = world.addPlayer(name, id)
		player.DisplayName = name
		player.PartyId = ""
		player.Presence = PRESENCE.Connected
		function player:GetJoinData()
			return { TeleportData = data, SourcePlaceId = if data then PLACE else nil }
		end
		function player:IsFriendsWithAsync()
			return false
		end
		services.Players.PlayerAdded:Fire(player)
		return player
	end
	function s.quit(player)
		services.Players.PlayerRemoving:Fire(player)
		table.remove(world.players, table.find(world.players, player))
		player.Parent = nil
	end
	function s.ask(player, action, value)
		s.round.CrewAsk.OnServerEvent:Fire(player, action, value)
	end
	function s.info(player)
		return serde.decode("json", player:GetAttribute("CrewInfo"))
	end
	function s.told(player, text): number
		local count = 0
		for _, said in s.said[player] or {} do
			count += if said == text then 1 else 0
		end
		return count
	end
	-- Ann leads, Bo and Cy are with her.
	function s.three()
		local a, b, c = s.join("Ann", 1), s.join("Bo", 2), s.join("Cy", 3)
		s.run(1)
		s.ask(a, "Open", true)
		s.run(0.5)
		s.ask(b, "Join", s.info(a).id)
		s.ask(c, "Join", s.info(a).id)
		s.run(1)
		assert(#s.info(a).members == 3, "they are not together")
		return a, b, c, s.lobby.codeOf(a)
	end
	-- Presses START and waits until the first teleport was asked for.
	function s.go(player)
		local before = #s.calls
		s.ask(player, "Start", true)
		s.run(4.6)
		assert(#s.calls > before, "START did not start a teleport")
	end
	return s
end

local function crewServer()
	local s = setup("guid-crew")
	local data = { crew = "ACEF", size = 3, level = 1, looks = {} }
	local a, b, c = s.join("Ann", 1, data), s.join("Bo", 2, data), s.join("Cy", 3, data)
	s.run(1)
	s.isBack = false
	s.world.spawn(function()
		s.lobby.over("Win")
		s.isBack = true
	end)
	s.run(1)
	return s, a, b, c
end

return function(t)
	t.test("find a crew: the fullest open one here", function()
		local s = setup()
		local a = s.three()
		local d = s.join("Di", 4)
		s.run(1)
		s.ask(d, "Find")
		s.run(1)
		t.eq(#s.info(a).members, 4)
		t.eq(#s.calls, 0, "teleports")
	end)
	t.test("find a crew: nobody anywhere, so theirs is open, and the next one finds it", function()
		local s = setup()
		local a = s.join("Ann", 1)
		s.run(1)
		t.eq(next(s.ads), nil, "an ad for a crew that is not open")
		s.ask(a, "Find")
		s.run(5)
		t.eq(s.info(a).open, true)
		local key, ad = next(s.ads)
		t.eq(ad and ad.job, JOB)
		local b = s.join("Bo", 2)
		s.run(1)
		s.ask(b, "Find")
		s.run(5)
		t.eq(#s.info(a).members, 2)
		t.eq(s.ads[key].count, 2)
		s.ask(a, "Open", false)
		s.run(5)
		t.eq(next(s.ads), nil, "the ad of a crew that is closed again")
	end)
	t.test("find a crew: a game with room, and one that cannot be reached", function()
		local s = setup()
		s.ads["game:far"] = { own = "far", code = "ACEF", count = 5 }
		s.ads["game:full"] = { own = "full", code = "ACEH", count = 12 }
		local a = s.join("Ann", 1)
		s.run(1)
		s.ask(a, "Find")
		s.run(1)
		t.eq(#s.calls, 1)
		t.eq(s.calls[1].own, "far")
		t.eq(s.calls[1].data.crew, "ACEF")
		s.fail(a, "GameFull", "far")
		s.run(1)
		t.eq(s.info(a).open, true, "not waiting for the next one")
	end)
	t.test("an open crew's game can be found, a closed one's not, and thirteen are too many", function()
		for _, isOpen in { true, false } do
			local s = setup("guid-crew")
			for id = 1, 13 do
				if id == 13 or id == 12 then
					s.run(5)
					t.eq(s.ads["game:guid-crew"] ~= nil, isOpen and id == 12, `ad before {id}`)
				end
				s.join("P" .. id, id, { crew = "ACEF", size = 1, open = isOpen, looks = {} })
			end
			s.run(1)
			t.eq(#s.calls, 1, "teleports")
			t.eq(s.calls[1].ids, "13", "who goes home")
		end
	end)
	-- The game of three from which `who` drops out, and the menu that one opens after it.
	local function dropOut(after)
		local game_ = setup("guid-crew")
		local data = { crew = "ACEF", size = 3, looks = {} }
		local people = { game_.join("Ann", 1, data), game_.join("Bo", 2, data), game_.join("Cy", 3, data) }
		game_.run(1)
		after(game_, people)
		game_.run(1)
		local menu = setup()
		menu.codes, menu.lasts = game_.codes, game_.lasts
		local ann = menu.join("Ann", 1)
		menu.run(1)
		return menu, ann, game_, people
	end
	t.test("rejoin: who dropped out gets back to the others, once, and only while they play", function()
		local menu, ann, game_, people = dropOut(function(s, list)
			s.quit(list[1])
		end)
		t.eq(ann:GetAttribute("Rejoin"), 2, "two are still in there")
		menu.ask(ann, "Rejoin")
		menu.run(1)
		t.eq(#menu.calls, 1)
		t.eq(menu.calls[1].own, "guid-crew")
		t.eq(menu.calls[1].data.crew, "ACEF")
		game_.quit(people[2])
		game_.quit(people[3])
		game_.run(1)
		menu.run(10)
		t.eq(ann:GetAttribute("Rejoin"), nil, "they have all gone")
	end)
	t.test("rejoin: also when their own game has not noticed yet", function()
		local _, ann = dropOut(function() end)
		t.eq(ann:GetAttribute("Rejoin"), 2)
	end)
	t.test("rejoin: not after the button, not alone, not into a game that is over, not full", function()
		local _, ann = dropOut(function(s, list)
			s.ask(list[1], "Menu")
			s.run(0.5)
			s.quit(list[1])
		end)
		t.eq(ann:GetAttribute("Rejoin"), nil, "left by the button")
		_, ann = dropOut(function(s, list)
			for _, player in list do
				s.quit(player)
			end
		end)
		t.eq(ann:GetAttribute("Rejoin"), nil, "nobody in there")
		local menu
		menu, ann = dropOut(function(s, list)
			s.quit(list[1])
		end)
		menu.codes.ACEF = nil
		menu.ask(ann, "Rejoin")
		menu.run(1)
		t.eq(#menu.calls, 0)
		t.eq(menu.told(ann, "That game is over."), 1)
		menu, ann = dropOut(function(s, list)
			s.quit(list[1])
		end)
		for id = 4, 13 do
			table.insert(menu.codes.ACEF.who, id)
		end
		menu.ask(ann, "Rejoin")
		menu.run(1)
		t.eq(#menu.calls, 0)
		t.eq(menu.told(ann, "That crew is full."), 1)
	end)
	t.test("rejoin: their place is kept for five minutes", function()
		local s = setup("guid-crew")
		local list = {}
		for id = 1, 12 do
			list[id] = s.join("P" .. id, id, { crew = "ACEF", size = 1, open = true, looks = {} })
		end
		s.run(1)
		s.quit(list[1])
		s.run(5)
		t.eq(s.ads["game:guid-crew"], nil, "no stranger gets it")
		s.run(310)
		t.ok(s.ads["game:guid-crew"], "after that anybody may have it")
	end)
	t.test("1. a crew of three goes in one teleport, to one server", function()
		local s = setup()
		t.eq(s.round:GetAttribute("MenuMode"), "Menu")
		local a, b, c, code = s.three()
		s.go(a)
		s.run(1)
		t.eq(#s.calls, 1, "teleports")
		local call = s.calls[1]
		t.eq(call.ids, "1 2 3")
		t.ok(type(call.own) == "string" and call.own ~= "", "no ReservedServerId")
		t.eq(call.data.crew, code)
		t.eq(call.data.size, 3)
		t.eq(s.codes[code].own, call.own, "the code leads to")
		t.eq(s.codes[code].job, nil, "the code still leads to the menu")
		for _, player in { a, b, c } do
			s.quit(player)
		end
		s.run(60)
		t.eq(#s.calls, 1, "teleports after they left")
		t.eq(s.codes[code].own, call.own, "the code after they left")
	end)

	t.test("2. every try throws: all are told, and START works again", function()
		local s = setup()
		s.throws = function()
			return true
		end
		local a, b, c, code = s.three()
		s.go(a)
		t.eq(s.info(a).gone, true, "gone while it tries")
		s.run(20)
		t.eq(#s.calls, 3, "tries")
		for _, player in { a, b, c } do
			t.eq(s.told(player, NOT_OUT), 1, `{player.Name} was told`)
			t.eq(s.info(player).gone, false, "gone")
			t.eq(#s.info(player).members, 3, "members")
		end
		t.eq(s.codes[code].job, JOB, "the code leads to")
		for _, write in s.writes do
			t.ok(not (write.place and write.place.own), "the code was sent to a server nobody is in")
		end
		s.throws = function()
			return false
		end
		s.go(a)
		s.run(1)
		t.eq(#s.calls, 4, "START again")
		t.eq(s.calls[4].ids, "1 2 3")
		t.eq(s.codes[code].own, s.calls[4].own)
	end)

	t.test("3. one is left behind: tried again, then back on the menu, and START follows the rest", function()
		local s = setup()
		local a, b, c, code = s.three()
		s.go(a)
		local own = s.calls[1].own
		s.quit(a)
		s.quit(b)
		for try = 2, 3 do
			local given = s.fail(c, "Failure", own)
			s.run(3)
			t.eq(#s.calls, try, "a retry")
			t.eq(s.calls[try].ids, "3")
			t.eq(s.calls[try].options, given, "not the options that were handed over")
			t.eq(s.calls[try].own, own)
			t.eq(s.calls[try].data.crew, code, "teleport data")
			t.eq(s.told(c, NOT_OUT), 0, "told too soon")
		end
		s.fail(c, "Failure", own)
		s.run(3)
		t.eq(#s.calls, 3, "tries")
		t.eq(s.told(c, NOT_OUT), 1, "told")
		t.eq(s.info(c).gone, false, "gone")
		t.eq(#s.info(c).members, 1)
		s.go(c)
		t.eq(#s.calls, 4)
		t.eq(s.calls[4].own, own, "the next START goes to")
		-- And if that does not work out either, and they give up.
		s.run(60)
		t.eq(s.info(c).gone, false, "gone")
		s.quit(c)
		s.run(2)
		t.ok(s.codes[code], "the code of the others was removed")
		t.eq(s.codes[code].own, own)
	end)

	t.test("4. the retry throws too: told, not stuck", function()
		local s = setup()
		s.throws = function(call)
			return call > 1
		end
		local a, b, c = s.three()
		s.go(a)
		s.quit(a)
		s.quit(b)
		s.fail(c, "Failure", s.calls[1].own)
		s.run(10)
		t.eq(#s.calls, 3, "tries")
		t.eq(s.told(c, NOT_OUT), 1, "told")
		t.eq(s.info(c).gone, false, "gone")
		s.throws = function()
			return false
		end
		s.go(c)
		t.eq(#s.calls, 4, "START again")
		s.run(1)
		t.eq(s.told(c, NOT_OUT), 1, "told once")
	end)

	t.test("5. nothing happens at all: after 45 seconds they are told", function()
		local s = setup()
		local a, b, c = s.three()
		s.go(a)
		s.run(s.calls[1].at + 44 - s.world.clock)
		t.eq(s.told(a, NOT_OUT), 0, "told too soon")
		t.eq(s.info(a).gone, true, "gone")
		s.run(3)
		for _, player in { a, b, c } do
			t.eq(s.told(player, NOT_OUT), 1, `{player.Name} was told`)
			t.eq(s.info(player).gone, false, "gone")
		end
		s.go(a)
		t.eq(#s.calls, 2, "START again")
		t.eq(s.calls[2].ids, "1 2 3")
	end)

	t.test("6. after a game: two want the menu and go together, the third plays on", function()
		for _, isEarly in { true, false } do
			local s, a, b, c = crewServer()
			t.eq(s.round:GetAttribute("MenuMode"), "Crew")
			if isEarly then
				s.ask(c, "Again")
			end
			s.ask(a, "Menu")
			s.run(3)
			t.eq(#s.calls, 0, "went without the other")
			s.ask(b, "Menu")
			s.run(3)
			t.eq(#s.calls, 1, "teleports")
			t.eq(s.calls[1].ids, "1 2")
			t.ok(type(s.calls[1].data.back) == "string", "nothing to bring them together again")
			t.eq(s.calls[1].own, nil, "not a menu server")
			s.quit(a)
			s.quit(b)
			s.run(1)
			t.eq(s.isBack, isEarly, "over() returned")
			if not isEarly then
				s.ask(c, "Again")
				s.run(1)
				t.ok(s.isBack, "over() did not return")
			end
			s.run(60)
			t.eq(#s.calls, 1, "teleports in the end")
			t.eq(c.Parent, s.world.services.Players)
			t.eq(s.codes.ACEF.count, 1, "how many are in")
		end
	end)

	t.test("7. at the time limit the silent one goes home", function()
		local s, a, b, c = crewServer()
		s.quit(c)
		s.ask(a, "Again")
		s.run(37)
		t.eq(#s.calls, 0, "too soon")
		t.ok(not s.isBack, "over() returned too soon")
		s.run(4)
		t.eq(#s.calls, 1, "teleports")
		t.eq(s.calls[1].ids, "2")
		t.ok(s.isBack, "over() did not return")
		t.eq(s.round:GetAttribute("Over"), "")
		t.eq(b.Parent, s.world.services.Players)
	end)

	t.test("8. the code is told to its own crew only", function()
		local s = setup()
		local seen = {}
		local function look()
			for _, player in s.world.players do
				table.insert(seen, player:GetAttribute("CrewInfo") or "")
			end
			table.insert(seen, s.round:GetAttribute("OpenCrews"))
		end
		local a, b, c, code = s.three()
		local d = s.join("Di", 4)
		s.run(1)
		look()
		s.ask(c, "Leave")
		s.run(1)
		look()
		s.go(a)
		look()
		local codes, toWhom = {}, {}
		for _, secret in s.secrets do
			codes[secret.code] = true
			toWhom[secret.code] = toWhom[secret.code] or {}
			toWhom[secret.code][secret.player.Name] = true
		end
		t.ok(toWhom[code].Ann and toWhom[code].Bo and toWhom[code].Cy, "somebody in the crew was not told")
		t.ok(not toWhom[code].Di, "a stranger was told")
		for _, own in { s.lobby.codeOf(c), s.lobby.codeOf(d) } do
			t.ok(own ~= code and own ~= "", "no code of their own")
			local count = 0
			for _ in toWhom[own] do
				count += 1
			end
			t.eq(count, 1, "who know a code of one")
		end
		for _, text in seen do
			for secret in codes do
				t.ok(not string.find(text, secret, 1, true), `{secret} is in {text}`)
			end
		end
	end)

	t.test("9. the crew empties while Roblox looks up friends", function()
		-- The leader leaves the game, or goes to another crew.
		for _, isQuit in { true, false } do
			local s = setup()
			local a, b, c = s.join("Ann", 1), s.join("Bo", 2), s.join("Cy", 3)
			s.run(1)
			s.ask(c, "Open", true)
			local asked = false
			function b:IsFriendsWithAsync(id)
				asked = id == 1
				s.task.wait(2)
				return true
			end
			s.ask(b, "Join", s.info(a).id)
			s.run(1)
			t.ok(asked, "nobody looked")
			if isQuit then
				s.quit(a)
			else
				s.ask(a, "Join", s.info(c).id)
			end
			s.run(3)
			local info = s.info(b)
			t.eq(#info.members, 1)
			t.eq(info.members[1].id, 2)
			s.go(b)
			t.eq(#s.calls, 1)
			t.eq(s.calls[1].ids, "2")
		end
	end)
end
