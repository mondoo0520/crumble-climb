--!strict
-- Passes and developer products (CONTRACT 12.2). The only script that sets ProcessReceipt.
-- Items with id 0 are off: nothing is asked from Roblox and nothing is granted, except by the
-- Studio-only debug functions. This module never opens a purchase prompt.

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local Products = require(ReplicatedStorage.Shared.Defs.Products)
local Signal = require(ReplicatedStorage.Shared.Signal)
local Receipts = require(script.Parent.Parent.Data.Receipts)
local Schema = require(script.Parent.Parent.Data.Schema)

local VIP = "Vip"
local DOUBLE = "DoubleCoins"

local byKey: { [string]: Products.Product } = {}
for _, row in Products do
	byKey[row.key] = row
end

local passes: { [Player]: { [string]: boolean } } = {} -- a missing key: not checked yet
local Data: any = nil
local Reward: any = nil

local Purchase = {}

Purchase.Changed = Signal.new() -- (player, passKey, owned): a pass check finished or ownership changed

local function service(name: string): any
	local ok, result = pcall(require :: any, script.Parent:FindFirstChild(name))
	if not ok then
		warn(`[Purchase] no Services.{name}: {result}`)
		return nil
	end
	return result
end

-- Passes -------------------------------------------------------------------

local function passesOf(player: Player): { [string]: boolean }
	local cache = passes[player]
	if not cache then
		cache = {}
		if player.Parent then
			passes[player] = cache
		end
	end
	return cache
end

function Purchase.enabled(key: string): boolean
	local row = byKey[key]
	return row ~= nil and row.id ~= 0
end

-- True, false, or nil while Roblox has not answered yet. Never yields.
function Purchase.status(player: Player, passKey: string): boolean?
	local known = passesOf(player)[passKey]
	if known == nil and not Purchase.enabled(passKey) then
		return false
	end
	return known
end

function Purchase.owns(player: Player, passKey: string): boolean
	return passesOf(player)[passKey] == true
end

local function setOwned(player: Player, passKey: string, owned: boolean)
	local cache = passesOf(player)
	if cache[passKey] == owned then
		return
	end
	cache[passKey] = owned
	if passKey == VIP then
		player:SetAttribute("WT_Vip", owned)
	end
	if Data then
		Data.sync(player)
	end
	Purchase.Changed:Fire(player, passKey, owned)
end

-- Asks Roblox: a few quick tries, then slow ones for as long as the player stays, so that an owner does
-- not lose the perk for a whole visit. Yields. Until an answer comes the pass counts as not owned.
local function check(player: Player, row: Products.Product)
	local attempt = 0
	while player.Parent and passesOf(player)[row.key] == nil do
		attempt += 1
		local ok, owned = pcall(function()
			return MarketplaceService:UserOwnsGamePassAsync(player.UserId, row.id)
		end)
		if not player.Parent then
			return
		elseif ok then
			-- A purchase that finished during the call wins over an older "no".
			if owned or passesOf(player)[row.key] == nil then
				setOwned(player, row.key, owned)
			end
			return
		end
		if attempt <= Config.Shop.PassAttempts then
			warn(`[Purchase] pass check {row.key} failed: {owned}`)
		end
		task.wait(
			if attempt < Config.Shop.PassAttempts
				then Config.Shop.PassRetryDelay * attempt
				else Config.Shop.PassSlowRetry
		)
	end
end

local function onPlayer(player: Player)
	player:SetAttribute("WT_Vip", Purchase.owns(player, VIP))
	for _, row in Products do
		if row.kind == "pass" and row.id ~= 0 then
			task.spawn(check, player, row)
		end
	end
end

-- On the server this event carries the final outcome of the prompt.
local function onPassPrompt(player: Player, passId: number, bought: boolean)
	if not bought or passId == 0 then
		return
	end
	for _, row in Products do
		if row.kind == "pass" and row.id == passId then
			setOwned(player, row.key, true)
		end
	end
end

-- Developer products -------------------------------------------------------

