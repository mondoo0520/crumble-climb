--!strict
-- Applies base movement values to every character and keeps players from colliding with each other.
-- Abilities run on the owning client (Client.Controllers.Movement); the server only checks floors.

local PhysicsService = game:GetService("PhysicsService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local move = Config.Move

local GROUP = "Players"
local HUMANOID_TIMEOUT = 10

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
		humanoid.WalkSpeed = move.Speed
		humanoid.UseJumpPower = false
		humanoid.JumpHeight = move.JumpHeight
	end
end

local function onPlayer(player: Player)
	player.CharacterAdded:Connect(function(character)
		onCharacter(player, character)
	end)
	player.CharacterRemoving:Connect(function()
		stopWatching(player)
	end)
	if player.Character then
		onCharacter(player, player.Character)
	end
end

function Movement.init()
	StarterPlayer.CharacterWalkSpeed = move.Speed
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
end

return Movement
