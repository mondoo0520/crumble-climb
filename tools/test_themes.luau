--!strict
-- Color rules for every tower theme. Run from the project folder: lune run tools/test_themes.luau
-- Has its own loader: themes need Color3 and Enum, which tools/harness.luau does not hand out.

local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local roblox: any = require("@lune/roblox")

local PATH = "src/ServerScriptService/Server/Tower/Themes.luau"
local Themes = (luau.load(fs.readFile(PATH), {
	debugName = PATH,
	environment = { Color3 = roblox.Color3, Enum = roblox.Enum, math = math, table = table },
	injectGlobals = false,
}) :: any)()

local FLOORS = 9 -- 8 floors and the summit
local MIN_TOP_LUM = 0.45
local MIN_TOP_PLATE = 2.5 -- contrast ratios
local MIN_PAD_PLATE = 4
local MIN_GOAL_TOP = 1.4
local MIN_WARN_PLATE = 2
local MIN_WARN_TOP = 1.5
local MIN_HAZARD_HUE = 0.1 -- share of the hue circle
local MIN_FLOOR_HUE = 0.1
local MIN_BOUNCER_HUE = 0.06
local GRAY = 0.15 -- below this saturation a color has no hue family
local SURFACES = {
	"plate", "trim", "start", "goal", "exitStep", "platform", "wall", "hazard", "bouncer", "warn", "gate", "bell", "bellFrame",
}
local CALM = { "plate", "trim", "start", "goal", "exitStep", "platform", "wall", "bouncer" }

local passed, total = 0, 0
local lows: { [string]: number } = {}
local function check(ok: boolean, name: string)
	total += 1
	if ok then
		passed += 1
	else
		print("FAIL " .. name)
	end
end
local function atLeast(value: number, limit: number, what: string, where: string)
	lows[what] = math.min(lows[what] or math.huge, value)
	check(value >= limit, `{where} {what}: {value} < {limit}`)
end

local function linear(c: number): number
	return if c <= 0.04045 then c / 12.92 else ((c + 0.055) / 1.055) ^ 2.4
end
local function lum(c: any): number
	return 0.2126 * linear(c.R) + 0.7152 * linear(c.G) + 0.0722 * linear(c.B)
end
local function contrast(a: any, b: any): number
	local x, y = lum(a), lum(b)
	return (math.max(x, y) + 0.05) / (math.min(x, y) + 0.05)
end
local function hueSat(c: any): (number, number)
	local high, low = math.max(c.R, c.G, c.B), math.min(c.R, c.G, c.B)
	local span = high - low
	if span < 1e-6 then
		return 0, 0
	end
	local h = if high == c.R then (c.G - c.B) / span elseif high == c.G then 2 + (c.B - c.R) / span else 4 + (c.R - c.G) / span
	return (h / 6) % 1, span / high
end
local function hueGap(a: any, b: any): number
	local d = math.abs((hueSat(a)) - (hueSat(b)))
	return math.min(d, 1 - d)
end

check(Themes.count() == 3, "three themes")
local names: { [string]: boolean } = {}
local keys: { [string]: boolean } = {}
for key in Themes.lighting(1) do
	keys[key] = true
end

for index = 1, Themes.count() do
	local name = Themes.name(index)
	check(type(name) == "string" and #name > 0 and not names[name], `theme {index} has its own name`)
	names[name] = true
	local count = 0
	for key in Themes.lighting(index) do
		count += 1
		check(keys[key] == true, `{name} lighting key {key} exists in every theme`)
	end
	local wanted = 0
	for _ in keys do
		wanted += 1
	end
	check(count == wanted, `{name} sets every lighting key`)

	for floor = 1, FLOORS do
		local t = Themes.get(index, floor)
		local where = `theme {index} floor {floor}`
		for _, key in SURFACES do
			local s = t[key]
			check(s ~= nil and s.color ~= nil and s.material ~= nil, `{where} has {key}`)
			local lit = s.material == roblox.Enum.Material.Neon
			check(lit == (key == "hazard"), `{where} {key} self-lit only for hazards`)
		end
		local top, plate = t.platform.color, t.plate.color
		atLeast(lum(top), MIN_TOP_LUM, "top luminance", where)
		atLeast(contrast(top, plate), MIN_TOP_PLATE, "top/plate contrast", where)
		atLeast(contrast(t.start.color, plate), MIN_PAD_PLATE, "start/plate contrast", where)
		atLeast(contrast(t.goal.color, plate), MIN_PAD_PLATE, "goal/plate contrast", where)
		atLeast(contrast(t.goal.color, top), MIN_GOAL_TOP, "goal/top contrast", where)
		atLeast(contrast(t.warn.color, plate), MIN_WARN_PLATE, "warn/plate contrast", where)
		atLeast(contrast(top, t.warn.color), MIN_WARN_TOP, "top/warn contrast", where)
		atLeast(hueGap(t.bouncer.color, top), MIN_BOUNCER_HUE, "bouncer/top hue gap", where)
		for _, key in CALM do
			local _, sat = hueSat(t[key].color)
			if sat >= GRAY then
				atLeast(hueGap(t[key].color, t.hazard.color), MIN_HAZARD_HUE, "hazard hue gap", `{where} {key}`)
			end
		end
		if floor > 1 then
			local below = Themes.get(index, floor - 1)
			atLeast(hueGap(top, below.platform.color), MIN_FLOOR_HUE, "neighbor top hue gap", where)
			atLeast(hueGap(plate, below.plate.color), MIN_FLOOR_HUE, "neighbor plate hue gap", where)
		end
	end
end

local seen: { [number]: number } = {}
for seed = 1, 300 do
	local index = Themes.pick(seed * 7919 + 13)
	check(index % 1 == 0 and index >= 1 and index <= Themes.count(), `pick({seed}) in range`)
	seen[index] = (seen[index] or 0) + 1
end
check(#seen == Themes.count(), "every theme gets picked")
check(Themes.pick(12345) == Themes.pick(12345), "pick is stable")

for what, value in lows do
	print(string.format("lowest %-22s %.3f", what, value))
end
print(`{passed}/{total} passed`)
if passed < total then
	process.exit(1)
end
