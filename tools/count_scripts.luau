-- Scripts and bytes per service of a built place, to compare with Studio before a publish:
--   lune run tools/count_scripts.luau   (the file it reads is named below)
local fs, roblox = require("@lune/fs"), require("@lune/roblox")
local g = roblox.deserializePlace(fs.readFile("build/v62.rbxl"))
for _, n in { "ReplicatedStorage", "ServerScriptService", "StarterPlayer", "ReplicatedFirst", "ServerStorage" } do
	local c, b = 0, 0
	for _, d in g:GetService(n):GetDescendants() do
		if d:IsA("LuaSourceContainer") then c += 1 b += #d.Source end
	end
	print(n, c, b)
end
