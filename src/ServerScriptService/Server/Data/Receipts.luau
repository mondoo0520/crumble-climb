--!strict
-- Decides what a developer product receipt does, so that each purchase id pays out once. Pure logic.

export type Decision = "granted" | "duplicate" | "notReady" | "unknown"

local MAX_ID = 100 -- Schema drops longer ids, which would forget the purchase

local Receipts = {}

-- receipts: the list in the profile, nil while it is not loaded. coins: what the product pays, nil
-- for a product that is not in the table.
function Receipts.decide(receipts: { string }?, coins: number?, purchaseId: any): Decision
	if not coins or type(purchaseId) ~= "string" or purchaseId == "" or #purchaseId > MAX_ID then
		return "unknown"
	elseif not receipts then
		return "notReady"
	elseif table.find(receipts, purchaseId) then
		return "duplicate"
	end
	return "granted"
end

-- Adds the id at the end; over the cap the oldest ids go.
function Receipts.add(receipts: { string }, purchaseId: string, cap: number)
	table.insert(receipts, purchaseId)
	while #receipts > cap do
		table.remove(receipts, 1)
	end
end

-- May Roblox close the receipt? Only when the id is known to be in the data store.
function Receipts.closes(decision: Decision, saved: boolean): boolean
	return saved and (decision == "granted" or decision == "duplicate")
end

return Receipts
