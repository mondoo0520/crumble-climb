--!strict
-- The lesson of the first visit: which platform counts, which step it ends, and that its place fits the course.
-- lune run tools/test_lesson.luau

local process = require("@lune/process")
local harness = require("./harness")

local Config = harness.load("ReplicatedStorage/Shared/Config")
local Layout = harness.load("ServerScriptService/Server/Lobby/Layout")
local LessonSteps = harness.load("ServerScriptService/Server/Round/LessonSteps")
local Schema = harness.load("ServerScriptService/Server/Data/Schema")

local passed, failed = 0, 0
local function equal(got: any, want: any, what: string)
	if got == want then
		passed += 1
	else
		failed += 1
		print(`FAIL {what}: got {got}, want {want}`)
	end
end

local ROOT = 3 -- root of a standing body over the ground
local course = Layout.practice()
local blocks = { course.step, course.first, course.second, course.third, course.exit }

local function over(block: any, height: number): any
	return harness.Vector3.new((block.x0 + block.x1) / 2, Layout.DeckTop + block.top + height, (block.z0 + block.z1) / 2)
end

for i, block in blocks do
	equal(LessonSteps.platform(over(block, ROOT)), i, `standing on platform {i}`)
	equal(LessonSteps.platform(over(block, 2)), i, `a small body on platform {i}`)
	equal(LessonSteps.platform(over(block, 9)), nil, `flying over platform {i}`)
	equal(LessonSteps.platform(harness.Vector3.new((block.x0 + block.x1) / 2, Layout.DeckTop + ROOT, block.z1 + 6)), nil, `on the grass beside platform {i}`)
end
equal(LessonSteps.platform(harness.Vector3.new(blocks[2].x1 - 0.5, Layout.DeckTop + blocks[2].top + ROOT, Config.Lobby.Practice.Z)), 2, "at the edge of platform 2")

local start = Config.Lobby.Practice.Start
equal(LessonSteps.platform(harness.Vector3.new(start.X, Layout.DeckTop + ROOT, start.Z)), nil, "the start is on the ground")
local zone = Config.Lobby.Practice.Zone
equal(start.X > zone.MinX and start.X < zone.MaxX and start.Z > zone.MinZ and start.Z < zone.MaxZ, true, "the start is in the practice zone")
for i, block in blocks do
	equal(block.x0 > zone.MinX and block.x1 < zone.MaxX and block.z0 > zone.MinZ and block.z1 < zone.MaxZ, true, `platform {i} is in the practice zone`)
end

-- A whole run: ground, then one platform after the other.
local step = 1
step = LessonSteps.after(step, nil)
equal(step, 1, "on the ground nothing happens")
step = LessonSteps.after(step, 1)
equal(step, 1, "the low step alone ends nothing")
for platform = 2, 5 do
	step = LessonSteps.after(step, platform)
	equal(step, platform, `platform {platform} ends step {platform - 1}`)
	equal(LessonSteps.after(step, 1), step, "falling back keeps the step")
end
equal(step, Config.Lesson.Done, "the last platform ends the lesson")
equal(#blocks, Config.Lesson.Steps + 1, "one platform per step, and the first one")
equal(LessonSteps.after(1, 4), 4, "who gets further in one go skips steps")
equal(LessonSteps.after(Config.Lesson.Door, 3), Config.Lesson.Door, "after the lesson the course is only a course")
equal(Config.Lesson.Door > Config.Lesson.Done, true, "the door comes after the course")

equal(Schema.default().taught, false, "a new player has not had the lesson")
equal(Schema.migrate({ version = 1 }).taught, false, "saves from before the lesson")
equal(Schema.migrate({ version = 1, taught = true }).taught, true, "it stays over")
equal(Schema.migrate({ version = 1, taught = "yes" }).taught, false, "damaged value")

print(`{passed} passed, {failed} failed`)
if failed > 0 then
	process.exit(1)
end
