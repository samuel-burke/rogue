--!nocheck
-- Just enough of a pretend Roblox to run the game's own modules under Lune:
-- the strike server (crisis.spec.luau), and the mini game panels, for tests and
-- for the review board's pictures (tools/preview). It is not Roblox. Physics,
-- layout engines and sound are not here, so what passes here still has to be
-- played in Studio.
--
-- Time is pretend too: nothing moves until `world.run(seconds)`.

local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local serde = require("@lune/serde")
local roblox = require("@lune/roblox")

local EVENTS = {}
for _, name in {
	"Activated", "InputBegan", "InputEnded", "InputChanged", "MouseButton1Down", "MouseButton1Up", "MouseEnter", "MouseLeave",
	"Triggered", "PromptTriggered", "TeleportInitFailed", "PromptShown", "PromptHidden", "OnServerEvent", "OnClientEvent", "PlayerRemoving", "PlayerAdded", "Heartbeat", "RenderStepped", "Stepped", "PreSimulation",
	"Ended", "Event", "CharacterRemoving", "CharacterAdded", "SelectionGained", "SelectionLost", "Changed", "ChildAdded",
	"AttributeChanged", "FocusLost", "WindowFocusReleased", "WindowFocused", "Destroying", "Completed", "DescendantAdded", "DescendantRemoving", "PromptShown", "PromptButtonHoldBegan", "PromptButtonHoldEnded", "Died", "HealthChanged", "Pressed", "Released", "TouchTapInWorld", "TextBoxFocused", "TextBoxFocusReleased",
} do
	EVENTS[name] = true
end

-- What a new one starts with, where the code relies on it.
local DEFAULTS = {
	Part = { Transparency = 0, Shape = roblox.Enum.PartType.Block, CFrame = roblox.CFrame.identity, AssemblyLinearVelocity = roblox.Vector3.zero, AssemblyAngularVelocity = roblox.Vector3.zero },
	Frame = { Visible = true, Rotation = 0, ZIndex = 1, BackgroundTransparency = 0 },
	TextLabel = { Visible = true, Rotation = 0, ZIndex = 1, BackgroundTransparency = 0, TextTransparency = 0, Text = "" },
	TextButton = { Visible = true, Rotation = 0, ZIndex = 1, BackgroundTransparency = 0, TextTransparency = 0, Text = "" },
	UIStroke = { Transparency = 0, Thickness = 1, Enabled = true },
	-- Every sound is there at once, and is three minutes long.
	AudioPlayer = { IsReady = true, IsPlaying = false, TimeLength = 180, TimePosition = 0, Volume = 1, PlaybackSpeed = 1, PlaybackRegion = roblox.NumberRange.new(0, 60000), LoopRegion = roblox.NumberRange.new(0, 60000) },
	AudioTextToSpeech = { IsLoaded = false, IsPlaying = false, TimeLength = 2 },
	AudioFader = { Volume = 1 },
}

local function newSignal(world)
	local links = {}
	local signal = {}
	function signal:Connect(fn)
		local link = { Connected = true }
		function link:Disconnect()
			link.Connected = false
			links[link] = nil
		end
		links[link] = fn
		return link
	end
	function signal:Once(fn)
		local link
		link = signal:Connect(function(...)
			link:Disconnect()
			fn(...)
		end)
		return link
	end
	function signal:Wait()
		local thread = coroutine.running()
		local link
		link = signal:Connect(function(...)
			link:Disconnect()
			world.spawn(thread, ...)
		end)
		return coroutine.yield()
	end
	function signal:Fire(...)
		local copy = {}
		for link, fn in links do
			table.insert(copy, { link, fn })
		end
		for _, pair in copy do
			if pair[1].Connected then
				world.spawn(pair[2], ...)
			end
		end
	end
	return signal
end

local sources: { [string]: string } = {} -- files that were read, for every world

