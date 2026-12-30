-- Replaces the table Config.Lobby in Shared.Config when the new plaza goes in (PROJECT.md, open work).
Config.Lobby = {
	-- x and z are world studs, y counts up from the deck. A yaw of 0 faces -Z (away from the tower).
	Build = 2, -- number of the plaza saved in the place (Workspace.Lobby.Plaza): raise it and build the plaza again in Edit when its plan changes
	Speed = 32, -- walking speed in the plaza; the tower and the practice zone use Config.Move.Speed
	Deck = { MinX = -196, MaxX = 136, MinZ = -292, MaxZ = -28, Thick = 0.5 }, -- its top is level with the tower origin
	TowerMargin = 4, -- free studs around the floor 1 plate, at any height
	Spawn = { X = -18, Z = -132, Size = 12 }, -- where the place's SpawnLocation stands; checked, never moved
	Middle = { X = -18, Z = -162, Radius = 50 }, -- the round square with the fountain
	Eye = { Back = 12.25, Height = 7.5 }, -- camera behind a player on the spawn pad who looks slightly down
	MaxSeconds = { Tower = 5, Zone = 15 }, -- from the spawn at Speed
	MinSign = 0.055, -- height of the letters on a sign as a share of its distance to the spawn: 15 pixels on a phone
	MinWay = 16, -- narrowest way
	WayClear = 9, -- nothing hangs lower over a way
	MaxSlope = 20, -- degrees
	Near = 14, -- the stall and the displays are at most this far from the way to the tower
	Budget = { Instances = 1500, Lights = 40 },
	-- Straight ways that stay free, from one end to the other.
	Ways = {
		{ Name = "Tower", X0 = -18, Z0 = -114, X1 = -18, Z1 = -34.6, Width = 24, Color = "Sun" },
		{ Name = "Door", X0 = -18, Z0 = -34.6, X1 = -18, Z1 = -28, Width = 17, Color = "Sun" }, -- through the gate
		{ Name = "Rank", X0 = -66, Z0 = -162, X1 = -104, Z1 = -162, Width = 20, Color = "Gold" },
		{ Name = "Ramp", X0 = -104, Z0 = -162, X1 = -132, Z1 = -162, Width = 20, Bare = true }, -- up to the pedestals
		{ Name = "Stamp", X0 = 30, Z0 = -162, X1 = 76, Z1 = -162, Width = 18, Color = "Sky" },
		{ Name = "Practice", X0 = -26, Z0 = -210, X1 = -26, Z1 = -250, Width = 16, Color = "Leaf" },
	},
	-- Goal: where players go. Via: corners on the way there. Sign: Bottom is the lower edge of the board over the ground
	-- at Y, Glyph the height of its letters, Span from its middle to a post. Without a Yaw it faces the spawn.
	Zones = {
		{ Key = "Tower", Word = "탑", Icon = "bell", Color = "Sun", Goal = { X = -18, Z = -28 },
			Sign = { X = -18, Z = -37, Yaw = 0, Bottom = 29.5, Glyph = 5.9, Span = 16 } },
		{ Key = "Shop", Word = "상점", Icon = "shop", Color = "Mint", Goal = { X = -35, Z = -78 },
			Sign = { X = -64, Z = -95, Bottom = 15.5, Glyph = 4.2, Span = 12 } },
		{ Key = "Style", Word = "꾸미기", Icon = "sparkle", Color = "Grape", Goal = { X = 0, Z = -92 },
			Sign = { X = 35, Z = -88.5, Bottom = 26.5, Glyph = 4.6, Span = 14 } },
		{ Key = "Rank", Word = "순위", Icon = "title", Color = "Gold", Goal = { X = -132, Z = -162 }, Via = { { X = -60, Z = -152 } },
			Sign = { X = -122, Z = -162, Y = 3, Yaw = -90, Bottom = 25, Glyph = 6.3, Span = 14 } },
		{ Key = "Stamp", Word = "출석", Icon = "calendar", Color = "Sky", Goal = { X = 77, Z = -162 }, Via = { { X = 30, Z = -152 } },
			Sign = { X = 72, Z = -162, Yaw = 90, Bottom = 22.5, Glyph = 5.6, Span = 13 } },
		{ Key = "Practice", Word = "연습", Icon = "jump", Color = "Leaf", Goal = { X = -39, Z = -262 },
			Via = { { X = -42, Z = -165 }, { X = -26, Z = -212 }, { X = -26, Z = -248 } },
			Sign = { X = 1.5, Z = -211, Yaw = 180, Bottom = 30, Glyph = 4.8, Span = 13.5 } },
	},
	-- Y: height of the ground there. Without a Yaw a place faces the spawn.
	Places = {
		Gate = { X = -18, Z = -31.1, Yaw = 0, Scale = 1.1 },
		ShopHouse = { X = -78, Z = -84 },
		StyleMirror = { X = 45, Z = -80 },
		Trophy = { X = -160, Z = -162, Y = 3, Yaw = -90 },
		StampCalendar = { X = 106, Z = -162, Yaw = 90 },
		Sneaker = { X = 1.5, Z = -226, Y = 5, Yaw = 180 },
		Fountain = { X = -18, Z = -162, Yaw = 180 },
		Stall = { X = -42, Z = -78, Yaw = -90 },
		StampStand = { X = 84, Z = -162, Yaw = 90 },
		DisplayTrail = { X = 6, Z = -106, Yaw = 45 },
		DisplayLand = { X = 6, Z = -92, Yaw = 45 },
		DisplayDash = { X = 6, Z = -78, Yaw = 0 }, -- its streak runs along the way, in the 18 studs behind it
		Finishes = { X = -150, Z = -137, Y = 3, Yaw = -59 },
		Weekly = { X = -150, Z = -187, Y = 3, Yaw = -121 },
		Pedestals = { X = -139, Z = -162, Y = 3, Yaw = -90 },
	},
	Terrace = { MinX = -178, MaxX = -118, MinZ = -200, MaxZ = -124, Top = 3, Corner = 7, Ramp = 14 }, -- Ramp: its length
	Podium = { Radius = 14, Top = 5 }, -- under the sneaker
	-- Water falls from the bowls of the fountain: height, radius, drops per second.
	Water = { { Y = 16, Radius = 4.4, Rate = 30 }, { Y = 11.4, Radius = 6.6, Rate = 45 } },
	-- Room the models in ServerStorage.Templates need. Opening: the free way through the middle.
	-- Tiers: width and top of each step of a shape that gets narrower.
	Templates = {
		Gate = { Width = 27, Height = 26, Depth = 5.4, Opening = 15.8 },
		ShopHouse = { Width = 28.4, Height = 32, Depth = 21 },
		StyleMirror = { Width = 20.5, Height = 27, Depth = 14.2 },
		Trophy = { Width = 26.1, Height = 28, Depth = 21 },
		StampCalendar = { Width = 25.4, Height = 24, Depth = 17.6 },
		Sneaker = { Width = 23.6, Height = 21, Depth = 21 },
		Fountain = { Width = 19.7, Height = 21, Depth = 19.7, Tiers = { { 19.7, 5.5 }, { 14, 12.3 }, { 10, 16.8 }, { 5.6, 21 } } },
		Stall = { Width = 7.8, Height = 13, Depth = 6.6 },
		StampStand = { Width = 8, Height = 8, Depth = 8 },
		BoardFrame = { Width = 16, Height = 17.2, Depth = 3.6 },
		Lamp = { Width = 3.1, Height = 9.6, Depth = 3.5 },
		Tree = { Width = 7.6, Height = 10.3, Depth = 7.2 }, -- covers Tree and Tree2
		Fence = { Width = 8, Height = 4.5, Depth = 1.4 }, -- one piece of a run
		Balloons = { Width = 5.6, Height = 10.2, Depth = 3.2 },
		Pedestal = { Width = 4.2, Height = 3, Depth = 4.2 },
	},
	-- Size of the toys in ServerStorage.Templates.Tower, before the scale of a piece.
	Props = {
		Prop_Dice = { 5.45, 6.47, 4.56 },
		Prop_Blocks = { 3.6, 6.72, 2.3 },
		Prop_Rocket = { 4.97, 7.7, 4.31 },
		Prop_Hourglass = { 3.9, 7, 4 },
		Prop_Spring = { 4.1, 6.8, 4.2 },
		Prop_Gear = { 6.1, 7.34, 1.6 },
		Prop_Bricks = { 3.9, 7.11, 4 },
		GoalFlag = { 2.92, 8.44, 0.68 },
	},
	Board = { Width = 13.4, Height = 10, Bottom = 3.7 },
	PedestalHeights = { 3, 2.2, 1.5 }, -- rank 1, 2, 3
	-- Tops are heights over the deck. Everything past the double jump is out of a double jump's reach from the ground.
	Practice = {
		Zone = { MinX = -50, MaxX = 48, MinZ = -280, MaxZ = -240 }, -- everybody in here has the climbing speed
		Start = { X = -39, Z = -262, Yaw = -90 }, -- where the lesson puts a player: looks along the course
		Lesson = { X = -42, Z = -252, Yaw = -90 }, -- the prompt that starts the lesson again
		Z = -262,
		StartX = -34,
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
	Prompt = { Distance = 11, Apart = 12 }, -- Distance is also saved in the plaza of the place; Apart: between two prompts
	Text = { PixelsPerStud = 40, Font = "rbxasset://fonts/families/BuilderSans.json" },
	Display = {
		Range = 40, -- studs from the player
		Check = 1, -- seconds between looks at the distance
		Interval = 4.5, -- seconds per cosmetic
		Plays = 3, -- times its effect is shown in that time
		Label = { Width = 8, Height = 2.6, Offset = 5.2 }, -- studs
	},
	-- Things that move (Client.Controllers.Plaza). Everything stands still while the player is in the tower.
	Motion = {
		Range = 260, -- studs from the camera; big things far away move at any distance
		Check = 0.5, -- seconds between looks at the distance
	},
	-- Red, green, blue. No red family: red means danger.
	Colors = {
		Deck = { 178, 214, 122 }, -- the lawn
		Path = { 250, 238, 214 },
		Ground = { 158, 204, 118 }, -- the baseplate around the plaza
		Hill = { 150, 206, 104 },
		Far = { 160, 206, 150 }, -- hills on the horizon
		Sun = { 252, 166, 62 },
		MintPale = { 178, 228, 204 },
		GrapePale = { 206, 192, 240 },
		GoldPale = { 255, 226, 150 },
		White = { 255, 255, 255 },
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
