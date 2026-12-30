--!strict
-- Covers the two moves of the lesson, to the practice course and back to the tower (CONTRACT 15.5), like
-- Controllers.Travel does between the plaza and the tower. The panel is HUD.Lesson, the camera is Arrival.

local Players = game:GetService("Players")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Net = require(Shared:WaitForChild("Net"))

local LESSON = Config.Lesson
local FIND_TIMEOUT = 10
local LIMIT = 1.5 -- seconds after which the cover goes, whatever happens
local TEXT: { [number]: { place: string, line: string } } = {
	[1] = { place = "연습장", line = "네 가지만 해 보고 탑으로 가요" },
	[LESSON.Door] = { place = "탑 앞 광장", line = "무너지기 전에 꼭대기 종을 울려요!" },
}

local player = Players.LocalPlayer
local Cover: any = nil
local covering = false

local Lesson = {}

local function onStep()
	local text = TEXT[player:GetAttribute("WT_Lesson") :: any]
	if not text then
		return
	end
	if player:GetAttribute("WT_Loaded") == true then
		covering = true
		Cover.show({ place = text.place, line = text.line, limit = LIMIT })
	else
		Cover.change(text) -- the loading screen is still up and goes by itself
	end
end

local function onArrive()
	if covering then
		covering = false
		task.delay(math.max(0, LESSON.Cover - Cover.shownFor()) + Cover.extra(), Cover.hide)
	end
end

function Lesson.init() end

function Lesson.start()
	local folder = ReplicatedFirst:WaitForChild("Loading", FIND_TIMEOUT)
	local module = folder and folder:WaitForChild("Cover", FIND_TIMEOUT)
	if not module or not module:IsA("ModuleScript") then
		return -- the lesson works without the cover
	end
	Cover = require(module) :: any
	player:GetAttributeChangedSignal("WT_Lesson"):Connect(onStep)
	onStep()
	Net.get("Notice").OnClientEvent:Connect(function(code: string, floor: any)
		if code == "Arrive" and type(floor) == "number" and floor <= 0 then
			onArrive()
		end
	end)
end

return Lesson
