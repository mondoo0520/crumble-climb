--!strict
-- What every plaza piece is made of, as plain data: Builder turns it into parts, Rules and the tests measure it.
-- Local space: the origin is the bottom center on the ground, the front faces -Z. Item.scale comes on top of it.
-- Pieces with a template (Item.template, Pieces.Copies) are stand-ins here, used only when ServerStorage.Templates lacks the model.

local Config = require(game:GetService("ReplicatedStorage").Shared.Config)
local Layout = require(script.Parent.Layout)
local Signs = require(script.Parent.Signs)

local lobby = Config.Lobby

export type Spec = {
	shape: string, -- "box", "cylinder" (its axis is Y), "ball", "wedge" (rises towards +Z) or "dome" (top of a ball)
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
	stay: boolean?, -- stays next to the template as it is
	attributes: { [string]: any }?,
	facing: string?, -- this attribute gets the world direction of the front
	light: { range: number, brightness: number, color: string? }?,
	prompt: { open: string?, object: string, action: string }?, -- open: the window
	text: { words: string, color: string }?, -- on the front face
	sign: { word: string, icon: string, color: string, plan: Signs.Plan }?, -- on the front and the back
	water: number?, -- drops per second that fall from its edge
}
-- One copy of a single template in a piece, see Pieces.Copies.
export type Paint = { color: string, material: string? }
export type Copy = {
	template: string,
	folder: string?, -- in this folder of the templates
	spare: string?, -- used when there is no such template
	at: Vector3, -- bottom center
	height: number?, -- stretched to it
	scale: number?,
	size: Vector3?, -- stretched to it
	parts: number?, -- meshes in it, one if nil
	paint: { [string]: Paint }, -- by part name; Any is for the rest
	tag: string?, -- on every part, with the attributes
	attributes: { [string]: any }?,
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
		wedge = function(at: Vector3, size: Vector3, color: string, rot: Vector3?): Spec
			return add("wedge", at, size, color, rot)
		end,
		dome = function(at: Vector3, size: Vector3, color: string): Spec
			return add("dome", at, size, color)
		end,
	}
end

local Pieces = {}

---- Ground ----

local LAYER = 0.035 -- each flat layer lies this much higher than the one below, so nothing flickers
-- Middle and radius of the round grounds of the zones.
local PADS = { Shop = { -66, -92, 34 }, Style = { 26, -92, 32 }, Stamp = { 94, -162, 32 } }

