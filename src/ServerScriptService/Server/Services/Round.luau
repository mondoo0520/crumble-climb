--!strict
-- Thin adapter around Server.Round.State: reads positions, runs the clock and carries out
-- the commands (tower, teleports, coins, remotes, attributes). The rules live in State.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Net = require(ReplicatedStorage.Shared.Net)
local Signal = require(ReplicatedStorage.Shared.Signal)
local RewardMath = require(script.Parent.Parent.Round.RewardMath)
local State = require(script.Parent.Parent.Round.State)
local Reward = require(script.Parent.Reward)

local POLL_INTERVAL = 0.1 -- TODO(Config)
local BUILD_RETRY = 2 -- TODO(Config): seconds before a failed tower build is tried with another seed
local PRESENCE_POLL = 0.5 -- TODO(Config)
local ROOT_TIMEOUT = 10 -- TODO(Config): seconds to wait for a new character's root part
local MAX_SEED = 2 ^ 31 - 1

local SUMMIT = Config.Tower.Floors + 1

type TowerApi = {
	build: (number) -> (),
	openGate: () -> (),
	setWarn: (number) -> (),
	collapse: (number) -> (),
	clear: () -> (),
	startCFrame: (number) -> CFrame,
	floorAt: (Vector3) -> number,
	inGoal: (number, Vector3) -> boolean,
	inSummit: (Vector3) -> boolean,
	setPlan: (({ string }) -> ())?,
}

local function nothing() end

-- Stand-in while Services.Tower is missing: rounds still run, nobody can clear a floor.
local tower: TowerApi = {
	build = nothing,
	openGate = nothing,
	setWarn = nothing,
	collapse = nothing,
	clear = nothing,
	startCFrame = function(n: number): CFrame
		return CFrame.new(
			Config.Tower.Origin + Vector3.new(0, (n - 1) * Config.Tower.FloorHeight + Config.Tower.SpawnLift, 0)
		)
	end,
	floorAt = function(): number
		return 0
	end,
	inGoal = function(): boolean
		return false
	end,
	inSummit = function(): boolean
		return false
	end,
}

local state = State.new(Config, Workspace:GetServerTimeNow())
local random = Random.new()
local connections: { [Player]: RBXScriptConnection } = {}
local seed = 0
local nextSeed: number? = nil
local building = false
local lastError = ""

local Round = {}

-- Fires once per round with the result rows (same rows as the RoundResult remote).
Round.Ended = Signal.new()

-- Warns once per message, so a fault inside the poll does not flood the log.
local function report(where: string, err: any)
	local text = `[Round] {where}: {err}`
	if text ~= lastError then
		lastError = text
		warn(text)
	end
end

local function loadTower()
	local module = script.Parent:FindFirstChild("Tower")
	if not module then
		warn("[Round] Services.Tower is missing, running without a tower")
		return
	end
	local ok, result = pcall(require :: any, module)
	if ok then
		tower = result
	else
		warn(`[Round] Services.Tower failed to load: {result}`)
	end
end

-- Attributes ---------------------------------------------------------------

local function syncRound()
	local folder = Net.round()
	folder:SetAttribute("Phase", state.phase)
	folder:SetAttribute("RoundId", state.roundId)
	folder:SetAttribute("PhaseEndsAt", state.phaseEndsAt)
	folder:SetAttribute("Seed", seed)
	folder:SetAttribute("Collapsed", State.collapsed(state))
	folder:SetAttribute("WarnFloor", State.warnFloor(state))
	folder:SetAttribute("NextCollapseAt", State.nextCollapseAt(state))
	folder:SetAttribute("Finishers", state.finishers)
end

local function syncPlayer(player: Player)
	local record = state.records[player.UserId]
	player:SetAttribute("WT_Floor", if record then record.floor else 0)
	player:SetAttribute("WT_Current", if record then record.current else 1)
	player:SetAttribute("WT_Ghost", if record then record.ghost else false)
	player:SetAttribute("WT_Place", if record then record.place else 0)
	player:SetAttribute("WT_InTower", if record then record.entered else false) -- the HUD hides menus while this is true
