extends RefCounted

static func show_count(button: Button, count: int) -> void:
	var badge := button.get_node_or_null("RewardBadge") as Label
	if badge == null:
		if count <= 0:
			return
		badge = Label.new()
		badge.name = "RewardBadge"
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		var digits := FontVariation.new()
		digits.base_font = button.get_theme_font("font")
		digits.variation_embolden = 0.8
		badge.add_theme_font_override("font", digits)
		badge.add_theme_color_override("font_color", Color.WHITE)
		badge.add_theme_color_override("font_outline_color", Color("980511"))
		badge.add_theme_constant_override("outline_size", 2)
		badge.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
		button.add_child(badge)
		badge.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
		badge.offset_left = -31
		badge.offset_right = 5
		badge.offset_top = -9
		badge.offset_bottom = 27
		badge.z_index = 4
		add_halo(badge)
		var seal := TextureRect.new()
		seal.texture = enamel()
		seal.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		seal.mouse_filter = Control.MOUSE_FILTER_IGNORE
		seal.show_behind_parent = true
		badge.add_child(seal)
		seal.set_anchors_preset(Control.PRESET_CENTER)
		seal.position = badge.size * .5 - Vector2(27,27)
		seal.size = Vector2(54,54)
	if count <= 0:
		badge.hide()
		return
	if badge.visible and badge.text == str(count): return
	badge.add_theme_font_size_override("font_size", 22 if count < 10 else 17)
	badge.text = str(count)
	badge.show()
	badge.pivot_offset = badge.size * .5
	var pop := preload("res://scripts/ui_motion.gd").tween(badge, "reward_pop")
	badge.scale = Vector2.ONE * .78
	pop.tween_property(badge, "scale", Vector2.ONE * 1.12, .13)
	pop.tween_property(badge, "scale", Vector2.ONE, .16)

static var halo_texture: GradientTexture2D
static var seal_texture: GradientTexture2D

static func add_halo(badge: Label) -> void:
	if halo_texture == null:
		var ramp := Gradient.new()
		ramp.offsets = PackedFloat32Array([0, .44, .54, .71, 1])
		ramp.colors = PackedColorArray([Color("ff340000"), Color("ff340000"),
			Color("ff490fe0"), Color("ff250773"), Color("ff130000")])
		halo_texture = GradientTexture2D.new()
		halo_texture.width = 128
		halo_texture.height = 128
		halo_texture.fill = GradientTexture2D.FILL_RADIAL
		halo_texture.fill_from = Vector2(.5,.5)
		halo_texture.fill_to = Vector2(1,.5)
		halo_texture.gradient = ramp
	var glow := TextureRect.new()
	glow.name = "RewardHalo"
	glow.texture = halo_texture
	glow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	glow.show_behind_parent = true
	badge.add_child(glow)
	glow.set_anchors_preset(Control.PRESET_CENTER)
	glow.position = badge.size * .5 - Vector2(36,36)
	glow.size = Vector2(72,72)
	glow.visibility_changed.connect(sync_halo.bind(glow))
	sync_halo(glow)

static func sync_halo(glow: TextureRect) -> void:
	if glow.has_meta("breath"):
		var previous: Tween = glow.get_meta("breath")
		if previous.is_valid(): previous.kill()
		glow.remove_meta("breath")
	if not glow.is_visible_in_tree(): return
	glow.self_modulate.a = .08
	var breath := glow.create_tween().set_loops().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	glow.set_meta("breath", breath)
	breath.tween_property(glow, "self_modulate:a", .58, 1.8)
	breath.tween_property(glow, "self_modulate:a", .08, 1.8)

static func enamel() -> GradientTexture2D:
	if seal_texture == null:
		var ramp := Gradient.new()
		ramp.offsets = PackedFloat32Array([0,.34,.52,.56,.60,.64,.67,.70,.79,1])
		ramp.colors = PackedColorArray([Color("ff4035"),Color("ff151d"),Color("dc0015"),
			Color("ad0011"),Color("fff8bb"),Color("ffbb45"),Color("782006"),
			Color("ff3306aa"),Color("ff350552"),Color("ff350500")])
		seal_texture = GradientTexture2D.new()
		seal_texture.width = 128
		seal_texture.height = 128
		seal_texture.fill = GradientTexture2D.FILL_RADIAL
		seal_texture.fill_from = Vector2(.5,.5)
		seal_texture.fill_to = Vector2(1,.5)
		seal_texture.gradient = ramp
	return seal_texture

static func watch(button: Button, wallet: Node, count: Callable) -> void:
	var refresh := func(): show_count(button, int(count.call()))
	wallet.changed.connect(refresh)
	# The button owns the timer and releases the wallet connection with the screen.
	button.tree_exiting.connect(func():
		if is_instance_valid(wallet) and wallet.changed.is_connected(refresh):
			wallet.changed.disconnect(refresh))
	var clock := Timer.new()
	button.add_child(clock)
	clock.timeout.connect(refresh)
	clock.start(1.0)
	refresh.call()
