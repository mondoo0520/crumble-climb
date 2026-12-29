--!strict
-- Effect looks by cosmetic id. The shop (M3) sells these ids; a new look is one more row.
-- A style changes color, thickness and dust only. Size limits and timing come from Config.Effects,
-- so no style is wider, longer or easier to play with than another.
-- Red hues stay out: they mean hazard.

export type Style = {
	color: ColorSequence, -- band: tail to head
	ringWidth: number, -- share of Config width, at most 1
	bandTail: number, -- tail width as a share of the head width, at most 1
	opacity: number,
	glow: number, -- LightEmission
	dustTexture: string,
	dustSize: NumberSequence,
	dustDrag: Vector3, -- acceleration: down for grit, up for bubbles
	ringDust: number, -- extra particles on a double jump
	bandDust: number, -- extra particles at the start of a dash
}

-- Textures that ship with the engine.
local SMOKE = "rbxasset://textures/particles/smoke_main.dds"
local SPARKLE = "rbxasset://textures/particles/sparkles_main.dds"

local function blend(from: Color3, to: Color3): ColorSequence
	return ColorSequence.new(from, to)
end

local DEFAULT: Style = {
	color = blend(Color3.fromRGB(190, 225, 255), Color3.fromRGB(255, 255, 255)),
	ringWidth = 0.8,
	bandTail = 0.3,
	opacity = 0.55,
	glow = 0.2,
	dustTexture = SMOKE,
	dustSize = NumberSequence.new(0.5, 1.1),
	dustDrag = Vector3.new(0, 2, 0),
	ringDust = 0,
	bandDust = 0,
}

