--!strict
-- Numbers the platforms of a layout in the order they are climbed. Pure logic.
-- Clients use the numbers to show which platform comes next.

local Validator = require(script.Parent.Validator)

local TOP_SLACK = 1.5 -- a landing spot may lie this far above or below the top of its platform (bouncers stand on some)
local SIDE_SLACK = 1.5 -- and this far outside its half size (turned boxes)

local Steps = {}

-- The platform a landing spot lies on, nil for walls and the fixed pads.
local function under(layout: Validator.Layout, spot: Vector3): Validator.Element?
	local best: Validator.Element? = nil
	local least = math.huge
	for _, e in layout.elements do
		if e.kind == "platform" then
			local top = e.pos.Y + e.size.Y / 2
			local away = math.sqrt((spot.X - e.pos.X) ^ 2 + (spot.Z - e.pos.Z) ^ 2)
			local reach = math.sqrt(e.size.X ^ 2 + e.size.Z ^ 2) / 2 + SIDE_SLACK
			if math.abs(spot.Y - top) <= TOP_SLACK and away <= reach and away < least then
				best, least = e, away
			end
		end
	end
	return best
end

-- Element -> 1, 2, 3 ... Platforms that no hop lands on have no number.
function Steps.order(layout: Validator.Layout): { [Validator.Element]: number }
	local numbers: { [Validator.Element]: number } = {}
	local count = 0
	for _, hop in layout.hops do
		local platform = under(layout, hop.to)
		if platform and not numbers[platform] then
			count += 1
			numbers[platform] = count
		end
	end
	return numbers
end

return Steps
