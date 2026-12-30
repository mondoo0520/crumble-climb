--!strict
-- Test hook, Studio only: ServerStorage.WT_Debug:Invoke(op, a, b, c). Ops: docs/CONTRACT.md 7
-- and 12.5. Every result is a plain table that JSONEncode accepts.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local Round = require(script.Parent.Round)

local HOOK = "WT_Debug"
local BOT_ID = -1000000 -- bots count down from here; Studio test players use -1, -2, ...
local BOT_SECONDS = 4 -- the first bot needs this long per floor, each further one a second more
local MAX_BOTS = 12

local Debug = {}
local bots = 0

-- Same as Round.snapshot, with text keys so that it survives the BindableFunction and JSON.
local function snapshot(): any
	local result = Round.snapshot()
	local players = {}
	for id, record in result.players do
		players[tostring(id)] = record
	end
	result.players = players
	return result
end

local ops: { [string]: (any, any, any) -> any } = {}

function ops.state()
	return snapshot()
end

function ops.phase(phase: any)
	return { ok = Round.forcePhase(tostring(phase)) }
end

function ops.clear(userId: any, n: any)
	local ok = Round.debug.clear(userId, n)
	return { ok = ok, player = snapshot().players[tostring(userId)] }
end

function ops.tp(userId: any, n: any)
	return { ok = Round.debug.tp(userId, n) }
end

function ops.collapse()
	local floor = Round.debug.collapse()
	return { ok = floor > 0, floor = floor }
end

function ops.collapseOn(on: any)
	Round.debug.setCollapse(on == true)
	return { ok = true, collapseOn = on == true }
end

function ops.fast(on: any)
	Round.debug.setFast(on == true)
	return { ok = true, fast = on == true }
end

function ops.seed(value: any)
	Round.debug.setSeed(assert(tonumber(value), "seed needs a number"))
	return { ok = true, seed = value }
end

function ops.plan(sections: any)
	assert(type(sections) == "table", "plan needs a list of section ids")
	local ok = Round.debug.setPlan(sections)
	return { ok = ok, error = if ok then nil else "Services.Tower has no setPlan" }
end

function ops.bot(count: any)
	local wanted = math.clamp(math.floor(tonumber(count) or 1), 1, MAX_BOTS)
	for i = 1, wanted do
		bots += 1
		Round.debug.addBot(BOT_ID - bots, `봇{bots}`, BOT_SECONDS + i - 1)
	end
	return { ok = true, added = wanted }
end

-- M3 ops (CONTRACT 12.5). They reach the other services through their own functions, so the
-- rules are the same as for a real player. A missing service answers ok = false.
local function need(name: string): any
	local module = script.Parent:FindFirstChild(name)
	assert(module and module:IsA("ModuleScript"), `service missing: {name}`)
	return require(module) :: any
end

local function playerOf(userId: any): Player
	return assert(Players:GetPlayerByUserId(tonumber(userId) or 0), "no such player")
end

function ops.profile(userId: any)
	local profile = need("Data").debug.snapshot(playerOf(userId))
	return { ok = profile ~= nil, profile = profile }
end

function ops.reload(userId: any)
	return { ok = need("Data").debug.reload(playerOf(userId)) }
end

function ops.grant(userId: any, amount: any)
	local total = need("Reward").grant(playerOf(userId), assert(tonumber(amount), "grant needs a number"), "debug")
	return { ok = true, granted = total }
end

function ops.spend(userId: any, amount: any)
	return { ok = need("Reward").spend(playerOf(userId), assert(tonumber(amount), "spend needs a number"), "debug") }
end

function ops.boardRefresh()
	need("Leaderboard").debug.refresh()
	return { ok = true }
end

function ops.boardSet(board: any, userId: any, value: any)
	return { ok = need("Leaderboard").debug.set(board, userId, value) }
end

function ops.boardSnapshot()
	return need("Leaderboard").debug.snapshot()
end

function ops.day(offset: any)
	need("Attendance").debug.setDayOffset(tonumber(offset) or 0)
	return { ok = true, offset = tonumber(offset) or 0 }
end

function ops.stamp(userId: any)
	local ok, day, coins, reason = need("Attendance").debug.claim(playerOf(userId))
	return { ok = ok, day = day, coins = coins, reason = reason }
end

function ops.title(userId: any, titleId: any)
	local ok, reason = need("Progress").equipTitle(playerOf(userId), tostring(titleId or ""))
	return { ok = ok, reason = reason }
end

function ops.buy(userId: any, id: any)
	local ok, reason = need("Shop").debug.buy(playerOf(userId), tostring(id))
	return { ok = ok, reason = reason }
end

function ops.equip(userId: any, id: any)
	local ok, reason = need("Shop").debug.equip(playerOf(userId), tostring(id))
	return { ok = ok, reason = reason }
end

function ops.receipt(userId: any, productKey: any, purchaseId: any)
	local result = need("Purchase").debug.receipt(playerOf(userId), tostring(productKey), tostring(purchaseId))
	return { ok = result == "granted", result = result }
end

function ops.own(userId: any, passKey: any, owned: any)
	need("Purchase").debug.setOwned(playerOf(userId), tostring(passKey), owned == true)
	return { ok = true, owned = owned == true }
end

-- what: "start", "skip", "new" (first visit) or "state"
function ops.lesson(userId: any, what: any)
	return need("Lesson").debug.run(playerOf(userId), tostring(what or "state"))
end

function Debug.init()
	if not RunService:IsStudio() then
		return
	end
	local hook = Instance.new("BindableFunction")
	hook.Name = HOOK
	hook.OnInvoke = function(op: any, a: any, b: any, c: any): any
		local handler = ops[op]
		if not handler then
			return { ok = false, error = `unknown op {op}` }
		end
		local ok, result = pcall(handler, a, b, c)
		if not ok then
			return { ok = false, error = tostring(result) }
		end
		return result
	end
	hook.Parent = ServerStorage
end

function Debug.start() end

return Debug
