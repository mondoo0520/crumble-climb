--!strict
-- Picks which section, tier and seed each floor gets. Same seed, same plan.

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

	local tower = Config.Tower
	local unique = #SectionList >= tower.Floors -- enough sections to never repeat one
	local used: { [string]: boolean } = {}
	local previous = ""
	local plan: { Entry } = {}
	for floor = 1, tower.Floors do
		local pool: { string } = {}
		for _, section in SectionList do
			local fresh = if unique then not used[section.Id] else section.Id ~= previous
			if fresh and (floor > 1 or section.Tag == tower.FirstFloorTag) then
				table.insert(pool, section.Id)
			end
		end
		local id = pool[roll() % #pool + 1]
		used[id] = true
		previous = id
		table.insert(plan, { sectionId = id, tier = tower.TierByFloor[floor], seed = roll() })
	end
	return plan
end

return Planner