local function newWorld(root: string)
	-- `world.seed`, set before a module is loaded, is for a Random.new() with none.
	local world = { clock = 1000, queue = {}, isStudio = true }

	-- TIME ---------------------------------------------------------------------
	local nextId = 0
	local function push(at, thread, ...)
		nextId += 1
		table.insert(world.queue, { at = at, id = nextId, thread = thread, args = table.pack(...) })
	end
	local function resume(thread, ...)
		local ok, message = coroutine.resume(thread, ...)
		if not ok then
			error(`{message}\n{debug.traceback(thread)}`, 0)
		end
	end
	function world.spawn(fn, ...)
		local thread = if type(fn) == "thread" then fn else coroutine.create(fn)
		resume(thread, ...)
		return thread
	end
	local task_ = {
		spawn = world.spawn,
		defer = function(fn, ...)
			push(world.clock, coroutine.create(fn), ...)
		end,
		delay = function(seconds, fn, ...)
			push(world.clock + (seconds or 0), coroutine.create(fn), ...)
		end,
		wait = function(seconds)
			local from = world.clock
			push(from + math.max(seconds or 0, 1 / 60), coroutine.running())
			coroutine.yield()
			return world.clock - from
		end,
		cancel = function() end,
	}
	world.delay = task_.delay
	-- Moves time on, a frame at a time, with everything that falls due.
	function world.run(seconds, frame)
		local dt = frame or 1 / 60
		local stopAt = world.clock + seconds - 1e-9
		while world.clock < stopAt do
			world.clock += dt
			while true do
				local best
				for index, item in world.queue do
					if item.at <= world.clock and (not best or item.at < world.queue[best].at
						or (item.at == world.queue[best].at and item.id < world.queue[best].id)) then
						best = index
					end
				end
				if not best then
					break
				end
				local item = table.remove(world.queue, best)
				resume(item.thread, table.unpack(item.args, 1, item.args.n))
			end
			world.services.RunService.RenderStepped:Fire(dt)
			world.services.RunService.Heartbeat:Fire(dt)
		end
	end

	-- INSTANCES ----------------------------------------------------------------
	local METHODS = {}
	world.methods = METHODS -- for a test that needs one more
	local meta = {}
	local function raw(inst)
		return rawget(inst, "_")
	end
	local function changed(inst, name)
		local own = raw(inst)
		local signal = own.changed[name]
		if signal then
			signal:Fire()
		end
	end
	function meta.__index(inst, key)
		local own = rawget(inst, "_")
		if type(own.props[key]) == "function" then
			return own.props[key] -- a test's own takes the place of the usual one
		elseif METHODS[key] and not (key == "Sit" and own.props[key] ~= nil) then -- a humanoid's Sit is no method
			return METHODS[key]
		elseif key == "Parent" then
			return own.parent
		elseif own.props[key] ~= nil then
			return own.props[key]
		elseif EVENTS[key] then
			own.signals[key] = own.signals[key] or newSignal(world)
			return own.signals[key]
		end
		for _, child in own.children do
			if child.Name == key then
				return child
			end
		end
		if key == "AbsoluteSize" then
			local size = own.props.Size
			return roblox.Vector2.new(if size then size.X.Offset else 0, if size then size.Y.Offset else 0)
		elseif key == "TextBounds" then
			-- About right for the game's font.
			return roblox.Vector2.new(#(own.props.Text or "") * (own.props.TextSize or 14) * 0.55, own.props.TextSize or 14)
		elseif key == "AbsolutePosition" then
			return roblox.Vector2.new(0, 0)
		elseif key == "Position" and own.props.CFrame then
			return own.props.CFrame.Position
		end
		return nil
	end
	-- A player's screens hear of what is put on them. Nothing else here does.
	local function tellGui(inst, parent, name)
		local at = parent
		while at and raw(at).props.ClassName ~= "PlayerGui" do
			at = raw(at).parent
		end
		local signal = at and raw(at).signals[name]
		if signal then
			signal:Fire(inst)
			for _, item in inst:GetDescendants() do
				signal:Fire(item)
			end
		end
	end
	function meta.__newindex(inst, key, value)
		local own = rawget(inst, "_")
		if key == "Parent" then
			local old = own.parent
			tellGui(inst, old, "DescendantRemoving")
			if old then
				local list = raw(old).children
				table.remove(list, table.find(list, inst))
			end
			own.parent = value
			if value then
				table.insert(raw(value).children, inst)
			end
			tellGui(inst, value, "DescendantAdded")
			return
		end
		-- Studio stops a script that sets this (Dec 24).
		assert(key ~= "Transparency" or own.props.ClassName ~= "Path2D", "a script cannot write Path2D.Transparency")
		if own.props[key] ~= value then
			own.props[key] = value
			changed(inst, key)
		end
	end
	function meta.__tostring(inst)
		return inst.Name
	end
	local function new(class, name)
		local inst = setmetatable({ _ = { props = { Name = name or class, ClassName = class }, children = {}, attrs = {}, signals = {}, changed = {}, tags = {} } }, meta)
		for key, value in DEFAULTS[class] or {} do
			raw(inst).props[key] = value
		end
		return inst
	end
	world.new = new

	function METHODS:IsA(class)
		local own = raw(self).props.ClassName
		return own == class
			or class == "PVInstance" and (own == "Part" or own == "MeshPart" or own == "WedgePart" or own == "CornerWedgePart" or own == "TrussPart" or own == "Model")
			or (class == "BasePart" and (own == "Part" or own == "MeshPart" or own == "WedgePart" or own == "CornerWedgePart" or own == "TrussPart"))
			or (class == "Light" and (own == "PointLight" or own == "SpotLight" or own == "SurfaceLight"))
			or (class == "GuiObject" and (own == "Frame" or own == "TextLabel" or own == "TextButton"))
	end
	function METHODS:FindFirstChild(name, isDeep)
		for _, child in if isDeep then self:GetDescendants() else raw(self).children do
			if child.Name == name then
				return child
			end
		end
		return nil
	end
	function METHODS:FindFirstChildOfClass(class)
		for _, child in raw(self).children do
			if child.ClassName == class then
				return child
			end
		end
		return nil
	end
	function METHODS:FindFirstChildWhichIsA(class, isDeep)
		for _, child in if isDeep then self:GetDescendants() else raw(self).children do
			if child:IsA(class) then
				return child
			end
		end
		return nil
	end
	function METHODS:WaitForChild(name)
		-- As the real one does, where a whole game is played (support/server.luau).
		while world.isPatient and not METHODS.FindFirstChild(self, name) do
			task_.wait(0.1)
		end
		return METHODS.FindFirstChild(self, name) or error(`no child {name} in {self.Name}`)
	end
	function METHODS:GetChildren()
		return table.clone(raw(self).children)
	end
	function METHODS:GetDescendants()
		local list = {}
		local function walk(inst)
			for _, child in raw(inst).children do
				table.insert(list, child)
				walk(child)
			end
		end
		walk(self)
		return list
	end
	function METHODS:IsDescendantOf(other)
		local at = raw(self).parent
		while at do
			if at == other then
				return true
			end
			at = raw(at).parent
		end
		return false
	end
	-- With what is in it, and its attributes, but not its place or its links.
	function METHODS:Clone()
		local own = raw(self)
		local copy = new(own.props.ClassName)
		raw(copy).props = table.clone(own.props)
		raw(copy).attrs = table.clone(own.attrs)
		for _, child in own.children do
			child:Clone().Parent = copy
		end
		return copy
	end
	function METHODS:Destroy()
		for _, child in table.clone(raw(self).children) do
			child:Destroy()
		end
		self.Parent = nil
	end
	function METHODS:SetAttribute(name, value)
		local own = raw(self)
		if own.attrs[name] ~= value then
			own.attrs[name] = value
			changed(self, "@" .. name)
			if own.signals.AttributeChanged then
				own.signals.AttributeChanged:Fire(name)
			end
		end
	end
	function METHODS:GetAttribute(name)
		return raw(self).attrs[name]
	end
	function METHODS:GetAttributes()
		return table.clone(raw(self).attrs)
	end
	function METHODS:GetTags()
		local list = {}
		for tag in raw(self).tags do
			table.insert(list, tag)
		end
		return list
	end
	local function signalFor(self, name)
		local own = raw(self)
		own.changed[name] = own.changed[name] or newSignal(world)
		return own.changed[name]
	end
	function METHODS:GetAttributeChangedSignal(name)
		return signalFor(self, "@" .. name)
	end
	function METHODS:GetPropertyChangedSignal(name)
		return signalFor(self, name)
	end
	function METHODS:AddTag(tag)
		raw(self).tags[tag] = true
	end
	function METHODS:RemoveTag(tag)
		raw(self).tags[tag] = nil
	end
	function METHODS:HasTag(tag)
		return raw(self).tags[tag] == true
	end
	-- The box round every part of a model, along the world's axes.
	function METHODS:GetExtentsSize()
		local low, high = nil, nil
		for _, p in self:GetDescendants() do
			if p:IsA("BasePart") and p.Size and p.CFrame then
				local at, size = p.CFrame, p.Size
				local x, y, z = at.RightVector * size.X / 2, at.UpVector * size.Y / 2, at.LookVector * size.Z / 2
				local half = roblox.Vector3.new(math.abs(x.X) + math.abs(y.X) + math.abs(z.X), math.abs(x.Y) + math.abs(y.Y) + math.abs(z.Y), math.abs(x.Z) + math.abs(y.Z) + math.abs(z.Z))
				local a, b = at.Position - half, at.Position + half
				low = if low then roblox.Vector3.new(math.min(low.X, a.X), math.min(low.Y, a.Y), math.min(low.Z, a.Z)) else a
				high = if high then roblox.Vector3.new(math.max(high.X, b.X), math.max(high.Y, b.Y), math.max(high.Z, b.Z)) else b
			end
		end
		return if low then high - low else roblox.Vector3.zero
	end
	-- A part's place. A model's is its first part's.
	function METHODS:GetPivot()
		if self.CFrame then
			return self.CFrame
		end
		for _, child in self:GetDescendants() do
			if child.CFrame then
				return child.CFrame
			end
		end
		return roblox.CFrame.new(0, 0, 0)
	end
	function METHODS:PivotTo(goal)
		local change = goal * self:GetPivot():Inverse()
		if self.CFrame then
			self.CFrame = change * self.CFrame
		end
		for _, child in self:GetDescendants() do
			if child.CFrame then
				child.CFrame = change * child.CFrame
			end
		end
	end
	function METHODS:FireServer(...)
		self.OnServerEvent:Fire(world.localPlayer, ...)
	end
	-- To one player. Everyone's screens are the one pretend client here, so what was
	-- sent to whom is also kept in `world.toClients`.
	world.toClients = {}
	function METHODS:FireClient(player, ...)
		table.insert(world.toClients, { player = player, args = { ... } })
		self.OnClientEvent:Fire(...)
	end
	-- A question to one player's screen: the test answers it (world.answer).
	function METHODS:InvokeClient(player, ...)
		return world.answer(player, ...)
	end
	function METHODS:Sit(human)
		self.Occupant, human.SeatPart, human.Sit = human, self, true
	end
	function METHODS:Fire(...)
		self.Event:Fire(...)
	end
	-- Sound players.
	function METHODS:Play()
		self.IsPlaying = true
	end
	function METHODS:Stop()
		self.IsPlaying = false
	end
	function METHODS:Pause()
		self.IsPlaying = false
	end
	function METHODS:LoadAsync()
		self.IsLoaded = true
	end
	-- What only shows, or only moves things, in the real one.
	function METHODS:Emit() end
	function METHODS:SetNetworkOwner(player)
		raw(self).owner = player
	end
	function METHODS:GetNetworkOwner()
		return raw(self).owner
	end
	function METHODS:CanSetNetworkOwnership()
		return true
	end
	function METHODS:FireAllClients() end
	function METHODS:ClearAllChildren()
		for _, child in self:GetChildren() do
			child:Destroy()
		end
	end
	function METHODS:GetBoundingBox()
		return self:GetPivot(), roblox.Vector3.new(1, 1, 1)
	end
	function METHODS:ScaleTo() end
	function METHODS:SetControlPoints(points)
		assert(#points <= 100, "Path2D:SetControlPoints() only supports 100 control points.")
		raw(self).points = points
	end
	function METHODS:GetControlPoints()
		return raw(self).points or {}
	end

	-- SERVICES -----------------------------------------------------------------
	local services = {}
	world.services = services
	-- ROGUE_WIDE=1 runs any of the tests on the wide map (Config.WideMap).
	local isWide = process.env.ROGUE_WIDE == "1"
	for _, name in { "Players", "ReplicatedStorage", "RunService", "Workspace", "GuiService", "UserInputService", "SoundService", "ServerScriptService", "CollectionService", "ProximityPromptService", "Debris", "PathfindingService" } do
		services[name] = new(name, name)
	end
	local function method(service, name, fn)
		raw(service).props[name] = fn
	end
	method(services.Debris, "AddItem", function() end)
	services.ContentProvider = { PreloadAsync = function() end }
	-- No ways in here: whoever asks goes straight (client/Guide.luau).
	method(services.PathfindingService, "CreatePath", function()
		return {
			Status = roblox.Enum.PathStatus.NoPath,
			ComputeAsync = function() end,
			GetWaypoints = function()
				return {}
			end,
		}
	end)
	if isWide then
		services.Workspace:SetAttribute("WideMap", true)
	end
	method(services.RunService, "IsStudio", function()
		return world.isStudio
	end)
	method(services.RunService, "BindToRenderStep", function(_, _, _, fn)
		services.RunService.RenderStepped:Connect(fn)
	end)
	method(services.RunService, "UnbindFromRenderStep", function() end)
	method(services.Workspace, "GetServerTimeNow", function()
		return world.clock
	end)
	-- There is a floor at zero and nothing else: a ray down lands on it.
	local ground = new("Part", "Ground")
	ground.Anchored = true
	method(services.Workspace, "Raycast", function(_, from, way)
		if way.Y >= 0 or from.Y < 0 or from.Y + way.Y > 0 then
			return nil
		end
		return { Instance = ground, Position = from + way * (from.Y / -way.Y), Distance = way.Magnitude * (from.Y / -way.Y) }
	end)
	-- Nothing stands in the way, unless a test says so.
	method(services.Workspace, "GetPartBoundsInBox", function()
		return {}
	end)
	method(services.UserInputService, "IsKeyDown", function()
		return false
	end)
	method(services.UserInputService, "IsGamepadButtonDown", function()
		return false
	end)
	method(services.UserInputService, "GetMouseLocation", function()
		return roblox.Vector2.new(640, 360)
	end)
	method(services.UserInputService, "GetMouseDelta", function()
		return roblox.Vector2.new(0, 0)
	end)
	method(services.UserInputService, "GetFocusedTextBox", function()
		return nil
	end)
	-- Things with a tag, and a signal for new ones (world.tag).
	local tagSignals = {}
	method(services.CollectionService, "GetInstanceAddedSignal", function(_, tag)
		tagSignals[tag] = tagSignals[tag] or newSignal(world)
		return tagSignals[tag]
	end)
	method(services.CollectionService, "GetInstanceRemovedSignal", function(_, tag)
		tagSignals["-" .. tag] = tagSignals["-" .. tag] or newSignal(world)
		return tagSignals["-" .. tag]
	end)
	method(services.CollectionService, "GetTagged", function()
		return {}
	end)
	function world.tag(inst, tag)
		inst:AddTag(tag)
		if tagSignals[tag] then
			tagSignals[tag]:Fire(inst)
		end
	end
	services.GuiService.ReducedMotionEnabled = false
	world.players = {}
	method(services.Players, "GetPlayers", function()
		return table.clone(world.players)
	end)
	method(services.Players, "GetPlayerFromCharacter", function(_, character)
		for _, player in world.players do
			if player.Character == character then
				return player
			end
		end
		return nil
	end)
	method(services.Players, "GetPlayerByUserId", function(_, id)
		for _, player in world.players do
			if player.UserId == id then
				return player
			end
		end
		return nil
	end)
	services.PhysicsService = { IsCollisionGroupRegistered = function() return false end, RegisterCollisionGroup = function() end, CollisionGroupSetCollidable = function() end }
	services.HttpService = {
		JSONEncode = function(_, value)
			-- Roblox writes an empty table as a list.
			return if type(value) == "table" and next(value) == nil then "[]" else serde.encode("json", value)
		end,
		JSONDecode = function(_, text)
			return serde.decode("json", text)
		end,
	}
	-- A tween is over at once: what matters here is where it ends.
	services.StarterGui = {
		SetCoreGuiEnabled = function() end,
		GetCore = function()
			return false
		end,
	}
	services.TextChatService = new("TextChatService")
	for _, name in { "ChatWindowConfiguration", "ChatInputBarConfiguration", "BubbleChatConfiguration" } do
		new(name).Parent = services.TextChatService
	end
	services.TweenService = {
		Create = function(_, target, _, goals)
			return {
				Play = function()
					for key, value in goals do
						target[key] = value
					end
				end,
				Cancel = function() end,
				Completed = newSignal(world),
			}
		end,
	}
	function world.addPlayer(name, id)
		local player = new("Player", name)
		player.UserId = id
		rawget(player, "_").props.GetNetworkPing = function()
			return 0.05
		end
		local character = new("Model", "Character")
		local human = new("Humanoid", "Humanoid")
		human.Health = 100
		rawget(human, "_").props.TakeDamage = function(self, amount)
			self.Health = math.max(0, self.Health - amount)
		end
		human.Parent = character
		local body = new("Part", "HumanoidRootPart")
		body.Position = roblox.Vector3.new(0, 3, 0)
		body.Size = roblox.Vector3.new(2, 2, 1)
		human.HipHeight = 2
		body.Parent = character
		player.Character = character
		new("PlayerGui", "PlayerGui").Parent = player
		player.Parent = services.Players
		table.insert(world.players, player)
		return player
	end

	-- MODULES ------------------------------------------------------------------
	-- A stand-in for each script, by its place in src, so script.Parent.X works.
	local loaded = {}
	world.stubs = {}
	-- What stands beside the scripts and is not one, by its place in src: a folder
	-- of models, for a test that needs it.
	world.places = {}
	-- Instances that stand where a script or a model file would, by path.
	world.files = {}
	local scriptMeta = {}
	local function scriptAt(path)
		return setmetatable({ _path = path }, scriptMeta)
	end
	function scriptMeta.__index(ref, key)
		local path = rawget(ref, "_path")
		if key == "Parent" then
			return scriptAt((string.gsub(path, "/[^/]+$", "")))
		elseif key == "WaitForChild" or key == "FindFirstChild" then
			return function(_, name)
				local file = world.files[`{path}/{name}`]
				-- A model that no test asked for has not been uploaded either.
				if not file and key == "FindFirstChild" and string.find(path, "/Models$") then
					return nil
				end
				return file or scriptAt(`{path}/{name}`)
			end
		end
		return world.places[`{path}/{key}`] or world.files[`{path}/{key}`] or scriptAt(`{path}/{key}`)
	end
	-- Reads one of src/server/Models: the real meshes, with their sizes and places.
	-- ROGUE_MODELS names a folder with other ones (tools/make_models.py --pretend).
	function world.useModels(name)
		local function make(item)
			local inst = new(item.ClassName, item.Name)
			for key, value in item.Properties or {} do
				if key == "CFrame" then
					local at, turn = value.CFrame.position, value.CFrame.orientation
					inst.CFrame = roblox.CFrame.new(
						at[1], at[2], at[3],
						turn[1][1], turn[1][2], turn[1][3],
						turn[2][1], turn[2][2], turn[2][3],
						turn[3][1], turn[3][2], turn[3][3]
					)
				elseif key == "Size" then
					inst.Size = roblox.Vector3.new(value[1], value[2], value[3])
				elseif key == "Color" then
					inst.Color = roblox.Color3.new(value[1], value[2], value[3])
				elseif key == "Material" then
					inst.Material = roblox.Enum.Material[value]
				elseif type(value) ~= "table" then
					inst[key] = value
				end
			end
			for key, value in item.attributes or {} do
				if type(value) ~= "table" then
					inst:SetAttribute(key, value)
					continue
				end
				local at = value.Vector3
				inst:SetAttribute(key, if at then roblox.Vector3.new(at[1], at[2], at[3]) else value.Float64)
			end
			for _, child in item.Children or {} do
				make(child).Parent = inst
			end
			return inst
		end
		local path = `src/server/Models/{name}`
		local folder = make(serde.decode("json", fs.readFile(if process.env.ROGUE_MODELS then `{process.env.ROGUE_MODELS}/{name}.model.json` else `{root}/{path}.model.json`)))
		folder.Name = name
		world.files[path] = folder
	end
	-- The walking machine, where the server leaves it for the client.
	function world.useMachine()
		world.useModels("Machine")
		world.files["src/server/Models/Machine"].Name = "MachineModel"
		world.files["src/server/Models/Machine"].Parent = services.ReplicatedStorage
	end
	raw(services.ReplicatedStorage).props.Shared = scriptAt("src/shared")

	local env = {
		task = task_,
		typeof = function(value)
			return if type(value) == "table" and getmetatable(value) == meta then "Instance" else typeof(value)
		end,
		game = {
			GetService = function(_, name)
				return services[name] or error(`no pretend {name}`)
			end,
			BindToClose = function() end,
			IsLoaded = function()
				return world.isLoaded == nil or world.isLoaded()
			end,
			PrivateServerId = "",
			PrivateServerOwnerId = 0,
			PlaceId = 0,
			GameId = 0,
			JobId = "",
		},
		Instance = {
			new = function(class, parent)
				local inst = new(class)
				inst.Parent = parent
				return inst
			end,
		},
		Random = {
			new = function(seed)
				local state = math.floor(seed or world.seed or 12345) % 2147483646 + 1
				local random = {}
				function random:NextNumber(low, high)
					state = (state * 48271) % 2147483647
					local part = (state - 1) / 2147483646
					return (low or 0) + part * ((high or 1) - (low or 0))
				end
				function random:NextInteger(low, high)
					return low + math.floor(random:NextNumber() * (high - low + 1))
				end
				function random:Shuffle(list)
					for index = #list, 2, -1 do
						local other = random:NextInteger(1, index)
						list[index], list[other] = list[other], list[index]
					end
				end
				return random
			end,
		},
		os = setmetatable({
			clock = function()
				return world.clock
			end,
		}, { __index = os }),
		Path2DControlPoint = { new = function(position)
			return { Position = position }
		end },
		RaycastParams = { new = function()
			return {}
		end },
		OverlapParams = { new = function()
			return {}
		end },
		TweenInfo = { new = function(...)
			return { ... }
		end },
	}
	-- Two that Lune does not know yet.
	local newer = {
		PlayerPresence = { Connected = "Connected", Disconnected = "Disconnected" },
		TeleportResult = { Success = "Success", Failure = "Failure", GameEnded = "GameEnded", Flooded = "Flooded" },
	}
	env.Enum = setmetatable({}, {
		__index = function(_, name)
			return newer[name] or roblox.Enum[name]
		end,
	})
	for _, name in { "Vector3", "Vector2", "CFrame", "Color3", "BrickColor", "UDim", "UDim2", "NumberRange", "NumberSequence", "NumberSequenceKeypoint", "ColorSequence", "ColorSequenceKeypoint", "PhysicalProperties", "Font", "Rect" } do
		env[name] = roblox[name]
	end
	local function readPath(path)
		-- What was read before first: to look on the disk stops a coroutine of ours for
		-- good, and that kept half the screens from ever starting (server.luau).
		for _, try in { `{path}.luau`, `{path}/init.luau` } do
			if sources[`{root}/{try}`] then
				return try
			end
		end
		for _, try in { `{path}.luau`, `{path}/init.luau` } do
			local file = `{root}/{try}`
			if sources[file] then
				return try
			elseif fs.isFile(file) then
				sources[file] = fs.readFile(file)
				return try
			end
		end
		return error(`no module at {path}`)
	end
	-- Reads all there is, so that a script which waits can load modules too: Lune
	-- cannot read a file inside a coroutine of ours.
	function world.preload(folder)
		for _, name in fs.readDir(`{root}/{folder}`) do
			local path = `{folder}/{name}`
			if fs.isDir(`{root}/{path}`) then
				world.preload(path)
			elseif string.match(name, "%.luau$") then
				sources[`{root}/{path}`] = sources[`{root}/{path}`] or fs.readFile(`{root}/{path}`)
			end
		end
	end
	function world.load(path)
		if world.stubs[path] then
			return world.stubs[path]
		elseif loaded[path] then
			return loaded[path]
		end
		local file = readPath(path)
		local own = table.clone(env)
		-- An init script is its folder.
		own.script = scriptAt((string.gsub(path, "/init%.%a+$", "")))
		own.require = function(what)
			if type(what) == "string" then
				local folder = string.gsub(path, "/[^/]+$", "")
				return world.load(`{folder}/{string.gsub(what, "^%./", "")}`)
			end
			return world.load(rawget(what, "_path"))
		end
		local made = luau.load(sources[`{root}/{file}`], { debugName = file, environment = own })()
		loaded[path] = made
		return made
	end
	return world
end

return { new = newWorld }
