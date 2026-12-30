--!strict
-- Where everything in the plaza stands. Pure positions from Config.Lobby, no instances.
-- World x and z; heights count from the deck top, which is level with the tower origin.

local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config)
local Reach = require(Shared.Reach)

local lobby = Config.Lobby
local P = lobby.Practice

export type Item = {
	name: string, -- unique
	kind: string, -- a function in Pieces
	cframe: CFrame, -- bottom center on the ground, front is -Z
	template: string?, -- model in ServerStorage.Templates that replaces the look
	variant: number?,
	scale: number?,
	data: any?, -- numbers of this one piece, read by its function in Pieces
	flat: boolean?, -- part of the ground: other pieces may stand on it, and ways lead over it
	base: boolean?, -- other pieces may stand on it, but the ways stay clear of it
	far: boolean?, -- scenery around the plaza, off the deck
}
export type Block = { x0: number, x1: number, z0: number, z1: number, top: number }
export type Practice = {
	step: Block,
	first: Block,
	second: Block,
	third: Block,
	exit: Block,
	shaftX: number,
	kicks: { Vector3 }, -- wall contacts from the first to the last
	hops: { Reach.Hop },
}

local Layout = { DeckTop = Config.Tower.Origin.Y }

function Layout.at(x: number, z: number, yaw: number?, y: number?): CFrame
	return CFrame.new(x, Layout.DeckTop + (y or 0), z) * CFrame.Angles(0, math.rad(yaw or 0), 0)
end

-- A row of the config with X, Z and maybe Y, Yaw. Without a Yaw it faces the spawn.
function Layout.spot(row: any): CFrame
	local yaw = row.Yaw or math.deg(math.atan2(row.X - lobby.Spawn.X, row.Z - lobby.Spawn.Z))
	return Layout.at(row.X, row.Z, yaw, row.Y)
end

-- Low hills between the zones and over the rim of the deck: x, z, radius, height
local HILLS = {
	{ -132, -76, 36, 6 },
	{ -186, -240, 38, 6.4 },
	{ -98, -262, 34, 5.8 },
	{ 98, -252, 38, 6.4 },
	{ 118, -90, 32, 5.4 },
	{ -100, -42, 24, 4 },
	{ 74, -44, 26, 4.4 },
}

-- Height of the hills at a place.
function Layout.hill(x: number, z: number): number
	local top = 0
	for _, hill in HILLS do
		local radius, height = hill[3], hill[4]
		local ball = (radius * radius + height * height) / (2 * height)
		local square = ball * ball - (x - hill[1]) ^ 2 - (z - hill[2]) ^ 2
		if square > 0 then
			top = math.max(top, math.sqrt(square) - ball + height)
		end
	end
	return top
end

