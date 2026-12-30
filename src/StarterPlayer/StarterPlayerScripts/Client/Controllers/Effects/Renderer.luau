--!strict
-- Draws effects from a fixed pool: every instance is made in Renderer.new, none later.
-- One effect uses at most one ring (4 instances) with dust (2), or one band (3) with dust (2).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Styles = require(script.Parent:WaitForChild("Styles"))

local fx = Config.Effects
local move = Config.Move

type Ring = { a: Attachment, b: Attachment, left: Beam, right: Beam }
type Band = { tail: Attachment, head: Attachment, beam: Beam }
type Dust = { at: Attachment, emitter: ParticleEmitter }
type Live = {
	startAt: number,
	slow: number, -- 1 is normal speed, 3 takes three times as long
	life: number,
	origin: Vector3,
	direction: Vector3,
	root: BasePart?,
	reach: number, -- how far the band head has come
	opacity: number,
	ringLife: number, -- a ring fades on its own clock when dust outlives it
	ringFrom: number,
	ringTo: number,
	ring: Ring?,
	band: Band?,
	dust: Dust?,
}
export type Stats = {
	liveEffects: number,
	liveInstances: number,
	pooledInstances: number,
	totalInstances: number,
	droppedCap: number,
}
export type Renderer = {
	play: (
		name: string,
		style: Styles.Style,
		position: Vector3,
		direction: Vector3?,
		root: BasePart?,
		now: number,
		slow: number?
	) -> number,
	step: (now: number) -> (),
	stats: () -> Stats,
	destroy: () -> (),
}

local RING_PARTS, BAND_PARTS, DUST_PARTS = 4, 3, 2
local HALF_CIRCLE = 4 / 3 -- bezier handle length that turns one beam into half a circle
local RING_SEGMENTS = 14

-- Fades are made once: no sequence is built while playing.
local FADE_STEPS = 24
local ringFade: { NumberSequence } = {}
local bandFade: { NumberSequence } = {}
for i = 0, FADE_STEPS do
	ringFade[i] = NumberSequence.new(i / FADE_STEPS)
	bandFade[i] = NumberSequence.new(1, i / FADE_STEPS) -- the tail end is always clear
end
local DUST_FADE = NumberSequence.new(0.15, 1)
local WALL_SPREAD = Vector2.new(50, 50)
local FLOOR_SPREAD = Vector2.new(85, 85)

local Renderer = {}

