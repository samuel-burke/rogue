--!nocheck
-- The six endings (src/client/Scenes/Endings.luau and LastWar.luau), with the lines the server
-- really sends: no shot breaks, for one player and for eight, and after the end,
-- a skip, a death or a new state everything is as it was. What they look like
-- has to be seen in Studio.

local roblox = require("@lune/roblox")
local Theatre = require("./support/theatre")

local FACTS = {
	ShutDown = { result = "Copy" },
	Overrun = { result = "Base" },
	LetYouWin = { result = "Gone" },
	Trapped = { result = "Copy", holder = "P2" },
	Blackout = { result = "Switch" },
	LastWar = { result = "Lost", isLaunched = true },
	-- The same film, with the order it began with.
	LastWarFooled = { result = "Lost", fooled = 2 },
}
local SHOTS = { ShutDown = 6, Overrun = 6, LetYouWin = 5, Trapped = 4, Blackout = 5, LastWar = 8, LastWarFooled = 9 }
local FILMS = { LastWarFooled = "LastWar" } -- where it is not the name

-- A story is drawn at random, and draws again until it fits.
local seed = 7
local RANDOM = {
	NextNumber = function()
		seed = seed * 48271 % 2147483647
		return seed / 2147483647
	end,
}
function RANDOM:NextInteger(low, high)
	return low + math.floor(self:NextNumber() * (high - low + 1))
end
function RANDOM:Shuffle(list)
	for index = #list, 2, -1 do
		local other = self:NextInteger(1, index)
		list[index], list[other] = list[other], list[index]
	end
end

local function setup(name, players, isReduced)
	local s = Theatre.new(players, isReduced)
	local film = FILMS[name] or name
	s.watch(s.world.load(if film == "LastWar" then "src/client/Scenes/LastWar" else "src/client/Scenes/Endings")[film])
	s.start()

	local facts = { losses = 1, fooled = 0 }
	for key, value in FACTS[name] do
		facts[key] = value
	end
	local ending = s.world.load("src/server/Story").new(RANDOM).ending(facts)
	s.id = ending.id
	s.steps = s.world.load("src/shared/ScenePlan").of(film, ending.lines)
	local last = s.steps[#s.steps]
	s.length = last.at + last.seconds
	s.round:SetAttribute("Scene", s.world.services.HttpService:JSONEncode({ number = 1, kind = "Ending", lines = ending.lines, startsAt = s.world.clock }))
	return s
end

return function(t)
	for name, shots in SHOTS do
		for _, players in { 1, 8 } do
			t.test(`{name} plays to its end for {players}, and then all of it is gone`, function()
				local s = setup(name, players)
				t.eq(s.id, FILMS[name] or name)
				t.eq(#s.steps, shots, "every shot is in the plan")
				s.run(0.3)
				t.eq(table.concat(s.problems, "\n"), "")
				t.ok(s.isPlaying(), "the camera is taken")
				for _, step in s.steps do
					s.run(step.seconds)
					t.eq(table.concat(s.problems, "\n"), "", `shot {step.shot}`)
				end
				s.run(1.5)
				t.eq(s.look(), s.before)
				t.ok(not s.isPlaying())
			end)
		end

		t.test(`{name} is all there with reduced motion, and the camera only cuts`, function()
			local s = setup(name, 2, true)
			s.run(0.3)
			local places, count = {}, 0
			for _ = 1, math.floor(s.length * 4) - 2 do
				if not places[tostring(s.camera.CFrame)] then
					places[tostring(s.camera.CFrame)] = true
					count += 1
				end
				s.run(0.25)
			end
			t.eq(table.concat(s.problems, "\n"), "")
			t.eq(count, shots, "one place to a shot")
		end)

		t.test(`{name} gives everything back on a skip, a new state and a death, in any shot`, function()
			local reference = setup(name, 1)
			for index, step in reference.steps do
				-- Each shot is left in one of the three ways.
				local how = ({ "Skip", "State", "Death" })[(index + #name) % 3 + 1]
				local s = setup(name, 2)
				s.run(step.at + math.min(step.seconds / 2, 3) + 0.5)
				if how == "Skip" then
					s.world.services.UserInputService.InputBegan:Fire({ UserInputType = roblox.Enum.UserInputType.Keyboard, KeyCode = roblox.Enum.KeyCode.W })
				elseif how == "State" then
					s.round:SetAttribute("State", "Assault")
				else
					s.me.Character.Humanoid.Died:Fire()
				end
				s.run(1)
				t.eq(s.problems[1], nil)
				t.eq(s.look(), s.before, `{how} in shot {step.shot}`)
			end
		end)
	end

	t.test("the last war: whose order it was, one window, and nothing left lit", function()
		local function find(s, name)
			local list = {}
			for _, item in s.world.services.Workspace:GetDescendants() do
				if item.Name == name then
					table.insert(list, item)
				end
			end
			return list
		end
		for name, shown in { LastWar = 1, LastWarFooled = 2 } do
			local s = setup(name, 2)
			s.run(0.3)
			t.eq(#find(s, "Paper"), shown, "the order lies in the far room, and here if we obeyed it")
			local names = 0
			for _, gui in s.me.PlayerGui:GetChildren() do
				for _, item in if gui.Name == "SceneOrder" then gui:GetDescendants() else {} do
					names += if item.Text == s.me.DisplayName then 1 else 0
				end
			end
			t.eq(names, shown - 1, "it had your name on it")
			local last = s.steps[#s.steps]
			for _, step in s.steps do
				if step.shot == 5 then
					s.run(step.at + 3)
					last = { at = last.at - step.at - 3 }
				end
			end
			for _, item in s.me.PlayerGui.SceneWorld:GetDescendants() do
				local color = item.BackgroundColor3
				t.ok(not color or color.R == color.R, "a colour that is a number")
			end
			s.run(last.at + 2.5)
			local window = find(s, "LitWindow")[1]
			t.eq(window.Material, roblox.Enum.Material.Neon)
			s.run(1.2)
			t.eq(window.Material, roblox.Enum.Material.SmoothPlastic, "the last light")
			t.eq(table.concat(s.problems, "\n"), "")
		end
	end)
end
