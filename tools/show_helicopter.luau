--!nocheck
-- The helicopter as the game builds it out of parts (client/HeliFigure.luau), in a file
-- for a look without Studio (tools/show_helicopter.py draws it in Blender).
--   lune run tools/show_helicopter out.json

local fs = require("@lune/fs")
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")
local Pretend = require("../tests_pure/support/roblox")
local CFrame, Vector3 = roblox.CFrame, roblox.Vector3

local world = Pretend.new(".")
rawget(world.services.Workspace, "_").props.BulkMoveTo = function(_, parts, places)
	for index, part in parts do
		part.CFrame = places[index]
	end
end
world.addPlayer("Me", 1)
local HeliFigure = world.load("src/client/HeliFigure")
local figure = HeliFigure.new(world.new("Folder", "F"))
print("parts", #figure.parts)
HeliFigure.put(figure, CFrame.identity, {
	Lamp = CFrame.lookAt(Vector3.zero, Vector3.new(0, -1, -0.9)),
	Cannon = CFrame.Angles(math.rad(-12), 0, 0),
})
local parts = {}
for index, p in figure.parts do
	parts[index] = {
		size = { p.Size.X, p.Size.Y, p.Size.Z },
		at = { p.CFrame:GetComponents() },
		color = { p.Color.R, p.Color.G, p.Color.B },
		material = p.Material.Name,
		clear = p.Transparency or 0,
		shape = if p.ClassName == "WedgePart" then "Wedge" elseif p.Shape then p.Shape.Name else "Block",
	}
end
fs.writeFile(process.args[1], serde.encode("json", parts))
