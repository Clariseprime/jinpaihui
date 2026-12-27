extends "res://scripts/screen_base.gd"

const Formatter := preload("res://scripts/amount_format.gd")
const ICONS := [preload("res://assets/ui/currency_chips_v2.png"), preload("res://assets/ui/currency_cash_v2.png"), preload("res://assets/ui/currency_diamond_v2.png")]
const INK := Color("581d10")
const GOLD_LIGHT := Color("ffe5a5")
var session: Node
const Items = preload("res://scripts/shop_items.gd")
var item_stage: Control
var personalization: Control
var deck_buttons: Array[Button] = []
const Themes = preload("res://scripts/card_themes.gd")
var item_buttons: Array[Button] = []
var item_prices: Array[Label] = []
var item_expiry: Label
var magnet_quantity: Label
var status: Label
func region(atlas: Texture2D, area: Rect2) -> AtlasTexture:
	return preload("res://scripts/ui_atlas.gd").tile(atlas, area)

var contact: GradientTexture2D
func contact_texture() -> GradientTexture2D:
	if contact == null:
		contact = GradientTexture2D.new()
		contact.width = 256
		contact.height = 64
		contact.fill = GradientTexture2D.FILL_RADIAL
		contact.fill_from = Vector2(0.5, 0.5)
		contact.fill_to = Vector2(1, 0.5)
		contact.gradient = Gradient.new()
		contact.gradient.colors = PackedColorArray([Color("1e0411cd"), Color("20091700")])
	return contact

func arrange(node: Control,bounds: Rect2) -> void:
	node.position=bounds.position
	node.size=bounds.size

func text_left(value: String,bounds: Rect2,point: int,tint: Color,parent: Control=null) -> Label:
	var node:=text_at(value,bounds,point,tint,parent)
	node.horizontal_alignment=HORIZONTAL_ALIGNMENT_LEFT
	return node

func build_item_stage() -> void:
	item_stage = Motion.WheelList.new()
	item_stage.name = "ShopItemShowcases"
	put(item_stage, Rect2(264, 167, 1386, 660), stage)
	item_stage.mouse_filter = Control.MOUSE_FILTER_STOP
	item_stage.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 25)
	grid.add_theme_constant_override("v_separation", 0)
	item_stage.add_child(grid)
	var titles := ["记牌器", "王炸磁铁"]
	var art := [preload("res://assets/shop/gallery_item0.png"), preload("res://assets/shop/gallery_item1.png")]
	var descriptions := ["记录已出牌，显示自己手牌以外的未出牌数量。\n高级记牌器可用在低等级牌桌。", "开局前主动勾选，发牌成功后消耗 1 个。\n大小王发到你的手牌中。"]
	for i in titles.size():
		var card := plate(Rect2(0, 0, 680, 635), Color("#381d2bd8"), Color("#d1a36c"), 18, grid)
		card.name = "ShopItemDisplay%d" % i
		card.custom_minimum_size = Vector2(680, 635)
		var trim := picture(preload("res://assets/shop/rework_plum_feature.svg"),Rect2(3,3,674,629),card)
		trim.stretch_mode = TextureRect.STRETCH_SCALE
		trim.modulate.a = 0.68
		var velvet := picture(preload("res://assets/shop/rework_plinth_plum.png") if i == 0 else preload("res://assets/shop/rework_plinth_burgundy.png"),Rect2(121,166,438,180),card)
		velvet.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		var title := text_left(titles[i], Rect2(34, 20, 600, 48), 29, GOLD_LIGHT, card)
		title.add_theme_font_override("font", preload("res://assets/NotoSerifCJKsc-SemiBold.otf"))
		title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		title.position.x = 40
		var product := picture(art[i], Rect2(197, 68, 286, 188), card)
		product.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		var rule := picture(preload("res://assets/shop/rework_rule.svg"), Rect2(175, 326, 330, 14), card)
		rule.modulate.a = 0.85
		var description := text_at("", Rect2(52, 349, 576, 68), 20, Color("fff0d2"), card)
		description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		description.text = descriptions[i]
		description.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		var state := text_at("", Rect2(40, 420, 600, 42), 19, GOLD_LIGHT, card)
		state.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		if i == 0:
			item_expiry = state
			for duration in Items.DAYS.size():
				build_item_button(card, Rect2(44 + duration * 202, 493, 188, 90), ["1 天", "3 天", "1 周"][duration], duration)
		else:
			magnet_quantity = state
			var price_note := text_at("各身份库存独立 · 不同等级互不影响", Rect2(60, 455, 560, 29), 15, Color("e4c9ad"), card)
			price_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			build_item_button(card, Rect2(184, 493, 312, 90), "购买 1 个", -1)

