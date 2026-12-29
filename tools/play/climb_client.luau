-- Climb test, step 2 of 2. Run in the Client datamodel after climb_server.luau (README.md).
-- Climbs the tower with the real character and the real physics: it only walks (Humanoid:Move) and
-- presses jump and dash (WT_MoveDebug). It never writes a position or a velocity.
-- Returns at once. Progress and result: LocalPlayer.WT_ClimbLog.Value (JSON). Destroy that value to stop.

local START_FLOOR = 1 -- the character has to stand on this floor (hook "tp")
local END_FLOOR = 8 -- 8 also climbs to the summit and waits for the finish
local TRIES = 4 -- starts from the start pad per floor
local FLOOR_TIME = 60 -- seconds per floor
local RESCUE = true -- a jump that is about to miss may spend the air jump; every use is logged under "saves"
local PROBE = true -- on ZigzagWalls and Chimney press some kicks at the top of the jump and log what the press did
local LAPS = 1 -- climbs per wall section before moving on; 3 goes through every pattern of PROBE

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared", 10)
local Config = require(Shared.Config)
local Reach = require(Shared.Reach)
local Geometry = require(Shared.TowerGeometry)
local move, tower, rules = Config.Move, Config.Tower, Config.Validate

local SPEED, G = move.Speed, move.Gravity
local AIR_JUMP = Reach.jumpVelocity(move.DoubleJumpHeight, G)
local BODY = rules.BodyRadius + rules.HazardMargin -- same room around the body as the validator
local TAU = 2 * math.pi
local LEAD = 0.5 -- jump this far before the rim: a press takes a frame to act
local RUN_UP = 2.2
local PAUSE = 0.3 -- planned time on a pad between landing and the next move
local LATE = 0.1 -- a move also has to be safe when it starts this much later
local KICK_RISE, KICK_TIME = 5, 0.25 -- a wall kick that gains less height in this time is logged under "flatKicks"

local player = Players.LocalPlayer
local plan: any = nil -- from climb_server.luau
local hook = assert(player:WaitForChild("WT_MoveDebug", 10), "no WT_MoveDebug (Studio play test only)")
local character = assert(player.Character, "no character")
local humanoid = assert(character:FindFirstChildOfClass("Humanoid"), "no humanoid")
local root = assert(character:FindFirstChild("HumanoidRootPart"), "no root part")
local foot = humanoid.HipHeight + root.Size.Y / 2 + (if humanoid.RigType == Enum.HumanoidRigType.R6 then 2 else 0)

local previous = player:FindFirstChild("WT_ClimbLog")
if previous then
	previous:Destroy() -- also stops a run that is still going
	task.wait(0.3)
end
local log = Instance.new("StringValue")
log.Name = "WT_ClimbLog"
log.Parent = player

local began = os.clock()
local report: any = { state = "running", floors = {} }
local entry: any = nil -- report of the floor being climbed
local floor: any = nil -- its pads, hops and hazards
local drive = Vector3.zero -- what Humanoid:Move gets every frame
local deadline = math.huge
local last = root.Position
local frames, slowFrames = 0, 0 -- slow: more than 50 ms

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
rayParams.FilterDescendantsInstances = { character }
rayParams.RespectCanCollide = true

---- Small helpers ----

local function round(x: number): number
	return math.round(x * 100) / 100
end

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

local function unit(v: Vector3): Vector3
	return if v.Magnitude > 1e-4 then v.Unit else Vector3.zero
end

local function now(): number
	return workspace:GetServerTimeNow()
end

local function feet(): Vector3
	return root.Position - Vector3.new(0, foot, 0)
end

local function airborne(): boolean
	local state = humanoid:GetState()
	return state == Enum.HumanoidStateType.Freefall or state == Enum.HumanoidStateType.Jumping
end

local function fire(what: string): string
	return hook:Invoke("fire", what)
end

local function publish()
	report.seconds = round(os.clock() - began)
	report.frameMs = round(1000 * report.seconds / math.max(frames, 1))
	report.slowFrames = slowFrames
	log.Value = HttpService:JSONEncode(report)
end

-- A position as the layouts write it: relative to the floor.
local function place(at: Vector3): { number }
	local p = floor.base:PointToObjectSpace(at)
	return { round(p.X), round(p.Y), round(p.Z) }
end

-- Ends the current step. Anything that is not such a table is a fault in this script.
local function raise(reason: string, hop: any?, miss: any?)
	error({
		reason = reason,
		hop = if hop then hop.index else nil,
		kind = if hop then hop.kind else nil,
		miss = miss,
		at = place(feet()),
	}, 0)
end

-- Names of the parts around the body. A * marks one that does not collide.
local function touching(): { string }
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character }
	local names = {}
	local middle = CFrame.new(feet() + Vector3.new(0, 2.5, 0))
	for _, part in workspace:GetPartBoundsInBox(middle, Vector3.new(3, 5.5, 3), params) do
		table.insert(names, if part.CanCollide then part.Name else part.Name .. "*")
	end
	return names
end

local watch: any = nil -- the wall kick that was just made

local function watchKick(kick: number)
	entry.kicks += 1
	local at = feet()
	watch = {
		log = { climb = entry.climbs, wall = kick, from = place(at), touch = touching(), rows = {} },
		clock = os.clock(),
		low = at.Y,
		high = at.Y,
	}
