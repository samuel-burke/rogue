--!nocheck
-- Somebody who knows which box a plug is in and gets it out without a scratch
-- (src/server/PlugBoxes.luau), for tests that are about what comes after. How each lock is
-- really beaten is in plugs.spec.luau.
--
--   Puller.watch(world)      before Nest.luau is loaded
--   Puller.pull(world, nest, frame, player, plug)

local roblox = require("@lune/roblox")
local CFrame = roblox.CFrame

local Puller = {}
local last = {}

function Puller.watch(world)
	local PlugBoxes = world.load("src/server/PlugBoxes")
	local build = PlugBoxes.build
	PlugBoxes.build = function(options)
		last[world] = build(options)
		return last[world]
	end
end

function Puller.boxes(world)
	return last[world]
end

function Puller.promptOf(nest, words)
	for _, item in nest:GetDescendants() do
		if item.ClassName == "ProximityPrompt" and item.ObjectText == words then
			return item
		end
	end
	return nil
end

-- The number of the box it is in. It is put into one if it is in none now.
function Puller.find(world, plug)
	local hide = last[world].hide
	local spare = nil
	for index, box in hide and hide.boxes or {} do
		if box.isShut and box.plug == plug then
			return index
		elseif box.isShut and not box.isDead and not box.plug then
			spare = index
		end
	end
	if spare then
		hide.boxes[spare].plug = plug
	end
	return spare
end

function Puller.press(prompt, player)
	if prompt and prompt.Enabled then
		prompt.Triggered:Fire(player)
		return true
	end
	return false
end

-- True once it is out. False if it cannot be had now.
function Puller.pull(world, nest, frame, player, plug)
	local function isOut()
		local list = nest:GetAttribute("Pulled")
		return type(list) == "string" and string.find(list, plug, 1, true) ~= nil
	end
	world.run(0.05)
	local boxes = last[world]
	if isOut() or not boxes or not boxes.goesOn then
		return false
	end
	-- Gone already, or locked for now.
	if nest:GetAttribute("Locked") == plug or not table.find(boxes.now.plugs, plug) then
		return false
	end
	local index = Puller.find(world, plug)
	local stand = index and boxes.stands[index]
	if not stand then
		return false
	end
	player.Character:PivotTo(stand.frame * CFrame.new(0, 3, -5))
	world.run(0.05)
	if not Puller.press(stand.prompt, player) or not boxes.fight then
		return false
	end
	-- EON gives up the lock in the end, whoever stands there. Now is the end.
	boxes.fight.clock = 1000
	world.run(0.1)
	Puller.press(stand.take, player)
	world.run(0.05)
	return isOut()
end

return Puller
