--!strict
-- What every plaza piece is made of, as plain data: Builder turns it into parts, Rules and the tests measure it.
-- Local space: the origin is the bottom center on the deck, the front faces -Z.
-- The stall, stamp stand, board frame and gate here are stand-ins, used only when ServerStorage.Templates lacks the model.

local Config = require(game:GetService("ReplicatedStorage").Shared.Config)
local Layout = require(script.Parent.Layout)

local lobby = Config.Lobby

export type Spec = {
	shape: string, -- "box", "cylinder" (its axis is Y) or "ball"
	at: Vector3, -- center
	size: Vector3,
	color: string, -- key in Config.Lobby.Colors
	rot: Vector3?, -- degrees
	name: string?,
	solid: boolean?, -- players collide with it, and it throws a shadow
	hidden: boolean?,
	material: string?,
	wallId: number?, -- can be kicked off
	tag: string?,
	socket: string?, -- the template's part that takes over tag, attributes, prompt and light
	keep: boolean?, -- stays behind the template, invisible: its collision, tag and attributes
	attributes: { [string]: any }?,
	facing: string?, -- this attribute gets the world direction of the front
	light: { range: number, brightness: number }?,
	prompt: { open: string, object: string, action: string }?,
	text: { words: string, color: string }?, -- on the front face
}
-- One copy of a single template in a piece, see Pieces.Copies.
export type Paint = { color: string, material: string? }
export type Copy = {
	template: string,
	spare: string?, -- used when there is no such template
	at: Vector3, -- bottom center
	height: number?, -- stretched to it
	paint: { [string]: Paint }, -- by part name; Any is for the rest
}

local v3 = Vector3.new
local LYING_X = v3(0, 0, 90) -- a cylinder along X
local LYING_Z = v3(90, 0, 0) -- a cylinder along Z: a disc seen from the front
local STRIPES = { "Mint", "Cream" }
local TOYS = { "Gold", "Sky", "Mint", "Grape" }

