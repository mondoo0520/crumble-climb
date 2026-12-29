--!strict
-- Every section module, in a fixed order. Add new sections at the end.

local Sections = script.Parent.Sections
local Validator = require(script.Parent.Validator)

export type Section = {
	Id: string,
	Tag: string,
	layout: (ctx: Validator.Context) -> Validator.Layout,
}

local list: { Section } = {
	require(Sections.SteppingStones),
	require(Sections.HighSteps),
	require(Sections.DashGaps),
	require(Sections.Chimney),
}

return list
