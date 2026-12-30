--!strict
-- Shows the climber which platform comes next: it glows gold, one at a time, up to the goal of the floor and
-- the step out of it. Goes by where the body is, so somebody who fell down is led from there.
-- The lesson uses it on the practice course, and afterwards for the door of the tower.
-- A pointer floats above that platform. While it is out of view, the pointer circles the body and shows the way.
-- The server numbers the platforms (attribute Step, see Server.Tower.Steps).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local TowerGeometry = require(Shared:WaitForChild("TowerGeometry"))
local HUD = script.Parent:WaitForChild("HUD")
local Icons = require(HUD:WaitForChild("Icons"))
local Tokens = require(HUD:WaitForChild("Tokens"))

local GOLD = Color3.fromRGB(255, 184, 28)
local EDGE = Color3.fromRGB(255, 244, 200)
local FAINT, STRONG = 0.6, 0.3 -- fill transparency while pulsing
local PULSE = 0.8 -- per second
local EVERY = 0.1 -- seconds between looks at the ground
local DEPTH = 6 -- how far below the root the ground may be
local LOW = 5 -- a root closer to the deck of the plaza has fallen off the practice course
local DOOR_HEIGHT = 12 -- the pointer hangs in the door
local POINTER = {
	Size = 34,
	Icon = 20,
	Above = 2, -- studs over the platform
	Radius = Vector2.new(0.42, 0.36), -- of the screen height, around the middle: clear of a wide body
	Side = 44, -- closer to an edge than this counts as out of view
	Top = 84, -- the strip and the messages are there
	Follow = 18, -- per second
	Bob = 4, -- pixels
}

local GATE = Config.Lobby.Places.Gate
local DOOR = Vector3.new(GATE.X, Config.Tower.Origin.Y + DOOR_HEIGHT, GATE.Z)

local player = Players.LocalPlayer
local glow: Highlight? = nil
local floor: Instance? = nil -- the floor the numbers below belong to
local steps: { BasePart } = {}
local goal: BasePart? = nil
local exit: BasePart? = nil
local reached = 0 -- number of the last platform stood on, 0 on the ground
local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Include

local Guide = {}

local function read(model: Instance?)
	floor, goal, exit, reached = model, nil, nil, 0
	table.clear(steps)
	if not model then
		return
	end
	for _, part in model:GetChildren() do
		if part:IsA("BasePart") then
			local step = part:GetAttribute("Step")
			if type(step) == "number" then
				steps[step] = part
			elseif part.Name == "GoalPlatform" then
				goal = part
			elseif part.Name == "ExitStep" then
				exit = part
			end
		end
	end
	params.FilterDescendantsInstances = { model }
end

local function lessonStep(): number
	local step = player:GetAttribute("WT_Lesson")
	return if type(step) == "number" then step else 0
end

-- What holds the platforms around the body: a floor of the tower or the practice course.
local function courseAt(root: BasePart): Instance?
	if player:GetAttribute("WT_InTower") == true then
		local tower = Workspace:FindFirstChild("Tower")
		return tower and tower:FindFirstChild(`Floor{TowerGeometry.floorIndex(root.Position.Y)}`)
	end
	local step = lessonStep()
	if step >= 1 and step <= Config.Lesson.Steps then
		local lobby = Workspace:FindFirstChild("Lobby")
		local plaza = lobby and lobby:FindFirstChild("Plaza")
		return plaza and plaza:FindFirstChild("Practice")
	end
	return nil
end

local function target(): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		return nil
	end
	local model = courseAt(root)
	if model ~= floor or (model and not goal) then -- also while the parts still stream in
		local before = if model == floor then reached else 0
		read(model)
		reached = before
	end
	if model and model.Name == "Practice" and root.Position.Y < Config.Tower.Origin.Y + LOW then
		reached = 0
	end
	if not model or model:GetAttribute("State") == "Collapsed" then
		return nil
	end
	local hit = Workspace:Raycast(root.Position, Vector3.yAxis * -DEPTH, params)
	if hit then
		local ground = hit.Instance
		local step = ground:GetAttribute("Step")
		if type(step) == "number" then
			reached = step
		elseif ground == goal then
			return exit
		elseif ground == exit then
			return nil
		elseif ground.Name == "Plate" or ground.Name == "StartPad" then
			reached = 0
		end
	end
	return steps[reached + 1] or goal
end

