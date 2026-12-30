--!strict
-- Shows ability effects: the player's own at once, everyone else's through the AbilityFx remote.
-- The sender's WT_Fx* attributes pick the look (monetization hook: looks only, no text, no prompts).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Net = require(Shared:WaitForChild("Net"))
local Renderer = require(script:WaitForChild("Renderer"))
local Styles = require(script:WaitForChild("Styles"))

local fx = Config.Effects
local MODULE_TIMEOUT = 10
local BURST_LIMIT = 200
local PREVIEW_SLOW = 3 -- a real effect is over in a third of a second, too short to judge it
local STAGE = { Size = 10, Thick = 0.1, Time = 1.1, Color = Color3.fromRGB(43, 34, 58) } -- dark ground for a try-on

-- Which attribute dresses which effect. Denied is private feedback and always looks the same.
local SLOTS: { [string]: string } = {
	DoubleJump = "WT_FxTrail",
	WallKick = "WT_FxTrail",
	Dash = "WT_FxDash",
	Land = "WT_FxLand",
}
local BURST_NAMES = { "DoubleJump", "Dash", "WallKick", "Land" }

local player = Players.LocalPlayer
local Effects = {}

local renderer: Renderer.Renderer? = nil
local remote: RemoteEvent? = nil
local stage: Part? = nil
local stageUntil = 0
local fallSpeed = 0 -- fastest fall since the last landing or air move
local own, received, droppedRange, droppedGone = 0, 0, 0, 0

local function rootOf(owner: Player): BasePart?
	local character = owner.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

-- Effects at the feet are drawn a fixed way below the root. Small bodies have their root lower: without this
-- the effect would lie under the floor.
local function lift(name: string, root: BasePart?): Vector3
	local humanoid = root and root.Parent and root.Parent:FindFirstChildOfClass("Humanoid")
	if not root or not humanoid or (name ~= "DoubleJump" and name ~= "Land") then
		return Vector3.zero
	end
	local soles = humanoid.HipHeight + root.Size.Y / 2
	return Vector3.yAxis * math.max(0, fx.FeetOffset - soles)
end

-- Returns how many instances the effect uses.
local function draw(owner: Player, name: string, position: Vector3, direction: Vector3?): number
	local target = renderer
	if not target then
		return 0
	end
	local slot = SLOTS[name]
	local style = Styles.get(if slot then owner:GetAttribute(slot) else nil)
	local root = rootOf(owner)
	return target.play(name, style, position + lift(name, root), direction, root, os.clock())
end

local function onFired(name: string, info: { position: Vector3, direction: Vector3? })
	local shared = SLOTS[name] ~= nil
	if not shared and name ~= "Denied" then
		return
	end
	if shared then
		local speed = fallSpeed
		fallSpeed = 0
		if name == "Land" and speed < fx.LandMinSpeed then
			return
		end
	end
	own += 1
	draw(player, name, info.position, info.direction)
	if shared and remote then
		remote:FireServer(name, info.position, info.direction)
	end
end

local function onReceived(userId: number, name: string, position: Vector3, direction: Vector3?)
	if player:GetAttribute("WT_ReduceFx") == true then
		return -- settings: the effects of others are off, the own ones stay
	end
	local sender = Players:GetPlayerByUserId(userId)
	if not sender or not SLOTS[name] then
		droppedGone += 1
		return
	end
	local camera = Workspace.CurrentCamera
	if not camera or (camera.CFrame.Position - position).Magnitude > fx.MaxDistance then
		droppedRange += 1
		return
	end
	received += 1
	draw(sender, name, position, direction)
end

-- Most looks are pale and so is the plaza floor.
local function showStage(root: BasePart)
	local disc = stage
	if not disc then
		return
	end
	local humanoid = root.Parent and root.Parent:FindFirstChildOfClass("Humanoid")
	local soles = if humanoid then humanoid.HipHeight + root.Size.Y / 2 else fx.FeetOffset
	disc.CFrame = CFrame.new(root.Position - Vector3.yAxis * soles) * CFrame.Angles(0, 0, math.pi / 2)
	disc.Transparency = 0.1
	stageUntil = os.clock() + STAGE.Time
end

local function onFrame()
	if stage and stageUntil > 0 and os.clock() >= stageUntil then
		stageUntil = 0
		stage.Transparency = 1
	end
	if renderer then
		renderer.step(os.clock())
	end
	local root = rootOf(player)
	if root then
		fallSpeed = math.max(fallSpeed, -root.AssemblyLinearVelocity.Y)
	end