end

-- Once per frame after a wall kick. Rows: feet, vertical speed, level speed, state, MoveDrive.Enabled.
local function followKick()
	local kick, rows = watch.log, watch.log.rows
	local at, velocity = feet(), root.AssemblyLinearVelocity
	watch.high = math.max(watch.high, at.Y)
	if #rows < 10 then
		local moveDrive = character:FindFirstChild("MoveDrive", true)
		local on = moveDrive ~= nil and moveDrive.Enabled
		table.insert(rows, { place(at)[2], round(velocity.Y), round(flat(velocity).Magnitude), humanoid:GetState().Name, on })
		if velocity.Y < 25 and #rows < 8 and not kick.touchLater then
			kick.touchLater = touching() -- a free kick is still faster than this
		end
	end
	if os.clock() - watch.clock > KICK_TIME then
		kick.rise = round(watch.high - watch.low)
		if kick.rise < KICK_RISE then
			table.insert(entry.flatKicks, kick)
		end
		watch = nil
	end
end

-- Waits for the next physics step and notices everything that ends a step from outside.
local function frame()
	RunService.PostSimulation:Wait()
	if not log.Parent then
		error("stopped", 0)
	elseif not root.Parent or humanoid.Health <= 0 then
		error("the character died or was replaced", 0)
	end
	if watch then
		followKick()
	end
	local before, here = last, root.Position
	last = here
	if (here - before).Magnitude > 5 then -- a dash moves 1.5 studs per frame
		for n = floor.n, floor.n + 1 do
			if (here - Geometry.startCFrame(n).Position).Magnitude < 4.5 then
				local reason = if n > floor.n then "lifted" elseif before.Y < floor.base.Y - 6 then "fell" else "hazard"
				error({ reason = reason, at = place(before - Vector3.new(0, foot, 0)) }, 0)
			end
		end
	end
	if os.clock() > deadline then
		raise("time")
	end
end

---- Moving parts ----

local function readKinetic(part: BasePart): any
	local kind = part:GetAttribute("K_Type")
	if not kind then
		return nil
	end
	return {
		kind = kind,
		base = part:GetAttribute("K_Base"),
		offset = part:GetAttribute("K_Offset"),
		axis = part:GetAttribute("K_Axis"),
		period = part:GetAttribute("K_Period"),
		phase = part:GetAttribute("K_Phase"),
		on = part:GetAttribute("K_On") or 1,
	}
end

local function presentAt(thing: any, t: number): boolean
	local k = thing.kinetic
	return not k or k.kind ~= "vanish" or Geometry.vanishOn(k.period, k.on, k.phase, t)
end

-- How far a pad is from its base at time t: where the part really is now, moved on by the formula.
local function shiftAt(pad: any, t: number): Vector3
	local k = pad.kinetic
	if not k or k.kind ~= "mover" then
		return Vector3.zero
	end
	local ahead = Geometry.moverOffset(k.offset, k.period, k.phase, t) - Geometry.moverOffset(k.offset, k.period, k.phase, now())
	return pad.part.Position - k.base.Position + ahead
end

-- Whether a hazard touches a body with its feet at `at` at time t.
local function struck(at: Vector3, t: number): boolean
	local margin = rules.HazardMargin
	for _, h in floor.hazards do
		if presentAt(h, t) then
			local k, size = h.kinetic, h.part.Size
			local pose = if k
				then Geometry.kineticCFrame(k.kind, k.base, k.offset, k.axis, k.period, k.phase, k.on, t)
				else h.part.CFrame
			local p = pose:PointToObjectSpace(at) -- hazards stand upright, so Y stays the height
			if p.Y < size.Y / 2 + margin and p.Y + tower.CharacterHeight > -size.Y / 2 - margin then
				local x, z = math.max(math.abs(p.X) - size.X / 2, 0), math.max(math.abs(p.Z) - size.Z / 2, 0)
				if x * x + z * z < BODY * BODY then
					return true
				end
			end
		end
	end
	return false
end

---- Pads ----

local function makePad(part: BasePart): any
	return { part = part, kinetic = readKinetic(part), wall = part.Name == "Wall", bouncer = part.Name == "Bouncer" }
end

-- The nearest point to `at` over a pad, at least `margin` from its rim. Pads are never turned.
local function onPad(pad: any, at: Vector3, margin: number): Vector3
	local part = pad.part
	local d = flat(at - part.Position)
	if part:IsA("Part") and part.Shape == Enum.PartType.Cylinder then
		local radius = math.max(part.Size.Y / 2 - margin, 0)
		if d.Magnitude > radius then
			d = d.Unit * radius
		end
	else
		local x, z = math.max(part.Size.X / 2 - margin, 0), math.max(part.Size.Z / 2 - margin, 0)
		d = Vector3.new(math.clamp(d.X, -x, x), 0, math.clamp(d.Z, -z, z))
	end
	return Vector3.new(part.Position.X + d.X, at.Y, part.Position.Z + d.Z)
end

local function offPad(pad: any, at: Vector3): number
	return (at - onPad(pad, at, 0)).Magnitude
end

-- What the feet are on: the pad (nil for other parts) and the part.
local function ground(): (any, BasePart?)
	local down = Vector3.new(0, -foot - 1.5, 0)
	local hit = workspace:Blockcast(CFrame.new(root.Position), Vector3.new(1.4, 0.2, 1.4), down, rayParams)
	if hit then
		return floor.padOf[hit.Instance], hit.Instance
	end
	return nil, nil