function Pieces.Ground(): { Spec }
	local s = sheet()
	local deck, middle, spawn = lobby.Deck, lobby.Middle, lobby.Spawn
	local midX, midZ = (deck.MinX + deck.MaxX) / 2, (deck.MinZ + deck.MaxZ) / 2
	local floor = s.box(v3(midX, -deck.Thick / 2, midZ), v3(deck.MaxX - deck.MinX, deck.Thick, deck.MaxZ - deck.MinZ), "Deck")
	floor.name = "Deck"
	floor.solid = true

	local function slab(x: number, z: number, w: number, d: number, layer: number, color: string, yaw: number?): Spec
		local spec = s.box(v3(x, layer * LAYER - 0.1, z), v3(w, 0.2, d), color, v3(0, yaw or 0, 0))
		spec.name = "Inlay"
		return spec
	end
	local function disc(x: number, z: number, width: number, layer: number, color: string): Spec
		local spec = s.cyl(v3(x, layer * LAYER - 0.1, z), width, 0.2, color)
		spec.name = "Inlay"
		return spec
	end
	-- A ring of light around a place with something to press.
	local function glow(x: number, z: number, width: number, color: string)
		disc(x, z, width, 5, "Glow").material = "Neon"
		disc(x, z, width - 1.4, 6, color)
	end

	-- Ways with dashed edges
	for _, way in lobby.Ways :: { any } do
		if way.Bare then
			continue
		end
		local dx, dz = way.X1 - way.X0, way.Z1 - way.Z0
		local length, along = math.abs(dx) + math.abs(dz), dx ~= 0
		local function lay(from: number, long: number, side: number, wide: number, layer: number, color: string)
			local t = from / length
			local x, z = way.X0 + dx * t, way.Z0 + dz * t
			if along then
				slab(x, z + side, long, wide, layer, color)
			else
				slab(x + side, z, wide, long, layer, color)
			end
		end
		lay(length / 2, length, 0, way.Width, 3, "Path")
		local count = math.max(1, math.floor(length / 8 + 0.5))
		for i = 1, count do
			for _, side in { -1, 1 } do
				lay((i - 0.5) / count * length, length / count, side * (way.Width / 2 - 0.7), 1.4, 4, pick({ way.Color, "Cream" }, i))
			end
		end
	end
	for i, z in { -104, -86, -68, -50 } do -- arrows to the tower
		local color = pick({ "Sun", "Gold" }, i)
		slab(spawn.X - 3, z, 8, 2, 4, color, -34)
		slab(spawn.X + 3, z, 8, 2, 4, color, 34)
	end

	-- The round square: rings around the fountain
	local x, z, width = middle.X, middle.Z, middle.Radius * 2
	disc(x, z, width, 5, "GoldPale")
	disc(x, z, width - 4, 6, "Cream")
	disc(x, z, width * 0.6, 7, "MintPale")
	disc(x, z, width * 0.6 - 4, 8, "Cream")
	disc(x, z, 34, 9, "SkyPale")
	for i = 1, 24 do
		local angle = math.rad(i * 15 + 7.5)
		disc(x + math.cos(angle) * width * 0.39, z + math.sin(angle) * width * 0.39, 3.2, 7, pick(TOYS, i))
	end
	disc(spawn.X, spawn.Z, spawn.Size * 1.75, 9, "Sky")
	disc(spawn.X, spawn.Z, spawn.Size * 1.55, 10, "White")

	-- Zones
	local places = lobby.Places
	local shop, style, stamp = PADS.Shop, PADS.Style, PADS.Stamp
	disc(shop[1], shop[2], shop[3] * 2, 1, "Mint")
	disc(shop[1], shop[2], shop[3] * 2 - 5, 2, "MintPale").material = "Plastic" -- has studs like a toy brick
	glow(places.Stall.X, places.Stall.Z, 15, "Mint")
	disc(style[1], style[2], style[3] * 2, 1, "Grape")
	disc(style[1], style[2], style[3] * 2 - 5, 2, "GrapePale").material = "Carpet"
	for _, name in { "DisplayTrail", "DisplayLand", "DisplayDash" } do
		glow((places :: any)[name].X, (places :: any)[name].Z, 11.5, "Grape")
	end
	disc(stamp[1], stamp[2], stamp[3] * 2, 1, "Sky")
	disc(stamp[1], stamp[2], stamp[3] * 2 - 5, 2, "SkyPale")
	for i = -3, 3 do -- a calendar on the floor, some days are stamped
		for j = -3, 3 do
			local dx, dz = i * 8.6 + 2, j * 8.6
			if math.sqrt(dx * dx + dz * dz) < stamp[3] - 8 and (dx > -10 or math.abs(dz) > 12) then
				slab(stamp[1] + dx, stamp[2] + dz, 7.4, 7.4, 3, "White")
				if (i * 3 + j * 5) % 4 == 0 then
					disc(stamp[1] + dx, stamp[2] + dz, 5, 4, "Mint")
				end
			end
		end
	end
	glow(places.StampStand.X, places.StampStand.Z, 14, "Sky")

	-- Practice: a running track
	local P = lobby.Practice
	local zone, sneaker = P.Zone, places.Sneaker
	local trackX, trackZ = (zone.MinX + zone.MaxX) / 2, (zone.MinZ + zone.MaxZ) / 2
	disc(sneaker.X, sneaker.Z, lobby.Podium.Radius * 2 + 12, 1, "Leaf")
	slab(trackX, trackZ, zone.MaxX - zone.MinX, zone.MaxZ - zone.MinZ, 2, "Leaf").material = "Rubber"
	for _, side in { -1, 0, 1 } do
		slab(trackX + 6, P.Z + side * 6.5, zone.MaxX - zone.MinX - 16, 0.6, 3, "Cream")
	end
	for i = 0, 7 do -- start line
		slab(P.StartX - 1.4 - 1.6 * (i % 2), P.Z - 5.6 + i * 1.6, 1.6, 1.6, 4, "White")
	end
	disc(P.Start.X, P.Start.Z, 6, 5, "Sun")
	disc(P.Start.X, P.Start.Z, 4.6, 6, "Cream")
	return s.list
end

