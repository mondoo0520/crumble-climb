--!strict
-- Creates (server) or finds (client) the remotes and the replicated round state folder.
-- Names and payloads are fixed in docs/CONTRACT.md section 4.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Net = {}

local REMOTE_FOLDER = "Net"
local ROUND_FOLDER = "Round"
local REMOTES = {
	"FloorCleared",
	"Notice",
	"RoundResult",
	"HazardHit",
	"AbilityFx",
	-- M3 (CONTRACT section 12)
	"ProfileSync",
	"Shop",
	"ShopResult",
	"Attendance",
	"AttendanceResult",
	"Settings",
	-- M4 (CONTRACT section 13)
	"Boards",
	"Bell",
	-- M6 (CONTRACT 15.5): the player skips the lesson
	"Lesson",
}

local isServer = RunService:IsServer()

local function ensureFolder(name: string): Folder
	local found = ReplicatedStorage:FindFirstChild(name)
	if found then
		return found :: Folder
	end
	if isServer then
		local folder = Instance.new("Folder")
		folder.Name = name
		folder.Parent = ReplicatedStorage
		return folder
	end
	return ReplicatedStorage:WaitForChild(name) :: Folder
end

-- Returns the RemoteEvent with this name. The server creates all of them on first use.
function Net.get(name: string): RemoteEvent
	local folder = ensureFolder(REMOTE_FOLDER)
	if isServer then
		for _, remoteName in REMOTES do
			if not folder:FindFirstChild(remoteName) then
				local remote = Instance.new("RemoteEvent")
				remote.Name = remoteName
				remote.Parent = folder
			end
		end
		local remote = folder:FindFirstChild(name)
		assert(remote, "unknown remote " .. name)
		return remote :: RemoteEvent
	end
	return folder:WaitForChild(name) :: RemoteEvent
end

-- Returns ReplicatedStorage.Round, whose attributes carry the round state.
function Net.round(): Folder
	return ensureFolder(ROUND_FOLDER)
end

return Net
