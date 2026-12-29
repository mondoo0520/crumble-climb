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
	MaxElements = 40, -- per layout: one tower stays near 400 parts
	MinWindow = { 1.5, 1.1, 0.8 }, -- seconds per tier in which a timed hop can be started
	MaxRestless = 2, -- landings in a row without a spot where a player can wait
	Reaction = 0.25, -- seconds a player needs after landing before the next move
	MinStay = 0.3, -- after that, the next move must stay possible for this long
	HazardMargin = 0.4, -- extra room around a body when it passes a hazard
	TimeStep = 0.05, -- seconds between samples of a cycle
	PathStep = 1.5, -- studs between hazard checks along a hop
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
-- Lists of three are per tier; { min, max } pairs are random ranges. Sizes in studs, times in seconds.
-- Every layout is a mix of special steps and plain jumps (Path.mix) along a route (Path.route).
Config.Sections = {
	FirstWidth = 8, -- the first platform after the start pad is at least this wide on every tier
	RequiredTags = { "double", "dash", "wall" }, -- every tower has at least one section of each
	MixedFromFloor = 5, -- "mixed" sections only from this floor up

	SpinBars = {
		Size = { { 8, 9 }, { 5.5, 7 }, { 4.5, 5.5 } },
		Lead = 1, -- plain jumps before the first special step
		Tail = 2, -- plain jumps at the end
		JumpRise = 3.2, -- average height of the plain jumps
		JumpJitter = 0.15,
		SpiralRadius = { 13, 17 },
		Turns = 1, -- extra full turns of the spiral
		Lanes = { 3, 4 },
		LaneReach = 16,
		Count = { 2, 3, 3 }, -- discs with a bar
		Rise = { 2.6, 3.4 },
		DiscSize = { 9.5, 9, 8.5 }, -- wide enough to stand clear of the bar while it passes
		Period = { 9, 7.5, 6.5 }, -- one full turn; the bar passes each spot twice
		BarThickness = 0.8,
		BarLift = 1, -- gap under the bar; its top stays far below a plain jump
		BarOver = 1, -- how much longer than the disc the bar is
		CrossStep = 2.5, -- shorter ways across the disc are walked, longer ones are jumped
	},
	VanishPads = {
		Size = { { 8, 9 }, { 5.5, 7 }, { 4.5, 5.5 } },
		Lead = 1,
		Tail = 2,
		JumpRise = 3.2,
		JumpJitter = 0.15,
		SpiralRadius = { 14, 18 },
		Turns = 1,
		Lanes = { 3, 4 },
		LaneReach = 17,
		Groups = { { 1, 1, 1 }, { 1, 2, 1 }, { 2, 2 } }, -- vanishing pads in a row
		Rise = { 2.6, 3.3 },
		Period = { 6, 5, 4.2 },
		On = { 0.62, 0.6, 0.58 }, -- share of the period in which a pad is there
		Follow = 0.7, -- in a row, the next pad comes this many seconds later
	},
	MovingPads = {
		Size = { { 8, 9 }, { 5.5, 7 }, { 4.5, 5.5 } },
		Lead = 1,
		Tail = 2,
		JumpRise = 3.2,
		JumpJitter = 0.15,
		SpiralRadius = { 13, 17 },
		Turns = 1,
		Lanes = { 3, 4 },
		LaneReach = 16,
		Count = { 2, 3, 3 },
		Rise = { 2.4, 3.2 },
		Travel = { { 5, 6 }, { 6, 8 }, { 8, 10 } }, -- how far a pad slides
		Period = { 7, 6, 5 },
	},
	SweepBridge = {
		Size = { { 8, 9 }, { 5.5, 7 }, { 4.5, 5.5 } },
		Lead = 1,
		Tail = 2,
		JumpRise = 3.3,
		JumpJitter = 0.15,
		SpiralRadius = { 14, 18 },
		Turns = 1,
		Lanes = { 2, 3 },
		LaneReach = 17,
		Count = { 1, 2, 2 }, -- bridges
		Rise = { 2.6, 3.4 },
		Width = { 8, 6, 4.5 },
		Bars = { 2, 2, 3 }, -- per bridge
		Margin = 1.5, -- bridge before the first and after the last bar
		Pocket = 5, -- safe bridge between two bars
		BarLength = 2, -- along the bridge
		BarThickness = 1,
		BarHeight = 4,
		BarLift = 0.5,
		BarOver = 2.5, -- a bar ends its swing this far outside the bridge
		Period = { 6, 4.8, 3.8 }, -- there and back
	},
	LongGap = {
		Size = { { 8, 9 }, { 6, 7 }, { 4.5, 5.5 } },
		Lead = 2,
		LeadRise = { 3.8, 4.5 }, -- height of the lead jumps
		Tail = 2,
		JumpRise = 3.3,
		JumpJitter = 0.15,
		SpiralRadius = { 15, 18 },
		Turns = 1,
		Lanes = { 3, 4 },
		LaneReach = 17,
		Count = { 2, 3, 3 }, -- long gaps
		Rise = { 1.5, 3.5 },
	},
	ClosingDoors = {
		Size = { { 8, 9 }, { 6, 7 }, { 5, 5.5 } },
		Lead = 2,
		LeadRise = { 3.8, 4.5 },
		Tail = 1,
		JumpRise = 3.5,
		JumpJitter = 0.12,
		SpiralRadius = { 16, 19 },
		Turns = 1,
		Lanes = { 3, 5 },
		LaneReach = 18,
		Count = { 2, 2, 3 }, -- doorways
		DoorOver = 1, -- a closed door is this much wider than the platforms, on each side
		DoorHeight = 8,
		DoorThickness = 1,
		SlideTravel = 3.5, -- how far each half of a sliding door opens
		LiftTravel = 8, -- how far a lifting door rises
		Period = { 6.5, 5, 4 },
	},
	LaserLane = {
		Size = { { 8, 9 }, { 6, 7 }, { 5, 5.5 } },
		Lead = 2,
		LeadRise = { 3.8, 4.5 },
		Tail = 1,
		JumpRise = 3.5,
		JumpJitter = 0.12,
		SpiralRadius = { 16, 19 },
		Turns = 1,
		Lanes = { 3, 5 },
		LaneReach = 18,
		Count = { 2, 2, 3 }, -- gaps with beams
		Gates = { 1, 2, 2 }, -- rows of beams per gap
		GateSpacing = 2.5, -- between two rows
		GateLag = 0.1, -- the second row runs this share of the period later
		BeamHeights = { 1.2, 3.2, 5.2 },
		BeamThickness = 0.6,
		BeamOver = 1.5, -- a beam is this much wider than the platforms, on each side
		Period = { 5, 4, 3.2 },
		On = { 0.5, 0.5, 0.5 }, -- share of the period in which a beam burns
	},
	ZigzagWalls = {
		Size = { { 8, 9 }, { 6, 7 }, { 5, 6 } },
		Lead = 1,
		Tail = 2,
		JumpRise = 3.1,
		JumpJitter = 0.2,
		SpiralRadius = { 13, 18 },
		Turns = 0,
		Lanes = { 2, 3 },
		LaneReach = 16,
		EntryRise = { 2.6, 3.4 },
		LeadHeight = 4, -- first wall contact above the base
		Kicks = { 3, 3, 4 },
		KickRise = 4.4,
		Stagger = { 1.5, 2, 2.5 }, -- each wall stands this much further along
	},
	BounceChain = {
		Size = { { 8, 9 }, { 5.5, 7 }, { 4.5, 5.5 } },
		Lead = 1,
		Tail = 2,
		JumpRise = 3,
		JumpJitter = 0.15,
		SpiralRadius = { 14, 18 },
		Turns = 0,
		Lanes = { 2, 3 },
		LaneReach = 17,
		Groups = { { 1, 1 }, { 2, 1 }, { 3 } }, -- bouncers in a row
		BouncerSize = { 8, 6.5, 5 },
		EntryRise = { 1, 2 },
		Power = { 11, 13 }, -- launch height
		BounceRise = { 4, 5.5 }, -- height gained by one bounce
	},
	Medley = {
		Size = { { 8, 9 }, { 6, 7 }, { 5, 6 } },
		Lead = 1,
		Tail = 1,
		JumpRise = 3.3,
		JumpJitter = 0.15,
		SpiralRadius = { 14, 18 },
		Turns = 0,
		Lanes = { 2, 3 },
		LaneReach = 17,
		DoubleRise = { 1.5, 3 },
		EntryRise = { 2, 3 },
		LeadHeight = 4.4,
		Kicks = 2,
		KickRise = 4.9,
	},
}

