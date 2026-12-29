--!strict
-- Tests for the shop and purchases. Run from the project folder: lune run tools/test_shop.luau
-- Part 1 tests the tables and pure rules. Part 2 runs the real services against small fakes.

local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local roblox: any = require("@lune/roblox")
local task = require("@lune/task")
local harness = require("./harness")

local Cosmetics = harness.load("ReplicatedStorage/Shared/Defs/Cosmetics")
local Products = harness.load("ReplicatedStorage/Shared/Defs/Products")
local ShopRules = harness.load("ServerScriptService/Server/Data/ShopRules")
local Receipts = harness.load("ServerScriptService/Server/Data/Receipts")
local Schema = harness.load("ServerScriptService/Server/Data/Schema")

local STYLES = "src/StarterPlayer/StarterPlayerScripts/Client/Controllers/Effects/Styles.luau"
local Styles = (luau.load(fs.readFile(STYLES), {
	debugName = STYLES,
	environment = {
		Color3 = roblox.Color3, ColorSequence = roblox.ColorSequence, ColorSequenceKeypoint = roblox.ColorSequenceKeypoint,
		NumberSequence = roblox.NumberSequence, Vector3 = roblox.Vector3, table = table, type = type,
	},
	injectGlobals = false,
}) :: any)()

local passed, total = 0, 0
local function check(ok: any, name: string)
	total += 1
	if ok then
		passed += 1
	else
		print("FAIL " .. name)
	end
end
local function equal(value: any, expected: any, name: string)
	check(value == expected, `{name}: got {value}, expected {expected}`)
end
local function result(ok: boolean, reason: string, wanted: string, name: string)
	check(reason == wanted and ok == (wanted == "ok"), `{name}: got {ok} {reason}, expected {wanted}`)
end

-- Part 1 -------------------------------------------------------------------

local RED_BAND = 0.07 -- share of the hue circle on each side of red
local GRAY = 0.15 -- below this saturation a color has no hue
local MIN_LOOK_GAP = 0.2 -- average color distance between two looks of one slot (0 to 1.7)

local index = ShopRules.index(Cosmetics)
local passKeys: { [string]: boolean } = {}

