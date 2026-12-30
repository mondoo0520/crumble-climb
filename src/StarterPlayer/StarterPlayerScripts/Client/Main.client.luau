--!strict
-- Boots the client controllers: require all, then init all, then start all.

local Controllers = script.Parent:WaitForChild("Controllers")

local ORDER = { "Profile", "Movement", "Obstacles", "Arrival", "GhostLook", "Quake", "Finale", "Guide", "SeeThrough", "Effects", "Sound", "HUD", "Plaza", "Boards" }

type Controller = { init: (() -> ())?, start: (() -> ())? }

local loaded: { [string]: Controller } = {}

for _, name in ORDER do
	local module = Controllers:FindFirstChild(name)
	if module and module:IsA("ModuleScript") then
		local ok, result = pcall(require, module)
		if ok then
			loaded[name] = result :: Controller
		else
			warn(`[Client] failed to load {name}: {result}`)
		end
	end
end

for _, name in ORDER do
	local controller = loaded[name]
	if controller and controller.init then
		local ok, err = pcall(controller.init)
		if not ok then
			warn(`[Client] init failed in {name}: {err}`)
		end
	end
end

for _, name in ORDER do
	local controller = loaded[name]
	if controller and controller.start then
		task.spawn(controller.start)
	end
end