-- The raised ground of the boards, with a ramp from the way.
function Pieces.Terrace(): { Spec }
	local s = sheet()
	local t = lobby.Terrace
	local midX, midZ = (t.MinX + t.MaxX) / 2, (t.MinZ + t.MaxZ) / 2
	local function slab(grow: number, low: number, top: number, color: string, solid: boolean)
		local halfX, halfZ, r = (t.MaxX - t.MinX) / 2 + grow, (t.MaxZ - t.MinZ) / 2 + grow, t.Corner + grow
		local y, high = (low + top) / 2, top - low
		s.box(v3(midX, y, midZ), v3(halfX * 2, high, halfZ * 2 - r * 2), color).solid = solid
		for _, side in { -1, 1 } do
			s.box(v3(midX, y, midZ + side * (halfZ - r / 2)), v3(halfX * 2 - r * 2, high, r), color).solid = solid
			for _, corner in { -1, 1 } do
				s.cyl(v3(midX + corner * (halfX - r), y, midZ + side * (halfZ - r)), r * 2, high, color).solid = solid
			end
		end
	end
	slab(2.5, 0, t.Top / 2, "Cream", true)
	slab(0, 0, t.Top, "Gold", true)
	slab(-2, t.Top - 0.1, t.Top + LAYER * 2, "GoldPale", false)
	local ramp = lobby.Ways[4]
	local wedge = s.wedge(v3(t.MaxX + t.Ramp / 2, t.Top / 2, ramp.Z0), v3(ramp.Width, t.Top, t.Ramp), "GoldPale", v3(0, -90, 0))
	wedge.name = "Ramp"
	wedge.solid = true
	local pedestals = lobby.Places.Pedestals
	s.cyl(v3(pedestals.X - 6, t.Top, pedestals.Z), 46, 0.2 + LAYER * 2, "Gold")
	s.cyl(v3(pedestals.X - 6, t.Top, pedestals.Z), 43, 0.2 + LAYER * 4, "Cream")
	return s.list
end

-- Two steps under the sneaker.
function Pieces.Podium(): { Spec }
	local s = sheet()
	local width, top = lobby.Podium.Radius * 2, lobby.Podium.Top
	s.cyl(v3(0, top / 4, 0), width, top / 2, "Leaf").solid = true
	s.cyl(v3(0, top / 2, 0), width - 5, top, "Cream").solid = true
	return s.list
end

function Pieces.Hill(item: Layout.Item): { Spec }
	local s = sheet()
	local radius, height = item.data.radius, item.data.height
	local dome = s.dome(v3(0, height / 2, 0), v3(radius * 2, height, radius * 2), item.data.color)
	dome.name = "Hill"
	dome.solid = not item.far
	return s.list
end

-- A run of fence pieces along X, with one box to bump into.
function Pieces.Fence(item: Layout.Item): { Spec }
	local s = sheet()
	local wall = s.box(v3(0, 2.2, 0), v3(item.data.count * 8, 4.4, 1), "Cream")
	wall.solid = true
	wall.keep = true
	return s.list
end

---- Zone signs ----

local RIM = 0.8 -- frame around the board

-- A round-ended board on two posts, high enough to walk under.
function Pieces.Sign(item: Layout.Item): { Spec }
	local s = sheet()
	local zone = item.data
	local row, color = zone.Sign, zone.Color
	local plan = Signs.plan(zone.Word, row.Glyph)
	local low, high, wide = row.Bottom, plan.height, plan.half * 2
	local y, beam = low + high / 2, low - RIM - 0.4
	for _, side in { -1, 1 } do
		local x = side * row.Span
		s.cyl(v3(x, beam / 2, 0), 2.2, beam, color).solid = true
		s.cyl(v3(x, 0.9, 0), 4, 1.8, "Cream").solid = true
		for i = 1, 3 do
			s.cyl(v3(x, beam * i / 4, 0), 2.8, 1, "Cream")
		end
		s.ball(v3(x, beam, 0), 3, "Gold")
	end
	s.cyl(v3(0, beam, 0), 1.3, row.Span * 2, color, LYING_X)
	s.box(v3(0, y, 0), v3(wide, high + RIM * 2, 1.4), color)
	for _, side in { -1, 1 } do
		s.cyl(v3(side * plan.half, y, 0), high + RIM * 2, 1.4, color, LYING_Z)
		s.cyl(v3(side * plan.half, y, 0), high, 1.8, "Cream", LYING_Z)
	end
	local board = s.box(v3(0, y, 0), v3(wide, high, 1.8), "Cream")
	board.name = "Board"
	board.sign = { word = zone.Word, icon = zone.Icon, color = color, plan = plan }
	board.light = { range = 36, brightness = 1, color = color }
	local gem = s.box(v3(0, low + high + RIM + 2.2, 0), v3(2.4, 2.4, 2.4), "Gold", v3(45, 0, 35.3))
	gem.tag = "WT_Spin"
	gem.attributes = { Speed = 45 }
	return s.list
