--!nocheck
-- The nights and mornings between two days (src/client/Scenes/Days.luau): every
-- picture that Days or SceneCues names is drawn, none of them breaks for one
-- player or for eight, and afterwards everything is as it was. What they look
-- like has to be seen in Studio.

local roblox = require("@lune/roblox")
local Color3 = roblox.Color3
local Theatre = require("./support/theatre")

local function setup(players, isReduced)
	local s = Theatre.new(players, isReduced)
	local world = s.world
	world.stubs["src/client/PhaseHud"] = { follow = function() end, origin = function() end }
	s.sounds, s.stops = {}, 0
	world.stubs["src/client/SceneSounds"].day = function(shots, index)
		table.insert(s.sounds, shots[index].picture)
	end
	world.stubs["src/client/SceneSounds"].stop = function()
		s.stops += 1
	end
	world.load("src/client/MapWall").new(s.room.MapWall)
	s.Cues = world.load("src/shared/SceneCues")
	local Films = world.load("src/client/Scenes/Days")
	-- As the player asks for it, with every shot watched.
	local make = Films.film
	Films.film = function(day)
		local film = make(day)
		local prepare = s.watched("prepare", film.prepare)
		film.prepare = function(stage)
			prepare(stage)
			for index, shot in day.shots do
				if film.shots[index] then
					s.watchShot(shot.picture, film.shots[index])
				else
					table.insert(s.problems, `{shot.picture} was not built`)
				end
			end
		end
		return film
	end
	s.Films = Films
	s.round:SetAttribute("Scarred", '["WATER"]')
	s.start()
	function s.show(names, late)
		local shots = {}
		for _, name in names do
			local cue = s.Cues.PICTURES[name]
			table.insert(shots, { picture = name, seconds = cue.seconds, words = if cue.eon then nil else name, eon = cue.eon, title = if string.sub(name, 1, 4) == "Dawn" then "DAY 2" else nil })
		end
		local film = { kind = "Night", day = 1, shots = shots, dead = { "FOOD", "SILOS" }, startsAt = world.clock - (late or 0) }
		s.round:SetAttribute("DayFilm", world.services.HttpService:JSONEncode(film))
	end
	return s
end

local NIGHTS = { { "Wall", "Held1" }, { "Wall", "Held2" }, { "Wall", "Held3" }, { "Wall", "Lost1", "Lullaby1" }, { "Wall", "Lost2", "Lullaby2" } }
local NEWS = { "News1", "News2", "News3", "News4", "News5", "DeadPOWER", "DeadWATER", "DeadFOOD", "DeadAVIATION", "DeadSILOS", "Calm1", "Calm2", "Calm3", "Calm4" }

