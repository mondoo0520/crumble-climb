--!strict
-- Daily stamp: one per UTC day, seven to a card (CONTRACT 12.2, 12.3).
-- Paid through Reward.grant with the reason "attendance", which takes no coin multiplier.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Defs = require(ReplicatedStorage.Shared.Defs.Attendance)
local Net = require(ReplicatedStorage.Shared.Net)
local AttendanceMath = require(script.Parent.Parent.Data.AttendanceMath)
local Data = require(script.Parent.Data)
local Progress = require(script.Parent.Progress)
local Reward = require(script.Parent.Reward)

local bonusSources: { [string]: (Player) -> number } = {}
local lastCall: { [Player]: number } = {}

local Attendance = {}

-- VIP plugs in here. Sources multiply; one that fails counts as 1.
function Attendance.addBonusSource(name: string, fn: (Player) -> number)
	bonusSources[name] = fn
end

local function bonusOf(player: Player): number
	local product = 1
	for name, source in bonusSources do
		local ok, value = pcall(source, player)
		if ok and type(value) == "number" and value >= 1 and value < math.huge then
			product *= value
		else
			warn(`[Attendance] bonus source {name} failed: {value}`)
		end
	end
	return product
end

-- Returns ok, stamps on the card, coins paid, reason.
local function claim(player: Player): (boolean, number, number, string)
	local profile = Data.get(player)
	if not profile then
		return false, 0, 0, "notReady"
	end
	local size = #Defs.Rewards
	local today = Data.today()
	if not AttendanceMath.claimable(profile.attendance, today) then
		return false, profile.attendance.day, 0, "already"
	end
	local bonus = bonusOf(player)
	local stamp: number? = nil
	Data.update(player, function(p: Data.Profile)
		stamp = AttendanceMath.claim(p.attendance, today, size)
	end)
	if not stamp then
		return false, 0, 0, "notReady"
	end
	local coins = AttendanceMath.reward(Defs, stamp, Progress.level(player), bonus)
	return true, stamp, (Reward.grant(player, coins, "attendance")), "ok"
end

-- Whatever the client sends along is ignored.
local function onRemote(player: Player)
	local now = os.clock()
	local last = lastCall[player]
	if not player.Parent or (last and now - last < Config.Progress.AttendanceInterval) then
		return
	end
	lastCall[player] = now
	Net.get("AttendanceResult"):FireClient(player, claim(player))
end

function Attendance.init() end

function Attendance.start()
	Net.get("Attendance").OnServerEvent:Connect(onRemote)
	Players.PlayerRemoving:Connect(function(player: Player)
		lastCall[player] = nil
	end)
end

local debugApi = {}
Attendance.debug = debugApi

-- Shifts "today" for every player on this server. Set it back to 0 after the test.
function debugApi.setDayOffset(days: number)
	Data.debug.setDayOffset(days)
end

-- The same as the remote, without the rate limit.
function debugApi.claim(player: Player): (boolean, number, number, string)
	return claim(player)
end

return Attendance
