--!strict
-- Player profiles: load, save, session lock, ProfileSync and the Settings remote (CONTRACT 12).
-- The rules are in Server.Data.Session and Server.Data.Schema; this file connects them to Roblox.

local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local AttendanceDefs = require(ReplicatedStorage.Shared.Defs.Attendance)
local Config = require(ReplicatedStorage.Shared.Config)
local Net = require(ReplicatedStorage.Shared.Net)
local Signal = require(ReplicatedStorage.Shared.Signal)
local AttendanceMath = require(script.Parent.Parent.Data.AttendanceMath)
local Schema = require(script.Parent.Parent.Data.Schema)
local Session = require(script.Parent.Parent.Data.Session)

export type Profile = Schema.Profile
type Entry = {
	player: Player,
	session: Session.Session?,
	previous: Entry?, -- same user, still saving from an earlier visit to this server
	closing: boolean,
	done: boolean,
	syncedAt: number,
	syncQueued: boolean,
	tokens: number, -- Settings rate limit
	tokensAt: number,
}

local POLL = 0.1
local DAY = 86400

local owner = if game.JobId ~= "" then game.JobId else HttpService:GenerateGUID(false)
local entries: { [Player]: Entry } = {}
local byUser: { [number]: Entry } = {}
local store: Session.Store? = nil
local mode = "store"
local dayOffset = 0

local Data = {}

Data.Loaded = Signal.new() -- (player, profile)
Data.Changed = Signal.new() -- (player)
Data.Closed = Signal.new() -- (player): final save done, drop everything kept for this player

-- Clock --------------------------------------------------------------------

local function utcNow(): number
	return os.time() + dayOffset * DAY
end

-- UTC day number. Tests can shift it.
function Data.today(): number
	return AttendanceMath.day(utcNow())
end

-- ProfileSync --------------------------------------------------------------

local function idList(set: { [string]: boolean }): { string }
	local list = {}
	for id in set do
		table.insert(list, id)
	end
	table.sort(list)
	return list
end

-- Asks Services.Purchase (Part H) which passes the player owns. Works without that module.
local passKeys: { string } = {}
local ownsPass: ((Player, string) -> boolean)? = nil

local function findPasses()
	local products = ReplicatedStorage.Shared.Defs:FindFirstChild("Products")
	local purchase = script.Parent:FindFirstChild("Purchase")
	if not products or not purchase then
		return
	end
	local okDefs, defs = pcall(require :: any, products)
	local okService, service = pcall(require :: any, purchase)
	if not okDefs or not okService or type(defs) ~= "table" or type(service) ~= "table" then
		return
	end
	for _, item in defs do
		if type(item) == "table" and item.kind == "pass" and type(item.key) == "string" then
			table.insert(passKeys, item.key)
		end
	end
	ownsPass = service.owns
end

local function passesOf(player: Player): { [string]: boolean }
	local passes = {}
	if ownsPass then
		for _, key in passKeys do
			local ok, owned = pcall(ownsPass, player, key)
			if ok and owned == true then
				passes[key] = true
			end
		end
	end
	return passes
end