Config.Obstacles = {
	FloorRange = 1, -- moving parts run on the player's floor and this many floors above and below
	BlinkTime = 0.5, -- seconds of blinking before a vanish part goes
	BlinkRate = 8, -- transparency flips per second while blinking
	BlinkTransparency = 0.6,
	HitBox = Vector3.new(1.6, 4.4, 1.2), -- body box checked against hazards, a bit smaller than the character
	HitBoxDrop = 0.5, -- its center is this far below the root
	HitIgnore = 1, -- seconds without hazard checks after a hit
	BounceHeight = 20, -- height of a bouncer without its own power
	BounceProbe = 0.6, -- how far below the feet a bouncer counts as stood on
	BounceProbeLanded = 2.5, -- same in the frame after landing: a held jump may already have lifted off
	BounceHold = 0.1, -- seconds the launch speed is enforced over the engine's own jump
	BounceCooldown = 0.25,
	BouncerCapShare = 0.6, -- light disc on top of a bouncer, share of its width
	BouncerCapThickness = 0.1,
}

Config.Effects = {
	MaxDistance = 150, -- effects of others farther than this from the camera are skipped
	MaxLive = 32, -- effects shown at once; the oldest goes first
	Pool = { Ring = 16, Band = 16, Dust = 24 }, -- built once at start, never grows
	FeetOffset = 3, -- root center down to the soles
	WallOffset = 1.4, -- root center to the kicked wall
	LandMinSpeed = 60, -- falling speed for a landing puff (a plain jump lands at about 53)
	Ring = { Time = 0.25, From = 0.8, To = 2.4, Width = 0.3 },
	Denied = { Time = 0.15, From = 0.4, To = 0.9, Width = 0.12 },
	Band = { Time = 0.28, Width = 0.9, Gap = 0.8 }, -- a body is 2 wide; Gap keeps the band off the back
	Dust = { Time = 0.35, Speed = 6, WallCount = 6, LandCount = 8 },
	Relay = {
		Rate = 6, -- events per second and player
		Burst = 8,
		MaxOffset = 20, -- studs between the sent position and the sender's character
		MaxDirection = 1.5, -- directions are unit vectors
	},
}

