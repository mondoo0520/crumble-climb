--!strict
-- Which platform skin and which prop every section wears, and where the props stand. Pure data and math.
-- Names are the ones in CONTRACT section 14, without "Skin_" and "Prop_"; Builder finds the models.

local Config = require(game:GetService("ReplicatedStorage").Shared.Config)
local Validator = require(script.Parent.Validator)

-- `mixed`: the platforms take turns between several skins.
export type Row = { skin: string, alt: string, prop: string, mixed: boolean? }
export type Look = { skins: { string }, prop: string }
-- `at` is on the plate's edge at the height of its top, `out` points away from the tower. Floor-local.
export type Spot = { at: Vector3, out: Vector3 }

local Looks = {}

-- Also the order in which spare skins are handed out.
Looks.Skins = { "Drum", "Plank", "Cookie", "Cushion", "Stone", "Brick", "Cake", "Cloud" }

-- Sections with the same skin have different alternatives.
Looks.Rows = {
	SteppingStones = { skin = "Cookie", alt = "Cushion", prop = "Blocks" },
	HighSteps = { skin = "Brick", alt = "Stone", prop = "Blocks" },
	LongGap = { skin = "Plank", alt = "Cushion", prop = "Rocket" },
	DashGaps = { skin = "Cloud", alt = "Cushion", prop = "Rocket" },
	BounceChain = { skin = "Cushion", alt = "Cookie", prop = "Spring" },
	Chimney = { skin = "Stone", alt = "Brick", prop = "Bricks" },
	ZigzagWalls = { skin = "Stone", alt = "Plank", prop = "Bricks" },
	ClosingDoors = { skin = "Drum", alt = "Brick", prop = "Door" },
	LaserLane = { skin = "Drum", alt = "Stone", prop = "Emitter" },
	SpinBars = { skin = "Plank", alt = "Drum", prop = "Gear" },
	SweepBridge = { skin = "Plank", alt = "Brick", prop = "Gear" },
	MovingPads = { skin = "Cake", alt = "Cookie", prop = "Hourglass" },
	VanishPads = { skin = "Cloud", alt = "Cake", prop = "Hourglass" },
	Medley = { skin = "Cookie", alt = "Cake", prop = "Dice", mixed = true },
} :: { [string]: Row }

-- The look of a floor, given the look of the one below: they never share a skin.
function Looks.after(below: Look?, sectionId: string): Look
	local row = Looks.Rows[sectionId] or Looks.Rows[Config.Validate.FallbackSection]
	local taken = if below then below.skins else {}
	local wanted = if row.mixed then Config.Looks.MixCount else 1
	local skins: { string } = {}
	local function offer(name: string)
		if #skins < wanted and not table.find(taken, name) and not table.find(skins, name) then
			table.insert(skins, name)
		end
	end
	offer(row.skin)
	offer(row.alt)
	for _, name in Looks.Skins do
		offer(name)
	end
	return { skins = skins, prop = row.prop }
end

-- The skin of the i-th box platform of a floor.
function Looks.skin(look: Look, i: number): string
	return look.skins[(i - 1) % #look.skins + 1]
end

-- Two spots on opposite sides, as far as possible from the platforms at prop height, from the way in
-- and from the camera behind the start pad. `ground`: floor 1, whose -Z side faces the plaza.
function Looks.propSpots(elements: { Validator.Element }, ground: boolean): { Spot }
	local tower, cfg = Config.Tower, Config.Looks.Prop
	local half = tower.FloorSize / 2
	local keep: { { at: Vector3, x: number, z: number } } = {}
	local function avoid(at: Vector3, width: number, depth: number)
		table.insert(keep, { at = at, x = width / 2, z = depth / 2 })
	end
	local start = tower.StartLocal
	avoid(start, tower.StartSize.X, tower.StartSize.Z)
	avoid(start - Vector3.new(cfg.Camera, 0, 0), 0, 0) -- characters start facing +X
	avoid(tower.HoleLocal, tower.HoleSize, tower.HoleSize)
	for _, e in elements do
		if e.pos.Y - e.size.Y / 2 < cfg.Clear then
			avoid(e.pos, e.size.X, e.size.Z)
			local slide = e.kinetic and e.kinetic.offset
			if slide then
				avoid(e.pos + slide, e.size.X, e.size.Z)
			end
		end
	end

	local best: { Spot } = {}
	local bestRoom = -1
	for _, alongX in if ground then { false } else { false, true } do
		for _, along in cfg.Along do
			local pair: { Spot } = {}
			local room = math.huge
			for _, sign in { -1, 1 } do -- the second spot is the first one turned by 180 degrees
				local out = if alongX then Vector3.new(0, 0, sign) else Vector3.new(sign, 0, 0)
				local at = if alongX then Vector3.new(sign * along, 0, sign * half) else Vector3.new(sign * half, 0, sign * along)
				table.insert(pair, { at = at, out = out })
				for _, k in keep do
					local dx = math.max(0, math.abs(at.X - k.at.X) - k.x)
					local dz = math.max(0, math.abs(at.Z - k.at.Z) - k.z)
					room = math.min(room, math.sqrt(dx * dx + dz * dz))
				end
			end
			if room > bestRoom then
				best, bestRoom = pair, room
			end
		end
	end
	return best
end

return Looks