end

---- Loading a floor ----

local function useAt(hop: any, t: number): number
	local from, to = hop.from + shiftAt(hop.a, t), hop.to + shiftAt(hop.b, t + hop.seconds)
	return Reach.use({ from = from, to = to, kind = hop.kind, power = hop.power }, move)
end

local function makeHop(index: number, h: any, pads: any): any
	local hop: any = {
		index = index,
		from = Vector3.new(h[1], h[2], h[3]),
		to = Vector3.new(h[4], h[5], h[6]),
		kind = h[7],
		power = if h[8] > 0 then h[8] else nil,
		a = pads[h[9]],
		b = pads[h[10]],
		rest = true,
	}
	local a, b, kind = hop.a, hop.b, hop.kind
	-- Land a little inside the rim. Bouncers are aimed at in the middle already.
	local inset = if kind == "walk" or b.wall or b.bouncer then 0 elseif a == b or b.swept then 1 elseif kind == "dash" then 2 else 1.6
	local middle = flat((if b.kinetic then b.kinetic.base.Position else b.part.Position) - hop.to)
	hop.aim = hop.to + unit(middle) * math.min(inset, middle.Magnitude)
	hop.seconds = 0
	if kind == "dash" then
		hop.seconds = move.DashTime
	elseif kind ~= "walk" then
		hop.launch = Reach.jumpVelocity(Reach.maxRise(kind, move, hop.power), G)
		hop.seconds = Reach.airTime(hop.launch, hop.to.Y - hop.from.Y, G) or 0.5
	end
	-- With a sliding pad: only go when the gap is about as short as it gets.
	local slider = if a.kinetic and a.kinetic.kind == "mover" then a elseif b.kinetic and b.kinetic.kind == "mover" then b else nil
	if slider and kind ~= "walk" then
		local best, t = math.huge, now()
		for i = 0, 49 do
			best = math.min(best, useAt(hop, t + slider.kinetic.period * i / 50))
		end
		hop.limit = math.clamp(best + 0.08, 0.55, rules.MaxUse)
	end
	return hop
end

local function loadFloor(n: number)
	local data = plan.floors[n]
	if not data or not data.same then
		error(`floor {n}: the plan does not match the real parts`, 0)
	end
	local pads: { [number]: any } = {}
	local model, step = nil, nil
	local stop = os.clock() + 10
	while true do -- parts may still be streaming in
		table.clear(pads)
		local count = 0
		model = workspace.Tower:FindFirstChild(`Floor{n}`)
		for _, part in if model then model:GetChildren() else {} do
			local index = part:GetAttribute("ClimbIndex")
			if index then
				pads[index] = makePad(part)
				count += 1
			elseif part.Name == "StartPad" then
				pads[0] = makePad(part)
			elseif part.Name == "GoalPlatform" then
				pads[-1] = makePad(part)
			elseif part.Name == "ExitStep" then
				step = makePad(part)
			end
		end
		if count == data.elements and pads[0] and pads[-1] and step then
			break
		elseif os.clock() > stop then
			error(`floor {n}: only {count} of {data.elements} parts are here`, 0)
		end
		task.wait(0.1)
	end

	local base = Geometry.floorCFrame(n)
	local new: any = {
		n = n,
		base = base,
		roof = base.Y + tower.UsableHeight - tower.CharacterHeight, -- highest feet under the next plate
		start = pads[0],
		goal = pads[-1],
		step = step,
		padOf = { [step.part] = step },
		hazards = {},
		hops = {},
		cycle = 0, -- longest period, 0 when nothing moves
	}
	for _, pad in pads do
		new.padOf[pad.part] = pad
		if pad.part:GetAttribute("Hazard") then
			table.insert(new.hazards, pad)
		end
		if pad.kinetic then
			new.cycle = math.max(new.cycle, pad.kinetic.period)
		end
	end
	floor = new
	for _, h in new.hazards do
		if h.kinetic and h.kinetic.kind == "spinner" then
			for _, pad in pads do -- under a turning bar the middle of the pad is never free
				pad.swept = pad.swept or (pad ~= h and flat(pad.part.Position - h.kinetic.base.Position).Magnitude < 1)
			end
		end
	end
	for i, h in data.hops do
		local hop = makeHop(i, h, pads)
		new.hops[i] = hop
		-- A place to wait: always there and never swept by a hazard.
		hop.rest = not (hop.b.kinetic and hop.b.kinetic.kind == "vanish")
		if hop.rest and #new.hazards > 0 then
			local t = now()
			for s = 0, new.cycle, 0.05 do
				if struck(hop.aim + shiftAt(hop.b, t + s), t + s) then
					hop.rest = false
					break
				end
			end
		end
	end
	last = root.Position
end

---- Looking ahead ----

-- Where to take off and in which direction. A dash is always 18 studs long, so it starts far enough back.
local function takeoff(hop: any, t: number): (Vector3, Vector3)
	local from = hop.from + shiftAt(hop.a, t)
	local way = flat(hop.aim + shiftAt(hop.b, t + hop.seconds) - from)
	local dir = unit(way)
	if hop.kind == "dash" then
		return onPad(hop.a, from - dir * math.max(move.DashDistance - way.Magnitude, 0), 0.6), dir
	end
	return from, dir