end

---- Landmarks (stand-ins) ----

local LANDMARKS: { [string]: (any) -> () } = {
	ShopHouse = function(s)
		s.box(v3(0, 8, 0), v3(26, 16, 18), "Cream").solid = true
		s.box(v3(0, 21, 0), v3(28, 10, 20), "Mint").solid = true
		s.box(v3(0, 21.2, 0), v3(4, 10.4, 20.4), "Gold")
		s.ball(v3(-4, 28.5, 0), 6, "Gold")
		s.ball(v3(4, 28.5, 0), 6, "Gold")
	end,
	StyleMirror = function(s)
		s.box(v3(0, 4, 0), v3(20, 8, 12), "Grape").solid = true
		s.cyl(v3(0, 17, 0), 18, 3, "Grape", LYING_Z).solid = true
		s.cyl(v3(0, 17, 0), 15, 3.4, "SkyPale", LYING_Z)
	end,
	Trophy = function(s)
		s.cyl(v3(0, 2.5, 0), 18, 5, "Grape").solid = true
		s.cyl(v3(0, 9, 0), 5, 8, "Gold").solid = true
		s.ball(v3(0, 19, 0), 17, "Gold").solid = true
		s.cyl(v3(0, 26, 0), 17, 3, "Gold")
	end,
	StampCalendar = function(s)
		s.box(v3(0, 11, 2), v3(24, 22, 6), "Sky").solid = true
		s.box(v3(0, 11, -1.1), v3(20, 18, 0.4), "Cream")
		for i = 0, 11 do
			s.box(v3(-7.5 + i % 4 * 5, 5.5 + math.floor(i / 4) * 5, -1.4), v3(3.6, 3.6, 0.4), if i < 5 then "Mint" else "White")
		end
	end,
	Sneaker = function(s)
		s.cyl(v3(0, 1.5, 0), 15, 3, "Cream").solid = true
		s.box(v3(0, 9, 0), v3(10, 3, 20), "White").solid = true
		s.box(v3(0, 13, 1), v3(9.4, 5, 17), "Sun")
		s.box(v3(0, 17, 5), v3(9, 6, 8), "Sun")
	end,
	Fountain = function(s)
		s.cyl(v3(0, 2, 0), 18, 4, "Cream").solid = true
		s.cyl(v3(0, 4, 0), 16, 0.4, "Sky")
		s.cyl(v3(0, 8, 0), 3.5, 16, "Cream").solid = true
		s.cyl(v3(0, 10.5, 0), 13, 1.4, "SkyPale")
		s.cyl(v3(0, 15.5, 0), 8.6, 1.4, "SkyPale")
		s.ball(v3(0, 18.5, 0), 5, "Gold")
	end,
}

function Pieces.Landmark(item: Layout.Item): { Spec }
	local s = sheet()
	LANDMARKS[item.data.look](s)
	return s.list
end

-- Unseen discs at the bowls of the fountain.
function Pieces.Water(): { Spec }
	local s = sheet()
	for _, row in lobby.Water do
		local bowl = s.cyl(v3(0, row.Y, 0), row.Radius * 2, 0.4, "SkyPale")
		bowl.hidden = true
		bowl.tag = "WT_Flow"
		bowl.water = row.Rate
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

-- A jointed doll caught in mid-stride on a round stage. It shows the looks of one slot.
function Pieces.Display(item: Layout.Item): { Spec }
	local s = sheet()
	s.cyl(v3(0, 0.25, 0), 8, 0.5, item.data.color).solid = true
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
	spot.attributes = { Slot = item.data.slot }
	spot.facing = "Direction"
	spot.light = { range = 12, brightness = 0.7 }
	return s.list
end

---- Boards and pedestals ----

function Pieces.Board(item: Layout.Item): { Spec }
	local s, variant = sheet(), item.variant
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

---- Practice course (world x and z, see Layout.practice) ----

