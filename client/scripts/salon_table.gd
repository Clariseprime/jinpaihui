extends "res://scripts/screen_base.gd"

# Shared table presentation only. Stakes and settlements stay in the game models.
signal return_requested
signal profile_requested
signal settings_requested
signal notice_requested(message: String)
signal ledger_requested
const Salon = preload("res://scripts/bj_salon.gd")
const ChipView = preload("res://scripts/chips.gd")
var people := {}
var session: Node
var assets_cash: Label
var assets_chips: Label
var seat_profit: Button
var seat_profit_value: Label

func build_table_cast(areas: Array) -> void:
	var atlas := preload("res://assets/characters.png")
	# Atlas regions preserve each complete silhouette, including the dealer's hand.
	var regions := [Rect2(0, 0, 695, 724), Rect2(695, 0, 920, 724), Rect2(1615, 0, 557, 724)]
	for i in 3:
		var sprite := TextureRect.new()
		var texture := AtlasTexture.new()
		texture.atlas = atlas
		texture.region = regions[i]
		sprite.texture = texture
		sprite.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		sprite.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		if i == 1:
			var material := ShaderMaterial.new()
			material.shader = preload("res://assets/ui/salon_dealer_mask.gdshader")
			sprite.material = material
		place(sprite, ["LeftNPC", "Dealer", "RightNPC"][i], areas[i])
		people[["left", "dealer", "right"][i]] = sprite

func hud_label(node_name: String, text: String, area: Rect2, font_size: int, parent: Control, color: Color = Color(-1, -1, -1)) -> Label:
	var node := label(text, area, font_size, color)
	node.name = node_name
	node.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	node.reparent(parent, false)
	return node

func asset_capsule(node_name: String, area: Rect2, parent: Control) -> Panel:
	var capsule := Panel.new()
	var style := Salon.plaque(Salon.CASH if node_name == "CashCapsule" else Salon.FELT)
	capsule.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	capsule.add_theme_stylebox_override("panel", style)
	place(capsule, node_name, area, parent)
	return capsule

