--!strict
-- Characters come with AnimationConstraints for joints now, and Roblox switches all of them off
-- when somebody dies, whatever BreakJointsOnDeath says. What was left without them fell through
-- the ground (Samuel, Dec 26: "the player falls through the map"). The server keeps them on, and
-- so does every client, which draws the fall with them (client/Fallen.luau).
--
--   HoldTogether.keep(character, humanoid)     once, any time before or after they die

local HoldTogether = {}

local kept: { [Instance]: boolean } = setmetatable({}, { __mode = "k" }) :: any

function HoldTogether.keep(character: Instance, humanoid: Humanoid)
	local function look(item: Instance)
		if kept[item] or not item:IsA("AnimationConstraint") then
			return
		end
		kept[item] = true
		local joint: any = item
		local function mend()
			if humanoid.Health <= 0 and not joint.Enabled then
				joint.Enabled = true
			end
		end
		joint:GetPropertyChangedSignal("Enabled"):Connect(mend)
		mend()
	end
	for _, item in character:GetDescendants() do
		look(item)
	end
	if not kept[character] then
		kept[character] = true
		character.DescendantAdded:Connect(look) -- they are dressed later
	end
end

return HoldTogether