end

-- Whether no hazard is in the way from a to b. With `launch` the feet follow a jump.
local function legClear(a: Vector3, b: Vector3, t: number, seconds: number, launch: number?): boolean
	if #floor.hazards == 0 then
		return true
	end
	local way = flat(b - a)
	local steps = math.max(math.ceil(seconds / 0.04), math.ceil(way.Magnitude), 1)
	for i = 0, steps do
		local time = seconds * i / steps
		local rise = if launch then launch * time - G * time * time / 2 else 0
		local at = a + way * (i / steps) + Vector3.new(0, rise, 0)
		if struck(at, t + time) or struck(at, t + time + LATE) then
			return false
		end
	end
	return true
end

-- Plays hop i from `at` at time t. With `chain` it plays on until a place to wait is reached.
local function clearFrom(i: number, at: Vector3, t: number, chain: boolean): boolean
	for j = i, #floor.hops do
		local hop = floor.hops[j]
		local from = at
		if hop.kind ~= "walk" and hop.a ~= hop.b then
			from = takeoff(hop, t)
			local way = flat(from - at).Magnitude / SPEED
			if not legClear(at, from, t, way) then
				return false
			end
			t += way
		end
		if not presentAt(hop.a, t) or (hop.limit and useAt(hop, t) > hop.limit) then
			return false
		end
		local seconds = if hop.kind == "walk" then flat(hop.to - from).Magnitude / SPEED else hop.seconds
		local down = t + seconds
		local to = hop.aim + shiftAt(hop.b, down)
		if not legClear(from, to, t, seconds, hop.launch) then
			return false
		elseif hop.rest then
			return true
		end
		for s = 0, 0.5, 0.1 do -- it must hold us until the next move
			if not presentAt(hop.b, down + s) or struck(to, down + s) then
				return false
			end
		end
		if not chain then
			return true
		end
		at, t = to, down + PAUSE
	end
	return true
end

---- Steering ----

-- Heads for a point and returns the distance. With `seconds` it arrives just then, else it brakes at the end.
local function steerTo(point: Vector3, seconds: number?): number
	local way = flat(point - root.Position)
	local far = way.Magnitude
	local share = if seconds then far / (math.max(seconds, 0.05) * SPEED) else far / 1.2
	drive = unit(way) * math.clamp(share, 0.15, 1)
	return far
end

-- Walks to a point that may move. `loose`: may drop off things and walks around what is in the way.
local function walkTo(goal: () -> Vector3, near: number, loose: boolean?)
	local stop = os.clock() + (if loose then 15 else 4)
	local checkAt, checkFrom = os.clock() + 0.5, root.Position
	local detours, detourUntil = 0, 0
	local airSince: number? = nil
	while true do
		local clock, air = os.clock(), airborne()
		if steerTo(goal()) < near and not air then
			break
		elseif clock > stop then
			raise("stuck")
		end
		airSince = if air then airSince or clock else nil
		if airSince and not loose and clock - airSince > 0.25 then
			raise("slipped")
		end
		if loose and clock > checkAt then
			if not air and flat(root.Position - checkFrom).Magnitude < 1 then
				detours += 1
				detourUntil = clock + 0.4 * detours
			end
			checkAt, checkFrom = math.max(clock, detourUntil) + 0.5, root.Position
		end
		if clock < detourUntil then
			drive = Vector3.new(-drive.Z, 0, drive.X) * (if detours % 2 == 0 then 1 else -1)
		end
		frame()
	end
	drive = Vector3.zero
end

-- Seconds until the feet are back down at `top`. nil when they do not get that high.
local function airLeft(y: number, vy: number, top: number, roof: number): number?
	if vy <= 0 then
		return if y < top then nil else (vy + math.sqrt(vy * vy + 2 * G * (y - top))) / G
	end
	local peak = math.min(y + vy * vy / (2 * G), math.max(roof, y)) -- a head at the ceiling stops dead
	if peak < top then
		return nil
	end
	local up = (vy - math.sqrt(math.max(vy * vy - 2 * G * (peak - y), 0))) / G
	return up + math.sqrt(2 * (peak - top) / G)
end

-- Where the feet were against the wanted point: along the hop, sideways, and the highest point over it.
local function missOf(hop: any, point: Vector3, at: Vector3, highest: number): any
	local d, dir = at - point, unit(flat(hop.to - hop.from))
	return { along = round(d:Dot(dir)), side = round(d:Dot(Vector3.new(-dir.Z, 0, dir.X))), up = round(highest - point.Y) }
end

