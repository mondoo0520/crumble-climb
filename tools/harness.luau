--!strict
-- Runs the Studio sources under src/ in Lune, unchanged.
-- Modules only see the names listed in `environment`, so any other global is an error.

local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")

local ROOT = "src"
local harness = { Vector3 = (roblox :: any).Vector3, Vector2 = (roblox :: any).Vector2, CFrame = (roblox :: any).CFrame }

local paths: { [any]: string } = {}
local nodes: { [string]: any } = {}
local loaded: { [string]: { value: any } } = {}

-- Read everything up front: fs calls yield, which is not allowed inside __index.
local folders: { [string]: boolean } = {}
local sources: { [string]: string } = {}
local function scan(folder: string)
	folders[folder] = true
	for _, name in fs.readDir(folder) do
		local path = folder .. "/" .. name
		if fs.isDir(path) then
			scan(path)
		elseif string.sub(name, -5) == ".luau" then
			sources[string.sub(path, 1, -6)] = fs.readFile(path)
		end
	end
end
scan(ROOT)

-- Stand-in for an Instance: indexing walks the folder tree.
local function node(path: string): any
	if nodes[path] then
		return nodes[path]
	end
	local self = setmetatable({}, {
		__index = function(_, key: string)
			if key == "Parent" then
				return node(assert(string.match(path, "^(.*)/[^/]+$"), "no parent: " .. path))
			end
			local child = path .. "/" .. key
			if folders[child] or sources[child] then
				return node(child)
			end
			error(`{key} is not a child of {path}`, 2)
		end,
	})
	nodes[path] = self
	paths[self] = path
	return self
end

local game = {
	GetService = function(_, name: string)
		return node(ROOT .. "/" .. name)
	end,
}

local function requireNode(target: any): any
	local path = assert(paths[target], "require needs a module under src/")
	local entry = loaded[path]
	if not entry then
		local environment = {
			script = node(path),
			game = game,
			require = requireNode,
			Vector3 = harness.Vector3,
			Vector2 = harness.Vector2, -- Config.Ui uses it
			CFrame = harness.CFrame, -- Shared.TowerGeometry needs it
			math = math,
			table = table,
			string = string,
			assert = assert,
			error = error,
			setmetatable = setmetatable,
			tostring = tostring,
			type = type,
			pairs = pairs,
			ipairs = ipairs,
			next = next,
			select = select,
			tonumber = tonumber,
			typeof = typeof,
			pcall = pcall,
			print = print,
			rawget = rawget,
			rawset = rawset,
			getmetatable = getmetatable,
			os = { time = os.time, clock = os.clock },
		}
		local chunk = luau.load(assert(sources[path], "no source for " .. path), {
			debugName = path,
			environment = environment,
			injectGlobals = false,
		})
		entry = { value = (chunk :: any)() }
		loaded[path] = entry
	end
	return entry.value
end

-- load("ReplicatedStorage/Shared/Reach")
function harness.load(path: string): any
	return requireNode(node(ROOT .. "/" .. path))
end

-- Deterministic stand-in for Random.new(seed).
function harness.rng(seed: number): any
	local state = seed % 2147483646 + 1
	local function unit(): number
		state = state * 48271 % 2147483647
		return (state - 1) / 2147483646
	end
	for _ = 1, 4 do
		unit()
	end
	return {
		NextNumber = function(_, min: number, max: number): number
			return min + (max - min) * unit()
		end,
		NextInteger = function(_, min: number, max: number): number
			return math.min(max, min + math.floor((max - min + 1) * unit()))
		end,
	}
end

return harness
