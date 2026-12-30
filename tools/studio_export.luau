-- Studio -> src/ export, step 1 of 2. Run this in the Edit datamodel through the Studio MCP (execute_luau).
-- It prints every script under the managed roots to the Studio log as hex chunks and returns "<runId> <count>".
-- Step 2 (local): node tools/pull.js <runId>   reads the Studio log file and writes the files under src/.
-- Nothing is sent anywhere; the Studio log is a local file.
local ROOTS = {
	{ "ReplicatedStorage", "Shared" },
	{ "ServerScriptService", "Server" },
	{ "StarterPlayer", "StarterPlayerScripts", "Client" },
	{ "ReplicatedFirst", "Loading" },
}
local CHUNK = 800 -- the log cuts lines near 1000 characters

local run = string.format("%d%04d", os.time(), math.random(0, 9999))
local count = 0

local function hex(s: string): string
	return (string.gsub(s, ".", function(c)
		return string.format("%02x", string.byte(c))
	end))
end

for _, root in ROOTS do
	local inst: Instance? = game:GetService(root[1])
	for i = 2, #root do
		inst = inst and inst:FindFirstChild(root[i])
	end
	if inst then
		for _, d in inst:GetDescendants() do
			if d:IsA("LuaSourceContainer") then
				local parts = {}
				local cur: Instance? = d
				while cur and cur ~= game do
					table.insert(parts, 1, cur.Name)
					cur = cur.Parent
				end
				local data = hex((d :: any).Source)
				local n = math.max(1, math.ceil(#data / CHUNK))
				for i = 1, n do
					print(`@@WTX|{run}|{table.concat(parts, "/")}|{d.ClassName}|{i}|{n}|{string.sub(data, (i - 1) * CHUNK + 1, i * CHUNK)}`)
				end
				count += 1
			end
		end
	end
	task.wait()
end
print(`@@WTX|{run}|END|{count}`)
return `{run} {count}`
