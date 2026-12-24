--!strict
-- Moves what server/Fixtures.luau made to be clicked on: a door on its hinge, a drawer,
-- a breaker. `On` is all the server says. Everybody sees and hears it.
--
-- What is clicked on is what the dot in the middle of the screen is on, or the pointer
-- when there is one, or a thumb. A ClickDetector missed clicks while the mouse is held in
-- the middle (Dec 24), so this looks for itself.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Gunplay = require(ReplicatedStorage.Shared.Gunplay)

local Foley = require(script.Parent.Foley)

local Fixtures = {}

type Moving = { hinge: CFrame, turn: Vector3, slide: Vector3, seconds: number, parts: { { part: BasePart, rest: CFrame } }, was: number, share: number, goal: number }
local moving: { [Model]: Moving } = {}
local loop: RBXScriptConnection? = nil

local function pose(it: Moving)
	local share = it.share
	share = share * share * (3 - 2 * share)
	local function at(way: number): CFrame
		return it.hinge * CFrame.new(it.slide * way) * CFrame.Angles(it.turn.X * way, it.turn.Y * way, it.turn.Z * way)
	end
	-- One that was built switched on goes the same way, the other way round.
	local now = at(if it.was == 1 then 1 - share else share)
	for _, entry in it.parts do
		entry.part.CFrame = now * entry.rest
	end
end

local function step(dt: number)
	for model, it in moving do
		local by = dt / it.seconds
		it.share = if it.goal > it.share then math.min(it.share + by, it.goal) else math.max(it.share - by, it.goal)
		pose(it)
		if it.share == it.goal then
			moving[model] = nil
		end
	end
	if next(moving) == nil and loop then
		loop:Disconnect()
		loop = nil
	end
end

local known: { [Model]: Moving } = {}

local function watch(item: Instance)
	local model = item :: Model
	if known[model] then
		return -- it fell over and stands again (Breakables.luau)
	end
	local was = if model:GetAttribute("Was") then 1 else 0
	local hinge = model:GetAttribute("Hinge") :: CFrame
	local it: Moving = {
		hinge = hinge,
		turn = model:GetAttribute("Turn") :: Vector3,
		slide = model:GetAttribute("Slide") :: Vector3,
		seconds = model:GetAttribute("Seconds") :: number,
		parts = {},
		was = was,
		share = was,
		goal = was,
	}
	for _, p in model:GetChildren() do
		if p:IsA("BasePart") and not p:GetAttribute("Stays") then
			table.insert(it.parts, { part = p, rest = hinge:ToObjectSpace(p.CFrame) })
		end
	end
	known[model] = it
	-- Somebody who comes in later finds it the way it is.
	if model:GetAttribute("On") ~= (was == 1) then
		it.share, it.goal = 1 - was, 1 - was
		pose(it)
	end
	model:GetAttributeChangedSignal("On"):Connect(function()
		local isOn = model:GetAttribute("On") == true
		it.goal = if isOn then 1 else 0
		moving[model] = it
		Foley.at(model:GetAttribute(if isOn then "OnSound" else "OffSound") :: string, hinge.Position)
		if not loop then
			loop = RunService.Heartbeat:Connect(step)
		end
	end)
end

local ARM = 11 -- studs from the body to what is touched

local function press(x: number, y: number)
	local player = Players.LocalPlayer
	local character = player.Character
	local root = character and character.PrimaryPart
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local camera = Workspace.CurrentCamera
	local inHand = player:GetAttribute("InHand")
	if not camera or not root or not humanoid or humanoid.Health <= 0 or humanoid.SeatPart or player:GetAttribute("InScene") then
		return
	end
	if type(inHand) == "string" and Gunplay.GUNS[inHand] then
		return -- that click was a shot
	end
	local params = RaycastParams.new()
	params.FilterDescendantsInstances = { character }
	local ray = camera:ViewportPointToRay(x, y)
	local hit = Workspace:Raycast(ray.Origin, ray.Direction * 40, params)
	local model = hit and hit.Instance.Parent
	if not hit or not model or not CollectionService:HasTag(model, "Fixture") or (hit.Position - root.Position).Magnitude > ARM then
		return
	end
	local remote = ReplicatedStorage:FindFirstChild("Fixture")
	if remote and remote:IsA("RemoteEvent") then
		remote:FireServer(model)
	end
end

function Fixtures.start()
	UserInputService.InputBegan:Connect(function(input: InputObject, isTaken: boolean)
		if isTaken or input.UserInputType ~= Enum.UserInputType.MouseButton1 then
			return
		end
		local camera = Workspace.CurrentCamera
		if UserInputService.MouseBehavior == Enum.MouseBehavior.LockCenter and camera then
			press(camera.ViewportSize.X / 2, camera.ViewportSize.Y / 2)
		else
			local at = UserInputService:GetMouseLocation()
			press(at.X, at.Y)
		end
	end)
	UserInputService.TouchTapInWorld:Connect(function(at: Vector2, isTaken: boolean)
		if not isTaken then
			local inset = game:GetService("GuiService"):GetGuiInset()
			press(at.X + inset.X, at.Y + inset.Y)
		end
	end)
	for _, item in CollectionService:GetTagged("Fixture") do
		watch(item)
	end
	CollectionService:GetInstanceAddedSignal("Fixture"):Connect(function(item)
		task.defer(watch, item) -- once its parts are there
	end)
end

return Fixtures
