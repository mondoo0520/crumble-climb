--!strict
-- Where everything in the plaza stands. Pure positions from Config.Lobby, no instances.
-- World x and z; heights count from the deck top, which is level with the tower origin.

local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config)
local Reach = require(Shared.Reach)

local lobby = Config.Lobby
local P = lobby.Practice

export type Item = {
	name: string, -- unique
	kind: string, -- a function in Pieces
	cframe: CFrame, -- bottom center on the deck, front is -Z
	template: string?, -- model in ServerStorage.Templates that replaces the look
	variant: number?,
	flat: boolean?, -- part of the ground: other pieces may stand on it
}
export type Block = { x0: number, x1: number, z0: number, z1: number, top: number }
export type Practice = {
	step: Block,
	first: Block,
	second: Block,
	third: Block,
	exit: Block,
	shaftX: number,
	kicks: { Vector3 }, -- wall contacts from the first to the last
	hops: { Reach.Hop },
}

local Layout = { DeckTop = Config.Tower.Origin.Y }

function Layout.at(x: number, z: number, yaw: number?): CFrame
	return CFrame.new(x, Layout.DeckTop, z) * CFrame.Angles(0, math.rad(yaw or 0), 0)
end

-- Small things around the edge: { kind, x, z, yaw, variant }
local DECOR: { { any } } = {
	{ "Lamp", -29.5, -61, 0 },
	{ "Lamp", 9, -46, 0 },
	{ "Lamp", -44, -34, 0 },
	{ "Lamp", 12, -31, 0 },
	{ "Lamp", 40, -31, 0 },
	{ "Lamp", 66, -48, 0 },
	{ "Lamp", 4, -68, 0 },
	{ "Lamp", 44, -68, 0 },
	{ "Tree", -54, -33, 0, 1 },
	{ "Tree", 64, -34, 40, 2 },
	{ "Tree", 24, -66.5, 80, 1 }, -- its crown is 7.6 wide: clear of the fence behind it
	{ "Tree", 65, -67, 10, 2 },
	{ "Rings", 28, -36, 0 },
	{ "Letters", -14, -68.5, 0 },
	{ "Letters", 52, -34, 0 },
}

function Layout.items(): { Item }
	local items: { Item } = {
		{ name = "Ground", kind = "Ground", cframe = Layout.at(0, 0), flat = true },
		{ name = "Fence", kind = "Fence", cframe = Layout.at(0, 0) },
		{ name = "Practice", kind = "Practice", cframe = Layout.at(0, 0) },
	}
	local function add(name: string, kind: string, template: string?, variant: number?)
		local place = (lobby.Places :: any)[name]
		local cframe = Layout.at(place.X, place.Z, place.Yaw)
		table.insert(items, { name = name, kind = kind, cframe = cframe, template = template, variant = variant })
	end
	add("Gate", "Gate", "Gate")
	add("Stall", "Stall", "Stall")
	add("StampStand", "StampStand", "StampStand")
	add("Display", "Display")
	add("Finishes", "Board", "BoardFrame", 1)
	add("Weekly", "Board", "BoardFrame", 2)
	add("Pedestals", "Pedestals")
	table.insert(items, { name = "Wall", kind = "Wall", cframe = Layout.at(-55.4, -54, -90) })
	for i, row in DECOR do
		table.insert(items, {
			name = `{row[1]}{i}`,
			kind = row[1],
			cframe = Layout.at(row[2], row[3], row[4]),
			variant = row[5],
		})
	end
	return items
end

function Layout.practice(): Practice
	local function block(x0: number, spec: any): Block
		return { x0 = x0, x1 = x0 + spec.Length, z0 = P.Z - spec.Depth / 2, z1 = P.Z + spec.Depth / 2, top = spec.Top }
	end
	local step = block(P.StartX, { Length = P.Step.Length, Depth = P.First.Depth, Top = P.Step.Top })
	local first = block(step.x1, P.First)
	local second = block(first.x1 + P.DoubleGap, P.Second)
	local third = block(second.x1 + P.DashGap, P.Third)

	local shaft = P.Shaft
	local shaftX = third.x1 - shaft.Depth / 2 - 0.5
	-- The first contact is on the wall that lets the last kick end on the exit side (+Z).
	local side = if shaft.Kicks % 2 == 0 then 1 else -1
	local kicks = {}
	for i = 0, shaft.Kicks do
		table.insert(kicks, Vector3.new(shaftX, third.top + shaft.Lead + i * shaft.KickRise, P.Z + side * shaft.Width / 2))
		side = -side
	end
	local exit: Block = {
		x0 = shaftX - P.Exit.Length / 2,
		x1 = shaftX + P.Exit.Length / 2,
		z0 = P.Z + shaft.Width / 2,
		z1 = P.Z + shaft.Width / 2 + P.Exit.Depth,
		top = kicks[#kicks].Y,
	}

	local function hop(kind: string, x0: number, y0: number, x1: number, y1: number): Reach.Hop
		return { kind = kind, from = Vector3.new(x0, y0, P.Z), to = Vector3.new(x1, y1, P.Z) }
	end
	local hops = {
		hop("jump", step.x0 - 1, 0, step.x0, step.top),
		hop("jump", step.x1 - 1, step.top, first.x0, first.top),
		hop("double", first.x1, first.top, second.x0, second.top),
		hop("dashjump", second.x1, second.top, third.x0, third.top),
		{ kind = "jump", from = Vector3.new(shaftX, third.top, P.Z), to = kicks[1] },
	}
	for i = 1, shaft.Kicks do
		table.insert(hops, { kind = "wall", from = kicks[i], to = kicks[i + 1] })
	end
	return {
		step = step,
		first = first,
		second = second,
		third = third,
		exit = exit,
		shaftX = shaftX,
		kicks = kicks,
		hops = hops,
	}
end

return Layout
