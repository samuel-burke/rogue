--!strict
-- The hotbar: a picture of each thing you carry, and one for the extinguisher
-- while you have it. Empty slots are not shown. A number key or a tap takes that one out, and
-- the same again puts it away. With a thumb that is the only way: the round buttons
-- are for what has no slot (a crate, a mug) and for DROP. In a car the bar is small and
-- higher up, so it can still be seen. Also what a thing is for, and where the one in the
-- hand goes. Nothing here runs every frame.
--
-- Things can change places: drag one onto another with a thumb or with the pointer (Left Alt,
-- Pointer.luau), or hold its number and press another. The empty places show while that goes on.
--
-- From the server (server/Hands.luau): `InHand`, `Load`, `Carrying` and `Can`.

local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Gunplay = require(ReplicatedStorage.Shared.Gunplay)
local ItemKinds = require(ReplicatedStorage.Shared.ItemKinds)
local Skins = require(ReplicatedStorage.Shared.Skins)
local Kit = require(script.Parent.ScreenKit)
local Sounds = require(script.Parent.Sounds)
local View = require(script.Parent.View)

local WHITE = Color3.fromRGB(235, 245, 255)
local INK = Color3.fromRGB(10, 13, 18)
local RED = Color3.fromRGB(255, 70, 45)

local SLOT, GAP = 60, 6
local CAN = ItemKinds.Slots + 1 -- the extinguisher's place, after the slots
local RIDING = 0.7 -- how big the bar is in a car
local USE_SECONDS = 6 -- how long a new thing says what it is for
local DRAG = 14 -- pixels before a press on a slot is a drag
local HOLD = 0.4 -- seconds a number is down before the next one changes places with it. Quick hands overlap less
local LINE = 0.75 -- how clear the edge of a slot is that is not in the hand

local player = Players.LocalPlayer

local ItemsHud = {}
-- Drinks from the mug in the hand. Set by Comforts.luau.
ItemsHud.sip = nil :: (() -> ())?

-- Square, or as round as a thumb's button.
local function dress(target: GuiObject, isRound: boolean)
	target.BackgroundColor3 = INK
	target.BackgroundTransparency = 0.45
	target.BorderSizePixel = 0
	if isRound then
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(1, 0)
		corner.Parent = target
	end
	local stroke = Instance.new("UIStroke")
	stroke.Color = WHITE
	stroke.Thickness = 1
	stroke.Transparency = LINE
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = target
end

local function words(parent: Instance, position: UDim2, size: UDim2, textSize: number): TextLabel
	local label = Instance.new("TextLabel")
	label.AnchorPoint = Vector2.new(0.5, 1)
	label.Position = position
	label.Size = size
	label.BackgroundTransparency = 1
	label.FontFace = Kit.MEDIUM
	label.TextSize = textSize
	label.TextColor3 = WHITE
	label.TextStrokeTransparency = 0.85 -- just enough to read it against the sky
	label.Parent = parent
	return label
end

local started = false

