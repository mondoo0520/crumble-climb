--!strict
-- Counts hazard hits per round. The client already moved its own character;
-- this only keeps a number, so a fake report gains nothing.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Net = require(Shared:WaitForChild("Net"))

local HITS = "WT_Hits"

local Hazard = {}

local lastHit: { [Player]: number } = {}

local function reset(player: Player)
	player:SetAttribute(HITS, 0)
end

-- Whatever the client sends along is ignored.
local function onHit(player: Player)
	local now = os.clock()
	local last = lastHit[player]
	if not player.Parent or (last and now - last < Config.AntiCheat.HazardHitInterval) then
		return
	end
	lastHit[player] = now
	local hits = player:GetAttribute(HITS)
	player:SetAttribute(HITS, (if type(hits) == "number" then hits else 0) + 1)
end

function Hazard.init() end

function Hazard.start()
	Net.get("HazardHit").OnServerEvent:Connect(onHit)
	Net.round():GetAttributeChangedSignal("RoundId"):Connect(function()
		for _, player in Players:GetPlayers() do
			reset(player)
		end
	end)
	Players.PlayerAdded:Connect(reset)
	Players.PlayerRemoving:Connect(function(player)
		lastHit[player] = nil
	end)
	for _, player in Players:GetPlayers() do
		reset(player)
	end
end

return Hazard
