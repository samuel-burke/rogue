--!nocheck
-- What is in a player's hands (server/Hazards, Items and Hands): everything that
-- can be taken can be put away or put down again, and only one thing is out.

local roblox = require("@lune/roblox")
local serde = require("@lune/serde")
local Pretend = require("./support/roblox")
local Vector3 = roblox.Vector3

local function setup()
	local world = Pretend.new(".")
	world.addPlayer("P1", 1)
	local player = world.players[1]
	world.localPlayer = player
	for name, size in { RightHand = 1, LowerTorso = 2, UpperTorso = 2 } do
		local part = world.new("Part", name)
		part.Size = Vector3.new(size, size, 1)
		part.CFrame = roblox.CFrame.new(0, 3, 0)
		part.Parent = player.Character
	end
	player.Character.HumanoidRootPart.CFrame = roblox.CFrame.new(0, 3, 0)
	local Hands = world.load("src/server/Hands")
	local Items = world.load("src/server/Items")
	Items.build()
	local s = { world = world, player = player, Hands = Hands, Items = Items }
	function s.carried()
		return serde.decode("json", player:GetAttribute("Carrying"))
	end
	function s.out()
		return player:GetAttribute("InHand")
	end
	-- Lays one down at the player's feet and picks it up.
	function s.find(kind)
		Items.spawn(kind, roblox.CFrame.new(1, 0, 0))
		for _, model in world.services.Workspace.Items:GetChildren() do
			if model.Name == kind and model.PrimaryPart:FindFirstChild("ProximityPrompt") then
				world.run(0.5)
				model.PrimaryPart.ProximityPrompt.Triggered:Fire(player)
				return
			end
		end
	end
	function s.ask(what)
		world.run(0.5)
		world.services.ReplicatedStorage.ItemsDrop.OnServerEvent:Fire(player, what)
	end
	-- How many models of this kind the body wears, and where.
	function s.worn(kind)
		local where = {}
		for _, model in player.Character:GetChildren() do
			if model.Name == kind then
				table.insert(where, model:GetChildren()[1].Weld.Part0.Name)
			end
		end
		return table.concat(where, ",")
	end
	return s
end

local function withHazards()
	local s = setup()
	local world = s.world
	world.stubs["src/server/Credits"] = { add = function() end }
	world.stubs["src/server/Moves"] = { hit = function() end, play = function() end }
	world.stubs["src/server/WaterRoom"] = {}
	world.stubs["src/server/MoreHazards"] = {
		build = function() end,
		begin = function()
			return false
		end,
		clash = function()
			return false
		end,
	}
	world.stubs["src/server/Props"] = {
		has = function()
			return false
		end,
		place = function()
			return false
		end,
		fit = function() end,
		wear = function() end,
		share = function() end,
	}
	world.stubs["src/server/Upgrades"] = {
		has = function()
			return false
		end,
	}
	local room = world.new("Model", "Room")
	world.new("Folder", "Consoles").Parent = room
	local round = world.new("Folder", "Round")
	round.Parent = world.services.ReplicatedStorage
	s.Hazards = world.load("src/server/Hazards")
	s.Hazards.build(room, round)
	s.room = room
	function s.takeCan()
		room.ExtinguisherStand.Extinguisher.Body.ProximityPrompt.Triggered:Fire(s.player)
	end
	function s.hazard(action, value)
		world.run(0.5)
		round.HazardAction.OnServerEvent:Fire(s.player, action, value)
	end
	function s.get(name)
		return s.player:GetAttribute(name)
	end
	return s
end