func build_item_button(card: Control, bounds: Rect2, caption: String, duration: int) -> void:
	var button := shop_button("", bounds, false, purchase_item.bind(duration), card)
	Styles.use_enamel_action(button)
	var inactive := button.get_theme_stylebox("normal").duplicate() as StyleBoxTexture
	if inactive:
		inactive.modulate_color = Color("9e9397")
		button.add_theme_stylebox_override("disabled", inactive)
	var title := text_at(caption, Rect2(3, 10, bounds.size.x - 6, 30), 20, GOLD_LIGHT, button)
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.set_meta("item_caption", title)
	button.set_meta("item_caption_text", caption)
	var icon := picture(ICONS[1], Rect2(bounds.size.x / 2 - 62, 45, 32, 28), button)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var price := text_at("", Rect2(bounds.size.x / 2 - 32, 42, 106, 32), 19, GOLD_LIGHT, button)
	price.mouse_filter = Control.MOUSE_FILTER_IGNORE
	item_buttons.append(button)
	item_prices.append(price)

func refresh_items() -> void:
	var tier: int = session.identity_profile.current
	var expiry: int = session.counter_expiry(tier)
	var now := int(Time.get_unix_time_from_system())
	var detail := "未开通"
	if expiry > now:
		var expiry_local := Time.get_datetime_string_from_unix_time(expiry + int(Time.get_time_zone_from_system().bias) * 60)
		detail = "有效至 " + expiry_local.replace("T", " ").substr(0, 16)
	item_expiry.text = "%s档  ·  %s" % [session.Growth.NAMES[tier], detail]
	magnet_quantity.text = "%s档库存  ×%s" % [session.Growth.NAMES[tier], Formatter.number(session.magnet_stock())]
	for i in item_buttons.size():
		var price: int = Items.counter_price(tier, i) if i < Items.DAYS.size() else Items.MAGNET_PRICES[tier]
		item_prices[i].text = Formatter.number(price)
		item_buttons[i].disabled = int(session.cash_balance) < price
		item_buttons[i].tooltip_text = "现金不足" if item_buttons[i].disabled else ""
		var title: Label = item_buttons[i].get_meta("item_caption")
		title.text = str(item_buttons[i].get_meta("item_caption_text"))
		title.add_theme_color_override("font_color",Color("cdbca9") if item_buttons[i].disabled else GOLD_LIGHT)
		item_prices[i].modulate = Color("c4b6a6") if item_buttons[i].disabled else Color.WHITE

func purchase_item(duration: int) -> void:
	var error: String = session.buy_shop_item(duration)
	var item_name := "王炸磁铁 ×1" if duration == -1 else "记牌器 %d 天" % Items.DAYS[duration]
	status.text = error if not error.is_empty() else "购买成功 · " + item_name
	if error.is_empty():
		var icon := "res://assets/shop/item_rocket_magnet.svg" if duration == -1 else "res://assets/shop/item_card_counter.svg"
		session.items_acquired.emit([{"name": item_name, "icon": icon}])

func product_trim(parent: Control, rect: Rect2) -> void:
	var trim := NinePatchRect.new()
	trim.texture = preload("res://assets/shop/rework_plum_feature.svg")
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		trim.set_patch_margin(side, 34)
	trim.draw_center = false
	trim.modulate.a = 0.72
	put(trim, rect, parent)

const Salon = preload("res://scripts/ddz_salon.gd")
var section_title: Label
var section_hint: Label
var style_tabs: Array[Button]=[]
var deck_gallery: Control
var salon: Control
var salon_rows: Array[Button]=[]
var salon_table: TextureRect
var salon_room: TextureRect
var salon_name: Label
var salon_detail: Label
var salon_apply: Button
var salon_kind := ""
var salon_choice := 0