end

-- Moving characters --------------------------------------------------------

local function plazaCFrame(): CFrame
	local lobby = Workspace:FindFirstChild("Lobby")
	local pad = lobby and lobby:FindFirstChild("SpawnLocation")
	if pad and pad:IsA("BasePart") then
		local reach = pad.Size / 4
		return pad.CFrame
			* CFrame.new(
				random:NextNumber(-reach.X, reach.X),
				pad.Size.Y / 2 + Config.Tower.SpawnLift,
				random:NextNumber(-reach.Z, reach.Z)
			)
	end
	return CFrame.new(Config.Tower.Origin + Vector3.new(0, Config.Tower.SpawnLift, -Config.Tower.FloorSize))
end

local function moveTo(player: Player, target: CFrame)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not character or not root or not root:IsA("BasePart") then
		return
	end
	-- Only a hint to stream the target in sooner. It yields, so it must not hold up the move.
	task.spawn(function()
		pcall(player.RequestStreamAroundAsync, player, target.Position)
	end)
	character:PivotTo(target)
	root.AssemblyLinearVelocity = Vector3.zero
end

-- Tower build --------------------------------------------------------------

local function buildTower()
	local roundId = state.roundId
	task.spawn(function()
		-- An older build may still be running after a forced phase.
		while building do
			task.wait(POLL_INTERVAL)
		end
		while state.roundId == roundId do
			seed = nextSeed or random:NextInteger(1, MAX_SEED)
			nextSeed = nil
			building = true
			local ok, err = pcall(tower.build, seed)
			building = false
			if ok then
				if state.roundId == roundId then
					state.ready = true
				end
				return
			end
			warn(`[Round] tower build failed (seed {seed}): {err}`)
			task.wait(BUILD_RETRY)
		end
	end)
end

-- Commands -----------------------------------------------------------------

-- Everybody who climbed goes back to the plaza. The travel screen gets a moment to close first.
local function leaveTower()
	local roundId = state.roundId
	local climbers: { Player } = {}
	for _, player in Players:GetPlayers() do
		local record = state.records[player.UserId]
		if record and record.entered then
			table.insert(climbers, player)
			Net.get("Notice"):FireClient(player, "Depart")
		end
	end
	task.delay(Config.Round.Depart, function()
		for _, player in climbers do
			if player.Parent then
				moveTo(player, plazaCFrame())
				Net.get("Notice"):FireClient(player, "Arrive", 0)
			end
		end
		if state.roundId == roundId then -- a forced phase may already be building the next tower
			tower.clear()
		end
	end)
end

local function startPhase(phase: string)
	if phase == "Intermission" then
		for _, player in Players:GetPlayers() do
			Reward.resetRound(player)
		end
		buildTower()
	elseif phase == "Active" then
		tower.openGate()
		Net.get("Notice"):FireAllClients("RoundStart")
	elseif phase == "Ending" then
		local rows = State.rows(state)
		Net.get("RoundResult"):FireAllClients(rows)
		Round.Ended:Fire(rows, State.participants(state))
		leaveTower()
	end
end

local function clearFloor(id: number, player: Player?, floor: number, ghost: boolean)
	if player then
		local coins, bonus = Reward.floor(player, floor, ghost)
		State.credit(state, id, coins, bonus)
		Net.get("FloorCleared"):FireClient(player, floor, coins)
	else
		State.credit(state, id, RewardMath.floor(Config.Reward, floor, ghost), 0)
	end
end