function Pieces.Practice(): { Spec }
	local s = sheet()
	local cfg, p = lobby.Practice, Layout.practice()
	local steps = 0

	-- The attribute Step counts the platforms from the start (the lesson of new players follows it).
	local function platform(b: Layout.Block, thick: number, color: string, trim: string)
		steps += 1
		local x, z = (b.x0 + b.x1) / 2, (b.z0 + b.z1) / 2
		local spec = s.box(v3(x, b.top - thick / 2, z), v3(b.x1 - b.x0, thick, b.z1 - b.z0), color)
		spec.name = "Platform"
		spec.solid = true
		spec.attributes = { Step = steps }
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

-- A little post with the prompt that starts the lesson again. Client.Controllers.Tutorial answers it.
function Pieces.Lesson(): { Spec }
	local s = sheet()
	s.cyl(v3(0, 0.2, 0), 2.6, 0.4, "Cream")
	s.cyl(v3(0, 1.6, 0), 0.6, 3.2, "Sun").solid = true
	s.box(v3(0, 4, 0), v3(4.4, 2, 0.5), "Sun")
	s.box(v3(0, 4, -0.1), v3(3.9, 1.5, 0.5), "Cream").text = { words = "안내", color = "Ink" }
	local spot = s.box(v3(0, 3, 0), v3(1, 1, 1), "Cream")
	spot.name = "Lesson"
	spot.hidden = true
	spot.tag = "WT_Lesson"
	spot.prompt = { object = "연습", action = "안내 다시 보기" }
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

function Pieces.Tree(item: Layout.Item): { Spec }
	local s = sheet()
	local round = item.variant == 1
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

function Pieces.Balloons(item: Layout.Item): { Spec }
	local s = sheet()
	for n, at in { v3(-1.4, 7, 0), v3(1.4, 7.4, 0), v3(0, 9, 0) } do
		s.ball(at, 2.4, pick(TOYS, (item.variant or 1) + n))
	end
	return s.list
end

-- A big tree in a round bed of flowers. The rim is low enough to run over.
function Pieces.Planter(item: Layout.Item): { Spec }
	local s = sheet()
	local rim, bed = s.cyl(v3(0, 0.25, 0), 13, 0.5, "Cream"), s.cyl(v3(0, 0.45, 0), 11.4, 0.7, "Leaf")
	rim.solid, rim.stay, bed.stay = true, true, true
	for i = 1, 10 do
		local angle = math.rad(i * 36)
		s.ball(v3(math.cos(angle) * 4.4, 1.2, math.sin(angle) * 4.4), 1.6, pick(item.data.flowers, i)).stay = true
	end
	local trunk = s.cyl(v3(0, 4, 0), 2.4, 8, "Wood")
	trunk.solid, trunk.keep = true, true
	s.ball(v3(0, 12, 0), 10, "Leaf")
	return s.list
end

function Pieces.Tub(item: Layout.Item): { Spec }
	local s = sheet()
	s.cyl(v3(0, 0.8, 0), 3, 1.6, pick(TOYS, item.variant or 1)).solid = true
	s.cyl(v3(0, 1.5, 0), 3.4, 0.4, "Cream")
	for i = 1, 3 do
		local angle = math.rad(i * 120)
		s.ball(v3(math.cos(angle) * 0.8, 2.2, math.sin(angle) * 0.8), 1.5, pick(item.data.flowers, i + (item.variant or 1)))
	end
	return s.list
end

function Pieces.Bench(item: Layout.Item): { Spec }
	local s = sheet()
	s.box(v3(0, 1.9, 0), v3(7, 0.7, 2.6), "Wood").solid = true
	for _, side in { -1, 1 } do
		s.cyl(v3(side * 2.4, 0.8, 0), 1.8, 1.6, pick(TOYS, item.variant or 1)).solid = true
	end
	return s.list
end

-- A present that turns on a low plate.
function Pieces.Gift(item: Layout.Item): { Spec }
	local s = sheet()
	s.cyl(v3(0, 0.25, 0), 8, 0.5, "Cream").solid = true
	local body = s.cyl(v3(0, 3, 0), 5.4, 5, "Cream")
	body.solid, body.hidden = true, true
	local color = pick({ "Grape", "Sky", "Sun" }, item.variant or 1)
	for _, part in {
		s.box(v3(0, 3.4, 0), v3(5, 5, 5), color),
		s.box(v3(0, 3.4, 0), v3(5.2, 5.2, 1.2), "GoldPale"),
		s.box(v3(0, 3.4, 0), v3(1.2, 5.2, 5.2), "GoldPale"),
	} do
		part.tag = "WT_Spin"
		part.attributes = { Speed = 25 }
	end
	s.ball(v3(0, 6.6, 0), 1.9, "GoldPale")
	return s.list
