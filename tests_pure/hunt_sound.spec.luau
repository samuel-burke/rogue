--!nocheck
-- The sound of a hunting day: which music each player has and when it changes,
-- and one sound for each thing that happens. What it sounds like needs ears.

local fs = require("@lune/fs")
local serde = require("@lune/serde")
local roblox = require("@lune/roblox")
local Pretend = require("./support/roblox")
local Vector3, CFrame = roblox.Vector3, roblox.CFrame

local function rules()
	return Pretend.new(".").load("src/client/HuntMusic")
end

local function now(changes)
	local n = { isAway = false, phase = 1, integrity = 100, doomBelow = 40, left = 300, sinceHome = 1000, isFound = false, isOver = false }
	for key, value in changes or {} do
		n[key] = value
	end
	return n
end

local function sortie(stage, isOver, hasLeft)
	return { stage = stage, isOver = isOver, hasLeft = hasLeft ~= false }
end

-- A client with the sound modules, in the middle of a hunting day.
local function setup()
	local world = Pretend.new(".")
	local me = world.addPlayer("P1", 1)
	world.services.Players.LocalPlayer = me
	world.stubs["src/client/Defeat"] = { EYE_AT = 1, CUT_AT = 4, BACK_AT = 6 }
	local room = world.new("Model", "CommandRoom")
	for _, name in { "Speaker", "TableScreen", "MapWall", "Stations", "Consoles" } do
		world.new("Part", name).Parent = room
	end
	for _, name in { "POWER", "WATER", "SILOS", "FOOD", "AVIATION" } do
		world.new("Part", name).Parent = room.Consoles
	end
	local round = world.new("Folder", "Round")
	local s = { world = world, round = round, heard = {}, me = me }
	function s.set(values)
		for name, value in values do
			round:SetAttribute(name, if type(value) == "table" then serde.encode("json", value) else value)
		end
	end
	s.set({ State = "Quiet", Outcome = "", Phase = 0, EndsAt = 0, Integrity = 100, Owned = "[]", Crises = "[]", Hazards = "[]",
		Scarred = "[]", TakeoverStage = 0, Struck = "", EonLine = "", Scene = "",
		Hunt = "", HuntSay = "", HuntOrder = "", HuntBoard = "", Sortie = "" })
	world.stubs["src/client/Foley"] = {
		at = function(name)
			table.insert(s.heard, name)
			return true
		end,
		loadHunt = function()
			s.hasFoley = true
		end,
	}
	world.load("src/client/Sounds").start(room, round)
	world.load("src/client/Pack").start(room, round)
	local Swap = world.load("src/client/SoundSwap")
	local play = Swap.play
	Swap.play = function(name, scale)
		table.insert(s.heard, name)
		return play(name, scale)
	end
	local Soundtrack = world.load("src/client/Soundtrack")
	local sting = Soundtrack.sting
	Soundtrack.sting = function(kind)
		table.insert(s.heard, "~" .. kind)
		sting(kind)
	end
	Soundtrack.start(round)
	world.load("src/client/HuntSound").start(room, round)
	local source = fs.readFile("src/client/Soundtrack.luau")
	-- Which of these lists the track that plays is from. Some are in two.
	function s.isFrom(list)
		local ids = string.match(source, "\n\t" .. list .. " = (%b{})")
		local count = 0
		for _, p in world.services.SoundService.RogueSoundtrack:GetChildren() do
			if p.ClassName == "AudioPlayer" and p.Looping and p.IsPlaying and p.Volume > 0 then
				count += 1
				if not string.find(ids, p.Name, 1, true) then
					return false
				end
			end
		end
		return count == 1
	end
	function s.isSilent()
		for _, p in world.services.SoundService.RogueSoundtrack:GetChildren() do
			if p.ClassName == "AudioPlayer" and p.Looping and p.IsPlaying and p.Volume > 0 then
				return false
			end
		end
		return true
	end
	function s.run(seconds)
		world.run(seconds, 0.1)
	end
	function s.since()
		local list = table.concat(s.heard, " ")
		table.clear(s.heard)
		return list
	end
	function s.walk(z)
		me.Character.HumanoidRootPart.Position = Vector3.new(0, 3, z)
	end
	s.view = { stage = "Hold", trace = 0, most = 12, ready = 0, out = {}, plugs = { "STRIKE", "RADAR", "COMMS" }, pulled = {} }
	function s.hunt(changes)
		for key, value in changes or {} do
			s.view[key] = value
		end
		s.set({ Hunt = s.view })
	end
	s.run(30)
	return s
