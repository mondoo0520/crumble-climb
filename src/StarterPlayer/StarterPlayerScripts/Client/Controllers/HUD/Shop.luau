--!strict
-- Shop window: cosmetics for coins, titles, and a last tab for Robux products that exists only while one is on sale.
-- Sends ids only; the server decides prices and ownership. A purchase prompt opens only from the main button.

local GuiService = game:GetService("GuiService")
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HUD = script.Parent
local Config = require(ReplicatedStorage.Shared.Config)
local Net = require(ReplicatedStorage.Shared.Net)
local Icons = require(HUD.Icons)
local Profile = require(HUD.Parent.Profile)
local Toasts = require(HUD.Toasts)
local UiKit = require(HUD.UiKit)
local Windows = require(HUD.Windows)

-- TODO(Config.Ui): move these to Config.Ui.Shop
local DETAIL_WIDTH = 200
local GAP = 8
local CARD_HEIGHT = 100
local COLUMNS, COLUMNS_FLAT = 4, 3
local FLAT_ASPECT = 2 -- a body wider than this times its height is a phone
local ANSWER_TIME = 4 -- seconds to wait for ShopResult
local TRY_TIME, TRY_EVERY = 2.7, 0.9 -- the window steps aside this long; the effect repeats meanwhile

local SPECIAL = "special"
local TABS = {
	-- about: when the thing shows up
	{ id = "trail", text = "점프", icon = "trail", about = "이단 점프, 벽 차기할 때" },
	{ id = "dash", text = "대시", icon = "dash", about = "대시할 때" },
	{ id = "land", text = "착지", icon = "land", about = "착지할 때" },
	{ id = "bell", text = "종", icon = "bell", about = "정상 도착 종소리" },
	{ id = "title", text = "칭호", icon = "title", about = "이름 위에 표시" },
	{ id = SPECIAL, text = "특별", icon = "sparkle", about = "특별" },
}
-- The effect that shows a slot; bells and titles have none.
local PREVIEW: { [string]: string } = { trail = "DoubleJump", dash = "Dash", land = "Land" }
local REASONS: { [string]: string } = {
	coins = "코인이 모자라요",
	owned = "이미 가지고 있어요",
	notOwned = "아직 가지고 있지 않아요",
	unknown = "지금은 고를 수 없어요",
	locked = "코인으로는 살 수 없어요",
	busy = "조금만 천천히 눌러 주세요",
	notReady = "기록을 불러오는 중이에요",
}
local PASS_GIVES: { [string]: string } = {
	DoubleCoins = `탑에서 버는 코인이 {Config.Shop.CoinMultiplier}배`,
	Vip = `이름표 색, 출석 코인 {Config.Shop.VipStampBonus}배`,
}

type Item = {
	id: string,
	slot: string, -- tab id
	name: string,
	price: number?,
	pass: string?, -- only with this pass
	desc: string?, -- titles: how to get it; products: what it gives
	stat: string?,
	goal: number?,
	product: Profile.Product?,
}
-- Everything the card and the detail panel show about an item right now.
type Look = {
	line: string,
	coin: boolean, -- line is a price in coins
	on: boolean, -- worn
	note: string,
	short: number, -- missing coins
	button: string,
	act: (() -> ())?, -- nil: the button is disabled
}
type Page = { root: ScrollingFrame, grid: UIGridLayout, items: { Item }, cards: { UiKit.ItemCard } }
type Api = { open: (tab: any) -> (), close: () -> (), debug: (op: string, value: any) -> any }

local api: Api? = nil

local Shop = {
	title = "상점",
	share = Vector2.new(0.6, 0.7),
	min = Vector2.new(640, 324),
}

-- Controllers.Effects and its Styles, or nil when they are missing.
local function loadEffects(): (any, any)
	local module = HUD.Parent:FindFirstChild("Effects")
	local list = module and module:FindFirstChild("Styles")
	if not module or not list then
		return nil, nil
	end
	local ok, effects = pcall(require :: any, module)
	local okStyles, styles = pcall(require :: any, list)
	return if ok then effects else nil, if okStyles then styles else nil
end