-- Dark disc with a gold arrow.
local function buildPointer(parent: Instance): (Frame, Frame)
	local gui = Instance.new("ScreenGui")
	gui.Name = "WT_Guide"
	gui.ResetOnSpawn = false
	gui.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets -- same pixels as the camera's viewport, also beside a notch
	gui.DisplayOrder = 4 -- below the HUD and the windows
	local disc = Instance.new("Frame")
	disc.Name = "Pointer"
	disc.AnchorPoint = Vector2.new(0.5, 0.5)
	disc.Size = UDim2.fromOffset(POINTER.Size, POINTER.Size)
	disc.BackgroundColor3 = Tokens.Color.Ink
	disc.BackgroundTransparency = 0.1
	disc.Visible = false
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = disc
	local rim = Instance.new("UIStroke")
	rim.Color = Tokens.Color.Gold
	rim.Thickness = 2
	rim.Parent = disc
	local arrow = Icons.draw("pointer", disc, POINTER.Icon, Tokens.Color.Gold)
	arrow.AnchorPoint = Vector2.new(0.5, 0.5)
	arrow.Position = UDim2.fromScale(0.5, 0.5)
	disc.Parent = gui
	gui.Parent = parent
	return disc, arrow
end

-- Where the pointer goes on the screen and which way it points (degrees, 0 = up).
local function aim(camera: Camera, body: Vector3, spot: Vector3): (Vector2, number)
	local view = camera.ViewportSize
	local at = camera:WorldToViewportPoint(spot)
	local side, top = POINTER.Side, POINTER.Top
	if at.Z > 0 and at.X > side and at.X < view.X - side and at.Y > top and at.Y < view.Y - side then
		return Vector2.new(at.X, at.Y), 180
	end
	-- Out of view. Up: higher or ahead, down: lower or behind, so turning towards it brings it into view.
	local way = spot - body
	local ahead = camera.CFrame.LookVector * Vector3.new(1, 0, 1)
	local forward = if ahead.Magnitude > 0.01 then way:Dot(ahead.Unit) else 0
	local flat = Vector2.new(way:Dot(camera.CFrame.RightVector), -(way.Y + forward))
	flat = if flat.Magnitude > 0.5 then flat.Unit else Vector2.yAxis
	local place = view / 2 + flat * POINTER.Radius * view.Y
	return Vector2.new(place.X, math.max(place.Y, top)), math.deg(math.atan2(flat.X, -flat.Y))
end

function Guide.init() end

function Guide.start()
	local made = Instance.new("Highlight")
	made.Name = "WT_NextStep"
	made.FillColor = GOLD
	made.OutlineColor = EDGE
	made.OutlineTransparency = 0
	made.DepthMode = Enum.HighlightDepthMode.Occluded
	made.Enabled = false
	local playerGui = player:WaitForChild("PlayerGui")
	made.Parent = playerGui
	glow = made
	local pointer, arrow = buildPointer(playerGui)
	local place = Vector2.zero

	local nextLook = 0
	RunService.PreRender:Connect(function(dt)
		local now = os.clock()
		if now >= nextLook then
			nextLook = now + EVERY
			local part = target()
			made.Adornee = part
			made.Enabled = part ~= nil
		end
		local part = made.Adornee
		local camera = Workspace.CurrentCamera
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local spot: Vector3? = nil
		if made.Enabled and part and part:IsA("BasePart") then
			spot = part.Position + Vector3.yAxis * (part.Size.Y / 2 + POINTER.Above)
			-- SeeThrough fades a platform that hides the body: then the pointer alone marks it.
			made.FillTransparency = if part.LocalTransparencyModifier > 0.2
				then 1
				else FAINT + (STRONG - FAINT) * (0.5 - 0.5 * math.cos(2 * math.pi * PULSE * now))
		elseif lessonStep() == Config.Lesson.Door and player:GetAttribute("WT_InTower") ~= true then
			spot = DOOR
		end
		if not spot or not camera or not root or not root:IsA("BasePart") then
			pointer.Visible = false
			return
		end

		local goal, turn = aim(camera, root.Position, spot)
		place = if pointer.Visible then place:Lerp(goal, 1 - math.exp(-POINTER.Follow * dt)) else goal
		local bob = POINTER.Bob * math.sin(2 * math.pi * PULSE * now)
		local angle = math.rad(turn)
		pointer.Position = UDim2.fromOffset(place.X + math.sin(angle) * bob, place.Y - math.cos(angle) * bob)
		arrow.Rotation = turn
		pointer.Visible = true
	end)
end

-- For checks: number of the platform that glows now and how many the floor has.
function Guide.state(): (number, number, string)
	local part = if glow and glow.Enabled then glow.Adornee else nil
	return reached, #steps, if part then part.Name .. tostring(part:GetAttribute("Step") or "") else ""
end

return Guide
