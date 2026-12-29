--!strict
-- Relays ability effects to the other players. Looks only: nothing here grants, moves or saves anything.
-- Every argument comes from a client, so anything odd is dropped without an answer.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Net = require(Shared:WaitForChild("Net"))

local relay = Config.Effects.Relay
local NAMES: { [string]: boolean } = { DoubleJump = true, Dash = true, WallKick = true, Land = true }

export type Bucket = { tokens: number, at: number }

local Effects = {}

local buckets: { [Player]: Bucket } = {}

function Effects.newBucket(now: number): Bucket
	return { tokens = relay.Burst, at = now }
end

-- Takes one token. False means the sender is too fast.
function Effects.take(bucket: Bucket, now: number): boolean
	bucket.tokens = math.min(relay.Burst, bucket.tokens + math.max(0, now - bucket.at) * relay.Rate)
	bucket.at = now
	if bucket.tokens < 1 then
		return false
	end
	bucket.tokens -= 1
	return true
end

-- True when the arguments may be forwarded. The comparisons are written so that NaN fails them.
function Effects.check(name: unknown, position: unknown, direction: unknown, root: Vector3): boolean
	if type(name) ~= "string" or not NAMES[name] then
		return false
	end
	if typeof(position) ~= "Vector3" or not ((position - root).Magnitude <= relay.MaxOffset) then
		return false
	end
	if direction == nil then
		return true
	end
	return typeof(direction) == "Vector3" and direction.Magnitude <= relay.MaxDirection
end

local function onEvent(remote: RemoteEvent, sender: Player, name: unknown, position: unknown, direction: unknown)
	if sender.Parent ~= Players then
		return -- a late event would bring back the bucket of someone who left
	end
	local now = os.clock()
	local bucket = buckets[sender]
	if not bucket then
		bucket = Effects.newBucket(now)
		buckets[sender] = bucket
	end
	if not Effects.take(bucket, now) then
		return
	end
	local character = sender.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") or not Effects.check(name, position, direction, root.Position) then
		return
	end
	-- Clients skip effects far from their camera anyway: those are not sent at all.
	local limit = Config.Effects.MaxDistance + relay.Margin
	for _, other in Players:GetPlayers() do
		if other ~= sender then
			local otherCharacter = other.Character
			local otherRoot = otherCharacter and otherCharacter:FindFirstChild("HumanoidRootPart")
			-- Without a character the camera can be anywhere.
			if
				not otherRoot
				or not otherRoot:IsA("BasePart")
				or (otherRoot.Position - root.Position).Magnitude <= limit
			then
				remote:FireClient(other, sender.UserId, name, position, direction)
			end
		end
	end
end

function Effects.init() end

function Effects.start()
	local remote = Net.get("AbilityFx")
	remote.OnServerEvent:Connect(function(sender: Player, name: unknown, position: unknown, direction: unknown)
		onEvent(remote, sender, name, position, direction)
	end)
	Players.PlayerRemoving:Connect(function(leaving)
		buckets[leaving] = nil
	end)
end

return Effects
