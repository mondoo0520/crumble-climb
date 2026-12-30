--!strict
-- Look and timing of the cover. Plain tables, no engine types: this folder arrives before everything else and the
-- Lune tests load it. Colors, fonts and scale repeat HUD.Tokens and Config.Ui; tools/test_loading.luau compares them.
-- Sizes are design pixels, times are seconds.

type Rgb = { number }

local Look = {}

Look.Font = { Family = "rbxasset://fonts/families/BuilderSans.json", Body = "SemiBold", Strong = "ExtraBold" }

Look.Color = {
	Ink = { 43, 34, 58 }, -- the cover itself
	Light = { 255, 255, 255 },
	Gold = { 255, 200, 70 },
	GoldPale = { 255, 233, 201 },
}

-- Floor colors from floor 1 up: columns, title blocks, drifting blocks and the small tower.
Look.Floors = {
	{ 150, 214, 122 },
	{ 110, 206, 146 },
	{ 95, 203, 180 },
	{ 88, 188, 208 },
	{ 94, 158, 240 },
	{ 138, 134, 238 },
	{ 183, 123, 224 },
	{ 228, 123, 176 },
} :: { Rgb }

-- Same rule as HUD.scaleFor.
Look.Scale = { ReferenceX = 844, ReferenceY = 568, Min = 0.92, Max = 4 }

function Look.scaleFor(width: number, height: number): number
	local scale = Look.Scale
	local wanted = math.min(width / scale.ReferenceX, math.max(1, height / scale.ReferenceY))
	return math.clamp(wanted, scale.Min, scale.Max)
end

Look.Time = {
	Rise = 0.22, -- until the screen is covered
	Fall = 0.4, -- until it is free again
	Tip = 4.5,
	TipOut = 0.16,
	TipIn = 0.24,
	Limit = 12, -- a cover that nobody takes down goes by itself
}
Look.Join = { Min = 1.5, Max = 10 }
Look.Travel = {
	Near = 11, -- studs from the floor 1 plate; the server lets players in at Config.Tower.DoorMargin
	Approach = 4, -- studs per second towards the plate; somebody who only stands there gets no cover
	Patience = 1.2, -- for the server's answer
	Min = 0.7,
	Max = 1.5,
}

-- The cover: columns that rise in a row and crash down out of order.
Look.Columns = {
	Cap = 0.026, -- colored top edge, share of the height
	RiseStep = 0.01, -- delay from one column to the next
	FallStep = 0.02,
	FallRank = { 5, 2, 7, 1, 4, 8, 3, 6 },
}

-- Title blocks: glyph, floor color, tilt in degrees, lift, gap before the block.
Look.Title = {
	Size = 60,
	Shade = 6, -- visible side below the face
	Center = 0.2, -- share of the height
	Text = 52,
	Blocks = {
		{ glyph = "와", floor = 1, tilt = -7, lift = 0, gap = 0 },
		{ glyph = "르", floor = 3, tilt = 5, lift = 5, gap = 5 },
		{ glyph = "르", floor = 5, tilt = -4, lift = -3, gap = 5 },
		{ glyph = "타", floor = 7, tilt = 6, lift = 4, gap = 22 },
		{ glyph = "워", floor = 8, tilt = -5, lift = -1, gap = 5 },
	},
}

-- Lines of text: distance of their middle from the bottom edge. Hangul of the fallback font is about 0.65 of the size.
Look.Lines = {
	Label = { Up = 172, Size = 19 },
	Place = { Up = 132, Size = 56 },
	Line = { Up = 88, Size = 22 },
	Tip = { Up = 34, Size = 21, Height = 30, Side = 62, Badge = 36, BadgeText = 18, Gap = 9 }, -- Side: kept free for the small tower
}

-- The only movement of the background. x and y are shares of the screen.
Look.Drift = {
	Fade = 0.88, -- transparency
	Sway = 0.05, -- share of the height
	Turn = 24, -- degrees
	Blocks = {
		{ x = 0.07, y = 0.2, size = 84, floor = 5, tilt = 12, time = 7 },
		{ x = 0.2, y = 0.62, size = 52, floor = 1, tilt = -20, time = 5.5 },
		{ x = 0.13, y = 0.9, size = 96, floor = 7, tilt = 30, time = 8 },
		{ x = 0.36, y = 0.42, size = 40, floor = 3, tilt = 8, time = 6 },
		{ x = 0.62, y = 0.5, size = 58, floor = 8, tilt = -14, time = 7.5 },
		{ x = 0.8, y = 0.74, size = 44, floor = 4, tilt = 24, time = 5 },
		{ x = 0.92, y = 0.34, size = 90, floor = 6, tilt = -10, time = 8.5 },
		{ x = 0.76, y = 0.12, size = 48, floor = 2, tilt = 18, time = 6.5 },
	},
}

-- Progress sign: eight cells stack up, stand for a moment and tumble down.
Look.Tower = {
	Width = 28,
	Cell = 9,
	Gap = 2,
	Right = 24,
	Bottom = 20,
	Drop = 26, -- a cell comes from this far above its place
	DropTime = 0.26,
	Step = 0.15, -- from one cell to the next
	Stand = 0.5,
	CrashTime = 0.45,
	CrashStep = 0.03,
	CrashSide = 16,
	CrashTurn = 80,
	Pause = 0.25,
}

return Look
