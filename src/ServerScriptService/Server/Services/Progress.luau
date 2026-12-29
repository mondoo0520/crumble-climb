--!strict
-- Xp, level, titles, lifetime stats and the weekly floor count (CONTRACT 12.2).
-- Levels and titles are for show; nothing here changes how a player moves.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Levels = require(ReplicatedStorage.Shared.Defs.Levels)
local AttendanceMath = require(script.Parent.Parent.Data.AttendanceMath)
local LevelMath = require(script.Parent.Parent.Data.LevelMath)
local Data = require(script.Parent.Data)
local Reward = require(script.Parent.Reward)

-- What one round adds to the stats.
type Result = { floors: number, finished: boolean, won: boolean, clean: boolean, hits: number }
-- A row of Round.Ended.
type Row = { userId: number, floor: number, place: number, ghost: boolean }

local titles: { [string]: Levels.Title } = {}
for _, title in Levels.Titles do
	titles[title.id] = title
end

local waiting: { [Player]: { Result } } = {} -- rounds that ended before the profile was loaded

local Progress = {}

function Progress.level(player: Player): number
	local profile = Data.get(player)
	return if profile then (LevelMath.at(Levels.Curve, profile.xp)) else 1
end

-- Titles -------------------------------------------------------------------

-- False when the title is unknown, already earned or the profile is missing.
function Progress.award(player: Player, titleId: string): boolean
	local profile = Data.get(player)
	if not titles[titleId] or not profile or profile.titles[titleId] then
		return false
	end
	return Data.update(player, function(p: Data.Profile)
		p.titles[titleId] = true
	end)
end

-- For the "title" op of the Shop remote. "" takes the title off. Reasons as in ShopResult.
function Progress.equipTitle(player: Player, titleId: any): (boolean, string)
	local profile = Data.get(player)
	if not profile then
		return false, "notReady"
	elseif type(titleId) ~= "string" or (titleId ~= "" and not titles[titleId]) then
		return false, "unknown"
	elseif titleId ~= "" and not profile.titles[titleId] then
		return false, "notOwned"
	end
	local ok = Data.update(player, function(p: Data.Profile)
		p.title = titleId
	end)
	return ok, if ok then "ok" else "notReady"
end

local function checkTitles(player: Player, profile: Data.Profile)
	for _, title in Levels.Titles do
		local value = if title.stat == "stamps"
			then profile.attendance.day
			else (profile.stats :: any)[title.stat]
		-- A stat this build does not know must not stop the other titles.
		if type(value) == "number" and value >= title.goal and not profile.titles[title.id] then
			Progress.award(player, title.id)
		end
	end
end

-- Attributes ---------------------------------------------------------------

-- WT_XpNext is 0 at the level cap.
local function refresh(player: Player)
	local profile = Data.get(player)
	if not profile then
		return
	end
	local level, gathered, need = LevelMath.at(Levels.Curve, profile.xp)
	player:SetAttribute("WT_Level", level)
	player:SetAttribute("WT_Xp", gathered)
	player:SetAttribute("WT_XpNext", need)
	player:SetAttribute("WT_Title", profile.title)
	checkTitles(player, profile)
end

-- Rounds -------------------------------------------------------------------

local function newWeek(profile: Data.Profile)
	local week = AttendanceMath.week(Data.today())
	if profile.weekly.week ~= week then
		profile.weekly = { week = week, floors = 0 }
	end
end

local function record(player: Player, result: Result): boolean
	return Data.update(player, function(profile: Data.Profile)
		local stats = profile.stats
		stats.rounds += 1
		stats.floors += result.floors
		stats.finishes += if result.finished then 1 else 0
		stats.wins += if result.won then 1 else 0
		stats.cleanFinishes += if result.clean then 1 else 0
		stats.hits += result.hits
		newWeek(profile)
		profile.weekly.floors += result.floors
	end)
end

-- Takes the rows of Round.Ended and how many took part. Players who left before the end have no row,
-- but they still count as opponents for a win.
-- "Clean" means no hazard hit; falls are not tracked. The hits come from the client (WT_Hits),
-- so only a title may depend on them.
function Progress.onRoundResult(rows: { Row }, participants: number?)
	local took = participants or #rows
	for _, row in rows do
		local player = Players:GetPlayerByUserId(row.userId)
		if player then
			local count = player:GetAttribute("WT_Hits")
			local hits = if type(count) == "number" then count else 0
			local finished = row.place > 0
			local result: Result = {
				floors = row.floor,
				finished = finished,
				won = row.place == 1 and took >= Config.Progress.WinMinPlayers,
				clean = finished and not row.ghost and hits == 0,
				hits = hits,
			}
			if not record(player, result) then
				local list = waiting[player] or {}
				table.insert(list, result)
				waiting[player] = list
			end
		end
	end
end

local function onGranted(player: Player, _total: number, base: number, reason: string)
	if Config.Progress.PlayReasons[reason] then
		Data.update(player, function(profile: Data.Profile)
			profile.xp += base
		end)
	end
end

local function onLoaded(player: Player)
	local profile = Data.get(player)
	if profile and profile.weekly.week ~= AttendanceMath.week(Data.today()) then
		Data.update(player, newWeek)
	end
	local list = waiting[player]
	waiting[player] = nil
	for _, result in list or {} do
		record(player, result)
	end
	refresh(player)
end

-- Service ------------------------------------------------------------------

function Progress.init() end

function Progress.start()
	Reward.Granted:Connect(onGranted)
	Data.Changed:Connect(refresh)
	Data.Loaded:Connect(onLoaded)
	Data.Closed:Connect(function(player: Player)
		waiting[player] = nil
	end)
	for _, player in Players:GetPlayers() do
		if Data.get(player) then
			onLoaded(player)
		end
	end
	local module = script.Parent:FindFirstChild("Round")
	local ok, round = pcall(require :: any, module)
	if ok then
		round.Ended:Connect(Progress.onRoundResult)
	else
		warn(`[Progress] no Services.Round, stats stay as they are: {round}`)
	end
end

return Progress
