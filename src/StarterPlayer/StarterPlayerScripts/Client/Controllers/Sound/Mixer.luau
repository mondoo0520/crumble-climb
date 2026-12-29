--!strict
-- All audio instances of the client, built once at start:
--   2D:     AudioPlayer -> Wire -> AudioDeviceOutput
--   others: AudioPlayer -> Wire -> AudioEmitter ... AudioListener on the camera -> Wire -> AudioDeviceOutput
-- Nothing is created per play and nothing runs per frame.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Sounds = require(ReplicatedStorage.Shared.Defs.Sounds)
local Logic = require(script.Parent.Logic)

local cfg = Config.Sound
-- Own group: the engine may put a listener of its own on the camera (SoundService.DefaultListenerLocation).
local GROUP = "WT_Others"

type Track = { row: Sounds.Row, player: AudioPlayer, target: number, tween: Tween? }
type Pool = { row: Sounds.Row, voices: { AudioPlayer }, endsAt: { number }, plays: number, dropped: number }
type Slot = { place: Attachment, players: { [string]: AudioPlayer } }

export type SoundState = { id: number, ready: boolean, length: number, plays: number, dropped: number }
export type State = {
	sounds: { [string]: SoundState },
	music: string,
	others: { plays: number, dropped: number, slots: number },
	instances: number,
}
export type Mixer = {
	play: (key: string) -> boolean,
	playAt: (key: string, position: Vector3) -> boolean,
	setVolume: (sound: number) -> (),
	setMusic: (key: string, volume: number) -> (),
	warnMissing: () -> (),
	state: () -> State,
}

local Mixer = {}

