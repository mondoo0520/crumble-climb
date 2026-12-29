--!strict
-- Runs the tower's obstacles on this client: moves kinetic parts from the server clock, sends the local
-- character back when it touches a hazard, launches it from bouncers.
-- Parts are found by tag, because streaming adds and removes them at any time.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Net = require(Shared:WaitForChild("Net"))
local Signal = require(Shared:WaitForChild("Signal"))
local TowerGeometry = require(Shared:WaitForChild("TowerGeometry"))
local Movement = require(script.Parent:WaitForChild("Movement"))
local cfg = Config.Obstacles

local TAG_KINETIC, TAG_HAZARD, TAG_BOUNCE = "WT_Kinetic", "WT_Hazard", "WT_Bounce"
local CHARACTER_TIMEOUT = 10
local R6_LEG = 2 -- R6 has HipHeight 0 and stands on its legs
local PROBE_THICKNESS = 0.2
local PROBE_WIDTH = Vector3.new(0.8, 0, 0.8) -- share of the root's width

export type Rig = { character: Model, humanoid: Humanoid, root: BasePart, connections: { RBXScriptConnection } }
type Kinetic = {
	part: BasePart,
	kind: string,
	base: CFrame,
	offset: Vector3?,
	axis: Vector3?,
	period: number,
	phase: number,
	on: number,
	floor: number,
	-- State before this script touched the part.
	collide: boolean,
	query: boolean,
	transparency: number,
	-- Last written vanish state, so properties are only set on a change.
	shown: boolean,
	shownTransparency: number,
}

local player = Players.LocalPlayer
local hitSignal: Signal.Signal<Vector3, number> = Signal.new() -- where the character was, floor it went to
local bouncedSignal: Signal.Signal<BasePart, number> = Signal.new() -- the bouncer, launch height

local Obstacles = { Hit = hitSignal, Bounced = bouncedSignal }

local rig: Rig? = nil
local hazardRemote: RemoteEvent? = nil

local kinetics: { [Instance]: Kinetic } = {}
local byFloor: { { Kinetic } } = {}
for n = 1, Config.Tower.Floors + 1 do
	byFloor[n] = {}
end
local hazards: { Instance } = {}
local bouncers: { Instance } = {}
local hazardsChanged, bouncersChanged = false, false

local hazardParams = OverlapParams.new()
hazardParams.FilterType = Enum.RaycastFilterType.Include
hazardParams.MaxParts = 1
local bounceParams = RaycastParams.new()
bounceParams.FilterType = Enum.RaycastFilterType.Include
local hitBoxOffset = CFrame.new(0, -cfg.HitBoxDrop, 0)

local ignoreHazardsUntil = 0
local dashing = false
local landed = false -- the character touched down since the last step
local nextBounceAt = 0
local holdUntil = 0
local holdApex = 0 -- root height the current launch should reach

---- Tracking tagged parts ----

local function trackKinetic(instance: Instance)
	if kinetics[instance] or not instance:IsA("BasePart") then
		return
	end
	local kind = instance:GetAttribute("K_Type")
	local base = instance:GetAttribute("K_Base")
	local period = instance:GetAttribute("K_Period")
	if type(kind) ~= "string" or typeof(base) ~= "CFrame" or type(period) ~= "number" or period <= 0 then
		return
	end
	local offset = instance:GetAttribute("K_Offset")
	local axis = instance:GetAttribute("K_Axis")
	local phase = instance:GetAttribute("K_Phase")
	local on = instance:GetAttribute("K_On")
	local item: Kinetic = {
		part = instance,
		kind = kind,
		base = base,
		offset = if typeof(offset) == "Vector3" then offset else nil,
		axis = if typeof(axis) == "Vector3" then axis else nil,
		period = period,
		phase = if type(phase) == "number" then phase else 0,
		on = if type(on) == "number" then on else 1,
		floor = TowerGeometry.floorIndex(base.Position.Y),
		collide = instance.CanCollide,
		query = instance.CanQuery,
		transparency = instance.Transparency,
		shown = true,
		shownTransparency = instance.Transparency,
	}
	kinetics[instance] = item
	table.insert(byFloor[item.floor], item)
end

