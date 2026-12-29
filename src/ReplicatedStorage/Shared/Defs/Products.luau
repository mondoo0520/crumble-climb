--!strict
-- Robux items as one flat array (CONTRACT 12.3, PLAN 8.2). id = 0 means switched off: not shown, not
-- prompted, never granted. Nothing here exists on Roblox yet; ids go in after the owner agrees.
-- robux is the planned price, for reference only: a shop must show the live price from Roblox.

export type Product = {
	key: string,
	kind: "pass" | "product",
	id: number,
	robux: number,
	name: string,
	coins: number?, -- products only
}

local Products: { Product } = {
	{ key = "DoubleCoins", kind = "pass", id = 0, robux = 149, name = "코인 2배" },
	{ key = "Vip", kind = "pass", id = 0, robux = 199, name = "VIP" },
	{ key = "BundleMoon", kind = "pass", id = 0, robux = 199, name = "달토끼 묶음" },
	{ key = "BundleFirefly", kind = "pass", id = 0, robux = 199, name = "반딧불 묶음" },

	{ key = "CoinsSmall", kind = "product", id = 0, robux = 49, name = "코인 한 줌", coins = 500 },
	{ key = "CoinsMedium", kind = "product", id = 0, robux = 129, name = "코인 한 자루", coins = 1500 },
	{ key = "CoinsLarge", kind = "product", id = 0, robux = 399, name = "코인 한 수레", coins = 5000 },
}

return Products
