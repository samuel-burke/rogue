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
local serde = require("@lune/serde")
local roblox = require("@lune/roblox")

local EVENTS = {}
for _, name in {
	"Activated", "InputBegan", "InputEnded", "InputChanged", "MouseButton1Down", "MouseButton1Up", "MouseEnter", "MouseLeave",
	"Triggered", "OnServerEvent", "OnClientEvent", "PlayerRemoving", "PlayerAdded", "Heartbeat", "RenderStepped", "Stepped", "PreSimulation",
	"Ended", "Event", "CharacterRemoving", "CharacterAdded", "SelectionGained", "SelectionLost", "Changed", "ChildAdded",
	"Destroying", "Completed", "DescendantAdded", "PromptButtonHoldBegan", "PromptButtonHoldEnded", "Died", "Pressed",
} do
	EVENTS[name] = true
end

-- What a new one starts with, where the code relies on it.
local DEFAULTS = {
	Part = { AssemblyLinearVelocity = roblox.Vector3.zero, AssemblyAngularVelocity = roblox.Vector3.zero },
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
		error("Wait on a signal is not pretended")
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

local function newWorld(root: string)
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
		elseif METHODS[key] then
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
		elseif key == "AbsolutePosition" then
			return roblox.Vector2.new(0, 0)
		elseif key == "Position" and own.props.CFrame then
			return own.props.CFrame.Position
		end
		return nil
	end
	function meta.__newindex(inst, key, value)
		local own = rawget(inst, "_")
		if key == "Parent" then
			local old = own.parent
			if old then
				local list = raw(old).children
				table.remove(list, table.find(list, inst))
			end
			own.parent = value
			if value then
				table.insert(raw(value).children, inst)
			end
			return
		end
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
			or class == "PVInstance" and (own == "Part" or own == "MeshPart" or own == "Model")
			or (class == "BasePart" and (own == "Part" or own == "MeshPart" or own == "WedgePart"))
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
		end
	end
	function METHODS:GetAttribute(name)
		return raw(self).attrs[name]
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
	function METHODS:FireServer(...)
		self.OnServerEvent:Fire(world.localPlayer, ...)
	end
	function METHODS:FireClient(_, ...)
		self.OnClientEvent:Fire(...)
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
	function METHODS:SetNetworkOwner() end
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
		raw(self).points = points
	end
	function METHODS:GetControlPoints()
		return raw(self).points or {}
	end

	-- SERVICES -----------------------------------------------------------------
	local services = {}
	world.services = services
	for _, name in { "Players", "ReplicatedStorage", "RunService", "Workspace", "GuiService", "UserInputService", "SoundService", "ServerScriptService", "CollectionService" } do
		services[name] = new(name, name)
	end
	local function method(service, name, fn)
		raw(service).props[name] = fn
	end
	method(services.RunService, "IsStudio", function()
		return world.isStudio
	end)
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
	method(services.UserInputService, "IsKeyDown", function()
		return false
	end)
	method(services.UserInputService, "IsGamepadButtonDown", function()
		return false
	end)
	-- Things with a tag, and a signal for new ones (world.tag).
	local tagSignals = {}
	method(services.CollectionService, "GetInstanceAddedSignal", function(_, tag)
		tagSignals[tag] = tagSignals[tag] or newSignal(world)
		return tagSignals[tag]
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
	}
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
		local character = new("Model", "Character")
		local human = new("Humanoid", "Humanoid")
		human.Health = 100
		human.Parent = character
		local body = new("Part", "HumanoidRootPart")
		body.Position = roblox.Vector3.new(0, 3, 0)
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
				return scriptAt(`{path}/{name}`)
			end
		end
		return world.places[`{path}/{key}`] or scriptAt(`{path}/{key}`)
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
				local state = math.floor(seed or 12345) % 2147483646 + 1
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
		TweenInfo = { new = function(...)
			return { ... }
		end },
	}
	for _, name in { "Vector3", "Vector2", "CFrame", "Color3", "UDim", "UDim2", "Enum", "NumberRange", "NumberSequence", "NumberSequenceKeypoint", "ColorSequence", "ColorSequenceKeypoint", "PhysicalProperties", "Font", "Rect" } do
		env[name] = roblox[name]
	end
	local function readPath(path)
		for _, try in { `{path}.luau`, `{path}/init.luau` } do
			if fs.isFile(`{root}/{try}`) then
				return try
			end
		end
		return error(`no module at {path}`)
	end
	function world.load(path)
		if world.stubs[path] then
			return world.stubs[path]
		elseif loaded[path] then
			return loaded[path]
		end
		local file = readPath(path)
		local own = table.clone(env)
		own.script = scriptAt(path)
		own.require = function(what)
			if type(what) == "string" then
				local folder = string.gsub(path, "/[^/]+$", "")
				return world.load(`{folder}/{string.gsub(what, "^%./", "")}`)
			end
			return world.load(rawget(what, "_path"))
		end
		local made = luau.load(fs.readFile(`{root}/{file}`), { debugName = file, environment = own })()
		loaded[path] = made
		return made
	end
	return world
end

return { new = newWorld }