-- From the takeoff to the landing. Steers so that the body is over the aim when the feet come down,
-- and presses the second jump or the air dash of the hop.
local function fly(hop: any)
	local kind, top, roof = hop.kind, hop.to.Y, hop.roof or floor.roof
	local double = kind == "double" or kind == "doubledash"
	local dash = kind == "dashjump" or kind == "doubledash"
	local grounded = kind ~= "dash" and kind ~= "bounce" and kind ~= "wall" -- starts with a jump press on the ground
	local started = os.clock()
	local pressedAt, dashedAt, apexAt = started, 0, 0
	local left, rose, head, airJumped = false, false, false, false
	local highest = feet().Y
	local lastSpeed, lastClock = 0, started
	local miss: any = nil
	while true do
		frame()
		local clock, at, speed, air = os.clock(), feet(), root.AssemblyLinearVelocity.Y, airborne()
		local age = clock - started
		left, rose, highest = left or air, rose or speed > 15, math.max(highest, at.Y)

		local thrown = hop.b.bouncer and left and lastSpeed < -5 and speed > 20 and clock - pressedAt > 0.1
		if thrown and offPad(hop.b, at) < 1 and math.abs(at.Y - top) < 4 then
			return -- landed on the bouncer and up again between two looks
		elseif not air and (left or (kind == "dash" and age > 0.25)) then
			local pad, part = ground()
			if pad and (pad == hop.b or (pad == floor.step and hop.b == floor.goal)) then
				return
			elseif part then
				local point = hop.to + shiftAt(hop.b, now())
				raise(if head then "head" else "short", hop, miss or missOf(hop, point, at, highest))
			end
		elseif not air and grounded and clock - pressedAt > 0.15 then
			pressedAt = clock
			fire("Jump") -- the first press was lost
		end
		if age > 4 then
			raise("stuck", hop)
		end

		if air then
			local falling = rose and speed <= 0
			if falling and apexAt == 0 then
				apexAt = clock
			end
			if lastSpeed > 12 and speed < lastSpeed - G * (clock - lastClock) - 12 and clock - dashedAt > 0.4 then
				head = true
			end
			if grounded and not rose and speed <= 0 and age < 0.3 and clock - pressedAt > 0.05 then
				pressedAt = clock
				fire("Jump") -- ran over the rim: still a ground jump for a moment
			end

			local seconds
			if double and not airJumped then
				local peak = if speed > 0 then math.min(at.Y + speed * speed / (2 * G), math.max(roof, at.Y)) else at.Y
				seconds = math.max(speed, 0) / G + (airLeft(peak, AIR_JUMP, top, roof) or 0.3)
			else
				seconds = airLeft(at.Y, speed, top, roof) or 0.1
			end
			local aim = hop.aim + shiftAt(hop.b, now() + seconds)
			local way = flat(aim - at)
			local far = way.Magnitude

			if falling and double and not airJumped then
				-- As soon as it reaches, or at the moment that carries furthest.
				local reach = (airLeft(at.Y, AIR_JUMP, top, roof) or 0) * SPEED
				local best = 0.85 * math.sqrt(math.max(highest + move.DoubleJumpHeight - top, 0) / G)
				if reach >= far or clock - apexAt >= best then
					airJumped, pressedAt = true, clock
					local did = fire("Jump")
					if did ~= "double" then
						table.insert(entry.notes, `hop {hop.index}: the second jump was "{did}"`)
					end
				end
			elseif falling and dash and dashedAt == 0 then
				local reach = move.DashDistance + (airLeft(at.Y, 0, top, roof) or 0) * SPEED
				if reach >= far or clock - apexAt > 0.12 then
					dashedAt = clock
					local did = fire("Dash")
					if did ~= "dash" then
						table.insert(entry.notes, `hop {hop.index}: the air dash was "{did}"`)
					end
				end
			elseif
				RESCUE
				and not double
				and not airJumped
				and speed < -10
				and at.Y < top + 1.2
				and at.Y > top - 1
				and offPad(hop.b, at) > 0.6
			then
				airJumped, pressedAt = true, clock
				fire("Jump")
				table.insert(entry.saves, { hop = hop.index, kind = kind, off = round(offPad(hop.b, at)) })
			elseif not miss and speed < 0 and at.Y < top - 1 and age > 0.35 then
				miss = missOf(hop, hop.to + shiftAt(hop.b, now()), at, highest)
			end

			if miss then
				drive = Vector3.zero -- do not run off the tower
			elseif dash and dashedAt == 0 then
				local share = (far - move.DashDistance) / ((math.max(speed, 0) / G + 0.1) * SPEED)
				drive = unit(way) * math.clamp(share, 0.1, 1) -- leaves a whole dash to go
			elseif speed > 0 and at.Y < top - 0.2 and offPad(hop.b, at) < 1.2 then
				drive = Vector3.zero -- wait until the feet are over the rim
			else
				steerTo(aim, seconds - 0.03)
			end
		end
		lastSpeed, lastClock = speed, clock
	end
end

---- Waiting ----

-- A turning bar is about to sweep the spot: jump over it, to where it has just been.
local function dodge(hop: any)
	local at, t = feet(), now()
	local soon = false
	for i = 0, 6 do
		soon = soon or struck(at, t + i * 0.06)
	end
	if not soon then
		return
	end
	for _, h in floor.hazards do
		local k = h.kinetic
		if k and k.kind == "spinner" and flat(k.base.Position - hop.a.part.Position).Magnitude < 1 then
			local p = k.base:PointToObjectSpace(at)
			local angle = math.atan2(-p.Z, p.X)
			local ahead = (angle - TAU * Geometry.cycle(k.period, k.phase, t)) % math.pi -- until the next arm is here
			local radius = math.clamp(flat(p).Magnitude, 2, h.part.Size.X / 2 - 1.5)
			local behind = angle - ahead - 0.9
			local spot = k.base * Vector3.new(math.cos(behind) * radius, p.Y, -math.sin(behind) * radius)
			if ahead > math.pi / 2 then
				steerTo(spot) -- it has just passed: keep behind it
			else
				fire("Jump")
				fly({ index = hop.index, kind = "jump", from = at, to = spot, aim = spot, a = hop.a, b = hop.a })
			end
			return
		end
	end
