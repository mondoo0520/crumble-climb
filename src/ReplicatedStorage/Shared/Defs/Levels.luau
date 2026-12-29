--!strict
-- Level curve and titles. Levels only feed name tags, titles and the attendance reward, never power.

export type Title = {
	id: string,
	name: string,
	desc: string,
	stat: string, -- a key of profile.stats, or "stamps" for the attendance cycle
	goal: number,
}

local Levels = {}

-- Xp from level n to n + 1 is First + Step * (n - 1). One coin of base play income is one xp.
Levels.Curve = {
	Cap = 50,
	First = 60, -- level 2 comes within the first round (about 120 coins)
	Step = 150, -- level 10 at 5,940 xp, level 50 at 179,340 xp
}

-- In display order.
Levels.Titles = {
	{ id = "first_finish", name = "종 친 사람", desc = "탑 정상에 처음 오르기", stat = "finishes", goal = 1 },
	{ id = "finish_10", name = "정상 단골", desc = "탑을 10번 완등하기", stat = "finishes", goal = 10 },
	{ id = "clean_finish", name = "스치지도 않음", desc = "장애물에 한 번도 닿지 않고 완등하기", stat = "cleanFinishes", goal = 1 },
	{ id = "wins_5", name = "맨 앞사람", desc = "둘 이상이 오른 판에서 1등 5번 하기", stat = "wins", goal = 5 },
	{ id = "floors_100", name = "백 층 등반가", desc = "층을 모두 합쳐 100개 통과하기", stat = "floors", goal = 100 },
	{ id = "stamps_7", name = "개근 도장", desc = "출석 도장 7칸을 다 채우기", stat = "stamps", goal = 7 },
} :: { Title }

return Levels