-- x, z, scale, variant. On a hill they stand on its slope.
local TREES = {
	{ -130, -76, 2.2, 1 }, { -112, -68, 1.6, 2 }, { -146, -90, 1.7, 2 },
	{ -186, -230, 2.2, 1 }, { -166, -240, 1.6, 2 },
	{ -100, -258, 2, 1 }, { -80, -268, 1.6, 2 }, { -118, -268, 1.5, 1 },
	{ 100, -250, 2.2, 1 }, { 82, -264, 1.7, 2 }, { 118, -240, 1.6, 2 },
	{ 120, -92, 2, 1 }, { 102, -84, 1.5, 2 },
	{ -100, -42, 1.9, 1 }, { -85, -36, 1.4, 2 },
	{ 72, -42, 1.9, 1 }, { 88, -46, 1.4, 2 },
	{ 34, -46, 1.5, 1 }, { -60, -222, 1.5, 1 }, { 70, -122, 1.6, 1 }, { -100, -122, 1.6, 2 },
}
local PLANTERS = { { 17, -123 }, { -53, -123 }, { 20, -199 }, { -56, -199 } }
local LAMPS = {
	{ -33.5, -113 }, { -3, -118 }, { -33.5, -62 }, { -2.5, -64 }, { -33.5, -45 }, { -2.5, -45 }, -- to the tower
	{ -78, -148.5 }, { -78, -175.5 }, { -100, -148.5 }, { -100, -175.5 }, -- to the boards
	{ 42, -149.5 }, { 42, -174.5 }, -- to the stamps
	{ -37.5, -218 }, { -37.5, -238 }, -- to the practice course
}
local FLAGS = {
	{ -34, -69, 0, "Mint" }, { -2.8, -54, 0, "Grape" }, { -33.5, -54, 0, "Sun" },
	{ -122, -140, 0, "Gold", 3 }, { -122, -184, 0, "Sky", 3 },
	{ 60, -149.5, 0, "Sky" }, { 60, -174.5, 0, "Mint" }, { -37.5, -228, 0, "Leaf" },
}
-- Toys as statues: template, x, z, yaw, scale, color
local TOYS = {
	{ "Prop_Dice", -106, -104, 25, 2.4, "Sky" },
	{ "Prop_Rocket", -84, -214, 0, 3.4, "Sun" },
	{ "Prop_Blocks", 90, -124, 200, 2.6, "Mint" },
	{ "Prop_Hourglass", 62, -208, 0, 2.6, "Grape" },
	{ "Prop_Spring", 22, -40, 0, 2.2, "Gold" },
	{ "Prop_Bricks", -52, -40, 20, 2.2, "Sky" },
	{ "Prop_Gear", 104, -204, 160, 2.2, "Sun" },
}
local GIFTS = { { -46, -96, 15, 1, 1 }, { -96, -72, 40, 1.2, 2 }, { -56, -62, -20, 0.8, 3 } } -- x, z, yaw, scale, variant
local BENCHES = { { -5.3, -149.3, 45 }, { -30.7, -149.3, -45 }, { -5.3, -174.7, 135 }, { -30.7, -174.7, -135 } } -- backs to the fountain
local TUBS = {
	{ -33.5, -101 }, { 9, -99 }, { 9, -85 }, { -88, -149 }, { -88, -175 }, { 51, -150 }, { 51, -174 }, { -37.5, -209 }, { 28, -141 }, { 28, -183 },
}
local BALLOONS = { { -54, -72, 30 }, { 24, -112, 60 }, { -122, -132, 90, 3 }, { 72, -142, 0 }, { -14, -236, 0 }, { -126, -194, 0, 3 } } -- x, z, yaw, y
local FENCES = { { 4, -287, 0, 14 }, { -190, -166, 90, 12 }, { 131, -166, 90, 9 }, { -60, -31, 0, 3 }, { 40, -31, 0, 4 } } -- middle, yaw, pieces

-- Around the plaza, never reached. x, z, radius, height
local FAR_HILLS = {
	{ -370, -40, 110, 42 }, { -400, -240, 130, 55 }, { -270, -430, 120, 45 }, { -40, -480, 140, 50 }, { 200, -450, 120, 44 },
	{ 350, -290, 130, 52 }, { 350, -70, 110, 40 }, { 230, 160, 120, 46 }, { -230, 160, 120, 44 }, { 0, 340, 150, 55 },
}
-- template, x, z, yaw, scale, color
local FAR_TOYS = {
	{ "Prop_Rocket", -280, -330, 0, 12, "Sun" },
	{ "Prop_Blocks", 262, -190, 30, 11, "Sky" },
	{ "Prop_Dice", 90, -400, 20, 10, "Mint" },
	{ "Prop_Hourglass", 250, 40, 0, 10, "Grape" },
	{ "Prop_Spring", -270, 50, 0, 10, "Gold" },
}
-- x, height, z, width
local CLOUDS = {
	{ -260, 120, -60, 80 }, { -310, 150, -260, 110 }, { -130, 125, -400, 90 }, { 70, 145, -430, 100 }, { 270, 120, -330, 90 },
	{ 310, 140, -120, 100 }, { 215, 110, 70, 80 }, { -220, 130, 100, 90 }, { 130, 160, 190, 110 }, { -90, 150, 230, 100 },
}
local FLOWERS = { "Gold", "GrapePale", "SkyPale", "White" }