-- Grants once and saves. Returns the decision and whether the profile is in the store. Yields.
--
-- Why a crash between the steps is safe:
-- 1. The purchase id and the coins go into the profile in one update without a yield, so every save
--    (this one, an autosave, the final one) writes both or neither.
-- 2. Then the profile is saved, and only then Roblox may close the receipt.
-- Crash before the save: neither is stored, the receipt is still open, the next call grants.
-- Crash after the save but before the answer: both are stored, the next call is a duplicate.
-- A duplicate is saved again before the answer: the id may be only in memory, from a call whose save
-- failed. Closing the receipt then could lose the coins for good.
local function settle(player: Player, row: Products.Product?, purchaseId: any): (Receipts.Decision, boolean)
	local profile = if Data and Reward then Data.get(player) else nil
	local decision = Receipts.decide(profile and profile.receipts, row and row.coins, purchaseId)
	if decision == "granted" then
		local item = row :: Products.Product
		local ok = Data.update(player, function(p: any)
			local before = p.coins
			Receipts.add(p.receipts, purchaseId, Schema.MAX_RECEIPTS)
			Reward.grant(player, item.coins, "purchase", item.key)
			assert(p.coins == before + (item.coins :: number), "coins were not granted") -- rolls both back
		end)
		if not ok then
			return "notReady", false
		end
	end
	if decision == "granted" or decision == "duplicate" then
		return decision, Data.flush(player)
	end
	return decision, false
end

local function productById(id: any): Products.Product?
	for _, row in Products do
		if row.kind == "product" and row.id ~= 0 and row.id == id then
			return row
		end
	end
	return nil
end

-- "Not processed" is only tried again at the next purchase or the next join, and receipts from the
-- Store page arrive right at the join. So wait for the profile instead of refusing at once.
local function waitForProfile(player: Player)
	local deadline = os.clock() + Config.Shop.ReceiptWait
	while Data and not Data.get(player) and player.Parent and os.clock() < deadline do
		task.wait(Config.Shop.ReceiptPoll)
	end
end

local function process(info: any): boolean
	local row = productById(info.ProductId)
	local player = Players:GetPlayerByUserId(info.PlayerId)
	if not row then
		warn(`[Purchase] receipt for a product that is not in Defs.Products: {info.ProductId}`)
		return false
	elseif not player then
		return false
	end
	waitForProfile(player)
	return Receipts.closes(settle(player, row, info.PurchaseId))
end

local function processReceipt(info: any): Enum.ProductPurchaseDecision
	local ok, closed = pcall(process, info)
	if not ok then
		warn(`[Purchase] receipt failed: {closed}`)
	end
	return if ok and closed
		then Enum.ProductPurchaseDecision.PurchaseGranted
		else Enum.ProductPurchaseDecision.NotProcessedYet
end

-- Service ------------------------------------------------------------------

function Purchase.init() end

function Purchase.start()
	Data = service("Data")
	Reward = service("Reward")
	local attendance = service("Attendance")
	if Reward then
		Reward.addMultiplierSource(DOUBLE, function(player: Player): number
			return if Purchase.owns(player, DOUBLE) then Config.Shop.CoinMultiplier else 1
		end)
	end
	if attendance then
		attendance.addBonusSource(VIP, function(player: Player): number
			return if Purchase.owns(player, VIP) then Config.Shop.VipStampBonus else 1
		end)
	end

	MarketplaceService.ProcessReceipt = processReceipt
	MarketplaceService.PromptGamePassPurchaseFinished:Connect(onPassPrompt)
	Players.PlayerAdded:Connect(onPlayer)
	Players.PlayerRemoving:Connect(function(player: Player)
		passes[player] = nil
	end)
	for _, player in Players:GetPlayers() do
		onPlayer(player)
	end
end

-- Tests, Studio only -------------------------------------------------------

local debugApi = {}
Purchase.debug = debugApi

-- A fake receipt through the real path. Works while the product id is 0. Yields for the save.
function debugApi.receipt(player: Player, productKey: string, purchaseId: string): string
	assert(RunService:IsStudio(), "Studio only")
	return (settle(player, byKey[productKey], purchaseId))
end

function debugApi.setOwned(player: Player, passKey: string, owned: boolean)
	assert(RunService:IsStudio(), "Studio only")
	local row = byKey[passKey]
	assert(row and row.kind == "pass", "unknown pass")
	setOwned(player, passKey, owned)
end

return Purchase