local function buildItems(profile: typeof(Profile)): { [string]: { Item } }
	local items: { [string]: { Item } } = {}
	for _, tab in TABS do
		items[tab.id] = {}
	end
	local inPass: { [string]: { string } } = {}
	for _, row in profile.cosmetics() do
		local pass = row.pass
		if pass then
			inPass[pass] = inPass[pass] or {}
			table.insert(inPass[pass], row.name)
		end
		if items[row.slot] and (not pass or profile.product(pass)) then
			table.insert(items[row.slot], { id = row.id, slot = row.slot, name = row.name, price = row.price, pass = pass })
		end
	end
	local levels = profile.defs("Levels")
	for _, row in if levels then levels.Titles or {} else {} do
		table.insert(items.title, { id = row.id, slot = "title", name = row.name, desc = row.desc, stat = row.stat, goal = row.goal })
	end
	for _, row in profile.defs("Products") or {} do
		local product = type(row) == "table" and type(row.key) == "string" and profile.product(row.key)
		if product then
			local gives = {}
			if product.coins then
				table.insert(gives, UiKit.number(product.coins) .. "코인")
			end
			table.insert(gives, PASS_GIVES[product.key])
			if inPass[product.key] then
				table.insert(gives, table.concat(inPass[product.key], ", "))
			end
			table.insert(items[SPECIAL], {
				id = product.key,
				slot = SPECIAL,
				name = product.name,
				desc = table.concat(gives, ", "),
				product = product,
			})
		end
	end
	return items
end

-- Only called from the main button of a card in the last tab.
local function prompt(product: Profile.Product)
	local player = Players.LocalPlayer
	local ok, err = pcall(function()
		if product.kind == "pass" then
			MarketplaceService:PromptGamePassPurchase(player, product.id)
		else
			MarketplaceService:PromptProductPurchase(player, product.id)
		end
	end)
	if not ok then
		warn(`[Shop] purchase prompt failed: {err}`)
		Toasts.push("구매 창을 열지 못했어요", nil, true)
	end
end

