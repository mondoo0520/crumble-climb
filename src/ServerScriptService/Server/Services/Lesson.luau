--!strict
-- The lesson for the first visit (docs/CONTRACT.md 15.5): four moves on the practice course, then the way to the door.
-- The server moves the player, sees which platform the body stands on and remembers that the lesson is over.
-- There is nothing to win, so skipping costs nothing. Player attribute WT_Lesson: see Config.Lesson.

local AnalyticsService = game:GetService("AnalyticsService")
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Net = require(ReplicatedStorage.Shared.Net)
local Layout = require(script.Parent.Parent.Lobby.Layout)
local LessonSteps = require(script.Parent.Parent.Round.LessonSteps)
local Data = require(script.Parent.Data)
local Round = require(script.Parent.Round)

local cfg = Config.Lesson
local TAG = "WT_Lesson" -- the prompt that starts the lesson again
-- One step of the onboarding funnel each. Only append: the charts keep the history of a number.
local FUNNEL = { "Player Joined", "Lesson Started", "Jumped Up", "Double Jumped", "Dashed", "Wall Kicked", "Entered Tower" }

type Record = {
	step: number, -- 0: waits until the player is there
	since: number, -- when the step began
	counted: boolean, -- first visit and nothing skipped: goes into the funnel
	body: Model?,
	bodySince: number,
	placed: boolean, -- this body has been put on the course
	moveAt: number, -- the cover needs a moment to close first
	on: number?, -- platform of the last look
}

local records: { [Player]: Record } = {}
local logFailed = false

local Lesson = {}

local function log(call: () -> ())
	local ok, err = pcall(call)
	if not ok and not logFailed then
		logFailed = true
		warn(`[Lesson] analytics: {err}`)
	end
end

local function count(player: Player, record: Record, number: number)
	if record.counted then
		log(function()
			AnalyticsService:LogOnboardingFunnelStepEvent(player, number, FUNNEL[number])
		end)
	end
end

local function setStep(player: Player, record: Record, step: number, now: number)
	record.step, record.since = step, now
	player:SetAttribute("WT_Lesson", step)
end

local function close(player: Player)
	records[player] = nil
	player:SetAttribute("WT_Lesson", 0)
end

-- The lesson does not come up by itself again.
local function remember(player: Player)
	local profile = Data.get(player)
	if profile and not profile.taught then
		Data.update(player, function(p: Data.Profile)
			p.taught = true
		end)
	end
end

local function toDoor(player: Player, record: Record, now: number)
	remember(player)
	setStep(player, record, cfg.Door, now)
	record.moveAt = now + Config.Round.Depart
end

local function livingRoot(character: Model?): BasePart?
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if humanoid and humanoid.Health > 0 and root and root:IsA("BasePart") then root else nil
end

local function start(player: Player, record: Record, now: number)
	setStep(player, record, 1, now)
	record.placed, record.on, record.moveAt = false, nil, now + Config.Round.Depart
end

local function place(player: Player, record: Record)
	local at = Config.Lobby.Practice.Start
	record.placed, record.on = true, nil
	Round.sendTo(player, Layout.at(at.X, at.Z, at.Yaw, Config.Tower.SpawnLift))
end

-- Somebody who has walked off already is not pulled back.
local function nearSpawn(at: Vector3): boolean
	local spawn = Config.Lobby.Spawn
	return Vector2.new(at.X - spawn.X, at.Z - spawn.Z).Magnitude <= cfg.Near
end

local function climb(player: Player, record: Record, at: Vector3, now: number)
	local platform = LessonSteps.platform(at)
	local standing = platform == record.on -- twice in a row: not just flying past
	record.on = platform
	local step = if standing then LessonSteps.after(record.step, platform) else record.step
	if step == record.step then
		return
	end
	for passed = record.step, step - 1 do
		count(player, record, passed + 2)
	end
	if step == cfg.Done then
		remember(player)
	end
	setStep(player, record, step, now)
end

