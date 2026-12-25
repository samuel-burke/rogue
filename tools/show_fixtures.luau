--!nocheck
-- What Fixtures.luau hangs before the props with doors, and a keyboard, as boxes in a
-- file, for a look without Studio (tools/show_fixtures.py draws them in Blender).
--   lune run tools/show_fixtures out.json

local fs = require("@lune/fs")
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")
local Pretend = require("../tests_pure/support/roblox")
local Vector3, CFrame = roblox.Vector3, roblox.CFrame

local out = {}
for _, name in { "Freezer", "Container", "RadioHut", "Cupboard" } do
	for _, isOpen in { false, true } do
		local world = Pretend.new(".")
		local prop = world.new("Model", name .. "Prop")
		-- Turned, so the model scripts' own axes come out: the front to +Z.
		prop:SetAttribute("At", CFrame.Angles(0, math.pi, 0))
		local body = world.new("Part", "Body")
		body.Size, body.CFrame, body.Color = Vector3.one, CFrame.new(), roblox.Color3.fromRGB(112, 62, 44)
		body.Parent = prop
		prop.Parent = world.services.Workspace
		coroutine.wrap(world.load("src/server/Fixtures").build)()
		world.run(0.2)
		local parts = {}
		for _, p in world.services.Workspace:GetDescendants() do
			if p:IsA("BasePart") and p ~= body and p.Transparency ~= 1 and p.Name:find("Decor") then
				local at = p.CFrame
				if isOpen and p.Parent.Name == "SwitchProp" then
					local hinge, turn = p.Parent:GetAttribute("Hinge"), p.Parent:GetAttribute("Turn")
					at = hinge * CFrame.Angles(turn.X, turn.Y, turn.Z) * hinge:ToObjectSpace(at)
				end
				table.insert(parts, { name = p.Name, size = { p.Size.X, p.Size.Y, p.Size.Z }, at = { at:GetComponents() }, color = { p.Color.R, p.Color.G, p.Color.B } })
			end
		end
		out[name .. (if isOpen then "Open" else "Shut")] = parts
	end
end
fs.writeFile(process.args[1], serde.encode("json", out))
