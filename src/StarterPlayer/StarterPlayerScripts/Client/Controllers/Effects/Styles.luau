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