local function pick(colors: { string }, i: number): string
	return colors[(i - 1) % #colors + 1]
end

-- A list with short ways to add to it.
local function sheet()
	local list: { Spec } = {}
	local function add(shape: string, at: Vector3, size: Vector3, color: string, rot: Vector3?): Spec
		local spec: Spec = { shape = shape, at = at, size = size, color = color, rot = rot }
		table.insert(list, spec)
		return spec
	end
	return {
		list = list,
		box = function(at: Vector3, size: Vector3, color: string, rot: Vector3?): Spec
			return add("box", at, size, color, rot)
		end,
		cyl = function(at: Vector3, width: number, height: number, color: string, rot: Vector3?): Spec
			return add("cylinder", at, v3(width, height, width), color, rot)
		end,
		ball = function(at: Vector3, width: number, color: string): Spec
			return add("ball", at, v3(width, width, width), color)
		end,
	}
end

local Pieces = {}

---- Ground ----

function Pieces.Ground(): { Spec }
	local s = sheet()
	local deck, path, spawn = lobby.Deck, lobby.Path, lobby.Spawn
	local midX, midZ = (deck.MinX + deck.MaxX) / 2, (deck.MinZ + deck.MaxZ) / 2
	local wide, deep = deck.MaxX - deck.MinX, deck.MaxZ - deck.MinZ
	local floor = s.box(v3(midX, -deck.Thick / 2, midZ), v3(wide, deck.Thick, deep), "Deck")
	floor.name = "Deck"
	floor.solid = true

	-- Flat inlays: each layer is a bit higher than the one below, so nothing flickers.
	local function inlay(shape: string, x: number, z: number, w: number, d: number, top: number, color: string, yaw: number?)
		local at, size = v3(x, top - 0.1, z), v3(w, 0.2, d)
		local spec = if shape == "box" then s.box(at, size, color, v3(0, yaw or 0, 0)) else s.cyl(at, w, 0.2, color)
		spec.name = "Inlay"
	end
	inlay("box", path.X, (path.Back + deck.MaxZ) / 2, path.Width, deck.MaxZ - path.Back, 0.05, "Path")
	inlay("disc", spawn.X, spawn.Z, spawn.Size * 1.55, 0, 0.1, "Sky")
	for i, z in { -40, -36.5, -33 } do -- arrows to the tower
		local color = pick(TOYS, i + 2)
		inlay("box", path.X - 1.5, z, 4, 1, 0.1, color, -34)
		inlay("box", path.X + 1.5, z, 4, 1, 0.1, color, 34)
	end
	for i = 0, 4 do
		for _, side in { -1, 1 } do
			inlay("disc", path.X + side * (path.Width / 2 - 0.9), -41 + i * 2.6, 1, 0, 0.1, "Gold")
		end
	end
	local places = lobby.Places
	inlay("disc", places.Stall.X - 0.5, places.Stall.Z, 14, 0, 0.05, "Mint")
	inlay("disc", places.StampStand.X, places.StampStand.Z, 7.5, 0, 0.1, "Grape")
	inlay("disc", places.Display.X, places.Display.Z, 11.5, 0, 0.05, "Grape")
	inlay("box", -48, places.Pedestals.Z, 11, 33, 0.05, "SkyPale")
	local practice = Layout.practice()
	inlay("box", (practice.step.x0 + practice.third.x1) / 2, lobby.Practice.Z, practice.third.x1 - practice.step.x0 + 1, 11, 0.05, "SkyPale")
	for i, spot in { { 20, -40, 3 }, { 33, -44, 2 }, { 46, -39, 4 }, { 14, -65, 3 }, { 34, -66, 4 }, { 56, -65, 2.4 }, { -38, -70, 2.4 }, { -26, -69, 3 } } do
		inlay("disc", spot[1], spot[2], spot[3], 0, 0.05, pick(TOYS, i))
	end

	-- Striped roll around the deck, open where the path meets the tower.
	local roll = 1
	local function edge(x0: number, z0: number, x1: number, z1: number)
		local length = math.abs(x1 - x0) + math.abs(z1 - z0)
		local count = math.max(1, math.floor(length / 12 + 0.5))
		for i = 1, count do
			local t = (i - 0.5) / count
			local rot = if z0 == z1 then LYING_X else LYING_Z
			local spec = s.cyl(v3(x0 + (x1 - x0) * t, 0, z0 + (z1 - z0) * t), roll, length / count, pick({ "Gold", "Cream" }, i), rot)
			spec.name = "Rim"
		end
		s.ball(v3(x0, 0, z0), roll * 1.5, "Sky").name = "Rim"
	end
	local x0, x1, z0, z1 = deck.MinX + 0.75, deck.MaxX - 0.75, deck.MinZ + 0.75, deck.MaxZ - 0.75
	local half = path.Width / 2 + 1
	edge(x0, z0, x1, z0)
	edge(x1, z0, x1, z1)
	edge(x1, z1, path.X + half, z1)
	edge(x0, z1, path.X - half, z1)
	edge(x0, z0 + 1, x0, z1 - 1)
	return s.list
end

local FENCE_COUNT = 16
local function fenceSpot(i: number): (number, string)
	return lobby.Deck.MinX + 4 + (i - 1) * 8, pick(TOYS, i)
end

-- Crayons standing along the back edge.
function Pieces.Fence(): { Spec }
	local s = sheet()
	local deck = lobby.Deck
	for i = 1, FENCE_COUNT do
		local x, color = fenceSpot(i)
		local tall = 3.4 + (i * 7 % 5) * 0.35
		local crayon = s.cyl(v3(x, tall / 2, deck.MinZ + 1.8), 1.2, tall, color)
		crayon.solid = true
		crayon.keep = true
		s.cyl(v3(x, tall * 0.72, deck.MinZ + 1.8), 1.26, 0.5, "Cream")
		s.cyl(v3(x, tall + 0.25, deck.MinZ + 1.8), 0.8, 0.5, color)
		s.ball(v3(x, tall + 0.55, deck.MinZ + 1.8), 0.6, color)
	end
	return s.list
end

---- Gate, stall, stamp stand ----

function Pieces.Gate(): { Spec }
	local s = sheet()
	local radius, base = 9.6, 8
	for _, side in { -1, 1 } do
		for i = 1, 4 do -- stacked toy drums
			s.cyl(v3(side * radius, i * 2 - 1, 0), if i % 2 == 0 then 1.9 else 2.3, 2, pick({ "Grape", "Gold" }, i)).solid = true
		end
		s.ball(v3(side * 6.1, base + radius - 1, 0), 1.4, "Gold")
	end
	local count = 9
	for i = 1, count do
		local angle = math.pi * (i - 0.5) / count
		local at = v3(math.cos(angle) * radius, base + math.sin(angle) * radius, 0)
		s.box(at, v3(2, math.pi * radius / count + 0.3, 1.9), pick({ "Sky", "Cream", "Mint" }, i), v3(0, 0, math.deg(angle)))
	end
	s.box(v3(0, base + radius, -1.2), v3(9.4, 2.9, 0.6), "Gold")
	s.box(v3(0, base + radius, -1.4), v3(8.8, 2.3, 0.6), "Cream").text = { words = "탑 입구", color = "Ink" }
	return s.list
end

function Pieces.Stall(): { Spec }
	local s = sheet()
	s.box(v3(0, 0.15, 0.2), v3(10, 0.3, 6), "Wood").solid = true
	local counter = s.box(v3(0, 1.6, -1.6), v3(9, 2.8, 1.6), "Cream")
	counter.name = "Counter"
	counter.solid = true
	counter.tag = "WT_Stall"
	counter.socket = "Prompt"
	counter.light = { range = 16, brightness = 0.8 }
	counter.prompt = { open = "Shop", object = "상점", action = "열기" }
	for i = 1, 6 do -- round front of the counter
		s.cyl(v3(-3.75 + (i - 1) * 1.5, 1.5, -2.35), 1.5, 2.5, pick(STRIPES, i))
	end
	s.box(v3(0, 3.1, -1.9), v3(9.8, 0.3, 2.7), "Gold").solid = true
	for _, side in { -1, 1 } do
		s.cyl(v3(side * 4.6, 3.8, -2.8), 0.45, 7.3, "Wood").solid = true
		s.cyl(v3(side * 4.6, 4.3, 2.6), 0.45, 8.6, "Wood").solid = true
	end
	for i = 1, 5 do -- awning strips with a round end each
		local x, color = -4.2 + (i - 1) * 2.1, pick(STRIPES, i)
		s.box(v3(x, 8.1, -0.4), v3(2.1, 0.25, 7.2), color, v3(-15, 0, 0))
		s.cyl(v3(x, 7.15, -3.9), 2.1, 0.25, color, LYING_Z)
	end
	-- goods: things that hint at looks, on the counter and on the shelf behind it
	for i, x in { -3.4, -2, 2.4 } do
		s.cyl(v3(x, 3.75, -1.7), 0.95, 1, "SkyPale")
		s.ball(v3(x, 4.4, -1.7), 0.75, pick({ "Grape", "Mint", "Gold" }, i))
	end
	s.box(v3(0, 4.2, 2.3), v3(8.6, 0.3, 1.3), "Wood")
	for i = 1, 5 do
		local x = -3.4 + (i - 1) * 1.7
		if i % 2 == 0 then
			s.cyl(v3(x, 5.1, 2.3), 1.3, 0.5, pick(TOYS, i), LYING_Z)
		else
			s.ball(v3(x, 4.95, 2.3), 1.2, pick(TOYS, i))
		end
	end
	s.box(v3(-1, 10, -1.6), v3(6, 2.1, 0.5), "Grape")
	s.box(v3(-1, 10, -1.75), v3(5.4, 1.6, 0.5), "Cream").text = { words = "상점", color = "Ink" }
	s.cyl(v3(3, 10.2, -1.7), 3, 0.5, "Gold", LYING_Z) -- a coin
	s.cyl(v3(3, 10.2, -1.8), 2.2, 0.5, "Cream", LYING_Z)
	s.box(v3(3, 10.2, -1.95), v3(0.5, 1.2, 0.5), "Gold")
	return s.list
end

function Pieces.StampStand(): { Spec }
	local s = sheet()
	s.cyl(v3(0, 0.2, 0), 5, 0.4, "Gold").solid = true
	s.cyl(v3(0, 4.4, 1.6), 0.8, 8, "Sky").solid = true -- post with an arm that holds the stamp
	s.ball(v3(0, 8.4, 1.6), 1.2, "Gold")
	s.cyl(v3(0, 8.4, 0.2), 0.6, 2.8, "Sky", LYING_Z)
	s.ball(v3(0, 8.4, -1.1), 0.9, "Gold")
	s.ball(v3(0, 7.5, -1.1), 1.7, "Grape") -- the stamp: grip, neck, body, pad
	s.cyl(v3(0, 6.5, -1.1), 0.9, 1.2, "Grape")
	s.cyl(v3(0, 5.6, -1.1), 2.8, 0.8, "Grape")
	s.cyl(v3(0, 5.05, -1.1), 2.5, 0.35, "Mint")
	s.cyl(v3(0, 1.4, -0.5), 1.4, 2.2, "Cream").solid = true
	local desk = s.box(v3(0, 2.7, -0.7), v3(4, 0.35, 2.8), "Wood", v3(-20, 0, 0))
	desk.name = "Desk"
	desk.solid = true
	desk.tag = "WT_StampStand"
	desk.socket = "Prompt"
	desk.prompt = { open = "Attendance", object = "출석 도장", action = "찍기" }
	s.box(v3(0, 2.92, -0.78), v3(3.2, 0.1, 2.1), "Cream", v3(-20, 0, 0))
	s.cyl(v3(-0.7, 2.99, -0.8), 1.1, 0.1, "Mint", v3(-20, 0, 0))
	s.cyl(v3(0.7, 2.99, -0.8), 1.1, 0.1, "SkyPale", v3(-20, 0, 0))
	s.box(v3(0, 9.9, 1.6), v3(3.6, 1.7, 0.4), "Cream").text = { words = "출석", color = "Ink" }
	return s.list
end

---- Cosmetics display ----

-- A jointed doll caught in mid-stride on a round stage.
function Pieces.Display(): { Spec }
	local s = sheet()
	s.cyl(v3(0, 0.25, 0), 8, 0.5, "Gold").solid = true
	s.cyl(v3(0, 0.75, 0), 6.6, 0.5, "Cream").solid = true
	s.cyl(v3(0, 2, 0.3), 0.25, 2.2, "Silver")
	s.cyl(v3(0, 4.3, 0), 1.5, 1.5, "SkyPale", v3(-12, 0, 0))
	s.ball(v3(0, 5, -0.15), 1.7, "SkyPale")
	s.ball(v3(0, 3.5, 0.15), 1.45, "Sky")
	s.ball(v3(0, 6.6, -0.5), 1.7, "Cream")
	local function limb(x: number, y: number, z: number, tilt: number, length: number, color: string)
		s.cyl(v3(x, y, z), 0.5, length, color, v3(tilt, 0, 0))
		-- the low end of the limb
		local rad = math.rad(tilt)
		s.ball(v3(x, y - math.cos(rad) * length / 2, z - math.sin(rad) * length / 2), 0.75, "Grape")
	end
	limb(0.45, 2.6, -0.55, 38, 2.1, "Sky")
	limb(-0.45, 2.7, 0.95, -48, 2.1, "Sky")
	limb(1.05, 4.6, 0.6, -55, 1.9, "SkyPale")
	limb(-1.05, 4.6, -0.75, 60, 1.9, "SkyPale")
	local spot = s.box(v3(0, 4.3, 0), v3(0.2, 0.2, 0.2), "Cream")
	spot.name = "Spot"
	spot.hidden = true
	spot.tag = "WT_Display"
	spot.facing = "Direction"
	spot.light = { range = 12, brightness = 0.7 }
	return s.list
end

---- Boards and pedestals ----

function Pieces.Board(variant: number?): { Spec }
	local s = sheet()
	local size, high, bottom = lobby.Board.Width, lobby.Board.Height, lobby.Board.Bottom
	local middle, top = bottom + high / 2, bottom + high
	local board = s.box(v3(0, middle, -0.1), v3(size, high, 0.4), "Cream")
	board.name = "Board"
	board.socket = "Face"
	board.solid = true
	board.tag = "WT_Board"
	board.attributes = { Board = if variant == 1 then "finishes" else "weekly" }
	board.light = { range = 18, brightness = 0.6 }
	local colors = if variant == 1 then { "Gold", "Grape" } else { "Mint", "Sky" }
	s.box(v3(0, middle, 0.25), v3(size + 0.9, high + 0.9, 0.3), "Ink")
	for _, side in { -1, 1 } do -- pencils as posts
		local x = side * (size / 2 + 0.8)
		s.cyl(v3(x, top / 2 + 0.3, 0.1), 1.1, top + 0.6, colors[1]).solid = true
		s.cyl(v3(x, top + 0.9, 0.1), 0.8, 0.7, "Wood")
		s.ball(v3(x, top + 1.3, 0.1), 0.6, "Ink")
	end
	s.cyl(v3(0, top + 0.35, 0.1), 0.8, size + 0.6, colors[2], LYING_X)
	s.cyl(v3(0, bottom - 0.35, 0.1), 0.8, size + 0.6, colors[2], LYING_X)
	if variant == 1 then -- the summit bell
		s.cyl(v3(0, top + 1.2, 0.1), 3, 0.5, "Gold")
		s.cyl(v3(0, top + 2.1, 0.1), 2.1, 1.5, "Gold")
		s.ball(v3(0, top + 2.8, 0.1), 2.1, "Gold")
		s.ball(v3(0, top + 4, 0.1), 0.7, "Grape")
	else -- floors going up
		for i = 1, 4 do
			s.box(v3(-2.4 + (i - 1) * 1.6, top + 0.7 + i * 0.45, 0.1), v3(1.5, i * 0.9, 1), pick(TOYS, i))
		end
	end
	return s.list
end

-- Rank 1 in the middle, 2 and 3 beside it.
local RANKS = { { x = 0, color = "Gold" }, { x = -4.4, color = "Silver" }, { x = 4.4, color = "Wood" } }

function Pieces.Pedestals(): { Spec }
	local s = sheet()
	for rank, row in RANKS do
		local x = row.x
		local height = lobby.PedestalHeights[rank]
		local block = s.box(v3(x, height / 2, 0), v3(3.4, height, 3.4), "Cream")
		block.name = "Pedestal"
		block.solid = true
		block.keep = true
		block.tag = "WT_Pedestal"
		block.attributes = { Rank = rank }
		for _, dx in { -1.7, 1.7 } do
			for _, dz in { -1.7, 1.7 } do
				s.cyl(v3(x + dx, height / 2, dz), 0.6, height, row.color)
			end
		end
		s.cyl(v3(x, height, 0), 2.8, 0.1, row.color)
	end
	return s.list
end

-- A low wall of round-topped blocks behind the boards.
function Pieces.Wall(): { Spec }
	local s = sheet()
	for i = 1, 8 do
		local x, height = -14 + (i - 1) * 4, 5 + (i * 3 % 4) * 0.9
		local color = pick({ "SkyPale", "Grape", "Mint", "Gold" }, i)
		s.box(v3(x, height / 2, 0), v3(3.9, height, 2), color).solid = true
		s.cyl(v3(x, height, 0), 3.9, 1.9, color, LYING_Z)
	end
	return s.list
end

---- Practice course (world x and z, see Layout.practice) ----

function Pieces.Practice(): { Spec }
	local s = sheet()
	local cfg, p = lobby.Practice, Layout.practice()

	local function platform(b: Layout.Block, thick: number, color: string, trim: string)
		local x, z = (b.x0 + b.x1) / 2, (b.z0 + b.z1) / 2
		local spec = s.box(v3(x, b.top - thick / 2, z), v3(b.x1 - b.x0, thick, b.z1 - b.z0), color)
		spec.name = "Platform"
		spec.solid = true
		for _, cx in { b.x0, b.x1 } do -- soft corners, a bit below the top
			for _, cz in { b.z0, b.z1 } do
				s.cyl(v3(cx, b.top - thick / 2 - 0.05, cz), 0.7, thick, trim)
			end
		end
	end
	local function column(x: number, z: number, height: number, width: number, color: string)
		s.cyl(v3(x, height / 2, z), width, height, color).solid = true
		s.cyl(v3(x, 0.4, z), width + 0.8, 0.8, "Cream")
	end
	-- Words face the start of the course (-X).
	local function sign(x: number, z: number, y: number, words: string)
		s.cyl(v3(x, y + 1.7, z), 0.3, 3.4, "Wood")
		s.box(v3(x, y + 4, z), v3(4.6, 1.7, 0.4), "Gold", v3(0, 90, 0))
		s.box(v3(x - 0.1, y + 4, z), v3(4.2, 1.3, 0.4), "Cream", v3(0, 90, 0)).text = { words = words, color = "Ink" }
	end

	platform(p.step, p.step.top, "Gold", "Cream")
	platform(p.first, 1, "Mint", "Cream")
	column(p.first.x0 + 1.8, cfg.Z, p.first.top - 1, 2.4, "Gold")
	column(p.first.x1 - 1.8, cfg.Z, p.first.top - 1, 2.4, "Gold")
	sign(p.first.x1 - 0.6, p.first.z1 - 0.2, p.first.top, "이단 점프")

	platform(p.second, 1, "Sky", "Cream")
	column((p.second.x0 + p.second.x1) / 2, cfg.Z, p.second.top - 1, 3.6, "Mint")
	for i = 1, 3 do -- rings on the column
		s.cyl(v3((p.second.x0 + p.second.x1) / 2, i * 3.2, cfg.Z), 4.4 - i * 0.1, 0.7, "Cream")
	end
	sign(p.second.x1 - 0.6, p.second.z1 - 0.2, p.second.top, "대시")

	platform(p.third, 1.2, "Grape", "Cream")
	for i, x in { p.third.x0 + 2.2, p.third.x1 - 2.2 } do
		column(x, cfg.Z - 2.6, p.third.top - 1.2, 1.8, pick({ "Gold", "Sky" }, i))
		column(x, cfg.Z + 2.6, p.third.top - 1.2, 1.8, pick({ "Sky", "Gold" }, i))
	end
	sign(p.third.x0 + 5.6, p.third.z0 + 0.3, p.third.top, "벽 차기")

	-- Chimney: the wall under the exit ends below it, the other one goes higher so the last kick has a wall.
	local shaft = cfg.Shaft
	local base, exitTop = p.third.top, p.exit.top
	for i, side in { -1, 1 } do
		local top = if side == 1 then exitTop - 1 else exitTop + shaft.Over
		local z = cfg.Z + side * (shaft.Width + shaft.Wall) / 2
		local wall = s.box(v3(p.shaftX, (base + top) / 2, z), v3(shaft.Depth, top - base, shaft.Wall), "Sky")
		wall.name = "Wall"
		wall.solid = true
		wall.wallId = 900 + i
		if side == -1 then
			s.cyl(v3(p.shaftX, top, z), shaft.Depth, shaft.Wall, "Sky", LYING_Z)
		end
	end
	for i, contact in p.kicks do -- where to touch the walls; the last one is the exit
		if i < #p.kicks then
			s.cyl(v3(contact.X, contact.Y + 1, contact.Z), 1.8, 0.1, "Gold", LYING_Z)
		end
	end
	platform(p.exit, 1, "Gold", "Cream")
	column(p.shaftX, p.exit.z1 - 2.2, exitTop - 1, 2.4, "Grape")
	s.cyl(v3(p.exit.x1 - 0.8, exitTop + 3, p.exit.z1 - 0.8), 0.35, 6, "Wood")
	s.ball(v3(p.exit.x1 - 0.8, exitTop + 6.1, p.exit.z1 - 0.8), 0.9, "Gold")
	s.box(v3(p.exit.x1 - 2.6, exitTop + 4.8, p.exit.z1 - 0.8), v3(3.2, 1.8, 0.2), "Mint").text = { words = "성공!", color = "Cream" }
	return s.list
end

---- Small things ----

function Pieces.Lamp(): { Spec }
	local s = sheet()
	for _, spec in { s.cyl(v3(0, 0.3, 0), 1.8, 0.6, "Grape"), s.cyl(v3(0, 3.7, 0), 0.4, 6.4, "Cream") } do
		spec.solid = true
		spec.keep = true
	end
	s.cyl(v3(0, 6.9, 0), 1.2, 0.3, "Grape")
	local bulb = s.ball(v3(0, 7.8, 0), 1.7, "Glow")
	bulb.socket = "Bulb"
	bulb.material = "Neon"
	bulb.light = { range = 20, brightness = 0.9 }
	return s.list
end

function Pieces.Tree(variant: number?): { Spec }
	local s = sheet()
	local round = variant == 1
	local trunk = s.cyl(v3(0, 1.6, 0), 1.1, 3.2, "Wood")
	trunk.solid = true
	trunk.keep = true
	if round then
		s.ball(v3(0, 5, 0), 4.6, "Leaf")
		s.ball(v3(1.3, 6.8, 0.4), 3, "Mint")
		s.ball(v3(-1.4, 6.2, -0.6), 2.6, "Leaf")
	else -- stacked discs
		for i = 1, 4 do
			s.cyl(v3(0, 2.6 + i * 1.3, 0), 6 - i * 1.15, 1, if i % 2 == 0 then "Mint" else "Leaf")
		end
		s.ball(v3(0, 8.6, 0), 1, "Gold")
	end
	return s.list
end

-- A stacking-ring toy.
function Pieces.Rings(): { Spec }
	local s = sheet()
	s.cyl(v3(0, 0.3, 0), 6, 0.6, "Wood").solid = true
	for i = 1, 5 do
		s.cyl(v3(0, 0.1 + i * 1.1, 0), 5.8 - i * 0.75, 1, pick(TOYS, i)).solid = true
	end
	s.ball(v3(0, 6.9, 0), 1.6, "Cream")
	return s.list
end

function Pieces.Letters(): { Spec }
	local s = sheet()
	for i, row in { { -2.2, 1.5, 12 }, { 1.7, 1.5, -18 }, { -0.4, 4.5, 30 } } do
		local block = s.box(v3(row[1], row[2], 0), v3(3, 3, 3), pick(TOYS, i), v3(0, row[3], 0))
		block.solid = true
		block.text = { words = ({ "가", "나", "다" })[i], color = "Cream" }
	end
	return s.list
end

-- Exists only as a template.
function Pieces.Balloons(): { Spec }
	return {}
end

---- Templates of the small pieces ----

-- By kind: the template copies that replace the visible parts of a piece.
Pieces.Copies = {
	Lamp = function(): { Copy }
		return { { template = "Lamp", at = v3(0, 0, 0), paint = { Any = { color = "Cream" }, Bulb = { color = "Glow", material = "Neon" } } } }
	end,
	Tree = function(variant: number?): { Copy }
		local round = variant == 1
		return {
			{
				template = if round then "Tree" else "Tree2",
				spare = "Tree",
				at = v3(0, 0, 0),
				paint = { Any = { color = if round then "Leaf" else "Mint" }, Trunk = { color = "Wood" } },
			},
		}
	end,
	Fence = function(): { Copy }
		local copies: { Copy } = {}
		for i = 1, FENCE_COUNT do
			local x, color = fenceSpot(i)
			table.insert(copies, { template = "Fence", at = v3(x, 0, lobby.Deck.MinZ + 1.8), paint = { Any = { color = color } } })
		end
		return copies
	end,
	Pedestals = function(): { Copy }
		local copies: { Copy } = {}
		for rank, row in RANKS do
			table.insert(copies, {
				template = "Pedestal",
				at = v3(row.x, 0, 0),
				height = lobby.PedestalHeights[rank],
				paint = { Any = { color = row.color } },
			})
		end
		return copies
	end,
	Balloons = function(variant: number?): { Copy }
		local i = variant or 1
		local paint: { [string]: Paint } = { Any = { color = "Cream" } } -- the strings
		for n = 1, 3 do
			paint[`Balloon{n}`] = { color = pick(TOYS, i + n) }
		end
		return { { template = "Balloons", at = v3(0, 0, 0), paint = paint } }
	end,
} :: { [string]: (variant: number?) -> { Copy } }

-- Pieces the plan does not have: they are only built from a template.
function Pieces.extras(): { Layout.Item }
	local items: { Layout.Item } = {}
	for i, row in lobby.Balloons do
		table.insert(items, { name = `Balloons{i}`, kind = "Balloons", cframe = Layout.at(row[1], row[2], row[3]), variant = i })
	end
	return items
end

return Pieces
