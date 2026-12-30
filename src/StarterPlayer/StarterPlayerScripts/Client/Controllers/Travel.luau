--!strict
-- Covers the jump between the plaza and the tower, and keeps the character still under the cover.
-- Going in: the cover comes up a moment before the server lets the player in (CONTRACT 15.2), and goes when the
-- floor is there. Going out: from the notice "Depart" on. Falls, hits and ghost moves inside the tower get no cover.
-- Everything ends in finish(): it lets the character go and takes the cover down.

local Players = game:GetService("Players")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Net = require(Shared:WaitForChild("Net"))
local TowerGeometry = require(Shared:WaitForChild("TowerGeometry"))

local FIND_TIMEOUT = 10
local NEAR_GOAL = 20 -- the body is this close to where the server puts it: it has arrived
local SUMMIT = Config.Tower.Floors + 1

local player = Players.LocalPlayer
local Cover: any = nil
local Movement: any = nil
local times: any = nil -- Look.Travel
local round: Instance? = nil

local crossing: string = "none" -- "join", "in" or "out" while there is a cover
local since = 0 -- when it began
local arrived: number? = nil -- where the server has put the player: a floor, or 0 for the plaza
local body: Model? = nil -- the character that is crossing
local inside = false -- the server has let the player in this round
local blocked = false -- the last try had no answer: not again before the player has stepped back
local holding = false
local lastError = ""

local Travel = {}

local function hold(on: boolean)
	if holding == on then
		return
	end
	holding = on
	if Movement and Movement.hold then
		local ok, err = pcall(Movement.hold, on)
		if not ok then
			warn(`[Travel] hold: {err}`)
		end
	end
end

local function finish()
	blocked = crossing == "in" and arrived == nil
	crossing, arrived, body = "none", nil, nil
	hold(false)
	Cover.hide()
end

-- The root of a living character.
local function livingRoot(): BasePart?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if humanoid and humanoid.Health > 0 and root and root:IsA("BasePart") then
		return root
	end
	return nil
end

local function textFor(floor: number): { place: string, line: string }
	if floor == 0 then
		return { place = "탑 앞 광장", line = "수고했어요! 다음 탑이 곧 세워져요" }
	end
	local theme = round and round:GetAttribute("ThemeName")
	return {
		place = if floor >= SUMMIT then "탑 정상" else `탑 {floor}층`,
		line = if player:GetAttribute("WT_Ghost") == true
			then "유령으로 들어가요. 남은 층을 계속 올라요!"
			elseif type(theme) == "string" and theme ~= "" then `이번 탑: {theme}`
			else "무너지기 전에 꼭대기까지 올라가요!",
	}
end

local function begin(way: string, floor: number)
	crossing, since, arrived, body = way, os.clock(), nil, player.Character
	local text = textFor(floor)
	Cover.show({ place = text.place, line = text.line, limit = times.Patience + times.Max + 1 })
end

-- Studs from the body to the edge of the floor 1 plate, and how fast they get fewer.
-- Same box as Server.Round.State.observe, which lets the player in at Config.Tower.DoorMargin.
local function approach(root: BasePart): (number, number)
	local at = root.Position - Config.Tower.Origin
	if at.Y < -Config.Round.FallMargin or at.Y > Config.Tower.FloorHeight then
		return math.huge, 0
	end
	local half, velocity = Config.Tower.FloorSize / 2, root.AssemblyLinearVelocity
	if math.abs(at.X) > math.abs(at.Z) then
		return math.abs(at.X) - half, -math.sign(at.X) * velocity.X
	end
	return math.abs(at.Z) - half, -math.sign(at.Z) * velocity.Z
end

local function watchDoor()
	local phase = round and round:GetAttribute("Phase")
	if phase == "Intermission" then
		inside = false
	end
	local root = if phase == "Active" and not inside then livingRoot() else nil
	if not root then
		return
	end
	local gap, speed = approach(root)
	if gap > times.Near then
		blocked = false
	elseif not blocked and (gap <= Config.Tower.DoorMargin or speed >= times.Approach) then
		local floor = player:GetAttribute("WT_Current")
		begin("in", if type(floor) == "number" then floor else 1)
	end