function Layout.items(): { Item }
	local items: { Item } = {
		{ name = "Ground", kind = "Ground", cframe = Layout.at(0, 0), flat = true },
		{ name = "Terrace", kind = "Terrace", cframe = Layout.at(0, 0), flat = true },
		{ name = "Practice", kind = "Practice", cframe = Layout.at(0, 0) },
	}
	local counts: { [string]: number } = {}
	local function put(kind: string, cframe: CFrame, more: any): Item
		counts[kind] = (counts[kind] or 0) + 1
		local item: Item = {
			name = more.name or `{kind}{counts[kind]}`,
			kind = kind,
			cframe = cframe,
			template = more.template,
			variant = more.variant,
			scale = more.scale,
			data = more.data,
			flat = more.flat,
			base = more.base,
			far = more.far,
		}
		table.insert(items, item)
		return item
	end
	local function place(name: string, kind: string, more: any?)
		local row, extra = (lobby.Places :: any)[name], more or {}
		extra.name, extra.scale = name, row.Scale
		put(kind, Layout.spot(row), extra)
	end

	place("Gate", "Gate", { template = "Gate" })
	for _, name in { "ShopHouse", "StyleMirror", "Trophy", "StampCalendar", "Sneaker", "Fountain" } do
		place(name, "Landmark", { template = name, data = { look = name } })
	end
	place("Stall", "Stall", { template = "Stall" })
	place("StampStand", "StampStand", { template = "StampStand" })
	place("DisplayTrail", "Display", { data = { slot = "trail", color = "Gold" } })
	place("DisplayLand", "Display", { data = { slot = "land", color = "Mint" } })
	place("DisplayDash", "Display", { data = { slot = "dash", color = "Sky" } })
	place("Finishes", "Board", { template = "BoardFrame", variant = 1 })
	place("Weekly", "Board", { template = "BoardFrame", variant = 2 })
	place("Pedestals", "Pedestals")
	for _, zone in lobby.Zones do
		put("Sign", Layout.spot(zone.Sign), { name = `Sign{zone.Key}`, data = zone })
	end
	local sneaker, fountain = lobby.Places.Sneaker, lobby.Places.Fountain
	put("Podium", Layout.at(sneaker.X, sneaker.Z), { name = "Podium", base = true })
	put("Water", Layout.at(fountain.X, fountain.Z), { name = "Water", flat = true })
	put("Lesson", Layout.spot(P.Lesson), { name = "Lesson" })

	for _, row in HILLS do
		put("Hill", Layout.at(row[1], row[2]), { base = true, data = { radius = row[3], height = row[4], color = "Hill" } })
	end
	for i, row in TREES do
		local y = Layout.hill(row[1], row[2])
		put("Tree", Layout.at(row[1], row[2], i * 67, y - (if y > 0 then 0.5 else 0)), { scale = row[3], variant = row[4] })
	end
	for i, row in PLANTERS do
		put("Planter", Layout.at(row[1], row[2], i * 90), { data = { flowers = FLOWERS } })
	end
	for _, row in LAMPS do
		put("Lamp", Layout.at(row[1], row[2]), { scale = 1.3 })
	end
	for _, row in FLAGS do
		put("Flag", Layout.at(row[1] :: any, row[2] :: any, row[3] :: any, row[5] :: any), { scale = 1.7, data = { color = row[4] } })
	end
	for _, row in TOYS do
		local cframe = Layout.at(row[2] :: any, row[3] :: any, row[4] :: any)
		put("Toy", cframe, { scale = row[5], data = { template = row[1], color = row[6] } })
	end
	put("Rings", Layout.at(-136, -222), { scale = 2 })
	put("Letters", Layout.at(52, -122, 200), { scale = 1.5 })
	put("Letters", Layout.at(-70, -48, 150), { scale = 1.3 })
	for _, row in GIFTS do
		put("Gift", Layout.at(row[1], row[2], row[3]), { scale = row[4], variant = row[5] })
	end
	for i, row in BENCHES do
		put("Bench", Layout.at(row[1], row[2], row[3]), { variant = i })
	end
	for i, row in TUBS do
		put("Tub", Layout.at(row[1], row[2], i * 50), { variant = i, data = { flowers = FLOWERS } })
	end
	for i, row in BALLOONS do
		put("Balloons", Layout.at(row[1], row[2], row[3], row[4]), { variant = i })
	end
	for _, row in FENCES do
		put("Fence", Layout.at(row[1], row[2], row[3]), { data = { count = row[4] } })
	end

	for _, row in FAR_HILLS do
		put("Hill", Layout.at(row[1], row[2]), { base = true, far = true, data = { radius = row[3], height = row[4], color = "Far" } })
	end
	for _, row in FAR_TOYS do
		local cframe = Layout.at(row[2] :: any, row[3] :: any, row[4] :: any)
		put("Toy", cframe, { far = true, scale = row[5], data = { template = row[1], color = row[6] } })
	end
	put("Rings", Layout.at(-300, -150), { far = true, scale = 9 })
	for i, row in CLOUDS do
		put("Cloud", Layout.at(row[1], row[3], i * 40, row[2]), { far = true, variant = i, data = { width = row[4] } })
	end
	return items