end

-- Stands still until hop i can be made. `calm`: this is a place to wait.
local function waitClear(i: number, calm: boolean)
	if floor.cycle == 0 then
		return
	end
	local hop, started = floor.hops[i], os.clock()
	while true do
		drive = Vector3.zero
		if hop.a.swept then -- wait near the rim
			local out = root.Position + unit(flat(root.Position - hop.a.part.Position)) * 20
			local spot = onPad(hop.a, out, 1)
			if flat(spot - root.Position).Magnitude > 0.4 then
				steerTo(spot)
			end
		end
		local at, t, waited = feet(), now(), os.clock() - started
		if clearFrom(i, at, t, true) then
			break
		elseif (not calm or waited > floor.cycle + 1) and clearFrom(i, at, t, false) then
			break -- the next landing is fine, the rest has to be sorted out there
		end
		local k = hop.a.kinetic
		if k and k.kind == "vanish" and Geometry.vanishLeft(k.period, k.on, k.phase, t) < 0.3 then
			break -- the ground is about to go
		elseif waited > 2 * floor.cycle + 4 then
			raise("wait", hop)
		end
		if not calm then
			dodge(hop)
		end
		frame()
	end
	entry.waited = round(entry.waited + os.clock() - started)
end

---- Hops ----

-- Stands a short run behind the takeoff point, unless the body is in line already.
local function align(hop: any)
	local from, dir = takeoff(hop, now())
	local back = flat(from - root.Position)
	local along = back:Dot(dir)
	if along < 0.9 or (back - dir * along).Magnitude > 1.5 then
		walkTo(function()
			local point, way = takeoff(hop, now())
			return onPad(hop.a, point - way * RUN_UP, 0.8)
		end, 0.6)
	end
end

-- Which kicks of a climb to press at the top of the jump (see PROBE). `kick` 1 is on the first wall.
-- Never three in a row: each late kick lifts the next one, and the third would be above its wall.
local function pressLate(kick: number, count: number): boolean
	local pattern = entry.climbs % 3 -- 0: every kick at its planned height
	if not PROBE or pattern == 0 or kick < 1 then
		return false
	elseif entry.id == "Chimney" then
		return kick == count or (pattern == 1 and kick == count - 1) -- only its last wall is short
	elseif entry.id == "ZigzagWalls" then
		return if pattern == 1 then kick % 3 ~= 0 else kick == 2 or kick == 3
	end
	return false
end

-- Up between two walls. Hop i is the jump onto the first wall, the "wall" hops after it are the kicks.
-- Returns the hop after the last kick, or "again" for another lap.
local function climbWalls(i: number): number | string
	local hops = floor.hops
	entry.climbs += 1
	local count = 0
	while hops[i + count + 1] and hops[i + count + 1].kind == "wall" do
		count += 1
	end
	local first = hops[i]
	walkTo(function()
		return first.from
	end, 0.5)
	drive = unit(flat(first.to - first.from))
	frame()
	fire("Jump")
	local started, left, highest = os.clock(), false, feet().Y
	local j = i + 1
	while j <= i + count do
		local hop = hops[j]
		-- The contact point lies on a side of the wall: that side faces the shaft.
		local wall = hop.a.part
		local on = wall.CFrame:PointToObjectSpace(hop.from) / wall.Size
		local normal = if math.abs(on.X) > math.abs(on.Z)
			then wall.CFrame.RightVector * math.sign(on.X)
			else wall.CFrame.LookVector * -math.sign(on.Z)
		local late, afterLate = pressLate(j - i, count), pressLate(j - i - 1, count)
		-- A body touches the wall with its middle one stud off. After a late kick it comes in above the wall:
		-- it stays clear until it is low enough not to land on the top edge.
		steerTo(hop.from + normal * (if afterLate and not late and feet().Y - hop.from.Y > 4 then 3 else 1))
		frame()
		local at, speed = feet(), root.AssemblyLinearVelocity.Y
		highest = math.max(highest, at.Y)
		if airborne() then
			left = true
		elseif left or os.clock() - started > 0.6 then
			raise("wall", hop, missOf(hop, hop.from, at, highest))
		end
		local hit = workspace:Raycast(root.Position, -normal * (move.WallReach - 0.1), rayParams)
		local high = at.Y - hop.from.Y
		local press
		if late then
			press = high > 0 and speed < 4 and flat(root.Position - hop.from):Dot(normal) < 2
		else
			-- At the planned height: higher up a short wall may be out of the ray's sight.
			press = hit and hit.Instance:GetAttribute("WallId") and high < 0.4 and (high > -0.6 or speed < 0)
		end
		if left and press then
			local did = fire("Jump")
			if late then
				local top = wall.Position + Vector3.new(0, wall.Size.Y / 2, 0)
				table.insert(entry.probes, {
					did = did,
					climb = entry.climbs,
					wall = j - i,
					afterLate = afterLate,
					feet = place(at)[2],
					wallTop = place(top)[2],
					rayOverWallTop = round(root.Position.Y - top.Y), -- above 0: the ray passes over the wall
				})
			end
			if did == "wall" then
				watchKick(j - i)
				j += 1
				highest = at.Y
			elseif late then
				raise("probe", hop)
			else
				table.insert(entry.notes, `hop {j}: the wall kick was "{did}" at height {round(high)}`)
			end
		end
	end
	fly(hops[j - 1])
	entry.laps += 1
	return if entry.laps < LAPS then "again" else j
