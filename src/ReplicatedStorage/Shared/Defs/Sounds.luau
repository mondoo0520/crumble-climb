--!strict
-- Sound table: one row per sound. id 0 = not found yet, stays silent.
-- Every id is a free Creator Store audio from a licensed library account (ProSoundEffects, DistrokidOfficial, APMOfficial).
-- Picked by name and description only: nobody has listened to them yet. Swap ids here, nothing else needs to change.

export type Row = {
	key: string,
	id: number,
	volume: number, -- 0..1, before the player's own volume setting
	kind: "sfx" | "music",
	speed: number?, -- playback speed, 1 if missing
	loop: boolean?,
}

local ROWS: { Row } = {
	-- movement
	{ key = "double_jump", id = 9120708843, volume = 0.5, kind = "sfx", speed = 1.25 }, -- Whoosh Fast Short Dull 3
	{ key = "dash", id = 9120709480, volume = 0.6, kind = "sfx" }, -- Whoosh Fast Short Dull 1
	{ key = "wall_kick", id = 9120709477, volume = 0.5, kind = "sfx", speed = 1.5 }, -- Whoosh Fast Short Dull 2
	{ key = "hit", id = 0, volume = 0.6, kind = "sfx" }, -- no fitting thud found
	-- round
	{ key = "round_start", id = 9114302489, volume = 0.6, kind = "sfx" }, -- Elevator Bell Synth Chimes 10
	{ key = "tick", id = 9119717523, volume = 0.4, kind = "sfx", speed = 1.3 }, -- Switch Click 2
	{ key = "floor_clear", id = 9114301515, volume = 0.55, kind = "sfx" }, -- Elevator Bell Synth Chimes 2
	{ key = "warn", id = 9113084100, volume = 0.45, kind = "sfx" }, -- Alarm Beeps 5
	{ key = "speedup", id = 9113083860, volume = 0.45, kind = "sfx" }, -- Alarm Beeps 1
	{ key = "collapse", id = 9118675150, volume = 0.6, kind = "sfx" }, -- Rocks Dirt Debris Pouring Bursts 2
	{ key = "level_up", id = 9114302200, volume = 0.6, kind = "sfx" }, -- Elevator Bell Synth Chimes 4
	-- finish bells: "bell" is the plain one, "bell_<cosmetic id>" the shop bells
	{ key = "bell", id = 9125485591, volume = 0.7, kind = "sfx" }, -- Desk Bell Single Ringing Dings 1
	{ key = "bell_spoon_bell", id = 9125390528, volume = 0.7, kind = "sfx" }, -- Bicycle Bell Ringing 3
	{ key = "bell_door_bell", id = 9125492239, volume = 0.7, kind = "sfx" }, -- Door Chimes Tone Sequences
	{ key = "bell_goose_bell", id = 1841485292, volume = 0.6, kind = "sfx" }, -- brass comedy sting (stand-in: no goose found)
	{ key = "bell_moon_bell", id = 9114302479, volume = 0.7, kind = "sfx" }, -- Elevator Bell Synth Chimes 11
	{ key = "bell_firefly_bell", id = 9114302628, volume = 0.7, kind = "sfx" }, -- Elevator Bell Synth Chimes 12
	-- UI
	{ key = "ui_click", id = 9119717523, volume = 0.4, kind = "sfx" }, -- Switch Click 2
	{ key = "ui_open", id = 9119717529, volume = 0.4, kind = "sfx" }, -- Switch Click 1
	{ key = "error", id = 9119717529, volume = 0.4, kind = "sfx", speed = 0.6 },
	{ key = "buy", id = 9113728049, volume = 0.55, kind = "sfx" }, -- Cash Register 2
	{ key = "stamp", id = 9113728625, volume = 0.6, kind = "sfx" }, -- Cash Register hatch
	-- music
	{ key = "music_lobby", id = 140517328454242, volume = 0.35, kind = "music", loop = true }, -- "innocent soft funny"
	{ key = "music_round", id = 99190652411254, volume = 0.3, kind = "music", loop = true }, -- "energetic funny fast run play fun"
}

local byKey: { [string]: Row } = {}
for _, row in ROWS do
	byKey[row.key] = row
end

local Sounds = {}

Sounds.rows = ROWS

function Sounds.get(key: string): Row?
	return byKey[key]
end

-- Bell cosmetic id -> sound key. "" or an unknown id: the plain bell.
function Sounds.bellKey(bellId: string): string
	local key = "bell_" .. bellId
	return if byKey[key] then key else "bell"
end

return Sounds
