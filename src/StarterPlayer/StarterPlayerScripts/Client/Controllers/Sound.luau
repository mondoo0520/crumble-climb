--!strict
-- Turns game events into sounds. What sounds exist is in Shared.Defs.Sounds, numbers are in Config.Sound.
-- Lives for the whole session and holds nothing of the character, so a respawn changes nothing here.
-- Monetization hook: everybody hears the finish bell the ringer has equipped. No text, no prompts.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Net = require(ReplicatedStorage.Shared.Net)
local Sounds = require(ReplicatedStorage.Shared.Defs.Sounds)
local Logic = require(script.Logic)
local Mixer = require(script.Mixer)
local Profile = require(script.Parent.Profile)

local cfg = Config.Sound
local MODULE_TIMEOUT = 10

local ABILITIES: { [string]: string } = { DoubleJump = "double_jump", Dash = "dash", WallKick = "wall_kick" }
local NOTICES: { [string]: string } = {
	RoundStart = "round_start",
	Warn = "warn",
	Collapse = "collapse",
	Speedup = "speedup",
}

local player = Players.LocalPlayer
local mixer: Mixer.Mixer? = nil
local musicAllowed = false -- waits for the saved volume, so muted music never blips at join
local soundVolume = -1
local bellAt: number? = nil
local knownLevel: number? = nil

local Sound = {}

-- Plays a sound of the table once. False when it is muted, silent (id 0) or not loaded.
function Sound.play(key: string): boolean
	return mixer ~= nil and mixer.play(key)
end

local function onBell(_userId: number, bellId: string): boolean
	local now = os.clock()
	if not Logic.bellOpen(bellAt, now, cfg.BellHold) then
		return false
	end
	local started = Sound.play(Sounds.bellKey(bellId))
	if started then
		bellAt = now
	end
	return started
end

local function onOther(_userId: number, name: string, position: Vector3): boolean
	local key = ABILITIES[name]
	local camera = Workspace.CurrentCamera
	if not mixer or not key or not camera then
		return false
	end
	if (camera.CFrame.Position - position).Magnitude > Config.Effects.MaxDistance then
		return false
	end
	return mixer.playAt(key, position)
end

local function refreshMusic()
	if mixer and musicAllowed then
		local key = if player:GetAttribute("WT_InTower") == true then "music_round" else "music_lobby"
		mixer.setMusic(key, Profile.get().settings.music)
	end
end

local function refreshVolumes()
	local sound = Profile.get().settings.sound
	if mixer and sound ~= soundVolume then
		soundVolume = sound
		mixer.setVolume(sound)
	end
	refreshMusic()
end

local function onLevel()
	local level = player:GetAttribute("WT_Level")
	if type(level) == "number" then
		if Logic.leveledUp(knownLevel, level) then
			Sound.play("level_up")
		end
		knownLevel = level
	end
end

local function onProfile(change: Profile.Change)
	if change == "level" then
		onLevel()
	elseif change == "sync" then
		musicAllowed = true
		refreshVolumes()
	elseif change == "settings" then
		refreshVolumes()
	end
end

-- Another client module, or nil when it is missing or broken.
local function load(parent: Instance, name: string): any
	local module = parent:WaitForChild(name, MODULE_TIMEOUT)
	if module and module:IsA("ModuleScript") then
		local ok, result = pcall(require :: any, module)
		if ok then
			return result
		end
	end
	warn(`[Sound] {name} is missing, its sounds stay off`)
	return nil
end

-- Studio-only hook. "other" plays an ability in 3D in front of the camera, as if somebody else had used it.
local function installDebug(target: Mixer.Mixer)
	local hook = Instance.new("BindableFunction")
	hook.Name = "WT_SoundDebug"
	hook.OnInvoke = function(op: string, value: any): any
		if op == "state" then
			local result = target.state() :: any
			local settings = Profile.get().settings
			result.ok = true
			result.soundVolume = settings.sound
			result.musicVolume = settings.music
			return result
		elseif op == "play" then
			return { ok = target.play(tostring(value)) }
		elseif op == "bell" then
			local id = tostring(value or "")
			return { ok = onBell(0, id), key = Sounds.bellKey(id) }
		elseif op == "other" then
			local camera = Workspace.CurrentCamera
			return { ok = camera ~= nil and onOther(0, tostring(value), (camera.CFrame * CFrame.new(0, 0, -20)).Position) }
		end
		return { ok = false, error = "unknown op" }
	end
	hook.Parent = player
end

function Sound.init()
	local spatial = {}
	for _, key in ABILITIES do
		table.insert(spatial, key)
	end
	mixer = Mixer.new(SoundService, spatial)
end

function Sound.start()
	local target = mixer
	if not target then
		return
	end
	if RunService:IsStudio() then
		installDebug(target)
	end

	Profile.Changed:Connect(onProfile)
	player:GetAttributeChangedSignal("WT_InTower"):Connect(refreshMusic)
	player:GetAttributeChangedSignal("WT_Lesson"):Connect(function()
		local step = player:GetAttribute("WT_Lesson")
		if step == Config.Lesson.Done then
			Sound.play("floor_clear")
		elseif type(step) == "number" and step > 1 and step < Config.Lesson.Done then
			Sound.play("stamp")
		end
	end)
	onLevel()
	musicAllowed = Profile.isSynced()
	refreshVolumes()
	task.delay(cfg.SyncWait, function()
		musicAllowed = true -- the saved settings did not come: play with the defaults
		refreshMusic()
	end)
	task.delay(cfg.LoadWait, target.warnMissing)

	local movement = load(script.Parent, "Movement")
	if movement then
		movement.Fired:Connect(function(name: string)
			local key = ABILITIES[name]
			if key then
				Sound.play(key)
			end
		end)
	end
	local obstacles = load(script.Parent, "Obstacles")
	if obstacles then
		obstacles.Hit:Connect(function()
			Sound.play("hit")
		end)
	end
	local hud = script.Parent:WaitForChild("HUD", MODULE_TIMEOUT)
	local kit = hud and load(hud, "UiKit")
	if kit then
		kit.Pressed:Connect(function()
			Sound.play("ui_click")
		end)
	end

	-- Last, because these wait for the server to create the remotes.
	Net.get("AbilityFx").OnClientEvent:Connect(onOther)
	Net.get("Bell").OnClientEvent:Connect(onBell)
	Net.get("Notice").OnClientEvent:Connect(function(code: string)
		local key = NOTICES[code]
		if key then
			Sound.play(key)
		end
	end)
	Net.get("FloorCleared").OnClientEvent:Connect(function()
		Sound.play("floor_clear")
	end)
	Net.get("ShopResult").OnClientEvent:Connect(function(op: string, _id: string, ok: boolean)
		if not ok then
			Sound.play("error")
		elseif op == "buy" then
			Sound.play("buy")
		end
	end)
	Net.get("AttendanceResult").OnClientEvent:Connect(function(ok: boolean)
		Sound.play(if ok then "stamp" else "error")
	end)
end

return Sound