-- M3: owners in CONTRACT section 12. Each part fills its own table.
Config.Data = {
	StoreName = "Profiles",
	StudioStoreName = "Profiles_Studio", -- play tests with API access on never touch live data
	AutosaveInterval = 60, -- seconds between saves while there are changes
	LockRefresh = 90, -- same without changes, to keep the session lock fresh
	LockExpiry = 180, -- a lock this old belongs to a dead server
	LockAttempts = 35, -- together with the delay: longer than LockExpiry
	LockRetryDelay = 6,
	RetryAttempts = 5, -- store calls per load or save
	RetryDelay = 1, -- doubles after each failure
	RetryMaxDelay = 8,
	FailedSaveDelay = 20, -- before the next autosave after a failed one
	ReloadDelay = 60, -- before a failed load is tried again
	SaveTick = 5,
	CloseTimeout = 25, -- the engine allows 30 seconds at shutdown
	SyncInterval = 0.25, -- at most one ProfileSync per player in this time
	SettingsRate = 8, -- Settings remote: calls per second and player
	SettingsBurst = 16,
}
Config.Progress = {
	PlayReasons = { floor = true, finish = true, place = true }, -- these get multipliers and give xp
	WinMinPlayers = 2, -- a first place counts as a win only when this many took part
	AttendanceInterval = 0.5, -- Attendance remote: seconds between calls
}
Config.Shop = {
	Rate = 4, -- Shop remote: calls per second and player
	Burst = 6,
	MaxId = 40, -- longest id the remote accepts
	CoinMultiplier = 2, -- DoubleCoins pass, play rewards only
	VipStampBonus = 1.5, -- VIP pass, attendance only
	PassAttempts = 4, -- tries to ask Roblox about a pass
	PassRetryDelay = 2, -- seconds, times the number of the try
	ReceiptWait = 240, -- how long a receipt waits for the profile; longer than a load behind a dead lock
	ReceiptPoll = 0.5,
	-- Sizes in studs. Colors are red, green, blue: plain numbers, because the Lune tests load this file.
	-- They repeat Client.Controllers.HUD.Tokens, which the server cannot require.
	Nameplate = {
		Width = 5,
		Height = 1.5,
		Offset = 4, -- above the root center
		MaxDistance = 60,
		Fade = 0.3, -- transparency of the pill
		Font = "rbxasset://fonts/families/BuilderSans.json",
		Ink = { 43, 34, 58 },
		Light = { 255, 255, 255 },
		Mint = { 47, 158, 120 },
		Title = { 255, 233, 201 },
		Vip = { 255, 200, 70 },
	},
}
-- Sizes are design pixels; one scale turns them into screen pixels (docs/ui/uikit.md).
Config.Ui = {
	Scale = {
		Reference = Vector2.new(844, 568), -- scale 1 on a landscape phone
		Min = 0.92, -- keeps 48 px buttons at 44 px or more
		Max = 4,
	},
	Update = 0.1, -- seconds between refreshes of clock and mini tower
	Margin = 8,
	-- MaxHeight is in screen pixels: the strip stays this thin on big screens.
	Strip = { Size = Vector2.new(250, 32), Top = 4, TimeWidth = 122, FloorWidth = 44, MaxHeight = 48 },
	Tower = {
		Width = 20,
		Top = 0.52, -- share of the screen height
		Height = 0.42,
		Margin = 2,
		DotsPerFloor = 4,
		DotInterval = 0.5, -- seconds between counts of the other players
		BlinkRate = 3, -- per second, the warned floor
	},
	Charge = { Size = 44, Gap = 6, Right = 28 }, -- keyboard and gamepad; touch has the dash button
	Toast = { Top = 42, Height = 26, Time = 2, Fast = 1.1, Queue = 3 }, -- Fast: when others wait
	Cards = { Size = Vector2.new(160, 36), Gap = 4, ProfileWait = 4 },
	Menu = { Size = 52, Gap = 6 },
	Result = { Rows = 5 },
	Settings = {
		SendDelay = 0.3, -- after the last change
		KeepLocal = 3, -- seconds in which an older server value does not undo a change made here
		Sensitivity = { Min = 0.2, Max = 3, Step = 0.1 },
		VolumeStep = 0.05,
	},
}

-- M4: owners in CONTRACT section 13. Each part fills its own table.
Config.Lobby = {}
Config.Boards = {}
Config.Sound = {}

return Config