func build_salon(scroll: Control) -> void:
	deck_gallery=scroll
	for i in 3:
		var tab := shop_button(["牌背","斗地主牌桌","斗地主背景"][i],Rect2(325+185*i,-68,178,53),i==0,style_tab.bind(i),personalization)
		tab.name="StyleTab%d"%i
		style_tabs.append(tab)
	salon=Control.new()
	put(salon,Rect2(0,0,1370,632),personalization)
	salon.hide()
	plate(Rect2(15,3,878,622),Color("231623ee"),Color("c99a60"),14,salon)
	salon_room=preload("res://scripts/identity_room.gd").new()
	put(salon_room,Rect2(25,13,858,483),salon)
	salon_room.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	salon_table=picture(null,Rect2(25,13,858,483),salon)
	salon_name=text_left("",Rect2(50,510,490,47),33,GOLD_LIGHT,salon)
	salon_detail=text_left("",Rect2(50,561,525,39),21,Color("f4d8b7"),salon)
	salon_apply=shop_button("",Rect2(570,523,288,76),true,commit_salon,salon)
	salon_apply.name="ApplySalon"
	salon_apply.add_theme_font_size_override("font_size",25)
	for i in 4:
		var row := shop_button("",Rect2(917,4+i*158,435,145),false,preview_salon.bind(i),salon)
		row.name="SalonChoice%d"%i
		var thumb := picture(null,Rect2(13,15,224,115),row)
		thumb.name="Sample"
		var title := text_left("",Rect2(253,27,180,45),25,GOLD_LIGHT,row)
		title.name="Title"
		var price := text_left("",Rect2(253,76,180,40),21,Color.WHITE,row)
		price.name="Cost"
		salon_rows.append(row)

func style_tab(i: int) -> void:
	for j in 3: skin_button(style_tabs[j],j==i)
	deck_gallery.visible=i==0
	salon.visible=i!=0
	salon_kind=["","felt","vista"][i]
	section_title.text=["牌背鉴赏","牌桌鉴赏","背景鉴赏"][i]
	section_hint.text="适用于 21 点与斗地主" if i==0 else "游戏内现金   ·   单件永久解锁"
	status.text=""
	if i>0: preview_salon(session.shop_inventory[salon_kind].equipped)

func preview_salon(index: int) -> void:
	salon_choice=index
	status.text=""
	var felt := salon_kind=="felt"
	var inventory: Dictionary=session.shop_inventory
	var slot: Dictionary=inventory[salon_kind]
	var names: Array=Items.SALON_NAMES[salon_kind]
	Salon.apply_layers(session,salon_room,salon_table,index if felt else inventory.felt.equipped,inventory.vista.equipped if felt else index)
	for j in 4:
		var row := salon_rows[j]
		var selected := index==j
		skin_button(row,selected)
		var art: Texture2D=Salon.art(j) if felt else Salon.scenery(j)
		if not felt and j==0 and session.identity_profile.current>0:
			var tier: int=session.identity_profile.current
			var atlas := preload("res://assets/identity_club_rooms.png")
			var half := atlas.get_size()*.5
			art=region(atlas,Rect2(Vector2(tier%2,tier>>1)*half,half))
		var sample_view: TextureRect=row.get_node("Sample")
		sample_view.texture=art
		if felt and sample_view.material==null: sample_view.material=Salon.rail_material(j,true)
		if not felt: sample_view.material=null
		row.get_node("Title").text=names[j]
		row.get_node("Cost").text="已装备" if j==slot.equipped else ("已拥有" if j in slot.owned else "%d 现金"%Items.SALON_PRICE)
		for label in ["Title","Cost"]: row.get_node(label).add_theme_color_override("font_color",INK if selected else GOLD_LIGHT)
	salon_name.text=names[index]
	salon_detail.text="搭配背景  ·  "+Items.SALON_NAMES.vista[inventory.vista.equipped] if felt else "搭配牌桌  ·  "+Items.SALON_NAMES.felt[inventory.felt.equipped]
	var paid: bool=index not in slot.owned
	var short_cash: bool=paid and session.cash_balance<Items.SALON_PRICE
	salon_apply.disabled=slot.equipped==index or short_cash or session.save_blocked
	salon_apply.text="购买并装备  %d 现金"%Items.SALON_PRICE if paid else "立即装备"
	if short_cash: salon_apply.text="现金不足"
	if session.save_blocked: salon_apply.text="存档不可写"
	if index==slot.equipped: salon_apply.text="已装备"
	skin_button(salon_apply,not salon_apply.disabled)
	salon_apply.add_theme_stylebox_override("disabled",salon_apply.get_theme_stylebox("normal"))
	salon_apply.add_theme_color_override("font_disabled_color",GOLD_LIGHT)