end

function Pieces.Flag(item: Layout.Item): { Spec }
	local s = sheet()
	s.cyl(v3(1.2, 4, 0), 0.4, 8, "Cream")
	s.box(v3(0, 7, 0), v3(2.4, 1.6, 0.2), item.data.color)
	return s.list
end

-- A toy of the tower as a statue.
function Pieces.Toy(item: Layout.Item): { Spec }
	local s = sheet()
	local size = (lobby.Props :: any)[item.data.template]
	local body = s.box(v3(0, size[2] / 2, 0), v3(size[1], size[2], size[3]), item.data.color)
	body.solid, body.keep = not item.far, not item.far
	return s.list
end

function Pieces.Cloud(item: Layout.Item): { Spec }
	local s = sheet()
	local wide = item.data.width
	s.box(v3(0, wide * 0.11, 0), v3(wide, wide * 0.22, wide * 0.6), "White")
	return s.list
end

---- Templates of the small pieces ----

-- By kind: the template copies that replace the visible parts of a piece.
Pieces.Copies = {
	Lamp = function(): { Copy }
		return { { template = "Lamp", at = v3(0, 0, 0), paint = { Any = { color = "Cream" }, Bulb = { color = "Glow", material = "Neon" } } } }
	end,
	Tree = function(item: Layout.Item): { Copy }
		local round = item.variant == 1
		return {
			{
				template = if round then "Tree" else "Tree2",
				spare = "Tree",
				at = v3(0, 0, 0),
				parts = 2,
				paint = { Any = { color = if round then "Leaf" else "Mint" }, Trunk = { color = "Wood" } },
			},
		}
	end,
	Planter = function(): { Copy }
		local paint = { Any = { color = "Leaf" }, Trunk = { color = "Wood" } } :: { [string]: Paint }
		return { { template = "Tree", at = v3(0, 0.4, 0), scale = 2, parts = 2, paint = paint } }
	end,
	Fence = function(item: Layout.Item): { Copy }
		local copies: { Copy } = {}
		local count = item.data.count
		for i = 1, count do
			local at = v3((i - (count + 1) / 2) * 8, 0, 0)
			table.insert(copies, { template = "Fence", at = at, paint = { Any = { color = pick(TOYS, i) } } })
		end
		return copies
	end,
	Flag = function(item: Layout.Item): { Copy }
		local scale = item.scale or 1
		return {
			{
				template = "GoalFlag",
				folder = "Tower",
				at = v3(0, 0, 0),
				paint = { Any = { color = item.data.color } },
				tag = "WT_Sway",
				attributes = { Angle = 16, Period = 3.4, Hinge = 1.2 * scale }, -- the pole is at the +X end
			},
		}
	end,
	Toy = function(item: Layout.Item): { Copy }
		return { { template = item.data.template, folder = "Tower", at = v3(0, 0, 0), paint = { Any = { color = item.data.color } } } }
	end,
	Cloud = function(item: Layout.Item): { Copy }
		local wide = item.data.width
		return {
			{
				template = "Skin_Cloud",
				folder = "Tower",
				at = v3(0, 0, 0),
				size = v3(wide, wide * 0.22, wide * 0.6),
				paint = { Any = { color = "White" } },
				tag = "WT_Bob",
				attributes = { Height = 5, Period = 14 + (item.variant or 1), Far = true },
			},
		}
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
	Balloons = function(item: Layout.Item): { Copy }
		local i = item.variant or 1
		local paint: { [string]: Paint } = { Any = { color = "Cream" } } -- the strings
		for n = 1, 3 do
			paint[`Balloon{n}`] = { color = pick(TOYS, i + n) }
		end
		local motion = { Height = 0.5, Period = 3 + i * 0.4 }
		return { { template = "Balloons", at = v3(0, 0.6, 0), parts = 4, paint = paint, tag = "WT_Bob", attributes = motion } }
	end,
} :: { [string]: (item: Layout.Item) -> { Copy } }

return Pieces
