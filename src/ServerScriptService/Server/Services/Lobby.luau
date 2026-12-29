--!strict
-- Builds the plaza under Workspace.Lobby once, before the other services start.
-- The plan is in Server.Lobby.Layout and Pieces, the numbers in Config.Lobby.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Builder = require(script.Parent.Parent.Lobby.Builder)

local MAX_OFFSET = 1 -- studs the spawn may differ from the plan

local Lobby = {}

function Lobby.init()
	local folder = Workspace:FindFirstChild("Lobby")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "Lobby"
		folder.Parent = Workspace
	end
	local pad = folder:FindFirstChild("SpawnLocation")
	local plan = Config.Lobby.Spawn
	if not pad or not pad:IsA("BasePart") then
		warn("[Lobby] Workspace.Lobby.SpawnLocation is missing")
	elseif math.abs(pad.Position.X - plan.X) > MAX_OFFSET or math.abs(pad.Position.Z - plan.Z) > MAX_OFFSET then
		warn(`[Lobby] the spawn stands at {pad.Position}, the plaza is planned for {plan.X}, {plan.Z}`)
	end

	-- The plaza is saved in the place, so that it shows in Edit. It is only built here when the place has none or an older one.
	local saved = folder:FindFirstChild("Plaza")
	if saved and saved:GetAttribute("Build") ~= Config.Lobby.Build then
		warn(`[Lobby] the plaza in the place is build {saved:GetAttribute("Build")}, the code is build {Config.Lobby.Build}: built again`)
		saved:Destroy()
		saved = nil
	end
	local plaza = saved or Builder.build(folder, ServerStorage:FindFirstChild("Templates"))
	plaza:SetAttribute("Build", Config.Lobby.Build)
	Builder.dress(Workspace:FindFirstChild("Baseplate"), pad)

	local count = #plaza:GetDescendants() + 1
	if count > Config.Lobby.Budget.Instances then
		warn(`[Lobby] {count} instances, budget {Config.Lobby.Budget.Instances}`)
	end
end

function Lobby.start() end

return Lobby
