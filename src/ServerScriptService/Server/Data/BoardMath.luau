--!strict
-- Rules of the two leaderboards. Pure logic: no Roblox services, so tools/test_boards.luau runs it as it is.
-- "finishes": finishes of all time. "weekly": floors of one week; every week has its own store.

export type Board = "finishes" | "weekly"
export type Entry = { userId: number, value: number }
export type Row = { userId: number, name: string, value: number }
export type Payload = { finishes: { Row }, weekly: { Row }, week: number }
export type Scores = { finishes: number, weekly: number, week: number }
export type StoreNames = { finishes: string, weekly: string }
export type Write = { store: string, value: number }
-- Every function may yield and may error.
export type Store = {
	raise: (name: string, userId: number, value: number) -> (), -- never lowers a stored value
	set: (name: string, userId: number, value: number) -> (),
	top: (name: string, count: number) -> { Entry }, -- values above zero only
}
export type Names = {
	remember: (userId: number, name: string) -> (),
	get: (userId: number) -> string, -- may yield
}

local MAX_VALUE = 2 ^ 53
local BOARDS: { Board } = { "finishes", "weekly" }

local BoardMath = {}

-- Ordered stores take whole numbers only.
function BoardMath.whole(value: any): number
	if type(value) ~= "number" or value ~= value then
		return 0
	end
	return math.clamp(math.floor(value), 0, MAX_VALUE)
end

function BoardMath.storeName(names: StoreNames, board: Board, week: number, suffix: string): string
	return (if board == "weekly" then names.weekly .. string.format("%d", week) else names.finishes) .. suffix
end

-- What a profile is worth on both boards. Floors of an earlier week count as none.
function BoardMath.scores(profile: any, week: number): Scores
	return {
		finishes = BoardMath.whole(profile.stats.finishes),
		weekly = if profile.weekly.week == week then BoardMath.whole(profile.weekly.floors) else 0,
		week = week,
	}
end

-- Writes that are still needed. `written` holds the last value this server stored, by store name.
function BoardMath.due(scores: Scores, written: { [string]: number }, names: StoreNames, suffix: string): { Write }
	local list: { Write } = {}
	for _, board in BOARDS do
		local store = BoardMath.storeName(names, board, scores.week, suffix)
		local value = scores[board]
		if written[store] ~= value then
			table.insert(list, { store = store, value = value })
		end
	end
	return list
end

-- Highest first. Equal values are ordered by user id, so the list does not flicker between reads.
function BoardMath.top(entries: { Entry }, count: number): { Entry }
	local list: { Entry } = {}
	for _, entry in entries do
		if entry.value > 0 then
			table.insert(list, entry)
		end
	end
	table.sort(list, function(a: Entry, b: Entry): boolean
		if a.value ~= b.value then
			return a.value > b.value
		end
		return a.userId < b.userId
	end)
	return table.move(list, 1, math.min(count, #list), 1, {})
end

function BoardMath.rows(entries: { Entry }, nameOf: (number) -> string): { Row }
	local rows: { Row } = {}
	for i, entry in entries do
		rows[i] = { userId = entry.userId, name = nameOf(entry.userId), value = entry.value }
	end
	return rows
end

local function sameRows(a: { Row }, b: { Row }): boolean
	if #a ~= #b then
		return false
	end
	for i, row in a do
		local other = b[i]
		if row.userId ~= other.userId or row.name ~= other.name or row.value ~= other.value then
			return false
		end
	end
	return true
end

function BoardMath.same(a: Payload, b: Payload): boolean
	return a.week == b.week and sameRows(a.finishes, b.finishes) and sameRows(a.weekly, b.weekly)
end

-- Runs fn until it works. The wait doubles after each failure.
function BoardMath.retry(fn: () -> any, attempts: number, delay: number, wait: (number) -> ()): (boolean, any)
	local ok, result = false, nil :: any
	for attempt = 1, attempts do
		ok, result = pcall(fn)
		if ok or attempt == attempts then
			break
		end
		wait(delay * 2 ^ (attempt - 1))
	end
	return ok, result
end

-- Name cache. A name that was found is never asked for again; after `tries` failures the fallback stays.
function BoardMath.newNames(resolve: (number) -> string, tries: number, fallback: string): Names
	local known: { [number]: string } = {}
	local failures: { [number]: number } = {}
	return {
		remember = function(userId: number, name: string)
			known[userId] = name
		end,
		get = function(userId: number): string
			if known[userId] then
				return known[userId]
			end
			local failed = failures[userId] or 0
			if failed >= tries then
				return fallback
			end
			local ok, name = pcall(resolve, userId)
			if ok and type(name) == "string" and name ~= "" then
				known[userId] = known[userId] or name
				return known[userId]
			end
			failures[userId] = failed + 1
			return fallback
		end,
	}
end

-- Same behaviour as the ordered stores, but it only lives as long as the server.
function BoardMath.memoryStore(): Store
	local stores: { [string]: { [number]: number } } = {}
	local function open(name: string): { [number]: number }
		local store = stores[name] or {}
		stores[name] = store
		return store
	end
	return {
		raise = function(name: string, userId: number, value: number)
			local store = open(name)
			store[userId] = math.max(store[userId] or 0, value)
		end,
		set = function(name: string, userId: number, value: number)
			open(name)[userId] = value
		end,
		top = function(name: string, count: number): { Entry }
			local entries: { Entry } = {}
			for userId, value in open(name) do
				table.insert(entries, { userId = userId, value = value })
			end
			return BoardMath.top(entries, count)
		end,
	}
end

return BoardMath
