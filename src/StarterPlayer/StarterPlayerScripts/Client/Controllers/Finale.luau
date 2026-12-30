--!strict
-- The bell on the summit swings and throws sparks when somebody rings it. Looks only; the sound is in Sound.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Net = require(Shared:WaitForChild("Net"))
local TowerGeometry = require(Shared:WaitForChild("TowerGeometry"))

local SWINGS = { BellLook = true, Cap = true, Body = true, Lip = true, Clapper = true } :: { [string]: boolean }
local ANGLE = 0.55 -- radians, the first swing
local RATE = 0.8 -- swings per second
local FADE = 2.4 -- seconds until a swing has lost about two thirds
local TIME = 7
local BURSTS = { 0, 0.6, 1.3, 2.2 } -- seconds
local SPARKS = 40 -- per burst

type Piece = { part: BasePart, rest: CFrame }

local running: RBXScriptConnection? = nil

local Finale = {}

local function bellModel(): Instance?
	local tower = Workspace:FindFirstChild("Tower")
	local summit = tower and tower:FindFirstChild("Summit")
	return summit and summit:FindFirstChild("Bell")
end

local function sparks(parent: BasePart): ParticleEmitter
	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = "WT_BellSparks"
	emitter.Enabled = false
	emitter.Rate = 0
	emitter.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	emitter.Color = ColorSequence.new(Color3.fromRGB(255, 214, 92), Color3.fromRGB(255, 246, 214))
	emitter.Size = NumberSequence.new(0.9, 0.2)
	emitter.Lifetime = NumberRange.new(1.2, 2.2)
	emitter.Speed = NumberRange.new(10, 22)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Acceleration = Vector3.new(0, -18, 0)
	emitter.LightEmission = 0.6
	emitter.Parent = parent
	return emitter
end

-- Swings the bell once around its hook. A second ring while it still swings changes nothing.
function Finale.ring(): boolean
	local bell = bellModel()
	if running or not bell then
		return false
	end
	local pieces: { Piece } = {}
	local shown: BasePart? = nil
	for _, part in bell:GetChildren() do
		if part:IsA("BasePart") and SWINGS[part.Name] then
			table.insert(pieces, { part = part, rest = part.CFrame })
			if part.Transparency < 1 then
				shown = shown or part
			end
		end
	end
	if not shown then
		return false
	end
	local emitter = sparks(shown)
	for _, at in BURSTS do
		task.delay(at, function()
			if emitter.Parent then
				emitter:Emit(SPARKS)
			end
		end)
	end
	local hook = TowerGeometry.floorCFrame(Config.Tower.Floors + 1) * CFrame.new(0, Config.Looks.BellTop, 0)
	local began = os.clock()
	running = RunService.PreRender:Connect(function()
		local t = os.clock() - began
		local over = t >= TIME or not bell.Parent
		local angle = if over then 0 else ANGLE * math.exp(-t / FADE) * math.sin(2 * math.pi * RATE * t)
		local turn = hook * CFrame.Angles(angle, 0, 0) * hook:Inverse()
		for _, piece in pieces do
			piece.part.CFrame = turn * piece.rest
		end
		if over and running then
			running:Disconnect()
			running = nil
			emitter:Destroy()
		end
	end)
	return true
end

function Finale.init() end

function Finale.start()
	Net.get("Bell").OnClientEvent:Connect(function()
		Finale.ring()
	end)
end

return Finale
