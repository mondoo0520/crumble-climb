--!strict
-- Client copy of the player's saved state: the ProfileSync snapshot plus the player attributes.
-- Works with defaults until the server sends something. Windows read only this module.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage.Shared.Config)
local Net = require(ReplicatedStorage.Shared.Net)
local Signal = require(ReplicatedStorage.Shared.Signal)

export type Settings = { sensitivity: number, sound: number, music: number, reduceFx: boolean }
export type Snapshot = {
	owned: { string },
	titles: { string },
	equipped: { [string]: string }, -- trail, dash, land, bell
	title: string,
	attendance: { day: number, claimable: boolean, nextIn: number },
	settings: Settings,
	passes: { [string]: boolean },
	stats: { [string]: number },
}
-- What changed: "sync" (a new snapshot), "coins", "level" (level, xp, title), "settings".
export type Change = "sync" | "coins" | "level" | "settings"
export type Cosmetic = { id: string, slot: string, name: string, price: number?, pass: string?, order: number? }
export type Product = { key: string, kind: string, id: number, robux: number?, name: string, coins: number? }

local WATCHED: { [string]: Change } = {
	WT_Coins = "coins",
	WT_Level = "level",
	WT_Xp = "level",
	WT_XpNext = "level",
	WT_Title = "level",
}

local snapshot: Snapshot = {
	owned = {},
	titles = {},
	equipped = { trail = "", dash = "", land = "", bell = "" },
	title = "",
	attendance = { day = 0, claimable = false, nextIn = 0 },
	settings = { sensitivity = 1, sound = 0.8, music = 0.5, reduceFx = false },
	passes = {},
	stats = {},
}
local synced = false
local syncedAt = 0
local subject: Instance? = nil -- the local player
local keepUntil: { [string]: number } = {} -- setting key -> os.clock() until which the local value wins
local sendToken: { [string]: number } = {}
local changed: Signal.Signal<Change> = Signal.new()

local Profile = { Changed = changed }

local function attribute(name: string): any
	return if subject then subject:GetAttribute(name) else nil
end

function Profile.get(): Snapshot
	return snapshot
end

-- False until the first ProfileSync arrived.
function Profile.isSynced(): boolean
	return synced
end

function Profile.coins(): number
	return tonumber(attribute("WT_Coins")) or 0
end

-- Level, xp gathered in this level, xp this level needs.
function Profile.level(): (number, number, number)
	return tonumber(attribute("WT_Level")) or 1, tonumber(attribute("WT_Xp")) or 0, tonumber(attribute("WT_XpNext")) or 0
end

function Profile.owns(id: string): boolean
	return table.find(snapshot.owned, id) ~= nil
end

function Profile.hasTitle(id: string): boolean
	return table.find(snapshot.titles, id) ~= nil
end

function Profile.hasPass(key: string): boolean
	return snapshot.passes[key] == true
end

-- Seconds until the next stamp, 0 when one can be taken now.
function Profile.stampIn(): number
	local attendance = snapshot.attendance
	if attendance.claimable then
		return 0
	end
	return math.max(0, attendance.nextIn - (os.clock() - syncedAt))
end

-- Also true when the wait of the last snapshot ran out since then.
function Profile.canClaim(): boolean
	local attendance = snapshot.attendance
	return synced and (attendance.claimable or (attendance.nextIn > 0 and Profile.stampIn() == 0))
end

-- A table from Shared.Defs, or nil when that module is missing or broken.
function Profile.defs(name: string): any
	local shared = ReplicatedStorage:FindFirstChild("Shared")
	local folder = shared and shared:FindFirstChild("Defs")
	local module = folder and folder:FindFirstChild(name)
	if not module or not module:IsA("ModuleScript") then
		return nil
	end
	local ok, result = pcall(require :: any, module)
	return if ok and type(result) == "table" then result else nil
end

-- The rows may sit at the top of the table or one level down; `field` names a row.
local function rowsOf(source: any, field: string): { any }
	local rows = {}
	local function collect(from: { [any]: any }, depth: number)
		for _, value in from do
			if type(value) == "table" then
				if type(value[field]) == "string" then
					table.insert(rows, value)
				elseif depth < 2 then
					collect(value, depth + 1)
				end
			end
		end
	end
	if type(source) == "table" then
		collect(source, 1)
	end
	return rows
