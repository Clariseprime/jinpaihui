extends "res://scripts/screen_base.gd"

signal close_requested

const Offers = preload("res://scripts/shop_offers.gd")

var wallet: Node
var kind := "chips"
var table_tier := 0
var selected_tier := 0
var revision := 0
var receipt: Dictionary
var package_label: Label
var cost_label: Label
var reward_label: Label
var balance_label: Label
var feedback_label: Label
var confirm: Button

func _ready() -> void:
	stage = self
	var shade := ColorRect.new()
	shade.color = Color(0.04, 0.026, 0.021, 0.48)
	place(shade, "QuickExchangeShade", Rect2(0, 0, 1, 1))
	var frame := TextureRect.new()
	frame.texture = preload("res://assets/activities/center_panel.svg")
	frame.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	place(frame, "QuickExchangeFrame", Rect2(0.297, 0.26, 0.406, 0.48))
	label("快捷兑换", Rect2(0.34, 0.277, 0.32, 0.063), 39, Color("ffe5aa"))
	package_label = label("", Rect2(0.325, 0.348, 0.35, 0.043), 23, Color("e2bb85"))
	var cash := kind == "cash"
	for i in 2:
		var x := 0.33 + i * 0.178
		panel(Rect2(x, 0.412, 0.158, 0.113), 14, Color(0.19, 0.12, 0.10, 0.95))
		var icon_kind := ("diamond" if cash else "cash") if i == 0 else ("cash" if cash else "chips")
		currency_icon(icon_kind, "QuickCurrency%d" % i, Rect2(x + 0.013, 0.442, 0.034, 0.053))
	cost_label = label("", Rect2(0.379, 0.419, 0.102, 0.098), 24, Color("fff0ca"))
	reward_label = label("", Rect2(0.557, 0.419, 0.102, 0.098), 24, Color("fff0ca"))
	label("›", Rect2(0.488, 0.422, 0.019, 0.079), 27, Color("edc184"))
	balance_label = label("", Rect2(0.323, 0.537, 0.354, 0.035), 20, Color("dfc7a3"))
	feedback_label = label("", Rect2(0.323, 0.569, 0.354, 0.034), 19, Color("ffbf91"))
	var cancel := small_button("取消", Rect2(0.347, 0.62, 0.126, 0.055), func(): Motion.dismiss(self, close_requested.emit))
	cancel.name = "CancelQuickExchange"
	confirm = small_button("确认兑换", Rect2(0.495, 0.62, 0.158, 0.055), commit)
	confirm.name = "ConfirmQuickExchange"
	for state in ["normal", "hover", "pressed"]:
		var skin := StyleBoxTexture.new()
		skin.texture = preload("res://assets/shop/rework_category_gold.svg")
		for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
			skin.set_content_margin(side, 0)
		skin.modulate_color = Color(1.13, 1.09, 1.02) if state == "hover" else (Color(0.85, 0.80, 0.75) if state == "pressed" else Color.WHITE)
		confirm.add_theme_stylebox_override(state, skin)
	for color_name in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		confirm.add_theme_color_override(color_name, Color("462713"))
	var disabled_skin := StyleBoxFlat.new()
	disabled_skin.bg_color = Color("514339")
	disabled_skin.border_color = Color("9f8567")
	disabled_skin.set_border_width_all(1)
	disabled_skin.set_corner_radius_all(20)
	confirm.add_theme_stylebox_override("disabled", disabled_skin)
	confirm.add_theme_color_override("font_disabled_color", Color("ebd5b5"))
	cancel.focus_next = cancel.get_path_to(confirm)
	cancel.focus_previous = cancel.focus_next
	confirm.focus_next = confirm.get_path_to(cancel)
	confirm.focus_previous = confirm.focus_next
	refresh_quote()
	cancel.grab_focus.call_deferred()

func refresh_quote() -> void:
	var default_offer := Offers.quote(kind, table_tier)
	var funds := int(wallet.get(default_offer.source))
	selected_tier = Offers.quick_tier(kind, mini(table_tier, int(wallet.identity_profile.current)), funds)
	receipt = Offers.quote(kind, selected_tier)
	revision = wallet.exchange_revision
	package_label.text = "%s桌  ·  %s套餐" % [preload("res://scripts/table_tiers.gd").NAMES[table_tier], Offers.TIERS[selected_tier]]
	cost_label.text = "消耗\n%d %s" % [receipt.cost, receipt.source_name]
	reward_label.text = "获得\n%d %s" % [receipt.amount, receipt.target_name]
	balance_label.text = "可用%s：%d" % [receipt.source_name, funds]
	confirm.disabled = funds < int(receipt.cost)
	confirm.text = "余额不足兑换" if confirm.disabled else "确认兑换"

func commit() -> void:
	var error: String = wallet.exchange_offer(kind, selected_tier, revision)
	if error.is_empty():
		close_requested.emit()
		return
	refresh_quote()
	feedback_label.text = error
