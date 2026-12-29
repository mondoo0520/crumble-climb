--!strict
-- Attendance rewards. One stamp per UTC day; after the last stamp the cycle starts over.

local Attendance = {}

-- Coins per stamp at level 1: 900 in total.
Attendance.Rewards = { 60, 80, 100, 120, 140, 160, 240 }

-- The reward grows evenly from 1x at level 1 to MaxFactor at FullLevel and stays there.
Attendance.MaxFactor = 2
Attendance.FullLevel = 50

return Attendance
