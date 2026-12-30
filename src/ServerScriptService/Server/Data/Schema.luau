--!strict
-- The saved profile (docs/CONTRACT.md 12.1): defaults, migration and clean-up. Pure logic.

export type Settings = { sensitivity: number, sound: number, music: number, reduceFx: boolean }
export type Profile = {
	version: number,
	coins: number,
	xp: number,
	owned: { [string]: boolean },
	equipped: { trail: string, dash: string, land: string, bell: string },
	title: string,
	titles: { [string]: boolean },
	stats: {
		rounds: number,
		floors: number,
		finishes: number,
		wins: number,
		cleanFinishes: number,
		hits: number,
	},
	weekly: { week: number, floors: number },
	attendance: { day: number, lastDay: number },
	taught: boolean, -- the lesson is over, done or skipped
	settings: Settings,
	receipts: { string },
}

local MAX_NUMBER = 1e12
local MAX_TEXT = 100 -- characters in an id
local STAMPS = 7

local SETTING_RANGE: { [string]: { number } } = {
	sensitivity = { 0.2, 3 },
	sound = { 0, 1 },
	music = { 0, 1 },
}

-- MIGRATIONS[n] turns the raw table of version n into version n + 1.
local MIGRATIONS: { [number]: (any) -> any } = {}

local Schema = {}

Schema.VERSION = 1
Schema.MAX_NUMBER = MAX_NUMBER
Schema.MAX_RECEIPTS = 50

function Schema.default(): Profile
	return {
		version = Schema.VERSION,
		coins = 0,
		xp = 0,
		owned = {},
		equipped = { trail = "", dash = "", land = "", bell = "" },
		title = "",
		titles = {},
		stats = { rounds = 0, floors = 0, finishes = 0, wins = 0, cleanFinishes = 0, hits = 0 },
		weekly = { week = 0, floors = 0 },
		attendance = { day = 0, lastDay = 0 },
		taught = false,
		settings = { sensitivity = 1, sound = 0.8, music = 0.5, reduceFx = false },
		receipts = {},
	}
end

local function tableOf(value: any): any
	return if type(value) == "table" then value else {}
end

local function finite(value: any): boolean
	return type(value) == "number" and value == value and math.abs(value) ~= math.huge
end

local function count(value: any, max: number?): number
	return if finite(value) then math.clamp(math.floor(value), 0, max or MAX_NUMBER) else 0
end

local function text(value: any): string
	return if type(value) == "string" and #value <= MAX_TEXT then value else ""
end

local function idSet(value: any): { [string]: boolean }
	local set = {}
	for id, on in tableOf(value) do
		if on == true and text(id) ~= "" then
			set[id] = true
		end
	end
	return set
end

-- Returns the value in range, or nil when the key or the type is wrong.
function Schema.setting(key: any, value: any): any
	if key == "reduceFx" then
		return if type(value) == "boolean" then value else nil
	end
	local range = if type(key) == "string" then SETTING_RANGE[key] else nil
	if not range or not finite(value) then
		return nil
	end
	return math.clamp(value, range[1], range[2])
end

-- Always returns a fresh valid profile that shares no table with the input.
function Schema.sanitize(raw: any): Profile
	local source = tableOf(raw)
	local profile = Schema.default()
	profile.coins = count(source.coins)
	profile.xp = count(source.xp)
	profile.owned = idSet(source.owned)
	profile.titles = idSet(source.titles)
	local title = text(source.title)
	profile.title = if profile.titles[title] then title else ""

	local equipped = tableOf(source.equipped)
	for slot in profile.equipped :: any do
		(profile.equipped :: any)[slot] = text(equipped[slot])
	end
	local stats = tableOf(source.stats)
	for name in profile.stats :: any do
		(profile.stats :: any)[name] = count(stats[name])
	end
	local weekly = tableOf(source.weekly)
	profile.weekly = { week = count(weekly.week), floors = count(weekly.floors) }
	local attendance = tableOf(source.attendance)
	profile.attendance = { day = count(attendance.day, STAMPS), lastDay = count(attendance.lastDay) }
	profile.taught = source.taught == true
	local settings = tableOf(source.settings)
	for key in profile.settings :: any do
		local value = Schema.setting(key, settings[key])
		if value ~= nil then
			(profile.settings :: any)[key] = value
		end
	end

	local receipts = {}
	for _, id in ipairs(tableOf(source.receipts)) do
		if text(id) ~= "" then
			table.insert(receipts, id)
		end
	end
	-- Newest last: drop from the front.
	local first = math.max(1, #receipts - Schema.MAX_RECEIPTS + 1)
	profile.receipts = table.move(receipts, first, #receipts, 1, {})
	return profile
end

-- True for data saved by a newer build (seen after a rollback). Loading it would drop what this
-- build does not know, so such a session must not load.
function Schema.isNewer(raw: any): boolean
	local version = if type(raw) == "table" then raw.version else nil
	return finite(version) and version > Schema.VERSION
end

-- Accepts nil, old and damaged data.
function Schema.migrate(raw: any): Profile
	local data = tableOf(raw)
	local version = if finite(data.version) then math.max(0, math.floor(data.version)) else 0
	while version < Schema.VERSION do
		local step = MIGRATIONS[version]
		if step then
			data = step(data)
		end
		version += 1
	end
	return Schema.sanitize(data)
end

return Schema
