--!strict
-- Everything a player can wear, as one flat array (CONTRACT 12.3). A row has either a coin price or
-- a pass key from Defs.Products. Ids of trail, dash and land are also ids in Effects.Styles.
-- Looks only: no row may change how a player moves.

export type Slot = "trail" | "dash" | "land" | "bell"
export type Cosmetic = {
	id: string,
	slot: Slot,
	name: string,
	price: number?, -- coins
	pass: string?, -- owned as long as the player owns this pass
	order: number, -- inside its slot
}

local Cosmetics: { Cosmetic } = {
	-- Coins: 20 rows, 37,750 together. An average round pays about 120.
	{ id = "soda_pop", slot = "trail", name = "톡톡 소다", price = 200, order = 1 },
	{ id = "pudding", slot = "trail", name = "말랑 푸딩", price = 500, order = 2 },
	{ id = "clover", slot = "trail", name = "행운 풀잎", price = 900, order = 3 },
	{ id = "rain", slot = "trail", name = "소나기 한 줄", price = 1400, order = 4 },
	{ id = "grape", slot = "trail", name = "포도 젤리", price = 2000, order = 5 },
	{ id = "cotton", slot = "trail", name = "솜사탕 구름", price = 2800, order = 6 },
	{ id = "night", slot = "trail", name = "밤하늘 산책", price = 4000, order = 7 },
	{ id = "aurora", slot = "trail", name = "오로라 커튼", price = 6000, order = 8 },

	{ id = "pencil", slot = "dash", name = "연필로 슥", price = 250, order = 1 },
	{ id = "lemon", slot = "dash", name = "레몬 찌릿", price = 700, order = 2 },
	{ id = "jellyfish", slot = "dash", name = "해파리 물결", price = 1500, order = 3 },
	{ id = "gold_leaf", slot = "dash", name = "금가루 휘리릭", price = 2600, order = 4 },
	{ id = "peacock", slot = "dash", name = "공작 꼬리깃", price = 4200, order = 5 },

	{ id = "chalk", slot = "land", name = "분필 가루 폴싹", price = 300, order = 1 },
	{ id = "leaves", slot = "land", name = "낙엽 바스락", price = 800, order = 2 },
	{ id = "puddle", slot = "land", name = "물웅덩이 첨벙", price = 1800, order = 3 },
	{ id = "star_candy", slot = "land", name = "별사탕 와르르", price = 3500, order = 4 },

	{ id = "spoon_bell", slot = "bell", name = "숟가락 땡", price = 300, order = 1 },
	{ id = "door_bell", slot = "bell", name = "초인종 딩동", price = 1200, order = 2 },
	{ id = "goose_bell", slot = "bell", name = "거위 꽥", price = 2800, order = 3 },

	-- Passes. Hidden while the pass id is 0.
	{ id = "vip_ribbon", slot = "trail", name = "금빛 리본", pass = "Vip", order = 9 },

	{ id = "moon_trail", slot = "trail", name = "달토끼 발자국", pass = "BundleMoon", order = 10 },
	{ id = "moon_dash", slot = "dash", name = "달토끼 깡충", pass = "BundleMoon", order = 6 },
	{ id = "moon_land", slot = "land", name = "달가루 사뿐", pass = "BundleMoon", order = 5 },
	{ id = "moon_bell", slot = "bell", name = "떡방아 쿵덕", pass = "BundleMoon", order = 4 },

	{ id = "firefly_trail", slot = "trail", name = "반딧불 산책", pass = "BundleFirefly", order = 11 },
	{ id = "firefly_dash", slot = "dash", name = "반딧불 휙", pass = "BundleFirefly", order = 7 },
	{ id = "firefly_land", slot = "land", name = "풀숲 화르륵", pass = "BundleFirefly", order = 6 },
	{ id = "firefly_bell", slot = "bell", name = "풀벌레 찌르르", pass = "BundleFirefly", order = 5 },
}

return Cosmetics
