--!strict
-- What EON takes stays off. A system that was in its hands when a round ended,
-- or that a lost round cost, is dead: no light over it, no screens, machines
-- stopped (client/Lights, Screens and Machines read the round's "Broken").
-- Somebody has to stand at it and start it by hand, and the hall hears them.

local Config = require(game:GetService("ReplicatedStorage").Shared.Config)

local HOLD_SECONDS = 6
local REACH = 9

local Outage = {}

local restored = Instance.new("BindableEvent")
-- (name, player) once a system has been started again.
Outage.Restored = restored.Event

local prompts: { [string]: ProximityPrompt } = {}
local points: { [string]: BasePart } = {}
local down: { [string]: boolean } = {}
local closed: { [string]: boolean } = {}

local function refresh()
	for name, prompt in prompts do
		prompt.Enabled = down[name] == true and not closed[name]
	end
end

function Outage.build(room: Instance)
	local folder = Instance.new("Folder")
	folder.Name = "Outages"
	for _, info in Config.Stations do
		local base = CFrame.new(info.position.X, 0, info.position.Z) * CFrame.Angles(0, info.turn, 0)
		local point = Instance.new("Part")
		point.Name = info.name
		point.Anchored = true
		point.CanCollide = false
		point.CanQuery = false
		point.CanTouch = false
		point.Transparency = 1
		point.Size = Vector3.one
		point.CFrame = base * CFrame.new(-2.6, 3.4, 1.6)
		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = "Restart"
		prompt.Style = Enum.ProximityPromptStyle.Custom
		prompt.ActionText = "Start it by hand"
		prompt.ObjectText = `{info.name} IS DEAD`
		prompt.HoldDuration = HOLD_SECONDS
		prompt.MaxActivationDistance = REACH
		prompt.RequiresLineOfSight = false
		prompt.Enabled = false
		prompt.PromptButtonHoldBegan:Connect(function(player: Player)
			point:SetAttribute("StartedBy", player.UserId)
		end)
		prompt.PromptButtonHoldEnded:Connect(function()
			point:SetAttribute("StartedBy", nil)
		end)
		prompt.Triggered:Connect(function(player: Player)
			local character = player.Character
			local root = character and character:FindFirstChild("HumanoidRootPart")
			if down[info.name] and root and root:IsA("BasePart") and (root.Position - point.Position).Magnitude < REACH + 4 then
				restored:Fire(info.name, player)
			end
		end)
		prompt.Parent = point
		point.Parent = folder
		prompts[info.name], points[info.name] = prompt, point
	end
	folder.Parent = room
end

-- The systems that are down now.
function Outage.set(names: { string })
	table.clear(down)
	for _, name in names do
		down[name] = true
	end
	refresh()
end

-- While a console has a live alarm, its own prompt comes first.
function Outage.setBusy(names: { [string]: boolean })
	local isChanged = false
	for name in prompts do
		if (names[name] == true) ~= (closed[name] == true) then
			isChanged = true
		end
	end
	if isChanged then
		closed = table.clone(names)
		refresh()
	end
end

function Outage.list(): { { name: string, at: Vector3 } }
	local list = {}
	for name in down do
		if not closed[name] then
			table.insert(list, { name = name, at = points[name].Position })
		end
	end
	return list
end

return Outage
