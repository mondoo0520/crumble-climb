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
	DoorMargin = 6, -- during a round, coming this close to the floor 1 plate counts as going in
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
	Depart = 0.3, -- seconds between the notice and the move back to the plaza: the travel screen closes first
	GhostDrop = 0.6, -- seconds a player falls along with the floor before going on as a ghost
	SummitStay = 7, -- seconds on the summit after the last climber got there, before the round ends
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
	TakePart = 20, -- at the end of the round, for everybody who climbed at all
	TryHeight = 6, -- a root this far above the floor plate has jumped: that counts as climbing
}

Config.AntiCheat = {
	MinFloorSeconds = { 5, 6, 7 }, -- by difficulty tier; a goal touched earlier counts once the time is up
	MinSummitSeconds = 1.5, -- from the last goal to the summit
	-- Jump check between two position samples. Stops plain teleports; flying at these speeds still passes.
	MaxFlatSpeed = 40, -- studs per second sideways over time (walking 20, plus a dash of 18 every 1.5 s)
	MaxUpSpeed = 40, -- studs per second upward over time
	FlatBurst = 30, -- studs sideways at once (start pad to goal is 42)
	UpBurst = 22, -- studs upward at once (a bouncer lifts 20, the goal is 30 up)
	StartRadius = 10, -- landing this close to the start pad of the own floor or a lower one never counts
	MaxStrikes = 3, -- the first jumps of a round may be lag; from this one on the player is put back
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
	LandRing = { Time = 0.3, From = 1, To = 3.2, Width = 0.3 }, -- wider than a body, or nobody sees it
	Denied = { Time = 0.15, From = 0.4, To = 0.9, Width = 0.12 },
	Band = { Time = 0.28, Width = 0.9, Gap = 0.8 }, -- a body is 2 wide; Gap keeps the band off the back
	Dust = { Time = 0.35, Speed = 6, WallCount = 6, LandCount = 14, LandSpeed = 16, LandLift = 0.5 }, -- a landing puff has to come out from under the body
	Relay = {
		Rate = 6, -- events per second and player
		Burst = 8,
		MaxOffset = 20, -- studs between the sent position and the sender's character
		MaxDirection = 1.5, -- directions are unit vectors
		Margin = 60, -- studs added to MaxDistance on the server: a camera is not where its character is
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
	PlayReasons = { floor = true, finish = true, place = true, part = true }, -- these get multipliers and give xp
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
	PassSlowRetry = 45, -- seconds between the tries after those, for as long as the player stays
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
	Strip = { Size = Vector2.new(264, 32), Top = 4, TimeWidth = 122, FloorWidth = 58, MaxHeight = 48 },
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
	Lesson = { Height = 44, Gap = 6, Skip = 104 }, -- under the messages; Skip: width of the button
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
Config.Lobby = {
	-- x and z are world studs, y counts up from the deck. A yaw of 0 faces -Z (away from the tower).
	Build = 1, -- number of the plaza saved in the place (Workspace.Lobby.Plaza): raise it and build the plaza again in Edit when its plan changes
	Speed = 32, -- walking speed in the plaza; the tower and the practice zone use Config.Move.Speed
	Deck = { MinX = -60, MaxX = 70, MinZ = -74, MaxZ = -28, Thick = 0.5 }, -- its top is level with the tower origin
	TowerMargin = 4, -- free studs around the floor 1 plate, at any height
	Spawn = { X = -18, Z = -52, Size = 12 }, -- where the place's SpawnLocation stands; checked, never moved
	Path = { X = -18, Width = 15.6, Back = -58, Clear = 7.5 }, -- nothing stands here below the height Clear
	MaxWalk = 10, -- seconds from the far edge of the spawn to the tower
	Near = 12, -- the stall, the stamp stand and the display are at most this far from the path
	Budget = { Instances = 900, Lights = 24 },
	Places = {
		Gate = { X = -18, Z = -30.8, Yaw = 0 },
		Stall = { X = -33, Z = -40, Yaw = -90 },
		StampStand = { X = -32, Z = -52, Yaw = -90 },
		Display = { X = -3, Z = -39.5, Yaw = 90 },
		Finishes = { X = -52, Z = -45.8, Yaw = -90 },
		Weekly = { X = -52, Z = -62.2, Yaw = -90 },
		Pedestals = { X = -44, Z = -54, Yaw = -90 },
	},
	-- Room the models in ServerStorage.Templates need. Opening: the free way through the middle.
	Templates = {
		Gate = { Width = 27, Height = 26, Depth = 5.4, Opening = 15.8 },
		Stall = { Width = 7.8, Height = 13, Depth = 6.6 },
		StampStand = { Width = 8, Height = 8, Depth = 8 },
		BoardFrame = { Width = 16, Height = 17.2, Depth = 3.6 },
		Lamp = { Width = 3.1, Height = 9.6, Depth = 3.5 },
		Tree = { Width = 7.6, Height = 10.3, Depth = 7.2 }, -- covers Tree and Tree2
		Fence = { Width = 8, Height = 4.5, Depth = 1.4 }, -- one of 16, side by side along the back edge
		Balloons = { Width = 5.6, Height = 10.2, Depth = 3.2 },
	},
	-- x, z, yaw. Only built when there is a template; out of the views from the spawn to the stall, stamp stand, display and boards.
	Balloons = { { -38, -31, 0 }, { 20, -32, 50 }, { 44.5, -36, 100 }, { 66, -57, 180 }, { 34, -68, 200 }, { -4, -68, 250 } },
	Board = { Width = 13.4, Height = 10, Bottom = 3.7 },
	PedestalHeights = { 3, 2.2, 1.5 }, -- rank 1, 2, 3
	-- Tops are heights over the deck. Everything past the double jump is out of a double jump's reach from the ground.
	Practice = {
		Zone = { MinX = -12, MaxX = 70, MinZ = -66, MaxZ = -40 }, -- everybody in here has the climbing speed
		Start = { X = -11.5, Z = -54, Yaw = -90 }, -- where the lesson puts a player: looks along the course
		Z = -54,
		StartX = -7,
		Step = { Length = 4, Top = 2.75 },
		First = { Length = 8, Depth = 8, Top = 5.5 },
		DoubleGap = 11,
		Second = { Length = 10, Depth = 8, Top = 14 },
		DashGap = 23,
		Third = { Length = 14, Depth = 10, Top = 14 },
		Shaft = { Width = 6, Depth = 7, Wall = 1.5, Lead = 4, Kicks = 3, KickRise = 3.8, Over = 6 },
		Exit = { Length = 8, Depth = 8 },
		MaxUse = 0.85, -- share of the max reach a lesson may ask for
		Seconds = 20, -- longest run for somebody who makes every jump
	},
	Prompt = { Distance = 9 }, -- also saved in the plaza of the place; at 11 the stamp stand already asks at the spawn
	Text = { PixelsPerStud = 40, Font = "rbxasset://fonts/families/BuilderSans.json" },
	Display = {
		Range = 40, -- studs from the player
		Check = 1, -- seconds between looks at the distance
		Interval = 4.5, -- seconds per cosmetic
		Plays = 3, -- times its effect is shown in that time
		Label = { Width = 8, Height = 2.6, Offset = 5.2 }, -- studs
	},
	-- Red, green, blue. No red family: red means danger.
	Colors = {
		Deck = { 222, 198, 156 },
		Path = { 250, 238, 214 },
		Ground = { 128, 188, 146 }, -- the baseplate around the plaza
		Cream = { 255, 246, 226 },
		Gold = { 247, 196, 72 },
		Mint = { 84, 190, 150 },
		Sky = { 98, 174, 236 },
		SkyPale = { 186, 218, 240 },
		Grape = { 148, 124, 214 },
		Ink = { 60, 48, 84 },
		Wood = { 178, 134, 84 },
		Leaf = { 118, 186, 92 },
		Silver = { 196, 206, 220 },
		Glow = { 255, 236, 180 },
	},
}
Config.Boards = {
	Stores = { finishes = "Board_Finishes", weekly = "Board_Weekly_" }, -- the week number follows the second one
	StudioSuffix = "_Studio", -- play tests with API access on never touch the live boards
	Stats = { finishes = "완등", weekly = "이번 주 층" }, -- leaderstats
	UnknownName = "알 수 없음",
	Top = 10,
	ReadInterval = 60, -- seconds between two reads of both boards, per server
	WriteDelay = 1, -- seconds after the end of a round
	Attempts = 3, -- store calls per read or write
	RetryDelay = 2, -- doubles after each failure
	MinBudget = 10, -- requests left for others before a write goes out
	BudgetWait = 20,
	NameTries = 3, -- failed lookups before a name stays unknown
	-- Drawing. Sizes on the board are canvas pixels: the board is always Canvas wide, whatever its size in studs.
	Canvas = 800,
	MaxDistance = 250,
	Head = 0.11, -- share of the height
	Margin = 8,
	RowGap = 2,
	TextShare = 0.9, -- text size as a share of the row height: the board is read from 40 studs away
	Pedestal = {
		Width = 4.3, -- studs; the pedestals stand 4.4 apart
		Height = 1.1,
		Offset = 5, -- label center above the top of the pedestal
		MaxDistance = 100,
		FxInterval = 4, -- seconds between two effects
		FxDistance = 80, -- studs from the local player
		FxLift = 0.3, -- above the top of the pedestal
	},
}
Config.Sound = {
	Voices = 2, -- players per sound: how often it may overlap itself; then the oldest starts over
	VoicesFor = { ui_click = 3 } :: { [string]: number },
	BellHold = 0.6, -- seconds after a finish bell in which another one is dropped
	Fade = 1.2, -- seconds between plaza and round music
	VolumeFade = 0.2, -- the same for a changed volume
	SyncWait = 6, -- music waits this long for the saved volume
	LoadWait = 20, -- seconds after which a sound that is not there gets its one warning
	RetryLoad = 30, -- before a missing sound is asked for again
	-- Abilities of other players, heard in 3D. Silent at Config.Effects.MaxDistance.
	Others = { Voices = 8, Volume = 0.5, Near = 12, Half = 50 }, -- Near: full volume up to here; Half: half of it here
	-- Silence at the head of the files (measured 2026-12-30), skipped so the sound meets the event. In file seconds.
	Start = {
		double_jump = 0.12,
		dash = 0.03,
		wall_kick = 0.18,
		round_start = 0.1,
		floor_clear = 0.1,
		warn = 0.6,
		speedup = 0.48,
		collapse = 0.42,
		level_up = 0.1,
		bell_door_bell = 0.26,
		buy = 0.12,
	} :: { [string]: number },
}

-- M6: the lesson for the first visit (CONTRACT 15.5). Player attribute WT_Lesson: 0 none, 1 to Steps, Done, Door.
Config.Lesson = {
	Enabled = false, -- not played yet: the plaza in the place has no attribute Step and no prompt for it (PROJECT.md, open work)
	Steps = 4, -- jump, double jump, dash, wall kick
	Done = 5, -- the course is behind them, a moment to be glad
	Door = 6, -- back in front of the tower, a pointer shows the door
	Cheer = 1.5, -- seconds of Done
	DoorTime = 40, -- seconds the pointer stays when nobody goes in
	Near = 30, -- studs from the spawn: who has walked further is left alone
	Settle = 0.3, -- seconds a new body gets before it is moved
	Poll = 0.1,
	Cover = 0.7, -- seconds the travel screen stays at least
}

-- M5: looks only (CONTRACT section 14). Nothing here changes what players stand on or bump into.
Config.Looks = {
	MixCount = 3, -- skins on a floor with a mixed section
	Prop = {
		Along = { -14, 14, -7, 7, 0 }, -- tried places along an outer side, from its middle
		Clear = 10, -- platforms whose underside is below this height count as next to a prop
		Camera = 12.5, -- the camera stands this far behind a character on the start pad
		Gap = 0.1, -- between the rim and the prop; with 0.2 the floor 1 prop touched the glass wall
		Shelf = { Share = 0.7, Thick = 1 }, -- bracket under a prop, as a share of the prop's footprint
	},
	Flag = { Out = 0.9, Drop = 1, Along = -1 }, -- foot of the goal flag: past the platform's outer edge, level with its underside
	BellTop = 16, -- the bell hangs from this height: the underside of the beam
	SpikesMinThickness = 1, -- thinner box hazards (laser beams) keep their plain shape
}

return Config
