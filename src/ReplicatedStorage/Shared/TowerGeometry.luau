--!strict
-- Where floors and moving parts are. Pure math: the server, the client and the validator share it.
-- `t` is workspace:GetServerTimeNow(). Formulas: docs/CONTRACT.md 5.4.

local Config = require(script.Parent.Config)
local tower = Config.Tower

local SUMMIT = tower.Floors + 1
local TAU = 2 * math.pi

local TowerGeometry = {}

-- Floor-local to world. Even floors are turned by 180 degrees; Floors + 1 is the summit.
function TowerGeometry.floorCFrame(n: number): CFrame
	return CFrame.new(tower.Origin + Vector3.new(0, (n - 1) * tower.FloorHeight, 0))
		* CFrame.Angles(0, ((n - 1) % 2) * math.pi, 0)
end

-- Where a character is placed on floor n.
function TowerGeometry.startCFrame(n: number): CFrame
	local at = tower.StartLocal + Vector3.new(0, tower.SpawnLift, 0)
	return TowerGeometry.floorCFrame(math.clamp(n, 1, SUMMIT)) * CFrame.lookAt(at, Vector3.new(0, at.Y, at.Z))
end

-- The floor a world height belongs to, clamped to 1..summit.
function TowerGeometry.floorIndex(y: number): number
	return math.clamp(math.floor((y - tower.Origin.Y) / tower.FloorHeight) + 1, 1, SUMMIT)
end

-- Share of the current cycle, 0..1. Wrapped first: server time is too large to feed to sin.
function TowerGeometry.cycle(period: number, phase: number, t: number): number
	return (t / period + phase) % 1
end

function TowerGeometry.moverOffset(offset: Vector3, period: number, phase: number, t: number): Vector3
	return offset * (0.5 - 0.5 * math.cos(TAU * TowerGeometry.cycle(period, phase, t)))
end

function TowerGeometry.moverVelocity(offset: Vector3, period: number, phase: number, t: number): Vector3
	return offset * (math.pi / period * math.sin(TAU * TowerGeometry.cycle(period, phase, t)))
end

-- World space, radians per second. Constant over time.
function TowerGeometry.spinnerVelocity(base: CFrame, axis: Vector3, period: number): Vector3
	return base:VectorToWorldSpace(axis.Unit) * (TAU / period)
end

function TowerGeometry.vanishOn(period: number, on: number, phase: number, t: number): boolean
	return TowerGeometry.cycle(period, phase, t) < on
end

-- Seconds until a vanish part disappears; 0 while it is gone, huge when it never goes.
function TowerGeometry.vanishLeft(period: number, on: number, phase: number, t: number): number
	if on >= 1 then
		return math.huge
	end
	return math.max(0, on - TowerGeometry.cycle(period, phase, t)) * period
end

-- `offset` is in world space, `axis` in the space of `base`. Vanish parts stay at `base`
-- (`on` is only in the signature so callers can pass every K_* value; use vanishOn for it).
function TowerGeometry.kineticCFrame(
	kind: string,
	base: CFrame,
	offset: Vector3?,
	axis: Vector3?,
	period: number,
	phase: number,
	_on: number?,
	t: number
): CFrame
	if kind == "mover" and offset then
		return base + TowerGeometry.moverOffset(offset, period, phase, t)
	elseif kind == "spinner" and axis then
		return base * CFrame.fromAxisAngle(axis.Unit, TAU * TowerGeometry.cycle(period, phase, t))
	end
	return base
end

return TowerGeometry
