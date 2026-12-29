--!strict
-- Studio-only hook: LocalPlayer.WT_MoveDebug:Invoke("state" | "fire" | "measure").
-- "measure" runs scripted moves on the real character and returns distances in studs.

local RunService = game:GetService("RunService")

local TIME_LIMIT = 24 -- seconds for the whole run
local RUN_UP = 0.4
local WALL_GAP = 1.6 -- root center to the first wall
local SHAFT_WIDTH = 9 -- wall to wall in the chain trial
local CHAIN_KICKS = 4
local WALL_IDS = { 9001, 9002 }

export type Api = {
	getRig: () -> any,
	state: () -> any,
	pressJump: () -> string,
	pressDash: () -> string,
	isDashing: () -> boolean,
	lastDash: () -> (Vector3, Vector3),
	seesWall: () -> boolean,
	reset: () -> (),
	setMeasuring: (on: boolean) -> (),
}

local MoveDebug = {}
local busy = false

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

local function getControls(player: Player): any
	local ok, controls = pcall(function()
		local module = (player :: any).PlayerScripts.PlayerModule
		return (require :: any)(module):GetControls()
	end)
	return if ok then controls else nil
end

local function measure(player: Player, api: Api): { [string]: any }
	local errors: { string } = {}
	local results: { [string]: any } = { errors = errors }
	local rig = api.getRig()
	if not rig then
		table.insert(errors, "no character")
		return results
	end
	local humanoid: Humanoid, root: BasePart = rig.humanoid, rig.root
	local deadline = os.clock() + TIME_LIMIT
	local forward = flat(root.CFrame.LookVector).Unit
	local right = forward:Cross(Vector3.yAxis)
	local home = CFrame.lookAlong(root.Position, forward)
	local drive = Vector3.zero
	local walls: { Part } = {}

	local function record(name: string, value: number)
		results[name] = math.round(value * 1000) / 1000
	end
	local function airborne(): boolean
		local state = humanoid:GetState()
		return state == Enum.HumanoidStateType.Freefall or state == Enum.HumanoidStateType.Jumping
	end
	local function frame()
		RunService.PostSimulation:Wait()
		if os.clock() > deadline then
			error("time limit", 0)
		elseif api.getRig() ~= rig then
			error("character was replaced", 0)
		end
	end
	local function hold(seconds: number)
		local stop = os.clock() + seconds
		while os.clock() < stop do
			frame()
		end
	end
	local function waitFor(name: string, seconds: number, test: () -> boolean)
		local stop = os.clock() + seconds
		while not test() do
			if os.clock() > stop then
				error("timed out: " .. name, 0)
			end
			frame()
		end
	end
	local function clearWalls()
		for _, wall in walls do
			wall:Destroy()
		end
		table.clear(walls)
	end
	local function goHome()
		drive = Vector3.zero
		api.reset()
		root.CFrame = home
		root.AssemblyLinearVelocity = Vector3.zero
		root.AssemblyAngularVelocity = Vector3.zero
		hold(0.15)
		waitFor("standing", 2, function()
			return not airborne()
		end)
		hold(0.15)
		api.reset()
	end
	local function trial(name: string, run: () -> ())
		local ok, err = pcall(function()
			goHome()
			run()
		end)
		drive = Vector3.zero
		if not ok then
			table.insert(errors, `{name}: {err}`)
		end
	end

	-- Jumps and returns the takeoff position (last sample on the ground).
	local function takeOff(): Vector3
		local from = root.Position
		api.pressJump()
		local stop = os.clock() + 1
		while not airborne() do
			from = root.Position
			if os.clock() > stop then
				error("did not leave the ground", 0)
			end
			frame()
		end
		return from
	end
	-- Follows the body until it is back down at height `y`. Returns the peak height and that position.
	local function followTo(y: number, atApex: (() -> ())?): (number, Vector3)
		local peak, previous = root.Position.Y, root.Position
		local stop = os.clock() + 3
		local pending = atApex
		while true do
			local position = root.Position
			local falling = root.AssemblyLinearVelocity.Y <= 0
			peak = math.max(peak, position.Y)
			if falling and pending then
				local act = pending
				pending = nil
				act()
			elseif falling and not api.isDashing() and position.Y <= y then
				local drop = previous.Y - position.Y
				local share = if drop > 1e-3 then math.clamp((previous.Y - y) / drop, 0, 1) else 1
				return peak, previous:Lerp(position, share)
			elseif falling and not airborne() and not api.isDashing() then
				return peak, position
			end
			if os.clock() > stop then
				error("did not come down", 0)
			end
			previous = position
			frame()
		end
	end
	local function runningJump(atApex: (() -> ())?): (number, number)
		drive = forward
		hold(RUN_UP)
		local from = takeOff()
		local peak, landing = followTo(from.Y, atApex)
		return peak - from.Y, flat(landing - from).Magnitude
	end
	local function expect(action: string, wanted: string)
		if action ~= wanted then
			error(`expected {wanted}, got {action}`, 0)
		end
	end
	local function addWall(index: number, offset: number)
		local wall = Instance.new("Part")
		wall.Name = "WT_MoveDebugWall"
		wall.Anchored = true
		wall.Size = Vector3.new(1, 40, 10)
		wall.CFrame = home + right * offset + Vector3.yAxis * 15
		wall:SetAttribute("WallId", WALL_IDS[index])
		wall.Parent = workspace
		table.insert(walls, wall)
	end

	local controls = getControls(player)
	if controls then
		pcall(controls.Disable, controls)
	end
	api.setMeasuring(true)
	-- Humanoid:Move is ignored when called from PreSimulation; PreAnimation runs after the default controls.
	local driver = RunService.PreAnimation:Connect(function()
		humanoid:Move(drive, false)
	end)

	trial("speed", function()
		drive = forward
		hold(0.5)
		local from, started = root.Position, os.clock()
		hold(0.6)
		record("speed", flat(root.Position - from).Magnitude / (os.clock() - started))
	end)
	trial("jump", function()
		local apex, distance = runningJump(nil)
		record("jumpApex", apex)
		record("jumpDistance", distance)
	end)
	trial("double", function()
		local apex, distance = runningJump(function()
			expect(api.pressJump(), "double")
		end)
		record("doubleApex", apex)
		record("doubleDistance", distance)
	end)
	trial("dashGround", function()
		expect(api.pressDash(), "dash")
		waitFor("dash end", 1, function()
			return not api.isDashing()
		end)
		local from, to = api.lastDash()
		record("dashGroundDistance", flat(to - from).Magnitude)
	end)
	trial("dashJump", function()
		local _, distance = runningJump(function()
			expect(api.pressDash(), "dash")
		end)
		local from, to = api.lastDash()
		record("dashAirDistance", flat(to - from).Magnitude)
		record("dashAirDrop", from.Y - to.Y)
		record("dashJumpDistance", distance)
	end)
	trial("wallKick", function()
		addWall(1, WALL_GAP + 0.5)
		takeOff()
		waitFor("apex", 1, function()
			return root.AssemblyLinearVelocity.Y <= 0
		end)
		expect(api.pressJump(), "wall")
		local from = root.Position
		local peak, back = followTo(from.Y, nil)
		record("wallKickRise", peak - from.Y)
		record("wallKickDistance", flat(back - from).Magnitude)
	end)
	clearWalls()
	-- Kicks back and forth between two walls; CHAIN_KICKS means every kick connected.
	trial("wallChain", function()
		addWall(1, WALL_GAP + 0.5)
		addWall(2, WALL_GAP - SHAFT_WIDTH - 0.5)
		takeOff()
		waitFor("apex", 1, function()
			return root.AssemblyLinearVelocity.Y <= 0
		end)
		local kicks = 0
		local stop = os.clock() + 3
		while kicks < CHAIN_KICKS and airborne() and os.clock() < stop do
			if api.seesWall() and api.pressJump() == "wall" then
				kicks += 1
			end
			frame()
		end
		record("wallChainKicks", kicks)
	end)

	clearWalls()
	driver:Disconnect()
	api.setMeasuring(false)
	if controls then
		pcall(controls.Enable, controls)
	end
	if api.getRig() == rig then
		api.reset()
		humanoid:Move(Vector3.zero, false)
		root.CFrame = home
		root.AssemblyLinearVelocity = Vector3.zero
	end
	return results
end

function MoveDebug.install(player: Player, api: Api)
	local hook = Instance.new("BindableFunction")
	hook.Name = "WT_MoveDebug"
	hook.OnInvoke = function(op: string, what: string?): any
		if op == "state" then
			return api.state()
		elseif op == "fire" then
			if what == "Jump" then
				return api.pressJump()
			elseif what == "Dash" then
				return api.pressDash()
			end
			return "unknown input"
		elseif op == "measure" then
			if busy then
				return { errors = { "already measuring" } }
			elseif not api.state().enabled then
				return { errors = { "movement is disabled" } }
			end
			busy = true
			local ok, results = pcall(measure, player, api)
			busy = false
			return if ok then results else { errors = { tostring(results) } }
		end
		return "unknown op"
	end
	hook.Parent = player
end

return MoveDebug