end

local function playHere(name: string): number
	local root = rootOf(player)
	if not root then
		return 0
	end
	local look = root.CFrame.LookVector
	return draw(player, name, root.Position, if name == "WallKick" then -look else look)
end

-- Studio-only hook, see the ops below.
local function installDebug()
	local hook = Instance.new("BindableFunction")
	hook.Name = "WT_FxDebug"
	hook.OnInvoke = function(op: string, value: any): any
		local target = renderer
		if not target then
			return { ok = false, error = "not started" }
		end
		if op == "state" then
			local stats = target.stats()
			return {
				ok = true,
				own = own,
				received = received,
				droppedRange = droppedRange,
				droppedGone = droppedGone,
				droppedCap = stats.droppedCap,
				liveEffects = stats.liveEffects,
				liveInstances = stats.liveInstances,
				pooledInstances = stats.pooledInstances,
				totalInstances = stats.totalInstances,
				remote = remote ~= nil,
			}
		elseif op == "play" then
			if value ~= "Denied" and not SLOTS[value] then
				return { ok = false, error = "unknown effect" }
			end
			return { ok = true, instances = playHere(value) }
		elseif op == "style" then
			-- Local only: other players do not see attributes set by a client.
			local id = tostring(value or "")
			player:SetAttribute("WT_FxTrail", id)
			player:SetAttribute("WT_FxDash", id)
			player:SetAttribute("WT_FxLand", id)
			return { ok = true, id = id, known = Styles.has(id) }
		elseif op == "burst" then
			for i = 1, math.clamp(tonumber(value) or 0, 0, BURST_LIMIT) do
				playHere(BURST_NAMES[(i - 1) % #BURST_NAMES + 1])
			end
			return { ok = true, live = target.stats().liveEffects, cap = fx.MaxLive }
		end
		return { ok = false, error = "unknown op" }
	end
	hook.Parent = player
end

-- Shop try-on: plays one effect at the own character with the given look, whatever is equipped.
-- Slowed down. Nobody moves meanwhile, so a dash streak crosses the view by itself.
function Effects.preview(name: string, styleId: string): boolean
	local target = renderer
	local root = rootOf(player)
	if not target or not root or not SLOTS[name] then
		return false
	end
	showStage(root)
	local style, now = Styles.get(styleId), os.clock()
	local camera = Workspace.CurrentCamera
	if name == "Dash" and camera then
		local side = camera.CFrame.RightVector
		target.play(name, style, root.Position - side * Config.Move.DashDistance / 2, side, nil, now, PREVIEW_SLOW)
		return true
	end
	local look = root.CFrame.LookVector
	target.play(name, style, root.Position + lift(name, root), if name == "WallKick" then -look else look, root, now, PREVIEW_SLOW)
	return true
end

-- Plaza displays: plays one effect with the given look at a place in the world, tied to no character.
function Effects.playAt(name: string, styleId: string, position: Vector3, direction: Vector3?): boolean
	local target = renderer
	if not target or not SLOTS[name] then
		return false
	end
	target.play(name, Styles.get(styleId), position, direction, nil, os.clock())
	return true
end

function Effects.init()
	renderer = Renderer.new(Workspace)
	local disc = Instance.new("Part")
	disc.Name = "TryOnStage"
	disc.Shape = Enum.PartType.Cylinder
	disc.Size = Vector3.new(STAGE.Thick, STAGE.Size, STAGE.Size)
	disc.Color = STAGE.Color
	disc.Material = Enum.Material.SmoothPlastic
	disc.Transparency = 1
	disc.Anchored = true
	disc.CanCollide, disc.CanTouch, disc.CanQuery = false, false, false
	disc.CastShadow = false
	disc.Parent = Workspace
	stage = disc
end

function Effects.start()
	RunService.PreRender:Connect(onFrame)
	if RunService:IsStudio() then
		installDebug()
	end

	local module = script.Parent:WaitForChild("Movement", MODULE_TIMEOUT)
	if module and module:IsA("ModuleScript") then
		local ok, movement = pcall(require, module)
		if ok then
			(movement :: any).Fired:Connect(onFired)
		else
			warn(`[Effects] movement not loaded: {movement}`)
		end
	end

	-- Last, because it waits for the server to create the remote.
	local event = Net.get("AbilityFx")
	remote = event
	event.OnClientEvent:Connect(onReceived)
end

return Effects