local function payload(player: Player, profile: Profile): any
	local now = utcNow()
	local today = AttendanceMath.day(now)
	local claimable = AttendanceMath.claimable(profile.attendance, today)
	return {
		owned = idList(profile.owned),
		titles = idList(profile.titles),
		equipped = profile.equipped,
		title = profile.title,
		attendance = {
			day = AttendanceMath.shown(profile.attendance, today, #AttendanceDefs.Rewards),
			claimable = claimable,
			nextIn = if claimable then 0 else AttendanceMath.secondsLeft(now),
		},
		settings = profile.settings,
		passes = passesOf(player),
		stats = profile.stats,
	}
end

-- Sends ProfileSync soon. Calls in between are merged into one.
function Data.sync(player: Player)
	local entry = entries[player]
	if not entry or entry.syncQueued then
		return
	end
	entry.syncQueued = true
	task.delay(math.max(0, entry.syncedAt + Config.Data.SyncInterval - os.clock()), function()
		entry.syncQueued = false
		local profile = Data.get(player)
		if profile and entries[player] == entry and player.Parent then
			entry.syncedAt = os.clock()
			Net.get("ProfileSync"):FireClient(player, payload(player, profile))
		end
	end)
end

-- Reading and changing -----------------------------------------------------

-- The live profile, nil until loaded. Read only: change it through Data.update.
function Data.get(player: Player): Profile?
	local entry = entries[player]
	local session = entry and entry.session
	return if session and session.status == "ready" then session.profile else nil
end

-- Runs fn on the profile. fn must not yield. If it errors, none of its changes stay.
function Data.update(player: Player, fn: (Profile) -> ()): boolean
	local profile = Data.get(player)
	if not profile then
		return false
	end
	local session = entries[player].session :: Session.Session
	local backup = Session.copy(profile)
	local ok, err = pcall(fn, profile)
	if ok then
		Session.markDirty(session)
	else
		warn(`[Data] update failed: {err}`)
		table.clear(profile :: any)
		for key, value in backup do
			(profile :: any)[key] = value
		end
	end
	Data.Changed:Fire(player)
	Data.sync(player)
	return ok
end

-- Writes now instead of at the next autosave. Yields. For purchases.
function Data.flush(player: Player): boolean
	local entry = entries[player]
	local session = entry and entry.session
	return session ~= nil and Session.save(session)
end

-- Store --------------------------------------------------------------------

local function dataStore(name: string): Session.Store
	return {
		update = function(key: string, transform: Session.Transform): any
			-- Inside the caller's pcall: GetDataStore errors in an unpublished place.
			return DataStoreService:GetDataStore(name):UpdateAsync(key, transform :: any)
		end,
	}
end

-- Studio without API access falls back to memory for the whole server. Yields.
local function openStore()
	if not RunService:IsStudio() then
		store = dataStore(Config.Data.StoreName)
		return
	end
	local name = Config.Data.StudioStoreName
	local ok, err = pcall(function()
		return DataStoreService:GetDataStore(name):GetAsync("Probe")
	end)
	if ok then
		store = dataStore(name)
	else
		mode = "memory"
		store = Session.memoryStore()
		warn(`[Data] no DataStore access in Studio, profiles stay in memory: {err}`)
	end
end

-- Player lifecycle ---------------------------------------------------------

local function newSession(player: Player): Session.Session
	return Session.new({
		key = `User_{player.UserId}`,
		userId = player.UserId,
		owner = owner,
		store = store :: Session.Store,
		settings = Config.Data,
		clean = Schema.migrate,
		tooNew = Schema.isNewer,
		now = os.time,
		wait = function(seconds: number)
			task.wait(seconds)
		end,
	})
end

local function onLoaded(entry: Entry)
	local player = entry.player
	-- Handlers run first, so coins and level are right when WT_DataReady turns true.
	Data.Loaded:Fire(player, Data.get(player))
	player:SetAttribute("WT_DataReady", true)
	Data.sync(player)
end

local function openEntry(player: Player)
	if entries[player] then
		return
	end
	local entry: Entry = {
		player = player,
		session = nil,
		previous = byUser[player.UserId],
		closing = false,
		done = false,
		syncedAt = 0,
		syncQueued = false,
		tokens = Config.Data.SettingsBurst,
		tokensAt = os.clock(),
	}
	entries[player] = entry
	byUser[player.UserId] = entry
	player:SetAttribute("WT_DataReady", false)
	while not entry.closing and (not store or (entry.previous and not entry.previous.done)) do
		task.wait(POLL)
	end
	entry.previous = if entry.closing then entry.previous else nil
	player:SetAttribute("WT_DataMode", mode)
	while not entry.closing do
		local session = newSession(player)
		entry.session = session
		if Session.load(session) then
			onLoaded(entry)
			return
		end
		if entry.closing then
			return
		end
		warn(`[Data] load failed for {player.UserId}, nothing will be saved: {session.reason}`)
		task.wait(Config.Data.ReloadDelay)
	end
end

local function waitUntilSettled(entry: Entry)
	while entry.session and (entry.session.status == "loading" or entry.session.status == "closing") do
		task.wait(POLL)
	end
end

-- Final save. Returns when it is finished, also for a second caller.
local function closeEntry(entry: Entry)
	if entry.closing then
		while not entry.done do
			task.wait(POLL)
		end
		return
	end
	entry.closing = true
	if entry.session then
		entry.session.cancelled = true
	end
	waitUntilSettled(entry)
	local session = entry.session
	if session and session.status == "ready" and not Session.close(session) then
		warn(`[Data] final save failed for {entry.player.UserId}: {session.reason}`)
	end
	while entry.previous and not entry.previous.done do
		task.wait(POLL)
	end
	entry.done = true
	entry.previous = nil
	entries[entry.player] = nil
	if byUser[entry.player.UserId] == entry then
		byUser[entry.player.UserId] = nil
	end
	Data.Closed:Fire(entry.player)
end

local function onShutdown()
	local open = 0
	for _, entry in table.clone(entries :: any) do
		open += 1
		task.spawn(function()
			pcall(closeEntry, entry)
			open -= 1
		end)
	end
	local deadline = os.clock() + Config.Data.CloseTimeout
	while open > 0 and os.clock() < deadline do
		task.wait(POLL)
	end
end

local function autosave(entry: Entry)
	local session = entry.session
	if not session or not Session.shouldSave(session) then
		return
	end
	task.spawn(function()
		if not Session.save(session) and session.status ~= "closing" and session.status ~= "closed" then
			warn(`[Data] autosave failed for {entry.player.UserId}: {session.reason}`)
			if session.status == "lost" then
				entry.player:SetAttribute("WT_DataReady", false)
			end
		end
	end)
end

-- Settings remote ----------------------------------------------------------

local function allowSetting(entry: Entry): boolean
	local now = os.clock()
	entry.tokens =
		math.min(Config.Data.SettingsBurst, entry.tokens + (now - entry.tokensAt) * Config.Data.SettingsRate)
	entry.tokensAt = now
	if entry.tokens < 1 then
		return false
	end
	entry.tokens -= 1
	return true
end

local function onSetting(player: Player, key: any, value: any)
	local entry = entries[player]
	if not entry or not allowSetting(entry) then
		return
	end
	local clean = Schema.setting(key, value)
	local profile = Data.get(player)
	if clean == nil or not profile or (profile.settings :: any)[key] == clean then
		return
	end
	Data.update(player, function(p: Profile)
		(p.settings :: any)[key] = clean
	end)
end

-- Service ------------------------------------------------------------------

function Data.init() end

function Data.start()
	Net.get("Settings").OnServerEvent:Connect(onSetting)
	Players.PlayerAdded:Connect(openEntry)
	Players.PlayerRemoving:Connect(function(player: Player)
		local entry = entries[player]
		if entry then
			closeEntry(entry)
		end
	end)
	game:BindToClose(onShutdown)
	for _, player in Players:GetPlayers() do
		task.spawn(openEntry, player)
	end
	task.wait() -- the other services connect to Loaded in their own start
	findPasses()
	openStore()

	local lastDay = Data.today()
	while true do
		task.wait(Config.Data.SaveTick)
		for _, entry in entries do
			autosave(entry)
		end
		if Data.today() ~= lastDay then
			lastDay = Data.today()
			for player in entries do
				Data.sync(player) -- a new stamp is ready
			end
		end
	end
end

-- Tests --------------------------------------------------------------------

local debugApi = {}
Data.debug = debugApi

-- Save, drop, load again: a rejoin without leaving. Yields.
function debugApi.reload(player: Player): boolean
	local entry = entries[player]
	local session = entry and entry.session
	if not entry or not session or entry.closing or not Session.close(session) then
		return false
	end
	player:SetAttribute("WT_DataReady", false)
	local fresh = newSession(player)
	fresh.cancelled = entry.closing
	entry.session = fresh
	if not Session.load(fresh) then
		return false
	end
	onLoaded(entry)
	return true
end

-- A copy of the profile, nil until loaded.
function debugApi.snapshot(player: Player): Profile?
	return Session.copy(Data.get(player))
end

-- Shifts "today" for attendance and the weekly count.
function debugApi.setDayOffset(days: number)
	dayOffset = math.floor(days)
	for player in entries do
		Data.sync(player)
	end
end

return Data
