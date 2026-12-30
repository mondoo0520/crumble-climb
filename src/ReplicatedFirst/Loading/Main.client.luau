--!strict
-- Covers the game while it loads. The cover goes when the plaza is really there, never on a fake timer:
-- not before Look.Join.Min, so it does not flash, and not after Look.Join.Max, whatever is still missing.
-- Controllers.Travel keeps the character still meanwhile and lets go when WT_Loaded comes.

local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Cover = require(script.Parent:WaitForChild("Cover"))
local Look = require(script.Parent:WaitForChild("Look"))

local POLL = 0.1

local player = Players.LocalPlayer
local plazaReady = false

Cover.show({ place = "탑 앞 광장", line = "어서 와요! 오늘은 몇 층까지 갈까요?", instant = true })
ReplicatedFirst:RemoveDefaultLoadingScreen()

if RunService:IsStudio() then
	local hook = Instance.new("BindableFunction")
	hook.Name = "WT_CoverDebug"
	hook.OnInvoke = Cover.debug
	hook.Parent = player
end

-- Loads the meshes that the plaza names in its attribute Preload. What is not streamed in yet is left out.
local function preparePlaza()
	local plaza = Workspace:WaitForChild("Lobby"):WaitForChild("Plaza")
	if not game:IsLoaded() then
		game.Loaded:Wait()
	end
	local names = plaza:GetAttribute("Preload")
	local list: { Instance } = {}
	if type(names) == "string" then
		for _, name in string.split(names, ",") do
			local found = plaza:FindFirstChild((string.match(name, "^%s*(.-)%s*$")) or "")
			if found then
				table.insert(list, found)
				for _, part in found:GetDescendants() do
					if part:IsA("MeshPart") then
						table.insert(list, part)
					end
				end
			end
		end
	end
	if #list > 0 then
		pcall(ContentProvider.PreloadAsync, ContentProvider, list)
	end
	plazaReady = true
end

local function ready(): boolean
	local character = player.Character
	return plazaReady
		and game:IsLoaded()
		and character ~= nil
		and character:FindFirstChild("HumanoidRootPart") ~= nil
		and player:GetAttribute("WT_ClientReady") == true
end

task.spawn(preparePlaza) -- when time runs out it just goes on behind the game
while Cover.visible() do
	local shown = Cover.shownFor() - Cover.extra()
	if (shown >= Look.Join.Min and ready()) or shown >= Look.Join.Max then
		break
	end
	task.wait(POLL)
end
player:SetAttribute("WT_Loaded", true) -- on this client only
Cover.hide()
