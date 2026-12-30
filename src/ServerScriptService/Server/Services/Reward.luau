--!strict
-- The only place that adds or takes coins (docs/CONTRACT.md 5.6, 12.2). Coins live in the profile.
-- Multipliers apply in grant only, and only to play rewards; every source and sink is logged here.

local AnalyticsService = game:GetService("AnalyticsService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Signal = require(ReplicatedStorage.Shared.Signal)
local RewardMath = require(script.Parent.Parent.Round.RewardMath)
local Data = require(script.Parent.Data)

type Grant = { total: number, base: number, reason: string, sku: string }
type Wallet = { roundCoins: number, roundBonus: number, pending: { Grant } }

local CURRENCY = "Coins"

-- Reason -> transaction type shown in the economy charts.
local REASONS: { [string]: string } = {
	floor = Enum.AnalyticsEconomyTransactionType.Gameplay.Name,
	finish = Enum.AnalyticsEconomyTransactionType.Gameplay.Name,
	place = Enum.AnalyticsEconomyTransactionType.Gameplay.Name,
	part = Enum.AnalyticsEconomyTransactionType.Gameplay.Name,
	attendance = Enum.AnalyticsEconomyTransactionType.TimedReward.Name,
	purchase = Enum.AnalyticsEconomyTransactionType.IAP.Name,
	debug = "Debug",
}

local wallets: { [Player]: Wallet } = {}
local sources: { [string]: (Player) -> number } = {}
local logFailed = false

local Reward = {}

-- (player, total, base, reason): fires when the coins are in the profile.
Reward.Granted = Signal.new()

local function walletOf(player: Player): Wallet
	local wallet = wallets[player]
	if not wallet then
		wallet = { roundCoins = 0, roundBonus = 0, pending = {} }
		if player.Parent then
			wallets[player] = wallet
		end
	end
	return wallet
end

local function publish(player: Player)
	local wallet = walletOf(player)
	local profile = Data.get(player)
	local coins = if profile then profile.coins else 0
	for _, grant in wallet.pending do
		coins += grant.total
	end
	player:SetAttribute("WT_RoundCoins", wallet.roundCoins)
	player:SetAttribute("WT_RoundBonus", wallet.roundBonus)
	player:SetAttribute("WT_Coins", coins)
end

local function log(player: Player, flow: Enum.AnalyticsEconomyFlowType, amount: number, kind: string, sku: string)
	local profile = Data.get(player)
	local balance = if profile then profile.coins else 0
	local ok, err = pcall(function()
		AnalyticsService:LogEconomyEvent(player, flow, CURRENCY, amount, balance, kind, sku)
	end)
	if not ok and not logFailed then
		logFailed = true
		warn(`[Reward] economy events are not logged: {err}`)
	end
end

-- Puts one grant into the profile. False while there is no profile.
local function apply(player: Player, grant: Grant): boolean
	local ok = Data.update(player, function(profile: Data.Profile)
		profile.coins += grant.total
	end)
	if ok then
		log(player, Enum.AnalyticsEconomyFlowType.Source, grant.total, REASONS[grant.reason], grant.sku)
		Reward.Granted:Fire(player, grant.total, grant.base, grant.reason)
	end
	return ok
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

-- Returns the total granted and the part that came from multipliers. sku names the item in the
-- economy charts (a coin pack, for example). Before the profile is loaded the coins wait here.
function Reward.grant(player: Player, base: number, reason: string, sku: string?): (number, number)
	assert(REASONS[reason], "unknown reward reason")
	local isPlay = Config.Progress.PlayReasons[reason] == true
	local total, bonus = RewardMath.apply(base, if isPlay then Reward.multiplier(player) else 1)
	if total <= 0 then
		return 0, 0
	end
	local wallet = walletOf(player)
	if isPlay then
		wallet.roundCoins += total
		wallet.roundBonus += bonus
	end
	local grant: Grant = { total = total, base = total - bonus, reason = reason, sku = sku or reason }
	if not apply(player, grant) then
		table.insert(wallet.pending, grant)
	end
	publish(player)
	return total, bonus
end

-- Takes coins. False and no change when the profile is missing or the coins do not suffice.
-- reason names the bought thing in the economy charts.
function Reward.spend(player: Player, amount: number, reason: string): boolean
	if type(amount) ~= "number" or amount ~= amount or amount <= 0 or amount % 1 ~= 0 then
		return false
	end
	local profile = Data.get(player)
	if not profile or profile.coins < amount then
		return false
	end
	local ok = Data.update(player, function(p: Data.Profile)
		p.coins -= amount
	end)
	if ok then
		log(player, Enum.AnalyticsEconomyFlowType.Sink, amount, Enum.AnalyticsEconomyTransactionType.Shop.Name, reason)
	end
	return ok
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

-- For taking part, whatever the result.
function Reward.part(player: Player): (number, number)
	return Reward.grant(player, Config.Reward.TakePart, "part")
end

function Reward.resetRound(player: Player)
	local wallet = walletOf(player)
	wallet.roundCoins = 0
	wallet.roundBonus = 0
	publish(player)
end

-- Hands over what was earned while the profile was loading.
local function onLoaded(player: Player)
	local wallet = walletOf(player)
	local waiting = wallet.pending
	wallet.pending = {}
	for _, grant in waiting do
		if not apply(player, grant) then
			table.insert(wallet.pending, grant)
		end
	end
	publish(player)
end

function Reward.init() end

function Reward.start()
	Data.Loaded:Connect(onLoaded)
	Data.Changed:Connect(publish)
	-- Not PlayerRemoving: a load that is still running may yet take the waiting coins.
	Data.Closed:Connect(function(player: Player)
		wallets[player] = nil
	end)
	for _, player in Players:GetPlayers() do
		if Data.get(player) then
			onLoaded(player)
		end
	end
end

return Reward
