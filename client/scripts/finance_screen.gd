extends "res://scripts/screen_base.gd"

signal return_requested
signal characters_requested
signal shop_requested
signal settings_requested
signal notice_requested(message: String)

const Art = preload("res://scripts/club_atelier.gd")
const Formatter = preload("res://scripts/amount_format.gd")
const Emblem = preload("res://assets/ui/nav_finance.svg")
const SECTIONS := ["补助领取", "存款与借款", "筹码换现金", "每日汇率", "玩家往来"]
const TOPICS := [
	[],
	[["存款", "预留转入、取出与存款记录，待存款规则开放。"], ["借款", "预留额度、期限与还款记录，待借款规则开放。"]],
	[["筹码 → 现金", "兑换开放后，将先显示报价、可到账现金和适用条件，再由玩家确认。"]],
	[["今日汇率", "预留当日筹码兑现金报价、更新时间和历史走势。报价机制尚未开放。"]],
	[["捐赠", "服务器接通后，可选择其他玩家并确认赠送金额。"], ["玩家借款", "预留收款人、借款金额与还款约定，待服务器接通。"]],
]

var session: Node
var pages: Array[Control] = []
var tabs: Array[Button] = []
var chip_balance: Label
var cash_balance: Label
var chip_amount: Label
var cash_amount: Label
var chip_detail: Label
var cash_detail: Label
var chip_claim: Button
var cash_claim: Button

func bounds(x: float, y: float, w: float, h: float) -> Rect2:
	return Rect2(Vector2(x, y) / BASE, Vector2(w, h) / BASE)

func _ready() -> void:
	stage = Control.new()
	stage.size = BASE
	add_child(stage)
	var room := TextureRect.new()
	room.texture = preload("res://assets/ui/finance_bank_room_v2.png")
	room.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	room.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	place(room, "FinanceRoom", Rect2(0, 0, 1, 1))
	var emblem := TextureRect.new()
	emblem.texture = Emblem
	emblem.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	place(emblem, "FinanceEmblem", bounds(42, 25, 83, 83))
	caption("金融", bounds(141, 32, 250, 64), 46, Color("ffe0a4"))
	Art.art(stage,Art.LEATHER,Rect2(38,151,290,642))
	Art.art(stage,12,Rect2(131,665,106,97))
	Art.art(stage,Art.LEATHER,Rect2(714,20,909,85),Color("ddd2bd"))
	for i in SECTIONS.size():
		var tab := small_button(SECTIONS[i], bounds(55, 175 + i * 91, 254, 67), open_section.bind(i))
		tab.name = "FinanceSection%d" % i
		tab.toggle_mode = true
		tab.icon = Art.sprite([10,13,14,15,16][i])
		tab.add_theme_constant_override("icon_max_width",42)
		tab.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
		tab.add_theme_constant_override("h_separation",14)
		tabs.append(tab)
		var page := Control.new()
		page.size = BASE
		page.mouse_filter = Control.MOUSE_FILTER_IGNORE
		stage.add_child(page)
		pages.append(page)
		Art.art(page,Art.LEATHER,Rect2(818,119,332,74))
		caption(SECTIONS[i], bounds(818,119,332,74), 32, Color("ffe0a4"), page).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		if i > 0:
			for row in TOPICS[i].size():
				var entry: Array = TOPICS[i][row]
				build_topic(page, 272 + row * 211, entry[0], entry[1], i == 4)
	build_aid()
	currency_icon("chips", "FinanceChipIcon", bounds(738, 36, 53, 53))
	chip_balance = caption("", bounds(805, 36, 345, 53), 27, CREAM)
	chip_balance.name = "ChipBalance"
	currency_icon("cash", "FinanceCashIcon", bounds(1184, 36, 53, 53))
	cash_balance = caption("", bounds(1251, 36, 365, 53), 27, CREAM)
	cash_balance.name = "CashBalance"
	var navigation := preload("res://scripts/bottom_navigation.gd").new()
	navigation.name = "BottomNavigation"
	navigation.selected_index = 2
	stage.add_child(navigation)
	navigation.item_requested.connect(func(index: int):
		match index:
			0: return_requested.emit()
			1: characters_requested.emit()
			3: shop_requested.emit()
	)
	session.changed.connect(refresh)
	var clock := Timer.new()
	clock.wait_time = 1.0
	clock.autostart = true
	clock.timeout.connect(refresh)
	add_child(clock)
	resized.connect(fit_safe_area)
	fit_safe_area()
	open_section(0)
	refresh()

func caption(value: String, rect: Rect2, pixels: int, tone: Color, parent: Control = null) -> Label:
	var text := Label.new()
	text.text = value
	text.add_theme_font_override("font", font)
	text.add_theme_font_size_override("font_size", pixels)
	text.add_theme_color_override("font_color", tone)
	text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	text.clip_text = true
	place(text, "FinanceText", rect, parent)
	return text

