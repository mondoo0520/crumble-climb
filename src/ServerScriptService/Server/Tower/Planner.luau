--!strict
-- Picks which section, tier and seed each floor gets. Same seed, same plan.
-- No section repeats. Floor 1 stands still, "mixed" sections stay high up, and every tower
-- has each of Config.Sections.RequiredTags.

local Config = require(game:GetService("ReplicatedStorage").Shared.Config)
local SectionList = require(script.Parent.SectionList)

export type Entry = { sectionId: string, tier: number, seed: number }

-- Park-Miller generator. Products stay below 2^53, so results are exact.
local MODULUS = 2147483647
local MULTIPLIER = 48271
local WARMUP = 4 -- spreads out neighbouring seeds

local Planner = {}

function Planner.plan(seed: number): { Entry }
	local state = math.floor(math.abs(seed)) % (MODULUS - 1) + 1
	local function roll(): number
		state = state * MULTIPLIER % MODULUS
		return state
	end
	for _ = 1, WARMUP do
		roll()
	end

	local tower, rules = Config.Tower, Config.Sections
	local used: { [string]: boolean } = {}
	local picked: { [number]: string } = {}
	-- Gives a floor a random unused section, with a certain tag if one is named.
	local function pick(floor: number, tag: string?)
		local pool: { string } = {}
		for _, section in SectionList do
			local fits = if tag then section.Tag == tag else section.Tag ~= "mixed" or floor >= rules.MixedFromFloor
			if fits and not used[section.Id] and (floor > 1 or not section.Moving) then
				table.insert(pool, section.Id)
			end
		end
		local id = pool[roll() % #pool + 1]
		used[id] = true
		picked[floor] = id
	end

	pick(1, tower.FirstFloorTag)
	local open: { number } = {}
	for floor = 2, tower.Floors do
		table.insert(open, floor)
	end
	for _, tag in rules.RequiredTags do
		pick(table.remove(open, roll() % #open + 1) :: number, tag)
	end
	for _, floor in open do
		pick(floor)
	end

	local plan: { Entry } = {}
	for floor = 1, tower.Floors do
		plan[floor] = { sectionId = picked[floor], tier = tower.TierByFloor[floor], seed = roll() }
	end
	return plan
end

return Planner