local function finish(id: number, player: Player?, place: number)
	if player then
		if place > 0 then
			local coins, bonus = Reward.finish(player, place)
			State.credit(state, id, coins, bonus)
			-- Everybody hears who rang the bell, with the bell that player has equipped.
			local bell = player:GetAttribute("WT_FxBell")
			Net.get("Bell"):FireAllClients(player.UserId, if type(bell) == "string" then bell else "")
		end
		Net.get("Notice"):FireClient(player, "Finish", place)
	elseif place > 0 then
		State.credit(state, id, Config.Reward.Finish + RewardMath.place(Config.Reward, place), 0)
	end
end

local function run(command: State.Command)
	local kind = command.kind
	local id = command.id or 0
	local floor = command.floor or 0
	local player = if command.id then Players:GetPlayerByUserId(id) else nil
	if kind == "phase" then
		startPhase(command.phase :: string)
	elseif kind == "warn" then
		tower.setWarn(floor)
		Net.get("Notice"):FireAllClients("Warn", floor)
	elseif kind == "collapse" then
		tower.collapse(floor)
		Net.get("Notice"):FireAllClients("Collapse", floor)
	elseif kind == "speedup" then
		Net.get("Notice"):FireAllClients("Speedup", command.interval, command.factor)
	elseif kind == "clear" then
		clearFloor(id, player, floor, command.ghost == true)
	elseif kind == "finish" then
		finish(id, player, command.place or 0)
	elseif kind == "strike" then
		warn(`[Round] position jumps of user {id} are undone for the rest of this round`)
	elseif player and kind == "ghost" then
		Net.get("Notice"):FireClient(player, "Ghost")
	elseif player and kind == "part" then
		local coins, bonus = Reward.part(player)
		State.credit(state, id, coins, bonus)
	elseif player and kind == "move" then
		moveTo(player, if floor == 0 then plazaCFrame() else tower.startCFrame(floor))
		Net.get("Notice"):FireClient(player, "Arrive", floor) -- the client turns the camera, 0 is the plaza
	end
end

-- Carries out everything the state machine queued. Never yields.
local function process()
	if #state.commands > 0 then
		local commands = state.commands
		state.commands = {}
		for _, player in Players:GetPlayers() do
			syncPlayer(player)
		end
		syncRound()
		for _, command in commands do
			local ok, err = pcall(run, command)
			if not ok then
				report(command.kind, err)
			end
		end
	end
	syncRound()
end

-- Position poll ------------------------------------------------------------

local function sample(player: Player, now: number)
	local record = state.records[player.UserId]
	local character = player.Character
	if not record or not character or state.phase == "Ending" then
		if record then
			State.lost(state, player.UserId)
		end
		return
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not root or not root:IsA("BasePart") or not humanoid or humanoid.Health <= 0 then
		State.lost(state, player.UserId)
		return
	end
	local position = root.Position
	if position ~= position then -- NaN
		return
	end
	local current = record.current
	local active = state.phase == "Active"
	State.observe(
		state,
		player.UserId,
		now,
		position,
		(not active or not record.entered) and tower.floorAt(position) > 0,
		active and current < SUMMIT and tower.inGoal(current, position),
		active and current == SUMMIT and not record.done and tower.inSummit(position)
	)
	if player:GetAttribute("WT_InTower") ~= record.entered then
		player:SetAttribute("WT_InTower", record.entered) -- entering queues no command, so publish it here
	end
end

local function step()
	local now = Workspace:GetServerTimeNow()
	for _, player in Players:GetPlayers() do
		local ok, err = pcall(sample, player, now)
		if not ok then
			report("position check", err)
		end
	end
	State.tick(state, now)
	process()
end

-- Players ------------------------------------------------------------------

local function onCharacter(player: Player, character: Model)
	local root = character:WaitForChild("HumanoidRootPart", ROOT_TIMEOUT)
	task.wait() -- let the engine finish placing it at the spawn first
	if root and player.Character == character then
		State.respawned(state, player.UserId, Workspace:GetServerTimeNow())
		process()
	end
end

