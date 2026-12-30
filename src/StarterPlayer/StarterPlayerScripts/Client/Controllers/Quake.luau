--!strict
-- The last seconds before the player's floor falls: the view trembles and the floor pulses, more and more.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Net = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Net"))

local TIME = 3 -- seconds before the fall
local SHAKE = 0.35 -- studs, at the very end
local PULSE = 2.5 -- per second; faster flashing can hurt people
local PALE = 0.4 -- how far the floor goes towards white
local PULSED = { Plate = true, Rim = true } :: { [string]: boolean }

type Look = { part: BasePart, color: Color3 }

local player = Players.LocalPlayer
local looks: { Look } = {}
local shaken: Humanoid? = nil

local Quake = {}

local function calm()
	if shaken then
		shaken.CameraOffset = Vector3.zero
		shaken = nil
	end
	for _, look in looks do
		look.part.Color = look.color
	end
	table.clear(looks)
end

local function collect(floor: number)
	local tower = Workspace:FindFirstChild("Tower")
	local model = tower and tower:FindFirstChild(`Floor{floor}`)
	if model then
		for _, part in model:GetChildren() do
			if part:IsA("BasePart") and PULSED[part.Name] then
				table.insert(looks, { part = part, color = part.Color })
			end
		end
	end
end

-- Seconds until the floor the player is climbing falls, nil when it is not warned.
local function secondsLeft(round: Instance): (number?, number)
	local floor = round:GetAttribute("WarnFloor")
	local at = round:GetAttribute("NextCollapseAt")
	if
		type(floor) ~= "number"
		or type(at) ~= "number"
		or floor == 0
		or at == 0
		or player:GetAttribute("WT_InTower") ~= true
		or player:GetAttribute("WT_Current") ~= floor
	then
		return nil, 0
	end
	return at - Workspace:GetServerTimeNow(), floor
end

local function step(round: Instance)
	local left, floor = secondsLeft(round)
	if not left or left > TIME or left < -1 then
		if shaken or #looks > 0 then
			calm()
		end
		return
	end
	local power = math.clamp(1 - left / TIME, 0, 1)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid and not GuiService.ReducedMotionEnabled then
		shaken = humanoid
		local reach = SHAKE * power
		humanoid.CameraOffset = Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * 2 * reach
	end
	if #looks == 0 then
		collect(floor)
	end
	local pale = PALE * power * (0.5 - 0.5 * math.cos(2 * math.pi * PULSE * (TIME - left)))
	for _, look in looks do
		look.part.Color = look.color:Lerp(Color3.new(1, 1, 1), pale)
	end
end

function Quake.init() end

function Quake.start()
	local round = Net.round()
	RunService.PreRender:Connect(function()
		step(round)
	end)
end

return Quake
