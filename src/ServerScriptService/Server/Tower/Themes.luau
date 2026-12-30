--!strict
-- Tower looks: which color and material every surface gets on floor 1..Floors and on the summit (Floors + 1).
-- Pure data. Surfaces are picked by luminance, so tops read equally bright whatever the hue is.
-- Hazard hues stay in the red family in every theme: players learn one danger color.

export type Surface = { color: Color3, material: Enum.Material, transparency: number? }
-- Same shape as Builder.Theme (repeated here so this module stays free of game services).
export type Theme = {
	plate: Surface,
	trim: Surface,
	start: Surface,
	goal: Surface,
	exitStep: Surface,
	platform: Surface,
	wall: Surface,
	hazard: Surface,
	bouncer: Surface,
	warn: Surface,
	gate: Surface,
	bell: Surface,
	bellFrame: Surface,
}

type Tone = { sat: number, lum: number, material: Enum.Material }
type Spec = {
	name: string,
	hues: { number }, -- one per floor, the last one is the summit
	hazardHue: number,
	plate: Tone,
	trim: Tone,
	platform: Tone,
	wall: Tone & { hue: number? }, -- no hue: follows the floor
	lighting: { [string]: any },
}

local M = Enum.Material
local BOUNCER_HUE = 0.5 -- floors stay away from it
local WARN_HUE = 0.07
local CREAM_HUE = 0.14

local SPECS: { Spec } = {
	{
		name = "장난감 상자", -- toy box: clear day, clean plastic
		hues = { 0.60, 0.14, 0.75, 0.33, 0.66, 0.20, 0.84, 0.40, 0.13 },
		hazardHue = 0,
		plate = { sat = 0.65, lum = 0.13, material = M.SmoothPlastic },
		trim = { sat = 0.7, lum = 0.27, material = M.SmoothPlastic },
		platform = { sat = 0.6, lum = 0.55, material = M.SmoothPlastic },
		wall = { sat = 0.4, lum = 0.18, material = M.Concrete },
		lighting = {
			ClockTime = 14,
			Brightness = 3,
			ExposureCompensation = 0,
			Ambient = Color3.fromRGB(125, 125, 135),
			OutdoorAmbient = Color3.fromRGB(150, 155, 165), -- every floor lies in the shadow of the next one
			ColorShift_Top = Color3.fromRGB(0, 0, 0),
		},
	},
	{
		name = "해질녘 온실", -- greenhouse at dusk: soft tones, timber walls, warm sun
		hues = { 0.30, 0.42, 0.16, 0.60, 0.25, 0.72, 0.37, 0.82, 0.14 },
		hazardHue = 0.97,
		plate = { sat = 0.45, lum = 0.12, material = M.Slate },
		trim = { sat = 0.4, lum = 0.25, material = M.Wood },
		platform = { sat = 0.4, lum = 0.58, material = M.SmoothPlastic },
		wall = { hue = 0.12, sat = 0.45, lum = 0.14, material = M.WoodPlanks },
		lighting = {
			ClockTime = 17.2,
			Brightness = 2.6,
			ExposureCompensation = 0.1,
			Ambient = Color3.fromRGB(135, 125, 125),
			OutdoorAmbient = Color3.fromRGB(160, 148, 145),
			ColorShift_Top = Color3.fromRGB(35, 20, 5),
		},
	},
	{
		name = "한밤 골목", -- alley at night: dark sky, but plates and walls no darker than by day
		hues = { 0.62, 0.80, 0.40, 0.70, 0.34, 0.58, 0.17, 0.66, 0.14 },
		hazardHue = 0.02,
		plate = { sat = 0.5, lum = 0.13, material = M.Concrete },
		trim = { sat = 0.6, lum = 0.3, material = M.SmoothPlastic },
		platform = { sat = 0.5, lum = 0.6, material = M.SmoothPlastic },
		wall = { hue = 0.64, sat = 0.4, lum = 0.15, material = M.Brick },
		lighting = {
			ClockTime = 20,
			Brightness = 2.4,
			ExposureCompensation = 0.4,
			Ambient = Color3.fromRGB(155, 155, 175),
			OutdoorAmbient = Color3.fromRGB(170, 170, 195),
			ColorShift_Top = Color3.fromRGB(10, 10, 25),
		},
	},
}

local Themes = {}

local function toLinear(c: number): number
	return if c <= 0.04045 then c / 12.92 else ((c + 0.055) / 1.055) ^ 2.4
end

local function toSrgb(c: number): number
	return if c <= 0.0031308 then c * 12.92 else 1.055 * c ^ (1 / 2.4) - 0.055
end

-- A color with this hue and exactly this relative luminance. Saturation drops when the hue cannot get that bright.
local function tint(hue: number, sat: number, lum: number): Color3
	while true do
		local base = Color3.fromHSV(hue, sat, 1)
		local r, g, b = toLinear(base.R), toLinear(base.G), toLinear(base.B)
		local scale = lum / (0.2126 * r + 0.7152 * g + 0.0722 * b)
		if math.max(r, g, b) * scale <= 1 or sat <= 0 then
			return Color3.new(toSrgb(math.min(1, r * scale)), toSrgb(math.min(1, g * scale)), toSrgb(math.min(1, b * scale)))
		end
		sat = math.max(0, sat - 0.02)
	end
end

local function spec(index: number): Spec
	return SPECS[(math.floor(index) - 1) % #SPECS + 1]
end

function Themes.count(): number
	return #SPECS
end

-- Same seed, same theme.
function Themes.pick(seed: number): number
	return math.floor(math.abs(seed)) % #SPECS + 1
end

function Themes.name(index: number): string
	return spec(index).name
end

-- Lighting property values. Every theme sets the same keys, so switching leaves nothing behind.
function Themes.lighting(index: number): { [string]: any }
	return table.clone(spec(index).lighting)
end

function Themes.get(index: number, floor: number): Theme
	local s = spec(index)
	local hue = s.hues[math.clamp(math.floor(floor), 1, #s.hues)]
	local function toned(tone: Tone, toneHue: number?): Surface
		return { color = tint(toneHue or hue, tone.sat, tone.lum), material = tone.material }
	end
	local smooth = M.SmoothPlastic
	return {
		plate = toned(s.plate),
		trim = toned(s.trim),
		platform = toned(s.platform),
		wall = toned(s.wall, s.wall.hue),
		start = { color = tint(hue, 0.2, 0.78), material = smooth },
		goal = { color = tint(CREAM_HUE, 0.12, 0.92), material = smooth },
		exitStep = { color = tint(CREAM_HUE, 0.35, 0.75), material = smooth },
		hazard = { color = Color3.fromHSV(s.hazardHue, 0.85, 1), material = M.Neon },
		bouncer = { color = tint(BOUNCER_HUE, 0.85, 0.68), material = M.Rubber },
		warn = { color = tint(WARN_HUE, 0.9, 0.32), material = smooth },
		gate = { color = Color3.fromHSV(0.55, 0.35, 1), material = M.Glass, transparency = 0.65 },
		bell = { color = Color3.fromHSV(0.12, 0.7, 0.95), material = M.Metal },
		bellFrame = { color = Color3.fromHSV(0.1, 0.5, 0.45), material = M.WoodPlanks },
	}
end

return Themes
