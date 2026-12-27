extends "res://scripts/shop_catalog_view.gd"

signal settings_requested
signal notice_requested(message: String)
signal return_requested
signal characters_requested

const Offers := preload("res://scripts/shop_offers.gd")
var cards: Array[Panel] = []
var offer_buttons: Array[Button] = []
var category_buttons: Array[Button] = []
var balances: Array[Label] = []
var confirmation: Control
var confirm_button: Button
var cancel_button: Button
var exchange_values: Array[Label] = []
var exchange_icons: Array[TextureRect] = []
var pending: Dictionary = {}
var gift_overlay: Control
var gift_entry: LineEdit
var gift_feedback: Label
var gift_launcher: Button
var extra_title: Label
var extra_rule: TextureRect
var gallery_room: TextureRect
var category_glider: TextureRect
var category_motion: Tween
var category_index := -1
var displayed_identity := -1
var featured_shelf: ScrollContainer
var featured_track: Control
var offer_parts: Array[Dictionary] = []
var character_cards: Array[Panel] = []
var character_parts: Array[Dictionary] = []
var character_buttons: Array[Button] = []
var character_offers_scroll: ScrollContainer
var character_offers_grid: GridContainer
const GuestIdle = preload("res://scripts/guest_idle.gd")
const ShopActor = preload("res://scripts/club_actor.gd")
var character_stage: Control
var character_stage_actor: ShopActor
var character_selectors: Array[Button] = []
const COUTURE := preload("res://assets/shop/couture_roster.png")
var cast_title: Label
var stage_character_id := CharacterCatalog.FIRST_STATIC_ID
var stage_character_age := 0.0
const CharacterCatalog = preload("res://scripts/character_catalog.gd")
const CHARACTER_NAMES := CharacterCatalog.NAMES
const CHARACTER_LINES := CharacterCatalog.LINES
const CHARACTER_PRICES := CharacterCatalog.PRICES

func _ready() -> void:
	stage = Control.new()
	stage.size = BASE
	add_child(stage)
	var background := TextureRect.new()
	gallery_room = background
	background.texture=preload("res://assets/shop/river_room.png")
	background.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	background.stretch_mode=TextureRect.STRETCH_SCALE
	background.mouse_filter=MOUSE_FILTER_IGNORE
	add_child(background)
	move_child(background,0)
	background.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	picture(preload("res://assets/ui/nav_shop_v2.png"),Rect2(39,9,88,86))
	var heading := text_left("商城",Rect2(142,7,166,82),58,GOLD_LIGHT)
	heading.add_theme_font_override("font", preload("res://assets/NotoSerifCJKsc-SemiBold.otf"))
	for i in 3:
		var x: int = [1140,1320,1503][i]
		if i>0: plate(Rect2(x-39,30,1,42),Color("765137"),Color.TRANSPARENT,0)
		picture(ICONS[i], Rect2(x, 25, 53, 56))
		text_left(["娱乐筹码", "现金", "钻石"][i],Rect2(x+56,25,110,20),16,Color("d4ad81"))
		var value := text_left("",Rect2(x+56,45,112,34),27,Color("fff4d9"))
		value.name = ["ShopChipBalance", "ShopCashBalance", "ShopDiamondBalance"][i]
		balances.append(value)
	var rail := preload("res://assets/shop/river_directory.png")
	var directory := picture(region(rail, Rect2(52, 18, 443, 1220)), Rect2(21, 109, 235, 614))
	directory.modulate.a = 0.92
	directory.name = "ShopDirectory"
	category_glider = picture(null, Rect2(34, 158, 211, 71))
	picture(region(rail, Rect2(501, 465, 750, 321)), Rect2(-17, -25, 245, 121), category_glider)
	category_glider.name = "ShopCategoryGlider"
	var symbols := [Rect2(149,35,390,370), Rect2(676,28,465,370), Rect2(105,444,490,355), Rect2(693,419,395,390), Rect2(139,825,407,406), Rect2(719,829,345,395)]
	for i in 6:
		var kind: String = ["", "chips", "cash", "characters", "items", "style"][i]
		var button := shop_button(["精选", "筹码", "现金", "角色", "道具", "个性"][i], Rect2(36,158+i*88,207,71), i == 0, set_filter.bind(kind))
		button.alignment=HORIZONTAL_ALIGNMENT_RIGHT
		button.add_theme_font_size_override("font_size",29)
		category_buttons.append(button)
		var category_icon := picture(region(preload("res://assets/shop/river_icons.png"), symbols[i]),Rect2(14,3,74,65),button)
		category_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	section_title=text_left("",Rect2(339,91,650,65),50,GOLD_LIGHT)
	section_title.add_theme_font_override("font", preload("res://assets/NotoSerifCJKsc-SemiBold.otf"))
	var title_rule:=picture(preload("res://assets/shop/rework_rule.svg"),Rect2(341,157,307,16))
	title_rule.name="FeaturedTitleRule"
	section_hint=text_at("",Rect2(1050,102,580,40),21,Color("ffe7b5"))
	section_hint.add_theme_constant_override("shadow_outline_size",5)
	section_hint.add_theme_constant_override("outline_size",3)
	section_hint.add_theme_color_override("font_outline_color",Color("260f16"))
	section_hint.add_theme_color_override("font_shadow_color",Color("331215"))
	section_hint.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	extra_title=text_left("其他档位",Rect2(280,668,354,30),20,GOLD_LIGHT)
	extra_title.add_theme_constant_override("outline_size", 5)
	extra_title.add_theme_color_override("font_outline_color", Color("36151b"))
	extra_rule=picture(preload("res://assets/shop/rework_rule.svg"),Rect2(645,677,120,12))
	featured_shelf = Motion.WheelList.new()
	featured_shelf.name = "FeaturedOtherTiers"
	featured_shelf.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	featured_shelf.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	featured_shelf.mouse_filter = Control.MOUSE_FILTER_STOP
	put(featured_shelf, Rect2(268, 698, 1356, 127), stage)
	featured_track = Control.new()
	featured_track.name = "FeaturedTierTrack"
	featured_shelf.add_child(featured_track)
	for row in 2:
		for tier in 4:
			build_offer(row,tier)
	status=text_at("",Rect2(235,806,1387,29),17,GOLD_LIGHT)
	var navigation := preload("res://scripts/bottom_navigation.gd").new()
	navigation.name = "BottomNavigation"
	navigation.selected_index = 3
	stage.add_child(navigation)
	navigation.item_requested.connect(navigate)
	gift_launcher = shop_button("在线兑换", Rect2(965, 25, 151, 50), false, func():
		var service = get_node_or_null("/root/ServerClient")
		if service != null and service.started and service.panel.mode == "":
			service.panel.center("code"))
	gift_launcher.name = "OpenGiftCode"
	build_confirmation()
	session.changed.connect(refresh)
	resized.connect(fit_safe_area)
	fit_safe_area()
	set_filter("")
	refresh()

