--!strict
-- Tests for Shared.Abilities. Run from the project folder: lune run tools/test_abilities.luau

local process = require("@lune/process")
local harness = require("./harness")

local Config = harness.load("ReplicatedStorage/Shared/Config")
local Abilities = harness.load("ReplicatedStorage/Shared/Abilities")
local Reach = harness.load("ReplicatedStorage/Shared/Reach")
local move = Config.Move

local passed, total = 0, 0
local function check(ok: boolean, name: string)
	total += 1
	if ok then
		passed += 1
	else
		print("FAIL " .. name)
	end
end
local function near(value: number, expected: number, slack: number, name: string)
	check(math.abs(value - expected) <= slack, `{name}: got {value}, expected {expected}`)
end

-- Speeds must produce the heights and distances in Config.
local g = move.Gravity
near(Abilities.groundJumpVelocity(move) ^ 2 / (2 * g), move.JumpHeight, 1e-6, "ground jump height")
near(Abilities.doubleJumpVelocity(move) ^ 2 / (2 * g), move.DoubleJumpHeight, 1e-6, "double jump height")
near(Abilities.dashSpeed(move) * move.DashTime, move.DashDistance, 1e-6, "dash distance")
local h, v = Abilities.wallKickVelocity(move)
near(v ^ 2 / (2 * g), move.WallKickVertical, 1e-6, "kick height")
near(h * 2 * v / g, move.WallKickHorizontal, 1e-6, "kick distance")
near(h * 2 * v / g, Reach.maxDistance("wall", 0, move), 1e-6, "kick distance agrees with Reach")

-- Jump choice: airborne, coyote, wall, used
local choose = Abilities.chooseJump
check(choose(false, false, true, false) == "ground", "ground wins over a wall")
check(choose(true, true, true, false) == "coyote", "coyote is still a ground jump")
check(choose(true, false, true, false) == "wall", "wall before double")
check(choose(true, false, true, true) == "wall", "wall with double spent")
check(choose(true, false, false, false) == "double", "double")
check(choose(true, false, false, true) == "buffer", "nothing left: buffer")

-- Dash rules
local can = Abilities.canDash
check(can(10, 10, false, 0, move), "ready on time")
check(not can(9.99, 10, false, 0, move), "cooldown blocks")
check(can(10, 0, true, move.AirDashes - 1, move), "air dash allowed")
check(not can(10, 0, true, move.AirDashes, move), "air dashes spent")
check(can(10, 0, false, move.AirDashes, move), "ground dash ignores the air count")

-- Same distance at any frame rate
for _, fps in { 20, 30, 45, 60, 75, 144, 240 } do
	local dt, elapsed, distance, steps = 1 / fps, 0, 0, 0
	while steps < 1000 do
		local speed = Abilities.dashStepSpeed(elapsed, dt, move)
		if speed == 0 then
			break
		end
		distance += speed * dt
		elapsed += dt
		steps += 1
	end
	near(distance, move.DashDistance, 0.02, `dash distance at {fps} fps`)
end
check(Abilities.dashStepSpeed(0, 0, move) == 0, "zero dt is safe")

print(`{passed}/{total} passed`)
if passed < total then
	process.exit(1)
end
