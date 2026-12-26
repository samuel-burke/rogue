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
	elseif what == "Drive" then
		-- Along the town road and round again, as fast as `...` says, for `name` seconds.
		local speed, seconds = ... :: number, tonumber(name) or 10
		local car = workspace:WaitForChild("Car") :: Model
		local chassis = car:WaitForChild("Chassis") :: BasePart
		task.spawn(function()
			local ends = os.clock() + seconds
			while os.clock() < ends do
				if chassis.Position.X < -200 then
					car:PivotTo(car:GetPivot() + Vector3.new(160, 0, 0))
				end
				chassis.AssemblyLinearVelocity = Vector3.new(-speed, chassis.AssemblyLinearVelocity.Y, (73 - chassis.Position.Z) * 2)
				chassis.AssemblyAngularVelocity = Vector3.zero
				task.wait()
			end
		end)
	elseif what == "Hold" then
		-- A prompt, from close by and in sight of it.
		local prompt = ... :: ProximityPrompt
		local holder = prompt.Parent :: any
		local at = if holder:IsA("Attachment") then holder.WorldPosition else holder.Position
		local camera = workspace.CurrentCamera
		camera.CameraType = Enum.CameraType.Scriptable
		local root = (Players.LocalPlayer.Character :: Model):WaitForChild("HumanoidRootPart") :: BasePart
		camera.CFrame = CFrame.lookAt(root.Position + Vector3.new(0, 2, 0), at)
		task.wait(0.4)
		prompt:InputHoldBegin()
		task.wait(prompt.HoldDuration + 0.4)
		prompt:InputHoldEnd()
		camera.CameraType = Enum.CameraType.Custom
	elseif what == "Panel" then
		-- How many pieces of the RELAY board are marked as EON's on this screen.
		local gui = Players.LocalPlayer:WaitForChild("PlayerGui"):FindFirstChild("CrisisPanel")
		local list = {}
		for _, item in if gui then gui:GetDescendants() else {} do
			local edge = if item:IsA("TextButton") and string.match(item.Name, "^Piece%d+$") then item:FindFirstChildOfClass("UIStroke") else nil
			if edge and edge.Thickness == 5 then
				table.insert(list, tonumber(string.match(item.Name, "%d+")))
			end
		end
		return list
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
	elseif what == "Open" then
		-- The panel at a console, by its own prompt, which only works on screen.
		local marker = workspace:WaitForChild("CommandRoom"):WaitForChild("Consoles"):WaitForChild(name :: string) :: BasePart
		local prompt = marker:WaitForChild("CrisisPrompt") :: ProximityPrompt
		local camera = workspace.CurrentCamera
		for _ = 1, 5 do
			if Players.LocalPlayer:GetAttribute("InPanel") then
				break
			end
			camera.CameraType = Enum.CameraType.Scriptable
			camera.CFrame = CFrame.lookAt(marker.Position + Vector3.new(1, 2, 8), marker.Position)
			task.wait(0.4)
			prompt:InputHoldBegin()
			task.wait(0.1)
			prompt:InputHoldEnd()
			task.wait(0.1)
		end
		camera.CameraType = Enum.CameraType.Custom
		return Players.LocalPlayer:GetAttribute("InPanel") == true
	elseif what == "Closed" then
		local giveUp = os.clock() + 3
		while Players.LocalPlayer:GetAttribute("InPanel") and os.clock() < giveUp do
			task.wait(0.05)
		end
		return Players.LocalPlayer:GetAttribute("InPanel") == nil
	elseif what == "Sees" then
		-- Do these words come up on the open panel?
		local giveUp = os.clock() + 2
		repeat
			local gui = Players.LocalPlayer:WaitForChild("PlayerGui"):FindFirstChild("CrisisPanel")
			for _, item in if gui then gui:GetDescendants() else {} do
				if (item:IsA("TextLabel") or item:IsA("TextButton")) and item.Text == name then
					local at: Instance? = item
					while at and at:IsA("GuiObject") and at.Visible do
						at = at.Parent
					end
					if at == gui then
						return true
					end
				end
			end
			task.wait(0.05)
		until os.clock() > giveUp
		return false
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
