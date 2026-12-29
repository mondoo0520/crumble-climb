--!strict
-- Leaderboards: writes the scores of the players here, reads the top rows, sends them to the clients and
-- keeps leaderstats (CONTRACT 13.2). The rules are in Server.Data.BoardMath.
-- The finishes store has one whole number per player under the user id, so it can be registered in
-- Creator Hub for the Friends and Global tabs of the player list.

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Net = require(ReplicatedStorage.Shared.Net)
local AttendanceMath = require(script.Parent.Parent.Data.AttendanceMath)
local BoardMath = require(script.Parent.Parent.Data.BoardMath)
local Data = require(script.Parent.Data)

type Entry = {
	scores: BoardMath.Scores?, -- nil until the profile is loaded; kept after it closes, for the last write
	written: { [string]: number },
	saving: boolean,
	again: boolean,
	finishes: IntValue,
	weekly: IntValue,
}

local POLL = 0.1

local settings = Config.Boards

local store: BoardMath.Store? = nil
local suffix = ""
local entries: { [Player]: Entry } = {}
local last: BoardMath.Payload? = nil
local reading = false

local names = BoardMath.newNames(function(userId: number): string
	return Players:GetNameFromUserIdAsync(userId)
end, settings.NameTries, settings.UnknownName)

local Leaderboard = {}

-- The week Services.Progress counts in.
local function currentWeek(): number
	return AttendanceMath.week(Data.today())
end

-- Store --------------------------------------------------------------------

-- Waits for room in the request budget. Errors when there is none, so the caller tries again later.
-- Reads are not checked: two per minute, and the documentation says the list budget reads 0.
local function waitForBudget()
	local deadline = os.clock() + settings.BudgetWait
	while true do
		local left = math.min(
			DataStoreService:GetRequestBudgetForRequestType(Enum.DataStoreRequestType.OrderedRead),
			DataStoreService:GetRequestBudgetForRequestType(Enum.DataStoreRequestType.OrderedWrite)
		)
		if left >= settings.MinBudget then
			return
		elseif os.clock() >= deadline then
			error("request budget used up")
		end
		task.wait(1)
	end
end

local function orderedStore(): BoardMath.Store
	return {
		raise = function(name: string, userId: number, value: number)
			waitForBudget()
			-- Both scores only grow. A late write from the server a player just left must not lower them.
			DataStoreService:GetOrderedDataStore(name):UpdateAsync(tostring(userId), function(old: any): any
				return if type(old) == "number" and old >= value then nil else value
			end)
		end,
		set = function(name: string, userId: number, value: number)
			waitForBudget()
			DataStoreService:GetOrderedDataStore(name):SetAsync(tostring(userId), value)
		end,
		top = function(name: string, count: number): { BoardMath.Entry }
			local pages = DataStoreService:GetOrderedDataStore(name):GetSortedAsync(false, count, 1)
			local list: { BoardMath.Entry } = {}
			for _, item in pages:GetCurrentPage() :: { any } do
				local userId = tonumber(item.key)
				if userId then
					table.insert(list, { userId = userId, value = item.value })
				end
			end
			return BoardMath.top(list, count)
		end,
	}
end

-- Studio without API access falls back to memory for the whole server, like Services.Data. Yields.
-- With access, Studio uses stores of its own: play tests never touch the live boards.
local function openStore()
	local mode = "store"
	if RunService:IsStudio() then
		suffix = settings.StudioSuffix
		local ok, err = pcall(function()
			return DataStoreService:GetOrderedDataStore(settings.Stores.finishes .. suffix):GetAsync("Probe")
		end)
		if not ok then
			mode = "memory"
			warn(`[Leaderboard] no DataStore access in Studio, boards stay in memory: {err}`)
		end
	end
	store = if mode == "memory" then BoardMath.memoryStore() else orderedStore()
	Workspace:SetAttribute("WT_BoardMode", mode)
end

local function call(what: string, fn: () -> any): (boolean, any)
	local ok, result = BoardMath.retry(fn, settings.Attempts, settings.RetryDelay, function(seconds: number)
		task.wait(seconds)
	end)
	if not ok then
		warn(`[Leaderboard] {what} failed: {result}`)
	end
	return ok, result
end

-- Writing ------------------------------------------------------------------

-- Stores what changed since the last write. Yields. A failed write is due again at the next call.
local function save(player: Player, entry: Entry)
	entry.again = true
	if entry.saving then
		return
	end
	entry.saving = true
	while not store do
		task.wait(POLL)
	end
	local target = store :: BoardMath.Store
	while entry.again do
		entry.again = false
		local scores = entry.scores
		for _, item in if scores then BoardMath.due(scores, entry.written, settings.Stores, suffix) else {} do
			local ok = call(`write to {item.store}`, function()
				target.raise(item.store, player.UserId, item.value)
			end)
			if ok then
				entry.written[item.store] = item.value
			end
		end
	end
	entry.saving = false
