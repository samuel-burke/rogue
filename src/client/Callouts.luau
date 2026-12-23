--!strict
-- Buttons for a player without a voice, beside the panel of any game for two. A
-- press sends one short word, which shows big at the top of the partner's panel
-- with a sound. The words are in shared/Callouts.luau.
--
-- They sit in the empty space left and right of the panel, where thumbs are on a
-- phone, so nothing in the game itself is covered. A gamepad picks one with the
-- bumpers and sends it with the right trigger.

local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Kit = require(script.Parent.ScreenKit)
local Sounds = require(script.Parent.Sounds)
local Words = require(ReplicatedStorage.Shared.Callouts)

local GAP = 6
local TALL, WIDE = 48, 116
local NARROWEST = 84 -- the thinnest a button may be before they go under the panel
local SHOW_SECONDS = 2.4
local FLASH_SECONDS = 0.18

type Item = { id: number, kind: string }

local Callouts = {}

-- `frame` is the panel, `marker` the first console's. Gives back a function that
-- stops it all.
function Callouts.start(gui: ScreenGui, frame: Frame, marker: Instance?, item: Item, side: number, send: (string, any?) -> ()): () -> ()
	local isPad = UserInputService.PreferredInput == Enum.PreferredInput.Gamepad
	local holder = Kit.frame(gui, 0, 0, 0, 0, Kit.INK, 1)
	holder.Name = "Callouts"
	local buttons: { { button: TextButton, stroke: UIStroke } } = {}
	local words: { string } = {}
	local picked = 1
	local sentAt = -10
	local connections: { RBXScriptConnection } = {}
	local isStopped = false

	-- The partner's word, over the title, which nobody needs by now.
	local banner = Kit.frame(frame, 6, 4, 360, 60, Kit.AMBER)
	banner.Name = "Heard"
	banner.Visible = false
	banner.ZIndex = 30
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 6)
	corner.Parent = banner
	local heard = Kit.centered(banner, 8, 0, 344, 60, 44, Kit.INK)
	heard.ZIndex = 31
	Kit.fit(heard)

	local function say(index: number)
		if isStopped or not words[index] or os.clock() - sentAt < Words.REST then
			return
		end
		sentAt = os.clock()
		-- The word itself, not its place: the list may be another one by the time
		-- this arrives.
		send("Call", words[index])
		Sounds.play("Tap")
		local entry = buttons[index]
		entry.button.BackgroundColor3 = Kit.CYAN
		task.delay(FLASH_SECONDS, function()
			entry.button.BackgroundColor3 = Kit.ROW
		end)
	end

	local function mark()
		for index, entry in buttons do
			local isPicked = isPad and index == picked
			entry.stroke.Color = if isPicked then Kit.WHITE else Kit.CYAN
			entry.stroke.Transparency = if isPicked then 0 else 0.6
			entry.stroke.Thickness = if isPicked then 3 else 1
		end
	end

	-- Half on each side of the panel, or in rows under it on a tall screen.
	local function lay()
		local size, panel = gui.AbsoluteSize, frame.AbsoluteSize
		local side_ = (size.X - panel.X) / 2 - GAP * 2
		local isBeside = side_ >= NARROWEST
		local half = math.ceil(#words / 2)
		for index, entry in buttons do
			if isBeside then
				local width = math.min(side_, WIDE)
				local row = (index - 1) % half
				local top = size.Y / 2 - (half * (TALL + GAP) - GAP) / 2
				local x = if index <= half then size.X / 2 - panel.X / 2 - GAP - width else size.X / 2 + panel.X / 2 + GAP
				entry.button.Position = UDim2.fromOffset(x, top + row * (TALL + GAP))
				entry.button.Size = UDim2.fromOffset(width, TALL)
			else
				local width = (panel.X + GAP) / 5 - GAP
				local column, row = (index - 1) % 5, (index - 1) // 5
				local x = size.X / 2 - panel.X / 2 + column * (width + GAP)
				entry.button.Position = UDim2.fromOffset(x, size.Y / 2 + panel.Y / 2 + GAP + row * (TALL + GAP))
				entry.button.Size = UDim2.fromOffset(width, TALL)
			end
		end
	end

	-- The words change in some games, as the letters do in the code lock.
	local function refresh()
		local text = if marker then marker:GetAttribute("Duo") else nil
		local picture = if type(text) == "string" and text ~= "" then HttpService:JSONDecode(text) else nil
		if picture and picture.id ~= item.id then
			picture = nil
		end
		local latest = Words.words(item.kind, side, picture)
		if table.concat(latest, ",") == table.concat(words, ",") then
			return
		end
		local isSameCount = #latest == #words
		words = latest
		if not isSameCount then
			for _, entry in buttons do
				entry.button:Destroy()
			end
			table.clear(buttons)
			for index in words do
				local button, stroke = Kit.button(holder, 0, 0, WIDE, TALL, 20, function()
					say(index)
				end)
				button.BackgroundTransparency = 0.25
				button.Selectable = false -- the game keeps the gamepad
				Kit.fit(button :: any)
				buttons[index] = { button = button, stroke = stroke }
			end
			picked = math.clamp(picked, 1, math.max(#words, 1))
			lay()
		end
		for index, entry in buttons do
			entry.button.Text = words[index]
		end
		mark()
	end

	local shown = 0
	local function hear()
		local text = if marker then marker:GetAttribute("Call" .. (3 - side)) else nil
		if type(text) ~= "string" or text == "" then
			return
		end
		local said = HttpService:JSONDecode(text)
		if said.id ~= item.id then
			return
		end
		shown += 1
		local mine = shown
		heard.Text = said.word
		banner.Visible = true
		Sounds.play("Count")
		task.delay(SHOW_SECONDS, function()
			if shown == mine then
				banner.Visible = false
			end
		end)
	end

	if marker then
		table.insert(connections, marker:GetAttributeChangedSignal("Duo"):Connect(refresh))
		table.insert(connections, marker:GetAttributeChangedSignal("Call" .. (3 - side)):Connect(hear))
	end
	table.insert(connections, gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(lay))
	table.insert(connections, frame:GetPropertyChangedSignal("AbsoluteSize"):Connect(lay))
	table.insert(connections, UserInputService.InputBegan:Connect(function(input: InputObject)
		if #words == 0 then
			return
		elseif input.KeyCode == Enum.KeyCode.ButtonL1 then
			isPad, picked = true, (picked - 2) % #words + 1
			mark()
		elseif input.KeyCode == Enum.KeyCode.ButtonR1 then
			isPad, picked = true, picked % #words + 1
			mark()
		elseif input.KeyCode == Enum.KeyCode.ButtonR2 then
			say(picked)
		end
	end))
	refresh()

	return function()
		if isStopped then
			return
		end
		isStopped = true
		for _, connection in connections do
			connection:Disconnect()
		end
		table.clear(connections)
		holder:Destroy()
	end
end

return Callouts