end

-- Makes hop i and returns the number of the next one.
local function doHop(i: number): number | string
	local hop = floor.hops[i]
	local calm = i == 1 or floor.hops[i - 1].rest
	local kind = hop.kind
	if hop.b.wall then
		return climbWalls(i)
	elseif kind == "bounce" then
		fly(hop) -- the bouncer does the jump
	elseif kind == "walk" then
		waitClear(i, calm)
		walkTo(function()
			return hop.to + shiftAt(hop.b, now())
		end, 0.6)
	elseif hop.a == hop.b then
		-- Over a turning bar to the other side of the same pad.
		if flat(hop.to - root.Position).Magnitude > 2.5 then
			waitClear(i, calm)
			fire("Jump")
			fly(hop)
		end
	else
		if kind == "dash" or kind == "dashjump" or kind == "doubledash" then
			local slack = if kind == "dash" then 0 else 0.25
			while hook:Invoke("state").dashReadyIn > slack do
				frame()
			end
		end
		if kind == "dash" then
			walkTo(function()
				return (takeoff(hop, now()))
			end, 0.4)
			waitClear(i, calm)
			drive = unit(flat(hop.aim - root.Position)) * 0.12 -- a dash goes where the input points
			frame()
			frame()
			local did = fire("Dash")
			if did ~= "dash" then
				raise(`dash refused: {did}`, hop)
			end
		else
			if calm then
				align(hop)
				waitClear(i, calm)
			else
				waitClear(i, calm)
				align(hop)
			end
			while not airborne() do
				local from, dir = takeoff(hop, now())
				if flat(from - root.Position):Dot(dir) <= LEAD then
					break
				end
				drive = unit(flat(from + dir * 1.5 - root.Position))
				frame()
			end
			fire("Jump")
		end
		fly(hop)
	end
	return i + 1
end

---- Between hops ----

-- After a miss: the hop that starts where we stand, "exit" on the goal platform, else "start".
local function find(): number | string
	while airborne() do
		drive = Vector3.zero
		frame()
	end
	local pad = ground()
	if pad and (pad == floor.goal or pad == floor.step) then
		return "exit"
	elseif pad and not pad.wall and pad ~= floor.start then
		local best: number?, nearest = nil, math.huge
		for j, hop in floor.hops do
			local far = flat(hop.from + shiftAt(pad, now()) - root.Position).Magnitude
			if hop.a == pad and far < nearest then
				best, nearest = j, far
			end
		end
		if best then
			return best
		end
	end
	return "start"
end

-- A fall inside the tower ends on the floor plate, and the game leaves us there: walk back.
local function backToStart()
	while airborne() do
		drive = Vector3.zero
		frame()
	end
	if ground() == floor.start then
		return
	end
	local home, hole = tower.StartLocal, tower.HoleLocal
	local function goTo(x: number, z: number, near: number)
		walkTo(function()
			return floor.base * Vector3.new(x, 0, z)
		end, near, true)
	end
	local at = floor.base:PointToObjectSpace(root.Position)
	if at.Z < hole.Z + tower.HoleSize / 2 + 1.5 then -- around the entry hole
		local x = math.max(at.X, hole.X + tower.HoleSize / 2 + 3)
		goTo(x, at.Z, 1)
		goTo(x, home.Z, 1)
	end
	goTo(home.X, home.Z, 1.5)
end

-- From the goal platform over the pillar and through the hole onto the next plate.
local function leave()
	local base, goal, top = floor.base, tower.GoalLocal, tower.ExitStepLocal + Vector3.new(0, tower.ExitStepSize.Y / 2, 0)
	-- A hazard sends us to the floor the server has on record, so let it count this one first.
	local stop = os.clock() + 10
	while (player:GetAttribute("WT_Current") or 1) <= floor.n do
		if os.clock() > stop then
			raise("not counted")
		end
		frame()
	end

	local function jumpTo(from: Vector3, to: Vector3, pad: any)
		fire("Jump")
		fly({ index = 0, kind = "jump", from = from, to = to, aim = to, a = floor.goal, b = pad, roof = math.huge })
		drive = Vector3.zero
	end
	local pillar = base * top
	if ground() ~= floor.step then
		local spot = base * Vector3.new(goal.X + 0.6, goal.Y, top.Z)
		local other = base * Vector3.new(top.X, goal.Y, goal.Z + 0.6)
		if flat(other - root.Position).Magnitude < flat(spot - root.Position).Magnitude then
			spot = other
		end
		walkTo(function()
			return spot
		end, 0.5)
		jumpTo(spot, pillar, floor.step)
	end
	walkTo(function()
		return pillar
	end, 0.4)

	-- The hole is right above the goal platform; the next start pad lies on the -Z side of it.
	local landing = base * Vector3.new(top.X, tower.FloorHeight, goal.Z - tower.HoleSize / 2 - 3)
	local above = workspace.Tower:FindFirstChild(if floor.n < tower.Floors then `Floor{floor.n + 1}` else "Summit")
	local plate: any = nil
	for _, part in if above then above:GetChildren() else {} do
		if part.Name == "Plate" then
			local pad = makePad(part)
			if offPad(pad, landing) < 0.1 then
				plate = pad
			end
		end
	end
	if not plate then
		error(`no plate above floor {floor.n}`, 0)
	end
	for _, part in above:GetChildren() do
		if part.Name == "Plate" or part.Name == "StartPad" then
			floor.padOf[part] = plate
		end
	end
	jumpTo(pillar, landing, plate)
