--!strict
-- Plaza plan. Run from the project folder: lune run tools/test_lobby.luau
-- The rules are in Server/Lobby/Rules; this file runs them and proves that they notice a broken plan.

local process = require("@lune/process")
local harness = require("./harness")

local Config = harness.load("ReplicatedStorage/Shared/Config")
local Layout = harness.load("ServerScriptService/Server/Lobby/Layout")
local Pieces = harness.load("ServerScriptService/Server/Lobby/Pieces")
local Rules = harness.load("ServerScriptService/Server/Lobby/Rules")

local passed, total = 0, 0
local function check(ok: any, name: string)
	total += 1
	if ok then
		passed += 1
	else
		print("FAIL " .. name)
	end
end

-- 1. The plan itself
local report = Rules.check(Layout.items())
for _, failure in report.failures do
	print("RULE " .. failure)
end
passed += report.checks - #report.failures
total += report.checks

-- 2. Broken plans must be noticed
local function failsWith(name: string, x: number, z: number, words: string)
	local items = Layout.items()
	for _, item in items do
		if item.name == name then
			item.cframe = Layout.at(x, z, 0)
		end
	end
	for _, failure in Rules.check(items).failures do
		if string.find(failure, words, 1, true) then
			return check(true, name)
		end
	end
	check(false, `{name} at {x}, {z} is not reported as "{words}"`)
end
failsWith("Stall", -18, -40, "in the path")
failsWith("Stall", 0, -20, "in the tower's place")
failsWith("Stall", -58, -36, "off the deck")
failsWith("Stall", -47, -36, "from the path")
failsWith("StampStand", -33, -36, "overlap")

local practice = Config.Lobby.Practice
local function gapFails(key: string, value: number, words: string)
	local old = practice[key]
	practice[key] = value
	local found = false
	for _, failure in Rules.check(Layout.items()).failures do
		found = found or string.find(failure, words, 1, true) ~= nil
	end
	practice[key] = old
	check(found, `{key} = {value} is not reported as "{words}"`)
end
gapFails("DoubleGap", 10, "a single jump covers it")
gapFails("DoubleGap", 15, "practice hop 3")
gapFails("DashGap", 17, "possible with double")
gapFails("DashGap", 28, "practice hop 4")

-- 3. Prompts open windows, boards and ranks are complete, no color is in the red family
local opens, boards, ranks = {}, {}, {}
for _, item in Layout.items() do
	for _, spec in Pieces[item.kind](item.variant) do
		if spec.prompt then
			opens[spec.tag] = spec.prompt.open
		end
		if spec.tag == "WT_Board" then
			boards[spec.attributes.Board] = true
		elseif spec.tag == "WT_Pedestal" then
			ranks[spec.attributes.Rank] = spec.size.Y
		elseif spec.tag == "WT_Display" then
			check(spec.facing == "Direction", "the display tells its direction")
		end
	end
end
check(opens.WT_Stall == "Shop", "the stall opens the shop")
check(opens.WT_StampStand == "Attendance", "the stamp stand opens the attendance window")
check(boards.finishes and boards.weekly, "both boards are there")
check(ranks[1] > ranks[2] and ranks[2] > ranks[3], "pedestal heights follow the rank")

for name, rgb in Config.Lobby.Colors do
	local r, g, b = rgb[1] / 255, rgb[2] / 255, rgb[3] / 255
	local high, low = math.max(r, g, b), math.min(r, g, b)
	local span = high - low
	if span / high > 0.15 then
		local hue = (if high == r then (g - b) / span elseif high == g then 2 + (b - r) / span else 4 + (r - g) / span) / 6 % 1
		check(math.min(hue, 1 - hue) >= 0.075, `{name} looks red (hue {hue})`)
	end
end

for name, value in report.numbers do
	print(string.format("%-24s %.3f", name, value))
end
print(`{passed}/{total} passed`)
if passed < total then
	process.exit(1)
end