end

-- The ground to stand on has streamed in, and the body is there.
local function landed(floor: number): boolean
	local root = livingRoot()
	if not root then
		return false
	end
	if floor == 0 then
		local lobby = Workspace:FindFirstChild("Lobby")
		local pad = lobby and lobby:FindFirstChild("SpawnLocation")
		return pad ~= nil and pad:IsA("BasePart") and (root.Position - pad.Position).Magnitude <= NEAR_GOAL
	end
	local tower = Workspace:FindFirstChild("Tower")
	local model = tower and tower:FindFirstChild(if floor >= SUMMIT then "Summit" else `Floor{floor}`)
	local ground = model and model:FindFirstChild(if floor >= SUMMIT then "Plate" else "StartPad")
	return ground ~= nil and (root.Position - TowerGeometry.startCFrame(floor).Position).Magnitude <= NEAR_GOAL
end

local function step()
	if crossing == "none" then
		watchDoor()
		return
	end
	if not Cover.visible() then -- its own limit, or a debug call
		finish()
		return
	end
	if crossing == "join" then
		if player:GetAttribute("WT_Loaded") == true then
			finish()
		end
		return
	end
	if player.Character ~= body or not livingRoot() then
		finish()
		return
	end
	local extra = Cover.extra()
	local shown = Cover.shownFor() - extra
	if arrived then
		if shown >= times.Max or (shown >= times.Min and landed(arrived)) then
			finish()
		end
	elseif os.clock() - since - extra >= (if crossing == "in" then times.Patience else times.Max) then
		finish()
	end
end

local function onArrive(floor: number)
	if floor == 0 then
		inside = false
		if crossing == "out" then
			arrived = 0
		end
		return
	end
	if inside then
		return -- a fall, a hit, a respawn, or going on as a ghost
	end
	inside = true
	local way = crossing
	if way == "none" then
		if blocked or not livingRoot() then
			return -- too late: the cover has just gone
		end
		way = "in"
		begin(way, floor)
	else
		Cover.change(textFor(floor))
	end
	if way == "in" then
		arrived = floor
		hold(true)
	end
end

local function onDepart()
	if crossing == "join" or not livingRoot() then
		return
	end
	begin("out", 0)
	hold(true)
end

-- An error must not leave anybody behind the cover or unable to walk.
local function guarded(call: (...any) -> (), ...: any)
	local ok, err = pcall(call, ...)
	if not ok then
		pcall(finish)
		if err ~= lastError then
			lastError = err
			warn(`[Travel] {err}`)
		end
	end
end

-- Requires a module that may be missing.
local function find(parent: Instance?, name: string): any
	local module = parent and parent:WaitForChild(name, FIND_TIMEOUT)
	if module and module:IsA("ModuleScript") then
		local ok, result = pcall(require :: any, module)
		if ok then
			return result
		end
		warn(`[Travel] {name}: {result}`)
	end
	return nil
end

function Travel.init() end

function Travel.start()
	local folder = ReplicatedFirst:WaitForChild("Loading", FIND_TIMEOUT)
	local look = find(folder, "Look")
	Movement = find(script.Parent, "Movement")
	Cover = find(folder, "Cover")
	if not Cover or not look then
		return -- the game works without the cover
	end
	times = look.Travel
	round = Net.round()
	if Cover.visible() and player:GetAttribute("WT_Loaded") ~= true then
		crossing = "join"
		hold(true)
	end
	Net.get("Notice").OnClientEvent:Connect(function(code: string, floor: any)
		if code == "Depart" then
			guarded(onDepart)
		elseif code == "Arrive" and type(floor) == "number" then
			guarded(onArrive, math.clamp(floor, 0, SUMMIT))
		end
	end)
	RunService.Heartbeat:Connect(function()
		guarded(step)
	end)
end

-- For checks: what is going on, and whether the character is held.
function Travel.state(): (string, boolean, boolean, boolean)
	return crossing, inside, blocked, holding
end

return Travel
