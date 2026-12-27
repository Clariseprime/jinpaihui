extends RefCounted

const Transaction := preload("res://scripts/wallet_transaction.gd")
const Growth := preload("res://scripts/identity_growth.gd")
const Decks = preload("res://scripts/card_themes.gd")
const Items = preload("res://scripts/shop_items.gd")
const CharacterCatalog := preload("res://scripts/character_catalog.gd")
const CHARACTER_PRICES := CharacterCatalog.PRICES

static func exchange_offer(account: Node, kind: String, tier: int, revision: int) -> String:
	if tier > int(account.identity_profile.current):
		return "当前身份尚未开放此档位"
	var offer := preload("res://scripts/shop_offers.gd").quote(kind, tier)
	if offer.is_empty():
		return "兑换档位无效"
	if revision != account.exchange_revision:
		return "兑换请求已处理，请重新选择"
	if int(account.get(offer.source)) < int(offer.cost):
		return "%s余额不足" % offer.source_name
	var from_before := int(account.get(offer.source))
	var to_before := int(account.get(offer.target))
	if to_before > Growth.MAX_INTEGER - int(offer.amount):
		return "兑换后余额超出上限"
	var history: Array = account.exchange_history.duplicate()
	var revision_next: int = account.exchange_revision + 1
	history.append({"id": revision_next, "kind": kind, "tier": tier, "cost": offer.cost, "amount": offer.amount, "at": int(Time.get_unix_time_from_system())})
	if history.size() > 100:
		history.pop_front()
	var changes := {"exchange_revision": revision_next, "exchange_history": history}
	changes[offer.source] = from_before - int(offer.cost)
	changes[offer.target] = to_before + int(offer.amount)
	return "" if Transaction.commit(account, changes) else "保存失败，兑换未扣款"

static func purchase_character(account: Node, index: int) -> String:
	if index < 0 or index >= CHARACTER_PRICES.size():
		return "角色无效"
	if index in account.unlocked_characters:
		return "该角色已解锁"
	if not account.persistence or account.save_blocked:
		return "当前存档不可写入，暂时无法购买角色"
	var price := int(CHARACTER_PRICES[index])
	if price <= 0:
		return "该角色可免费使用"
	if account.cash_balance < price:
		return "现金不足，需要 %s 现金" % preload("res://scripts/amount_format.gd").number(price)
	var unlocks: Array[int] = account.unlocked_characters.duplicate()
	unlocks.append(index)
	unlocks.sort()
	return _purchase(account, price, "unlocked_characters", unlocks)

static func _purchase(account: Node, price: int, field: String, inventory: Variant) -> String:
	if field not in ["unlocked_characters", "owned_card_themes", "shop_inventory"] or price <= 0 or price > account.cash_balance:
		return "购买参数无效"
	var changes := {"cash_balance": account.cash_balance - price}
	changes[field] = inventory
	return "" if Transaction.commit(account, changes) else "保存失败，未扣除现金"

static func apply_salon(account: Node, kind: String, index: int, buying: bool) -> String:
	if account.save_blocked: return "存档暂不可写"
	if not Items.SALON_NAMES.has(kind) or index<0 or index>=Items.SALON_NAMES[kind].size(): return "商品无效"
	var inventory: Dictionary=account.shop_inventory.duplicate(true)
	var slot: Dictionary=inventory[kind]
	if buying:
		if index in slot.owned: return "已经拥有该款"
		if account.cash_balance<Items.SALON_PRICE: return "现金不足"
		slot.owned.append(index)
		slot.equipped=index
		return _purchase(account,Items.SALON_PRICE,"shop_inventory",inventory)
	if index not in slot.owned: return "尚未解锁"
	if slot.equipped==index: return ""
	slot.equipped=index
	return "" if Transaction.commit(account,{"shop_inventory":inventory}) else "保存失败，请重试"

static func buy_card_theme(account: Node, index: int) -> String:
	if index <= 0 or index >= Decks.NAMES.size() or account.save_blocked:
		return "当前无法购买该牌组"
	if index in account.owned_card_themes:
		return "已拥有该牌组"
	if account.cash_balance < Decks.PRICE:
		return "现金不足"
	var themes: Array[int] = account.owned_card_themes.duplicate()
	themes.append(index)
	var error := _purchase(account, Decks.PRICE, "owned_card_themes", themes)
	if not error.is_empty():
		return error
	account.items_acquired.emit([{"name": Decks.NAMES[index], "icon": Decks.BACKS[index]}])
	return ""

static func buy_shop_item(account: Node, duration_index: int) -> String:
	if account.save_blocked:
		return "当前存档不可写入"
	if duration_index < -1 or duration_index >= Items.DAYS.size():
		return "该道具不可购买"
	var tier := int(account.identity_profile.current)
	var price: int = Items.MAGNET_PRICES[tier] if duration_index == -1 else Items.counter_price(tier, duration_index)
	if account.cash_balance < price:
		return "现金不足"
	var inventory: Dictionary = account.shop_inventory.duplicate(true)
	if duration_index == -1:
		inventory.magnets[tier] += 1
	else:
		var ends := maxi(int(Time.get_unix_time_from_system()), int(inventory.counter_until[tier]))
		inventory.counter_until[tier] = ends + Items.DAYS[duration_index] * Items.SECONDS_PER_DAY
	return _purchase(account, price, "shop_inventory", inventory)
