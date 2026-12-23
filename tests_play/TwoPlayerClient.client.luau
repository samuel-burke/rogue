-- Test build only. Does what the server's two-player test asks.
local LogService = game:GetService("LogService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StudioTestService = game:GetService("StudioTestService")

local ask = ReplicatedStorage:WaitForChild("TwoPlayerTest", 20) :: RemoteFunction?
if not ask then
	return
end
ask.OnClientInvoke = function(what: string, name: string?, ...: any): any
	if what == "Fire" then
		(ReplicatedStorage:WaitForChild("Round"):WaitForChild(name :: string) :: RemoteEvent):FireServer(...)
	elseif what == "Exit" then
		(workspace:WaitForChild("Car"):WaitForChild("Remote") :: RemoteEvent):FireServer("Exit")
	elseif what == "Move" then
		local character = Players.LocalPlayer.Character
		if character then
			character:PivotTo(... :: CFrame)
		end
	elseif what == "Problems" then
		local found = {}
		for _, entry in LogService:GetLogHistory() do
			if entry.messageType == Enum.MessageType.MessageError and not string.find(entry.message, "TexturePack") then
				table.insert(found, entry.message)
			end
		end
		return found
	elseif what == "Leave" then
		task.delay(0.5, function()
			StudioTestService:LeaveTest()
		end)
	end
	return true
end
