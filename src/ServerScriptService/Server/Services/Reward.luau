--!strict
-- The only place that adds coins (docs/CONTRACT.md 5.6). Multipliers are applied in grant only,
-- so passes, VIP, events and economy analytics all plug in here. M1 keeps coins in memory.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local RewardMath = require(script.Parent.Parent.Round.RewardMath)

type Wallet = { coins: number, roundCoins: number, roundBonus: number }

local REASONS: { [string]: boolean } = {
	floor = true,
	finish = true,
	place = true,
	attendance = true,
	purchase = true,
	debug = true,
}

local wallets: { [Player]: Wallet } = {}
local sources: { [string]: (Player) -> number } = {}

local Reward = {}

local function walletOf(player: Player): Wallet
	local wallet = wallets[player]
	if not wallet then
		wallet = { coins = 0, roundCoins = 0, roundBonus = 0 }
		if player.Parent then
			wallets[player] = wallet
		end
	end
	return wallet
end

local function publish(player: Player, wallet: Wallet)
	player:SetAttribute("WT_RoundCoins", wallet.roundCoins)
	player:SetAttribute("WT_RoundBonus", wallet.roundBonus)
	player:SetAttribute("WT_Coins", wallet.coins)
end

-- Product of all sources. A source that fails or returns nonsense counts as 1.
function Reward.multiplier(player: Player): number
	local product = 1
	for name, source in sources do
		local ok, value = pcall(source, player)
		if ok and type(value) == "number" and value >= 1 and value < math.huge then
			product *= value
		else
			warn(`[Reward] multiplier source {name} failed: {value}`)
		end
	end
	return product
end

function Reward.addMultiplierSource(name: string, fn: (Player) -> number)
	sources[name] = fn
end

-- Returns the total granted and the part that came from multipliers.
function Reward.grant(player: Player, base: number, reason: string): (number, number)
	assert(REASONS[reason], "unknown reward reason")
	local total, bonus = RewardMath.apply(base, Reward.multiplier(player))
	if total <= 0 then
		return 0, 0
	end
	local wallet = walletOf(player)
	wallet.coins += total
	wallet.roundCoins += total
	wallet.roundBonus += bonus
	publish(player, wallet)
	return total, bonus
end

-- floor and finish return the coins granted, then the bonus part of them.
function Reward.floor(player: Player, n: number, ghost: boolean): (number, number)
	return Reward.grant(player, RewardMath.floor(Config.Reward, n, ghost), "floor")
end

function Reward.finish(player: Player, place: number): (number, number)
	local total, bonus = Reward.grant(player, Config.Reward.Finish, "finish")
	local placeTotal, placeBonus = Reward.grant(player, RewardMath.place(Config.Reward, place), "place")
	return total + placeTotal, bonus + placeBonus
end

function Reward.resetRound(player: Player)
	local wallet = walletOf(player)
	wallet.roundCoins = 0
	wallet.roundBonus = 0
	publish(player, wallet)
end

function Reward.init()
	Players.PlayerRemoving:Connect(function(player: Player)
		wallets[player] = nil
	end)
end

function Reward.start() end

return Reward