-- Default look with other colors (tail to head) and the listed changes.
local function look(colors: { Color3 }, changes: { [string]: any }): Style
	local style: any = table.clone(DEFAULT)
	for key, value in changes do
		style[key] = value
	end
	local points = {}
	for i, color in colors do
		table.insert(points, ColorSequenceKeypoint.new((i - 1) / (#colors - 1), color))
	end
	style.color = ColorSequence.new(points)
	return style
end

local rgb = Color3.fromRGB
local UP = Vector3.new(0, 12, 0)
local DOWN = Vector3.new(0, -20, 0)
local FLOAT = Vector3.new(0, 1, 0)
local PUFF = NumberSequence.new(0.7, 1.5)
local GRAIN = NumberSequence.new(0.4, 0.15)
local FLAKE = NumberSequence.new(0.65, 0.3)

local STYLES: { [string]: Style } = {
	default = DEFAULT,
	-- Soda: mint to violet, thin lines, small bubbles that rise.
	soda_pop = {
		color = blend(Color3.fromRGB(150, 120, 255), Color3.fromRGB(110, 255, 215)),
		ringWidth = 0.55,
		bandTail = 0.8,
		opacity = 0.7,
		glow = 0.4,
		dustTexture = SPARKLE,
		dustSize = NumberSequence.new(0.35, 0.1),
		dustDrag = Vector3.new(0, 14, 0),
		ringDust = 5,
		bandDust = 0,
	},
	-- Gold leaf: amber, thick ring, a pointed band that sheds falling flakes.
	gold_leaf = {
		color = blend(Color3.fromRGB(255, 190, 40), Color3.fromRGB(255, 245, 190)),
		ringWidth = 1,
		bandTail = 0,
		opacity = 0.75,
		glow = 0.6,
		dustTexture = SPARKLE,
		dustSize = NumberSequence.new(0.55, 0.2),
		dustDrag = Vector3.new(0, -18, 0),
		ringDust = 0,
		bandDust = 6,
	},

	-- Trails: ring of the double jump and dust of the wall kick.
	pudding = look({ rgb(200, 130, 40), rgb(255, 235, 150) }, { ringWidth = 1, opacity = 0.7, dustSize = PUFF }),
	clover = look(
		{ rgb(40, 140, 70), rgb(170, 240, 130) },
		{ ringWidth = 0.7, opacity = 0.7, dustTexture = SPARKLE, dustSize = FLAKE, dustDrag = DOWN, ringDust = 4 }
	),
	rain = look(
		{ rgb(30, 90, 200), rgb(110, 180, 255) },
		{ ringWidth = 0.45, opacity = 0.8, dustTexture = SPARKLE, dustSize = GRAIN, dustDrag = DOWN, ringDust = 8 }
	),
	grape = look({ rgb(110, 40, 190), rgb(215, 140, 255) }, { ringWidth = 1, opacity = 0.8, glow = 0.35, dustSize = PUFF }),
	cotton = look(
		{ rgb(120, 200, 255), rgb(255, 170, 220) },
		{ ringWidth = 0.9, opacity = 0.65, dustSize = PUFF, dustDrag = FLOAT, ringDust = 5 }
	),
	night = look(
		{ rgb(40, 45, 110), rgb(255, 240, 180) },
		{ ringWidth = 0.6, opacity = 0.8, dustTexture = SPARKLE, dustSize = FLAKE, dustDrag = FLOAT, ringDust = 7 }
	),
	aurora = look(
		{ rgb(60, 255, 160), rgb(70, 190, 255), rgb(190, 90, 255) },
		{ ringWidth = 1, opacity = 0.75, glow = 0.8, dustDrag = UP, dustTexture = SPARKLE, dustSize = FLAKE, ringDust = 6 }
	),
	vip_ribbon = look(
		{ rgb(0, 130, 110), rgb(255, 215, 90) },
		{ ringWidth = 1, opacity = 0.8, glow = 0.5, dustTexture = SPARKLE, dustSize = FLAKE, dustDrag = DOWN, ringDust = 6 }
	),
	moon_trail = look(
		{ rgb(110, 95, 200), rgb(250, 240, 255) },
		{ ringWidth = 0.7, opacity = 0.8, glow = 0.7, dustTexture = SPARKLE, dustSize = GRAIN, dustDrag = UP, ringDust = 7 }
	),
	firefly_trail = look(
		{ rgb(25, 60, 50), rgb(220, 255, 70) },
		{ ringWidth = 0.4, opacity = 0.85, glow = 0.7, dustTexture = SPARKLE, dustSize = GRAIN, dustDrag = UP, ringDust = 8 }
	),

	-- Dashes: the band and what it sheds.
	pencil = look({ rgb(50, 50, 60), rgb(150, 150, 165) }, { bandTail = 0.6, opacity = 0.75, glow = 0 }),
	lemon = look({ rgb(170, 220, 30), rgb(255, 250, 110) }, { bandTail = 0, opacity = 0.8, glow = 0.6 }),
	jellyfish = look({ rgb(70, 220, 230), rgb(225, 170, 255) }, { bandTail = 1, opacity = 0.6, glow = 0.4, dustDrag = UP, bandDust = 5 }),
	peacock = look(
		{ rgb(60, 60, 200), rgb(0, 160, 170), rgb(120, 230, 90) },
		{ bandTail = 1, opacity = 0.8, glow = 0.35, dustTexture = SPARKLE, dustSize = FLAKE, dustDrag = DOWN, bandDust = 7 }
	),
	moon_dash = look(
		{ rgb(110, 90, 210), rgb(235, 225, 255) },
		{ bandTail = 0.2, opacity = 0.8, glow = 0.7, dustTexture = SPARKLE, dustSize = GRAIN, dustDrag = UP, bandDust = 6 }
	),
	firefly_dash = look(
		{ rgb(20, 80, 60), rgb(200, 255, 60) },
		{ bandTail = 0.4, opacity = 0.85, glow = 0.7, dustTexture = SPARKLE, dustSize = GRAIN, dustDrag = FLOAT, bandDust = 8 }
	),

	-- Landings: the puff at the feet.
	chalk = look({ rgb(120, 220, 170), rgb(240, 255, 225) }, { dustSize = PUFF, dustDrag = FLOAT }),
	leaves = look({ rgb(185, 110, 30), rgb(235, 180, 60) }, { glow = 0, dustTexture = SPARKLE, dustSize = FLAKE, dustDrag = DOWN }),
	puddle = look({ rgb(40, 120, 230), rgb(150, 220, 255) }, { dustTexture = SPARKLE, dustSize = GRAIN, dustDrag = Vector3.new(0, -40, 0) }),
	star_candy = look(
		{ rgb(255, 140, 215), rgb(255, 255, 255), rgb(120, 210, 255) },
		{ glow = 0.4, dustTexture = SPARKLE, dustSize = NumberSequence.new(0.8, 0.4), dustDrag = DOWN }
	),
	moon_land = look({ rgb(160, 140, 240), rgb(250, 240, 255) }, { glow = 0.7, dustTexture = SPARKLE, dustSize = FLAKE, dustDrag = UP }),
	firefly_land = look({ rgb(40, 120, 60), rgb(220, 255, 70) }, { glow = 0.7, dustTexture = SPARKLE, dustSize = GRAIN, dustDrag = UP }),
}

local Styles = {}

-- Empty and unknown ids fall back to the default look.
function Styles.get(id: unknown): Style
	return if type(id) == "string" then STYLES[id] or DEFAULT else DEFAULT
end

function Styles.has(id: string): boolean
	return STYLES[id] ~= nil
end

return Styles
