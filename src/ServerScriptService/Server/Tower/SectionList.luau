--!strict
-- Every section module, in a fixed order. Add new sections at the end.

local Sections = script.Parent.Sections
local Validator = require(script.Parent.Validator)

export type Section = {
	Id: string,
	Tag: string,
	Moving: boolean?, -- has moving parts or hazards
	layout: (ctx: Validator.Context) -> Validator.Layout,
}

local list: { Section } = {
	require(Sections.SteppingStones),
	require(Sections.HighSteps),
	require(Sections.DashGaps),
	require(Sections.Chimney),
	require(Sections.SpinBars),
	require(Sections.VanishPads),
	require(Sections.MovingPads),
	require(Sections.SweepBridge),
	require(Sections.LongGap),
	require(Sections.ClosingDoors),
	require(Sections.LaserLane),
	require(Sections.ZigzagWalls),
	require(Sections.BounceChain),
	require(Sections.Medley),
}

return list