end

function Layout.practice(): Practice
	local function block(x0: number, spec: any): Block
		return { x0 = x0, x1 = x0 + spec.Length, z0 = P.Z - spec.Depth / 2, z1 = P.Z + spec.Depth / 2, top = spec.Top }
	end
	local step = block(P.StartX, { Length = P.Step.Length, Depth = P.First.Depth, Top = P.Step.Top })
	local first = block(step.x1, P.First)
	local second = block(first.x1 + P.DoubleGap, P.Second)
	local third = block(second.x1 + P.DashGap, P.Third)

	local shaft = P.Shaft
	local shaftX = third.x1 - shaft.Depth / 2 - 0.5
	-- The first contact is on the wall that lets the last kick end on the exit side (+Z).
	local side = if shaft.Kicks % 2 == 0 then 1 else -1
	local kicks = {}
	for i = 0, shaft.Kicks do
		table.insert(kicks, Vector3.new(shaftX, third.top + shaft.Lead + i * shaft.KickRise, P.Z + side * shaft.Width / 2))
		side = -side
	end
	local exit: Block = {
		x0 = shaftX - P.Exit.Length / 2,
		x1 = shaftX + P.Exit.Length / 2,
		z0 = P.Z + shaft.Width / 2,
		z1 = P.Z + shaft.Width / 2 + P.Exit.Depth,
		top = kicks[#kicks].Y,
	}

	local function hop(kind: string, x0: number, y0: number, x1: number, y1: number): Reach.Hop
		return { kind = kind, from = Vector3.new(x0, y0, P.Z), to = Vector3.new(x1, y1, P.Z) }
	end
	local hops = {
		hop("jump", step.x0 - 1, 0, step.x0, step.top),
		hop("jump", step.x1 - 1, step.top, first.x0, first.top),
		hop("double", first.x1, first.top, second.x0, second.top),
		hop("dashjump", second.x1, second.top, third.x0, third.top),
		{ kind = "jump", from = Vector3.new(shaftX, third.top, P.Z), to = kicks[1] },
	}
	for i = 1, shaft.Kicks do
		table.insert(hops, { kind = "wall", from = kicks[i], to = kicks[i + 1] })
	end
	return {
		step = step,
		first = first,
		second = second,
		third = third,
		exit = exit,
		shaftX = shaftX,
		kicks = kicks,
		hops = hops,
	}
end

return Layout