function Renderer.new(parent: Instance): Renderer
	-- Attachments need a part; this one is a speck nobody can touch.
	local holder = Instance.new("Part")
	holder.Name = "AbilityEffects"
	holder.Anchored = true
	holder.CanCollide = false
	holder.CanTouch = false
	holder.CanQuery = false
	holder.CastShadow = false
	holder.Transparency = 1
	holder.Size = Vector3.one * 0.05
	holder.CFrame = CFrame.new(Config.Tower.Origin)

	local rings: { Ring } = {}
	local bands: { Band } = {}
	local dusts: { Dust } = {}
	local live: { Live } = {} -- oldest first
	local idle: { Live } = {}
	local droppedCap = 0

	local function attachment(): Attachment
		local made = Instance.new("Attachment")
		made.Parent = holder
		return made
	end
	local function beam(from: Attachment, to: Attachment, segments: number): Beam
		local made = Instance.new("Beam")
		made.Attachment0 = from
		made.Attachment1 = to
		made.FaceCamera = true
		made.LightInfluence = 0
		made.Segments = segments
		made.Enabled = false
		made.Parent = holder
		return made
	end

	for _ = 1, fx.Pool.Ring do
		local a, b = attachment(), attachment()
		table.insert(rings, { a = a, b = b, left = beam(a, b, RING_SEGMENTS), right = beam(a, b, RING_SEGMENTS) })
	end
	for _ = 1, fx.Pool.Band do
		local tail, head = attachment(), attachment()
		table.insert(bands, { tail = tail, head = head, beam = beam(tail, head, 1) })
	end
	for _ = 1, fx.Pool.Dust do
		local at = attachment()
		local emitter = Instance.new("ParticleEmitter")
		emitter.Enabled = false
		emitter.Rate = 0
		emitter.EmissionDirection = Enum.NormalId.Top
		emitter.Lifetime = NumberRange.new(fx.Dust.Time * 0.6, fx.Dust.Time)
		emitter.Rotation = NumberRange.new(0, 360)
		emitter.Drag = 4
		emitter.Transparency = DUST_FADE
		emitter.LightInfluence = 0.5
		emitter.Parent = at
		table.insert(dusts, { at = at, emitter = emitter })
	end
	for _ = 1, fx.MaxLive do
		table.insert(idle, {
			startAt = 0,
			slow = 1,
			life = 1,
			origin = Vector3.zero,
			direction = Vector3.zAxis,
			root = nil,
			reach = 0,
			opacity = 1,
			ringLife = 1,
			ringFrom = 0,
			ringTo = 0,
			ring = nil,
			band = nil,
			dust = nil,
		})
	end
	holder.Parent = parent

	local function release(index: number)
		local e = table.remove(live, index) :: Live
		local ring, band, dust = e.ring, e.band, e.dust
		if ring then
			ring.left.Enabled = false
			ring.right.Enabled = false
			table.insert(rings, ring)
			e.ring = nil
		end
		if band then
			band.beam.Enabled = false
			table.insert(bands, band)
			e.band = nil
		end
		if dust then
			dust.emitter:Clear()
			table.insert(dusts, dust)
			e.dust = nil
		end
		e.root = nil
		table.insert(idle, e)
	end

	-- Drops the oldest effect that holds a piece of this kind.
	local function makeRoom(kind: "ring" | "band" | "dust")
		for index, e in live do
			if (kind == "ring" and e.ring) or (kind == "band" and e.band) or (kind == "dust" and e.dust) then
				droppedCap += 1
				release(index)
				return
			end
		end
	end

	local function takeRing(e: Live, style: Styles.Style, look: { Time: number, From: number, To: number, Width: number })
		if #rings == 0 then
			makeRoom("ring")
		end
		local ring = table.remove(rings) :: Ring
		e.ring = ring
		e.ringLife, e.ringFrom, e.ringTo = look.Time, look.From, look.To
		local width = look.Width * math.min(1, style.ringWidth)
		for i = 1, 2 do
			local half = if i == 1 then ring.left else ring.right
			half.Color = style.color
			half.LightEmission = style.glow
			half.Width0 = width
			half.Width1 = width
			half.Enabled = true
		end
	end

	local function takeBand(e: Live, style: Styles.Style)
		if #bands == 0 then
			makeRoom("band")
		end
		local band = table.remove(bands) :: Band
		e.band = band
		band.beam.Color = style.color
		band.beam.LightEmission = style.glow
		band.beam.Width0 = fx.Band.Width * math.min(1, style.bandTail)
		band.beam.Width1 = fx.Band.Width
		band.beam.Enabled = true
	end

	local function takeDust(
		e: Live,
		style: Styles.Style,
		position: Vector3,
		up: Vector3,
		spread: Vector2,
		count: number,
		speed: number?
	)
		if #dusts == 0 then
			makeRoom("dust")
		end
		local dust = table.remove(dusts) :: Dust
		e.dust = dust
		local side = if math.abs(up.Y) > 0.9 then Vector3.xAxis else Vector3.yAxis:Cross(up).Unit
		dust.at.WorldCFrame = CFrame.fromMatrix(position, side, up)
		local emitter = dust.emitter
		emitter.Texture = style.dustTexture
		emitter.Color = style.color
		emitter.Size = style.dustSize
		emitter.LightEmission = style.glow
		emitter.Acceleration = style.dustDrag
		emitter.SpreadAngle = spread
		local fastest = speed or fx.Dust.Speed
		emitter.Speed = NumberRange.new(fastest * 0.5, fastest)
		emitter.TimeScale = 1 / e.slow
		emitter:Emit(count)
	end

	local function update(e: Live, now: number)
		local age = (now - e.startAt) / e.slow
		local t = math.clamp(age / (if e.ring then e.ringLife else e.life), 0, 1)
		local fade = math.round((1 - e.opacity * (1 - t)) * FADE_STEPS)

		local ring = e.ring
		if ring then
			local radius = e.ringFrom + (e.ringTo - e.ringFrom) * (1 - (1 - t) * (1 - t))
			local curve = radius * HALF_CIRCLE
			ring.a.WorldPosition = e.origin - Vector3.zAxis * radius
			ring.b.WorldPosition = e.origin + Vector3.zAxis * radius
			ring.left.CurveSize0, ring.left.CurveSize1 = curve, -curve
			ring.right.CurveSize0, ring.right.CurveSize1 = -curve, curve
			ring.left.Transparency = ringFade[fade]
			ring.right.Transparency = ringFade[fade]
		end

		local band = e.band
		if band then
			-- Follow the body along the dash line, so a wall or a late packet never bends the band.
			if age <= move.DashTime then
				local root = e.root
				local ahead = if root and root.Parent
					then (root.Position - e.origin):Dot(e.direction)
					else move.DashDistance * age / move.DashTime
				e.reach = math.clamp(ahead - fx.Band.Gap, e.reach, move.DashDistance)
			end
			band.head.WorldPosition = e.origin + e.direction * e.reach
			band.tail.WorldPosition = e.origin + e.direction * (e.reach * t * t)
			band.beam.Transparency = bandFade[fade]
		end
	end

	local self = {}

	-- Returns the number of instances in use for this effect.
	function self.play(
		name: string,
		style: Styles.Style,
		position: Vector3,
		direction: Vector3?,
		root: BasePart?,
		now: number,
		slow: number?
	): number
		if #idle == 0 then
			droppedCap += 1
			release(1)
		end
		local e = table.remove(idle) :: Live
		local feet = position - Vector3.yAxis * fx.FeetOffset
		e.startAt = now
		e.slow = math.max(1, slow or 1)
		e.origin = feet
		e.opacity = style.opacity
		e.reach = 0

		if name == "DoubleJump" then
			e.life = fx.Ring.Time
			takeRing(e, style, fx.Ring)
			if style.ringDust > 0 then
				e.life = fx.Dust.Time
				takeDust(e, style, feet, Vector3.yAxis, FLOOR_SPREAD, style.ringDust)
			end
		elseif name == "Dash" then
			local flat = if direction then Vector3.new(direction.X, 0, direction.Z) else Vector3.zero
			e.direction = if flat.Magnitude > 0.01 then flat.Unit else Vector3.zAxis
			e.origin = position
			e.root = root
			e.life = fx.Band.Time
			takeBand(e, style)
			if style.bandDust > 0 then
				takeDust(e, style, position, -e.direction, WALL_SPREAD, style.bandDust)
			end
		elseif name == "WallKick" then
			local normal = if direction and direction.Magnitude > 0.01 then direction.Unit else Vector3.yAxis
			e.life = fx.Dust.Time
			takeDust(e, style, position - normal * fx.WallOffset, normal, WALL_SPREAD, fx.Dust.WallCount)
		elseif name == "Land" then
			e.life = fx.Dust.Time
			local from = feet + Vector3.yAxis * fx.Dust.LandLift
			e.origin = from -- on the ground, half of the ring would be under it
			takeRing(e, style, fx.LandRing)
			takeDust(e, style, from, Vector3.yAxis, FLOOR_SPREAD, fx.Dust.LandCount, fx.Dust.LandSpeed)
		elseif name == "Denied" then
			e.life = fx.Denied.Time
			takeRing(e, style, fx.Denied)
		else
			table.insert(idle, e)
			return 0
		end
		table.insert(live, e)
		update(e, now)
		return (if e.ring then RING_PARTS else 0) + (if e.band then BAND_PARTS else 0) + (if e.dust then DUST_PARTS else 0)
	end

	function self.step(now: number)
		for index = #live, 1, -1 do
			local e = live[index]
			if now - e.startAt >= e.life * e.slow then
				release(index)
			else
				update(e, now)
			end
		end
	end

	function self.stats(): Stats
		local pooled = #rings * RING_PARTS + #bands * BAND_PARTS + #dusts * DUST_PARTS
		local total = fx.Pool.Ring * RING_PARTS + fx.Pool.Band * BAND_PARTS + fx.Pool.Dust * DUST_PARTS
		return {
			liveEffects = #live,
			liveInstances = total - pooled,
			pooledInstances = pooled,
			totalInstances = total,
			droppedCap = droppedCap,
		}
	end

	function self.destroy()
		table.clear(live)
		holder:Destroy()
	end

	return self
end

return Renderer