local function untrackKinetic(instance: Instance)
	local item = kinetics[instance]
	if not item then
		return
	end
	kinetics[instance] = nil
	local list = byFloor[item.floor]
	local index = table.find(list, item)
	if index then
		list[index] = list[#list]
		list[#list] = nil
	end
	if item.kind == "vanish" then
		-- A streamed-out part can come back as the same instance, so leave it as it was.
		item.part.Transparency = item.transparency
		if instance:GetAttribute("K_Type") ~= nil then -- a collapsed part must stay without collision
			item.part.CanCollide = item.collide
			item.part.CanQuery = item.query
		end
	end
end

local function addTo(list: { Instance }, instance: Instance): boolean
	if not instance:IsA("BasePart") or table.find(list, instance) then
		return false
	end
	table.insert(list, instance)
	return true
end

local function removeFrom(list: { Instance }, instance: Instance): boolean
	local index = table.find(list, instance)
	if not index then
		return false
	end
	list[index] = list[#list]
	list[#list] = nil
	return true
end

local function follow(tag: string, add: (Instance) -> (), remove: (Instance) -> ())
	CollectionService:GetInstanceAddedSignal(tag):Connect(add)
	CollectionService:GetInstanceRemovedSignal(tag):Connect(remove)
	for _, instance in CollectionService:GetTagged(tag) do
		add(instance)
	end
end

---- Kinetic parts ----

local function stepVanish(item: Kinetic, t: number)
	local left = TowerGeometry.vanishLeft(item.period, item.on, item.phase, t)
	local shown = left > 0
	if shown ~= item.shown then
		item.shown = shown
		item.part.CanCollide = shown and item.collide
		item.part.CanQuery = shown and item.query -- a gone hazard must not be found either
	end
	local transparency = if shown then item.transparency else 1
	if shown and left <= cfg.BlinkTime and math.floor(left * cfg.BlinkRate) % 2 == 0 then
		transparency = math.max(transparency, cfg.BlinkTransparency)
	end
	if transparency ~= item.shownTransparency then
		item.shownTransparency = transparency
		item.part.Transparency = transparency
	end
end

local function stepKinetics(height: number)
	local t = workspace:GetServerTimeNow()
	local floor = TowerGeometry.floorIndex(height)
	for n = math.max(1, floor - cfg.FloorRange), math.min(#byFloor, floor + cfg.FloorRange) do
		for _, item in byFloor[n] do
			if item.kind == "vanish" then
				stepVanish(item, t)
				continue
			end
			local part = item.part
			part.CFrame = TowerGeometry.kineticCFrame(
				item.kind, item.base, item.offset, item.axis, item.period, item.phase, item.on, t
			)
			-- An anchored part with a velocity drags whoever stands on it. Nobody stands on a hazard.
			if item.collide then
				if item.kind == "mover" and item.offset then
					part.AssemblyLinearVelocity =
						TowerGeometry.moverVelocity(item.offset, item.period, item.phase, t)
				elseif item.kind == "spinner" and item.axis then
					part.AssemblyAngularVelocity =
						TowerGeometry.spinnerVelocity(item.base, item.axis, item.period)
				end
			end
		end
	end
end

---- Hazards ----

local function sendBack(r: Rig)
	local from = r.root.Position
	local current = player:GetAttribute("WT_Current")
	local floor = math.clamp(if type(current) == "number" then current else 1, 1, Config.Tower.Floors + 1)
	ignoreHazardsUntil = os.clock() + cfg.HitIgnore
	holdUntil = 0
	if dashing then
		-- A running dash would carry on from the start pad and off its edge.
		Movement.setEnabled(false)
		Movement.setEnabled(true)
	end
	r.character:PivotTo(TowerGeometry.startCFrame(floor))
	r.root.AssemblyLinearVelocity = Vector3.zero
	r.root.AssemblyAngularVelocity = Vector3.zero
	if hazardRemote then
		hazardRemote:FireServer()
	end
	hitSignal:Fire(from, floor)
end

local function stepHazards(r: Rig)
	if hazardsChanged then
		hazardsChanged = false
		hazardParams.FilterDescendantsInstances = hazards
	end
	if #hazards == 0 or os.clock() < ignoreHazardsUntil then
		return
	end
	if #workspace:GetPartBoundsInBox(r.root.CFrame * hitBoxOffset, cfg.HitBox, hazardParams) > 0 then
		sendBack(r)
	end
end

---- Bouncers ----

local function footOffset(r: Rig): number
	local legs = if r.humanoid.RigType == Enum.HumanoidRigType.R6 then R6_LEG else 0
	return r.humanoid.HipHeight + legs + r.root.Size.Y / 2
end

-- The engine's own jump speed lands on top of ours for a frame or two, so aim at the apex until it settles.
local function launch(r: Rig)
	local rise = math.max(0, holdApex - r.root.Position.Y)
	local v = r.root.AssemblyLinearVelocity
	r.root.AssemblyLinearVelocity = Vector3.new(v.X, math.sqrt(2 * workspace.Gravity * rise), v.Z)
end

local function stepBounce(r: Rig)
	if bouncersChanged then
		bouncersChanged = false
		bounceParams.FilterDescendantsInstances = bouncers
	end
	local now = os.clock()
	if now < holdUntil then
		launch(r)
		return
	end
	local justLanded = landed
	landed = false
	if #bouncers == 0 or dashing or now < nextBounceAt then
		return
	end
	local state = r.humanoid:GetState()
	local grounded = state == Enum.HumanoidStateType.Running or state == Enum.HumanoidStateType.Landed
	-- Only after the Landed state: that is where Movement refills the air jump and the air dash.
	if not grounded and not justLanded then
		return
	end
	local feet = footOffset(r)
	local reach = feet + (if justLanded then cfg.BounceProbeLanded else cfg.BounceProbe)
	local size = r.root.Size * PROBE_WIDTH + Vector3.new(0, PROBE_THICKNESS, 0)
	local down = Vector3.new(0, PROBE_THICKNESS / 2 - reach, 0)
	local hit = workspace:Blockcast(CFrame.new(r.root.Position), size, down, bounceParams)
	if not hit then
		return
	end
	local power = hit.Instance:GetAttribute("Bounce")
	local height = if type(power) == "number" then power else cfg.BounceHeight
	holdApex = hit.Position.Y + feet + height
	holdUntil = now + cfg.BounceHold
	nextBounceAt = now + cfg.BounceCooldown
	if grounded then
		r.humanoid:ChangeState(Enum.HumanoidStateType.Jumping) -- also ends Movement's coyote time
	end
	launch(r)
	bouncedSignal:Fire(hit.Instance, height)
end

---- Character ----

local function dropRig()
	local r = rig
	if r then
		rig = nil
		for _, connection in r.connections do
			connection:Disconnect()
		end
	end
end

local function bindCharacter(character: Model)
	local humanoid = character:WaitForChild("Humanoid", CHARACTER_TIMEOUT)
	local root = character:WaitForChild("HumanoidRootPart", CHARACTER_TIMEOUT)
	if player.Character ~= character then
		return -- replaced while waiting
	end
	if not (humanoid and humanoid:IsA("Humanoid") and root and root:IsA("BasePart")) then
		warn("[Obstacles] character has no humanoid or root part")
		return
	end
	dropRig()
	holdUntil = 0
	landed = false
	dashing = false
	local new: Rig = { character = character, humanoid = humanoid, root = root, connections = {} }
	table.insert(new.connections, humanoid.StateChanged:Connect(function(_, state)
		if state == Enum.HumanoidStateType.Landed then
			landed = true
		end
	end))
	rig = new
end

local function step()
	local r = rig
	if not r then
		local camera = workspace.CurrentCamera
		if camera then
			stepKinetics(camera.CFrame.Position.Y)
		end
		return
	end
	stepKinetics(r.root.Position.Y)
	if r.humanoid.Health > 0 and not r.root.Anchored then
		stepHazards(r)
		stepBounce(r)
	end
end

-- Parts being tracked right now (only what has streamed in).
function Obstacles.count(): { kinetic: number, hazard: number, bouncer: number }
	local kinetic = 0
	for _, list in byFloor do
		kinetic += #list
	end
	return { kinetic = kinetic, hazard = #hazards, bouncer = #bouncers }
end

function Obstacles.init()
	Movement.Fired:Connect(function(name)
		if name == "Dash" then
			dashing = true
		elseif name == "DashEnd" then
			dashing = false
		end
		if name == "Dash" or name == "DoubleJump" or name == "WallKick" then
			holdUntil = 0 -- the player's own move wins over the launch
		end
	end)
end

function Obstacles.start()
	follow(TAG_KINETIC, trackKinetic, untrackKinetic)
	follow(TAG_HAZARD, function(instance)
		hazardsChanged = addTo(hazards, instance) or hazardsChanged
	end, function(instance)
		hazardsChanged = removeFrom(hazards, instance) or hazardsChanged
	end)
	follow(TAG_BOUNCE, function(instance)
		bouncersChanged = addTo(bouncers, instance) or bouncersChanged
	end, function(instance)
		bouncersChanged = removeFrom(bouncers, instance) or bouncersChanged
	end)

	player.CharacterAdded:Connect(bindCharacter)
	player.CharacterRemoving:Connect(function(character)
		if rig and rig.character == character then
			dropRig()
		end
	end)
	if player.Character then
		task.spawn(bindCharacter, player.Character)
	end
	RunService.PreSimulation:Connect(step)

	if RunService:IsStudio() then
		local ObstacleDebug = require(script:WaitForChild("ObstacleDebug"))
		ObstacleDebug.install(player, {
			Hit = hitSignal,
			Bounced = bouncedSignal,
			count = Obstacles.count,
			getRig = function(): Rig?
				return rig
			end,
			footOffset = footOffset,
			clearIgnore = function()
				ignoreHazardsUntil = 0
			end,
		})
	end

	hazardRemote = Net.get("HazardHit") -- may wait for the server, so it comes last
end

return Obstacles
