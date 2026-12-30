--!strict
-- Tips on the cover, and which one comes next. Pure logic: the caller brings the random number.
-- Only things that are true in the code. `facts` names the value in Config behind a tip: tools/test_loading.luau
-- compares them, and every number in a text needs one. When a rule of the game changes, its tip changes too.

export type Input = "keyboard" | "touch" | "gamepad"
export type Fact = { path: string, value: number }
export type Tip = {
	text: string,
	input: Input?, -- only for players who use this
	shop: boolean?, -- at most one tip in five, and only what a player gains
	facts: { Fact }?,
}

local Tips = {}

Tips.MaxLength = 32 -- characters: one line on the narrowest phone

Tips.List = {
	-- Moves, with the button of the current input
	{ input = "keyboard", text = "공중에서 Space를 한 번 더 누르면 이단 점프예요" },
	{ input = "touch", text = "공중에서 점프 버튼을 또 누르면 이단 점프예요" },
	{ input = "gamepad", text = "공중에서 A를 한 번 더 누르면 이단 점프예요" },
	{ input = "keyboard", text = "왼쪽 Shift를 누르면 가던 쪽으로 대시해요" },
	{ input = "touch", text = "대시 버튼을 누르면 가던 쪽으로 대시해요" },
	{ input = "gamepad", text = "X를 누르면 가던 쪽으로 대시해요" },
	{ input = "keyboard", text = "공중에서 벽 옆에 붙어 Space를 누르면 벽을 차요" },
	{ input = "touch", text = "공중에서 벽 옆에 붙어 점프를 누르면 벽을 차요" },
	{ input = "gamepad", text = "공중에서 벽 옆에 붙어 A를 누르면 벽을 차요" },
	{ text = "같은 벽은 이어서 못 차요. 벽을 번갈아 차세요" },
	{
		text = "대시는 1.5초마다, 공중에서는 한 번만 쓸 수 있어요",
		facts = { { path = "Move.DashCooldown", value = 1.5 }, { path = "Move.AirDashes", value = 1 } },
	},
	{ text = "이단 점프에 대시를 이으면 훨씬 멀리 건너가요" },
	{ text = "광장 연습 코스에서 점프와 대시를 먼저 익혀 보세요" },
	-- Rules that are easy to miss
	{ text = "금빛으로 반짝이는 발판이 다음에 밟을 곳이에요" },
	{ text = "빨간 것에 닿으면 그 층 시작 발판으로 돌아가요" },
	{ text = "깜빡이는 발판은 곧 사라져요. 얼른 건너가세요" },
	{ text = "문이 열리고 70초가 지나면 아래층부터 무너져요", facts = { { path = "Round.FirstCollapse", value = 70 } } },
	{ text = "무너질 층은 10초 전에 색이 바뀌고 알림이 떠요", facts = { { path = "Round.CollapseWarn", value = 10 } } },
	{ text = "완등한 사람이 나올수록 탑이 더 빨리 무너져요" },
	{ text = "층이 무너져도 끝이 아니에요. 유령으로 계속 올라요" },
	{ text = "늦게 와도 문으로 가면 남은 층부터 올라가요" },
	-- Coins
	{ text = "유령이 되기 전에 완등하면 100코인을 받아요", facts = { { path = "Reward.Finish", value = 100 } } },
	{ text = "조금이라도 오르면 판이 끝날 때 20코인을 받아요", facts = { { path = "Reward.TakePart", value = 20 } } },
	{ text = "출석 도장은 하루에 하나, 레벨이 높을수록 더 받아요" },
	-- Settings and shop
	{ text = "설정에서 소리와 남의 효과를 줄일 수 있어요" },
	{ shop = true, text = "상점에서는 사기 전에 효과를 입어 볼 수 있어요" },
	{ shop = true, text = "상점 치장은 모양만 바꿔요. 능력은 누구나 같아요" },
} :: { Tip }

-- Whether a player with this input gets to see the tip.
function Tips.fits(tip: Tip, input: string): boolean
	return tip.input == nil or tip.input == input
end

-- Index of the next tip: any that fits the input, except the one shown last. `roll` is from 0 up to, not including, 1.
function Tips.pick(input: string, last: number?, roll: number): number
	local count = 0
	for i, tip in Tips.List do
		if i ~= last and Tips.fits(tip, input) then
			count += 1
		end
	end
	local skip = math.clamp(math.floor(roll * count), 0, count - 1)
	for i, tip in Tips.List do
		if i ~= last and Tips.fits(tip, input) then
			if skip == 0 then
				return i
			end
			skip -= 1
		end
	end
	return 1
end

return Tips
