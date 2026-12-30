--!strict
-- Turns the camera towards the first platform when the game puts the player on a floor: every other floor is
-- turned around, so the old view shows an empty corner. Climbing up through the hole never turns it.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Net = require(Shared:WaitForChild("Net"))
local TowerGeometry = require(Shared:WaitForChild("TowerGeometry"))

local PITCH = -0.2 -- looks slightly down, like the usual view from behind

local Arrival = {}

-- Services.Tower writes the place of the first platform on the floor model.
local function firstStep(floor: number): Vector3
	local tower = Workspace:FindFirstChild("Tower")
	local model = tower and tower:FindFirstChild(`Floor{floor}`)
	local first = model and model:GetAttribute("First")
	return if typeof(first) == "Vector3" then first else TowerGeometry.floorCFrame(floor).Position
end

function Arrival.face(floor: number)
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	local way = (firstStep(floor) - TowerGeometry.startCFrame(floor).Position) * Vector3.new(1, 0, 1)
	if way.Magnitude < 1 then
		return
	end
	-- The camera scripts keep the direction they find here and move the camera behind the character themselves.
	local at = camera.CFrame.Position
	camera.CFrame = CFrame.lookAt(at, at + way.Unit + Vector3.new(0, PITCH, 0))
end

function Arrival.init() end

function Arrival.start()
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
			Arrival.face(math.clamp(floor, 1, Config.Tower.Floors + 1))
		end
	end)
end

return Arrival
