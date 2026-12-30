--!strict
-- Runs double jump, dash and wall kick on the local character only.
-- Rules and speeds come from Shared.Abilities; this file reads input and drives physics.

local PhysicsService = game:GetService("PhysicsService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Abilities = require(Shared:WaitForChild("Abilities"))
local Config = require(Shared:WaitForChild("Config"))
local Signal = require(Shared:WaitForChild("Signal"))
local DashButton = require(script:WaitForChild("DashButton"))
local move = Config.Move

local WALL_NORMAL_MAX_Y = 0.2 -- TODO(Config): steepest tilt that still counts as a wall
local WALL_RAYS = 16 -- TODO(Config): directions checked around the character
local FEET_LIFT = 0.2 -- TODO(Config): the lower wall check is this far above the soles
local DASH_ACCEL = 10000 -- TODO(Config): studs/s^2 the dash may use to hold its velocity
local KICK_ACCEL = 1000 -- TODO(Config): same for the wall kick; low, so it cannot pin you to a wall
local KICK_RELEASE_DOT = -0.1 -- TODO(Config): input this far towards the wall ends the carried speed
local KICK_BLOCKED_SHARE = 0.5 -- TODO(Config): below this share of kick speed something is in the way
local CONTEXT_PRIORITY = 2000 -- above the default controls; does not sink, so they still work
local CHARACTER_TIMEOUT = 10
local PLAYER_GROUP = "Players"

export type FiredName = "DoubleJump" | "Dash" | "DashEnd" | "WallKick" | "Land" | "Denied"
export type DenyReason = "cooldown" | "air" | "disabled"
-- ability: only with "Denied", which ability said no.
export type FiredInfo = { position: Vector3, direction: Vector3, reason: DenyReason?, ability: ("jump" | "dash")? }
export type Rig = {
	character: Model,
	humanoid: Humanoid,
	root: BasePart,
	drive: LinearVelocity,
	attachment: Attachment,
	connections: { RBXScriptConnection },
}

local player = Players.LocalPlayer
local fired: Signal.Signal<FiredName, FiredInfo> = Signal.new()

local Movement = { Fired = fired }

local rig: Rig? = nil
local enabled = true -- wanted and not held
local wanted = true
local held = false -- the travel screen is up: no walking either
local measuring = false

local wasAirborne = false
local airJumpUsed = false
local airDashesUsed = 0
local lastWallId: number? = nil
local coyoteUntil = 0
local jumpWantedUntil = 0
local jumpWantedInAir = false

local dashing = false
local dashElapsed = 0
local dashDirection = Vector3.zero
local dashReady = 0
local dashFrom = Vector3.zero
local dashTo = Vector3.zero
local jumpQueued = false

local kicking = false
local kickNormal = Vector3.zero
local kickSpeed = 0
local kickLockUntil = 0

local wallParams = RaycastParams.new()
wallParams.FilterType = Enum.RaycastFilterType.Exclude
wallParams.RespectCanCollide = true
local rayDirections: { Vector3 } = {}
for i = 0, WALL_RAYS - 1 do
	local angle = i * 2 * math.pi / WALL_RAYS
	table.insert(rayDirections, Vector3.new(math.cos(angle), 0, math.sin(angle)) * move.WallReach)
end

local function flatten(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

local function isAirborne(r: Rig): boolean
	local state = r.humanoid:GetState()
	return state == Enum.HumanoidStateType.Freefall or state == Enum.HumanoidStateType.Jumping
end

local function canAct(r: Rig): boolean
	local state = r.humanoid:GetState()
	return r.humanoid.Health > 0
		and not r.root.Anchored
		and state ~= Enum.HumanoidStateType.Seated
		and state ~= Enum.HumanoidStateType.Dead
end

local function deny(r: Rig, ability: "jump" | "dash", reason: DenyReason)
	fired:Fire("Denied", {
		position = r.root.Position,
		direction = r.root.CFrame.LookVector,
		reason = reason,
		ability = ability,
	})
end

-- nil when a dash may start now.
local function dashBlock(r: Rig): DenyReason?
	if not enabled then
		return "disabled"
	end
	local airborne = isAirborne(r)
	if not dashing and Abilities.canDash(os.clock(), dashReady, airborne, airDashesUsed, move) then
		return nil
	end
	return if airborne and airDashesUsed >= move.AirDashes then "air" else "cooldown"
end

-- Nearest kickable wall around the character, skipping the one kicked last. Checked at the middle of the
-- body and at the feet: at the top of a jump the middle is often above a short wall already.
local function findWall(r: Rig): (Vector3?, number?)
	local center = r.root.Position
	local feet = center - Vector3.yAxis * (r.humanoid.HipHeight + r.root.Size.Y / 2 - FEET_LIFT)
	local bestDistance, bestNormal, bestId = math.huge, nil :: Vector3?, nil :: number?
	for _, origin in { center, feet } do
		for _, direction in rayDirections do
			local hit = workspace:Raycast(origin, direction, wallParams)
			if hit and hit.Distance < bestDistance and math.abs(hit.Normal.Y) < WALL_NORMAL_MAX_Y then
				local id = hit.Instance:GetAttribute("WallId")
				if type(id) == "number" and id ~= lastWallId then
					bestDistance, bestNormal, bestId = hit.Distance, flatten(hit.Normal).Unit, id
				end
			end
		end
	end
	return bestNormal, bestId
end

local function endKick()
	if kicking then
		kicking = false
		if rig then
			rig.drive.Enabled = false
		end
	end
end

local function startKick(r: Rig, normal: Vector3, id: number)
	local horizontal, vertical = Abilities.wallKickVelocity(move)
	lastWallId = id
	kicking = true
	kickNormal = normal
	kickSpeed = horizontal
	kickLockUntil = os.clock() + move.WallKickLock
	r.root.AssemblyLinearVelocity = normal * horizontal + Vector3.yAxis * vertical
	-- Holds only the speed along the wall normal: gravity and sideways steering stay free.
	r.drive.VelocityConstraintMode = Enum.VelocityConstraintMode.Line
	r.drive.LineDirection = normal
	r.drive.LineVelocity = horizontal
	r.drive.MaxForce = r.root.AssemblyMass * KICK_ACCEL
	r.drive.Enabled = true
	fired:Fire("WallKick", { position = r.root.Position, direction = normal })
end

-- Returns what the press did (used by the debug hook).
local function pressJump(): string
	local r = rig
	if not r or not canAct(r) then
		return "ignored"
	end
	local airborne = isAirborne(r)
	if not enabled then
		if airborne then
			deny(r, "jump", "disabled")
		end
		return "disabled" -- the default ground jump still works
	end
	if dashing then
		jumpQueued = true -- handled when the dash ends
		return "queued"
	end
	local now = os.clock()
	local normal: Vector3?, id: number? = nil, nil
	if airborne then
		normal, id = findWall(r)
	end
	local action = Abilities.chooseJump(airborne, now <= coyoteUntil, normal ~= nil, airJumpUsed)
	if action == "wall" and normal and id then
		startKick(r, normal, id)
	elseif action == "double" or action == "coyote" then
		endKick()
		local velocity = r.root.AssemblyLinearVelocity
		if action == "double" then
			airJumpUsed = true
			r.root.AssemblyLinearVelocity = Vector3.new(velocity.X, Abilities.doubleJumpVelocity(move), velocity.Z)
			fired:Fire("DoubleJump", { position = r.root.Position, direction = Vector3.yAxis })
		else
			coyoteUntil = 0
			r.root.AssemblyLinearVelocity = Vector3.new(velocity.X, Abilities.groundJumpVelocity(move), velocity.Z)
		end
	else
		jumpWantedUntil = now + move.JumpBuffer -- jumps as soon as the feet are down
		jumpWantedInAir = airborne
	end
	return action
end

local function endDash(cancelled: boolean)
	if not dashing then
		return
	end
	dashing = false
	local queued = jumpQueued
	jumpQueued = false
	local r = rig
	if not r then
		return
	end
	dashTo = r.root.Position
	r.drive.Enabled = false
	r.humanoid:SetStateEnabled(Enum.HumanoidStateType.Jumping, true)
	r.root.AssemblyLinearVelocity = dashDirection * math.max(move.Speed, r.humanoid.WalkSpeed)
	fired:Fire("DashEnd", { position = dashTo, direction = dashDirection })
	if queued and not cancelled then
		pressJump()
	end
end

local function pressDash(): string
	local r = rig
	if not r or not canAct(r) then
		return "ignored"
	end
	local block = dashBlock(r)
	if block then
		deny(r, "dash", block)
		return block
	end
	local direction = flatten(r.humanoid.MoveDirection)
	if direction.Magnitude < 0.05 then
		direction = flatten(r.root.CFrame.LookVector)
	end
	if direction.Magnitude < 0.05 then
		return "ignored"
	end
	endKick()
	if isAirborne(r) then
		airDashesUsed += 1
	end
	dashing = true
	dashElapsed = 0
	dashDirection = direction.Unit
	dashReady = os.clock() + move.DashCooldown
	dashFrom = r.root.Position
	-- A ground jump started now would be eaten by the dash, so hold it until the end.
	r.humanoid:SetStateEnabled(Enum.HumanoidStateType.Jumping, false)
	r.drive.VelocityConstraintMode = Enum.VelocityConstraintMode.Vector
	r.drive.VectorVelocity = dashDirection * Abilities.dashSpeed(move)
	r.drive.MaxForce = r.root.AssemblyMass * DASH_ACCEL
	r.drive.Enabled = true
	DashButton.cooldown(move.DashCooldown)
	fired:Fire("Dash", { position = dashFrom, direction = dashDirection })
	return "dash"
end

local function resetCharges()
	airJumpUsed = false
	airDashesUsed = 0
	lastWallId = nil
	coyoteUntil = 0
end

local function onState(r: Rig, new: Enum.HumanoidStateType)
	local airborne = new == Enum.HumanoidStateType.Freefall or new == Enum.HumanoidStateType.Jumping
	if new == Enum.HumanoidStateType.Jumping then
		coyoteUntil = 0
		jumpWantedUntil = 0
	elseif airborne and not wasAirborne then
		coyoteUntil = os.clock() + move.CoyoteTime -- left the ground without jumping
	elseif wasAirborne and not airborne then
		endKick()
		resetCharges()
		if new == Enum.HumanoidStateType.Landed or new == Enum.HumanoidStateType.Running then
			fired:Fire("Land", { position = r.root.Position, direction = Vector3.yAxis })
		end
	end
	wasAirborne = airborne
end

-- Before each physics step. Velocities and state changes written here take effect. Humanoid inputs
-- (Humanoid.Jump, Humanoid:Move) do not: measured in play, the engine ignores them from PreSimulation on.
local function step(r: Rig, dt: number)
	local now = os.clock()
	if dashing then
		local speed = Abilities.dashStepSpeed(dashElapsed, dt, move)
		if speed <= 0 then
			endDash(false)
		else
			dashElapsed += dt
			local velocity = dashDirection * speed
			r.drive.VectorVelocity = velocity
			r.root.AssemblyLinearVelocity = velocity
		end
	elseif kicking then
		if r.root.AssemblyLinearVelocity:Dot(kickNormal) < kickSpeed * KICK_BLOCKED_SHARE then
			endKick()
		elseif now >= kickLockUntil and r.humanoid.MoveDirection:Dot(kickNormal) < KICK_RELEASE_DOT then
			endKick()
		end
	end
	if jumpWantedUntil > 0 and not dashing then
		if now > jumpWantedUntil then
			jumpWantedUntil = 0
			if jumpWantedInAir then
				deny(r, "jump", "air") -- only now is it certain the press was not an early ground jump
			end
		elseif not isAirborne(r) then
			r.humanoid:ChangeState(Enum.HumanoidStateType.Jumping)
		end
	end
	local block = dashBlock(r)
	DashButton.setState(if block == "air" then "air" elseif block == "cooldown" then "cooling" else "ready")
end

local function cancelAll()
	endDash(true)
	endKick()
	jumpWantedUntil = 0
end

local function holdStill(humanoid: Humanoid)
	if humanoid.WalkSpeed ~= 0 then
		humanoid.WalkSpeed = 0
	end
end

local function dropRig()
	local r = rig
	if not r then
		return
	end
	cancelAll()
	rig = nil
	for _, connection in r.connections do
		connection:Disconnect()
	end
	r.drive:Destroy()
	r.attachment:Destroy()
end

local function bindCharacter(character: Model)
	dropRig()
	local humanoid = character:WaitForChild("Humanoid", CHARACTER_TIMEOUT)
	local root = character:WaitForChild("HumanoidRootPart", CHARACTER_TIMEOUT)
	if player.Character ~= character or (rig and rig.character == character) then
		return -- replaced or already bound while waiting
	end
	if not humanoid or not humanoid:IsA("Humanoid") or not root or not root:IsA("BasePart") then
		warn("[Movement] character has no Humanoid or root part")
		return
	end

	local attachment = Instance.new("Attachment")
	attachment.Name = "MoveDriveAttachment"
	attachment.Parent = root
	local drive = Instance.new("LinearVelocity")
	drive.Name = "MoveDrive"
	drive.Attachment0 = attachment
	drive.RelativeTo = Enum.ActuatorRelativeTo.World
	drive.Enabled = false
	drive.Parent = root

	wallParams.FilterDescendantsInstances = { character }
	-- Other players do not collide with us, so they must not hide a wall either.
	local ok, registered = pcall(function(): boolean
		return PhysicsService:IsCollisionGroupRegistered(PLAYER_GROUP)
	end)
	if ok and registered then
		wallParams.CollisionGroup = PLAYER_GROUP
	end

	-- Hitting a wall at dash speed must not trip the character.
	humanoid:SetStateEnabled(Enum.HumanoidStateType.FallingDown, false)
	humanoid:SetStateEnabled(Enum.HumanoidStateType.Ragdoll, false)

	local new: Rig = {
		character = character,
		humanoid = humanoid,
		root = root,
		drive = drive,
		attachment = attachment,
		connections = {},
	}
	rig = new
	resetCharges()
	wasAirborne = isAirborne(new)
	table.insert(new.connections, humanoid.StateChanged:Connect(function(_, state)
		onState(new, state)
	end))
	table.insert(new.connections, humanoid.Died:Connect(cancelAll))
	table.insert(new.connections, humanoid:GetPropertyChangedSignal("WalkSpeed"):Connect(function()
		if held then
			holdStill(humanoid) -- the server just changed the speed
		end
	end))
	if held then
		holdStill(humanoid)
	end
	table.insert(new.connections, RunService.PreSimulation:Connect(function(dt)
		step(new, dt)
	end))
end

local function addBinding(action: InputAction, name: string, keyCode: Enum.KeyCode?): InputBinding
	local binding = Instance.new("InputBinding")
	binding.Name = name
	if keyCode then
		binding.KeyCode = keyCode
	end
	binding.Parent = action
	return binding
end

local function addAction(context: InputContext, name: string, press: () -> string): InputAction
	local action = Instance.new("InputAction")
	action.Name = name
	action.Type = Enum.InputActionType.Bool
	action.Parent = context
	-- Pressed fires only on up -> down, so holding never repeats.
	action.Pressed:Connect(function()
		if not measuring and not UserInputService:GetFocusedTextBox() then
			press()
		end
	end)
	return action
end

local function refreshButton()
	DashButton.setVisible(enabled and UserInputService.PreferredInput == Enum.PreferredInput.Touch)
end

function Movement.dashReadyAt(): number
	return dashReady
end

-- False while cooling down, dashing, disabled, or when the air dash is used up.
function Movement.canDash(): boolean
	local r = rig
	return r ~= nil and canAct(r) and dashBlock(r) == nil
end

-- False on the ground, disabled, or when the air jump is used up.
function Movement.canAirJump(): boolean
	local r = rig
	return r ~= nil and enabled and canAct(r) and isAirborne(r) and not airJumpUsed
end

local function refreshEnabled()
	enabled = wanted and not held
	if not enabled then
		cancelAll()
	end
	refreshButton()
end

function Movement.setEnabled(on: boolean)
	wanted = on
	refreshEnabled()
end

-- Stops walking and moves while a screen covers the game. Whoever turns it on must turn it off.
-- The character stands still on this client only; the speed of the server is in WT_Speed.
function Movement.hold(on: boolean)
	if held == on then
		return
	end
	held = on
	refreshEnabled()
	if not rig then
		return
	end
	if on then
		holdStill(rig.humanoid)
	else
		local speed = player:GetAttribute("WT_Speed")
		rig.humanoid.WalkSpeed = if type(speed) == "number" then speed else move.Speed
	end
end

function Movement.init()
	-- Stays enabled even when movement is off, so a press can still answer with "Denied".
	local context = Instance.new("InputContext")
	context.Name = "MovementInput"
	context.Priority = CONTEXT_PRIORITY
	context.Sink = false

	local jump = addAction(context, "AirJump", pressJump)
	addBinding(jump, "Keyboard", Enum.KeyCode.Space)
	addBinding(jump, "Gamepad", Enum.KeyCode.ButtonA)
	local jumpTouch = addBinding(jump, "Touch")

	local dash = addAction(context, "Dash", pressDash)
	addBinding(dash, "Keyboard", Enum.KeyCode.LeftShift)
	addBinding(dash, "Gamepad", Enum.KeyCode.ButtonX)
	local dashTouch = addBinding(dash, "Touch")
	context.Parent = player

	local playerGui = player:WaitForChild("PlayerGui") :: PlayerGui
	dashTouch.UIButton = DashButton.create(playerGui)

	-- The default touch controls create their jump button late, and may create it again.
	local function tryJumpButton(instance: Instance)
		if instance.Name == "JumpButton" and instance:IsA("GuiButton") and instance:FindFirstAncestor("TouchGui") then
			jumpTouch.UIButton = instance
			DashButton.placeAbove(instance)
		end
	end
	playerGui.DescendantAdded:Connect(tryJumpButton)
	for _, descendant in playerGui:GetDescendants() do
		tryJumpButton(descendant)
	end

	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(refreshButton)
	refreshButton()
end

function Movement.start()
	player.CharacterAdded:Connect(bindCharacter)
	player.CharacterRemoving:Connect(function(character)
		if rig and rig.character == character then
			dropRig()
		end
	end)
	if player.Character then
		task.spawn(bindCharacter, player.Character)
	end

	if RunService:IsStudio() then
		local MoveDebug = require(script:WaitForChild("MoveDebug"))
		MoveDebug.install(player, {
			getRig = function(): any
				return rig
			end,
			state = function()
				local r = rig
				return {
					grounded = r ~= nil and not isAirborne(r),
					airJumpUsed = airJumpUsed,
					airDashesUsed = airDashesUsed,
					dashReadyIn = math.max(0, dashReady - os.clock()),
					lastWallId = lastWallId or 0,
					enabled = enabled,
					canDash = Movement.canDash(),
					canAirJump = Movement.canAirJump(),
				}
			end,
			pressJump = pressJump,
			pressDash = pressDash,
			isDashing = function(): boolean
				return dashing
			end,
			lastDash = function(): (Vector3, Vector3)
				return dashFrom, dashTo
			end,
			seesWall = function(): boolean
				local r = rig
				if not r then
					return false
				end
				local normal = findWall(r)
				return normal ~= nil
			end,
			reset = function()
				cancelAll()
				resetCharges()
				dashReady = 0
			end,
			setMeasuring = function(on: boolean)
				measuring = on
			end,
		})
	end
end

return Movement
