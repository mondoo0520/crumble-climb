--!strict
-- Studio-only measurements for the obstacle controller: LocalPlayer.WT_ObstacleDebug:Invoke(op).
-- Every op builds its own local parts beside the tower, puts the character back afterwards and
-- returns plain values. No wait is longer than its limit.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local TowerGeometry = require(Shared:WaitForChild("TowerGeometry"))
local Movement = require(script.Parent.Parent:WaitForChild("Movement"))

local SIDE = 120 -- test spot: this far from the tower's axis
local LIFT = 30 -- and this far above the character, so nothing is in the way
local SETTLE = 0.6
local FALL = 4 -- this far below the platform counts as fallen off

type Rig = { character: Model, humanoid: Humanoid, root: BasePart }
export type Api = {
	Hit: any,
	Bounced: any,
	count: () -> { [string]: number },
	getRig: () -> any,
	footOffset: (any) -> number,
	clearIgnore: () -> (),
}

local ObstacleDebug = {}

local function round(x: number): number
	return math.round(x * 100) / 100
end

local function list(v: Vector3): { number }
	return { round(v.X), round(v.Y), round(v.Z) }
end

-- Runs `each` every physics step until it returns true. False when the limit ran out first.
local function watch(limit: number, each: () -> boolean): boolean
	local stop = os.clock() + limit
	while os.clock() < stop do
		if each() then
			return true
		end
		RunService.PostSimulation:Wait()
	end
	return false
end

