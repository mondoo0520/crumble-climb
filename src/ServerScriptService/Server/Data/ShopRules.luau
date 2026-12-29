--!strict
-- Who may buy, equip and keep a cosmetic. Pure logic; reasons are those of ShopResult (CONTRACT 12.3).
-- hasPass: whether the player owns the pass of this row; nil while that is not known yet.

type Row = { id: string, slot: string, price: number?, pass: string? }
type Profile = { coins: number, owned: { [string]: boolean }, equipped: any }

local ShopRules = {}

ShopRules.SLOTS = { "trail", "dash", "land", "bell" }

-- Rows by id.
function ShopRules.index(rows: { any }): { [string]: any }
	local byId = {}
	for _, row in rows do
		byId[row.id] = row
	end
	return byId
end

function ShopRules.owns(row: Row, profile: Profile, hasPass: boolean?): boolean
	if row.pass then
		return hasPass == true
	end
	return profile.owned[row.id] == true
end

function ShopRules.canBuy(row: Row?, profile: Profile?, hasPass: boolean?): (boolean, string)
	if not profile then
		return false, "notReady"
	elseif not row then
		return false, "unknown"
	elseif ShopRules.owns(row, profile, hasPass) then
		return false, "owned"
	elseif row.pass or not row.price then
		return false, "locked"
	elseif profile.coins < row.price then
		return false, "coins"
	end
	return true, "ok"
end

function ShopRules.canEquip(row: Row?, profile: Profile?, hasPass: boolean?): (boolean, string)
	if not profile then
		return false, "notReady"
	elseif not row then
		return false, "unknown"
	elseif not ShopRules.owns(row, profile, hasPass) then
		return false, if row.pass then "locked" else "notOwned"
	end
	return true, "ok"
end

function ShopRules.canUnequip(slot: string, profile: Profile?): (boolean, string)
	if not profile then
		return false, "notReady"
	elseif not table.find(ShopRules.SLOTS, slot) then
		return false, "unknown"
	end
	return true, "ok"
end

-- What to do with a saved slot: "keep" it, "drop" it, or "wait" until the pass check is done.
function ShopRules.review(slot: string, id: string, row: Row?, profile: Profile, hasPass: boolean?): string
	if id == "" then
		return "keep"
	elseif not row or row.slot ~= slot then
		return "drop"
	elseif row.pass and hasPass == nil then
		return "wait"
	end
	return if ShopRules.owns(row, profile, hasPass) then "keep" else "drop"
end

return ShopRules