func build_character_stage() -> void:
	character_stage = Control.new()
	character_stage.name = "CharacterStage"
	put(character_stage, Rect2(270, 157, 1362, 635), null)
	character_stage.clip_contents = true
	
	var surround := picture(region(COUTURE, Rect2(38, 0, 591, 1205)), Rect2(0, 0, 324, 635), character_stage)
	surround.name = "CharacterRosterFrame"
	cast_title = text_at("", Rect2(24, 49, 276, 32), 19, GOLD_LIGHT, character_stage)
	cast_title.add_theme_font_override("font", preload("res://assets/NotoSerifCJKsc-SemiBold.otf"))
	character_offers_scroll = Motion.WheelList.new()
	character_offers_scroll.name = "CharacterOffersScroll"
	put(character_offers_scroll, Rect2(25, 86, 286, 524), character_stage)
	character_offers_scroll.mouse_filter = Control.MOUSE_FILTER_STOP
	character_offers_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	character_offers_scroll.follow_focus = true
	character_offers_grid = GridContainer.new()
	character_offers_grid.columns = 2
	character_offers_grid.add_theme_constant_override("h_separation", 10)
	character_offers_grid.add_theme_constant_override("v_separation", 6)
	character_offers_scroll.add_child(character_offers_grid)
	var shadow := picture(preload("res://assets/character_select/jade_shadow.svg"), Rect2(430, 577, 368, 55), character_stage)
	shadow.modulate.a = 0.85
	character_stage_actor = ShopActor.new()
	character_stage_actor.fit(Vector2(570, 592))
	character_stage_actor.position += Vector2(327, 20)
	character_stage.add_child(character_stage_actor)
	character_stage_actor.rig.set_shader_parameter("room_light", 1.0)

func build_stage_selector(character_id: int) -> void:
	var entry := Motion.control()
	entry.name = "StageCharacter%d" % character_id
	entry.custom_minimum_size = Vector2(131, 125)
	for state in ["normal", "hover", "pressed", "focus"]:
		entry.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	entry.clip_contents = true
	entry.accessibility_name = CHARACTER_NAMES[character_id]
	entry.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	entry.pressed.connect(show_character_offer.bind(character_id))
	character_offers_grid.add_child(entry)
	var socket := Panel.new()
	socket.add_theme_stylebox_override("panel", surface(Color("56323d"), Color.TRANSPARENT, 13))
	socket.clip_contents = true
	socket.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	put(socket, Rect2(8, 7, 115, 90), entry)
	var haze := GradientTexture2D.new()
	haze.fill = GradientTexture2D.FILL_RADIAL
	haze.fill_from = Vector2(0.48, 0.43)
	haze.fill_to = Vector2(1.09, 0.5)
	haze.gradient = Gradient.new()
	var tints := ["997653", "935e6b", "be9669", "ae5d43", "98729e", "85618e", "b58b5a"]
	haze.gradient.colors = PackedColorArray([Color(tints[character_id % tints.size()]), Color("26111e")])
	picture(haze, Rect2(0, 0, 115, 90), socket)
	var art := ShopActor.portrait(character_id, false)
	if not CharacterCatalog.is_animated(character_id):
		var bust := AtlasTexture.new()
		bust.atlas = art
		var center: float = art.get_width() * [0.41, 0.48, 0.52][character_id - CharacterCatalog.FIRST_STATIC_ID]
		bust.region = Rect2(center - 72.0, 0, 144, 144)
		bust.filter_clip = true
		art = bust
	var offsets := [Vector2(1, -13), Vector2(0, -8), Vector2(0, -11), Vector2(1, -13), Vector2(1, 0), Vector2(-1, 0), Vector2(-4, -5)]
	var offset: Vector2 = offsets[character_id] if character_id < offsets.size() else Vector2.ZERO
	var extent := art.get_size() * (101.0 / art.get_width())
	var avatar := picture(art, Rect2(Vector2(7, 0) + offset, extent), socket)
	avatar.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	var frame := picture(region(COUTURE, Rect2(642, 47, 574, 576)), Rect2(0, 0, 131, 125), entry)
	frame.name = "PortraitFrame"
	var highlight := picture(region(COUTURE, Rect2(642, 632, 574, 576)), Rect2(0, 0, 131, 125), entry)
	highlight.name = "StageActiveMark"
	highlight.self_modulate = Color(1.2, 1.1, 1.03)
	var caption := text_at(CHARACTER_NAMES[character_id], Rect2(10, 93, 111, 26), 18, Color("fff0d6"), entry)
	caption.name = "CastName"
	caption.add_theme_font_override("font", preload("res://assets/NotoSerifCJKsc-SemiBold.otf"))
	caption.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var owned := text_at("", Rect2(99, 17, 23, 66), 14, GOLD_LIGHT, entry)
	owned.name = "Owned"
	owned.add_theme_stylebox_override("normal", surface(Color("321323eb"), Color("e4be78"), 7))
	entry.draw.connect(func():
		entry.modulate = Color("c3ac9a") if entry.is_pressed() else (Color(1.18, 1.13, 1.07) if entry.is_hovered() or entry.has_focus() else Color.WHITE)
	)
	character_selectors.append(entry)