local function onPlayer(player: Player)
	if connections[player] then
		return
	end
	connections[player] = player.CharacterAdded:Connect(function(character: Model)
		onCharacter(player, character)
	end)
	Reward.resetRound(player)
	syncPlayer(player)
	-- A player may still be loading or watching a pre-roll ad. They take part once connected.
	while player.Parent and player.Presence ~= Enum.PlayerPresence.Connected do
		task.wait(PRESENCE_POLL)
	end
	if player.Parent then
		State.join(state, player.UserId, player.DisplayName, Workspace:GetServerTimeNow())
		syncPlayer(player)
	end
end

local function onLeaving(player: Player)
	local connection = connections[player]
	if connection then
		connection:Disconnect()
		connections[player] = nil
	end
	State.leave(state, player.UserId)
end

-- Public -------------------------------------------------------------------

function Round.init()
	Net.get("Notice") -- creates all remotes
	syncRound()
end

function Round.start()
	loadTower()
	Players.PlayerAdded:Connect(onPlayer)
	Players.PlayerRemoving:Connect(onLeaving)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayer, player)
	end
	buildTower()
	while true do
		local ok, err = pcall(step)
		if not ok then
			report("step", err)
		end
		task.wait(POLL_INTERVAL)
	end
end

-- For Services.Lesson: moves somebody who is not climbing. Without a target to the spawn.
function Round.sendTo(player: Player, target: CFrame?)
	moveTo(player, target or plazaCFrame())
	Net.get("Notice"):FireClient(player, "Arrive", if target then -1 else 0) -- -1: elsewhere in the plaza
end

function Round.snapshot(): any
	local now = Workspace:GetServerTimeNow()
	local nextAt = State.nextCollapseAt(state)
	local players = {}
	for id, record in state.records do
		if record.connected then
			players[id] = {
				floor = record.floor,
				current = record.current,
				ghost = record.ghost,
				place = record.place,
				coins = record.coins,
				entered = record.entered,
				strikes = record.strikes,
			}
		end
	end
	return {
		phase = state.phase,
		roundId = state.roundId,
		collapsed = State.collapsed(state),
		players = players,
		towerReady = state.ready,
		seed = seed,
		phaseLeft = state.phaseEndsAt - now,
		nextCollapseIn = if nextAt > 0 then nextAt - now else 0,
		finishers = state.finishers,
	}
end

function Round.forcePhase(phase: string): boolean
	local ok = State.force(state, phase, Workspace:GetServerTimeNow())
	process()
	return ok
end

-- Used by Services.Debug only. Each call goes through the same rules as real play.
local debugApi = {}
Round.debug = debugApi

-- As if the player touched the goal of floor n (n = 9: the summit).
function debugApi.clear(userId: number, n: number): boolean
	local now = Workspace:GetServerTimeNow()
	local ok = if n == SUMMIT then State.touchSummit(state, userId, now) else State.touchGoal(state, userId, n, now)
	process()
	return ok
end

function debugApi.tp(userId: number, n: number): boolean
	local player = Players:GetPlayerByUserId(userId)
	if player then
		moveTo(player, tower.startCFrame(n))
		State.moved(state, userId, Workspace:GetServerTimeNow())
	end
	return player ~= nil
end

function debugApi.collapse(): number
	local floor = State.collapseNow(state, Workspace:GetServerTimeNow())
	process()
	return floor
end

function debugApi.setCollapse(on: boolean)
	State.setCollapse(state, on, Workspace:GetServerTimeNow())
	process()
end

function debugApi.setFast(on: boolean)
	state.fast = on
end

function debugApi.setSeed(value: number)
	nextSeed = value
end

function debugApi.setPlan(sections: { string }): boolean
	if tower.setPlan then
		tower.setPlan(sections)
		return true
	end
	return false
end

function debugApi.addBot(id: number, name: string, secondsPerFloor: number)
	State.join(state, id, name, Workspace:GetServerTimeNow(), secondsPerFloor)
end

return Round