function Shop.build(ctx: Windows.Context)
	local kit, profile, tokens = ctx.kit, ctx.profile, ctx.tokens
	local color = tokens.Color
	local window = ctx.body:FindFirstAncestor("Shop") :: Frame
	local effects, styles = loadEffects()
	local items = buildItems(profile)
	local hasSpecial = #items[SPECIAL] > 0
	local hasPacks = false
	for _, item in items[SPECIAL] do
		hasPacks = hasPacks or (item.product ~= nil and item.product.coins ~= nil)
	end

	local pages: { [string]: Page } = {}
	local page: Page? = nil
	local selected: Item? = nil
	local pending: { op: string, name: string, token: number }? = nil
	local counter = 0 -- tokens for the timers below
	local trying = 0 -- token of the running try-on, 0 for none
	local prices: { [string]: string } = {} -- product key -> price line, asked from Roblox
	local live: { { Disconnect: (any) -> () } } = {}
	local refresh: () -> ()
	local tabs: UiKit.Tabs

	local coins = kit.price(ctx.header, tokens.Text.Strong)

	-- State of an item

	local function send(op: string, id: string, name: string)
		if pending then
			return
		end
		counter += 1
		local token = counter
		pending = { op = op, name = name, token = token }
		refresh()
		task.delay(ANSWER_TIME, function()
			if pending and pending.token == token then
				pending = nil
				if ctx.isOpen() then
					Toasts.push("답이 늦어요. 다시 눌러 주세요", nil, true)
					refresh()
				end
			end
		end)
		Net.get("Shop"):FireServer(op, id)
	end

	local function select(item: Item?)
		selected = item
		refresh()
	end

	local function showProduct(match: (Item) -> boolean)
		for _, item in items[SPECIAL] do
			if match(item) then
				tabs.pick(SPECIAL)
				select(item)
				return
			end
		end
	end

	local function progressOf(item: Item): string
		local snapshot = profile.get()
		local goal = item.goal or 0
		local value = if item.stat == "stamps" then snapshot.attendance.day else tonumber(snapshot.stats[item.stat or ""]) or 0
		return `지금 {kit.number(math.min(value, goal))} / {kit.number(goal)}`
	end

	local function wearable(item: Item, worn: boolean, on: () -> (), off: () -> ()): Look
		return {
			line = if worn then "착용 중" else "보유",
			coin = false,
			on = worn,
			note = item.desc or "",
			short = 0,
			button = if worn then "해제" else "착용",
			act = if worn then off else on,
		}
	end

	local function lookOf(item: Item): Look
		local snapshot = profile.get()
		local id, slot, name = item.id, item.slot, item.name
		local look: Look = { line = "", coin = false, on = false, note = item.desc or "", short = 0, button = "구매", act = nil }
		local product = item.product
		if product then
			if product.kind == "pass" and profile.hasPass(product.key) then
				look.line, look.button = "보유", "보유"
			else
				look.line = prices[product.key] or "가격 확인 중"
				look.act = function()
					prompt(product)
				end
			end
		elseif slot == "title" then
			if profile.hasTitle(id) then
				return wearable(item, snapshot.title == id, function()
					send("title", id, name)
				end, function()
					send("title", "", name)
				end)
			end
			look.line, look.button = "잠김", "착용"
			look.note = `{item.desc}\n{progressOf(item)}`
		elseif profile.owns(id) or (item.pass and profile.hasPass(item.pass)) then
			return wearable(item, snapshot.equipped[slot] == id, function()
				send("equip", id, name)
			end, function()
				send("unequip", slot, name)
			end)
		elseif item.pass then
			local pass = profile.product(item.pass)
			look.line, look.button = "전용", "패스 보기"
			look.note = if pass then `{pass.name}에 들어 있어요` else ""
			look.act = function()
				showProduct(function(other)
					return other.id == item.pass
				end)
			end
		else
			local price = item.price or 0
			look.line, look.coin = kit.number(price), true
			if not profile.isSynced() then
				look.note = REASONS.notReady
			elseif profile.coins() < price then
				look.short = price - profile.coins()
				look.note = `{kit.number(look.short)}코인 모자람`
			else
				look.act = function()
					send("buy", id, name)
				end
			end
		end
		return look
	end

	local function drawArt(parent: Instance, item: Item, big: boolean)
		if PREVIEW[item.slot] and styles then
			kit.swatch(parent, item.slot, styles.get(item.id), if big then 4 else 3)
			return
		end
		local plate = kit.group(parent, { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 0, BackgroundColor3 = color.Sand })
		kit.round(plate, tokens.Radius.Small)
		local name = item.slot
		if item.product then
			name = if item.product.coins then "coin" else "sparkle"
		end
		local tints = { color.GoldDark, color.Sky, color.Mint } -- bells differ by sound only
		local tint = if name == "bell" then tints[((table.find(items.bell, item) or 1) - 1) % #tints + 1] else color.Accent
		local icon = ctx.icons.draw(name, plate, if big then 36 else 28, tint)
		icon.AnchorPoint = Vector2.new(0.5, 0.5)
		icon.Position = UDim2.fromScale(0.5, 0.5)
	end

	-- Layout: tabs, grid on the left, detail panel on the right

	local below = tokens.Touch + GAP
	local left = kit.group(ctx.body, { Size = UDim2.new(1, -DETAIL_WIDTH - GAP, 1, -below), Position = UDim2.fromOffset(0, below) })
	local empty = kit.label(left, "아직 진열된 것이 없어요", tokens.Text.Body, { TextColor3 = color.Soft, Visible = false })

	-- On a phone the rows end exactly at the edge, so nothing would tell that the list goes on.
	local more = kit.make("TextButton", {
		Name = "More",
		Text = "",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(2 / 3, 0, 1, -2), -- over the gap between two columns, not over a price
		Size = UDim2.fromOffset(40, 40),
		BackgroundColor3 = color.Ink,
		BackgroundTransparency = 0.1,
		Selectable = false,
		Visible = false,
		ZIndex = 5,
	}, left)
	kit.round(more, 20)
	local down = Icons.draw("pointer", more, 20, color.Gold)
	down.AnchorPoint = Vector2.new(0.5, 0.5)
	down.Position = UDim2.fromScale(0.5, 0.5)
	down.Rotation = 180
	local function rest(root: ScrollingFrame): number -- pixels still below the edge
		return root.AbsoluteCanvasSize.Y - root.AbsoluteWindowSize.Y - root.CanvasPosition.Y
	end
	local function refreshMore()
		more.Visible = page ~= nil and rest(page.root) > 12
	end
	more.Activated:Connect(function()
		if page then
			local root = page.root
			local step = math.min(rest(root), root.AbsoluteWindowSize.Y)
			kit.tween(root, tokens.Motion.Fast, { CanvasPosition = root.CanvasPosition + Vector2.new(0, step) })
		end
	end)

	local detail = kit.panel(ctx.body, {
		Name = "Detail",
		AnchorPoint = Vector2.new(1, 0),
		Size = UDim2.new(0, DETAIL_WIDTH, 1, -below),
		Position = UDim2.new(1, 0, 0, below),
	})
	local inner = kit.group(detail, { Size = UDim2.new(1, -2 * GAP, 1, -2 * GAP), Position = UDim2.fromOffset(GAP, GAP) })
	local art = kit.group(inner, { Name = "Art" })
	local nameLabel = kit.label(inner, "", tokens.Text.Strong, { TextXAlignment = Enum.TextXAlignment.Left })
	local facts = kit.group(inner)
	local slotLabel = kit.label(facts, "", tokens.Text.Small, { FontFace = tokens.Font.Body, TextColor3 = color.Soft, TextXAlignment = Enum.TextXAlignment.Left })
	local state = kit.price(facts, tokens.Text.Body, { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.fromScale(1, 0.5) })
	local note = kit.label(inner, "", tokens.Text.Small, {
		FontFace = tokens.Font.Body,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
	})

	local function act(): boolean
		local look = selected and lookOf(selected)
		if pending or not look or not look.act then
			return false
		end
		look.act()
		return true
	end
	local main = kit.button(inner, { text = "구매", onClick = act :: any })

	-- The window covers the character, so it steps aside while the effect plays.
	local function tryOn(): boolean
		local item = selected
		local effect = item and PREVIEW[item.slot]
		if not item or not effect or not effects or trying ~= 0 then
			return false
		end
		if not effects.preview(effect, item.id) then
			Toasts.push("지금은 입어 볼 수 없어요", nil, true)
			return false
		end
		for _, tab in TABS do
			if tab.id == item.slot then
				Toasts.push(`{tab.about} 이렇게 보여요`, nil, true)
			end
		end
		counter += 1
		local token = counter
		trying = token
		local focus = GuiService.SelectedObject
		window.Visible = false
		task.spawn(function()
			for _ = 1, math.floor(TRY_TIME / TRY_EVERY) - 1 do
				task.wait(TRY_EVERY)
				if trying ~= token then
					return
				end
				effects.preview(effect, item.id)
			end
		end)
		task.delay(TRY_TIME, function()
			if trying ~= token then
				return
			end
			trying = 0
			window.Visible = true
			if focus and focus:IsDescendantOf(window) then
				GuiService.SelectedObject = focus
			end
		end)
		return true
	end
	local try = kit.button(inner, { text = "입어 보기", quiet = true, onClick = tryOn :: any })

	local packs: UiKit.Button? = nil
	if hasPacks then
		packs = kit.button(inner, {
			text = "코인 묶음 보기",
			quiet = true,
			onClick = function()
				local button = packs :: UiKit.Button
				if GuiService.SelectedObject == button.root then
					GuiService.SelectedObject = main.root -- this button is about to hide
				end
				showProduct(function(item)
					return item.product ~= nil and item.product.coins ~= nil
				end)
			end,
		})
	end

	-- Stacks the detail panel from the bottom up; the picture takes the rest.
	local function layout(hasTry: boolean, hasLink: boolean, noteHeight: number)
		local touch = tokens.Touch
		local half = GAP / 2
		local y = touch
		main.root.AnchorPoint = Vector2.new(1, 1)
		main.root.Position = UDim2.fromScale(1, 1)
		main.root.Size = if hasTry then UDim2.new(0.5, -half, 0, touch) else UDim2.new(1, 0, 0, touch)
		try.root.Visible = hasTry
		try.root.AnchorPoint = Vector2.new(0, 1)
		try.root.Position = UDim2.fromScale(0, 1)
		try.root.Size = UDim2.new(0.5, -half, 0, touch)
		if packs then
			packs.root.Visible = hasLink
			packs.root.Size = UDim2.new(1, 0, 0, touch)
			packs.root.Position = UDim2.new(0, 0, 1, -2 * touch - half)
		end
		if hasLink then
			y += touch + half
		end
		for _, row in { { note, noteHeight }, { facts, 20 }, { nameLabel, 22 } } :: { { any } } do
			y += row[2] + (if row[1] == note then half else 0)
			row[1].Size = UDim2.new(1, 0, 0, row[2])
			row[1].Position = UDim2.new(0, 0, 1, -y)
		end
		art.Size = UDim2.new(1, 0, 1, -y - half)
	end

	local drawn: Item? = nil
	local function refreshDetail()
		local item = selected
		detail.Visible = item ~= nil
		if not item then
			return
		end
		if drawn ~= item then
			drawn = item
			art:ClearAllChildren()
			drawArt(art, item, true)
			nameLabel.Text = item.name
			nameLabel.TextSize = if (utf8.len(item.name) or 0) > 10 then 13 else tokens.Text.Strong
			for _, tab in TABS do
				if tab.id == item.slot then
					slotLabel.Text = tab.about
				end
			end
		end
		local look = lookOf(item)
		state.set(look.line, look.coin, if look.on then color.Mint else nil)
		note.Text = look.note
		note.TextColor3 = if look.short > 0 then color.Red else color.Soft
		main.setText(if pending then "확인 중" else look.button)
		main.setEnabled(not pending and look.act ~= nil)
		local hasLink = hasPacks and look.short > 0
		local long = item.slot == "title" or item.slot == SPECIAL
		layout(PREVIEW[item.slot] ~= nil and effects ~= nil, hasLink, if long then 48 elseif hasLink then 16 else 30)
	end

	refresh = function()
		coins.set(kit.number(profile.coins()), true)
		if page then
			for i, item in page.items do
				local look = lookOf(item)
				local tint = if look.on then color.Mint elseif look.coin and look.short == 0 then color.Text else color.Soft
				page.cards[i].setLine(look.line, look.coin, tint)
				page.cards[i].setState(item == selected, look.on)
			end
		end
		refreshDetail()
	end

	-- Tabs and grids. A grid is made when its tab is opened for the first time.

	local function fitGrid()
		local size = ctx.body.AbsoluteSize
		if page and size.Y > 0 then
			local columns = if size.X / size.Y > FLAT_ASPECT then COLUMNS_FLAT else COLUMNS
			-- One pixel spare: rounding must not push the last card into the next row.
			page.grid.CellSize = UDim2.new(1 / columns, -GAP * (columns - 1) / columns - 1, 0, CARD_HEIGHT)
		end
	end

	-- The table only has planned prices, and Roblox prices differ by region. The purchase prompt shows the price in any case.
	local function askPrice(product: Profile.Product)
		local kind = if product.kind == "pass" then Enum.InfoType.GamePass else Enum.InfoType.Product
		local ok, info = pcall(function(): any
			return MarketplaceService:GetProductInfoAsync(product.id, kind)
		end)
		local price = if ok and type(info) == "table" then tonumber(info.PriceInRobux) else nil
		prices[product.key] = if price then `{kit.number(price)} 로벅스` else "로벅스"
		if ctx.isOpen() then
			refresh()
		end
	end

	local function makePage(id: string): Page
		local root = kit.scroller(left, { Name = id, Selectable = false })
		kit.make("UIPadding", {
			PaddingTop = UDim.new(0, 3),
			PaddingBottom = UDim.new(0, 3),
			PaddingLeft = UDim.new(0, 3),
			PaddingRight = UDim.new(0, 9),
		}, root)
		local grid = kit.make("UIGridLayout", { CellPadding = UDim2.fromOffset(GAP, GAP), SortOrder = Enum.SortOrder.LayoutOrder }, root)
		for _, name in { "CanvasPosition", "AbsoluteCanvasSize", "AbsoluteWindowSize" } do
			root:GetPropertyChangedSignal(name):Connect(refreshMore)
		end
		local new: Page = { root = root, grid = grid, items = items[id], cards = {} }
		for i, item in new.items do
			local card = kit.itemCard(root, {
				name = item.name,
				props = { Name = item.id, LayoutOrder = i },
				onClick = function()
					select(item)
				end,
			})
			drawArt(card.art, item, false)
			new.cards[i] = card
			if item.product then
				task.spawn(askPrice, item.product)
			end
		end
		return new
	end

	local shownTabs = {}
	for _, tab in TABS do
		if tab.id ~= SPECIAL or hasSpecial then
			table.insert(shownTabs, tab)
		end
	end
	tabs = kit.tabs(ctx.body, {
		items = shownTabs,
		onPick = function(id)
			if page then
				page.root.Visible = false
			end
			local now = pages[id] or makePage(id)
			pages[id] = now
			page = now
			now.root.Visible = true
			empty.Visible = #now.items == 0
			fitGrid()
			refreshMore()
			local first: Item? = now.items[1]
			for _, item in now.items do
				if lookOf(item).on then
					first = item
					break
				end
			end
			select(first)
		end,
	})

	local function onResult(op: string, _id: string, ok: boolean, reason: string)
		local asked = pending
		if not asked or op ~= asked.op then
			return
		end
		pending = nil
		if not ok then
			Toasts.push(REASONS[reason] or REASONS.unknown, nil, true)
		elseif op == "buy" then
			Toasts.push(`{asked.name} 샀어요!`, color.Gold, true)
		elseif op == "unequip" or (op == "title" and _id == "") then
			Toasts.push(`{asked.name} 해제했어요`, nil, true)
		else
			Toasts.push(`{asked.name} 착용했어요`, color.MintLight, true)
		end
		refresh()
	end

	local function stop()
		for _, connection in live do
			connection:Disconnect()
		end
		table.clear(live)
		pending = nil
		trying = 0
	end

	local shop: Api = {
		open = function(tab)
			stop()
			table.insert(live, profile.Changed:Connect(function(change)
				if change ~= "settings" then
					refresh()
				end
			end))
			table.insert(live, ctx.body:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitGrid) :: any)
			if tabs.picked() == "" then
				tabs.pick(TABS[1].id)
			end
			if type(tab) == "string" then
				tabs.pick(tab)
			end
			fitGrid()
			refresh()
			local remote = Net.get("ShopResult") -- may wait for the server
			if ctx.isOpen() then
				table.insert(live, remote.OnClientEvent:Connect(onResult) :: any)
			end
		end,
		close = stop,
		debug = function(op, value)
			if not ctx.isOpen() then
				return { ok = false, error = "shop is closed" }
			elseif op == "shopTab" then
				tabs.pick(tostring(value))
				return { ok = tabs.picked() == value, tab = tabs.picked() }
			elseif op == "shopSelect" then
				for _, item in if page then page.items else {} do
					if item.id == value then
						select(item)
						return { ok = true, id = item.id }
					end
				end
				return { ok = false, error = "no such card in this tab" }
			elseif op == "shopAction" then
				return { ok = act() }
			elseif op == "shopTry" then
				return { ok = tryOn() }
			elseif op == "shopState" then
				local look = selected and lookOf(selected)
				return {
					ok = true,
					tab = tabs.picked(),
					cards = if page then #page.cards else 0,
					selected = if selected then selected.id else "",
					line = if look then look.line else "",
					button = if pending then "확인 중" elseif look then look.button else "",
					enabled = not pending and look ~= nil and look.act ~= nil,
					short = if look and look.short > 0 then look.note else "",
					special = hasSpecial,
					robuxCards = #items[SPECIAL],
					coins = profile.coins(),
					trying = trying ~= 0,
				}
			end
			return { ok = false, error = "unknown op" }
		end,
	}
	api = shop
end

function Shop.onOpen(tab: any)
	if api then
		api.open(tab)
	end
end

function Shop.onClose()
	if api then
		api.close()
	end
end

function Shop.debug(op: string, value: any): any
	return if api then api.debug(op, value) else { ok = false, error = "shop was not opened yet" }
end

return Shop
