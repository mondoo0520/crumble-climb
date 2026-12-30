--!strict
-- Tests for the loading screen. Run from the project folder: lune run tools/test_loading.luau
-- Part 1 tests the tips and the look. Part 2 runs the real Travel controller against small fakes and a fake clock.

local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local roblox: any = require("@lune/roblox")
local harness = require("./harness")

local CONTROLLERS = "src/StarterPlayer/StarterPlayerScripts/Client/Controllers/"

local Tips = harness.load("ReplicatedFirst/Loading/Tips")
local Look = harness.load("ReplicatedFirst/Loading/Look")
local Config = harness.load("ReplicatedStorage/Shared/Config")
local TowerGeometry = harness.load("ReplicatedStorage/Shared/TowerGeometry")

local passed, total = 0, 0
local function check(ok: any, name: string)
	total += 1
	if ok then
		passed += 1
	else
		print("FAIL " .. name)
	end
end
local function equal(value: any, expected: any, name: string)
	check(value == expected, `{name}: got {value}, expected {expected}`)
end

-- Part 1 -------------------------------------------------------------------

local INPUTS = { "keyboard", "touch", "gamepad" }
local PHONE = { X = 749, Y = 388 }

do -- tips
	check(#Tips.List >= 12, "at least 12 tips")
	local seen: { [string]: boolean } = {}
	for i, tip in Tips.List do
		local text = tip.text
		local length = utf8.len(text) or 0
		check(length >= 10 and length <= Tips.MaxLength, `tip {i} has {length} characters`)
		check(not seen[text], `tip {i} is there once`)
		seen[text] = true
		check(tip.input == nil or table.find(INPUTS, tip.input), `tip {i} input`)
		if not tip.input then
			for _, word in { "Space", "Shift", "버튼", "A를", "X를" } do
				check(not string.find(text, word, 1, true), `tip {i} names "{word}" for everybody`)
			end
		end
		check((tip.shop == true) == (string.find(text, "상점", 1, true) ~= nil), `tip {i} shop mark`)

		-- Numbers: every fact is what Config says, and every numeral in the text is one of the facts.
		local known: { [number]: boolean } = {}
		for _, fact in tip.facts or {} do
			local value: any = Config
			for key in string.gmatch(fact.path, "[^.]+") do
				value = type(value) == "table" and value[key]
			end
			equal(fact.value, value, `tip {i}: {fact.path}`)
			known[fact.value] = true
		end
		for numeral in string.gmatch(text, "%d+%.?%d*") do
			check(known[tonumber(numeral) :: number], `tip {i}: {numeral} has no source`)
		end
	end
end

do -- choice of tips
	local rng = harness.rng(7)
	for _, input in INPUTS do
		local fitting, shop = 0, 0
		for _, tip in Tips.List do
			if Tips.fits(tip, input) then
				fitting += 1
				shop += if tip.shop then 1 else 0
			end
		end
		check(fitting >= 12, `{input}: {fitting} tips`)
		check(shop / fitting <= 0.2, `{input}: {shop} of {fitting} are about the shop`)

		local last: number? = nil
		local wrong, repeated, kinds = 0, 0, 0
		local shown: { [number]: boolean } = {}
		for _ = 1, 5000 do
			local index = Tips.pick(input, last, rng:NextNumber(0, 1))
			wrong += if Tips.fits(Tips.List[index], input) then 0 else 1
			repeated += if index == last then 1 else 0
			kinds += if shown[index] then 0 else 1
			shown[index] = true
			last = index
		end
		equal(wrong, 0, input .. ": tips for another input")
		equal(repeated, 0, input .. ": the same tip twice in a row")
		equal(kinds, fitting, input .. ": every fitting tip comes up")
	end
	check(Tips.List[Tips.pick("touch", nil, 0)] and Tips.List[Tips.pick("touch", nil, 1)], "both ends of the roll")
end

do -- look
	-- HUD.Tokens needs engine types: small stand-ins keep the numbers.
	local path = CONTROLLERS .. "HUD/Tokens.luau"
	local names = setmetatable({}, {
		__index = function(_, name: string)
			return name
		end,
	})
	local Tokens = (luau.load(fs.readFile(path), {
		debugName = path,
		environment = {
			Color3 = {
				fromRGB = function(...: number)
					return { ... }
				end,
			},
			Font = {
				new = function(family: string, weight: string)
					return { family = family, weight = weight }
				end,
			},
			Enum = { FontWeight = names, EasingStyle = names },
			TweenInfo = { new = function() end },
		},
		injectGlobals = false,
	}) :: any)()
	local function same(value: { number }, expected: { number }, name: string)
		equal(table.concat(value, ","), if expected then table.concat(expected, ",") else nil, name)
	end
	for name, color in Look.Color do
		same(color, Tokens.Color[name], "color " .. name)
	end
	equal(#Look.Floors, Config.Tower.Floors, "one color per floor")
	for i, color in Look.Floors do
		same(color, Tokens.Floors[i], "floor color " .. i)
	end
	for _, name in { "Body", "Strong" } do
		equal(Look.Font.Family, Tokens.Font[name].family, "font family")
		equal(Look.Font[name], Tokens.Font[name].weight, "font weight " .. name)
	end

	local scale = Config.Ui.Scale
	equal(Look.Scale.ReferenceX, scale.Reference.X, "scale reference X")
	equal(Look.Scale.ReferenceY, scale.Reference.Y, "scale reference Y")
	equal(Look.Scale.Min, scale.Min, "smallest scale")
	equal(Look.Scale.Max, scale.Max, "largest scale")
	equal(Look.scaleFor(PHONE.X, PHONE.Y), scale.Min, "scale on a phone")
	check(math.abs(Look.scaleFor(1920, 1080) - 1080 / 568) < 1e-6, "scale on 1080p")

	-- A Hangul line is at most 0.65 of its size per character (measured in Studio: 0.54 with spaces).
	local tip = Look.Lines.Tip
	local room = PHONE.X / Look.scaleFor(PHONE.X, PHONE.Y) - 2 * tip.Side - tip.Badge - tip.Gap
	check(Tips.MaxLength * tip.Size * 0.65 <= room, `the longest tip fits on a phone: {room}`)

	local columns = Look.Columns
	local ranks = table.clone(columns.FallRank)
	table.sort(ranks)
	equal(table.concat(ranks, ""), "12345678", "each column has its own turn to fall")
	check(Look.Time.Rise - 7 * columns.RiseStep >= 0.1 and Look.Time.Fall - 7 * columns.FallStep >= 0.2, "columns are not too fast")
	local word = ""
	for _, block in Look.Title.Blocks do
		word ..= block.glyph
		check(Look.Floors[block.floor], block.glyph .. " has a floor color")
	end
	equal(word, "와르르타워", "title")
	for _, block in Look.Drift.Blocks do
		check(Look.Floors[block.floor], "drifting block has a floor color")
	end

	-- Times of CONTRACT 15.3
	equal(Look.Time.Tip, 4.5, "seconds per tip")
	equal(Look.Time.Fall, 0.4, "time to uncover")
	check(Look.Join.Min == 1.5 and Look.Join.Max == 10, "joining")
	check(Look.Time.Limit > Look.Join.Max, "the limit comes after the longest join")
	local travel = Look.Travel
	check(travel.Min == 0.7 and travel.Max == 1.5 and travel.Patience == 1.2, "travelling")
	check(travel.Near > Config.Tower.DoorMargin, "the cover comes before the server's door")
	check(Config.Round.Depart > Look.Time.Rise, "the screen is covered before the move to the plaza")
end

-- Part 2: Travel -----------------------------------------------------------

local STEP = 1 / 60
local HALF = Config.Tower.FloorSize / 2
local TRAVEL = CONTROLLERS .. "Travel.luau"
local source = fs.readFile(TRAVEL)

-- Stand-in for an Instance with attributes and children.
local function instance(class: string, children: { [string]: any }?, fields: { [string]: any }?): any
	local self: any = fields or {}
	local attributes: { [string]: any } = {}
	self.children = children or {}
	function self:FindFirstChild(name: string): any
		return self.children[name]
	end
	self.WaitForChild = self.FindFirstChild
	function self:FindFirstChildOfClass(name: string): any
		for _, child in self.children do
			if child:IsA(name) then
				return child
			end
		end
		return nil
	end
	function self:IsA(name: string): boolean
		return name == class
	end
	function self:GetAttribute(name: string): any
		return attributes[name]
	end
	function self:SetAttribute(name: string, value: any)
		attributes[name] = value
	end
	return self
end

local function signal(): any
	local handlers = {}
	return {
		Connect = function(_, handler: any)
			table.insert(handlers, handler)
		end,
		Fire = function(_, ...: any)
			for _, handler in handlers do
				handler(...)
			end
		end,
	}
end

-- One client with the real Travel. The player stands in the plaza, far from the tower, while a round runs.
local function boot(options: { join: boolean?, noCover: boolean? }?): any
	local sim: any = { now = 100, held = false, shows = 0, extra = 0, warnings = 0, longest = 0 }

	function sim.spawn(position: any)
		sim.root = instance("BasePart", nil, { Position = position, AssemblyLinearVelocity = roblox.Vector3.zero })
		sim.humanoid = instance("Humanoid", nil, { Health = 100 })
		sim.player.Character = instance("Model", { HumanoidRootPart = sim.root, Humanoid = sim.humanoid })
	end

	local Cover: any = {}
	local upAt, limit = 0, 0
	sim.up = false
	sim.cover = Cover
	function Cover.show(info: any)
		if not sim.up then
			sim.up, upAt = true, sim.now
			sim.shows += 1
		end
		limit = sim.now + info.limit + sim.extra
		sim.place, sim.line = info.place, info.line
	end
	function Cover.change(text: any)
		sim.place, sim.line = text.place or sim.place, text.line or sim.line
	end
	function Cover.hide()
		if sim.up then
			sim.up = false
			sim.lasted = sim.now - upAt
		end
	end
	function Cover.visible(): boolean
		return sim.up
	end
	function Cover.shownFor(): number
		return if sim.up then sim.now - upAt else 0
	end
	function Cover.extra(): number
		return sim.extra
	end
	local Movement = {
		hold = function(on: boolean)
			sim.held = on
		end,
	}

	local pad = instance("BasePart", nil, { Position = roblox.Vector3.new(-18, 0.5, -80) })
	sim.lobby = instance("Folder", { SpawnLocation = pad })
	sim.tower = instance("Model")
	sim.player = instance("Player")
	sim.round = instance("Folder")
	sim.round:SetAttribute("Phase", "Active")
	sim.round:SetAttribute("ThemeName", "장난감 상자")
	sim.player:SetAttribute("WT_Current", 1)
	local notice, heartbeat = signal(), signal()
	sim.spawn(pad.Position + roblox.Vector3.new(0, 3, 0))

	local function module(value: any): any
		return instance("ModuleScript", nil, { value = value })
	end
	local loading = { Look = module(Look), Cover = if options and options.noCover then nil else module(Cover) }
	local services: { [string]: any } = {
		Players = { LocalPlayer = sim.player },
		ReplicatedFirst = instance("ReplicatedFirst", { Loading = instance("Folder", loading) }),
		ReplicatedStorage = instance("ReplicatedStorage", {
			Shared = instance("Folder", {
				Config = module(Config),
				TowerGeometry = module(TowerGeometry),
				Net = module({
					get = function()
						return { OnClientEvent = notice }
					end,
					round = function()
						return sim.round
					end,
				}),
			}),
		}),
		RunService = { Heartbeat = heartbeat },
		Workspace = instance("Workspace", { Lobby = sim.lobby, Tower = sim.tower }),
	}
	local chunk: any = luau.load(source, {
		debugName = TRAVEL,
		environment = {
			script = { Parent = instance("Folder", { Movement = module(Movement) }) },
			game = {
				GetService = function(_, name: string): any
					return services[name]
				end,
			},
			require = function(target: any): any
				return target.value
			end,
			os = {
				clock = function(): number
					return sim.now
				end,
			},
			warn = function()
				sim.warnings += 1
			end,
			math = math, type = type, pcall = pcall,
		},
		injectGlobals = false,
	} :: any)
	sim.travel = chunk()

	-- `seconds` of frames. `each` runs before every frame.
	function sim.run(seconds: number, each: (() -> ())?)
		for _ = 1, math.round(seconds / STEP) do
			sim.now += STEP
			if each then
				each()
			end
			sim.root.Position += sim.root.AssemblyLinearVelocity * STEP
			if sim.up and sim.now >= limit then
				Cover.hide()
			end
			heartbeat:Fire(STEP)
			sim.longest = math.max(sim.longest, Cover.shownFor())
		end
	end
	function sim.walk(velocity: any)
		sim.root.AssemblyLinearVelocity = velocity
	end
	-- Studs between the body and the edge of the floor 1 plate, on the plaza side.
	function sim.gap(): number
		return -sim.root.Position.Z - HALF
	end
	function sim.stand(gap: number)
		sim.root.AssemblyLinearVelocity = roblox.Vector3.zero
		sim.root.Position = roblox.Vector3.new(-18, 3.5, -HALF - gap)
	end
	-- What the server does: puts the body there and tells the client.
	function sim.arrive(floor: number)
		sim.walk(roblox.Vector3.zero)
		sim.root.Position = if floor == 0
			then pad.Position + roblox.Vector3.new(0, 3, 0)
			else TowerGeometry.startCFrame(floor).Position
		notice:Fire("Arrive", floor)
	end
	function sim.depart()
		notice:Fire("Depart")
	end
	function sim.build(floor: number)
		sim.tower.children["Floor" .. floor] = instance("Model", { StartPad = instance("BasePart") })
	end
	-- Walks up to the door until the cover comes.
	function sim.approach()
		sim.stand(20)
		sim.walk(roblox.Vector3.new(0, 0, 32))
		sim.run(0.32)
	end
	function sim.idle(name: string)
		check(not sim.up and not sim.held and sim.travel.state() == "none", name .. ": nothing is left behind")
	end

	if options and options.join then
		Cover.show({ place = "탑 앞 광장", line = "", limit = 12 })
	end
	sim.travel.init()
	sim.travel.start()
	return sim
end

local FORWARD = roblox.Vector3.new(0, 0, 32)

do -- joining
	local sim = boot({ join = true })
	check(sim.held, "held while the game loads")
	sim.run(3)
	check(sim.held and sim.up, "still held after 3 s")
	sim.player:SetAttribute("WT_Loaded", true)
	sim.cover.hide()
	sim.run(STEP)
	sim.idle("after joining")

	sim = boot({ join = true }) -- the loading script died: the cover goes by its own limit
	sim.run(12.1)
	sim.idle("limit of the join cover")

	sim = boot({ noCover = true })
	sim.approach()
	sim.arrive(1)
	sim.idle("without the Cover module")
end

do -- going in
	local sim = boot()
	sim.build(1)
	sim.stand(20)
	sim.walk(FORWARD)
	local shownAt: number? = nil
	sim.run(0.4, function()
		shownAt = shownAt or (if sim.up then sim.gap() else nil)
	end)
	check(shownAt and shownAt > Config.Tower.DoorMargin, `up before the server's door: {shownAt}`)
	check(not sim.held, "no hold before the answer")
	equal(sim.place, "탑 1층", "place")
	equal(sim.line, "이번 탑: 장난감 상자", "line")
	sim.arrive(1)
	check(sim.held, "held from the answer on")
	sim.run(1.5)
	check(sim.lasted >= 0.7 and sim.lasted <= 0.75, `goes as soon as it may: {sim.lasted}`)
	equal(sim.shows, 1, "one cover")
	sim.idle("inside")

	sim.arrive(1) -- fell down, was hit, came back as a ghost
	sim.run(0.5)
	sim.arrive(3)
	sim.run(0.5)
	equal(sim.shows, 1, "no cover for moves inside the tower")
	check(not sim.held, "and no hold")

	sim = boot() -- the floor does not stream in
	sim.approach()
	sim.arrive(1)
	sim.run(2)
	check(math.abs(sim.lasted - 1.5) < 0.03, `never longer than 1.5 s: {sim.lasted}`)
	sim.idle("floor missing")

	sim = boot() -- the floor comes late
	sim.approach()
	sim.arrive(1)
	sim.run(0.8)
	check(sim.up and sim.held, "waits for the floor")
	sim.build(1)
	sim.run(STEP * 2)
	sim.idle("floor late")
end

do -- who gets a cover at the door
	local sim = boot()
	sim.stand(9)
	sim.run(1)
	equal(sim.shows, 0, "not for somebody who stands near the tower")
	sim.walk(roblox.Vector3.new(20, 0, 0))
	sim.run(1)
	equal(sim.shows, 0, "nor for walking past it")
	sim.stand(20)
	sim.run(1)
	equal(sim.shows, 0, "nor farther away")

	sim = boot()
	sim.round:SetAttribute("Phase", "Intermission")
	sim.approach()
	equal(sim.shows, 0, "not while the door is closed")
	sim.arrive(0) -- pushed off the building site
	sim.run(0.5)
	equal(sim.shows, 0, "nor when the server clears the site")
	sim.stand(5)
	sim.run(1)
	sim.round:SetAttribute("Phase", "Active")
	sim.run(STEP)
	equal(sim.shows, 1, "at once for somebody who waits at the door when it opens")
end

do -- no answer
	local sim = boot()
	sim.approach()
	sim.stand(7)
	sim.run(1.5)
	check(math.abs(sim.lasted - 1.2) < 0.03, `patience: {sim.lasted}`)
	sim.idle("no answer")
	sim.walk(FORWARD * 0.2)
	sim.run(1)
	equal(sim.shows, 1, "not again on the same spot")
	sim.arrive(1)
	sim.run(0.5)
	equal(sim.shows, 1, "a late answer gets none either")
	check(not sim.held, "and no hold")

	sim = boot()
	sim.approach()
	sim.stand(7)
	sim.run(1.5)
	sim.approach()
	equal(sim.shows, 2, "again after stepping back")
end

do -- going out
	local sim = boot()
	sim.build(1)
	sim.approach()
	sim.arrive(1)
	sim.run(1)
	sim.depart()
	check(sim.up and sim.held, "covered and held at the end of the round")
	equal(sim.place, "탑 앞 광장", "place")
	sim.round:SetAttribute("Phase", "Ending")
	sim.run(Config.Round.Depart)
	sim.arrive(0)
	sim.run(1)
	check(sim.lasted >= 0.7 and sim.lasted <= 0.75, `goes as soon as it may: {sim.lasted}`)
	sim.idle("back in the plaza")
	sim.round:SetAttribute("Phase", "Intermission")
	sim.run(1)
	sim.round:SetAttribute("Phase", "Active")
	sim.run(1)
	equal(sim.shows, 2, "nothing until the next approach")
	sim.approach()
	equal(sim.shows, 3, "and then a new one")

	sim = boot() -- "Arrive" 0 never comes
	sim.depart()
	sim.run(2)
	check(math.abs(sim.lasted - 1.5) < 0.03, `gives up: {sim.lasted}`)
	sim.idle("no plaza")

	sim = boot() -- the round ends right after going in
	sim.approach()
	sim.arrive(1)
	sim.depart()
	equal(sim.place, "탑 앞 광장", "the text follows")
	sim.arrive(0)
	sim.run(2)
	equal(sim.shows, 1, "still one cover")
	sim.idle("in and out")
end

do -- other places
	local sim = boot()
	sim.player:SetAttribute("WT_Current", 5)
	sim.player:SetAttribute("WT_Ghost", true)
	sim.approach()
	equal(sim.place, "탑 5층", "late entry")
	check(string.find(sim.line, "유령", 1, true), "a ghost is told so")
	sim = boot()
	sim.arrive(9)
	equal(sim.place, "탑 정상", "summit")
	sim = boot()
	sim.round:SetAttribute("ThemeName", nil)
	sim.arrive(1)
	check(sim.line ~= "" and not string.find(sim.line, "nil", 1, true), "no theme name")
end

do -- trouble
	local sim = boot()
	sim.approach()
	sim.arrive(1)
	sim.humanoid.Health = 0
	sim.run(STEP)
	sim.idle("death")

	sim = boot()
	sim.approach()
	sim.arrive(1)
	sim.spawn(roblox.Vector3.new(-18, 3.5, -80))
	sim.run(STEP)
	sim.idle("new character")

	sim = boot()
	sim.humanoid.Health = 0
	sim.depart()
	equal(sim.shows, 0, "no cover for a dead body")

	sim = boot() -- somebody else takes the cover down
	sim.approach()
	sim.arrive(1)
	sim.cover.hide()
	sim.run(STEP)
	sim.idle("cover gone")

	sim = boot() -- errors
	sim.approach()
	sim.arrive(1)
	sim.cover.extra = function()
		error("broken")
	end
	sim.run(1)
	sim.idle("error in a frame")
	equal(sim.warnings, 1, "said once")
	sim = boot()
	sim.cover.show = function()
		error("broken")
	end
	sim.approach()
	sim.arrive(1)
	sim.idle("error in show")

	sim = boot() -- DebugHold
	sim.build(1)
	sim.extra = 5
	sim.approach()
	sim.arrive(1)
	sim.run(7)
	check(sim.lasted >= 5.7 and sim.lasted <= 5.8, `DebugHold adds its seconds: {sim.lasted}`)
end

do -- anything in any order: never stuck, never longer than an answer at the last moment allows
	local rng = harness.rng(11)
	local stuck, longest = 0, 0
	for _ = 1, 300 do
		local sim = boot()
		if rng:NextInteger(1, 2) == 1 then
			sim.build(1)
		end
		for _ = 1, 25 do
			local pick = rng:NextInteger(1, 9)
			if pick == 1 then
				sim.approach()
			elseif pick == 2 then
				sim.arrive(rng:NextInteger(1, 9))
			elseif pick == 3 then
				sim.arrive(0)
			elseif pick == 4 then
				sim.depart()
			elseif pick == 5 then
				sim.humanoid.Health = 0
			elseif pick == 6 then
				sim.spawn(roblox.Vector3.new(-18, 3.5, -80))
			elseif pick == 7 then
				sim.round:SetAttribute("Phase", ({ "Intermission", "Active", "Ending" })[rng:NextInteger(1, 3)])
			else
				sim.stand(rng:NextInteger(-10, 20))
			end
			sim.run(rng:NextNumber(0, 0.6))
		end
		longest = math.max(longest, sim.longest)
		sim.stand(60)
		sim.run(4)
		if sim.up or sim.held or sim.travel.state() ~= "none" then
			stuck += 1
		end
	end
	equal(stuck, 0, "stuck covers")
	print(string.format("longest cover of the random runs: %.2f s", longest))
end

print(`{passed}/{total} passed`)
process.exit(if passed == total then 0 else 1)
