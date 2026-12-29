--!strict
-- Pure decisions of the sound part: no Roblox instances, the clock is an argument.

local Logic = {}

-- Which voice plays next: a free one, else (steal) the one that ends first, else none.
function Logic.pick(endsAt: { number }, now: number, steal: boolean): number?
	local first: number? = nil
	for i, ends in endsAt do
		if ends <= now then
			return i
		end
		if steal and (not first or ends < endsAt[first]) then
			first = i
		end
	end
	return first
end

-- Seconds a voice is busy: the rest of the asset after `start`, at this playback speed.
function Logic.duration(length: number, start: number, speed: number): number
	return math.max(0, length - start) / speed
end

-- False while the last bell is still in its first `hold` seconds. A dropped bell does not extend the wait.
function Logic.bellOpen(last: number?, now: number, hold: number): boolean
	return last == nil or now - last >= hold
end

-- `known` is the level seen before, nil until the server has sent one: loading a profile is no level-up.
function Logic.leveledUp(known: number?, level: number): boolean
	return known ~= nil and level > known
end

return Logic
