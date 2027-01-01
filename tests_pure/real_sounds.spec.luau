--!nocheck
-- "No generated sounds in the game. All real sound effects." (Samuel, Jan 1). And the
-- music that steps in when the score does not play is licensed too (Sounds.luau).

local fs = require("@lune/fs")
local Pretend = require("./support/roblox")

-- Our own generated files, and what Roblox's library made in a studio (docs/REAL_SOUNDS_LIST.md).
local OUT = {
	"134570844653697", "80074686135425", "122098288275674", "9117726024", "9119413402", "9119414082",
	"9114036693", "9114036717", "9114353539", "9114353374", "9125981410", "9125982245", "9126138210",
	"9126138070", "9125446564", "9118069484", "9125404340", "9125484526", "9125484367", "9125484743",
	"9125484709", "9119661511", "1837831782", "9112777364",
}

return function(t)
	t.test("nothing plays a sound that was generated", function()
		local function look(folder)
			for _, name in fs.readDir(folder) do
				local path = `{folder}/{name}`
				if fs.isDir(path) then
					look(path)
				elseif string.match(name, "%.luau$") and name ~= "SoundLevels.luau" then
					local source = fs.readFile(path)
					for _, id in OUT do
						t.ok(not string.find(source, id, 1, true), `{path} has {id}`)
					end
				end
			end
		end
		look("src")
		look("assets/ten-vehicles")
	end)

	t.test("the backup music plays only while the score does not", function()
		local world = Pretend.new(".")
		world.services.Players.LocalPlayer = world.addPlayer("A", 1)
		local isOn = false
		local changed = world.new("BindableEvent")
		world.stubs["src/client/Soundtrack"] = { isOn = function() return isOn end, near = function() return 0 end, Changed = changed.Event }
		world.stubs["src/client/EonVoice"] = { stop = function() end, say = function() end }
		world.stubs["src/client/Mix"] = {
			listen = function() end,
			bus = function(name) return world.new("AudioFader", name) end,
			allow = function() return true end,
		}
		world.stubs["src/client/Dread"] = { ENABLED = true }
		world.stubs["src/client/Loads"] = { set = function(p, asset) p.Asset = asset end }
		local round = world.new("Folder")
		round:SetAttribute("State", "Quiet")
		round:SetAttribute("EndsAt", 0)
		world.load("src/client/Sounds").start(world.new("Folder"), round)
		world.run(12)
		local players = world.services.SoundService.RogueSounds
		t.ok(players.Watch.IsPlaying and players.Watch.Volume > 0, "nothing in the quiet")
		for state, name in { Assault = "Finale", Launch = "Ascent", Satellite = "Finale" } do
			round:SetAttribute("Phase", 4)
			round:SetAttribute("State", state)
			world.run(3)
			t.ok(players[name].IsPlaying and players[name].Volume > 0, `nothing in {state}`)
			t.eq(players.Watch.Volume, 0)
		end
		isOn = true
		changed.Event:Fire()
		world.run(3)
		for _, name in { "Watch", "Mission", "Finale", "Ascent" } do
			t.eq(players[name].Volume, 0, name)
		end
	end)
end