func build_aid() -> void:
	var page := pages[0]
	var ledger := TextureRect.new()
	ledger.texture = preload("res://assets/ui/finance_open_ledger_v2.png")
	ledger.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ledger.stretch_mode = TextureRect.STRETCH_SCALE
	ledger.mouse_filter = Control.MOUSE_FILTER_IGNORE
	place(ledger, "AidLedger", bounds(354, 196, 1260, 516), page)
	page.move_child(ledger, 0)
	for i in 2:
		var x := 389 + i * 615
		Art.art(page,10+i,Rect2(x+320,282,190,172))
		caption(["筹码补助", "现金补助"][i], bounds(x + 49, 287, 270, 61), 32, Color("39241f"), page)
		var amount := caption("", bounds(x + 49, 363, 280, 63), 36, Color("813429"), page)
		var detail := caption("", bounds(x + 49, 448, 510, 82), 21, Color("543f2c"), page)
		var claim := small_button("领取补助", bounds(x + 37, 563, 505, 62), claim_chips if i == 0 else claim_cash, page)
		Art.skin(claim,Art.RUBY)
		if i == 0:
			chip_amount = amount
			chip_detail = detail
			chip_claim = claim
			claim.name = "ClaimChipRecovery"
		else:
			cash_amount = amount
			cash_detail = detail
			cash_claim = claim
			claim.name = "ClaimCashRecovery"
	caption("补助每日北京时间 00:00 刷新", bounds(390, 722, 930, 50), 21, Color("bca785"), page)

func build_topic(page: Control, y: float, heading: String, description: String, remote: bool) -> void:
	var index := pages.find(page)
	var height := 195 if TOPICS[index].size() > 1 else 347
	if height > 200: y += 24
	Art.art(page,Art.PAPER,Rect2(375,y,1220,height))
	var prop := 12 if heading == "借款" else int([10,13,14,15,16][index])
	if heading == "玩家借款": prop = 28
	var side := 146 if height < 200 else 232
	Art.art(page,prop,Rect2(412,y+(height-side)*.5,side,side))
	var left := 443 + side
	caption(heading,bounds(left,y+height*.19,540,54),32,Color("382619"),page)
	var detail := caption(description,bounds(left,y+height*.46,1500-left,78),23,Color("50362b"),page)
	detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	caption("待接入服务器" if remote else "尚未开放",bounds(1350,y+height*.19,190,54),22,Color("792f24"),page)

func open_section(index: int) -> void:
	for i in pages.size():
		var arriving: bool = i == index and not pages[i].visible
		pages[i].visible = i == index
		if arriving: Motion.arrive(pages[i], Vector2(10, 0))
		tabs[i].set_pressed_no_signal(i == index)
		Art.skin(tabs[i],Art.BRASS if i == index else Art.LEATHER,i != index)

func refresh() -> void:
	var offer: Dictionary = session.cash_recovery_status()
	chip_balance.text = "筹码  %s" % Formatter.number(int(session.balance))
	cash_balance.text = "现金  %s" % Formatter.number(int(session.cash_balance))
	Typography.fit_line(chip_balance, 27, 16)
	Typography.fit_line(cash_balance, 27, 16)
	var today := Time.get_date_string_from_unix_time(int(Time.get_unix_time_from_system()) + 8 * 3600)
	var chips_left: int = int(session.recovery_date != today)
	chip_detail.text = "余额须低于 %s 筹码\n今日剩余 %d/1" % [session.MIN_BET, chips_left]
	cash_detail.text = "现金补足至 %s\n今日 %d/1 · 累计剩余 %d/%d" % [
		Formatter.number(offer.target), offer.daily_left, offer.total_left, offer.total_limit]
	chip_claim.disabled = not session.chip_recovery_available() or session.save_blocked
	cash_claim.disabled = not offer.available
	chip_amount.text = "可领 800 筹码" if not chip_claim.disabled else "当前不可领"
	cash_amount.text = "可领 %s 现金" % Formatter.number(offer.amount) if not cash_claim.disabled else "当前不可领"
	chip_claim.text = "领取筹码补助" if not chip_claim.disabled else ("今日已领取" if chips_left == 0 else ("存档需要恢复" if session.save_blocked else "余额未低于领取门槛"))
	cash_claim.text = "领取现金补助" if not cash_claim.disabled else ("累计次数已用完" if int(offer.total_left) == 0 else ("今日已领取" if int(offer.daily_left) == 0 else ("存档需要恢复" if session.save_blocked else "余额未低于领取门槛")))

	if not session.persistence and offer.amount > 0 and offer.daily_left > 0 and not session.save_blocked:
		cash_claim.text = "存档未启用"

func claim_chips() -> void:
	session.claim_recovery()

func claim_cash() -> void:
	var receipt: Dictionary = session.claim_cash_recovery()
	if receipt.ok:
		notice_requested.emit("已领取 %s 现金补助" % Formatter.number(receipt.amount))
	elif receipt.reason == "save_failed":
		notice_requested.emit("保存失败，现金补助未领取")
	else:
		notice_requested.emit("当前不可领取现金补助")
