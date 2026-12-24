--!nocheck
-- The small things that work and have no use (Comforts.luau, both sides): only while it
-- is quiet, never in the way of an alarm or of something with a use, and where they
-- stand in the built base.

local roblox = require("@lune/roblox")
local Pretend = require("./support/roblox")
local Walker = require("./support/walker")

local V = roblox.Vector3.new
local CF = roblox.CFrame

local function setup()
	local world = Pretend.new(".")
	-- The mugs and chairs counted here are the ones of the base as it is.
	local config = table.clone(Pretend.new(".").load("src/shared/Config"))
	config.BiggerBase = false
	world.stubs["src/shared/Config"] = config
	world.stubs["src/server/Hazards"] = { count = function()
		return world.trouble or 0
	end }
	world.moves = {}
	world.stubs["src/server/Moves"] = { play = function(_, name)
		table.insert(world.moves, name)
	end }
	local room = world.new("Model", "CommandRoom")
	room.Parent = world.services.Workspace
	local round = world.new("Folder", "Round")
	for name, value in { State = "Quiet", Outcome = "", Crises = "[]", Hunt = "", HuntOrder = "" } do
		round:SetAttribute(name, value)
	end
	local s = { world = world, round = round, room = room, players = {} }
	for index = 1, 2 do
		local player = world.addPlayer("P" .. index, index)
		s.players[index] = player
		for name, size in { RightHand = 1, LowerTorso = 2, UpperTorso = 2 } do
			local p = world.new("Part", name)
			p.Size, p.CFrame, p.Parent = V(size, size, 1), CF.new(0, 3, 0), player.Character
		end
		-- Out of the seat when `Sit` goes, as in Roblox.
		local human = player.Character.Humanoid
		human:GetPropertyChangedSignal("Sit"):Connect(function()
			if human.Sit == false and human.SeatPart then
				human.SeatPart.Occupant = nil
				human.SeatPart = nil
			end
		end)
	end
	s.player = s.players[1]
	world.localPlayer = s.player
	world.services.Players.LocalPlayer = s.player
	s.Hands = world.load("src/server/Hands")
	s.Items = world.load("src/server/Items")
	s.Items.build()
	s.Rules = world.load("src/shared/Comforts")
	world.load("src/server/Comforts").build(room, round)
	round.Parent = world.services.ReplicatedStorage

	function s.prompts(kind)
		local list = {}
		for _, item in world.services.Workspace:GetDescendants() do
			if item.Name == "ComfortPrompt" and item:GetAttribute("Comfort") == kind then
				table.insert(list, item)
			end
		end
		return list
	end
	for _, prompt in s.prompts("Chair") do
		prompt.Parent.Sit = function(seat, human)
			human.Sit = true
			seat.Occupant, human.SeatPart = human, seat
		end
	end
	function s.stand(at, player)
		local root = (player or s.player).Character.HumanoidRootPart
		root.CFrame, root.Position = at, at.Position
	end
	-- Walks up to one and uses it.
	function s.use(kind, index, player)
		local prompt = s.prompts(kind)[index or 1]
		local at = prompt.Parent.CFrame.Position
		world.run(0.5)
		s.stand(CF.new(at.X + 2, 3, at.Z), player)
		prompt.Triggered:Fire(player or s.player)
		return prompt
	end
	function s.get(name, player)
		return (player or s.player):GetAttribute(name)
	end
	function s.alarm(isOn)
		round:SetAttribute("Crises", if isOn then '[{"id":1}]' else "[]")
	end
	function s.sip()
		world.run(2.1)
		world.services.ReplicatedStorage.ComfortSip.OnServerEvent:Fire(s.player)
	end
	function s.find(kind)
		s.Items.spawn(kind, CF.new(1, 0, 0))
		s.stand(CF.new(0, 3, 0))
		for _, model in world.services.Workspace.Items:GetChildren() do
			if model.Name == kind and model.PrimaryPart:FindFirstChild("ProximityPrompt") then
				world.run(0.5)
				model.PrimaryPart.ProximityPrompt.Triggered:Fire(s.player)
				return
			end
		end
	end
	return s