func skin_stage_selector(entry: Button, active: bool) -> void:
	entry.get_node("PortraitFrame").visible = not active
	entry.get_node("StageActiveMark").visible = active
	entry.get_node("CastName").add_theme_color_override("font_color", GOLD_LIGHT if active else Color("fff0d6"))

func build_character_offer(character_id: int) -> void:
	build_stage_selector(character_id)
	var card := Panel.new()
	card.name = "CharacterOffer%d" % character_id
	card.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	put(card, Rect2(0, 0, 1398, 635), character_stage)
	var portrait := TextureRect.new()
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	if not CharacterCatalog.is_animated(character_id):
		portrait.texture = ShopActor.portrait(character_id)
	put(portrait, Rect2(327, 20, 570, 592), card)
	var details := Panel.new()
	details.name = "StageDetails"
	details.add_theme_stylebox_override("panel", surface(Color("#24111feF"), Color("#dfb77edc"), 18))
	put(details, Rect2(922, 76, 438, 482), card)
	details.clip_contents = true
	var fabric := picture(preload("res://assets/character_select/collection_ginkgo_case.png"), Rect2(0, 0, 438, 482), details)
	fabric.stretch_mode = TextureRect.STRETCH_SCALE
	fabric.modulate = Color(1.0, 0.91, 0.83, 0.47)
	var inner_edge := Panel.new()
	inner_edge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var inner_skin := surface(Color(0, 0, 0, 0), Color("e4bc8050"), 13)
	inner_skin.set_border_width_all(1)
	inner_skin.shadow_size = 0
	inner_edge.add_theme_stylebox_override("panel", inner_skin)
	put(inner_edge, Rect2(8, 8, 422, 466), details)
	var name := text_left(CHARACTER_NAMES[character_id], Rect2(31, 27, 374, 71), 42, Color("fff3df"), details)
	name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name.add_theme_font_override("font", preload("res://assets/NotoSerifCJKsc-SemiBold.otf"))
	name.add_theme_color_override("font_shadow_color", Color("170b12"))
	name.add_theme_constant_override("shadow_offset_y", 3)
	var rule := ColorRect.new()
	rule.color = Color("#dbad6aac")
	put(rule, Rect2(32, 104, 374, 1), details)
	var description := Label.new()
	description.name = "StageDescription"
	description.add_theme_font_override("font", font)
	description.add_theme_font_size_override("font_size", 19)
	description.add_theme_color_override("font_color", Color("eed1b8"))
	description.autowrap_mode = TextServer.AUTOWRAP_OFF
	description.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	description.add_theme_constant_override("line_spacing", 5)
	description.text = wrap_stage_description(CharacterCatalog.DESCRIPTIONS[character_id], 366, 19)
	put(description, Rect2(34, 123, 370, 100), details)
	var price_surface := Panel.new()
	price_surface.add_theme_stylebox_override("panel", surface(Color("#1a0d18d6"), Color("#b68d637c"), 12))
	put(price_surface, Rect2(32, 238, 374, 78), details)
	var cash_icon := picture(ICONS[1], Rect2(14, 15, 48, 48), price_surface)
	var price_caption := text_left("现金价格", Rect2(75, 9, 256, 24), 15, Color("d6bda0"), price_surface)
	var price := text_left("", Rect2(75, 31, 270, 39), 30, GOLD_LIGHT, price_surface)
	price.add_theme_color_override("font_shadow_color", Color("140a0e"))
	price.add_theme_constant_override("shadow_offset_y", 2)
	var permanence := text_left("解锁后永久加入角色收藏", Rect2(35, 321, 368, 25), 15, Color("d8b99a"), details)
	permanence.modulate.a = 0.92
	var button := shop_button("解锁此角色", Rect2(32, 365, 374, 68), true, purchase_character.bind(character_id), details)
	button.add_theme_font_size_override("font_size", 27)
	character_cards.append(card)
	character_buttons.append(button)
	character_parts.append({"portrait": portrait, "price": price, "price_caption": price_caption, "cash_icon": cash_icon, "permanence": permanence})

