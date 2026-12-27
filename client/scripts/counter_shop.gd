extends "res://scripts/screen_base.gd"

signal close_requested
signal purchased(days: int)
const Items = preload("res://scripts/shop_items.gd")
const Config = preload("res://scripts/doudizhu_config.gd")
var wallet: Node
var tier: int
var duration := 0
var options: Array[Button] = []
var confirm: Button
var funds: Label
var message: Label
var committing := false

func _ready() -> void:
	stage = self
	tier = int(wallet.identity_profile.current)
	var shade := ColorRect.new()
	shade.color = Color(0.025,0.018,0.042,.64)
	place(shade,"Shade",Rect2(0,0,1,1))
	var frame := TextureRect.new()
	frame.texture = preload("res://assets/activities/center_panel.svg")
	frame.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	place(frame,"Frame",Rect2(.263,.208,.474,.584))
	var icon := TextureRect.new()
	icon.texture = preload("res://assets/shop/item_card_counter.svg")
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	place(icon,"CounterArt",Rect2(.325,.267,.085,.126))
	var renew: bool = wallet.counter_expiry(tier) > int(Time.get_unix_time_from_system())
	label("续费记牌器" if renew else "开通记牌器",Rect2(.408,.266,.218,.073),40,Color("ffdf96"))
	label("%s档  ·  适用于本档及以下牌桌" % wallet.Tables.NAMES[tier],Rect2(.39,.34,.267,.05),21)
	for i in Items.DAYS.size():
		var b := small_button("%d 天\n%d 元" % [Items.DAYS[i], Items.counter_price(tier,i)],Rect2(.315+i*.126,.416,.117,.112),select.bind(i))
		b.name = "Duration"+str(i)
		b.toggle_mode = true
		options.append(b)
	funds = label("",Rect2(.293,.545,.414,.045),22,Color("ffe8ba"))
	message = label("",Rect2(.29,.59,.42,.041),19,Color("f8c8a0"))
	var cancel := small_button("取消",Rect2(.345,.65,.13,.065),func(): Motion.dismiss(self,close_requested.emit))
	cancel.name = "CancelCounter"
	confirm = small_button("",Rect2(.488,.65,.169,.065),purchase)
	confirm.name = "BuyCounter"
	cancel.focus_next = cancel.get_path_to(options[0])
	confirm.focus_next = confirm.get_path_to(cancel)
	select(0)
	cancel.grab_focus.call_deferred()

func reserve() -> int:
	var state: Dictionary = wallet.doudizhu_state
	if state.get("status")!="active" or state.get("currency")!="cash": return 0
	var snap: Dictionary = state.snapshot
	var stake := int(snap.base_stake)
	var cap := int(snap.multiplier_cap)
	if cap==Config.TOP_ENGINE_LIMIT: return Config.top_minimum(stake)
	return 2*stake*cap

func select(index: int) -> void:
	duration = index
	for i in options.size():
		options[i].set_pressed_no_signal(i==index)
		options[i].modulate = Color.WHITE if i==index else Color(.78,.75,.79)
		options[i].add_theme_color_override("font_color", Color("fff1cb") if i==index else Color("e2d3be"))
	var price := Items.counter_price(tier,index)
	var held := reserve()
	var available := maxi(0,int(wallet.cash_balance)-held)
	funds.text = "可用现金 %d 元    ·    本局预留 %d 元" % [available, held]
	confirm.text = "支付 %d 元" % price
	confirm.disabled = committing or available<price or wallet.save_blocked
	message.text = "购买后立即生效，剩余时间自动顺延"
	if available<price: message.text = "可用现金不足，还差 %d 元" % (price-available)
	if wallet.save_blocked: message.text = "存档不可写入，暂时无法购买"

func purchase() -> void:
	if committing or has_meta("leaving") or not is_inside_tree(): return
	select(duration)
	if confirm.disabled or wallet.identity_profile.current!=tier: return
	committing=true
	confirm.disabled=true
	var error: String = wallet.buy_shop_item(duration)
	if not error.is_empty():
		committing=false
		select(duration)
		message.text=error
		return
	purchased.emit(Items.DAYS[duration])