-- spatial: the keys that other players' abilities use.
function Mixer.new(parent: Instance, spatial: { string }): Mixer
	local folder = Instance.new("Folder")
	folder.Name = "WT_Sound"
	local output = Instance.new("AudioDeviceOutput")
	output.Parent = folder

	local pools: { [string]: Pool } = {}
	local tracks: { [string]: Track } = {}
	local slots: { Slot } = {}
	local slotEnds: { number } = {}
	local loadedAt: { [AudioPlayer]: number } = {}
	local volume = 0
	local othersPlays, othersDropped = 0, 0

	local function wire(source: Instance, target: Instance, holder: Instance)
		local link = Instance.new("Wire")
		link.SourceInstance = source
		link.TargetInstance = target
		link.Parent = holder
	end

	local function newPlayer(row: Sounds.Row, target: Instance, holder: Instance): AudioPlayer
		local player = Instance.new("AudioPlayer")
		player.Name = row.key
		player.Asset = `rbxassetid://{row.id}`
		player.PlaybackSpeed = row.speed or 1
		player.Looping = row.loop == true
		player.Volume = 0
		player.Parent = holder
		wire(player, target, player)
		loadedAt[player] = os.clock()
		return player
	end

	-- False when the asset is not there. It is asked for again now and then, without a warning.
	local function begin(player: AudioPlayer, row: Sounds.Row): boolean
		if not player.IsReady then
			local now = os.clock()
			if now - loadedAt[player] > cfg.RetryLoad then
				loadedAt[player] = now
				player.Asset = ""
				player.Asset = `rbxassetid://{row.id}`
			end
			return false
		end
		return (pcall(function()
			player.TimePosition = cfg.Start[row.key] or 0
			player:Play()
		end))
	end

	local function busyFor(player: AudioPlayer, row: Sounds.Row): number
		return Logic.duration(player.TimeLength, cfg.Start[row.key] or 0, row.speed or 1)
	end

	for _, row in Sounds.rows do
		if row.id == 0 then
			continue -- silent on purpose
		elseif row.kind == "music" then
			tracks[row.key] = { row = row, player = newPlayer(row, output, folder), target = 0 }
		else
			local pool: Pool = { row = row, voices = {}, endsAt = {}, plays = 0, dropped = 0 }
			for i = 1, cfg.VoicesFor[row.key] or cfg.Voices do
				pool.voices[i] = newPlayer(row, output, folder)
				pool.endsAt[i] = 0
			end
			pools[row.key] = pool
		end
	end

	local curve = { [cfg.Others.Near] = 1, [cfg.Others.Half] = 0.5, [Config.Effects.MaxDistance] = 0 }
	for i = 1, cfg.Others.Voices do
		local place = Instance.new("Attachment")
		place.Name = `Other{i}`
		local emitter = Instance.new("AudioEmitter")
		emitter.AudioInteractionGroup = GROUP
		emitter:SetDistanceAttenuation(curve)
		emitter.Parent = place
		local slot: Slot = { place = place, players = {} }
		for _, key in spatial do
			local row = Sounds.get(key)
			if row and row.id ~= 0 then
				slot.players[key] = newPlayer(row, emitter, place)
			end
		end
		place.Parent = folder
		slots[i] = slot
		slotEnds[i] = 0
	end
	folder.Parent = parent

	-- The listener is a child of the camera and dies with it, so a new camera gets a new one.
	local listener: AudioListener? = nil
	local function listen()
		if listener then
			listener:Destroy() -- takes its wire along
			listener = nil
		end
		local camera = Workspace.CurrentCamera
		if camera then
			local new = Instance.new("AudioListener")
			new.Name = "WT_Listener"
			new.AudioInteractionGroup = GROUP
			new.Parent = camera
			wire(new, output, new)
			listener = new
		end
	end
	Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(listen)
	listen()

	local function play(key: string): boolean
		local pool = pools[key]
		if not pool or volume <= 0 then
			return false
		end
		local now = os.clock()
		local index = Logic.pick(pool.endsAt, now, true)
		local voice = index and pool.voices[index]
		if not index or not voice or not begin(voice, pool.row) then
			pool.dropped += 1
			return false
		end
		pool.endsAt[index] = now + busyFor(voice, pool.row)
		pool.plays += 1
		return true
	end

	local function playAt(key: string, position: Vector3): boolean
		if volume <= 0 then
			return false
		end
		local now = os.clock()
		local index = Logic.pick(slotEnds, now, false)
		local slot = index and slots[index]
		local voice = slot and slot.players[key]
		local pool = pools[key]
		if not index or not slot or not voice or not pool then
			othersDropped += 1
			return false
		end
		slot.place.WorldPosition = position
		if not begin(voice, pool.row) then
			othersDropped += 1
			return false
		end
		slotEnds[index] = now + busyFor(voice, pool.row)
		othersPlays += 1
		return true
	end

	local function setVolume(sound: number)
		volume = sound
		for _, pool in pools do
			for _, voice in pool.voices do
				voice.Volume = pool.row.volume * sound
			end
		end
		for _, slot in slots do
			for key, voice in slot.players do
				voice.Volume = pools[key].row.volume * sound * cfg.Others.Volume
			end
		end
	end

	local function fade(track: Track, target: number, seconds: number)
		if track.target == target then
			return
		end
		track.target = target
		if track.tween then
			track.tween:Cancel()
		end
		local player = track.player
		if target > 0 and not player.IsPlaying then
			player.Volume = 0
			pcall(player.Play, player) -- goes on where it stopped; one that is still loading starts when it is ready
		end
		local tween = TweenService:Create(player, TweenInfo.new(seconds, Enum.EasingStyle.Linear), { Volume = target })
		track.tween = tween
		tween.Completed:Once(function(state)
			if state == Enum.PlaybackState.Completed and track.target == 0 then
				player:Stop()
			end
		end)
		tween:Play()
	end

	-- One track at a time. Volume 0 stops the music instead of playing it silently.
	local current = ""
	local function setMusic(key: string, music: number)
		local wanted = if music > 0 and tracks[key] then key else ""
		local seconds = if wanted == current or wanted == "" then cfg.VolumeFade else cfg.Fade
		current = wanted
		for name, track in tracks do
			fade(track, if name == wanted then track.row.volume * music else 0, seconds)
		end
	end

	-- Names every sound that is still not loaded. Called once, so there is one warning per key.
	local function warnMissing()
		for key, pool in pools do
			if not pool.voices[1].IsReady then
				warn(`[Sound] {key} did not load ({pool.row.id})`)
			end
		end
		for key, track in tracks do
			if not track.player.IsReady then
				warn(`[Sound] {key} did not load ({track.row.id})`)
			end
		end
	end

	local function state(): State
		local list: { [string]: SoundState } = {}
		for _, row in Sounds.rows do
			local pool, track = pools[row.key], tracks[row.key]
			local player = if pool then pool.voices[1] elseif track then track.player else nil
			list[row.key] = {
				id = row.id,
				ready = player ~= nil and player.IsReady,
				length = if player then player.TimeLength else 0,
				plays = if pool then pool.plays else 0,
				dropped = if pool then pool.dropped else 0,
			}
		end
		return {
			sounds = list,
			music = current,
			others = { plays = othersPlays, dropped = othersDropped, slots = #slots },
			instances = #folder:GetDescendants(),
		}
	end

	return {
		play = play,
		playAt = playAt,
		setVolume = setVolume,
		setMusic = setMusic,
		warnMissing = warnMissing,
		state = state,
	}
end

return Mixer
