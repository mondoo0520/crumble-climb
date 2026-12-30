--!strict
-- Boots the server services: require all, then init all, then start all.

local Services = script.Parent:WaitForChild("Services")

local ORDER = {
	"Data",
	"Movement",
	"Tower",
	"Lobby",
	"Reward",
	"Progress",
	"Attendance",
	"Purchase",
	"Shop",
	"Nameplate",
	"Leaderboard",
	"Round",
	"Lesson",
	"Hazard",
	"Effects",
	"Debug",
}

type Service = { init: (() -> ())?, start: (() -> ())? }

local loaded: { [string]: Service } = {}

for _, name in ORDER do
	local module = Services:FindFirstChild(name)
	if module and module:IsA("ModuleScript") then
		local ok, result = pcall(require, module)
		if ok then
			loaded[name] = result :: Service
		else
			warn(`[Server] failed to load {name}: {result}`)
		end
	else
		warn(`[Server] service missing: {name}`)
	end
end

for _, name in ORDER do
	local service = loaded[name]
	if service and service.init then
		local ok, err = pcall(service.init)
		if not ok then
			warn(`[Server] init failed in {name}: {err}`)
		end
	end
end

for _, name in ORDER do
	local service = loaded[name]
	if service and service.start then
		task.spawn(service.start)
	end
end