end

---- Floors ----

local function climbFloor(n: number): boolean
	local data = plan.floors[n]
	entry = {
		floor = n,
		id = data.id,
		tier = data.tier,
		hops = #data.hops,
		ok = false,
		tries = 1,
		seconds = 0,
		waited = 0, -- seconds spent waiting for moving parts
		saves = {}, -- hops where the spare air jump was needed
		fails = {},
		notes = {},
		climbs = 0, -- wall climbs started
		laps = 0, -- wall climbs that got to the top
		kicks = 0, -- wall kicks made
		flatKicks = {}, -- the ones that did not lift the body, see KICK_RISE
		probes = {}, -- see PROBE
	}
	table.insert(report.floors, entry)
	loadFloor(n)
	local started = os.clock()
	deadline = started + FLOOR_TIME
	local step: any = "start"
	while entry.tries <= TRIES do
		report.now = { floor = n, step = step, try = entry.tries }
		entry.seconds = round(os.clock() - started)
		publish()
		local ok, result: any = pcall(function(): any
			if step == "start" then
				backToStart()
				return 1
			elseif step == "find" then
				return find()
			elseif step == "exit" or step > #floor.hops then
				leave()
				return "done"
			end
			return doHop(step)
		end)
		drive = Vector3.zero
		if ok then
			if result == "done" then
				entry.ok = true
				break
			elseif result == "start" then
				entry.tries += 1
			end
			step = if result == "again" then "start" else result
		elseif type(result) ~= "table" then
			error(result, 0)
		elseif result.reason == "lifted" then
			-- Fell back below after the goal counted: the game put us on the next floor.
			entry.ok = true
			table.insert(entry.notes, "missed the way out, the server lifted us")
			break
		else
			result.hop = result.hop or step
			if #entry.fails < 30 and result.reason ~= "probe" then
				table.insert(entry.fails, result)
			end
			if result.reason == "time" then
				break
			elseif result.reason == "hazard" or result.reason == "fell" then
				entry.tries += 1
				step = "start"
			else
				step = "find"
			end
		end
	end
	entry.tries = math.min(entry.tries, TRIES)
	entry.seconds = round(os.clock() - started)
	publish()
	return entry.ok
end

local function run()
	local stop = os.clock() + 60
	while true do -- the plan of this round, not one that is left from the round before
		local value = ReplicatedStorage:FindFirstChild("WT_ClimbPlan")
		plan = if value then HttpService:JSONDecode(value.Value) else nil
		if plan and plan.roundId == ReplicatedStorage.Round:GetAttribute("RoundId") then
			break
		elseif os.clock() > stop then
			error("no plan for this round: run climb_server.luau", 0)
		end
		task.wait(0.2)
	end
	stop = os.clock() + 20
	while true do
		local height = Geometry.floorCFrame(START_FLOOR):PointToObjectSpace(root.Position).Y
		local here = player:GetAttribute("WT_InTower") and player:GetAttribute("WT_Current") == START_FLOOR
		if here and height > -1 and height < 12 then
			break
		elseif os.clock() > stop then
			error(`not on floor {START_FLOOR}: use the hook "tp" first`, 0)
		end
		task.wait(0.1)
	end
	for n = START_FLOOR, END_FLOOR do
		if not climbFloor(n) then
			report.stoppedAt = n
			return
		end
	end
	if END_FLOOR == tower.Floors then
		-- Under the bell. The place is 0 for ghosts, so there is a limit.
		deadline = math.huge
		local bell = Geometry.floorCFrame(tower.Floors + 1).Position
		stop = os.clock() + 12
		while (player:GetAttribute("WT_Place") or 0) == 0 and os.clock() < stop do
			steerTo(bell)
			frame()
		end
		report.place = player:GetAttribute("WT_Place")
	end
end

task.spawn(function()
	-- Where the default controls can be switched off, do it like MoveDebug does.
	local found, controls = pcall(function()
		return (require :: any)((player :: any).PlayerScripts.PlayerModule):GetControls()
	end)
	if found and controls then
		pcall(controls.Disable, controls)
	end
	-- Humanoid:Move is ignored from PreSimulation on.
	local driver = RunService.PreAnimation:Connect(function(dt)
		frames += 1
		slowFrames += if dt > 0.05 then 1 else 0
		humanoid:Move(drive, false)
	end)
	publish()
	local ok, err = pcall(run)
	driver:Disconnect()
	humanoid:Move(Vector3.zero, false)
	if found and controls then
		pcall(controls.Enable, controls)
	end
	report.state = if not ok then "error" elseif report.stoppedAt then "failed" else "done"
	if not ok then
		report.error = tostring(err)
	end
	if log.Parent then
		publish()
	end
end)

return "started: read LocalPlayer.WT_ClimbLog.Value"
