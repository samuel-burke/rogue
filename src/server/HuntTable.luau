--!strict
-- What lies on the command table in the middle of the hall, in front of its computer: the
-- code book (client/CodeBook.luau writes the page), with a lamp that is lit while somebody
-- is on the phone, and a clock.
--
-- A low table without the computer used to take its place on a hunting day, so that
-- nothing stood before the big wall. Samuel, Dec 24: "I think the main computer on the
-- middle desk should come back." So it stays, all the time (client/Screens.luau has what
-- is on it).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Shared.Config)
local Kit = require(script.Parent.DecorKit)

local COVER, LEAVES, PAPER = Color3.fromRGB(92, 34, 30), Color3.fromRGB(190, 182, 160), Color3.fromRGB(226, 218, 196)

local HuntTable = {}

local function build(room: Instance): Model
	local model = Instance.new("Model")
	model.Name = "HuntTable"
	local center = Vector3.new(Config.TablePosition.X, 0, Config.TablePosition.Z)
	-- Open and a little raised at the back, so it is read from in front of the table.
	local book = CFrame.new(center + Vector3.new(0, 4.02, 2.9)) * CFrame.Angles(math.rad(20), 0, 0)
	Kit.part(model, "BookStand", Vector3.new(3.2, 0.12, 0.5), book * CFrame.new(0, -0.42, -0.6), Kit.DARK)
	Kit.part(model, "BookCover", Vector3.new(3.75, 0.09, 2.55), book * CFrame.new(0, -0.1, 0), COVER)
	Kit.part(model, "BookLeaves", Vector3.new(3.6, 0.12, 2.42), book * CFrame.new(0, -0.02, 0), LEAVES)
	-- What is written on the top of a part runs along its Z, so the page lies turned.
	local page = Kit.part(model, "CodePage", Vector3.new(2.3, 0.04, 3.45), book * CFrame.new(0, 0.05, 0) * CFrame.Angles(0, math.rad(-90), 0), PAPER)
	page.CanQuery = true
	for index = 1, 7 do
		local ring = Kit.part(model, "BookRing", Vector3.new(0.1, 0.14, 0.14), book * CFrame.new(-1.8, 0.03, (index - 4) * 0.32), Kit.METAL)
		ring.Shape = Enum.PartType.Cylinder
	end
	-- The clock beside it (client/CodeBook.luau): what time it is, and with somebody on the
	-- phone the line and the time of the call. Samuel, Dec 25: "Is there a way to tell the
	-- time for the code book?"
	local face = CFrame.new(center + Vector3.new(-2.75, 4.02, 2.35)) * CFrame.Angles(0, math.rad(14), 0) * CFrame.Angles(math.rad(-12), 0, 0)
	Kit.metal(Kit.part(model, "ClockCase", Vector3.new(1.62, 0.78, 0.34), face, Kit.DARK))
	Kit.part(model, "ClockFace", Vector3.new(1.46, 0.62, 0.04), face * CFrame.new(0, 0, 0.17), Color3.fromRGB(10, 11, 12))
	local foot = center + Vector3.new(2.45, 3.62, 2.2)
	Kit.metal(Kit.rod(model, "LampStem", foot, foot + Vector3.new(0, 0.95, 0), 0.09, Kit.DARK))
	Kit.metal(Kit.rod(model, "LampArm", foot + Vector3.new(0, 0.95, 0), foot + Vector3.new(-0.75, 0.98, 0.35), 0.08, Kit.DARK))
	Kit.neon(Kit.part(model, "CodeLamp", Vector3.new(0.6, 0.09, 0.26), CFrame.new(foot + Vector3.new(-0.95, 0.93, 0.42)), Kit.GLOW))
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "CodeBookPrompt"
	prompt.ActionText = "READ"
	prompt.ObjectText = "CODE BOOK"
	prompt.MaxActivationDistance = 9
	prompt.RequiresLineOfSight = false
	prompt.Enabled = false
	prompt.Parent = page
	model.Parent = room
	return model
end

function HuntTable.setup(room: Instance, round: Instance)
	local made = build(room)
	local prompt = made:FindFirstChild("CodeBookPrompt", true) :: ProximityPrompt
	local function read()
		-- Between two days there is no page to read.
		prompt.Enabled = (round:GetAttribute("Hunt") or "") ~= ""
	end
	round:GetAttributeChangedSignal("Hunt"):Connect(read)
	read()
end

return HuntTable