return function(t)
	t.test("every picture with a sound is drawn", function()
		local s = setup(1)
		local count = 0
		for name in s.Cues.PICTURES do
			count += 1
			t.ok(s.Films.find(name) ~= nil, name)
		end
		t.eq(count, 27)
	end)

	for _, players in { 1, 2, 8 } do
		t.test(`every night and morning plays to its end for {players}, and then all of it is gone`, function()
			local films = table.clone(NIGHTS)
			for index, news in NEWS do
				table.insert(films, { `Dawn{(index - 1) % 5 + 2}`, news })
			end
			for _, names in films do
				local s = setup(players)
				local what = table.concat(names, " ")
				s.show(names)
				s.run(0.3)
				t.ok(s.isPlaying(), `{what}: the camera is taken`)
				t.eq(s.black() > 0, true, "a picture is up")
				for index, name in names do
					s.run(s.Cues.PICTURES[name].seconds - (if index == 1 then 0.3 else 0))
					t.eq(table.concat(s.problems, "\n"), "", what)
				end
				t.eq(table.concat(s.sounds, " "), what, "each sound once, in order")
				s.run(1.5)
				t.eq(s.look(), s.before, what)
				t.ok(not s.isPlaying() and s.stops > 0, what)
			end
		end)
	end

	t.test("no lamp or post stands among the parked cars, and it is back afterwards", function()
		local s = setup(1)
		s.world.useModels("Props")
		local outside = s.world.load("src/server/Outside").build()
		-- With the real road there, not the bare stage.
		local function posts()
			local seen, all = {}, 0
			for _, item in outside:GetDescendants() do
				if item:IsA("BasePart") and item.Size and (item.Transparency or 0) < 0.99 and item.Position.Y + item.Size.Y / 2 > 2 then
					local at = item.Position
					-- The two rows of Dawn4, with the length and the width of a car around them.
					if at.X > 127 and at.X < 166 and at.Z > 48 and at.Z < 100 then
						all += 1
						if (item.LocalTransparencyModifier or 0) < 1 then
							table.insert(seen, item.Name)
						end
					end
				end
			end
			return table.concat(seen, " "), all
		end
		local before, count = posts()
		t.ok(count > 0, "the lamp has moved: this test looks in the wrong place")
		s.show({ "Dawn4", "DeadWATER" })
		s.run(1)
		t.eq(table.concat(s.problems, "\n"), "")
		t.eq((posts()), "", "in the picture")
		s.run(3)
		t.eq((posts()), before, "back again")
	end)

	t.test("the crew in a scene wears what the players have on at that moment", function()
		-- The clothes come in the pieces of whichever set the server put on them
		-- (server/Crew.luau): new faces and new people need no change here.
		local s = setup(2)
		local character = s.world.players[2].Character
		local function wear(name, color)
			local piece = character.CrewGear.Head_Jacket:Clone()
			piece.Name, piece.Color = name, color
			piece.Weld.Part0 = character.Head
			piece.Parent = character.CrewGear
		end
		local function seen(name)
			local count = 0
			local function look(at)
				for _, item in at:GetChildren() do
					if item.Name == name then
						count += 1
						t.eq(item.Color, Color3.new(1, 0, 0), "in its own color")
					end
					look(item)
				end
			end
			look(s.world.services.Workspace)
			return count
		end
		wear("Head_Skin7", Color3.new(1, 0, 0))
		wear("Head_Lid", Color3.new(1, 0, 0))
		s.show({ "Wall", "Held1" })
		s.run(3.5)
		t.eq(table.concat(s.problems, "\n"), "")
		t.eq(seen("Head_Skin7"), 1, "on the copy in the scene")
		t.eq(seen("Head_Lid"), 1)
	end)

	t.test("a press skips it within a second, and it does not come back", function()
		for _, names in { NIGHTS[1], NIGHTS[5], { "Dawn4", "DeadWATER" }, { "Dawn6", "News4" } } do
			for _, at in { 1.2, 4 } do
				local s = setup(2)
				s.show(names)
				s.run(at)
				s.world.services.UserInputService.InputBegan:Fire({ UserInputType = roblox.Enum.UserInputType.Keyboard, KeyCode = roblox.Enum.KeyCode.W })
				s.run(0.9)
				t.eq(s.look(), s.before, `{names[2]} skipped at {at}`)
				s.run(4)
				t.ok(not s.isPlaying())
			end
		end
	end)

	t.test("a new state, or the server ending it, gives everything back", function()
		local s = setup(2)
		s.show(NIGHTS[4])
		s.run(3)
		s.round:SetAttribute("State", "Assault")
		s.run(1)
		t.eq(s.look(), s.before)
		s = setup(2)
		s.show(NIGHTS[2])
		s.run(3)
		s.round:SetAttribute("DayFilm", "")
		s.run(1)
		t.eq(s.look(), s.before)
	end)

	t.test("a morning can take over from a night that is still on", function()
		local s = setup(2)
		s.show(NIGHTS[1])
		s.run(3)
		s.show({ "Dawn2", "Calm1" })
		s.run(2)
		t.ok(s.isPlaying())
		t.eq(s.sounds[#s.sounds], "Dawn2")
		s.run(7)
		t.eq(s.look(), s.before)
		t.eq(table.concat(s.problems, "\n"), "")
	end)

	t.test("reduced motion: the camera only cuts", function()
		for _, names in { NIGHTS[1], NIGHTS[4], { "Dawn5", "News5" }, { "Dawn3", "DeadPOWER" } } do
			local s = setup(2, true)
			s.show(names)
			s.run(0.3)
			local places, count, seconds = {}, 0, 0
			for _, name in names do
				seconds += s.Cues.PICTURES[name].seconds
			end
			for _ = 1, math.floor(seconds * 4) - 2 do
				local at = tostring(s.camera.CFrame)
				count += if places[at] then 0 else 1
				places[at] = true
				s.run(0.25)
			end
			t.eq(count, #names, names[2])
			t.eq(table.concat(s.problems, "\n"), "")
		end
	end)

	t.test("the title is up in the morning, and a late player joins the shot that is on", function()
		local s = setup(1)
		s.show({ "Dawn2", "Calm3" }, 3.5)
		s.run(1)
		t.eq(table.concat(s.sounds, " "), "Calm3")
		s = setup(1)
		s.show({ "Dawn2", "Calm3" })
		s.run(1)
		local line = s.me.PlayerGui.StoryScene:FindFirstChild("Headline")
		t.eq(line.Text, "DAY 2")
		t.eq(line.TextTransparency, 0)
		s.run(3)
		t.eq(line.Text, "")
	end)

	t.test("a picture that breaks is its words on black, and the next one still plays", function()
		local s = setup(1)
		s.world.load("src/client/Scenes/DaysIn").Wall = function()
			error("broken")
		end
		s.show(NIGHTS[1])
		s.run(1)
		t.eq(s.black(), 0)
		s.run(3)
		t.eq(s.black(), 1)
		s.run(4)
		t.eq(s.look(), s.before)
	end)
end
