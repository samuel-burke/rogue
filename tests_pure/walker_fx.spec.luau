--!nocheck
-- The walker's body from Blender, and what flies off it.
local Pretend = require("./support/roblox")

return function(t)
	t.test("both kinds are whole: every bone has its meshes, one lit visor, no gun on the ones without", function()
		local world = Pretend.new(".")
		world.useMachine()
		rawget(world.services.Workspace, "_").props.BulkMoveTo = function() end
		world.addPlayer("Me", 1)
		local Figures = world.load("src/client/Scenes/Figures")
		for _, isOurs in { false, true } do
			for _, isArmed in { false, true } do
				local figure = Figures.machine({ folder = world.new("Folder", "F") }, { isOurs = isOurs, isArmed = isArmed })
				local seen, lit = {}, 0
				for index, bit in figure.bits do
					seen[figure.bones[bit.bone].name] = true
					lit += if figure.parts[index].Name == "Slit" then 1 else 0
				end
				for _, bone in figure.bones do
					t.eq(seen[bone.name] == true, bone.name ~= "Turret" or isArmed, bone.name)
				end
				t.eq(lit, 1)
			end
		end
	end)

	t.test("the visor stutters and then holds, the gun kicks and is back where it was", function()
		local Fx = Pretend.new(".").load("src/client/WalkerFx")
		t.eq(Fx.visor(true, 2), 0)
		t.eq(Fx.visor(false, 2), 1)
		for _, isOut in { true, false } do
			local changes, last = 0, nil
			for since = 0, 0.85, 1 / 60 do
				local now = Fx.visor(isOut, since)
				changes += if last and now ~= last then 1 else 0
				last = now
			end
			t.ok(changes >= 2, `{changes} times`)
		end
		t.ok(Fx.kick(0.04).Position.Z > 0.3)
		t.ok(Fx.kick(0.35).Position.Magnitude < 0.001)
		t.ok(Fx.kick(0).Position.Magnitude < 0.001)
	end)
end