function ItemsHud.start()
	if started then
		return
	end
	started = true

	local playerGui = player:WaitForChild("PlayerGui")
	local remote = ReplicatedStorage:WaitForChild("ItemsDrop") :: RemoteEvent

	local screen = Instance.new("ScreenGui")
	screen.Name = "ItemsGui"
	screen.ResetOnSpawn = false
	screen.DisplayOrder = 2

	-- The slots. Each shows its own number, so hiding the empty ones moves no key.
	type Slot = { button: TextButton, stroke: UIStroke, view: ViewportFrame, kind: string, own: string? }
	local bar = Instance.new("Frame")
	bar.Name = "Hotbar"
	bar.AnchorPoint = Vector2.new(0.5, 1)
	bar.BackgroundTransparency = 1
	bar.Visible = false
	bar.Parent = screen
	local barScale = Instance.new("UIScale")
	barScale.Parent = bar
	local slots: { Slot } = {}
	for index = 1, CAN do
		local slot = Instance.new("TextButton")
		slot.Name = "Slot" .. index
		slot.Text = ""
		slot.AutoButtonColor = false
		slot.Selectable = false
		slot.Position = UDim2.fromOffset((index - 1) * (SLOT + GAP), 0)
		slot.Size = UDim2.fromOffset(SLOT, SLOT)
		slot:SetAttribute("Keyed", true) -- no need for the pointer (Pointer.luau)
		dress(slot, false)
		slot.Parent = bar
		local view = Instance.new("ViewportFrame")
		view.BackgroundTransparency = 1
		view.Size = UDim2.new(1, -8, 1, -8)
		view.Position = UDim2.fromOffset(4, 4)
		view.Ambient = Color3.fromRGB(150, 155, 165)
		view.LightColor = Color3.fromRGB(255, 250, 240)
		view.LightDirection = Vector3.new(-1, -2, -1)
		view.Parent = slot
		local number = words(slot, UDim2.new(0, 10, 0, 18), UDim2.fromOffset(16, 16), 12)
		number.Text = tostring(index)
		number.ZIndex = 2
		-- And of a gun, the rounds besides what is in it.
		local rounds = words(slot, UDim2.new(1, -19, 1, -10), UDim2.fromOffset(34, 14), 12)
		rounds.Name = "Rounds"
		rounds.TextXAlignment = Enum.TextXAlignment.Right
		rounds.ZIndex = 2
		rounds.Text = ""
		slots[index] = { button = slot, stroke = slot:FindFirstChildOfClass("UIStroke") :: UIStroke, view = view, kind = "" }
	end
	-- How full the extinguisher is, along the bottom of its slot.
	local gauge = Instance.new("Frame")
	gauge.BackgroundColor3 = WHITE
	gauge.BorderSizePixel = 0
	gauge.AnchorPoint = Vector2.new(0, 1)
	gauge.Position = UDim2.new(0, 6, 1, -5)
	gauge.ZIndex = 2
	gauge.Parent = slots[CAN].button
	local name = words(screen, UDim2.new(0.5, 0, 1, 0), UDim2.fromOffset(320, 18), 15)
	name.FontFace = Kit.BOLD
	local hint = words(screen, UDim2.new(0.5, 0, 1, -14), UDim2.fromOffset(150, 32), 13)
	hint.AnchorPoint = Vector2.new(0, 1)
	hint.TextXAlignment = Enum.TextXAlignment.Left
	hint.TextTransparency = 0.25
	local notice = words(screen, UDim2.new(0.5, 0, 1, -94), UDim2.fromOffset(360, 18), 15)
	notice.Visible = false

	-- These sit over the run button, clear of the jump button (View.luau).
	local function thumb(title: string): TextButton
		local button = Instance.new("TextButton")
		button.Name = title
		button.Text = title
		button.AnchorPoint = Vector2.new(0.5, 0.5)
		button.Size = UDim2.fromOffset(58, 58)
		button.TextColor3 = WHITE
		button.TextSize = 13
		button.FontFace = Kit.MEDIUM
		button.Visible = false
		dress(button, true)
		button.Parent = screen
		View.placeThumb(screen, button, title)
		return button
	end
	local dropButton = thumb("DROP")
	local awayButton = thumb("AWAY")
	screen.Parent = playerGui

	local context = Instance.new("InputContext")
	context.Name = "Items"
	context.Priority = 900
	context.Sink = false
	local function press(title: string, keys: { Enum.KeyCode }, act: () -> (), button: TextButton?, letGo: (() -> ())?)
		local action = Instance.new("InputAction")
		action.Name = title
		action.Type = Enum.InputActionType.Bool
		for _, key in keys do
			local binding = Instance.new("InputBinding")
			binding.KeyCode = key
			binding.Parent = action
		end
		if button then
			local touch = Instance.new("InputBinding")
			touch.UIButton = button
			touch.Parent = action
		end
		action.Parent = context
		action.Pressed:Connect(act)
		if letGo then
			action.Released:Connect(letGo)
		end
	end
	context.Parent = ReplicatedStorage

	-- `own` is what everybody has. It cannot be dropped.
	type Thing = { kind: string, title: string, slot: number, hand: boolean?, own: boolean? }
	local names: { Thing } = {}
	local lastOut = 0 -- the place that was in the hand last, for taking it out again

	-- A mini game has the number keys to itself, and so do a seat and a scene.
	local function isFree(): boolean
		return not (player:GetAttribute("InPanel") or player:GetAttribute("InScene") or player:GetAttribute("InCar"))
	end
	-- The extinguisher answers to the hazards (server/Hazards.luau).
	local function askHazards(action: string)
		local round = ReplicatedStorage:FindFirstChild("Round")
		local hazards = round and round:FindFirstChild("HazardAction")
		if hazards and hazards:IsA("RemoteEvent") then
			hazards:FireServer(action)
		end
	end
	local function isFull(place: number): boolean
		if place == CAN then
			return player:GetAttribute("Can") ~= nil
		end
		for _, thing in names do
			if thing.slot == place then
				return true
			end
		end
		return false
	end
	-- The place that is in the hand. 0 is none of these.
	local function placeInHand(): number
		if player:GetAttribute("InHand") == "Extinguisher" then
			return CAN
		end
		for _, thing in names do
			if thing.hand then
				return thing.slot
			end
		end
		return 0
	end
	-- In the hand, and theirs for good.
	local function isOwn(): boolean
		for _, thing in names do
			if thing.hand then
				return thing.own == true
			end
		end
		return false
	end
	local function putAway()
		remote:FireServer("Away")
	end
	local function takeOut(place: number)
		if not isFull(place) or player:GetAttribute("Load") then
			return
		elseif place == CAN then
			askHazards("TakeOut")
		else
			remote:FireServer(place)
		end
	end
	-- What PUT AWAY says, and does. Nil when there is nothing to do.
	local function nextStep(): string?
		if player:GetAttribute("Load") then
			return "PUT DOWN"
		elseif player:GetAttribute("InHand") == "Mug" then
			return "PUT DOWN"
		elseif player:GetAttribute("InHand") then
			return "PUT AWAY"
		elseif #names > 0 or isFull(CAN) then
			return "TAKE OUT"
		end
		return nil
	end
	local say: (words: string) -> ()
	local function choose(place: number)
		if player:GetAttribute("InCar") and not player:GetAttribute("InScene") and isFull(place) then
			local human = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
			local seat = human and human.SeatPart
			-- A passenger's gun comes out by itself (Sidearm.luau).
			say(if seat and seat:IsA("VehicleSeat") and not (Gunplay.hasHandFree(seat) and slots[place].kind == "Sidearm") then "Both hands on the wheel" elseif slots[place].kind == "Sidearm" then "It comes out when there is something to shoot" else "Not in here")
		elseif not isFree() then
			return
		elseif place == placeInHand() then
			putAway()
		else
			takeOut(place)
		end
	end
	-- The next full place to the left or right. Past the end, from the other side.
	local function turn(by: number)
		local from = placeInHand()
		if not isFree() then
			return
		elseif from == 0 then
			from = if by > 0 then 0 else CAN + 1
		end
		for step = 1, CAN do
			local place = (from - 1 + by * step) % CAN + 1
			if place ~= from and isFull(place) then
				takeOut(place)
				return
			end
		end
	end
	-- CHANGING PLACES
	type Drag = { input: InputObject, from: number, at: Vector3, isOn: boolean }
	local drag: Drag? = nil
	local lifted: number? = nil -- the place that is being moved
	local downKey, downAt, droppedAt = 0, 0, 0
	local lay: () -> ()
	local function mayMove(place: number): boolean
		return place ~= CAN and isFree() and isFull(place)
	end
	local function swapWith(place: number)
		local from = lifted
		lifted = nil
		downKey = 0
		if from and from ~= place and place ~= CAN then
			remote:FireServer("Move", from, place)
			Sounds.play("PickUp")
		end
		lay()
	end
	-- The place under this point of the screen, with a little room round it.
	local function placeAt(at: Vector3): number?
		for index, slot in slots do
			local corner, size = slot.button.AbsolutePosition, slot.button.AbsoluteSize
			if index ~= CAN and index ~= lifted and at.X >= corner.X - GAP / 2 and at.X <= corner.X + size.X + GAP / 2 and at.Y >= corner.Y - 30 and at.Y <= corner.Y + size.Y + 30 then
				return index
			end
		end
		return nil
	end
	UserInputService.InputChanged:Connect(function(input: InputObject)
		local current = drag
		if not current or (input ~= current.input and not (input.UserInputType == Enum.UserInputType.MouseMovement and current.input.UserInputType == Enum.UserInputType.MouseButton1)) then
			return
		end
		if not current.isOn and (input.Position - current.at).Magnitude > DRAG then
			current.isOn = true
			lifted = current.from
			lay()
		end
		if current.isOn then
			-- It goes with the finger.
			local button = slots[current.from].button
			local corner = bar.AbsolutePosition
			button.Position = UDim2.fromOffset(input.Position.X - corner.X - SLOT / 2, input.Position.Y - corner.Y - SLOT / 2)
		end
	end)
	UserInputService.InputEnded:Connect(function(input: InputObject)
		local current = drag
		if not current or input ~= current.input then
			return
		end
		drag = nil
		if current.isOn then
			droppedAt = os.clock()
			swapWith(placeAt(input.Position) or current.from)
		end
	end)

	UserInputService.WindowFocusReleased:Connect(function()
		drag, lifted, downKey = nil, nil, 0
		lay()
	end)

	press("Drop", { Enum.KeyCode.Backspace, Enum.KeyCode.DPadDown }, function()
		if not isFree() then
			return
		elseif player:GetAttribute("Load") then
			putAway()
		elseif player:GetAttribute("InHand") == "Mug" then
			-- On a keyboard a click drinks (Comforts.luau), and this key lets go as ever.
			if UserInputService.PreferredInput == Enum.PreferredInput.KeyboardAndMouse then
				putAway()
			elseif ItemsHud.sip then
				ItemsHud.sip()
			end
		elseif placeInHand() == CAN then
			askHazards("PutBack")
		elseif placeInHand() > 0 and not isOwn() then
			remote:FireServer()
		end
	end, dropButton)
	press("Away", { Enum.KeyCode.Z, Enum.KeyCode.DPadUp }, function()
		local step = if isFree() then nextStep() else nil
		if step == "TAKE OUT" then
			local place = lastOut
			for index = 1, CAN do
				if isFull(place) then
					break
				end
				place = index
			end
			takeOut(place)
		elseif step then
			putAway()
		end
	end, awayButton)
	for index, key in { Enum.KeyCode.One, Enum.KeyCode.Two, Enum.KeyCode.Three, Enum.KeyCode.Four, Enum.KeyCode.Five, Enum.KeyCode.Six, Enum.KeyCode.Seven } do
		press("Slot" .. index, { key }, function()
			if lifted and lifted ~= index and not drag then
				swapWith(index)
				return
			end
			downAt = os.clock()
			local mine = downAt
			downKey = index
			choose(index)
			task.delay(HOLD, function()
				if downKey == index and downAt == mine and not drag and mayMove(index) then
					lifted = index
					lay()
				end
			end)
		end, nil, function()
			if downKey == index then
				downKey = 0
				if lifted == index and not drag then
					lifted = nil
					lay()
				end
			end
		end)
		local button = slots[index].button
		button.InputBegan:Connect(function(input: InputObject)
			if (input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1) and not drag and mayMove(index) then
				drag = { input = input, from = index, at = input.Position, isOn = false }
			end
		end)
		button.Activated:Connect(function()
			if os.clock() - droppedAt > 0.15 then
				choose(index)
			end
		end)
	end
	press("Before", { Enum.KeyCode.DPadLeft }, function()
		turn(-1)
	end)
	press("After", { Enum.KeyCode.DPadRight }, function()
		turn(1)
	end)

	-- The thing itself, seen from a little above.
	local function picture(slot: Slot, kind: string)
		-- A legendary gun can be a model of its own.
		local skin = if table.find(Skins.GUNS, kind) then Skins.get(player:GetAttribute(Skins.attribute(kind))) else nil
		local own = (skin and skin.model) or ""
		if slot.kind == kind and slot.own == own then
			return
		end
		slot.kind, slot.own = kind, own
		slot.view:ClearAllChildren()
		local info = if kind == "Extinguisher" then ItemKinds.Extinguisher else ItemKinds.Kinds[kind]
		if not info then
			return
		end
		local model = Instance.new("Model")
		-- The model of it, if it has been uploaded (server/Props.luau).
		local shared = ReplicatedStorage:FindFirstChild("HandModels")
		local made = shared and (shared:FindFirstChild(own .. "Prop") or shared:FindFirstChild((ItemKinds.Models[kind] or kind) .. "Prop") or shared:FindFirstChild(kind .. "Prop"))
		if made then
			local copy = made:Clone() :: Model
			if info.gun then
				copy:PivotTo(info.gun.rest * copy:GetPivot())
			end
			copy.Parent = model
		end
		for _, spec in if made then {} else info.pieces do
			local p = Instance.new("Part")
			p.Size = spec.size
			p.CFrame = if info.gun then info.gun.rest * spec.at else spec.at
			p.Color = spec.color
			p.Material = Enum.Material.SmoothPlastic
			if spec.shape then
				p.Shape = spec.shape
			end
			p.Parent = model
		end
		model.Parent = slot.view
		local middle, size = model:GetBoundingBox()
		local camera = Instance.new("Camera")
		camera.FieldOfView = 30
		camera.CFrame = CFrame.lookAt(middle.Position + Vector3.new(0.55, 0.75, 1).Unit * size.Magnitude * 1.75, middle.Position)
		camera.Parent = slot.view
		slot.view.CurrentCamera = camera
	end

	-- Where the thing in the hand goes: a small tag on the nearest place.
	local pointer = Instance.new("BillboardGui")
	pointer.Name = "ItemPointer"
	pointer.AlwaysOnTop = true
	pointer.ResetOnSpawn = false
	pointer.Size = UDim2.fromOffset(150, 40)
	pointer.StudsOffsetWorldSpace = Vector3.new(0, 1.6, 0)
	pointer.Enabled = false
	local tag = Instance.new("TextLabel")
	tag.Size = UDim2.fromScale(1, 1)
	tag.BackgroundTransparency = 1
	tag.FontFace = Kit.MEDIUM
	tag.TextSize = 14
	tag.TextColor3 = WHITE
	tag.TextStrokeTransparency = 0.8
	tag.Parent = pointer
	pointer.Parent = playerGui

	local function inHand(): Thing?
		for _, thing in names do
			if thing.hand then
				return thing
			end
		end
		return nil
	end

	local function point()
		local thing = inHand()
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local best: BasePart?, nearest = nil, math.huge
		if thing and root and root:IsA("BasePart") and not player:GetAttribute("InPanel") and not player:GetAttribute("InScene") then
			for _, spot in CollectionService:GetTagged("ItemUse") do
				if spot:IsA("BasePart") and spot:GetAttribute("Kind") == thing.kind then
					local distance = (spot.Position - root.Position).Magnitude
					if distance < nearest then
						best, nearest = spot, distance
					end
				end
			end
		end
		pointer.Adornee = best
		pointer.Enabled = best ~= nil and nearest > 6
		if best then
			tag.Text = `{thing.title}  {math.round(nearest)}`
		end
	end

	-- Fitting a kit is only offered to somebody who has one.
	local function offerKit()
		local hasKit = false
		for _, thing in names do
			hasKit = hasKit or thing.kind == "RepairKit"
		end
		for _, prompt in CollectionService:GetTagged("KitPrompt") do
			if prompt:IsA("ProximityPrompt") then
				prompt.Enabled = hasKit
			end
		end
	end

	local usesUntil = 0
	local newest: { title: string }? = nil -- what the words above the bar are about

	-- Puts the bar along the bottom, or away when something else has the screen.
	lay = function()
		if lifted and not mayMove(lifted) then
			lifted, drag = nil, nil
		end
		local preferred = UserInputService.PreferredInput
		local isTouch = preferred == Enum.PreferredInput.Touch
		local can = player:GetAttribute("Can")
		local step = nextStep()
		local place = placeInHand()
		local isRiding = player:GetAttribute("InCar") == true and not player:GetAttribute("InPanel") and not player:GetAttribute("InScene")
		local isUp = (isFree() or isRiding) and (#names > 0 or can ~= nil)
		local isNew = os.clock() < usesUntil
		-- In a car, over GET OUT and the line of the tank (CarControls.luau).
		local base = if isRiding then (if isTouch then 82 else 102) elseif isTouch then 6 else 12
		barScale.Scale = if isRiding then RIDING else 1
		local isWanted = player:GetAttribute("GunWanted") == true
		bar.Visible = isUp
		bar.Position = UDim2.new(0.5, 0, 1, -base)
		gauge.Size = UDim2.fromOffset((SLOT - 12) * (if type(can) == "number" then can else 0), 2)
		local shown = 0
		for index, slot in slots do
			local mine = if index == CAN and can ~= nil then "Extinguisher" else ""
			for _, thing in names do
				if thing.slot == index then
					mine = thing.kind
				end
			end
			picture(slot, mine)
			local spare = player:GetAttribute("Spare" .. mine)
			local rounds = slot.button:FindFirstChild("Rounds") :: TextLabel
			rounds.Text = if type(spare) == "number" and spare < 10000 then tostring(spare) else ""
			rounds.TextColor3 = if spare == 0 then RED else WHITE
			-- While something is being moved, the empty places show too.
			local isPlace = mine ~= "" or (lifted ~= nil and index ~= CAN)
			slot.button.Visible = isPlace
			slot.button.ZIndex = if index == lifted then 3 else 1
			if isPlace then
				slot.button.Position = UDim2.fromOffset(shown * (SLOT + GAP), if index == lifted then -10 else 0)
				shown += 1
			end
			local isHeld = if lifted then index == lifted else index == place
			slot.stroke.Transparency = if isHeld then 0.1 else LINE
			slot.button.BackgroundTransparency = if isHeld then 0.2 else 0.55
			slot.view.ImageTransparency = if isRiding then 0.35 else 0
			-- Something is near to shoot at, and the gun is on the belt.
			local isCalling = isWanted and mine == "Rifle" and not isHeld
			slot.stroke.Color = if isCalling then RED else WHITE
			if isCalling then
				slot.stroke.Transparency = 0
			end
		end
		bar.Size = UDim2.fromOffset(math.max(shown * (SLOT + GAP) - GAP, 0), SLOT)
		name.Visible = isUp and isNew and not isRiding
		if newest then
			name.Text = newest.title
		end
		if isTouch then
			name.Position = UDim2.new(0.5, 0, 1, -base - SLOT - 12)
		else
			-- Left of the bar, as the keys are right of it: above it is where the
			-- game says what to do.
			local x = -bar.Size.X.Offset / 2 - 10 - 160
			name.Position = UDim2.new(0.5, x, 1, -base - SLOT / 2 + 9)
		end
		name.TextXAlignment = if isTouch then Enum.TextXAlignment.Center else Enum.TextXAlignment.Right
		-- A load has the one button: down is down.
		local mayDrop = step == "PUT AWAY" and place > 0 and not isOwn()
		-- What has a slot is tapped there. This is for what has none.
		awayButton.Visible = isTouch and isFree() and step == "PUT DOWN"
		awayButton.Text = string.gsub(step or "", " ", "\n")
		-- A mug has nothing to drop, so the button drinks from it (Comforts.luau).
		local maySip = player:GetAttribute("InHand") == "Mug"
		dropButton.Visible = isTouch and isFree() and (mayDrop or maySip)
		dropButton.Text = if maySip then "SIP" else "DROP"
		local isPad = preferred == Enum.PreferredInput.Gamepad
		hint.Visible = not isTouch and isFree() and step ~= nil
		hint.Position = if isUp
			then UDim2.new(0.5, bar.Size.X.Offset / 2 + 10, 1, -base - SLOT / 2 + 16)
			else UDim2.new(0.5, -30, 1, -base)
		-- A thing's own number takes it out and puts it away. Z is for a load or a mug.
		local awayKey = if isPad then "UP" elseif place > 0 then tostring(place) else "Z"
		hint.Text = `{awayKey}  {step or ""}`
			.. (if maySip then `\n{if isPad then "DOWN" else "CLICK"}  SIP` else "")
			.. (if mayDrop then `\n{if isPad then "DOWN" else "BACKSPACE"}  {if place == CAN then "PUT BACK" else "DROP"}` else "")
		if not isPad and (step == "TAKE OUT" or (step == "PUT AWAY" and place > 0)) then
			hint.Visible = false -- the numbers are on the slots, and nobody has to be told twice
		end
		notice.Position = UDim2.new(0.5, 0, 1, -base - SLOT - (if isRiding then 0 else 44))
	end

	local function explain(thing: { title: string })
		if thing.title == "FLASHLIGHT" or thing.title == "SIDEARM" or thing.title == "RIFLE" or thing.title == "SHOTGUN" then
			usesUntil = 0 -- everybody knows what it is for
			return
		end
		newest = thing
		usesUntil = os.clock() + USE_SECONDS
		task.delay(USE_SECONDS + 0.1, lay)
	end

	local countBefore = 0
	local function refresh()
		local before = #names
		names = {}
		local shared = player:GetAttribute("Carrying")
		if type(shared) == "string" then
			names = HttpService:JSONDecode(shared)
		end
		-- Something new is first in the list, in the hand or not.
		if #names > before then
			explain(names[1])
		end
		offerKit()
		lay()
	end

	-- What is in the hand has changed.
	local heldBefore = 0
	local function swap()
		local place = placeInHand()
		if place ~= 0 then
			lastOut = place
		end
		if place ~= heldBefore then
			if place == CAN then
				explain(ItemKinds.Extinguisher)
			elseif place ~= 0 then
				explain(inHand() :: Thing)
			end
			-- The extinguisher has its own sound (HazardHud.luau), and so does
			-- lifting and dropping (WorldSounds.luau).
			if place ~= CAN and heldBefore ~= CAN and #names == countBefore then
				Sounds.play(if place ~= 0 then "PickUp" else "Drop")
			end
		end
		heldBefore = place
		countBefore = #names
	end

	task.spawn(function()
		while true do
			task.wait(0.25)
			if #names > 0 or pointer.Enabled then
				point()
			end
		end
	end)
	CollectionService:GetInstanceAddedSignal("KitPrompt"):Connect(offerKit)
	player:GetAttributeChangedSignal("Carrying"):Connect(function()
		refresh()
		swap()
		lay()
	end)
	player:GetAttributeChangedSignal("GunWanted"):Connect(lay)
	for _, kind in Skins.GUNS do
		player:GetAttributeChangedSignal(Skins.attribute(kind)):Connect(lay)
	end
	for kind in Gunplay.GUNS do
		player:GetAttributeChangedSignal("Spare" .. kind):Connect(lay)
	end
	for _, name in { "InHand", "Load", "Can" } do
		player:GetAttributeChangedSignal(name):Connect(function()
			swap()
			lay()
		end)
	end
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(lay)
	for _, name in { "InPanel", "InScene", "InCar" } do
		player:GetAttributeChangedSignal(name):Connect(lay)
	end
	refresh()

	local shown = 0
	say = function(message: string)
		shown += 1
		local mine = shown
		notice.Text = message
		notice.Visible = true
		task.delay(1.8, function()
			if shown == mine then
				notice.Visible = false
			end
		end)
	end
	remote.OnClientEvent:Connect(function(message: unknown)
		if type(message) == "string" then
			say(message)
		end
	end)
end

return ItemsHud
