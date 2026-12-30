--!strict
-- Applies base movement values to every character and keeps players from colliding with each other.
-- Everybody runs faster in the plaza than in the tower and on the practice course (CONTRACT 15.2).
-- Abilities run on the owning client (Client.Controllers.Movement); the server only checks floors.

local PhysicsService = game:GetService("PhysicsService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Net = require(Shared:WaitForChild("Net"))
local move = Config.Move

local GROUP = "Players"
local HUMANOID_TIMEOUT = 10
local ZONE_POLL = 0.1 -- seconds between looks at who stands in the practice zone

local Movement = {}

local partWatchers: { [Player]: RBXScriptConnection } = {}
local groupReady = false

local function setGroup(instance: Instance)
	if instance:IsA("BasePart") then
		instance.CollisionGroup = GROUP
	end
end

local function stopWatching(player: Player)
	local watcher = partWatchers[player]
	if watcher then
		watcher:Disconnect()
		partWatchers[player] = nil
	end
end

-- The jumps of the tower and of the practice course are measured for the climbing speed.
local function speedFor(player: Player): number
	if player:GetAttribute("WT_InTower") == true and Net.round():GetAttribute("Phase") == "Active" then
		return move.Speed
	end
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	local zone = Config.Lobby.Practice.Zone
	if root and root:IsA("BasePart") then
		local at = root.Position
		if at.X >= zone.MinX and at.X <= zone.MaxX and at.Z >= zone.MinZ and at.Z <= zone.MaxZ then
			return move.Speed
		end
	end
	return Config.Lobby.Speed
end

local function applySpeed(player: Player)
	local speed = speedFor(player)
	if player:GetAttribute("WT_Speed") ~= speed then
		player:SetAttribute("WT_Speed", speed)
	end
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if humanoid and humanoid.WalkSpeed ~= speed then
		humanoid.WalkSpeed = speed
	end
end

local function onCharacter(player: Player, character: Model)
	stopWatching(player)
	if groupReady then
		partWatchers[player] = character.DescendantAdded:Connect(setGroup)
		for _, descendant in character:GetDescendants() do
			setGroup(descendant)
		end
	end

	local humanoid = character:WaitForChild("Humanoid", HUMANOID_TIMEOUT)
	if humanoid and humanoid:IsA("Humanoid") then
		humanoid.UseJumpPower = false
		humanoid.JumpHeight = move.JumpHeight
		applySpeed(player)
	end
end

local function onPlayer(player: Player)
	player.CharacterAdded:Connect(function(character)
		onCharacter(player, character)
	end)
	player.CharacterRemoving:Connect(function()
		stopWatching(player)
	end)
	player:GetAttributeChangedSignal("WT_InTower"):Connect(function()
		applySpeed(player)
	end)
	if player.Character then
		onCharacter(player, player.Character)
	end
end

function Movement.init()
	StarterPlayer.CharacterWalkSpeed = Config.Lobby.Speed
	StarterPlayer.CharacterUseJumpPower = false
	StarterPlayer.CharacterJumpHeight = move.JumpHeight

	local ok, err = pcall(function()
		if not PhysicsService:IsCollisionGroupRegistered(GROUP) then
			PhysicsService:RegisterCollisionGroup(GROUP)
		end
		PhysicsService:CollisionGroupSetCollidable(GROUP, GROUP, false)
	end)
	groupReady = ok
	if not ok then
		warn(`[Movement] collision group failed: {err}`)
	end
end

function Movement.start()
	Players.PlayerAdded:Connect(onPlayer)
	Players.PlayerRemoving:Connect(stopWatching)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayer, player)
	end
	while true do
		for _, player in Players:GetPlayers() do
			applySpeed(player)
		end
		task.wait(ZONE_POLL)
	end
end

return Movement
