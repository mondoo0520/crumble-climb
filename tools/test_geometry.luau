--!strict
-- Lune test for Shared.TowerGeometry. Run from the project root: lune run tools/test_geometry.luau
-- Has its own loader because tools/harness.luau does not provide CFrame.

local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local roblox = require("@lune/roblox") :: any
local harness = require("./harness")

local CFrame, Vector3 = roblox.CFrame, roblox.Vector3
local Config = harness.load("ReplicatedStorage/Shared/Config")
local chunk = luau.load(fs.readFile("src/ReplicatedStorage/Shared/TowerGeometry.luau"), {
	debugName = "TowerGeometry",
	injectGlobals = false,
	environment = {
		script = { Parent = { Config = "Config" } },
		require = function()
			return Config
		end,
		CFrame = CFrame,
		Vector3 = Vector3,
		math = math,
	},
})
local G = (chunk :: any)()

local passed, failed = 0, 0
local function check(name: string, ok: boolean)
	if ok then
		passed += 1
	else
		failed += 1
		print("FAIL " .. name)
	end
end
local function near(a: any, b: any, tolerance: number): boolean
	return (a - b).Magnitude <= tolerance
end
local function sameCFrame(a: any, b: any): boolean
	return near(a.Position, b.Position, 1e-3)
		and near(a.LookVector, b.LookVector, 1e-3)
		and near(a.UpVector, b.UpVector, 1e-3)
end

-- Start places: literal values, worked out by hand from the old service formula.
for n = 1, 9 do
	local sign = if n % 2 == 1 then 1 else -1
	local want = Vector3.new(-18 * sign, 0.5 + (n - 1) * 40 + 3, -4 * sign)
	local at = G.startCFrame(n)
	check(`start {n} position`, near(at.Position, want, 1e-3))
	check(`start {n} look`, near(at.LookVector, Vector3.new(sign, 0, 0), 1e-3))
	check(`floor {n}`, near(G.floorCFrame(n).Position, Vector3.new(0, 0.5 + (n - 1) * 40, 0), 1e-3))
	check(`floor index {n}`, G.floorIndex(want.Y) == n)
end
check("start clamps low", sameCFrame(G.startCFrame(0), G.startCFrame(1)))
check("start clamps high", sameCFrame(G.startCFrame(50), G.startCFrame(9)))

-- Mover.
local base = CFrame.new(5, 50, -3) * CFrame.Angles(0, 0.7, 0)
local offset = Vector3.new(10, 2, -4)
for _, case in { { 0, 0 }, { 0.25, 0.5 }, { 0.5, 1 }, { 0.75, 0.5 }, { 1, 0 } } do
	local at = G.kineticCFrame("mover", base, offset, nil, 4, 0, nil, case[1] * 4)
	check(`mover at {case[1]}`, near(at.Position, base.Position + offset * case[2], 1e-3))
	check(`mover keeps its turn at {case[1]}`, near(at.LookVector, base.LookVector, 1e-3))
end
check("mover phase", near(G.moverOffset(offset, 4, 0.5, 0), offset, 1e-3))

-- Spinner around Y: a quarter turn takes +X to -Z.
local axis = Vector3.new(0, 2, 0) -- not unit on purpose
local plain = CFrame.new(1, 2, 3)
local arms = { [0] = { 1, 0 }, [0.25] = { 0, -1 }, [0.5] = { -1, 0 }, [1] = { 1, 0 } }
for share, arm in arms do
	local at = G.kineticCFrame("spinner", plain, nil, axis, 6, 0, nil, share * 6)
	check(`spinner at {share}`, near(at.RightVector, Vector3.new(arm[1], 0, arm[2]), 1e-3))
	check(`spinner stays at {share}`, near(at.Position, plain.Position, 1e-3))
end

-- Vanish.
check("vanish at 0", G.vanishOn(4, 0.6, 0, 0))
check("vanish at quarter", G.vanishOn(4, 0.6, 0, 1))
check("vanish at half", G.vanishOn(4, 0.6, 0, 2))
check("vanish gone at three quarters", not G.vanishOn(4, 0.6, 0, 3))
check("vanish at full", G.vanishOn(4, 0.6, 0, 4))
check("vanish edge is gone", not G.vanishOn(4, 0.5, 0, 2))
check("vanish left", math.abs(G.vanishLeft(4, 0.5, 0, 1.5) - 0.5) < 1e-9)
check("vanish left when gone", G.vanishLeft(4, 0.5, 0, 3) == 0)
check("vanish never goes", G.vanishLeft(4, 1, 0, 3) == math.huge)
check("vanish does not move", sameCFrame(G.kineticCFrame("vanish", base, nil, nil, 4, 0, 0.5, 1), base))

-- Velocities against numeric derivatives. The step is large because Vector3 holds 32-bit floats.
local STEP = 0.01
for i = 0, 7 do
	local t = i * 0.5 + 0.13
	local p0 = G.moverOffset(offset, 4, 0.2, t - STEP)
	local p1 = G.moverOffset(offset, 4, 0.2, t + STEP)
	check(`mover velocity {i}`, near((p1 - p0) / (2 * STEP), G.moverVelocity(offset, 4, 0.2, t), 0.01))

	local tilted = Vector3.new(1, 2, 0.5)
	local arm = Vector3.new(3, 0, 1)
	local c0 = G.kineticCFrame("spinner", base, nil, tilted, 5, 0.1, nil, t - STEP)
	local c1 = G.kineticCFrame("spinner", base, nil, tilted, 5, 0.1, nil, t + STEP)
	local center = G.kineticCFrame("spinner", base, nil, tilted, 5, 0.1, nil, t)
	local numeric = (c1 * arm - c0 * arm) / (2 * STEP)
	local omega = G.spinnerVelocity(base, tilted, 5)
	check(`spinner velocity {i}`, near(numeric, omega:Cross(center * arm - center.Position), 0.02))
end

-- Real server times are about 1.8e9 seconds: the cycle must still be exact there.
local late = 1.8e9
check("large time", near(G.moverOffset(offset, 4, 0, late + 1), offset * 0.5, 1e-3))

print(`{passed} passed, {failed} failed`)
if failed > 0 then
	process.exit(1)
end
