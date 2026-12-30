--!strict
-- Big decoration between the camera and the player turns see-through. It has no collision, so the camera
-- scripts do not move away from it by themselves.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local PLAZA = { "StampStand", "Stall" }
local CLEAR = 0.8 -- transparency of a thing in the way
local SPEED = 8 -- per second
local MARGIN = 0.75 -- studs around the thing, so the camera never cuts into it
local HEAD = Vector3.new(0, 1.5, 0)

-- boxes: what must not lie on the line of sight; shown: what fades then
type Thing = { boxes: { BasePart }, shown: { BasePart }, faded: number }

local player = Players.LocalPlayer
local plaza: { Thing } = {}
local summit: Instance? = nil
local belfry: Thing? = nil

local SeeThrough = {}

-- Whether the line from a to b passes through the box of the part.
local function crosses(part: BasePart, a: Vector3, b: Vector3): boolean
	local from, to = part.CFrame:PointToObjectSpace(a), part.CFrame:PointToObjectSpace(b)
	local half = part.Size / 2 + Vector3.one * MARGIN
	local way = to - from
	local enter, leave = 0, 1
	for _, axis in { "X", "Y", "Z" } do
		local at, step, limit = (from :: any)[axis], (way :: any)[axis], (half :: any)[axis]
		if math.abs(step) < 1e-6 then
			if math.abs(at) > limit then
				return false
			end
		else
			local t1, t2 = (-limit - at) / step, (limit - at) / step
			enter = math.max(enter, math.min(t1, t2))
			leave = math.min(leave, math.max(t1, t2))
			if enter > leave then
				return false
			end
		end
	end
	return true
end

local function visible(model: Instance): { BasePart }
	local parts = {}
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") and part.Transparency < 1 then
			table.insert(parts, part)
		end
	end
	return parts
end

local function readPlaza()
	local lobby = Workspace:FindFirstChild("Lobby")
	local place = lobby and lobby:FindFirstChild("Plaza")
	if not place then
		return
	end
	for _, name in PLAZA do
		local model = place:FindFirstChild(name)
		local parts = if model then visible(model) else {}
		if #parts > 0 then
			table.insert(plaza, { boxes = parts, shown = parts, faded = 0 })
		end
	end
end

-- The posts are single boxes; the open arch between them must not count.
local function readSummit()
	local tower = Workspace:FindFirstChild("Tower")
	local found = tower and tower:FindFirstChild("Summit")
	local bell = found and found:FindFirstChild("Bell")
	if bell == summit then
		return
	end
	summit, belfry = bell, nil
	if not bell then
		return
	end
	local posts, looks = {}, {}
	for _, part in bell:GetChildren() do
		if part:IsA("BasePart") then
			if part.Name == "Post" then
				table.insert(posts, part)
			end
			if part.Name == "BelfryLook" or (part.Name == "Post" and part.Transparency < 1) then
				table.insert(looks, part)
			end
		end
	end
	if #posts > 0 and #looks > 0 then
		belfry = { boxes = posts, shown = looks, faded = 0 }
	end
end

local function step(thing: Thing, eye: Vector3, head: Vector3?, dt: number)
	local goal = 0
	if head then
		for _, box in thing.boxes do
			if crosses(box, eye, head) then
				goal = CLEAR
				break
			end
		end
	end
	if thing.faded == goal then
		return
	end
	local move = SPEED * dt
	thing.faded += math.clamp(goal - thing.faded, -move, move)
	for _, part in thing.shown do
		part.LocalTransparencyModifier = thing.faded
	end
end

function SeeThrough.init() end

function SeeThrough.start()
	local nextRead = 0
	RunService.PreRender:Connect(function(dt)
		local camera = Workspace.CurrentCamera
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if not camera then
			return
		end
		local now = os.clock()
		if now >= nextRead then
			nextRead = now + 1
			if #plaza == 0 then
				readPlaza()
			end
			readSummit()
		end
		local eye = camera.CFrame.Position
		local head = if root and root:IsA("BasePart") then root.Position + HEAD else nil
		for _, thing in plaza do
			step(thing, eye, head, dt)
		end
		if belfry then
			step(belfry, eye, head, dt)
		end
	end)
end

return SeeThrough
