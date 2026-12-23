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
	elseif what == "Turn" then
		-- Prompts only work on screen.
		local index = ... :: number
		local wheels = {}
		for _, model in workspace:GetDescendants() do
			if model.Name == "FloodWheel" then
				table.insert(wheels, model:FindFirstChildWhichIsA("ProximityPrompt", true))
			end
		end
		table.sort(wheels, function(a, b)
			return a.Parent.Position.Z < b.Parent.Position.Z
		end)
		local prompt = wheels[index]
		if not prompt then
			return false
		end
		local at = prompt.Parent.Position
		local camera = workspace.CurrentCamera
		camera.CameraType = Enum.CameraType.Scriptable
		camera.CFrame = CFrame.lookAt(at + Vector3.new(1, 2, if at.Z < 9 then 8 else -8), at)
		task.spawn(function()
			task.wait(0.6)
			prompt:InputHoldBegin()
			task.wait(7.5)
			prompt:InputHoldEnd()
			camera.CameraType = Enum.CameraType.Custom
		end)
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
