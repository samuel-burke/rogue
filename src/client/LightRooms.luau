--!strict
-- Puts out the lights of the base that nobody at this camera can see (which those are is in
-- shared/LightRooms.luau), and lights them again on the way in. Only what is fixed to the
-- ground. It is done with how far they reach: whether they are on, how bright and in what
-- colour stays with whoever looks after them, on the server too.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Rooms = require(ReplicatedStorage.Shared.LightRooms)

local LOOK_EVERY = 0.2
local DARK = 0.02
local JUMP = 10 -- studs in one frame: a cut in a film
local ROOTS = { "CommandRoom", "Outside", "SiloField", "LaunchSite", "PowerPlant", "CommsTower", "Range", "Doors", "WallSwitches", "Sorties" }

type Lamp = { at: Vector3, room: Rooms.Room, reach: number, isOut: boolean }

local LightRooms = {}
local lamps: { [Instance]: Lamp } = {}

local function add(item: Instance)
	if not item:IsA("Light") or lamps[item] then
		return
	end
	local holder = item.Parent
	local at: Vector3? = nil
	if holder and holder:IsA("BasePart") and holder.Anchored then
		at = holder.Position
	elseif holder and holder:IsA("Attachment") then
		local part = holder.Parent
		at = if part and part:IsA("BasePart") and part.Anchored then holder.WorldPosition else nil
	end
	-- The roof's are looked after in Lights.luau.
	if at and holder and holder.Name ~= "RoofLamp" then
		lamps[item] = { at = at, room = Rooms.of(at), reach = (item :: any).Range, isOut = false }
	end
end

function LightRooms.look(eye: Vector3)
	for item, lamp in lamps do
		if not item.Parent then
			lamps[item] = nil
			continue
		end
		local light = item :: any
		if light.Range > 0 then
			lamp.reach = light.Range -- somebody may have changed it
		end
		-- One that is turned all the way down still costs what it covers.
		local isOut = light.Brightness < DARK or not Rooms.isSeen(lamp.room, lamp.at, lamp.reach, eye)
		if isOut and light.Range > 0 then
			light.Range = 0
		elseif lamp.isOut and not isOut then
			light.Range = lamp.reach
		end
		lamp.isOut = isOut
	end
end

function LightRooms.start()
	for _, name in ROOTS do
		local root = Workspace:FindFirstChild(name)
		if root then
			for _, item in root:GetDescendants() do
				add(item)
			end
			root.DescendantAdded:Connect(function(item: Instance)
				if item:IsA("Light") then
					task.defer(add, item)
				end
			end)
		end
	end
	local lookedAt, last = 0, Vector3.zero
	RunService.RenderStepped:Connect(function()
		local camera = Workspace.CurrentCamera
		local clock = os.clock()
		if camera then
			local eye = camera.CFrame.Position
			if clock - lookedAt > LOOK_EVERY or (eye - last).Magnitude > JUMP then
				lookedAt = clock
				LightRooms.look(eye)
			end
			last = eye
		end
	end)
end

return LightRooms
