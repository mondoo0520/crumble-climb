--!strict
-- The lesson on the practice course (docs/CONTRACT.md 15.5): which platform a body stands on and which step that ends.
-- Pure numbers. Services.Lesson moves the players.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Layout = require(script.Parent.Parent.Lobby.Layout)

local LOW, HIGH = 1, 5.5 -- the root of a standing body is this far above the platform, small and tall avatars
local EDGE = 1 -- it may hang over an edge by this much

local LessonSteps = {}

local course = Layout.practice()
local platforms: { Layout.Block } = { course.step, course.first, course.second, course.third, course.exit }

-- Number of the platform below a root at this place, from the first one up.
function LessonSteps.platform(at: Vector3): number?
	for i = #platforms, 1, -1 do
		local block = platforms[i]
		local over = at.Y - Layout.DeckTop - block.top
		if
			over >= LOW
			and over <= HIGH
			and at.X >= block.x0 - EDGE
			and at.X <= block.x1 + EDGE
			and at.Z >= block.z0 - EDGE
			and at.Z <= block.z1 + EDGE
		then
			return i
		end
	end
	return nil
end

-- Platform n + 1 ends step n, the last one the lesson. Falling down never takes a step back.
function LessonSteps.after(step: number, platform: number?): number
	if platform and platform >= 2 and step <= Config.Lesson.Steps then
		return math.max(step, platform)
	end
	return step
end

return LessonSteps
