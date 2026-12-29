--!strict
-- Buying and wearing cosmetics (CONTRACT 12.3). The client sends an op and an id, nothing else;
-- price and ownership come from Defs.Cosmetics, the profile and Services.Purchase.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Cosmetics = require(ReplicatedStorage.Shared.Defs.Cosmetics)
local Net = require(ReplicatedStorage.Shared.Net)
local ShopRules = require(script.Parent.Parent.Data.ShopRules)

type Bucket = { tokens: number, at: number, told: boolean }

-- Equipped ids, copied to all clients.
local ATTRIBUTES: { [string]: string } = {
	trail = "WT_FxTrail",
	dash = "WT_FxDash",
	land = "WT_FxLand",
	bell = "WT_FxBell",
}

local index: { [string]: Cosmetics.Cosmetic } = ShopRules.index(Cosmetics)
local buckets: { [Player]: Bucket } = {}
local Data: any = nil
local Reward: any = nil
local Progress: any = nil
local Purchase: any = nil

local Shop = {}

local function service(name: string): any
	local ok, result = pcall(require :: any, script.Parent:FindFirstChild(name))
	if not ok then
		warn(`[Shop] no Services.{name}: {result}`)
		return nil
	end
	return result
end

local function profileOf(player: Player): any
	return if Data then Data.get(player) else nil
end

-- Nil while it is not known, so a slow pass check never takes a cosmetic off.
local function hasPass(player: Player, row: Cosmetics.Cosmetic?): boolean?
	if not row or not row.pass or not Purchase then
		return nil
	end
	return Purchase.status(player, row.pass)
end

-- Writes the attributes from the profile and takes off what the player no longer owns.
local function refresh(player: Player)
	local profile = profileOf(player)
	if not profile then
		return
	end
	local drops = {}
	for _, slot in ShopRules.SLOTS do
		local id = profile.equipped[slot]
		local row = index[id]
		local verdict = ShopRules.review(slot, id, row, profile, hasPass(player, row))
		player:SetAttribute(ATTRIBUTES[slot], if verdict == "keep" then id else "")
		if verdict == "drop" then
			table.insert(drops, slot)
		end
	end
	if #drops > 0 then
		Data.update(player, function(p: any)
			for _, slot in drops do
				p.equipped[slot] = ""
			end
		end)
	end
end

local function wear(player: Player, slot: string, id: string): (boolean, string)
	local ok = Data.update(player, function(p: any)
		p.equipped[slot] = id
	end)
	refresh(player)
	return ok, if ok then "ok" else "notReady"
end

local ops: { [string]: (Player, string) -> (boolean, string) } = {}

function ops.buy(player: Player, id: string): (boolean, string)
	local row = index[id]
	local ok, reason = ShopRules.canBuy(row, profileOf(player), hasPass(player, row))
	if not ok then
		return false, reason
	elseif not Reward then
		return false, "notReady"
	end
	-- One update: if the payment fails, the item goes back as well.
	ok = Data.update(player, function(p: any)
		p.owned[id] = true
		assert(Reward.spend(player, row.price, id), "payment failed")
	end)
	return ok, if ok then "ok" else "notReady"
end

function ops.equip(player: Player, id: string): (boolean, string)
	local row = index[id]
	local ok, reason = ShopRules.canEquip(row, profileOf(player), hasPass(player, row))
	if not ok then
		return false, reason
	end
	return wear(player, row.slot, id)
end

function ops.unequip(player: Player, slot: string): (boolean, string)
	local ok, reason = ShopRules.canUnequip(slot, profileOf(player))
	if not ok then
		return false, reason
	end
	return wear(player, slot, "")
end

function ops.title(player: Player, id: string): (boolean, string)
	if not Progress then
		return false, "notReady"
	end
	return Progress.equipTitle(player, id)
end

-- Remote -------------------------------------------------------------------

-- Returns whether the call may run and, if not, whether to answer "busy" (once per burst, so a
-- flood of calls does not cause a flood of answers).
local function allow(player: Player): (boolean, boolean)
	local now = os.clock()
	local bucket = buckets[player]
	if not bucket then
		bucket = { tokens = Config.Shop.Burst, at = now, told = false }
		buckets[player] = bucket
	end
	bucket.tokens = math.min(Config.Shop.Burst, bucket.tokens + (now - bucket.at) * Config.Shop.Rate)
	bucket.at = now
	if bucket.tokens < 1 then
		local tell = not bucket.told
		bucket.told = true
		return false, tell
	end
	bucket.tokens -= 1
	bucket.told = false
	return true, false
end

local function onRemote(player: Player, op: any, id: any)
	if not player.Parent then
		return
	end
	local allowed, tell = allow(player)
	if type(op) ~= "string" or not ops[op] or type(id) ~= "string" or #id > Config.Shop.MaxId then
		return -- no real client sends this
	end
	local ok, reason = false, "busy"
	if allowed then
		ok, reason = ops[op](player, id)
	elseif not tell then
		return
	end
	Net.get("ShopResult"):FireClient(player, op, id, ok, reason)
end

-- Service ------------------------------------------------------------------

function Shop.init() end

function Shop.start()
	Data = service("Data")
	Reward = service("Reward")
	Progress = service("Progress")
	Purchase = service("Purchase")
	Net.get("Shop").OnServerEvent:Connect(onRemote)
	Players.PlayerRemoving:Connect(function(player: Player)
		buckets[player] = nil
	end)
	if Purchase then
		Purchase.Changed:Connect(refresh)
	end
	if Data then
		Data.Loaded:Connect(refresh)
		for _, player in Players:GetPlayers() do
			refresh(player)
		end
	end
end

-- Tests: the same functions as the remote, without the rate limit.
local debugApi = {}
Shop.debug = debugApi

function debugApi.buy(player: Player, id: string): (boolean, string)
	return ops.buy(player, id)
end

function debugApi.equip(player: Player, id: string): (boolean, string)
	return ops.equip(player, id)
end

return Shop