func commit_salon() -> void:
	if salon_apply.disabled or not salon.is_visible_in_tree(): return
	var paid: bool=salon_choice not in session.shop_inventory[salon_kind].owned
	var error := preload("res://scripts/account_commerce.gd").apply_salon(session,salon_kind,salon_choice,paid)
	preview_salon(salon_choice)
	status.text=error if not error.is_empty() else "已装备 · "+salon_name.text

func build_personalization() -> void:
	personalization = Control.new()
	personalization.name = "CardBackGallery"
	put(personalization, Rect2(266, 171, 1370, 632), stage)
	var scroll := Motion.WheelList.new()
	put(scroll, Rect2(0, 0, 1370, 632), personalization)
	build_salon(scroll)
	scroll.mouse_filter = Control.MOUSE_FILTER_STOP
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 18)
	scroll.add_child(grid)
	var slots := [Rect2(10, 0, 433, 887), Rect2(453, 0, 436, 887), Rect2(894, 0, 433, 887), Rect2(1331, 0, 436, 887)]
	for index in Themes.NAMES.size():
		var card := Control.new()
		grid.add_child(card)
		card.name = "CardBackDisplay%d" % index
		card.custom_minimum_size = Vector2(332, 626)
		card.mouse_filter = MOUSE_FILTER_PASS
		picture(region(preload("res://assets/shop/deck_vitrines.png"), slots[index % slots.size()]), Rect2(0, 0, 332, 626), card)
		picture(contact_texture(), Rect2(30, 303, 270, 45), card)
		var back: Texture2D = preload("res://scripts/doudizhu_card.gd").BACK_TEXTURE if index == 0 else Themes.BACKS[index]
		var art := picture(back, Rect2(49, 105, 156, 219), card)
		art.material = Themes.back_light(index, session.graphics_quality)
		art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		art.pivot_offset = Vector2(78, 219)
		art.rotation = deg_to_rad(-4.0)
		var face := preload("res://scripts/card.gd").new()
		face.theme_override = index
		face.pivot_offset = Vector2(60, 168)
		face.rotation = deg_to_rad(6.0)
		face.rank = "A"
		face.suit = "♠"
		put(face, Rect2(161, 155, 120, 168), card)
		card.mouse_entered.connect(spread_pair.bind(art, face, true))
		card.mouse_exited.connect(spread_pair.bind(art, face, false))
		var title := text_at(Themes.NAMES[index], Rect2(18, 363, 296, 44), 30, GOLD_LIGHT, card)
		title.add_theme_font_override("font", preload("res://assets/NotoSerifCJKsc-SemiBold.otf"))
		text_at("教程赠礼" if index == 0 else "精品", Rect2(22, 406, 288, 26), 17, Color("f4d199"), card)
		text_at(Themes.NOTES[index], Rect2(18, 437, 296, 32), 18, Color("f1dfca"), card)
		var cost := picture(ICONS[1], Rect2(88, 480, 40, 35), card)
		cost.name = "CashIcon"
		var price := text_at("", Rect2(16, 475, 300, 44), 23, Color("fff0d2"), card)
		price.name = "CardThemePrice%d" % index
		var action := shop_button("", Rect2(47, 523, 238, 56), true, choose_deck.bind(index), card)
		action.name = "CardThemeAction%d" % index
		for state in ["normal", "hover", "pressed", "disabled"]:
			var skin := StyleBoxTexture.new()
			skin.texture = region(preload("res://assets/shop/river_plate.png"), Rect2(75,1016,1105,238) if state == "disabled" else Rect2(72,744,1110,261))
			skin.set_content_margin_all(2)
			skin.modulate_color = Color(1.1,1.08,1.02) if state == "hover" else (Color("d8bf9c") if state == "pressed" else Color.WHITE)
			action.add_theme_stylebox_override(state, skin)
		action.add_theme_color_override("font_disabled_color", Color("412820"))
		var check := text_at("✓", Rect2(42, 10, 32, 36), 26, INK, action)
		check.add_theme_font_override("font", ThemeDB.fallback_font)
		check.name = "Equipped"
		deck_buttons.append(action)