local function look(player: Player, record: Record, now: number)
	local character = player.Character
	if character ~= record.body then
		record.body, record.bodySince = character, now
		record.placed = false
	end
	local root = livingRoot(character)
	if not root or now - record.bodySince < cfg.Settle then
		return
	end
	local step = record.step
	if player:GetAttribute("WT_InTower") == true then
		if step > 0 then
			remember(player)
			count(player, record, #FUNNEL)
		end
		close(player)
	elseif step == 0 then
		if not nearSpawn(root.Position) then
			close(player) -- next visit
		elseif player.Presence == Enum.PlayerPresence.Connected then -- not while an ad still runs
			count(player, record, 2)
			start(player, record, now)
		end
	elseif step <= cfg.Steps then
		if record.placed then
			climb(player, record, root.Position, now)
		elseif now >= record.moveAt then
			place(player, record)
		end
	elseif step == cfg.Done then
		if now - record.since >= cfg.Cheer then
			toDoor(player, record, now)
		end
	elseif record.moveAt > 0 then
		if now >= record.moveAt then
			record.moveAt = 0
			Round.sendTo(player)
		end
	elseif now - record.since >= cfg.DoorTime then
		close(player)
	end
end

local function newRecord(counted: boolean): Record
	return {
		step = 0,
		since = 0,
		counted = counted,
		body = nil,
		bodySince = 0,
		placed = false,
		moveAt = 0,
		on = nil,
	}
end

local function onLoaded(player: Player, profile: Data.Profile)
	if not profile.taught and profile.stats.rounds == 0 and not records[player] then
		local record = newRecord(true)
		records[player] = record
		count(player, record, 1)
	end
end

-- The prompt at the practice course.
local function again(player: Player)
	local record = records[player]
	if player:GetAttribute("WT_InTower") == true or (record and record.step > 0 and record.step ~= cfg.Door) then
		return
	end
	local fresh = newRecord(false)
	fresh.body, fresh.bodySince = player.Character, os.clock()
	records[player] = fresh
	start(player, fresh, os.clock())
end

-- Whatever the client sends along is ignored.
local function onSkip(player: Player)
	local record = records[player]
	if not record or record.step < 1 or record.step > cfg.Steps then
		return
	end
	if record.counted then
		local step = record.step
		log(function()
			AnalyticsService:LogCustomEvent(player, "LessonSkipped", step)
		end)
		record.counted = false -- a skipped lesson must not fill the funnel
	end
	toDoor(player, record, os.clock())
end

local function onPrompt(holder: Instance)
	local prompt = holder:FindFirstChildWhichIsA("ProximityPrompt", true)
	if prompt then
		prompt.Triggered:Connect(again)
	end
end

function Lesson.init() end

function Lesson.start()
	if not cfg.Enabled then
		return
	end
	Data.Loaded:Connect(onLoaded)
	Players.PlayerRemoving:Connect(function(player: Player)
		records[player] = nil
	end)
	Net.get("Lesson").OnServerEvent:Connect(onSkip)
	CollectionService:GetInstanceAddedSignal(TAG):Connect(onPrompt)
	for _, holder in CollectionService:GetTagged(TAG) do
		onPrompt(holder)
	end
	while true do
		local now = os.clock()
		for player, record in table.clone(records) do
			local ok, err = pcall(look, player, record, now)
			if not ok then
				warn(`[Lesson] {err}`)
				close(player)
			end
		end
		task.wait(cfg.Poll)
	end
end

-- Used by Services.Debug only. new: as if this were the first visit.
Lesson.debug = {
	run = function(player: Player, what: string): any
		if what == "start" then
			again(player)
		elseif what == "skip" then
			onSkip(player)
		elseif what == "new" then
			records[player] = newRecord(false)
		end
		local record, profile = records[player], Data.get(player)
		return {
			ok = true,
			step = if record then record.step else 0,
			placed = record ~= nil and record.placed,
			taught = profile ~= nil and profile.taught,
		}
	end,
}

return Lesson
