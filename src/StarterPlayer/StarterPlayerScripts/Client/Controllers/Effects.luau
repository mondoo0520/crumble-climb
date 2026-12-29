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
local fallSpeed = 0 -- fastest fall since the last landing or air move
local own, received, droppedRange, droppedGone = 0, 0, 0, 0

local function rootOf(owner: Player): BasePart?
	local character = owner.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

-- Returns how many instances the effect uses.
local function draw(owner: Player, name: string, position: Vector3, direction: Vector3?): number
	local target = renderer
	if not target then
		return 0
	end
	local slot = SLOTS[name]
	local style = Styles.get(if slot then owner:GetAttribute(slot) else nil)
	return target.play(name, style, position, direction, rootOf(owner), os.clock())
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

local function onFrame()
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
function Effects.preview(name: string, styleId: string): boolean
	local target = renderer
	local root = rootOf(player)
	if not target or not root or not SLOTS[name] then
		return false
	end
	local look = root.CFrame.LookVector
	target.play(name, Styles.get(styleId), root.Position, if name == "WallKick" then -look else look, root, os.clock())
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