function ObstacleDebug.install(player: Player, api: Api)
	local made: { Instance } = {}

	local function testPart(name: string, cframe: CFrame, size: Vector3, attributes: { [string]: any }, tags: { string }): Part
		local part = Instance.new("Part")
		part.Name = "ObstacleTest_" .. name
		part.Anchored = true
		part.Size = size
		part.CFrame = cframe
		for key, value in attributes do
			part:SetAttribute(key, value)
		end
		for _, tag in tags do
			CollectionService:AddTag(part, tag)
		end
		part.Parent = workspace
		table.insert(made, part)
		return part
	end

	local function place(r: Rig, position: Vector3)
		r.character:PivotTo(CFrame.new(position))
		r.root.AssemblyLinearVelocity = Vector3.zero
	end

	-- Puts the character on `part` at `arm` from its center and follows it for `seconds`.
	local function ride(r: Rig, part: BasePart, arm: Vector3, seconds: number): { [string]: any }
		place(r, part.Position + arm + Vector3.new(0, api.footOffset(r) + 1, 0))
		task.wait(SETTLE)
		local startLocal = part.CFrame:PointToObjectSpace(r.root.Position)
		local startHeight = r.root.Position.Y - part.Position.Y
		local startPart, startRoot = part.CFrame, r.root.Position
		local drift, maxDrift, partTravel, rootTravel, turned = 0, 0, 0, 0, 0
		local fell = watch(seconds, function()
			drift = (part.CFrame:PointToObjectSpace(r.root.Position) - startLocal).Magnitude
			maxDrift = math.max(maxDrift, drift)
			partTravel = math.max(partTravel, (part.Position - startPart.Position).Magnitude)
			rootTravel = math.max(rootTravel, (r.root.Position - startRoot).Magnitude)
			local _, angle = startPart:ToObjectSpace(part.CFrame):ToAxisAngle()
			turned = math.max(turned, math.abs(angle))
			return r.root.Position.Y - part.Position.Y < startHeight - FALL
		end)
		return {
			drift = round(drift),
			maxDrift = round(maxDrift),
			fell = fell,
			partTravel = round(partTravel),
			characterTravel = round(rootTravel),
			partTurnedDegrees = round(math.deg(turned)),
			seconds = seconds,
		}
	end

	local ops: { [string]: (Rig, Vector3) -> { [string]: any } } = {}

	function ops.carry(r, spot)
		local period = 4
		local base = CFrame.new(spot)
		-- Phase puts the platform at its start now.
		local phase = -(workspace:GetServerTimeNow() / period) % 1
		local part = testPart("Mover", base, Vector3.new(14, 1, 14), {
			K_Type = "mover", K_Base = base, K_Offset = Vector3.new(10, 0, 0), K_Period = period, K_Phase = phase,
		}, { "WT_Kinetic" })
		return ride(r, part, Vector3.zero, 2 * period)
	end

	function ops.spin(r, spot)
		local period = 8
		local base = CFrame.new(spot) * CFrame.Angles(0, 0, math.pi / 2)
		local part = testPart("Spinner", base, Vector3.new(1, 24, 24), {
			K_Type = "spinner", K_Base = base, K_Axis = Vector3.xAxis, K_Period = period, K_Phase = 0,
		}, { "WT_Kinetic" })
		part.Shape = Enum.PartType.Cylinder
		return ride(r, part, Vector3.new(5, 0, 0), 2 * period)
	end

	function ops.hazard(r, _spot)
		api.clearIgnore()
		local from = r.root.Position
		local to: Vector3? = nil
		local floor = 0
		local connection = api.Hit:Connect(function(_, n: number)
			to = r.root.Position
			floor = n
		end)
		local part = testPart("Hazard", r.root.CFrame, Vector3.new(4, 4, 4), { Hazard = true }, { "WT_Hazard" })
		part.CanCollide = false
		local started = os.clock()
		watch(2, function()
			return to ~= nil
		end)
		local delay = os.clock() - started
		connection:Disconnect()
		part:Destroy()
		if not to then
			return { moved = false }
		end
		local expected = TowerGeometry.startCFrame(floor).Position
		task.wait(SETTLE) -- lets the server count the hit
		return {
			moved = true,
			floor = floor,
			from = list(from),
			to = list(to),
			missedBy = round((to - expected).Magnitude),
			delay = round(delay),
			serverHits = player:GetAttribute("WT_Hits"),
		}
	end

	function ops.bounce(r, spot)
		local power = 20
		local size = Vector3.new(12, 1, 12)
		local launched, landedBefore = false, false
		local bounced = api.Bounced:Connect(function()
			launched = true
		end)
		local fired = Movement.Fired:Connect(function(name)
			if name == "Land" and not launched then
				landedBefore = true
			end
		end)
		local part = testPart("Bouncer", CFrame.new(spot), size, { Bounce = power }, { "WT_Bounce" })
		local standing = spot.Y + size.Y / 2 + api.footOffset(r)
		place(r, Vector3.new(spot.X, standing + 6, spot.Z))
		local apex = 0
		local airJump, dash = false, false
		local done = watch(5, function()
			if not launched then
				return false
			end
			airJump = airJump or Movement.canAirJump()
			dash = dash or Movement.canDash()
			apex = math.max(apex, r.root.Position.Y - standing)
			return apex > 1 and r.root.AssemblyLinearVelocity.Y < 0
		end)
		bounced:Disconnect()
		fired:Disconnect()
		part:Destroy()
		return {
			bounced = launched,
			finished = done,
			apex = round(apex),
			expected = power,
			landedBefore = landedBefore,
			canAirJump = airJump,
			canDash = dash,
		}
	end

	function ops.vanish(r, _spot)
		local period, on = 2, 0.6
		-- Same height as the character: parts on far floors are not updated.
		local base = CFrame.new(SIDE, r.root.Position.Y, 0)
		local part = testPart("Vanish", base, Vector3.new(6, 1, 6), {
			K_Type = "vanish", K_Base = base, K_Period = period, K_Phase = 0, K_On = on,
		}, { "WT_Kinetic" })
		task.wait(0.1)
		local spans: { { on: boolean, seconds: number } } = {}
		local solid, since = part.CanCollide, os.clock()
		local blinks, mismatches = 0, 0
		local last = part.Transparency
		watch(3 * period, function()
			if part.Transparency ~= last then
				last = part.Transparency
				if last > 0 and last < 1 then
					blinks += 1
				end
			end
			if part.CanCollide == (part.Transparency >= 1) then
				mismatches += 1
			end
			if part.CanCollide ~= solid then
				table.insert(spans, { on = solid, seconds = round(os.clock() - since) })
				solid, since = part.CanCollide, os.clock()
			end
			return #spans >= 5
		end)
		table.remove(spans, 1) -- the first one started before we looked
		return {
			spans = spans,
			expectedOn = period * on,
			expectedOff = period * (1 - on),
			blinks = blinks,
			mismatches = mismatches,
		}
	end

	local busy = false
	local hook = Instance.new("BindableFunction")
	hook.Name = "WT_ObstacleDebug"
	hook.OnInvoke = function(op: string): any
		if op == "state" then
			return api.count()
		end
		local run = ops[op]
		local r: Rig? = api.getRig()
		if not run then
			return { error = "unknown op" }
		elseif busy then
			return { error = "another test is running" }
		elseif not r then
			return { error = "no character" }
		end
		busy = true
		local home = r.root.CFrame
		local spot = Vector3.new(Config.Tower.Origin.X + SIDE, home.Position.Y + LIFT, Config.Tower.Origin.Z)
		local ok, result = pcall(run, r, spot)
		for _, part in made do
			part:Destroy()
		end
		table.clear(made)
		if r.root.Parent then
			r.character:PivotTo(home)
			r.root.AssemblyLinearVelocity = Vector3.zero
		end
		busy = false
		return if ok then result else { error = tostring(result) }
	end
	hook.Parent = player
end

return ObstacleDebug
