--!strict
-- What the computer on the middle table works out in the country: old sirens, a shutter at
-- each end of the mill bridge and the tunnel, and street lamps that stand there already.
-- Where they are is in shared/WatchRules.luau, client/WatchFx.luau moves and lights them.
--
-- Shared: Workspace.Outside.WatchFixtures, a folder for each of WatchRules.SITES by its id,
-- with the attribute On.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local MapPlan = require(ReplicatedStorage.Shared.MapPlan)
local WatchRules = require(ReplicatedStorage.Shared.WatchRules)
local Kit = require(script.Parent.DecorKit)

export type Fixtures = { set: (id: string, isOn: boolean, isDown: boolean) -> () }

local RUST, STEEL, DRUM = Color3.fromRGB(116, 92, 70), Color3.fromRGB(84, 88, 90), Color3.fromRGB(70, 74, 72)

local WatchFixtures = {}

-- Two horns back to back on a post, and the motor between them.
local function siren(parent: Instance, site: WatchRules.Site)
	local at = Vector3.new(site.x, site.y, site.z)
	local foot = site.foot or 0
	if foot == 0 then
		foot = MapPlan.TOP
	end
	Kit.metal(Kit.solid(Kit.rod(parent, "SirenPost", Vector3.new(site.x, foot, site.z), at, 0.5, STEEL)))
	Kit.metal(Kit.rod(parent, "SirenMotor", at - Vector3.xAxis * 1.1, at + Vector3.xAxis * 1.1, 1.1, DRUM))
	for side = -1, 1, 2 do
		for index, wide in { 1.3, 1.9, 2.5 } do
			local from = at + Vector3.xAxis * side * (0.8 + index * 0.5)
			Kit.metal(Kit.rod(parent, "SirenHorn", from, from + Vector3.xAxis * side * 0.5, wide, RUST))
		end
	end
end

-- Only what holds it, and an unseen wall for as long as it is down.
local function shutter(parent: Instance, site: WatchRules.Site): Part
	local wide, high = WatchRules.opening(site)
	Kit.metal(Kit.box(parent, "ShutterDrum", site.x, high, site.z, 2.2, 2.3, wide, DRUM))
	for side = -1, 1, 2 do
		Kit.metal(Kit.box(parent, "ShutterRail", site.x, high / 2, site.z + side * (wide / 2 - 0.3), 0.9, high, 0.5, STEEL))
	end
	local wall = Kit.box(parent, "ShutterWall", site.x, high / 2, site.z, 1, high, wide, STEEL)
	wall.Transparency = 1
	wall.CanCollide = false
	return wall
end

function WatchFixtures.build(): Fixtures
	local all = Instance.new("Folder")
	all.Name = "WatchFixtures"
	local walls: { [string]: Part } = {}
	for _, site in WatchRules.SITES do
		local folder = Instance.new("Folder")
		folder.Name = site.id
		if site.kind == "Horn" then
			siren(folder, site)
		elseif site.kind == "Gate" then
			walls[site.id] = shutter(folder, site)
		end
		folder.Parent = all
	end
	all.Parent = Workspace:FindFirstChild("Outside") or Workspace
	return {
		set = function(id: string, isOn: boolean, isDown: boolean)
			local folder, wall = all:FindFirstChild(id), walls[id]
			if folder and (folder:GetAttribute("On") == true) ~= isOn then
				folder:SetAttribute("On", if isOn then true else nil)
			end
			if wall and wall.CanCollide ~= isDown then
				wall.CanCollide = isDown
			end
		end,
	}
end

return WatchFixtures