end

-- Scores and leaderstats from the profile.
local function update(player: Player)
	local entry = entries[player]
	local profile = Data.get(player)
	if entry and profile then
		local scores = BoardMath.scores(profile, currentWeek())
		entry.scores = scores
		entry.finishes.Value = scores.finishes
		entry.weekly.Value = scores.weekly
	end
end

-- Reading ------------------------------------------------------------------

local function read(board: BoardMath.Board, week: number): { BoardMath.Row }?
	local name = BoardMath.storeName(settings.Stores, board, week, suffix)
	local ok, list = call(`read of {name}`, function(): any
		return (store :: BoardMath.Store).top(name, settings.Top)
	end)
	return if ok then BoardMath.rows(list, names.get) else nil
end

-- Reads both boards and sends them when something changed. After a failed read the old rows stay. Yields.
local function refresh()
	while reading or not store do
		task.wait(POLL)
	end
	reading = true
	for player in entries do
		update(player) -- a new week starts without a change in the profile
	end
	local week = currentWeek()
	local old = last
	local finishes = read("finishes", week) or (if old then old.finishes else nil)
	local weekly = read("weekly", week) or (if old and old.week == week then old.weekly else nil)
	reading = false
	if not finishes or not weekly then
		return
	end
	local payload: BoardMath.Payload = { finishes = finishes, weekly = weekly, week = week }
	if not old or not BoardMath.same(old, payload) then
		last = payload
		Net.get("Boards"):FireAllClients(payload)
	end
end

-- Players ------------------------------------------------------------------

local function stat(name: string, parent: Instance): IntValue
	local value = Instance.new("IntValue")
	value.Name = name
	value.Parent = parent
	return value
end

local function onLoaded(player: Player)
	local entry = entries[player]
	if entry then
		update(player)
		save(player, entry) -- also a zero: the player list needs a score for everybody
	end
end

local function onPlayer(player: Player)
	if entries[player] then
		return
	end
	local folder = Instance.new("Folder")
	folder.Name = "leaderstats"
	entries[player] = {
		scores = nil,
		written = {},
		saving = false,
		again = false,
		finishes = stat(settings.Stats.finishes, folder), -- the first one sorts the player list
		weekly = stat(settings.Stats.weekly, folder),
	}
	folder.Parent = player
	names.remember(player.UserId, player.DisplayName)
	if last then
		Net.get("Boards"):FireClient(player, last)
	end
	if Data.get(player) then
		onLoaded(player)
	end
end

local function onLeaving(player: Player)
	local entry = entries[player]
	entries[player] = nil
	if entry then
		save(player, entry)
	end
end

-- Takes the rows of Round.Ended. Bots and players who left have no entry.
local function onRoundEnded(rows: { { userId: number } })
	task.wait(settings.WriteDelay) -- Services.Progress puts the result into the profile first
	for _, row in rows do
		local player = Players:GetPlayerByUserId(row.userId)
		local entry = if player then entries[player] else nil
		if player and entry then
			save(player, entry)
		end
	end
end

-- Service ------------------------------------------------------------------

function Leaderboard.init() end

function Leaderboard.start()
	Data.Loaded:Connect(onLoaded)
	Data.Changed:Connect(update)
	Players.PlayerAdded:Connect(onPlayer)
	Players.PlayerRemoving:Connect(onLeaving)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayer, player)
	end
	local ok, round = pcall(require :: any, script.Parent:FindFirstChild("Round"))
	if ok then
		round.Ended:Connect(onRoundEnded)
	else
		warn(`[Leaderboard] no Services.Round, scores are written on join and leave only: {round}`)
	end
	openStore()
	while true do
		refresh()
		task.wait(settings.ReadInterval)
	end
end

-- Tests, reached through Services.Debug (Studio only) ------------------------

local debugApi = {}
Leaderboard.debug = debugApi

-- Reads now, sends when something changed, returns the last payload. Yields.
function debugApi.refresh(): BoardMath.Payload?
	refresh()
	return last
end

-- Writes a row as it is, also for user ids that do not exist. Yields.
function debugApi.set(board: string, userId: number, value: number): boolean
	local target = store
	if not RunService:IsStudio() or not target or (board ~= "finishes" and board ~= "weekly") then
		return false
	end
	local name = BoardMath.storeName(settings.Stores, board :: BoardMath.Board, currentWeek(), suffix)
	return (call(`write to {name}`, function()
		target.set(name, userId, BoardMath.whole(value))
	end))
end

function debugApi.snapshot(): BoardMath.Payload?
	return last
end

return Leaderboard
