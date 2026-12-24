--!nocheck
-- Somebody who wins the fight for a plug (src/server/PlugFights.luau) without a
-- scratch, for tests that are about what comes after. They keep out of the light and
-- know the live cable. What hits them does nothing.

local roblox = require("@lune/roblox")
local serde = require("@lune/serde")
local CFrame = roblox.CFrame
local X = { HANDS = 4.1, EYES = 0, VOICE = -4.1 }

local Puller = {}

function Puller.promptOf(nest, words)
	for _, item in nest:GetDescendants() do
		if item.ClassName == "ProximityPrompt" and item.ObjectText == words then
			return item
		end
	end
	return nil
end

-- True once it is out. False if it cannot be pulled now, or not in 60 seconds.
function Puller.pull(world, nest, frame, player, plug)
	local human = player.Character.Humanoid
	local hurt = human.TakeDamage
	local function go(x, z)
		player.Character:PivotTo(frame * CFrame.new(x, 3, z))
	end
	go(X[plug], -5)
	world.run(0.05)
	local prompt = Puller.promptOf(nest, plug)
	if not prompt or not prompt.Enabled then
		return false
	end
	human.TakeDamage = function() end
	local function isOut()
		local list = nest:GetAttribute("Pulled")
		return type(list) == "string" and string.find(list, plug, 1, true) ~= nil
	end
	local at, held = 0, nil
	while at < 60 and nest.Parent and not isOut() do
		if plug == "EYES" then
			local text = nest:GetAttribute("Light")
			local mood = if text and text ~= "" then serde.decode("json", text).mood else ""
			if mood == "Look" then
				go(6, -8)
			elseif mood == "Stare" then
				go(-6, -8)
			else
				go(0, -10.9)
			end
		elseif plug == "VOICE" then
			for _, item in nest:GetChildren() do
				if item:GetAttribute("Cable") == "Voice" then
					local spot = frame:PointToObjectSpace(item.Position)
					go(spot.X, spot.Z + 3)
					prompt = Puller.promptOf(nest, `CABLE {item:GetAttribute("Number")}`)
				end
			end
		end
		if not prompt.Enabled then
			held = nil
		elseif held ~= prompt then
			held = prompt
			prompt.PromptButtonHoldBegan:Fire(player)
		end
		world.run(0.1)
		at += 0.1
	end
	prompt.PromptButtonHoldEnded:Fire(player)
	human.TakeDamage = hurt
	return isOut()
end

return Puller
