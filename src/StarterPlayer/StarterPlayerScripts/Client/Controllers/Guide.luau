--!strict
-- Shows the climber which platform comes next: it glows gold, one at a time, up to the goal of the floor and
-- the step out of it. Goes by where the body is, so somebody who fell down is led from there.
-- The server numbers the platforms (attribute Step, see Server.Tower.Steps).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local TowerGeometry = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("TowerGeometry"))

local GOLD = Color3.fromRGB(255, 184, 28)
local EDGE = Color3.fromRGB(255, 244, 200)
local FAINT, STRONG = 0.8, 0.45 -- fill transparency while pulsing
local PULSE = 0.8 -- per second
local EVERY = 0.1 -- seconds between looks at the ground
local DEPTH = 6 -- how far below the root the ground may be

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

local function target(): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local tower = Workspace:FindFirstChild("Tower")
	if player:GetAttribute("WT_InTower") ~= true or not tower or not root or not root:IsA("BasePart") then
		return nil
	end
	local model = tower:FindFirstChild(`Floor{TowerGeometry.floorIndex(root.Position.Y)}`)
	if model ~= floor or (model and not goal) then -- also while the parts still stream in
		read(model)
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

function Guide.init() end

function Guide.start()
	local made = Instance.new("Highlight")
	made.Name = "WT_NextStep"
	made.FillColor = GOLD
	made.OutlineColor = EDGE
	made.OutlineTransparency = 0
	made.DepthMode = Enum.HighlightDepthMode.Occluded
	made.Enabled = false
	made.Parent = player:WaitForChild("PlayerGui")
	glow = made

	local nextLook = 0
	RunService.PreRender:Connect(function()
		local now = os.clock()
		if now >= nextLook then
			nextLook = now + EVERY
			local part = target()
			made.Adornee = part
			made.Enabled = part ~= nil
		end
		if made.Enabled then
			made.FillTransparency = FAINT + (STRONG - FAINT) * (0.5 - 0.5 * math.cos(2 * math.pi * PULSE * now))
		end
	end)
end

-- For checks: number of the platform that glows now and how many the floor has.
function Guide.state(): (number, number, string)
	local part = if glow and glow.Enabled then glow.Adornee else nil
	return reached, #steps, if part then part.Name .. tostring(part:GetAttribute("Step") or "") else ""
end

return Guide