end

-- All cosmetics in display order; empty when the table is missing.
function Profile.cosmetics(): { Cosmetic }
	local rows = rowsOf(Profile.defs("Cosmetics"), "slot") :: { Cosmetic }
	table.sort(rows, function(a, b)
		local x, y = a.order or 0, b.order or 0
		return if x == y then a.id < b.id else x < y
	end)
	return rows
end

-- The product row, only while it is on sale (id is not 0).
function Profile.product(key: string): Product?
	for _, row in rowsOf(Profile.defs("Products"), "key") do
		if row.key == key then
			return if type(row.id) == "number" and row.id ~= 0 then row else nil
		end
	end
	return nil
end

-- The cheapest cosmetic for coins that the player does not own.
function Profile.nextCosmetic(): Cosmetic?
	local best: Cosmetic? = nil
	local bestPrice = math.huge
	for _, row in Profile.cosmetics() do
		local price = row.price
		if price and price > 0 and price < bestPrice and not row.pass and not Profile.owns(row.id) then
			best, bestPrice = row, price
		end
	end
	return best
end

-- Applies what this client can apply. Sound and music are read by the sound part (M4).
local function applySettings()
	local settings = snapshot.settings
	pcall(function()
		UserInputService.MouseDeltaSensitivity = settings.sensitivity -- mouse only; touch and gamepad have no such property
	end)
	if subject then
		subject:SetAttribute("WT_ReduceFx", settings.reduceFx)
	end
end

local LIMITS = {
	sensitivity = { Config.Ui.Settings.Sensitivity.Min, Config.Ui.Settings.Sensitivity.Max },
	sound = { 0, 1 },
	music = { 0, 1 },
}

local function cleanSetting(key: string, value: any): any
	if key == "reduceFx" then
		return if type(value) == "boolean" then value else nil
	end
	local limit = (LIMITS :: any)[key]
	if limit and type(value) == "number" and value == value then
		return math.clamp(value, limit[1], limit[2])
	end
	return nil
end

-- Applies the change at once and sends it when no further change follows for a moment.
function Profile.set(key: string, value: any)
	local clean = cleanSetting(key, value)
	local settings = snapshot.settings :: any
	if clean == nil or settings[key] == clean then
		return
	end
	settings[key] = clean
	keepUntil[key] = os.clock() + Config.Ui.Settings.KeepLocal
	applySettings()
	changed:Fire("settings")

	local token = (sendToken[key] or 0) + 1
	sendToken[key] = token
	task.delay(Config.Ui.Settings.SendDelay, function()
		if sendToken[key] == token then
			Net.get("Settings"):FireServer(key, clean)
		end
	end)
end

-- Copies the fields that have the right type, so a partial snapshot never breaks a window.
local function onSync(new: any)
	if type(new) ~= "table" then
		return
	end
	local target = snapshot :: any
	for _, key in { "owned", "titles", "equipped", "passes", "stats" } do
		if type(new[key]) == "table" then
			target[key] = new[key]
		end
	end
	if type(new.title) == "string" then
		snapshot.title = new.title
	end
	local attendance = new.attendance
	if type(attendance) == "table" then
		snapshot.attendance = {
			day = tonumber(attendance.day) or 0,
			claimable = attendance.claimable == true,
			nextIn = tonumber(attendance.nextIn) or 0,
		}
	end
	if type(new.settings) == "table" then
		local now = os.clock()
		for key, value in new.settings do
			local clean = cleanSetting(key, value)
			if clean ~= nil and now >= (keepUntil[key] or 0) then
				(snapshot.settings :: any)[key] = clean
			end
		end
		applySettings()
	end
	synced = true
	syncedAt = os.clock()
	changed:Fire("sync")
end

-- Reads the attributes of this instance (the local player; a stand-in in Edit previews).
function Profile.bind(instance: Instance)
	subject = instance
	for name, change in WATCHED do
		instance:GetAttributeChangedSignal(name):Connect(function()
			changed:Fire(change)
		end)
	end
	applySettings()
end

function Profile.init()
	Profile.bind(Players.LocalPlayer)
end

function Profile.start()
	Net.get("ProfileSync").OnClientEvent:Connect(onSync)
end

return Profile