end

local function calm()
	local s = setup()
	s.world.run(3)
	return s
end

return function(t)
	-- WHEN -----------------------------------------------------------------------

	t.test("nothing works until it has been quiet for a moment", function()
		local s = setup()
		t.eq(s.round:GetAttribute("Calm"), false)
		s.use("Mug")
		t.eq(s.get("InHand"), nil, "too early")
		s.world.run(3)
		t.eq(s.round:GetAttribute("Calm"), true)
		s.use("Mug")
		t.eq(s.get("InHand"), "Mug")
	end)

	t.test("quiet means that nothing is asked of anyone", function()
		local Rules = setup().Rules
		local function quiet(values)
			return Rules.isQuiet(function(name)
				return values[name]
			end, 100)
		end
		t.ok(quiet({ State = "Quiet" }))
		t.ok(quiet({ State = "Quiet", Crises = "[]", Outcome = "", Hunt = "", HuntOrder = "" }))
		for _, state in { "Order", "Assault", "Plant", "Finale", "Launch", "Satellite", "Trap", "Tower", "Alert", "Hunt", "Losing", "Silence", "Result" } do
			t.ok(not quiet({ State = state }), state)
		end
		t.ok(not quiet({ State = "Quiet", Crises = '[{"id":1}]' }), "the easy first console")
		t.ok(not quiet({ State = "Quiet", Outcome = "Win" }))
		-- A hunting day is one long Assault with gaps in it.
		t.ok(quiet({ State = "Assault", Hunt = "{}" }))
		t.ok(not quiet({ State = "Assault", Hunt = "{}", Crises = '[{"id":1}]' }))
		t.ok(not quiet({ State = "Assault", Hunt = "{}", HuntOrder = '{"id":1}' }), "the phone")
		t.ok(not quiet({ State = "Assault", Hunt = "{}", Outcome = "Lose" }))
		-- What else has the line at the top.
		t.ok(quiet({ State = "Assault", Hunt = "{}", Hazards = "[]", Blind = 0 }))
		t.ok(quiet({ State = "Assault", Hunt = "{}", Blind = 99 }), "that is over")
		t.ok(not quiet({ State = "Assault", Hunt = "{}", Blind = 101 }), "NO TELEMETRY")
		t.ok(not quiet({ State = "Quiet", Hazards = '[{"id":1}]' }), "a fire, a drone")
	end)

	t.test("an alarm frees every hand, empties the chairs and puts all back at once", function()
		local s = calm()
		s.use("Mug", 1)
		s.use("Chair", 3)
		s.use("Chair", 1, s.players[2])
		s.use("Mug", 1, s.players[2])
		s.use("Radio")
		s.use("Switch", 1)
		t.eq(s.get("InHand"), "Mug")
		t.eq(s.get("InHand", s.players[2]), "Mug", "a mug taken from a chair")
		t.ok(s.player.Character.Humanoid.SeatPart and s.players[2].Character.Humanoid.SeatPart)
		t.eq(s.round:GetAttribute("LightsOff"), "3")
		s.alarm(true)
		t.eq(s.round:GetAttribute("Calm"), false, "no waiting")
		for index, player in s.players do
			t.eq(player.Character.Humanoid.SeatPart, nil, `player {index} is up`)
			t.eq(player:GetAttribute("InHand"), nil, `player {index} has free hands`)
		end
		t.eq(s.round:GetAttribute("LightsOff"), "")
		t.eq(s.prompts("Radio")[1].Parent:GetAttribute("Channel"), 0)
		t.eq(#s.prompts("Mug"), 4, "no mug is lost")
		-- And nothing starts again while it is on.
		for _, kind in { "Mug", "Chair", "Radio", "Switch", "Locker" } do
			s.use(kind)
		end
		t.eq(s.get("InHand"), nil)
		t.eq(s.player.Character.Humanoid.SeatPart, nil)
		t.eq(s.round:GetAttribute("LightsOff"), "")
		s.alarm(false)
		s.world.run(1)
		t.eq(s.round:GetAttribute("Calm"), false, "a breath first")
		s.world.run(2)
		t.eq(s.round:GetAttribute("Calm"), true)
	end)

	t.test("trouble in the room counts too", function()
		local s = calm()
		s.use("Mug")
		s.world.trouble = 1
		s.world.run(0.5)
		t.eq(s.round:GetAttribute("Calm"), false)
		t.eq(s.get("InHand"), nil)
	end)

	-- MUGS ------------------------------------------------------------------------

	t.test("five sips, then the urn", function()
		local s = calm()
		s.use("Mug")
		t.eq(s.get("Sips"), 5)
		for left = 4, 0, -1 do
			s.sip()
			t.eq(s.get("Sips"), left)
		end
		t.eq(#s.world.moves, 5)
		s.sip()
		t.eq(#s.world.moves, 5, "nothing left to drink")
		t.eq(#s.world.toClients, 1, "and says so")
		s.use("Urn")
		t.eq(s.get("Sips"), 5)
		s.world.run(2)
		s.world.services.ReplicatedStorage.ComfortSip.OnServerEvent:Fire(s.player)
		s.world.services.ReplicatedStorage.ComfortSip.OnServerEvent:Fire(s.player)
		t.eq(s.get("Sips"), 4, "one at a time")
	end)

	t.test("it goes back on the nearest desk, and never two in one place", function()
		local s = calm()
		local home = s.prompts("Mug")[1].Parent.CFrame.Position
		s.use("Mug")
		t.eq(#s.prompts("Mug"), 3)
		s.stand(CF.new(home.X + 2, 3, home.Z))
		s.Hands.away(s.player)
		t.eq(s.get("InHand"), nil)
		t.eq(s.get("Sips"), nil)
		local places = {}
		for _, prompt in s.prompts("Mug") do
			for _, other in places do
				t.ok((other - prompt.Parent.CFrame.Position).Magnitude > 0.4, "two in one place")
			end
			table.insert(places, prompt.Parent.CFrame.Position)
		end
		t.eq(#places, 4)
	end)

	t.test("far from any desk it stands on the floor, and is back later", function()
		local s = calm()
		s.use("Mug")
		s.stand(CF.new(0, 3, 60))
		s.Hands.away(s.player)
		local function onFloor()
			for _, prompt in s.prompts("Mug") do
				if prompt.Parent.CFrame.Position.Z > 50 then
					return true
				end
			end
			return false
		end
		t.ok(onFloor())
		s.world.run(50)
		t.ok(onFloor(), "not while somebody is there to see it")
		s.stand(CF.new(0, 3, 0))
		s.world.run(1)
		t.ok(not onFloor())
		t.eq(#s.prompts("Mug"), 4)
	end)

	t.test("anything with a use takes its place", function()
		local s = calm()
		s.use("Mug")
		s.find("Crowbar")
		t.eq(s.get("InHand"), "Crowbar", "found with a mug in the hand")
		t.eq(#s.prompts("Mug"), 4, "the mug is down")
		s.use("Mug")
		t.eq(s.get("InHand"), "Mug", "the crowbar goes to the belt")
		t.ok(s.Items.has(s.player, "Crowbar"))
		s.world.services.ReplicatedStorage.ItemsDrop.OnServerEvent:Fire(s.player, 1)
		t.eq(s.get("InHand"), "Crowbar")
		s.use("Mug")
		s.Hands.load(s.player, "CRATE", function() end)
		t.eq(s.get("InHand"), nil)
		t.eq(s.get("Load"), "CRATE")
		t.eq(#s.prompts("Mug"), 4)
		s.use("Mug")
		t.eq(s.get("InHand"), nil, "both hands are full")
	end)

	t.test("what is offered to an empty hand still comes", function()
		local s = calm()
		s.use("Mug")
		t.eq(s.Hands.holding(s.player), nil, "a mug does not count")
		t.ok(s.Hands.offer(s.player, "Sidearm", function() end))
		t.eq(s.get("InHand"), "Sidearm")
		s.Hands.free(s.player, "Sidearm")
		s.use("Mug")
		s.Hands.away(s.player)
		t.ok(s.Hands.offer(s.player, "Sidearm", function() end), "putting a mug down is not asking for empty hands")
	end)

	t.test("nobody takes it with them when they are gone", function()
		local s = calm()
		s.use("Mug")
		s.player.Character.Humanoid.Died:Fire()
		t.eq(s.get("InHand"), nil)
		t.eq(#s.prompts("Mug"), 4)
		s.use("Mug", 2, s.players[2])
		s.world.services.Players.PlayerRemoving:Fire(s.players[2])
		t.eq(#s.prompts("Mug"), 4)
	end)

	-- CHAIRS, RADIO, SWITCHES, LOCKERS ------------------------------------------------

	t.test("one to a chair, hands stay free, and not on top of something", function()
		local s = calm()
		s.find("KeyCard")
		s.use("Chair", 2)
		t.eq(s.get("InHand"), "KeyCard", "still in the hand")
		local seat = s.player.Character.Humanoid.SeatPart
		t.eq(seat.Name, "ChairSeat")
		s.use("Chair", 2, s.players[2])
		t.eq(s.players[2].Character.Humanoid.SeatPart, nil, "taken")
		local other = s.prompts("Chair")[4].Parent
		s.Items.spawn("Screwdriver", CF.new(other.CFrame.Position))
		s.use("Chair", 4, s.players[2])
		t.eq(s.players[2].Character.Humanoid.SeatPart, nil, "something lies on it")
		-- A seat with a wheel still empties the hand.
		local wheel = s.world.new("Part", "DriverSeat")
		s.player.Character.Humanoid.SeatPart = wheel
		t.eq(s.get("InHand"), nil)
	end)

	t.test("nobody sits down by walking into a chair", function()
		local s = calm()
		for _, prompt in s.prompts("Chair") do
			t.eq(prompt.Parent.CanTouch, false)
			t.eq(prompt.Parent.CanCollide, false)
		end
		t.eq(#s.prompts("Chair"), 5)
	end)

	t.test("the radio: music, hiss, off", function()
		local s = calm()
		local point = s.prompts("Radio")[1].Parent
		for _, want in { { 1, "Turn the dial" }, { 2, "Turn it off" }, { 0, "Turn it on" } } do
			local prompt = s.use("Radio")
			t.eq(point:GetAttribute("Channel"), want[1])
			t.eq(prompt.ActionText, want[2])
		end
	end)

	t.test("each switch has its own row, and the middle one has none", function()
		local s = calm()
		s.use("Switch", 1)
		t.eq(s.round:GetAttribute("LightsOff"), "3")
		local prompt = s.use("Switch", 2)
		t.eq(#s.round:GetAttribute("LightsOff"), 2)
		t.eq(prompt.ActionText, "Lights on")
		s.use("Switch", 1)
		t.eq(s.round:GetAttribute("LightsOff"), "1")
		s.use("Switch", 2)
		t.eq(s.round:GetAttribute("LightsOff"), "")
		for _, switch in s.Rules.SWITCHES do
			t.ok(switch.bank ~= "2")
		end
	end)

	t.test("a locker opens outward, and shuts as it was", function()
		local s = calm()
		local prompts = s.prompts("Locker")
		t.eq(#prompts, 4)
		for index, prompt in prompts do
			local door = prompt.Parent
			local shut = door.CFrame
			s.use("Locker", index)
			s.world.run(1)
			t.eq(door:GetAttribute("Open"), true)
			-- The door looks into the hall, along its own -Z.
			local moved = shut:PointToObjectSpace(door.CFrame.Position)
			t.ok(moved.Z < -0.5, `locker {index} opens into the hall`)
			t.eq(prompt.ActionText, "Close")
			s.use("Locker", index)
			s.world.run(1)
			t.ok((door.CFrame.Position - shut.Position).Magnitude < 0.01, "shut again")
		end
	end)

	t.test("too far away does nothing", function()
		local s = calm()
		local prompt = s.prompts("Radio")[1]
		s.stand(CF.new(30, 3, 30))
		prompt.Triggered:Fire(s.player)
		t.eq(prompt.Parent:GetAttribute("Channel"), 0)
	end)

	-- THE PLAYER'S SIDE -----------------------------------------------------------------

	local function withClient()
		local s = calm()
		local world = s.world
		s.played, s.heard, s.ducked = {}, {}, false
		world.stubs["src/client/Foley"] = { at = function(name)
			table.insert(s.heard, name)
			return true
		end }
		world.stubs["src/client/Moves"] = { play = function(name)
			table.insert(s.played, name)
		end }
		s.loops = {}
		world.stubs["src/client/Pack"] = { loop = function(name)
			table.insert(s.loops, name)
		end }
		world.stubs["src/client/Sounds"] = { play = function() end }
		world.stubs["src/client/SoundSwap"] = {
			asset = function(id)
				return tostring(id)
			end,
			waitReady = function()
				return true
			end,
		}
		world.stubs["src/client/Soundtrack"] = { aside = function(value)
			s.ducked = value
		end }
		world.stubs["src/client/View"] = { placeThumb = function() end }
		world.services.UserInputService.PreferredInput = roblox.Enum.PreferredInput.Touch
		rawget(world.services.CollectionService, "_").props.GetTagged = function(_, tag)
			local list = {}
			for _, item in world.services.Workspace:GetDescendants() do
				if item:HasTag(tag) then
					table.insert(list, item)
				end
			end
			return list
		end
		local camera = world.new("Camera", "Camera")
		camera.CFrame = CF.new(-36, 6, -11)
		world.services.Workspace.CurrentCamera = camera
		s.player.Character.Humanoid.MoveDirection = V(0, 0, 0)
		world.load("src/client/ItemsHud").start()
		world.load("src/client/Comforts").start(s.round)
		s.gui = s.player.PlayerGui.ItemsGui
		function s.shown(kind)
			world.run(0.3)
			local count = 0
			for _, prompt in s.prompts(kind) do
				count += if prompt.Enabled then 1 else 0
			end
			return count
		end
		return s
	end

	t.test("prompts show while it is calm and go in the same moment as an alarm comes", function()
		local s = withClient()
		s.stand(CF.new(-37, 3, -13))
		for kind, count in { Mug = 4, Urn = 0, Chair = 5, Radio = 1, Switch = 2, Locker = 4 } do
			t.eq(s.shown(kind), count, kind)
		end
		s.alarm(true)
		for _, kind in { "Mug", "Chair", "Radio", "Switch", "Locker" } do
			for _, prompt in s.prompts(kind) do
				t.eq(prompt.Enabled, false, kind)
			end
		end
	end)

	t.test("any other prompt in reach comes first", function()
		local s = withClient()
		s.stand(CF.new(-37, 3, -13))
		local thing = s.world.new("Part", "Thing")
		thing.CFrame = CF.new(-36, 3, -16)
		local prompt = s.world.new("ProximityPrompt", "ProximityPrompt")
		prompt.Enabled, prompt.MaxActivationDistance, prompt.ObjectText = true, 7, "CROWBAR"
		prompt.Parent = thing
		thing.Parent = s.world.services.Workspace
		s.world.services.Workspace.DescendantAdded:Fire(prompt)
		t.eq(s.shown("Radio"), 0)
		prompt.Enabled = false
		t.eq(s.shown("Radio"), 1)
		prompt.Enabled = true
		s.stand(CF.new(-37, 3, 10))
		t.eq(s.shown("Radio"), 1, "out of its reach")
		s.stand(CF.new(-37, 3, -13))
		prompt.ObjectText = "EXTINGUISHER"
		t.eq(s.shown("Radio"), 1, "that one is always there")
	end)

	t.test("with a mug: the urn once it is not full, no second mug, and SIP on the button", function()
		local s = withClient()
		t.eq(s.gui.DROP.Visible, false)
		s.use("Mug")
		t.eq(s.shown("Mug"), 0)
		t.eq(s.shown("Urn"), 0, "still full")
		t.eq(s.gui.DROP.Visible, true)
		t.eq(s.gui.DROP.Text, "SIP")
		t.eq(string.gsub(s.gui.AWAY.Text, "\n", " "), "PUT DOWN")
		s.world.run(2.5)
		s.world.services.ReplicatedStorage.Items.Drop.Pressed:Fire()
		t.eq(s.get("Sips"), 4)
		t.eq(s.played[1], "Sip", "no waiting for the server")
		s.world.services.ReplicatedStorage.Items.Drop.Pressed:Fire()
		t.eq(#s.played, 1, "one at a time")
		t.eq(s.shown("Urn"), 1)
		-- And by a click, but not one that was for something else.
		s.world.run(2)
		local input = s.world.services.UserInputService
		local click = { UserInputType = roblox.Enum.UserInputType.MouseButton1 }
		input.InputBegan:Fire(click, true)
		t.eq(#s.played, 1)
		input.InputBegan:Fire(click, false)
		t.eq(#s.played, 2)
		t.eq(s.get("Sips"), 3)
		s.world.run(0.5)
		s.world.services.ReplicatedStorage.Items.Away.Pressed:Fire()
		t.eq(s.get("InHand"), nil)
		t.eq(s.gui.DROP.Visible, false)
		s.find("Crowbar")
		t.eq(s.gui.DROP.Text, "DROP", "back to what it was")
	end)

	t.test("on a keyboard a click drinks and the DROP key puts the mug down", function()
		local s = withClient()
		s.world.services.UserInputService.PreferredInput = roblox.Enum.PreferredInput.KeyboardAndMouse
		s.use("Mug")
		s.world.run(2.5)
		local hint
		for _, label in s.gui:GetChildren() do
			if label:IsA("TextLabel") and string.find(label.Text or "", "PUT DOWN") then
				hint = label
			end
		end
		t.ok(hint and hint.Visible)
		t.eq(hint.Text, "Z  PUT DOWN\nCLICK  SIP")
		s.world.services.ReplicatedStorage.Items.Drop.Pressed:Fire()
		t.eq(#s.played, 0, "not a sip")
		t.eq(s.get("InHand"), nil)
	end)

	t.test("the flashlight and the mug take each other's place, and the light keeps slot 1", function()
		local s = withClient()
		s.world.load("src/server/Items").issue("Flashlight")
		s.use("Mug")
		t.eq(s.get("InHand"), "Mug")
		t.eq(s.gui.Hotbar.Slot1.Visible, true)
		s.world.run(1)
		s.world.services.ReplicatedStorage.Items.Slot1.Pressed:Fire()
		t.eq(s.get("InHand"), "Flashlight")
		s.world.run(1)
		s.use("Mug")
		t.eq(s.get("InHand"), "Mug")
		t.eq(s.gui.Hotbar.Slot1.Visible, true, "on the belt")
		for index = 2, 5 do
			t.eq(s.gui.Hotbar[`Slot{index}`].Visible, false, "a mug has no slot")
		end
	end)

	t.test("pushing the stick gets you up, but not the push that brought you there", function()
		local s = withClient()
		local human = s.player.Character.Humanoid
		human.MoveDirection = V(1, 0, 0)
		s.use("Chair", 1)
		s.world.run(0.4)
		t.ok(human.SeatPart, "still pushing from the walk")
		human.MoveDirection = V(0, 0, 0)
		s.world.run(0.4)
		t.eq(s.shown("Chair"), 0, "sitting")
		human.MoveDirection = V(1, 0, 0)
		s.world.run(0.3)
		t.eq(human.SeatPart, nil)
	end)

	t.test("the score is away near a radio that is on, and back at once for an alarm", function()
		local s = withClient()
		t.eq(s.ducked, false)
		s.use("Radio")
		s.world.run(0.3)
		t.eq(s.ducked, true)
		t.eq(table.concat(s.loops, " "), "Static")
		s.use("Radio")
		s.world.run(0.3)
		t.eq(s.ducked, true, "the voices too")
		t.eq(table.concat(s.loops, " "), "Static Static RadioTalk")
		s.alarm(true)
		s.world.run(0.3)
		t.eq(s.ducked, false)
	end)

	t.test("from where the score is back, the radio cannot be heard", function()
		local s = withClient()
		s.use("Radio")
		s.world.run(0.3)
		local point = s.prompts("Radio")[1].Parent
		local far = point:FindFirstChildWhichIsA("AudioEmitter").DistanceAttenuationBounds.Max
		local camera = s.world.services.Workspace.CurrentCamera
		camera.CFrame = CF.new(point.Position + V(far - 1, 0, 0))
		s.world.run(0.3)
		t.eq(s.ducked, true)
		camera.CFrame = CF.new(point.Position + V(far + 1, 0, 0))
		s.world.run(0.3)
		t.eq(s.ducked, false)
	end)

	t.test("a cutscene has the sound and the screen to itself", function()
		local s = withClient()
		s.use("Radio")
		s.world.run(0.3)
		local emitter = s.prompts("Radio")[1].Parent:FindFirstChildWhichIsA("AudioEmitter")
		t.ok(#emitter:GetChildren() > 0)
		s.player:SetAttribute("InScene", true)
		s.world.run(0.3)
		t.eq(#emitter:GetChildren(), 0)
		t.eq(s.ducked, false)
		t.eq(s.shown("Radio"), 0)
		s.player:SetAttribute("InScene", nil)
		s.world.run(0.3)
		t.ok(#emitter:GetChildren() > 0)
	end)

	t.test("each thing has its own sound, for whoever does it, and none when an alarm clears up", function()
		local s = withClient()
		local other = s.players[2]
		local function since()
			s.world.run(1)
			local list = table.concat(s.heard, " ")
			table.clear(s.heard)
			return list
		end
		since()
		s.use("Mug", 1, other)
		t.eq(since(), "")
		s.world.run(2.1)
		s.world.services.ReplicatedStorage.ComfortSip.OnServerEvent:Fire(other)
		t.eq(since(), "MugSip")
		s.use("Urn", 1, other)
		t.eq(since(), "MugFill")
		s.Hands.away(other)
		t.eq(since(), "MugDown")
		s.use("Chair", 1, other)
		t.eq(since(), "ChairCreak")
		s.use("Switch", 1)
		t.eq(since(), "LightSwitch")
		s.use("Radio", 1)
		t.eq(since(), "RadioDial")
		s.use("Mug", 1)
		since()
		s.alarm(true)
		t.eq(since(), "")
	end)

	t.test("every sound it asks for is there", function()
		local fs = require("@lune/fs")
		local source = fs.readFile("src/client/Comforts.luau")
		local foley = fs.readFile("src/client/Foley.luau")
		local count = 0
		for name in string.gmatch(source, 'Foley%.at%("(%w+)"') do
			count += 1
			t.ok(string.find(foley, "\n\t" .. name .. " = {", 1, true), name)
		end
		for name in string.gmatch(source, '\t\tat%("(%w+)"%)') do
			count += 1
			t.ok(string.find(foley, "\n\t" .. name .. " = {", 1, true), name)
		end
		t.eq(count, 7)
	end)

	-- WHERE -------------------------------------------------------------------------------

	local function around(part)
		local at, half = part.CFrame, part.Size / 2
		local function reach(name)
			return math.abs(at.RightVector[name]) * half.X + math.abs(at.UpVector[name]) * half.Y + math.abs(at.LookVector[name]) * half.Z
		end
		local r = V(reach("X"), reach("Y"), reach("Z"))
		return at.Position - r, at.Position + r
	end
	-- A little less than touching is fine.
	local function touch(a, b)
		local a0, a1 = around(a)
		local b0, b1 = around(b)
		local g = 0.03
		return a0.X + g < b1.X and b0.X + g < a1.X and a0.Y + g < b1.Y and b0.Y + g < a1.Y and a0.Z + g < b1.Z and b0.Z + g < a1.Z
	end

	for _, isBig in { false, true } do
		local name = if isBig then "the bigger base" else "the base"
		local world = Pretend.new(".")
		world.useModels("Props")
		world.useModels("Rocket")
		local config = table.clone(Pretend.new(".").load("src/shared/Config"))
		config.BiggerBase = isBig
		world.stubs["src/shared/Config"] = config
		world.stubs["src/server/Ranks"] = { cleared = function() end }
		world.stubs["src/server/Upgrades"] = { has = function()
			return false
		end }
		local workspace = world.services.Workspace
		local floor = world.new("Part", "Floor")
		floor.Size, floor.CFrame, floor.Parent = V(84, 1, 68), CF.new(0, -0.5, 0), workspace
		local room = world.load("src/server/Room").build()
		world.load("src/server/WaterRoom").build(room)
		world.load("src/server/Decor").build(room)
		world.load("src/server/SystemsDecor").build(room)
		if isBig then
			world.load("src/server/Basement").build(room)
			world.load("src/server/ControlRoom").build(room)
		end
		world.load("src/server/Items").build()
		world.load("src/server/Doors").build(room)
		local round = world.new("Folder", "Round")
		world.load("src/server/Crisis").build(room, round)
		world.load("src/server/Hazards").build(room, round)
		local before = {}
		for _, item in workspace:GetDescendants() do
			if item:IsA("BasePart") and item.Size and item.CFrame then
				table.insert(before, item)
			end
		end
		world.load("src/server/Comforts").build(room, round)
		local folder = room:FindFirstChild("Comforts")

		t.test(`{name}: nothing of it stands in something else`, function()
			-- What lies under it, or hangs on the wall behind it.
			local flat = { Strip = true, DecorArmour = true, DecorArmourLine = true, Floor = true, DecorFloorMark = true }
			local seen = 0
			for _, item in folder:GetDescendants() do
				if item.ClassName ~= "Part" or item.Name == "ChairSeat" or item.Name == "DecorRadioPoint" or string.find(item.Name, "^DecorMug") then
					continue -- a mug is on its desk, inside the box round the desk's mesh: the next test
				end
				seen += 1
				for _, other in before do
					if not flat[other.Name] and other.Name ~= "FrontWall" and other.Name ~= "LeftWall" and touch(item, other) then
						error(`{item.Name} is in {other.Name} at {item.CFrame.Position}`)
					end
				end
			end
			t.ok(seen > 60)
		end)

		t.test(`{name}: a chair to sit on under each seat, a desk under each mug`, function()
			local chairs = {}
			for _, item in before do
				if item.Parent.Name == "ChairProp" and item.Name == "Rubber" then
					table.insert(chairs, item)
				end
			end
			local seats = 0
			for _, item in folder:GetChildren() do
				if item.Name == "ChairSeat" then
					seats += 1
					local isOn = false
					for _, chair in chairs do
						isOn = isOn or (chair.CFrame.Position - item.CFrame.Position).Magnitude < 0.8
					end
					t.ok(isOn, `seat {seats}`)
				end
			end
			t.eq(seats, #chairs, "every chair works")
			t.eq(seats, if isBig then 6 else 5)
		end)

		t.test(`{name}: a wide way stays past the furniture`, function()
			local solid = {}
			for _, item in workspace:GetDescendants() do
				if item:IsA("BasePart") and item.CanCollide ~= false and item.Size and item.CFrame and not item:IsA("TrussPart") then
					table.insert(solid, item)
				end
			end
			local walker = Walker.new(solid)
			-- Behind WATER, along the lockers and the cupboards.
			for z = -20, -8, 0.5 do
				for x = -37.8, -33, 0.6 do
					t.ok(walker.clear(x, 0.1, z), `blocked at {x}, {z}`)
				end
			end
			-- In front of the two by the garage.
			for x = -36, -30, 0.5 do
				t.ok(walker.clear(x, 0.1, 29.8), `blocked at {x}`)
			end
		end)

		t.test(`{name}: clear of what is always there to use`, function()
			for _, item in workspace:GetDescendants() do
				if item:IsA("ProximityPrompt") and item.Name ~= "ComfortPrompt" and item.ObjectText == "EXTINGUISHER" then
					for _, mine in folder:GetDescendants() do
						if mine.Name == "ComfortPrompt" then
							local gap = (mine.Parent.CFrame.Position - item.Parent.CFrame.Position).Magnitude
							t.ok(gap > 7, `{mine:GetAttribute("Comfort")} is {gap} from an extinguisher`)
						end
					end
				end
			end
		end)
	end
end
