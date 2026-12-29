--!strict
-- Test hook, Studio only: ServerStorage.WT_Debug:Invoke(op, a, b). Ops: docs/CONTRACT.md 7,
-- plus "fast". Every result is a plain table that JSONEncode accepts.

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

local ops: { [string]: (any, any) -> any } = {}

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

function Debug.init()
	if not RunService:IsStudio() then
		return
	end
	local hook = Instance.new("BindableFunction")
	hook.Name = HOOK
	hook.OnInvoke = function(op: any, a: any, b: any): any
		local handler = ops[op]
		if not handler then
			return { ok = false, error = `unknown op {op}` }
		end
		local ok, result = pcall(handler, a, b)
		if not ok then
			return { ok = false, error = tostring(result) }
		end
		return result
	end
	hook.Parent = ServerStorage
end

function Debug.start() end

return Debug