func fit_asset_number(node: Label, value: int) -> void:
	node.text = amount_text(value)
	node.tooltip_text = node.text
	node.mouse_filter = Control.MOUSE_FILTER_PASS
	node.clip_text = true
	node.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var font_size := 30
	while font_size > 16 and font.get_string_size(node.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > node.size.x:
		font_size -= 1
	if font.get_string_size(node.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > node.size.x:
		var groups := node.text.split(",")
		while groups.size() > 1:
			groups.resize(groups.size() - 1)
			node.text = ",".join(groups) + "…"
			if font.get_string_size(node.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x <= node.size.x:
				break
	node.add_theme_font_size_override("font_size", font_size)

static func amount_text(value: int) -> String:
	return preload("res://scripts/amount_format.gd").number(value)

func build_table_header(ledger_name: String) -> void:
	var shade := ColorRect.new()
	place(shade, "HeaderShade", Rect2(0, 0, 1, 0.105))
	var shade_material := ShaderMaterial.new()
	shade_material.shader = preload("res://assets/ui/salon_header_shade.gdshader")
	shade.material = shade_material
	preload("res://scripts/game_header.gd").build(self, true, true, null, true)
	seat_profit = small_button("", Rect2(0.131, 0.015, 0.174, 0.067), func(): ledger_requested.emit())
	seat_profit.name = ledger_name
	seat_profit.add_theme_font_size_override("font_size", 23)
	seat_profit.tooltip_text = "查看本次入座流水；累计仅含已结算对局"
	Salon.dress(stage.get_node("SharedGameHeader/OpenSettings"), Salon.JADE)
	Salon.dress(seat_profit, Salon.FELT)
	var seal := TextureRect.new()
	seal.texture = preload("res://assets/ui/bj_account_book.svg")
	seal.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	seal.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	place(seal, "LedgerSealIcon", Rect2(0.045, 0.15, 0.145, 0.7), seat_profit)
	hud_label("SeatProfitCaption", "入座盈亏", Rect2(0.21, 0.10, 0.46, 0.30), 17, seat_profit, GOLD)
	var profit_amount := HBoxContainer.new()
	profit_amount.add_theme_constant_override("separation", 8)
	place(profit_amount, "ProfitAmount", Rect2(0.21, 0.40, 0.55, 0.48), seat_profit)
	seat_profit_value = hud_label("SeatProfitValue", "0", Rect2(), 29, profit_amount)
	seat_profit_value.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	hud_label("SeatProfitUnit", "筹码", Rect2(), 16, profit_amount, GOLD)
	var profit_divider := ColorRect.new()
	profit_divider.color = Color(GOLD, 0.22)
	place(profit_divider, "ProfitDivider", Rect2(0.742, 0.27, 0.003, 0.46), seat_profit)
	hud_label("LedgerLink", "流水 ›", Rect2(0.768, 0.31, 0.22, 0.39), 18, seat_profit, GOLD)

func build_title_rules() -> void:
	for side in [-1, 1]:
		var edge := Vector2(0.5 + side * 0.046, 0.042)
		line_between(edge, edge + Vector2(side * 0.046, 0), Color("c9995c"), 1.3)
		line_between(edge - Vector2(0.002,0), edge + Vector2(0.002,0), Color("ffe5ab"), 4.0)

func build_wallet(bounds: Rect2, cash_target: String, chip_target: String) -> void:
	var wallet := Control.new()
	place(wallet, "PlayerAssets", bounds)
	wallet.pivot_offset = wallet.size * 0.5
	wallet.set_meta("ui_rest_scale", Vector2.ONE)
	var cash_capsule := asset_capsule("CashCapsule", Rect2(0, 0, 0.482, 1), wallet)
	var chip_capsule := asset_capsule("ChipCapsule", Rect2(0.518, 0, 0.482, 1), wallet)
	var cash_ink := Color("fff0cd")
	var cash_caption := hud_label("CashCaption", "现金", Rect2(0.34, 0.12, 0.55, 0.28), 17, cash_capsule, Color("e7c893"))
	cash_caption.add_theme_color_override("font_shadow_color", Color.TRANSPARENT)
	currency_icon("cash", "CashIcon", Rect2(0.09, 0.19, 0.23, 0.62), cash_capsule)
	assets_cash = hud_label("CashBalance", "", Rect2(0.34, 0.38, 0.57, 0.48), 30, cash_capsule, cash_ink)
	assets_cash.add_theme_constant_override("shadow_offset_y", 0)
	assets_cash.add_theme_color_override("font_shadow_color", Color.TRANSPARENT)
	hud_label("OwnedChipCaption", "可用筹码", Rect2(0.34, 0.12, 0.57, 0.28), 17, chip_capsule, Color("e7c893"))
	currency_icon("chips", "OwnedChipIcon", Rect2(0.09, 0.19, 0.23, 0.62), chip_capsule)
	assets_chips = hud_label("ChipBalance", "", Rect2(0.34, 0.38, 0.57, 0.48), 30, chip_capsule, Color("fff0cd"))
	bind_currency_exchange(cash_capsule, "cash", cash_target)
	bind_currency_exchange(chip_capsule, "chips", chip_target)

func refresh_wallet(net: int) -> void:
	fit_asset_number(assets_cash, session.cash_balance)
	fit_asset_number(assets_chips, session.balance)
	seat_profit_value.text = ("+" if net > 0 else "") + amount_text(net)
	seat_profit_value.add_theme_font_size_override("font_size", 24 if seat_profit_value.text.length() <= 8 else (19 if seat_profit_value.text.length() <= 13 else 13))
	seat_profit_value.add_theme_color_override("font_color", Color("d9aaa3") if net < 0 else CREAM)