return function(t)
	t.test("the first thing found goes in the hand, the next on the belt", function()
		local s = setup()
		s.find("Crowbar")
		t.eq(s.out(), "Crowbar")
		t.eq(s.worn("Crowbar"), "RightHand")
		s.find("KeyCard")
		t.eq(s.out(), "Crowbar", "still the crowbar")
		t.eq(s.worn("KeyCard"), "LowerTorso")
		t.eq(#s.carried(), 2)
	end)

	t.test("what is in the hand can be put away, and still works from the belt", function()
		local s = setup()
		s.find("Crowbar")
		s.ask("Away")
		t.eq(s.out(), nil)
		t.eq(s.worn("Crowbar"), "LowerTorso")
		t.ok(s.Items.has(s.player, "Crowbar"))
		t.eq(s.carried()[1].hand, false)
		s.ask("Away")
		t.eq(s.worn("Crowbar"), "LowerTorso", "again does nothing")
		s.ask(1)
		t.eq(s.out(), "Crowbar")
		t.eq(s.worn("Crowbar"), "RightHand")
		t.eq(s.carried()[1].hand, true)
	end)

	t.test("taking out another puts the first away, and slots never move", function()
		local s = setup()
		for _, kind in { "Crowbar", "KeyCard", "Screwdriver" } do
			s.find(kind)
		end
		s.ask(3)
		t.eq(s.out(), "Screwdriver")
		t.eq(s.worn("Crowbar"), "LowerTorso")
		for _, thing in s.carried() do
			t.eq(thing.slot, ({ Crowbar = 1, KeyCard = 2, Screwdriver = 3 })[thing.kind], thing.kind)
			t.eq(thing.hand, thing.kind == "Screwdriver", thing.kind)
		end
	end)

	t.test("drop lays down only what is in the hand", function()
		local s = setup()
		s.find("Crowbar")
		s.find("KeyCard")
		s.ask(nil)
		t.eq(s.out(), nil, "nothing jumps into the hand")
		t.eq(#s.carried(), 1)
		t.eq(s.carried()[1].kind, "KeyCard")
		s.ask(nil)
		t.eq(#s.carried(), 1, "the belt is safe")
	end)

	t.test("full slots swap with the hand, and never with the belt", function()
		local s = setup()
		s.Items.issue("Flashlight")
		for _, kind in { "Crowbar", "KeyCard", "Screwdriver", "BlankDrive", "Shotgun" } do
			s.find(kind)
		end
		s.ask("Away")
		s.find("RepairKit")
		t.eq(s.Items.has(s.player, "RepairKit"), false, "no room")
		s.ask(3)
		s.world.run(0.5)
		for _, model in s.world.services.Workspace.Items:GetChildren() do
			model.PrimaryPart.ProximityPrompt.Triggered:Fire(s.player)
		end
		t.ok(s.Items.has(s.player, "RepairKit"))
		t.eq(s.Items.has(s.player, "KeyCard"), false)
		t.eq(s.out(), "RepairKit")
		t.eq(#s.carried(), 6)
	end)

	t.test("everybody has one flashlight: on the belt, in slot 1, again after a new game", function()
		local s = setup()
		s.Items.issue("Flashlight")
		t.eq(s.out(), nil, "not in the hand by itself")
		t.eq(s.carried()[1].kind, "Flashlight")
		t.eq(s.carried()[1].slot, 1)
		s.find("Crowbar")
		t.eq(s.out(), "Crowbar")
		s.ask(1)
		t.eq(s.out(), "Flashlight")
		s.ask("Away")
		t.eq(s.out(), nil)
		s.Items.reset({ Shuffle = function() end })
		t.eq(#s.carried(), 1, "one, not two")
		t.eq(s.carried()[1].kind, "Flashlight")
		local before = #s.world.services.Workspace.Items:GetChildren()
		s.player.Character.Humanoid.Died:Fire()
		t.eq(#s.carried(), 0)
		t.eq(#s.world.services.Workspace.Items:GetChildren(), before, "none left on the floor")
	end)

	t.test("using up, dying and a new game leave nothing in the hand", function()
		local s = setup()
		s.find("RepairKit")
		t.ok(s.Items.use(s.player, "RepairKit"))
		t.eq(s.out(), nil)
		s.find("Crowbar")
		s.player.Character.Humanoid.Died:Fire()
		t.eq(s.out(), nil)
		t.eq(#s.carried(), 0)
		s.find("KeyCard")
		s.Items.reset({ Shuffle = function() end })
		t.eq(s.out(), nil)
		t.eq(#s.carried(), 0)
	end)

	t.test("a tool comes out for its job and goes back after", function()
		local s = setup()
		s.find("Crowbar")
		s.ask("Away")
		s.Items.ready(s.player, "Crowbar", 2)
		t.eq(s.out(), "Crowbar")
		s.world.run(2.1)
		t.eq(s.out(), nil)
		s.ask(1)
		s.Items.ready(s.player, "Crowbar", 2)
		s.world.run(2.1)
		t.eq(s.out(), "Crowbar", "it was out already, so it stays")
	end)

	t.test("getting in a seat puts it away", function()
		local s = setup()
		s.find("Crowbar")
		s.player.Character.Humanoid.SeatPart = s.world.new("Seat", "DriverSeat")
		t.eq(s.out(), nil)
		s.ask(1)
		t.eq(s.out(), nil, "not while seated")
	end)

	t.test("a heavy load empties the hand, and can always be put down", function()
		local s = setup()
		s.find("Crowbar")
		local downs = 0
		local function lift()
			s.Hands.load(s.player, "CRATE", function()
				downs += 1
				s.player:SetAttribute("Burden", nil)
			end)
			s.player:SetAttribute("Burden", 0.6)
		end
		lift()
		t.eq(s.out(), nil)
		t.eq(s.player:GetAttribute("Load"), "CRATE")
		s.ask(1)
		t.eq(s.out(), nil, "no hand free")
		s.ask("Away")
		t.eq(downs, 1)
		t.eq(s.player:GetAttribute("Load"), nil)
		s.ask(1)
		t.eq(s.out(), "Crowbar")
		-- Taken off them some other way, such as delivered.
		lift()
		s.player:SetAttribute("Burden", nil)
		t.eq(s.player:GetAttribute("Load"), nil)
		s.ask("Away")
		t.eq(downs, 1, "nothing to put down")
	end)

	t.test("an offer never pushes anything out, nor comes back after put away", function()
		local s = setup()
		local stowed = 0
		local function offer()
			return s.Hands.offer(s.player, "Sidearm", function()
				stowed += 1
			end)
		end
		t.eq(offer(), true)
		t.eq(s.out(), "Sidearm")
		s.ask("Away")
		t.eq(stowed, 1)
		t.eq(offer(), false, "they put it away")
		s.find("Crowbar")
		t.eq(offer(), false, "the crowbar is out")
		s.Hands.stow(s.player)
		t.eq(offer(), true, "they have taken something out since")
	end)

	t.test("the extinguisher can be put away, taken out and put back", function()
		local s = withHazards()
		s.takeCan()
		t.eq(s.get("Tool"), "Extinguisher")
		t.eq(s.get("InHand"), "Extinguisher")
		s.hazard("Spray", true)
		t.eq(s.get("Spraying"), true)
		s.ask("Away")
		t.eq(s.get("Tool"), nil)
		t.eq(s.get("Spraying"), nil)
		t.eq(s.get("InHand"), nil)
		t.eq(s.get("Can"), 1, "still on the back")
		s.hazard("Spray", true)
		t.eq(s.get("Spraying"), nil, "not from the back")
		s.hazard("TakeOut")
		t.eq(s.get("Tool"), "Extinguisher")
		s.hazard("PutBack")
		t.eq(s.get("Tool"), nil)
		t.eq(s.get("Can"), nil)
		t.eq(s.get("InHand"), nil)
		t.eq(s.player.Character:FindFirstChild("Extinguisher"), nil)
	end)

	t.test("the extinguisher and an item are never out together", function()
		local s = withHazards()
		s.find("Crowbar")
		s.takeCan()
		t.eq(s.get("InHand"), "Extinguisher")
		t.eq(s.worn("Crowbar"), "LowerTorso")
		s.ask(1)
		t.eq(s.get("InHand"), "Crowbar")
		t.eq(s.get("Tool"), nil)
		t.eq(s.get("Can"), 1)
		local cans = 0
		for _, child in s.player.Character:GetChildren() do
			cans += if child.Name == "Extinguisher" then 1 else 0
		end
		t.eq(cans, 1, "one model")
	end)

	t.test("a fuel cell can be put down, but the same hands have to wait", function()
		local s = withHazards()
		s.takeCan()
		s.Hazards.start({ gap = 1e6, atOnce = 0, crew = 1, onDamage = function() end }, 1e6)
		s.Hazards.force("Cell")
		local prompt
		for _, thing in s.room.Hazards:GetDescendants() do
			prompt = if thing.ObjectText == "FUEL CELL" then thing else prompt
		end
		prompt.Triggered:Fire(s.player)
		t.eq(s.get("Load"), "FUEL CELL")
		t.eq(s.get("Tool"), nil)
		t.eq(s.get("Can"), 1, "the extinguisher is kept")
		t.ok(s.get("HeldSince"))
		s.ask("Away")
		t.eq(s.get("Load"), nil)
		t.eq(s.get("Burden"), nil)
		t.eq(s.get("HeldSince"), nil)
		t.eq(s.get("BurntUntil"), nil, "not burnt")
		prompt.Triggered:Fire(s.player)
		t.eq(s.get("Load"), nil, "too soon")
		s.world.run(3.1)
		prompt.Triggered:Fire(s.player)
		t.eq(s.get("Load"), "FUEL CELL")
	end)

	-- THE BUTTONS (client/ItemsHud) ----------------------------------------------

	local function withHud()
		local s = withHazards()
		local world = s.world
		world.services.Players.LocalPlayer = s.player
		world.services.UserInputService.PreferredInput = roblox.Enum.PreferredInput.Touch
		world.stubs["src/client/View"] = { placeThumb = function() end }
		world.stubs["src/client/Sounds"] = { play = function() end }
		world.load("src/client/ItemsHud").start()
		local gui = s.player.PlayerGui.ItemsGui
		s.gui = gui
		function s.press(name)
			world.run(0.5)
			world.services.ReplicatedStorage.Items[name].Pressed:Fire()
		end
		function s.tap(slot)
			world.run(0.5)
			gui.Hotbar["Slot" .. slot].Activated:Fire()
		end
		function s.label()
			return if gui.AWAY.Visible then (string.gsub(gui.AWAY.Text, "\n", " ")) else nil
		end
		return s
	end

	t.test("a thumb has the slot, and only DROP beside it", function()
		local s = withHud()
		t.eq(s.label(), nil, "empty hands, no button")
		s.find("Crowbar")
		t.eq(s.label(), nil, "its slot puts it away")
		t.eq(s.gui.DROP.Visible, true)
		s.press("Away")
		t.eq(s.out(), nil)
		t.eq(s.label(), nil)
		t.eq(s.gui.DROP.Visible, false)
		s.press("Away")
		t.eq(s.out(), "Crowbar")
		s.press("Drop")
		t.eq(#s.carried(), 0)
		t.eq(s.label(), nil)
	end)

	t.test("a tap takes a thing out, and the same tap puts it away", function()
		local s = withHud()
		s.find("Crowbar")
		s.find("KeyCard")
		s.tap(2)
		t.eq(s.out(), "KeyCard")
		s.tap(2)
		t.eq(s.out(), nil)
		s.press("Away")
		t.eq(s.out(), "KeyCard", "the last one comes back")
		s.tap(3)
		t.eq(s.out(), "KeyCard", "an empty slot does nothing")
	end)

	t.test("the extinguisher has the last place while you have it", function()
		local s = withHud()
		t.eq(s.gui.Hotbar.Slot7.Visible, false)
		s.find("Crowbar")
		s.takeCan()
		t.eq(s.gui.Hotbar.Slot7.Visible, true)
		s.press("Away")
		t.eq(s.out(), nil)
		t.eq(s.get("Can"), 1)
		s.tap(7)
		t.eq(s.out(), "Extinguisher")
		s.press("After")
		t.eq(s.out(), "Crowbar", "round to the first")
		s.press("Before")
		t.eq(s.out(), "Extinguisher")
		s.press("Drop")
		t.eq(s.get("Can"), nil)
		t.eq(s.gui.Hotbar.Slot7.Visible, false)
		t.eq(#s.carried(), 1, "the crowbar stays")
	end)

	t.test("a load says PUT DOWN, with or without anything on the belt", function()
		local s = withHud()
		local isDown = false
		s.Hands.load(s.player, "CRATE", function()
			isDown = true
			s.player:SetAttribute("Burden", nil)
		end)
		s.player:SetAttribute("Burden", 0.6)
		t.eq(s.label(), "PUT DOWN")
		t.eq(s.gui.DROP.Visible, false)
		s.press("Away")
		t.eq(isDown, true)
		t.eq(s.label(), nil)
	end)

	t.test("no button in a panel, a scene or a car", function()
		local s = withHud()
		s.find("Crowbar")
		for _, name in { "InPanel", "InScene", "InCar" } do
			s.player:SetAttribute(name, true)
			t.eq(s.label(), nil, name)
			s.press("Away")
			t.eq(s.out(), "Crowbar", name)
			s.player:SetAttribute(name, nil)
		end
		t.eq(s.out(), "Crowbar")
	end)

	t.test("the sidearm and the flashlight are on the bar all the time, and cannot be lost", function()
		local s = withHud()
		s.Items.issue("Flashlight")
		s.Items.issue("Sidearm")
		s.Items.issue("Rifle")
		local bar = s.gui.Hotbar
		local function isThere(when)
			t.eq(bar.Visible, true, when)
			t.eq(bar.Slot1.Visible, true, when)
			t.eq(bar.Slot2.Visible, true, when)
			t.eq(bar.Slot3.Visible, true, when)
			t.eq(s.Items.has(s.player, "Rifle"), true, when)
			t.eq(s.carried()[1].kind == "Sidearm" or s.carried()[2].kind == "Sidearm" or s.Items.has(s.player, "Sidearm"), true, when)
		end
		isThere("at the start")
		s.tap(2)
		t.eq(s.out(), "Sidearm")
		t.eq(s.gui.DROP.Visible, false, "nothing to drop it with")
		t.eq(s.label(), nil, "and no second way to put it away")
		s.press("Drop")
		isThere("after trying to drop it")
		s.tap(2)
		t.eq(s.out(), nil)
		-- The server says no as well.
		for _, slot in { 1, 2, 3 } do
			s.tap(slot)
			s.world.run(0.5)
			s.ask(nil)
			t.eq(s.out(), nil, "it goes back on the belt")
			isThere("after asking to drop it")
		end
		for _, kind in { "Crowbar", "KeyCard", "Screwdriver" } do
			s.find(kind)
		end
		s.tap(2)
		s.find("RepairKit")
		t.eq(s.Items.has(s.player, "RepairKit"), false, "full, and the gun is not swapped away")
		isThere("with all slots full")
		t.eq(bar.Slot5.Visible, true)
		for _, seat in { "VehicleSeat", "Seat" } do
			s.player:SetAttribute("InCar", true)
			local at = s.world.new(seat, "DriverSeat")
			s.player.Character.Humanoid.SeatPart = at
			s.world.run(0.1)
			isThere("in the car")
			local out = s.out()
			s.tap(1)
			t.eq(s.out(), out, "no hands free for it")
			t.eq(s.gui.DROP.Visible, false)
			s.player.Character.Humanoid.SeatPart = nil
			s.player:SetAttribute("InCar", nil)
		end
		s.player.Character.Humanoid.Died:Fire()
		s.player.CharacterAdded:Fire(s.player.Character)
		s.world.run(1)
		isThere("in a new body")
		t.eq(#s.carried(), 3)
		s.Items.reset({ Shuffle = function() end })
		isThere("in a new game")
	end)

	t.test("things change places, and keep them in a new body and a new game", function()
		local s = setup()
		for _, kind in { "Sidearm", "Rifle", "Flashlight" } do
			s.Items.issue(kind)
		end
		local function where()
			local list = {}
			for _, thing in s.carried() do
				list[thing.kind] = thing.slot
			end
			return `{list.Sidearm} {list.Rifle} {list.Flashlight} {list.Crowbar or "-"}`
		end
		local saved
		s.Items.Moved:Connect(function(_, belt)
			saved = belt
		end)
		local function move(from, to)
			s.world.run(0.5)
			s.world.services.ReplicatedStorage.ItemsDrop.OnServerEvent:Fire(s.player, "Move", from, to)
		end
		t.eq(where(), "1 2 3 -")
		move(1, 2)
		t.eq(where(), "2 1 3 -")
		move(3, 6)
		t.eq(where(), "2 1 6 -", "to an empty place")
		s.find("Crowbar")
		t.eq(where(), "2 1 6 3", "what is found takes what is free")
		move(3, 1)
		t.eq(where(), "2 3 6 1")
		for _, bad in { 0, 7, 1.5, -1, 0 / 0, "2", {} } do
			move(1, bad)
			move(bad, 1)
		end
		move(5, 1)
		t.eq(where(), "2 3 6 1", "nothing moves out of nowhere")
		t.eq(saved.Rifle, 3)
		s.player.Character.Humanoid.Died:Fire()
		s.player.CharacterAdded:Fire(s.player.Character)
		s.world.run(1)
		t.eq(where(), "2 3 6 -", "a new body")
		s.Items.reset({ Shuffle = function() end })
		t.eq(where(), "2 3 6 -", "a new game")
		s.Items.arrange(s.player, { Sidearm = 1, Rifle = 1, Flashlight = 3 })
		s.Items.arrange(s.player, { Sidearm = 4 })
		t.eq(where(), "2 3 6 -", "a save that makes no sense changes nothing")
		s.find("Crowbar")
		s.Items.arrange(s.player, { Sidearm = 3, Rifle = 2, Flashlight = 1 })
		t.eq(where(), "3 2 1 4", "as it was saved")
	end)

	t.test("a slot is dragged onto another, or its number held while another is pressed", function()
		local s = withHud()
		local world = s.world
		local input = world.services.UserInputService
		local V, V2 = Vector3, roblox.Vector2
		s.find("Crowbar")
		s.find("KeyCard")
		for index = 1, 6 do
			local button = s.gui.Hotbar["Slot" .. index]
			button.AbsolutePosition, button.AbsoluteSize = V2.new((index - 1) * 66, 500), V2.new(60, 60)
		end
		s.gui.Hotbar.AbsolutePosition = V2.new(0, 500)
		local function slots()
			local list = {}
			for _, thing in s.carried() do
				list[thing.slot] = thing.kind
			end
			return `{list[1] or "-"} {list[2] or "-"} {list[3] or "-"}`
		end
		local function drag(from, to)
			local touch = { UserInputType = roblox.Enum.UserInputType.Touch, Position = V.new(from * 66 - 30, 530, 0) }
			s.gui.Hotbar["Slot" .. from].InputBegan:Fire(touch)
			touch.Position = V.new(to * 66 - 30, 525, 0)
			input.InputChanged:Fire(touch)
			local shows = s.gui.Hotbar.Slot3.Visible
			input.InputEnded:Fire(touch)
			s.gui.Hotbar["Slot" .. from].Activated:Fire()
			world.run(0.5)
			return shows
		end
		t.eq(s.gui.Hotbar.Slot3.Visible, false)
		local out = s.out()
		t.eq(drag(1, 2), true, "the empty ones show meanwhile")
		t.eq(slots(), "KeyCard Crowbar -")
		t.eq(s.gui.Hotbar.Slot3.Visible, false)
		t.eq(s.out(), out, "a drag is not a tap")
		drag(1, 3)
		t.eq(slots(), "- Crowbar KeyCard")
		local keys = world.services.ReplicatedStorage.Items
		keys.Slot2.Pressed:Fire()
		world.run(0.2)
		keys.Slot3.Pressed:Fire()
		keys.Slot2.Released:Fire()
		keys.Slot3.Released:Fire()
		world.run(0.6)
		t.eq(slots(), "- Crowbar KeyCard", "quick hands move nothing")
		keys.Slot2.Pressed:Fire()
		world.run(0.6)
		t.eq(s.gui.Hotbar.Slot1.Visible, true)
		keys.Slot1.Pressed:Fire()
		keys.Slot2.Released:Fire()
		world.run(0.5)
		t.eq(slots(), "Crowbar - KeyCard")
		t.eq(s.gui.Hotbar.Slot2.Visible, false)
	end)

	t.test("what is found never takes the place of what everybody has", function()
		local s = setup()
		s.Items.issue("Flashlight")
		s.Items.issue("Sidearm")
		s.player.Character.Humanoid.Died:Fire()
		s.world.run(0.5)
		s.find("Crowbar")
		t.eq(s.carried()[1].slot, 3)
	end)
end