func choose_deck(index: int) -> void:
	if index > 0 and index not in session.owned_card_themes:
		status.text = session.buy_card_theme(index)
		return
	status.text = "已应用牌组 · " + Themes.NAMES[index] if session.select_card_theme(index) else "保存失败，请重试"

func spread_pair(back: Control, face: Control, expanded: bool) -> void:
	if back.has_meta("spread"):
		var old := back.get_meta("spread") as Tween
		if old and old.is_valid():
			old.kill()
	var motion := back.create_tween().set_parallel().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	back.set_meta("spread", motion)
	motion.tween_property(back, "position:x", 36.0 if expanded else 49.0, 0.16)
	motion.tween_property(face, "position:x", 177.0 if expanded else 161.0, 0.16)

func put(node: Control, bounds: Rect2, parent: Control) -> void:
	(parent if parent != null else stage).add_child(node)
	node.position = bounds.position
	node.size = bounds.size
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE

func picture(texture: Texture2D, bounds: Rect2, parent: Control = null) -> TextureRect:
	var node := TextureRect.new()
	node.texture = texture
	node.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	if texture in ICONS:
		node.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	put(node,bounds,parent)
	return node

func text_at(value: String, bounds: Rect2, point: int, tint: Color, parent: Control = null) -> Label:
	var node := Label.new()
	node.text = value
	node.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	node.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	node.add_theme_font_override("font", font)
	node.add_theme_font_size_override("font_size",point)
	node.add_theme_color_override("font_color",tint)
	put(node,bounds,parent)
	return node

func surface(fill: Color, edge: Color, radius: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = edge
	box.set_border_width_all(2)
	box.set_corner_radius_all(radius)
	box.shadow_color = Color("2c100b99")
	box.shadow_size = 4
	box.shadow_offset = Vector2(0,3)
	return box

func plate(bounds: Rect2, fill: Color, edge: Color, radius: int, parent: Control = null) -> Panel:
	var node := Panel.new()
	node.add_theme_stylebox_override("panel",surface(fill,edge,radius))
	put(node,bounds,parent)
	return node

func shop_button(value: String, bounds: Rect2, highlighted: bool, action: Callable, parent: Control = null) -> Button:
	var node := Motion.control()
	node.text = value
	node.add_theme_font_override("font",font)
	node.add_theme_font_size_override("font_size",34 if bounds.size.y > 60 else 24)
	put(node,bounds,parent)
	node.mouse_filter = Control.MOUSE_FILTER_STOP
	skin_button(node,highlighted)
	node.pressed.connect(action)
	return node

func skin_button(node: Button, highlighted: bool) -> void:
	var tint := INK if highlighted else GOLD_LIGHT
	var texture: Texture2D = load("res://assets/shop/gold.svg" if highlighted else "res://assets/shop/wood_button.svg")
	for state in ["normal","hover","pressed"]:
		var skin := StyleBoxTexture.new()
		skin.texture = texture
		for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
			skin.set_texture_margin(side, 22 if side in [SIDE_LEFT, SIDE_RIGHT] else 20)
			skin.set_content_margin(side, 4)
		skin.modulate_color = Color(1.12, 1.12, 1.12) if state == "hover" else (Color(.84, .84, .84) if state == "pressed" else Color.WHITE)
		node.add_theme_stylebox_override(state,skin)
	node.add_theme_stylebox_override("focus", Styles.button_skin("focus"))
	for item in ["font_color","font_hover_color","font_pressed_color","font_focus_color"]:
		node.add_theme_color_override(item,tint)
