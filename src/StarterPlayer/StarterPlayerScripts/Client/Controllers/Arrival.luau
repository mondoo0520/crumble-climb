--!strict
-- Turns the camera towards the first platform when the game puts the player on a floor: every other floor is
-- turned around, so the old view shows an empty corner. Climbing up through the hole never turns it.
-- In the plaza the view starts towards the tower too.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Net = require(Shared:WaitForChild("Net"))
local TowerGeometry = require(Shared:WaitForChild("TowerGeometry"))

local PITCH = -0.2 -- looks slightly down, like the usual view from behind
local BODY_TIMEOUT = 10

local player = Players.LocalPlayer

local Arrival = {}

-- Services.Tower writes the place of the first platform on the floor model.
local function firstStep(floor: number): Vector3
	local tower = Workspace:FindFirstChild("Tower")
	local model = tower and tower:FindFirstChild(`Floor{floor}`)
	local first = model and model:GetAttribute("First")
	return if typeof(first) == "Vector3" then first else TowerGeometry.floorCFrame(floor).Position
end

-- The camera scripts keep the direction they find here and move the camera behind the character themselves.
local function look(way: Vector3)
	local camera = Workspace.CurrentCamera
	if camera and way.Magnitude > 0.01 then
		local at = camera.CFrame.Position
		camera.CFrame = CFrame.lookAt(at, at + way.Unit + Vector3.new(0, PITCH, 0))
	end
end

-- The spawn looks at the tower, the start of the lesson along the course.
local function facePlaza()
	local lesson = player:GetAttribute("WT_Lesson")
	if type(lesson) == "number" and lesson >= 1 and lesson <= Config.Lesson.Steps then
		look(CFrame.Angles(0, math.rad(Config.Lobby.Practice.Start.Yaw), 0).LookVector)
		return
	end
	local lobby = Workspace:FindFirstChild("Lobby")
	local pad = lobby and lobby:FindFirstChild("SpawnLocation")
	if pad and pad:IsA("BasePart") then
		look(pad.CFrame.LookVector * Vector3.new(1, 0, 1))
	end
end

-- Floor 0 is the plaza, also for the lesson.
function Arrival.face(floor: number)
	if floor == 0 then
		facePlaza()
		return
	end
	local way = (firstStep(floor) - TowerGeometry.startCFrame(floor).Position) * Vector3.new(1, 0, 1)
	if way.Magnitude >= 1 then
		look(way)
	end
end

-- When the camera scripts run before the body is there (slow devices), they fall back to a fixed direction,
-- which is away from the tower.
local function onCharacter(character: Model)
	character:WaitForChild("HumanoidRootPart", BODY_TIMEOUT)
	for _ = 1, 2 do
		RunService.PreRender:Wait() -- their turn first
	end
	if player:GetAttribute("WT_InTower") ~= true then
		facePlaza()
	end
end

function Arrival.init() end

function Arrival.start()
	player.CharacterAdded:Connect(onCharacter)
	if player.Character then
		task.spawn(onCharacter, player.Character)
	end
	local module = script.Parent:FindFirstChild("Obstacles")
	if module and module:IsA("ModuleScript") then
		local ok, obstacles = pcall(require :: any, module)
		if ok and type(obstacles) == "table" and obstacles.Hit then
			obstacles.Hit:Connect(function(_, floor: number)
				Arrival.face(floor)
			end)
		end
	end
	Net.get("Notice").OnClientEvent:Connect(function(code: string, floor: any)
		if code == "Arrive" and type(floor) == "number" then
			Arrival.face(math.clamp(floor, 0, Config.Tower.Floors + 1))
		end
	end)
end

return Arrival
