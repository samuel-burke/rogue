--!nocheck
-- EON's walking machine and ours (Scenes/Figures.luau), as parts in a file, for a look
-- without Studio (tools/show_machine.py draws them in Blender). Prints the part counts.
--   lune run tools/show_machine out.json

local fs = require("@lune/fs")
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")
local Pretend = require("../tests_pure/support/roblox")
local CFrame = roblox.CFrame

local world = Pretend.new(".")
rawget(world.services.Workspace, "_").props.BulkMoveTo = function(_, parts, places)
	for index, part in parts do
		part.CFrame = places[index]
	end
end
world.addPlayer("Me", 1)
world.useMachine()
local Figures = world.load("src/client/Scenes/Figures")

local FELL = CFrame.new(0, 1.2, 0) * CFrame.Angles(math.rad(86), 0, 0) -- as Walkers.luau lays one down
local poses = {
	Stand = Figures.stand(0),
	Walk1 = Figures.walk(0, 1, 0.34),
	Walk2 = Figures.walk(0.35, 1, 0.34),
	Walk3 = Figures.walk(0.7, 1, 0.34),
	PryIn = Figures.pry(0),
	PryPull = Figures.pry(1.2),
	BlowUp = Figures.blow(1, 0),
	BlowDown = Figures.blow(1, 1),
	Hang = Figures.hang(0, 1),
	Slump = Figures.slump(),
	Sit = Figures.sit(0, 0),
	SitTurn = Figures.sit(0, -1.12),
	Cheer = Figures.cheer(0.3, 1, 1),
	Fell = Figures.sprawl(0),
}
-- The same, with its gun on somebody off to one side and below.
local aim = Figures.stand(0)
aim.joints.Turret = CFrame.lookAt(roblox.Vector3.zero, roblox.Vector3.new(-6, -3, -10))
poses.Aim = aim

local out = {}
for who, look in {
	Enemy = { isOurs = false, isArmed = true },
	EnemyBare = { isOurs = false, isArmed = false },
	Ours = { isOurs = true, isArmed = true },
	OursBare = { isOurs = true, isArmed = false },
} do
	local figure = Figures.machine({ folder = world.new("Folder", "F") }, look)
	print(who, #figure.parts)
	for name, pose in poses do
		Figures.put(figure, if name == "Fell" then FELL else CFrame.new(), pose)
		local parts = {}
		for index, p in figure.parts do
			parts[index] = {
				name = p.Name,
				size = { p.Size.X, p.Size.Y, p.Size.Z },
				at = { p.CFrame:GetComponents() },
				color = { p.Color.R, p.Color.G, p.Color.B },
				material = p.Material.Name,
				shape = if p.Shape then p.Shape.Name else "Block",
			}
		end
		out[who .. name] = parts
	end
end
fs.writeFile(process.args[1], serde.encode("json", out))
