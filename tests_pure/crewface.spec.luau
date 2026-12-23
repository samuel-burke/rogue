--!nocheck
-- The crew's faces (server/CrewFace): serious, on the head, and with nothing left
-- of the big eyes and the smile they replace.

local fs = require("@lune/fs")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")
local Pretend = require("./support/roblox")

return function(t)
	local Face = Pretend.new(".").load("src/server/CrewFace")
	local people = {}
	for _, mesh in serde.decode("json", fs.readFile("src/server/Models/People.model.json")).Children do
		people[mesh.Name] = mesh.Properties
	end

	t.test("it replaces meshes that are in the set", function()
		for layer in Face.REPLACES do
			t.ok(people["Head_" .. layer], layer)
		end
	end)

	t.test("everything sits on the front of the head and nothing floats", function()
		local skin = people.Head_Skin
		local front = skin.CFrame.CFrame.position[3] - skin.Size[3] / 2
		for slot = 1, 12 do
			for _, piece in Face.pieces(slot) do
				local near = piece.at.Position.Z - piece.size.Z / 2
				local far = piece.at.Position.Z + piece.size.Z / 2
				t.ok(near < front and far > front, `{slot} {piece.name} is not on the skin`)
				t.ok(front - near < 0.08, `{slot} {piece.name} sticks out`)
				t.ok(math.abs(piece.at.Position.X) + piece.size.X / 2 < 0.4, `{slot} {piece.name} is round the side`)
			end
		end
	end)

	t.test("small level eyes, brows down to the nose, a straight mouth", function()
		for slot = 1, 6 do
			local mouths = 0
			for _, piece in Face.pieces(slot) do
				local _, _, turn = piece.at:ToOrientation()
				if piece.name == "Eye" then
					t.ok(piece.size.Y < 0.284 / 3, "a third of what it was")
				elseif piece.name == "Mouth" then
					mouths += 1
					t.eq(turn, 0, "level")
				elseif piece.name == "Brow" then
					t.ok(turn * math.sign(piece.at.Position.X) > 0, "the inner end is lower")
				end
			end
			t.eq(mouths, 1)
		end
	end)

	t.test("every piece has a colour", function()
		local skin, hair = roblox.Color3.fromRGB(200, 150, 120), roblox.Color3.fromRGB(50, 40, 30)
		for _, piece in Face.pieces(1) do
			t.ok(Face.color(piece.tone, 1, skin, hair), piece.name)
		end
	end)
end