func wrap_stage_description(value: String, max_width: float, font_size: int) -> String:
	var lines: PackedStringArray = []
	var line := ""
	for i in value.length():
		var character := value.substr(i, 1)
		var candidate := line + character
		if not line.is_empty() and font.get_string_size(candidate, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > max_width:
			lines.append(line)
			line = character
		else:
			line = candidate
	if not line.is_empty():
		lines.append(line)
	return "\n".join(lines)

func show_character_offer(index: int) -> void:
	stage_character_id = index
	update_cast_title()
	stage_character_age = 0.0
	for i in character_cards.size():
		character_cards[i].visible = i == index
		skin_stage_selector(character_selectors[i], i == index)
	character_stage_actor.visible = CharacterCatalog.is_animated(index)
	if character_stage_actor.visible:
		character_stage_actor.show_character(index)
	else:
		GuestIdle.update(character_parts[index].portrait, index, 0.0)
	status.text = ""

func _process(delta: float) -> void:
	if not is_instance_valid(character_stage) or not character_stage.visible:
		return
	stage_character_age += delta
	if character_stage_actor.visible:
		character_stage_actor.pose(stage_character_age, stage_character_age)
	else:
		GuestIdle.update(character_parts[stage_character_id].portrait, stage_character_id, stage_character_age)

func build_offer(row: int, tier: int) -> void:
	var kind := "chips" if row == 0 else "cash"
	var offer := Offers.quote(kind,tier)
	var card := Panel.new()
	card.name="ExchangeOffer%d"%(row*4+tier)
	put(card,Rect2(0,0,680,245),null)
	cards.append(card)
	var fabric:=picture(ICONS[row],Rect2(),card)
	var shadow := picture(contact_texture(), Rect2(), card)
	var frame:=picture(ICONS[row],Rect2(),card)
	frame.stretch_mode=TextureRect.STRETCH_SCALE
	fabric.stretch_mode=TextureRect.STRETCH_SCALE
	var caption:=text_left(Offers.TIERS[tier],Rect2(),22,Color("e8c9a6"),card)
	var amount:=text_left(Formatter.number(offer.amount),Rect2(),38,Color("fff4d8"),card)
	var unit:=text_left(offer.target_name,Rect2(),20,Color("ecd0a4"),card)
	var cost:=text_left("%s %s"%[Formatter.number(offer.cost),offer.source_name],Rect2(),20,Color("f8e5c7"),card)
	var icon:=picture(ICONS[row+1],Rect2(),card)
	var art:=picture(ICONS[row],Rect2(),card)
	card.mouse_filter = MOUSE_FILTER_PASS
	card.mouse_entered.connect(func(): art.self_modulate = Color(1.09, 1.07, 1.04))
	card.mouse_exited.connect(func(): art.self_modulate = Color.WHITE)
	art.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	var button:=shop_button("兑换",Rect2(0,0,120,42),true,choose.bind(kind,tier),card)
	for state in ["normal", "hover", "pressed", "disabled"]:
		var skin := StyleBoxTexture.new()
		skin.texture = region(preload("res://assets/shop/river_plate.png"), Rect2(75,1016,1105,238) if state == "disabled" else Rect2(72,744,1110,261))
		skin.set_content_margin_all(2)
		match state:
			"hover": skin.modulate_color = Color(1.11, 1.07, 1.01)
			"pressed": skin.modulate_color = Color("d8c1a3")
			"disabled": skin.modulate_color = Color("e6d1bb")
		button.add_theme_stylebox_override(state, skin)
	button.add_theme_color_override("font_disabled_color",Color("4b332c"))
	button.mouse_default_cursor_shape=CURSOR_POINTING_HAND
	offer_buttons.append(button)
	offer_parts.append({"fabric":fabric,"frame":frame,"shadow":shadow,"caption":caption,"amount":amount,"unit":unit,"cost":cost,"icon":icon,"art":art})

func set_filter(kind: String) -> void:
	if kind not in ["","chips","cash","characters","items","style"]: return
	var selected := ["","chips","cash","characters","items","style"].find(kind)
	if category_index == selected and displayed_identity == int(session.identity_profile.current):
		return
	displayed_identity = int(session.identity_profile.current)
	move_category(selected)
	var featured := kind==""
	var role_mode := kind=="characters"
	gallery_room.texture = preload("res://assets/shop/gallery_runway.png") if role_mode else preload("res://assets/shop/river_room.png")
	gallery_room.modulate = Color.WHITE if featured or role_mode else (Color("927d92") if kind == "style" else Color("cdb7c2"))
	var item_mode := kind=="items"
	var style_mode := kind=="style"
	var identity := int(session.identity_profile.current)
	section_title.text = "牌背鉴赏" if style_mode else ("桌上道具" if item_mode else ("角色展台" if role_mode else ("推荐兑换" if featured else ("现金换筹码" if kind=="chips" else "钻石换现金"))))
	section_hint.text = "适用于 21 点与斗地主" if style_mode else ("斗地主专用 · 使用游戏内现金购买" if item_mode else ("解锁后可在角色页设为当前角色" if role_mode else ("%s   ·   已开放 %d 档" % [session.Growth.NAMES[identity], identity + 1])))
	extra_title.visible=featured and identity > 0
	extra_rule.visible=extra_title.visible
	stage.get_node("FeaturedTitleRule").visible = not style_mode and not role_mode
	# Build each secondary gallery once, on first selection. Keep it for the
	# lifetime of this shop so scroll position and previews survive tab switches.
	var added: Control
	if role_mode and character_stage == null:
		build_character_stage()
		for character_id in CHARACTER_NAMES.size():
			build_character_offer(character_id)
		added = character_stage
	elif item_mode and item_stage == null:
		build_item_stage()
		added = item_stage
	elif style_mode and personalization == null:
		build_personalization()
		added = personalization
	if added != null:
		stage.move_child(added, featured_shelf.get_index()+1)
		refresh()
		preload("res://scripts/graphics_quality.gd").apply(added, session.graphics_options)
	if character_stage != null: character_stage.visible = role_mode
	if item_stage != null: item_stage.visible = item_mode
	if personalization != null: personalization.visible = style_mode
	if style_mode: style_tab(["","felt","vista"].find(salon_kind))
	featured_shelf.visible = featured and identity > 0
	if item_mode:
		refresh_items()
	if role_mode:
		show_character_offer(stage_character_id)
	for gallery in [character_stage, item_stage, personalization]:
		if gallery != null and gallery.visible: Motion.arrive(gallery, Vector2(10, 0))
	var small_index:=0
	var unlocked_count: int = identity + 1
	var exchange_width := (1384.0 - float(unlocked_count - 1) * 24.0) / float(unlocked_count)
	for i in cards.size():
		var row:=i/4
		var tier:=i%4
		var is_recommendation := featured and tier == identity
		var matches_category := featured or (kind == "chips" and row == 0) or (kind == "cash" and row == 1)
		cards[i].visible=not style_mode and not item_mode and not role_mode and tier <= identity and matches_category
		if not cards[i].visible: continue
		if featured and not is_recommendation:
			if cards[i].get_parent() != featured_track:
				cards[i].reparent(featured_track, false)
			layout_offer(i, Rect2(small_index * 452, 0, 442, 111), false)
			small_index += 1
		else:
			if cards[i].get_parent() != stage:
				cards[i].reparent(stage, false)
			var box: Rect2
			if featured:
				box = Rect2(308 + row * 620, 159, 644, 620 if identity == 0 else 522)
			else:
				box = Rect2(242 + tier * (exchange_width + 24.0), 151, exchange_width, 648)
			layout_offer(i, box, is_recommendation)
	if featured:
		extra_title.text = "其他档位    ·    左右滑动查看更多" if small_index > 3 else "其他档位"
		featured_track.custom_minimum_size = Vector2(maxf(1356.0, small_index * 452.0), 111)
		featured_track.size = featured_track.custom_minimum_size
	else:
		featured_shelf.scroll_horizontal = 0
	status.text=""
	for i in cards.size():
		if cards[i].visible and cards[i].size.y > 120:
			present_offer(i)

func present_offer(index: int) -> void:
	var parts := offer_parts[index]
	var art: TextureRect = parts.art
	var motion := art.create_tween().set_parallel()
	art.set_meta("entrance", motion)
	motion.tween_property(art, "position:y", art.position.y, 0.22).from(art.position.y + 8.0).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	for node in [parts.frame, parts.caption, parts.amount, parts.unit, parts.cost, parts.icon, offer_buttons[index]]:
		node.modulate.a = 0.0
		motion.tween_property(node, "modulate:a", 1.0, 0.16).set_delay(0.06)

const GALLERY_ART := [
	preload("res://assets/shop/gallery_crop0.png"),
	preload("res://assets/shop/gallery_crop1.png"),
	preload("res://assets/shop/gallery_crop2.png"),
	preload("res://assets/shop/gallery_crop3.png"),
	preload("res://assets/shop/gallery_crop4.png"),
	preload("res://assets/shop/gallery_crop5.png"),
	preload("res://assets/shop/gallery_crop6.png"),
	preload("res://assets/shop/gallery_crop7.png"),
]

func layout_offer(index: int, bounds: Rect2, spotlight: bool) -> void:
	var card := cards[index]
	arrange(card, bounds)
	card.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	var p := offer_parts[index]
	if p.art.has_meta("entrance"):
		var old := p.art.get_meta("entrance") as Tween
		if old and old.is_valid():
			old.kill()
		for node in [p.frame, p.caption, p.amount, p.unit, p.cost, p.icon, offer_buttons[index]]:
			node.modulate.a = 1.0
	p.art.self_modulate = Color.WHITE
	var w := bounds.size.x
	var h := bounds.size.y
	var compact := h < 120
	var enamel := offer_buttons[index].get_theme_stylebox("normal") as StyleBoxTexture
	enamel.modulate_color = Color.WHITE if spotlight or w > 1100 else Color("ebd6bc")
	offer_buttons[index].add_theme_font_size_override("font_size", 18 if offer_buttons[index].disabled else 24)
	p.fabric.texture = region(preload("res://assets/shop/river_bases.png"), Rect2(43,25,1170,574) if index < 4 else Rect2(43,636,1170,580))
	p.frame.texture = region(preload("res://assets/shop/river_plate.png"), Rect2(23,0,1208,731))
	p.art.texture = GALLERY_ART[index]
	if index == 0 or index == 4:
		p.art.texture = region(preload("res://assets/shop/river_goods.png"), Rect2(36,0,913,767) if index == 0 else Rect2(962,0,1070,774))
	p.art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	p.shadow.visible = not compact
	p.fabric.visible = not compact
	p.caption.text = Offers.TIERS[index % 4]
	p.amount.add_theme_font_override("font", font)
	for node in [p.caption, p.amount, p.unit, p.cost]:
		node.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		node.add_theme_color_override("font_color", INK)
		node.add_theme_color_override("font_shadow_color", Color.TRANSPARENT)
	p.amount.add_theme_font_size_override("font_size", 48 if h > 480 and w > 400 else (33 if not compact else 23))
	p.unit.add_theme_font_size_override("font_size", 20 if not compact else 13)
	p.cost.add_theme_font_size_override("font_size", 21 if not compact else 15)
	p.caption.add_theme_font_size_override("font_size", 19 if not compact else 14)
	if compact:
		p.frame.texture = preload("res://assets/shop/rework_priceplate_pearl.png")
		arrange(p.frame, Rect2(40, -10, 402, 131))
		arrange(p.art, Rect2(0, 5, 100, 100))
		arrange(p.caption, Rect2(99, 22, 60, 28))
		arrange(p.amount, Rect2(161, 20, 86, 32))
		arrange(p.unit, Rect2(249, 22, 40, 28))
		arrange(p.icon, Rect2(120, 58, 31, 29))
		arrange(p.cost, Rect2(151, 56, 135, 32))
		arrange(offer_buttons[index], Rect2(289, 33, 128, 46))
		offer_buttons[index].add_theme_font_size_override("font_size", 17)
		return
	if spotlight or w > 1100:
		offer_buttons[index].add_theme_font_size_override("font_size", 32 if offer_buttons[index].disabled else 39)
		var single := w > 1100
		var center := 378.0 if single else w / 2
		var base := 370.0 if single else h * 0.49
		var span := 700.0 if single else 596.0
		arrange(p.fabric, Rect2(center - span / 2, base - 0.12 * h, span, h * 0.427))
		var source_size: Vector2 = p.art.texture.get_size()
		var extent := source_size * minf(span * 0.78 / source_size.x, h * 0.425 / source_size.y)
		if index == 0 or index == 4:
			extent = Vector2(378 if index == 0 else 451, h * 0.47)
			p.art.stretch_mode = TextureRect.STRETCH_SCALE
		arrange(p.art, Rect2(Vector2(center - extent.x / 2, base - extent.y + 35), extent))
		var cx := 1040.0 if single else center
		var y := 145.0 if single else h * 0.56
		var ph := 330.0 if single else h * 0.405
		var pw := 535.0 if single else 456.0
		arrange(p.shadow, Rect2(center - extent.x * 0.61, base - 43, extent.x * 1.22, 83))
		arrange(p.frame, Rect2(cx - pw * 0.52, y - ph * 0.10, pw * 1.04, ph * 1.23))
		arrange(p.caption, Rect2(cx - 102, y + ph * 0.103, 204, 20))
		p.caption.add_theme_font_size_override("font_size",16)
		arrange(p.amount, Rect2(cx - 161, y + ph * 0.167, 216, ph * 0.30))
		p.amount.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		p.amount.add_theme_font_override("font", preload("res://assets/NotoSerifCJKsc-SemiBold.otf"))
		Typography.fit_line(p.amount, 59 if ph > 230 else 47, 25)
		p.unit.add_theme_font_size_override("font_size",31)
		p.cost.add_theme_font_size_override("font_size",26)
		arrange(p.unit, Rect2(cx + 64, y + ph * 0.18, 84, ph * 0.28))
		arrange(p.icon, Rect2(cx - 101, y + ph * 0.52, 47, 38))
		arrange(p.cost, Rect2(cx - 59, y + ph * 0.51, 166, 40))
		arrange(offer_buttons[index], Rect2(cx - 163, y + ph * 0.685, 326, ph * 0.30))
		return
	var plaque_y := h * 0.59
	var plaque_h := h - plaque_y
	var plaque_w := minf(w * 0.92, 515.0)
	var x := (w - plaque_w) * 0.5
	var pedestal_height := minf(256, w * 0.49)
	var landing := h * 0.445 + pedestal_height * 0.273
	arrange(p.fabric, Rect2(6, h * 0.445, w - 12, pedestal_height))
	var art_size := p.art.texture.get_size() as Vector2
	var scale_factor := minf(w * 0.78 / art_size.x, h * 0.52 / art_size.y)
	art_size *= scale_factor
	arrange(p.shadow, Rect2((w - art_size.x) / 2, landing - 25, art_size.x, 55))
	arrange(p.art, Rect2(Vector2((w - art_size.x) * 0.5, landing + 14 - art_size.y), art_size))
	arrange(p.frame, Rect2(x, plaque_y + 16, plaque_w, plaque_h - 3))
	var cx := w / 2
	arrange(p.caption, Rect2(x, plaque_y + 59, plaque_w, 23))
	arrange(p.amount, Rect2(cx - 108, plaque_y + 85, 145, 47))
	p.amount.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	Typography.fit_line(p.amount, 39 if w > 400 else 33, 19)
	arrange(p.unit, Rect2(cx + 41, plaque_y + 86, 60, 47))
	arrange(p.icon, Rect2(cx - 85, plaque_y + 148, 34, 28))
	arrange(p.cost, Rect2(cx - 48, plaque_y + 146, 139, 31))
	var bw := minf(280, w * 0.66)
	arrange(offer_buttons[index], Rect2(cx - bw / 2, plaque_y + 186, bw, 58))

func move_category(index: int) -> void:
	if category_index == index:
		return
	var previous := category_index
	category_index = index
	var target := category_buttons[index].position.y
	if category_motion and category_motion.is_valid():
		category_motion.kill()
	category_motion = category_glider.create_tween().set_parallel()
	for i in category_buttons.size():
		var button := category_buttons[i]
		if previous < 0:
			var ink := StyleBoxEmpty.new()
			ink.content_margin_right = 25
			for state in ["normal", "hover", "pressed"]:
				button.add_theme_stylebox_override(state, ink)
		var color := Color("fff7dc") if i == index else Color("e5ccb3")
		if previous < 0:
			tint_category(color, button)
		else:
			category_motion.tween_method(tint_category.bind(button), button.get_theme_color("font_color"), color, 0.13)
	if previous < 0:
		category_glider.position.y = target
		var line := GradientTexture1D.new()
		line.gradient = Gradient.new()
		line.gradient.offsets = PackedFloat32Array([0, 0.5, 1])
		line.gradient.colors = PackedColorArray([Color.TRANSPARENT, Color("fff4bd"), Color.TRANSPARENT])
		var edge := picture(line, Rect2(27, 1, 157, 2), category_glider)
		edge.name = "Glint"
		edge.modulate.a = 0
		category_motion.kill()
		return
	var edge := category_glider.get_node("Glint") as TextureRect
	edge.modulate.a = 0
	var distance := absf(target - category_glider.position.y) / 88.0
	var duration := 0.21 if distance <= 1 else (0.26 if distance <= 3 else 0.32)
	category_motion.tween_property(category_glider, "position:y", target, duration).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	category_motion.chain().tween_property(edge, "modulate:a", 1.0, 0.055)
	category_motion.chain().tween_property(edge, "modulate:a", 0.0, 0.105)

func tint_category(color: Color, button: Button) -> void:
	for key in ["font_color", "font_pressed_color", "font_focus_color"]:
		button.add_theme_color_override(key, color)
	button.add_theme_color_override("font_hover_color", color.lightened(0.32))

func refresh() -> void:
	if salon!=null and salon.is_visible_in_tree(): preview_salon(salon_choice)
	if category_index >= 0 and displayed_identity != int(session.identity_profile.current):
		cancel_exchange()
		set_filter(["", "chips", "cash", "characters", "items", "style"][category_index])
	for i in deck_buttons.size():
		var owned: bool = i in session.owned_card_themes
		var equipped: bool = owned and i == session.card_theme
		var button := deck_buttons[i]
		var price: Label = button.get_parent().find_child("CardThemePrice%d" % i, true, false)
		var paid := i > 0 and not owned
		button.get_parent().get_node("CashIcon").visible = paid
		button.get_node("Equipped").visible = equipped
		var finish := button.get_theme_stylebox("disabled") as StyleBoxTexture
		finish.modulate_color = Color("b6e9cf") if equipped else Color("e0cbbb")
		price.position.x = 42 if paid else 16
		price.text = "新手教程奖励" if i == 0 and not owned else ("已拥有" if owned else "%s 现金" % Formatter.number(Themes.PRICE))
		button.disabled = equipped or (not owned and (i == 0 or session.cash_balance < Themes.PRICE))
		button.text = "已装备" if equipped else ("使用" if owned else ("完成教程后获得" if i == 0 else ("现金不足" if button.disabled else "购买")))
		button.add_theme_font_size_override("font_size", 20 if i == 0 and not owned else 24)
	if item_stage != null: refresh_items()
	var amounts := [int(session.balance), int(session.cash_balance), int(session.diamond_balance)]
	for i in balances.size():
		balances[i].text = Formatter.number(amounts[i])
		Typography.fit_line(balances[i], 27, 14)
		balances[i].tooltip_text = balances[i].text
		balances[i].mouse_filter = Control.MOUSE_FILTER_PASS
	for i in offer_buttons.size():
		var offer:=Offers.quote("chips" if i<4 else "cash",i%4)
		var button:=offer_buttons[i]
		button.disabled=int(session.get(offer.source))<int(offer.cost)
		button.text="余额不足" if button.disabled else "兑换"
		var large := category_index == 0 or cards[i].size.x > 1100
		button.add_theme_font_size_override("font_size",17 if cards[i].get_parent() == featured_track else ((32 if button.disabled else 39) if large else (20 if button.disabled else 25)))
	for i in character_buttons.size():
		var button: Button = character_buttons[i]
		var owned: bool = i in session.unlocked_characters
		var selected: bool = int(session.selected_character) == i
		var marker := character_selectors[i].get_node("Owned") as Label
		marker.visible = owned
		marker.text = "使\n用\n中" if selected else "已\n拥\n有"
		character_selectors[i].tooltip_text = CHARACTER_NAMES[i] + " · " + (marker.text.replace("\n", "") if owned else "预览")
		var price := int(CHARACTER_PRICES[i])
		button.text = "当前角色" if selected else ("已拥有" if owned else ("解锁" if session.cash_balance >= price else "现金不足"))
		button.disabled = selected or owned or int(session.cash_balance) < price
		character_parts[i].price.text = "初始角色 · 免费" if price == 0 else Formatter.number(price)
		character_parts[i].cash_icon.visible = price > 0
		character_parts[i].price_caption.text = "角色价格" if price == 0 else "现金价格"
		character_parts[i].price.add_theme_font_size_override("font_size", 22 if price == 0 else 30)
		character_parts[i].price.modulate = Color("ffe5a5") if price == 0 or session.cash_balance >= price else Color("c7a99c")
	update_cast_title()

func update_cast_title() -> void:
	if cast_title == null: return
	var count := 0
	for id in character_selectors.size():
		count += int(id in session.unlocked_characters)
	cast_title.text = "预览 · %s   ｜   已拥有 %d/%d" % [CHARACTER_NAMES[stage_character_id], count, character_selectors.size()]
	Typography.fit_line(cast_title, 18, 15)

func purchase_character(character_id: int) -> void:
	if character_id < 0 or character_id >= character_buttons.size():
		return
	var error: String = session.purchase_character(character_id)
	status.text = "已解锁%s" % CHARACTER_NAMES[character_id] if error.is_empty() else error

func choose(kind: String, tier: int) -> void:
	if confirmation.visible:
		return
	var offer := Offers.quote(kind,tier)
	if int(session.get(offer.source)) < int(offer.cost):
		status.text = "%s余额不足" % offer.source_name
		return
	status.text=""
	pending = {"kind": kind, "tier": tier, "revision": session.exchange_revision}
	var source: int = 1 if kind=="chips" else 2
	var target: int = 0 if kind=="chips" else 1
	exchange_icons[0].texture=ICONS[source]
	exchange_icons[1].texture=ICONS[target]
	exchange_values[0].text="%s %s"%[Formatter.number(offer.cost),offer.source_name]
	exchange_values[1].text="%s %s"%[Formatter.number(offer.amount),offer.target_name]
	confirmation.show()
	Motion.open_panel(confirmation)
	cancel_button.grab_focus()

func build_confirmation() -> void:
	confirmation=Control.new()
	confirmation.name="ShopExchangeOverlay"
	put(confirmation,Rect2(Vector2.ZERO,BASE),null)
	confirmation.z_index=90
	confirmation.mouse_filter=MOUSE_FILTER_STOP
	var shade:=ColorRect.new()
	shade.color=Color(0.04,0.025,0.022,0.70)
	put(shade,Rect2(Vector2.ZERO,BASE),confirmation)
	var panel:=plate(Rect2(476,268,720,405),Color("241a16"),Color("d5a36a"),30,confirmation)
	picture(preload("res://assets/shop/rework_plum_feature.svg"),Rect2(4,4,712,397),panel)
	text_at("确认兑换",Rect2(80,32,560,63),39,GOLD_LIGHT,panel)
	picture(preload("res://assets/shop/rework_rule.svg"),Rect2(278,96,164,15),panel)
	for i in 2:
		var x:=57+i*339
		plate(Rect2(x,134,267,119),Color("352622") if i==0 else Color("1d3830"),Color("77543f"),17,panel)
		text_left("消耗" if i==0 else "获得",Rect2(x+82,148,165,27),19,Color("cfab88"),panel)
		exchange_icons.append(picture(ICONS[i],Rect2(x+18,173,55,54),panel))
		exchange_values.append(text_left("",Rect2(x+82,179,176,44),29,Color("fff0cc"),panel))
	text_at("›",Rect2(336,157,48,65),37,GOLD_LIGHT,panel)
	cancel_button=shop_button("取消",Rect2(127,299,206,61),false,cancel_exchange,panel)
	confirm_button=shop_button("确认兑换",Rect2(386,299,206,61),true,commit,panel)
	var focus_ring := surface(Color.TRANSPARENT,Color("e9bd80"),19)
	focus_ring.shadow_size=0
	focus_ring.set_expand_margin_all(3)
	for button in [cancel_button,confirm_button]:
		button.add_theme_stylebox_override("focus",focus_ring)
	confirm_button.focus_previous=confirm_button.get_path_to(cancel_button)
	confirm_button.focus_next=confirm_button.get_path_to(cancel_button)
	cancel_button.focus_previous=cancel_button.get_path_to(confirm_button)
	cancel_button.focus_next=cancel_button.get_path_to(confirm_button)
	confirmation.hide()

func gift_frame(title: String) -> Panel:
	if is_instance_valid(gift_overlay):
		stage.remove_child(gift_overlay)
		gift_overlay.queue_free()
	gift_overlay = Control.new()
	put(gift_overlay, Rect2(Vector2.ZERO, BASE), null)
	gift_overlay.mouse_filter = MOUSE_FILTER_STOP
	gift_overlay.z_index = 95
	Motion.open_panel(gift_overlay)
	var shade := ColorRect.new()
	shade.color = Color(0.04, 0.025, 0.022, 0.72)
	put(shade, Rect2(Vector2.ZERO, BASE), gift_overlay)
	var panel := plate(Rect2(476, 268, 720, 405), Color("241a16"), Color("d5a36a"), 30, gift_overlay)
	picture(preload("res://assets/shop/rework_plum_feature.svg"), Rect2(4, 4, 712, 397), panel)
	text_at(title, Rect2(80, 28, 560, 65), 40, GOLD_LIGHT, panel)
	picture(preload("res://assets/shop/rework_rule.svg"), Rect2(278, 95, 164, 15), panel)
	return panel

func open_gift() -> void:
	var panel := gift_frame("本机兑换码")
	var cloud = get_node("/root/ServerClient")
	if cloud.started:
		shop_button("在线兑换", Rect2(511,34,166,53),false,func():
			close_gift()
			cloud.panel.center("code"),panel)
	gift_entry = LineEdit.new()
	Motion.bind_field(gift_entry)
	put(gift_entry, Rect2(94, 145, 532, 68), panel)
	gift_entry.mouse_filter = MOUSE_FILTER_STOP
	gift_entry.placeholder_text = "输入兑换码"
	gift_entry.alignment = HORIZONTAL_ALIGNMENT_CENTER
	gift_entry.max_length = 64
	gift_entry.add_theme_font_override("font", font)
	gift_entry.add_theme_font_size_override("font_size", 27)
	gift_entry.add_theme_stylebox_override("normal", surface(Color("30221e"), Color("836647"), 13))
	gift_entry.add_theme_stylebox_override("focus", surface(Color("30221e"), GOLD_LIGHT, 13))
	gift_feedback = text_at("每个兑换码在本机限领一次", Rect2(65, 228, 590, 42), 20, Color("edcfab"), panel)
	var cancel := shop_button("取消", Rect2(127, 299, 206, 61), false, close_gift, panel)
	var submit := shop_button("兑换", Rect2(386, 299, 206, 61), true, submit_gift, panel)
	gift_entry.focus_next = gift_entry.get_path_to(submit)
	submit.focus_next = submit.get_path_to(cancel)
	cancel.focus_next = cancel.get_path_to(gift_entry)
	gift_entry.focus_previous = gift_entry.get_path_to(cancel)
	cancel.focus_previous = cancel.get_path_to(submit)
	submit.focus_previous = submit.get_path_to(gift_entry)
	gift_entry.text_submitted.connect(func(_value): submit_gift())
	gift_entry.grab_focus()

func submit_gift() -> void:
	if not is_instance_valid(gift_entry):
		return
	var code := gift_entry.text.strip_edges().to_lower()
	var error: String = session.Gifts.redeem(session, code)
	if not error.is_empty():
		gift_feedback.text = error
		gift_feedback.modulate = Color("ffc497")
		gift_entry.grab_focus()
		return
	gift_entry = null
	var panel := gift_frame("兑换成功")
	var reward: Dictionary = session.Gifts.REWARDS[code]
	var items := []
	if reward.diamonds > 0:
		items.append([2, reward.diamonds, "钻石"])
	if reward.cash > 0:
		items.append([1, reward.cash, "现金"])
	for i in items.size():
		var x := 238 if items.size() == 1 else 92 + i * 280
		plate(Rect2(x, 138, 244, 112), Color("293a31"), Color("ab8957"), 16, panel)
		picture(ICONS[items[i][0]], Rect2(x + 15, 158, 72, 72), panel)
		text_left(items[i][2], Rect2(x + 100, 152, 126, 35), 20, Color("dfcaa3"), panel)
		text_left("+%d" % items[i][1], Rect2(x + 98, 183, 137, 52), 34, GOLD_LIGHT, panel)
	var done := shop_button("收下", Rect2(257, 299, 206, 61), true, close_gift, panel)
	var ring := surface(Color.TRANSPARENT, Color("ebc386"), 22)
	ring.shadow_size = 0
	ring.set_expand_margin_all(2)
	done.add_theme_stylebox_override("focus", ring)
	done.focus_previous = done.get_path_to(done)
	done.focus_next = done.focus_previous
	done.grab_focus()

func close_gift() -> void:
	if is_instance_valid(gift_overlay):
		stage.remove_child(gift_overlay)
		gift_overlay.queue_free()
	gift_overlay = null
	gift_entry = null
	gift_launcher.grab_focus()

func cancel_exchange() -> void:
	pending.clear()
	confirmation.hide()

func _input(event: InputEvent) -> void:
	if is_instance_valid(gift_overlay) and event.is_action_pressed("ui_cancel"):
		close_gift()
		get_viewport().set_input_as_handled()
	elif is_instance_valid(confirmation) and confirmation.visible and event.is_action_pressed("ui_cancel"):
		cancel_exchange()
		get_viewport().set_input_as_handled()

func commit() -> void:
	if pending.is_empty():
		return
	var request := pending
	pending = {}
	confirmation.hide()
	var message: String = session.exchange_offer(request.kind, request.tier, request.revision)
	if message.is_empty():
		var currency := 0 if request.kind == "chips" else 1
		var art: Control = offer_parts[currency * 4 + int(request.tier)].art
		var origin := stage.get_global_transform().affine_inverse() * art.global_position + art.size * 0.5
		var destination := balances[currency].position + Vector2(-24, balances[currency].size.y * 0.5)
		for i in 3:
			var token := picture(ICONS[currency], Rect2(origin + Vector2(i * 19 - 34, -16), Vector2(32, 32)))
			var flight := token.create_tween()
			flight.tween_property(token, "position", destination - token.size * 0.5, 0.49).set_delay(i * 0.055).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
			flight.tween_callback(token.queue_free)
	var offer := Offers.quote(request.kind, request.tier)
	status.text = ("兑换成功：获得 %s %s" % [Formatter.number(offer.amount), offer.target_name]) if message.is_empty() else message

func navigate(index: int) -> void:
	match index:
		0: return_requested.emit()
		1: characters_requested.emit()
		2: finance_requested.emit()
		3: set_filter("")
