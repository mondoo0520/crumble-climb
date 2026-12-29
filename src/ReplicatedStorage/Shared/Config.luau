--!strict
-- All tunable numbers live here. Other modules must not hard-code them.

local Config = {}

Config.Move = {
	Speed = 20, -- studs per second (engine default is 16)
	JumpHeight = 7.2,
	Gravity = 196.2,
	DoubleJumpHeight = 6,
	DashDistance = 18,
	DashTime = 0.2,
	DashCooldown = 1.5,
	AirDashes = 1, -- dashes allowed before landing
	WallKickHorizontal = 12, -- distance covered when back at kick height
	WallKickVertical = 7, -- height gained by one kick
	WallReach = 2.2, -- raycast length used to find a wall
	WallKickLock = 0.15, -- seconds that input towards the wall is ignored after a kick
	CoyoteTime = 0.1, -- seconds after walking off an edge in which a jump still counts as a ground jump
	JumpBuffer = 0.1, -- seconds a jump press is remembered before landing
}

Config.Tower = {
	Origin = Vector3.new(0, 0.5, 0), -- top-center of the floor 1 plate
	Floors = 8,
	FloorHeight = 40,
	FloorSize = 48,
	PlateThickness = 2,
	TierByFloor = { 1, 1, 1, 2, 2, 2, 3, 3 },
	FirstFloorTag = "basic", -- floor 1 is always a plain-jump section
	MaxPartsPerFloor = 200,
	StartLocal = Vector3.new(-18, 0, -4), -- StartPad top center, floor-local
	GoalLocal = Vector3.new(18, 30, 18), -- GoalPlatform top center, floor-local (10 below the next floor: head room under its plate)
	GoalPadHeight = 10, -- clear-check box above the goal platform: the whole shaft up to the next floor
	ExitStepLocal = Vector3.new(14, 32.5, 14), -- center of the pillar on the goal platform's inner corner
	ExitStepSize = Vector3.new(4, 5, 4), -- top at y=35: one jump from the goal, one more up through the hole
	HoleLocal = Vector3.new(-18, 0, -18), -- entry hole center, floor-local
	HoleSize = 12,
	UsableHeight = 38, -- underside of the next floor plate
	CharacterHeight = 5, -- feet to head, used for head room checks
	StartSize = Vector3.new(10, 0.4, 10),
	GoalSize = Vector3.new(12, 1, 12),
	HoleClearHeight = 8, -- keep-out above the entry hole
	GoalClearOffset = 1, -- keep-out above the goal starts this far over its top
	SpawnLift = 3, -- characters are placed this far above the start pad
	SummitPadSize = Vector3.new(12, 6, 12), -- stands on the summit plate, at its center
	GateThickness = 1,
	GateGap = 3, -- distance from the plate edge to the gate walls
	CollapseCleanup = 4, -- seconds until fallen parts are destroyed
	CollapseSpread = 14, -- max sideways speed of a falling part
}

Config.Validate = {
	MaxUse = 0.92, -- a hop may use at most this share of max reach
	TierUse = { { 0.50, 0.65 }, { 0.62, 0.78 }, { 0.75, 0.88 } }, -- target share per tier
	Retries = 5,
	FallbackSection = "SteppingStones",
	Headroom = 6, -- free space above a platform
	ChainHorizontal = 6, -- how far apart two linked hops may end and start
	ChainVertical = 1,
	OnSurface = 0.5, -- how far a hop end may be from the surface it names
	BodyRadius = 1, -- half the width of a character
	PathRadius = 1.5, -- free width the generators keep on each side of a hop
	WalkOver = 5, -- longer ways across a platform get their own walk hop (below ChainHorizontal)
}

Config.Round = {
	Intermission = 20,
	Ending = 6,
	MinPlayers = 1,
	FirstCollapse = 70,
	CollapseInterval = 38,
	CollapseWarn = 10,
	FinishSpeedup = 0.9,
	MinInterval = 22,
	CollapseEnabled = true,
	FallMargin = 12, -- root this far below the current floor plate counts as a fall (standing on the goal platform below is about 7)
	FallCheckInterval = 0.2,
}

Config.Reward = {
	FloorBase = 10,
	FloorStep = 2,
	Finish = 100,
	Place = { 50, 30, 20 },
	GhostFactor = 0.5,
}

Config.AntiCheat = {
	MinFloorSeconds = 3,
	HazardHitInterval = 0.5,
}

-- M2: each part keeps its numbers in its own table (owners in CONTRACT section 11).
Config.Sections = {}

Config.Obstacles = {}

Config.Effects = {}

return Config
