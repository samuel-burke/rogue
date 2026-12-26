--!nocheck
-- Only in the test place (newparts.project.json). Code that is run in Studio from outside
-- gets modules of its own: `require` there does not give the ones the game is running. This
-- does. In the server's console:
--
--   game.ServerStorage.Bridge:Invoke("Drops", "fell", Vector3.new(0, 0, 60))
--   game.ServerStorage.Bridge:Invoke("shared/DropRules", "CHANCE", 1)     sets a value
local server = game:GetService("ServerScriptService"):WaitForChild("Server")
local shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local bridge = Instance.new("BindableFunction")
bridge.Name = "Bridge"
bridge.OnInvoke = function(name, key, ...)
	local own = string.match(name, "^shared/(.+)")
	local module = require(if own then shared[own] else server[name])
	if type(module[key]) == "function" then
		return module[key](...)
	end
	local value = ...
	if value ~= nil then
		module[key] = value
	end
	return module[key]
end
bridge.Parent = game:GetService("ServerStorage")