do -- products
	local keys: { [string]: boolean } = {}
	local coins: { [string]: number } = {}
	check(#Products > 0, "products are an array")
	for _, row in Products do
		check(not keys[row.key], row.key .. " is unique")
		keys[row.key] = true
		equal(row.id, 0, row.key .. " is switched off")
		check(row.robux > 0 and #row.name > 0, row.key .. " has a name and a planned price")
		if row.kind == "pass" then
			passKeys[row.key] = true
			equal(row.coins, nil, row.key .. " pays no coins")
		else
			equal(row.kind, "product", row.key .. " kind")
			coins[row.key] = row.coins
		end
	end
	check(passKeys.DoubleCoins and passKeys.Vip, "the two base passes exist")
	check(coins.CoinsSmall == 500 and coins.CoinsMedium == 1500 and coins.CoinsLarge == 5000, "three coin packs")
end

do -- cosmetics
	local counts = { trail = 0, dash = 0, land = 0, bell = 0 }
	local cheapest = { trail = math.huge, dash = math.huge, land = math.huge, bell = math.huge }
	local ids: { [string]: boolean }, names: { [string]: boolean }, orders: { [string]: boolean } = {}, {}, {}
	local packs: { [string]: { [string]: boolean } } = {}
	local sum, highest, rows = 0, 0, 0
	for _, row in Cosmetics do
		rows += 1
		check(not ids[row.id] and #row.id <= 40, row.id .. " is unique and short enough for the remote")
		check(not names[row.name], row.id .. " has its own name")
		ids[row.id], names[row.name] = true, true
		check(table.find(ShopRules.SLOTS, row.slot), row.id .. " slot")
		local place = `{row.slot}{row.order}`
		check(not orders[place], place .. " is used once")
		orders[place] = true
		check((row.price == nil) ~= (row.pass == nil), row.id .. " has a price or a pass")
		if row.price then
			counts[row.slot] += 1
			sum += row.price
			highest = math.max(highest, row.price)
			cheapest[row.slot] = math.min(cheapest[row.slot], row.price)
			check(row.price >= 200 and row.price <= 6000 and row.price % 1 == 0, row.id .. " price range")
		else
			check(passKeys[row.pass], row.id .. " names an existing pass")
			packs[row.pass] = packs[row.pass] or {}
			packs[row.pass][row.slot] = true
		end
	end
	equal(rows, #Cosmetics, "a plain array")
	check(counts.trail == 8 and counts.dash == 5 and counts.land == 4 and counts.bell == 3, "8, 5, 4, 3 for coins")
	check(sum >= 30000 and sum <= 45000, `sum of the prices: {sum}`)
	equal(highest, 6000, "most expensive")
	for slot, price in cheapest do
		check(price <= 480, `first {slot} within four rounds: {price}`)
	end
	check(packs.Vip and packs.Vip.trail, "VIP has a trail")
	for key in passKeys do
		if string.sub(key, 1, 6) == "Bundle" then
			local pack = packs[key] or {}
			check(pack.trail and pack.dash and pack.land and pack.bell, key .. " fills all four slots")
		end
	end
end

do -- looks
	local function hueSat(c: any): (number, number)
		local high, low = math.max(c.R, c.G, c.B), math.min(c.R, c.G, c.B)
		local span = high - low
		if span < 1e-6 then
			return 0, 0
		end
		local h = if high == c.R then (c.G - c.B) / span elseif high == c.G then 2 + (c.B - c.R) / span else 4 + (c.R - c.G) / span
		return (h / 6) % 1, span / high
	end
	-- Color of the sequence at t, as { R, G, B }.
	local function at(sequence: any, t: number): any
		local points = sequence.Keypoints
		for i = 2, #points do
			local a, b = points[i - 1], points[i]
			if t <= b.Time then
				local share = (t - a.Time) / (b.Time - a.Time)
				local function mix(x: number, y: number): number
					return x + (y - x) * share
				end
				return { R = mix(a.Value.R, b.Value.R), G = mix(a.Value.G, b.Value.G), B = mix(a.Value.B, b.Value.B) }
			end
		end
		return points[#points].Value
	end
	local function gap(a: any, b: any): number
		local sum = 0
		for step = 0, 4 do
			local x, y = at(a, step / 4), at(b, step / 4)
			sum += math.sqrt((x.R - y.R) ^ 2 + (x.G - y.G) ^ 2 + (x.B - y.B) ^ 2)
		end
		return sum / 5
	end

	local bySlot: { [string]: { any } } = { trail = {}, dash = {}, land = {} }
	for slot, list in bySlot do
		table.insert(list, { id = "default", style = Styles.get("") })
	end
	local nearest, nearestPair = math.huge, ""
	for _, row in Cosmetics do
		if row.slot ~= "bell" then
			check(Styles.has(row.id), row.id .. " has a look")
			local style = Styles.get(row.id)
			for step = 0, 8 do
				local hue, sat = hueSat(at(style.color, step / 8))
				check(sat < GRAY or math.min(hue, 1 - hue) >= RED_BAND, `{row.id} is not red at {step / 8}: hue {hue}`)
			end
			check(style.ringWidth > 0 and style.ringWidth <= 1 and style.bandTail >= 0 and style.bandTail <= 1, row.id .. " widths")
			check(style.opacity > 0 and style.opacity <= 1 and style.ringDust <= 8 and style.bandDust <= 8, row.id .. " limits")
			for _, other in bySlot[row.slot] do
				local distance = gap(style.color, other.style.color)
				if distance < nearest then
					nearest, nearestPair = distance, `{row.id} and {other.id}`
				end
				check(distance >= MIN_LOOK_GAP, `{row.id} differs from {other.id}: {distance}`)
			end
			table.insert(bySlot[row.slot], { id = row.id, style = style })
		end
	end
	check(Styles.has("default") and not Styles.has("nothing") and Styles.get("nothing") == Styles.get("default"), "fallback look")
	print(string.format("closest looks: %s, %.2f", nearestPair, nearest))
end

do -- rules
	local profile = Schema.default()
	local soda, vip = index.soda_pop, index.vip_ribbon
	local function buy(row: any, p: any, pass: boolean?, wanted: string, name: string)
		local ok, reason = ShopRules.canBuy(row, p, pass)
		result(ok, reason, wanted, name)
	end
	local function equip(row: any, p: any, pass: boolean?, wanted: string, name: string)
		local ok, reason = ShopRules.canEquip(row, p, pass)
		result(ok, reason, wanted, name)
	end
	buy(soda, nil, nil, "notReady", "buy without a profile")
	buy(nil, profile, nil, "unknown", "buy an unknown id")
	profile.coins = 199
	buy(soda, profile, nil, "coins", "one coin short")
	profile.coins = 200
	buy(soda, profile, nil, "ok", "exact price")
	profile.owned.soda_pop = true
	buy(soda, profile, nil, "owned", "buy twice")
	profile.coins = 99999
	buy(vip, profile, false, "locked", "coins do not buy a pass item")
	buy(vip, profile, nil, "locked", "nor while the pass check runs")
	buy(vip, profile, true, "owned", "the pass brings it")
	profile.owned.vip_ribbon = true
	buy(vip, profile, false, "locked", "a stray owned entry does not replace the pass")
	equip(vip, profile, false, "locked", "same for equip")

	equip(soda, nil, nil, "notReady", "equip without a profile")
	equip(nil, profile, nil, "unknown", "equip an unknown id")
	equip(index.pudding, profile, nil, "notOwned", "equip without owning")
	equip(soda, profile, nil, "ok", "equip an owned item")
	equip(vip, profile, true, "ok", "equip with the pass")

	local ok, reason = ShopRules.canUnequip("trail", profile)
	result(ok, reason, "ok", "unequip")
	ok, reason = ShopRules.canUnequip("hat", profile)
	result(ok, reason, "unknown", "unequip a slot that does not exist")
	ok, reason = ShopRules.canUnequip("trail", nil)
	result(ok, reason, "notReady", "unequip without a profile")

	equal(ShopRules.review("trail", "", nil, profile, nil), "keep", "an empty slot is fine")
	equal(ShopRules.review("trail", "soda_pop", soda, profile, nil), "keep", "owned stays on")
	equal(ShopRules.review("dash", "soda_pop", soda, profile, nil), "drop", "a trail in the dash slot")
	equal(ShopRules.review("trail", "gone", nil, profile, nil), "drop", "an id that left the table")
	equal(ShopRules.review("trail", "pudding", index.pudding, profile, nil), "drop", "never bought")
	equal(ShopRules.review("trail", "vip_ribbon", vip, profile, true), "keep", "pass still owned")
	equal(ShopRules.review("trail", "vip_ribbon", vip, profile, nil), "wait", "pass not checked yet")
	equal(ShopRules.review("trail", "vip_ribbon", vip, profile, false), "drop", "pass lost")
end

do -- receipts
	local list = {}
	equal(Receipts.decide(list, 500, "p1"), "granted", "first receipt")
	Receipts.add(list, "p1", 3)
	equal(Receipts.decide(list, 500, "p1"), "duplicate", "same receipt")
	equal(Receipts.decide(nil, 500, "p1"), "notReady", "no profile")
	equal(Receipts.decide(list, nil, "p2"), "unknown", "unknown product")
	equal(Receipts.decide(list, 500, ""), "unknown", "empty id")
	equal(Receipts.decide(list, 500, string.rep("x", 101)), "unknown", "an id the schema would drop")
	for i = 2, 5 do
		Receipts.add(list, "p" .. i, 3)
	end
	equal(table.concat(list, " "), "p3 p4 p5", "the cap keeps the newest")
	check(Receipts.closes("granted", true) and Receipts.closes("duplicate", true), "saved receipts close")
	check(not Receipts.closes("granted", false) and not Receipts.closes("duplicate", false), "unsaved ones stay open")
	check(not Receipts.closes("notReady", true) and not Receipts.closes("unknown", true), "others stay open")

	local profile = Schema.default()
	for i = 1, Schema.MAX_RECEIPTS + 5 do
		Receipts.add(profile.receipts, "id" .. i, Schema.MAX_RECEIPTS)
	end
	local stored = Schema.migrate(profile).receipts
	check(#stored == Schema.MAX_RECEIPTS and stored[#stored] == "id" .. (Schema.MAX_RECEIPTS + 5), "saving keeps the list")
end

-- Part 2: the services -----------------------------------------------------

local SERVICES = "ServerScriptService/Server/Services/"
local warnings: { string } = {}

local function event(): any
	local handlers = {}
	return {
		Connect = function(_, handler: any)
			table.insert(handlers, handler)
		end,
		Fire = function(_, ...: any)
			for _, handler in table.clone(handlers) do
				task.spawn(handler, ...)
			end
		end,
	}
end

-- One fake server with real Data, Reward, Progress, Attendance, Purchase and Shop.
-- ids: product key -> id, to switch items on.
local function boot(ids: { [string]: number }, owned: { [number]: any }): any
	local server: any = { answers = {}, syncs = 0, down = false, economy = {}, passCalls = 0 }
	local remotes: { [string]: any } = {}
	local Net = {}
	function Net.get(name: string): any
		remotes[name] = remotes[name] or {
			OnServerEvent = event(),
			FireClient = function(_, _player: any, ...: any)
				if name == "ShopResult" then
					table.insert(server.answers, { ... })
				elseif name == "ProfileSync" then
					server.syncs += 1
					server.snapshot = ...
				end
			end,
		}
		return remotes[name]
	end

	local list: { any } = {}
	local Players: any = { PlayerAdded = event(), PlayerRemoving = event() }
	function Players:GetPlayers(): { any }
		return table.clone(list)
	end
	function Players:GetPlayerByUserId(id: number): any
		for _, player in list do
			if player.UserId == id then
				return player
			end
		end
		return nil
	end
	function server.join(id: number): any
		local attributes = {}
		local player: any = { UserId = id, Parent = Players }
		function player:SetAttribute(name: string, value: any)
			attributes[name] = value
		end
		function player:GetAttribute(name: string): any
			return attributes[name]
		end
		table.insert(list, player)
		Players.PlayerAdded:Fire(player)
		return player
	end

	local records: { [string]: any } = {}
	server.records = records
	local Market: any = { PromptGamePassPurchaseFinished = event() }
	function Market:UserOwnsGamePassAsync(_: number, id: number): boolean
		server.passCalls += 1
		local answer = owned[id]
		if answer == "error" then
			error("market is down")
		end
		return answer == true
	end
	server.Market = Market
	local services: { [string]: any } = {
		Players = Players,
		MarketplaceService = Market,
		HttpService = {},
		RunService = {
			IsStudio = function(): boolean
				return true
			end,
		},
		AnalyticsService = {
			LogEconomyEvent = function(_, _: any, _: any, _: any, amount: number, _: number, kind: string, sku: string)
				table.insert(server.economy, `{kind} {sku} {amount}`)
			end,
		},
		DataStoreService = {
			GetDataStore = function(): any
				return {
					GetAsync = function() end,
					UpdateAsync = function(_, key: string, transform: any): any
						if server.down then
							error("store is down")
						end
						local value = transform(records[key])
						if value ~= nil then
							records[key] = value
						end
						return value
					end,
				}
			end,
		},
	}
	-- Enum.A.B.Name is "B".
	local Enum = setmetatable({}, {
		__index = function()
			return setmetatable({}, {
				__index = function(_, item: string)
					return { Name = item }
				end,
			})
		end,
	})

	local fakes: { [string]: any } = {
		["ReplicatedStorage/Shared/Net"] = Net,
		[SERVICES .. "Round"] = { Ended = event() },
	}
	local loaded: { [string]: any } = {}
	local nodes: { [string]: any } = {}
	local function node(path: string): any
		if not nodes[path] then
			nodes[path] = setmetatable({
				path = path,
				FindFirstChild = function(_, name: string): any
					return node(path .. "/" .. name)
				end,
			}, {
				__index = function(_, name: string): any
					return node(if name == "Parent" then assert(string.match(path, "^(.*)/[^/]+$")) else path .. "/" .. name)
				end,
			})
		end
		return nodes[path]
	end
	local function load(path: string): any
		if fakes[path] then
			return fakes[path]
		end
		if loaded[path] == nil then
			local chunk: any = luau.load(fs.readFile("src/" .. path .. ".luau"), {
				debugName = path,
				injectGlobals = false,
				environment = {
					script = node(path), Enum = Enum, task = task, os = { time = os.time, clock = os.clock },
					game = {
						JobId = "test",
						GetService = function(_, name: string): any
							return services[name] or node(name)
						end,
						BindToClose = function() end,
					},
					require = function(target: any): any
						return load(target.path)
					end,
					warn = function(message: string)
						table.insert(warnings, message)
					end,
					Vector3 = roblox.Vector3, Vector2 = roblox.Vector2, CFrame = roblox.CFrame,
					math = math, table = table, string = string, assert = assert, error = error,
					setmetatable = setmetatable, tostring = tostring, tonumber = tonumber, type = type,
					pairs = pairs, ipairs = ipairs, next = next, pcall = pcall, select = select,
				},
			} :: any)
			loaded[path] = chunk()
		end
		return loaded[path]
	end

	local config = load("ReplicatedStorage/Shared/Config")
	config.Data.RetryAttempts = 1 -- a dead store answers at once
	config.Data.SyncInterval = 0
	config.Shop.PassRetryDelay = 0
	config.Shop.ReceiptPoll = 0.05
	for _, row in load("ReplicatedStorage/Shared/Defs/Products") do
		row.id = ids[row.key] or row.id
	end
	for _, name in { "Data", "Reward", "Progress", "Attendance", "Purchase", "Shop" } do
		server[name] = load(SERVICES .. name)
	end
	for _, name in { "Data", "Reward", "Progress", "Attendance", "Purchase", "Shop" } do
		task.spawn(server[name].start)
	end
	task.wait(0.1)

	function server.send(player: any, op: any, id: any): string
		server.answers = {}
		remotes.Shop.OnServerEvent:Fire(player, op, id)
		local answer = server.answers[1]
		return if answer then `{answer[1]} {answer[2]} {answer[3]} {answer[4]}` else "nothing"
	end
	function server.receipt(userId: number, productId: number, purchaseId: string): string
		return Market.ProcessReceipt({ PlayerId = userId, ProductId = productId, PurchaseId = purchaseId }).Name
	end
	return server
end

do -- everything switched off
	local server = boot({}, {})
	local player = server.join(1)
	task.wait(0.05)
	local Shop, Purchase, Data = server.Shop, server.Purchase, server.Data
	equal(server.passCalls, 0, "id 0: Roblox is not asked")
	equal(Purchase.enabled("Vip"), false, "Vip is off")
	equal(Purchase.owns(player, "Vip"), false, "and not owned")
	equal(player:GetAttribute("WT_Vip"), false, "WT_Vip")
	equal(player:GetAttribute("WT_FxTrail"), "", "no trail")
	equal(server.receipt(1, 0, "real-1"), "NotProcessedYet", "a receipt with product id 0")
	equal(Data.get(player).coins, 0, "pays nothing")

	equal(server.send(player, "buy", "soda_pop"), "buy soda_pop false coins", "buy without coins")
	server.Reward.grant(player, 1000, "debug")
	equal(server.send(player, "buy", "soda_pop"), "buy soda_pop true ok", "buy")
	equal(Data.get(player).coins, 800, "coins after buying")
	equal(server.economy[#server.economy], "Shop soda_pop 200", "logged under the cosmetic id")
	equal(server.send(player, "buy", "soda_pop"), "buy soda_pop false owned", "buy again")
	equal(Data.get(player).coins, 800, "no second payment")
	equal(server.send(player, "equip", "soda_pop"), "equip soda_pop true ok", "equip")
	equal(player:GetAttribute("WT_FxTrail"), "soda_pop", "attribute follows")
	equal(server.send(player, "buy", "nope"), "buy nope false unknown", "unknown id")
	task.wait(1.6) -- fill the bucket again
	equal(server.send(player, "unequip", "trail"), "unequip trail true ok", "unequip")
	equal(player:GetAttribute("WT_FxTrail"), "", "attribute cleared")
	equal(server.send(player, "title", "first_finish"), "title first_finish false notOwned", "title not earned")
	equal(server.send(player, "title", ""), "title  true ok", "title off")
	equal(server.send(player, "buy", { "soda_pop" }), "nothing", "a table as id")
	equal(server.send(player, "grant", "soda_pop"), "nothing", "an unknown op")
	equal(server.send(player, "buy", string.rep("x", 41)), "nothing", "a long id")
	equal(server.send(player, "buy", "clover"), "buy clover false busy", "too many calls")
	equal(server.send(player, "buy", "clover"), "nothing", "busy is said once")
	equal(server.send({ UserId = 9, Parent = 1 }, "buy", "clover"), "buy clover false notReady", "no profile")

	-- A payment that fails takes the item back.
	local spend = server.Reward.spend
	server.Reward.spend = function(): boolean
		return false
	end
	local ok, reason = Shop.debug.buy(player, "spoon_bell")
	server.Reward.spend = spend
	check(not ok and reason == "notReady" and not Data.get(player).owned.spoon_bell, "failed payment leaves nothing")
	equal(Data.get(player).coins, 800, "and no coins are gone")

	-- Faked passes.
	equal(server.Reward.floor(player, 1, false), 12, "floor 1 without the pass")
	Purchase.debug.setOwned(player, "DoubleCoins", true)
	equal(server.Reward.floor(player, 1, false), 24, "floor 1 with the pass")
	equal(server.Reward.grant(player, 10, "attendance"), 10, "not on other coins")
	ok, reason = Shop.debug.equip(player, "vip_ribbon")
	result(ok, reason, "locked", "VIP trail without VIP")
	Purchase.debug.setOwned(player, "Vip", true)
	equal(player:GetAttribute("WT_Vip"), true, "WT_Vip on")
	ok, reason = Shop.debug.equip(player, "vip_ribbon")
	result(ok, reason, "ok", "VIP trail with VIP")
	local _, day, coins = server.Attendance.debug.claim(player)
	check(day == 1 and coins == 90, `first stamp with VIP: {day}, {coins}`)
	task.wait(0.05)
	check(server.snapshot.passes.Vip and server.snapshot.passes.DoubleCoins, "ProfileSync lists the passes")
	Data.debug.reload(player)
	equal(player:GetAttribute("WT_FxTrail"), "vip_ribbon", "still on after a reload")
	Purchase.debug.setOwned(player, "Vip", false)
	equal(player:GetAttribute("WT_FxTrail"), "", "pass gone: attribute cleared")
	equal(Data.get(player).equipped.trail, "", "and unequipped")
	check(not pcall(Purchase.debug.setOwned, player, "CoinsSmall", true), "a product is no pass")

	-- Receipts by debug hook, with the double pass on.
	local before = Data.get(player).coins
	equal(Purchase.debug.receipt(player, "CoinsMedium", "d1"), "granted", "debug receipt")
	equal(Data.get(player).coins, before + 1500, "bought coins are not doubled")
	equal(server.economy[#server.economy], "IAP CoinsMedium 1500", "logged under the pack")
	equal(Data.get(player).xp, 24, "and give no xp") -- two floors of 12 base coins
	equal(Purchase.debug.receipt(player, "CoinsMedium", "d1"), "duplicate", "again")
	Data.debug.reload(player)
	equal(Purchase.debug.receipt(player, "CoinsMedium", "d1"), "duplicate", "again after a rejoin")
	equal(Data.get(player).coins, before + 1500, "paid once")
	equal(Purchase.debug.receipt(player, "Vip", "d2"), "unknown", "a pass is no product")
	equal(Purchase.debug.receipt(player, "Nope", "d2"), "unknown", "unknown key")
	equal(Purchase.debug.receipt({ UserId = 9, Parent = 1 }, "CoinsSmall", "d3"), "notReady", "no profile")
end

do -- switched on, with real ids
	local server = boot({ Vip = 11, DoubleCoins = 12, BundleMoon = 13, CoinsSmall = 21 }, { [11] = true, [13] = "error" })
	-- Saved earlier: a VIP trail, and a moon dash whose pass check will fail.
	local saved = Schema.default()
	saved.equipped.trail, saved.equipped.dash, saved.equipped.land = "vip_ribbon", "moon_dash", "firefly_land"
	server.records.User_1 = { profile = saved }
	local player = server.join(1)
	task.wait(0.3)
	local Purchase, Data = server.Purchase, server.Data
	equal(Purchase.owns(player, "Vip"), true, "owned pass")
	equal(player:GetAttribute("WT_FxTrail"), "vip_ribbon", "its trail is on")
	equal(Purchase.status(player, "BundleMoon"), nil, "no answer stays unknown")
	equal(player:GetAttribute("WT_FxDash"), "", "not shown without an answer")
	equal(Data.get(player).equipped.dash, "moon_dash", "but not taken off either")
	equal(Data.get(player).equipped.land, "", "a pass that is off is taken off")
	equal(Purchase.owns(player, "DoubleCoins"), false, "not owned")
	server.Market.PromptGamePassPurchaseFinished:Fire(player, 12, false)
	equal(Purchase.owns(player, "DoubleCoins"), false, "cancelled prompt")
	server.Market.PromptGamePassPurchaseFinished:Fire(player, 12, true)
	equal(Purchase.owns(player, "DoubleCoins"), true, "bought in the game")

	equal(server.receipt(1, 999, "r0"), "NotProcessedYet", "unknown product")
	equal(server.receipt(77, 21, "r0"), "NotProcessedYet", "player not here")
	server.down = true
	equal(server.receipt(1, 21, "r1"), "NotProcessedYet", "store down: the receipt stays open")
	equal(Data.get(player).coins, 500, "coins are there")
	equal(server.receipt(1, 21, "r1"), "NotProcessedYet", "an unsaved duplicate stays open too")
	server.down = false
	equal(server.receipt(1, 21, "r1"), "PurchaseGranted", "closes once it is saved")
	equal(Data.get(player).coins, 500, "paid once")
	local record = server.records.User_1.profile
	check(record.coins == 500 and table.find(record.receipts, "r1"), "coins and id are in the store together")
	equal(server.receipt(1, 21, "r2"), "PurchaseGranted", "the next purchase")
	equal(Data.get(player).coins, 1000, "pays again")

	-- A receipt that comes before the profile waits for it.
	server.down = true
	local early = server.join(2)
	local answer = "waiting"
	task.spawn(function()
		answer = server.receipt(2, 21, "r3")
	end)
	task.wait(0.15)
	equal(answer, "waiting", "receipt before the profile")
	early.Parent = nil
	task.wait(0.15)
	equal(answer, "NotProcessedYet", "player left without a profile")
end

for _, message in warnings do
	check(
		string.find(message, "pass check BundleMoon failed", 1, true)
			or string.find(message, "update failed", 1, true)
			or string.find(message, "not in Defs.Products", 1, true)
			or string.find(message, "load failed for 2", 1, true),
		"unexpected warning: " .. message
	)
end

print(`{passed}/{total} passed`)
process.exit(if passed == total then 0 else 1)