end

return function(t)
	t.test("the music: out there it is the way, the strike and the way home", function()
		local Music = rules()
		t.eq(Music.list(now()), "Rise1")
		t.eq(Music.list(now({ phase = 3 })), "Rise4")
		t.eq(Music.list(now({ isAway = true, sortie = sortie("Fetch", false) })), "Drive")
		t.eq(Music.list(now({ isAway = true, sortie = sortie("Fetch", true) })), "Strike")
		t.eq(Music.list(now({ isAway = true, sortie = sortie("Carry", true) })), "Escape")
		t.eq(Music.list(now({ isAway = true, sortie = sortie("Home", false) })), "Escape")
		-- Whoever stayed keeps the base's own, and so does a walk outside.
		t.eq(Music.list(now({ sortie = sortie("Fetch", true) })), "Rise1")
		t.eq(Music.list(now({ isAway = true, sortie = sortie("Fetch", false, false) })), "Rise1")
		t.eq(Music.list(now({ isAway = true })), "Rise1")
	end)

	t.test("the music: the base falling, a core home, and the night running out", function()
		local Music = rules()
		t.eq(Music.list(now({ integrity = 30 })), "Doom")
		t.eq(Music.list(now({ sinceHome = 5 })), "Hero")
		t.eq(Music.list(now({ sinceHome = 5, integrity = 30 })), "Doom", "a base that is falling comes first")
		t.eq(Music.list(now({ left = 20 })), "Doom", "not winning: EON still stands")
		t.eq(Music.list(now({ integrity = 30, isAway = true, sortie = sortie("Carry", true) })), "Escape")
	end)

	t.test("the music: the end of a day is heard on its own", function()
		local Music = rules()
		t.eq(Music.list(now({ isOver = true })), "")
		t.eq(Music.list(now({ isOver = true, integrity = 0 })), "")
		t.ok(Music.AT_ONCE[""], "and at once")
	end)

	t.test("the next set is fetched ahead", function()
		local Music = rules()
		t.eq(Music.next(now()), nil)
		t.eq(Music.next(now({ isFound = true })), "Drive")
		t.eq(Music.next(now({ isAway = true, sortie = sortie("Fetch", false) })), "Strike")
		t.eq(Music.next(now({ isAway = true, sortie = sortie("Fetch", true) })), "Escape")
		t.eq(Music.next(now({ isAway = true, sortie = sortie("Home", true) })), "Hero")
		t.eq(Music.next(now({ isOver = true })), nil)
	end)

	t.test("no drums: the tracks that pounded are gone, and every list has a level", function()
		local source = fs.readFile("src/client/Soundtrack.luau")
		for _, id in { "1848109123", "107651138576223", "1839238027", "9046674561", "139561832987558", "1839498813", "9044584201", "9044714920", "1841554557", "9044581775", "1837823897" } do
			t.ok(not string.find(source, id, 1, true), id)
		end
		for _, name in { "Rise1", "Rise4", "Drive", "Strike", "Escape", "Doom", "Hero" } do
			t.ok(string.find(source, "\n\t" .. name .. " = 0%.%d+,"), `{name} has no level`)
		end
	end)

	t.test("no buzzers: the wall alarm and the old beeps are never heard", function()
		for _, name in { "Sounds", "SoundSwap", "Foley" } do
			local source = fs.readFile(`src/client/{name}.luau`)
			for _, id in { "9113085665", "9113086633", "9119159511" } do
				t.ok(not string.find(source, id, 1, true), `{name}: {id}`)
			end
		end
	end)

	t.test("the music takes breaks: quiet more than half the time at the base", function()
		local s = setup()
		s.set({ State = "Assault", Phase = 1, EndsAt = s.world.clock + 900 })
		s.hunt()
		local quiet, inARow, longest = 0, 0, 0
		for _ = 1, 360 do
			s.run(1)
			if s.isSilent() then
				quiet += 1
				inARow += 1
				longest = math.max(longest, inARow)
			else
				inARow = 0
			end
		end
		t.ok(quiet > 180 and quiet < 300, `{quiet} of 360 quiet`)
		t.ok(longest > 60 and longest < 90, `{longest} in a row`)
	end)

	t.test("a whole day for somebody who goes: the music follows them", function()
		local s = setup()
		s.set({ State = "Assault", Phase = 1, EndsAt = s.world.clock + 480 })
		s.hunt()
		s.run(5)
		t.ok(s.isFrom("Rise1"), "tracing at the base")
		s.hunt({ trace = 4, ready = 1, place = "DEPOT" })
		s.run(30)
		s.hunt({ stage = "Strike" })
		s.set({ Sortie = { stage = "Fetch", hasLeft = true, ramp = { x = 0, y = 0, z = 0 } } })
		s.walk(150)
		s.run(4)
		t.ok(s.isFrom("Drive"), "on the way")
		s.set({ Sortie = { stage = "Fetch", hasLeft = true } })
		s.run(4)
		t.ok(s.isFrom("Strike"), "past the trench")
		s.set({ Sortie = { stage = "Carry", hasLeft = true } })
		s.run(4)
		t.ok(s.isFrom("Escape"), "with the core")
		s.walk(50)
		s.set({ Surge = 1, Sortie = "" })
		s.hunt({ stage = "Hold", trace = 0, most = 8, ready = 0, plugs = { "RADAR", "COMMS" } })
		s.view.place = nil
		s.hunt()
		s.run(4)
		t.ok(s.isFrom("Hero"), "home")
		s.run(45)
		t.ok(s.isSilent(), "a breath after it")
		s.run(16)
		t.ok(s.isFrom("Rise1"), "and on")
		s.hunt({ stage = "Over" })
		s.run(1)
		t.ok(s.isSilent(), "the end is heard on its own")
		s.set({ Hunt = "", Outcome = "Lose", Phase = 0 })
		s.set({ State = "Result" })
		s.run(2)
		s.set({ Outcome = "" })
		s.set({ State = "Quiet" })
		s.run(12)
		s.run(5)
		t.ok(s.isFrom("Calm"), "and back to the ordinary quiet")
	end)

	t.test("a radio in the room and the day's music are never on together", function()
		local s = setup()
		local Soundtrack = s.world.load("src/client/Soundtrack")
		local bus = s.world.services.SoundService.RogueSoundtrack:FindFirstChildWhichIsA("AudioFader")
		s.set({ State = "Assault", Phase = 1, EndsAt = s.world.clock + 480 })
		s.hunt()
		s.run(12)
		t.ok(s.isFrom("Rise1"))
		t.eq(bus.Volume, 1)
		Soundtrack.aside(true)
		s.run(1)
		t.eq(bus.Volume, 0)
		-- Nothing else that moves the music brings it back early.
		Soundtrack.hush(0.5)
		Soundtrack.yield(true)
		Soundtrack.yield(false)
		s.run(3)
		t.eq(bus.Volume, 0)
		Soundtrack.aside(false)
		s.run(1)
		t.eq(bus.Volume, 1, "back within a second")
	end)

	t.test("a win waits for its own sound, and then it is Hero", function()
		local s = setup()
		s.set({ State = "Assault", Phase = 1, EndsAt = s.world.clock + 480 })
		s.hunt()
		s.run(5)
		s.hunt({ stage = "Over" })
		s.set({ HuntSay = { n = 1, text = "EON is dark.", tone = "Good", cue = "Won" } })
		t.ok(string.find(s.since(), "~Won", 1, true))
		s.run(2.5)
		s.set({ Hunt = "", Outcome = "Win", Phase = 0 })
		s.set({ State = "Result" })
		s.run(1)
		t.ok(s.isSilent())
		s.run(6)
		t.ok(s.isFrom("Hero"))
	end)

	t.test("the trace, FOUND IT and the plugs are heard once each", function()
		local s = setup()
		s.set({ State = "Assault", Phase = 1, EndsAt = s.world.clock + 480 })
		s.hunt()
		t.ok(s.hasFoley, "the files are asked for when the day starts")
		s.run(20)
		s.since()
		s.hunt({ trace = 2 })
		t.eq(s.since(), "TraceUp")
		s.run(2)
		s.hunt()
		t.eq(s.since(), "", "nothing new")
		s.hunt({ trace = 1 })
		t.eq(s.since(), "TraceDown")
		s.run(2)
		s.hunt({ trace = 4, ready = 1, place = "DEPOT" })
		t.eq(s.since(), "Found", "and not the dots as well")
		s.run(2)
		s.hunt({ stage = "Strike", pulled = { "STRIKE" } })
		t.eq(s.since(), "PlugFar", "far away it is only a thud")
		s.run(2)
		s.hunt({ stage = "Hold", trace = 1, most = 8, plugs = { "RADAR", "COMMS" }, pulled = {} })
		t.eq(s.since(), "", "a new trace is not the trace moving")
	end)

	t.test("at the machine a plug is heard from where it is, the last one deeper", function()
		local s = setup()
		local model = s.world.new("Model", "Nest")
		local base = s.world.new("Part", "Cradle")
		base.CFrame = CFrame.new(0, 3, 0)
		base.Parent = model
		model.Parent = s.world.services.Workspace
		rawget(s.world.services.CollectionService, "_").props.GetTagged = function()
			return { model }
		end
		s.world.tag(model, "Nest")
		local camera = s.world.new("Camera", "Camera")
		camera.CFrame = CFrame.new(0, 5, 20)
		s.world.services.Workspace.CurrentCamera = camera
		s.hunt({ stage = "Strike", trace = 12, ready = 3, place = "DEPOT" })
		s.run(1)
		s.since()
		s.hunt({ pulled = { "STRIKE" } })
		s.run(1)
		t.eq(s.since(), "PlugOut")
		s.hunt({ pulled = { "STRIKE", "RADAR", "COMMS" } })
		t.eq(s.since(), "PlugLast")
	end)

	t.test("every call ends in its own sound, and old news stays quiet", function()
		local s = setup()
		s.hunt()
		s.run(20)
		s.since()
		for index, pair in { { "True", "CallTrue" }, { "Caught", "CallFake" }, { "Fooled", "CallFake ~Fear" }, { "Refused", "LineDead" }, { "Dead", "LineDead" }, { "CoreLost", "~Fear" }, { "Gone", "Taken ~Fear" }, { "Dark", "~Low" } } do
			s.set({ HuntSay = { n = index, text = "x", tone = "Good", cue = pair[1] } })
			t.eq(s.since(), pair[2], pair[1])
			s.set({ HuntSay = { n = index, text = "x!", tone = "Good", cue = pair[1] } })
			t.eq(s.since(), "", "the same news again")
			s.run(3)
			s.since()
		end
		-- The trace that a call moves comes after the call, not on top of it.
		s.set({ HuntSay = { n = 50, text = "x", tone = "Good", cue = "True" } })
		s.hunt({ trace = 2 })
		t.eq(s.since(), "CallTrue")
		s.run(1.5)
		t.eq(s.since(), "TraceUp")
	end)

	t.test("every cue the server sends has a sound here", function()
		local s = setup()
		local cues = s.world.load("src/client/HuntSound").CUES
		local found = 0
		for cue in string.gmatch(fs.readFile("src/shared/HuntDay.luau"), "\"(%a+)\"%)\n") do
			if cue ~= "Good" and cue ~= "Bad" and cue ~= "Plain" and cue ~= "COMMS" and cue ~= "Raid" then
				t.ok(cues[cue], cue)
				found += 1
			end
		end
		t.ok(found >= 9, `only {found} cues`)
	end)

	t.test("the files come one at a time, and one that is there does not wait", function()
		local world = Pretend.new(".")
		local Loads = world.load("src/client/Loads")
		local at = {}
		for index = 1, 5 do
			local p = world.new("AudioPlayer", "P")
			world.spawn(function()
				Loads.set(p, `rbxassetid://{index}`)
				at[index] = world.clock
			end)
		end
		world.run(3, 0.05)
		for index = 2, 5 do
			t.ok(at[index] - at[index - 1] >= Loads.GAP - 0.051, `file {index}`)
		end
		local p = world.new("AudioPlayer", "P")
		local before = world.clock
		Loads.set(p, "rbxassetid://1")
		t.eq(world.clock, before)
		t.eq(p.Asset, "rbxassetid://1")
	end)
end
