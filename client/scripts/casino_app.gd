extends Control

const Session = preload("res://scripts/blackjack_session.gd")
const Lobby = preload("res://scripts/lobby.gd")
const Finance = preload("res://scripts/finance_screen.gd")
const Table = preload("res://scripts/action_slice.gd")
const CardView = preload("res://scripts/card.gd")
const Styles = preload("res://scripts/ui_style.gd")
const Graphics = preload("res://scripts/graphics_quality.gd")
const Motion = preload("res://scripts/ui_motion.gd")
const Audio = preload("res://scripts/table_audio.gd")
const Release = preload("res://scripts/release_info.gd")
const Slots = preload("res://scripts/slots_screen.gd")
const SlotsModel = preload("res://scripts/slots_session.gd")
const PlayerScreen = preload("res://scripts/player_screen.gd")
const CharacterScreen = preload("res://scripts/character_screen.gd")
const Shop = preload("res://scripts/shop_screen.gd")
const ChipVault = preload("res://scripts/chip_vault.gd")
const Dice = preload("res://scripts/dice_screen.gd")
const DiceModel = preload("res://scripts/dice_session.gd")
const Doudizhu = preload("res://scripts/doudizhu_screen.gd")
const DoudizhuModel = preload("res://scripts/doudizhu_model.gd")
const DoudizhuMenu = preload("res://scripts/doudizhu_difficulty_screen.gd")
const DarkTable = preload("res://scripts/dark_table.gd")
const CharacterCatalog = preload("res://scripts/character_catalog.gd")
var doudizhu_model: Node
var welcome_overlay: Control
var player_guide: Control
var closing := false
var dice_model: Node
var slots_model: Node
var session: Node
var current: Control
var modal: Control
var toast: Label
var toast_timer: Timer
var test_mode := false
var capture_path := ""
var review := ""
var review_style := ""
var audio: Node
var graphics_update_queued := false
var settings_section := "display"
var profile_paused_at := 0.0
var profile_table_mode := Node.PROCESS_MODE_INHERIT
var profile_session_mode := Node.PROCESS_MODE_INHERIT
var saturation_layer: Control
var saturation_material: ShaderMaterial
var saturation_save_timer: Timer

func _fit_android_display() -> void:
	var pixels := Vector2(get_window().size)
	var safe := Rect2(DisplayServer.get_display_safe_area()).intersection(Rect2(Vector2.ZERO, pixels))
	if not safe.has_area():
		safe = Rect2(Vector2.ZERO, pixels)
	if pixels.x <= 0 or pixels.y <= 0:
		return
	var units := get_viewport_rect().size / pixels
	offset_left = safe.position.x * units.x
	offset_top = safe.position.y * units.y
	offset_right = (safe.end.x - pixels.x) * units.x
	offset_bottom = (safe.end.y - pixels.y) * units.y

func _ready() -> void:
	if OS.has_feature("android"):
		# The room covers the entire viewport, including the area outside the safe UI.
		var backdrop := CanvasLayer.new()
		backdrop.layer = -100
		add_child(backdrop)
		var room := TextureRect.new()
		room.texture = preload("res://assets/ui/cinematic_title_room_v1.png")
		room.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		room.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		room.modulate = Color(0.52, 0.46, 0.41)
		room.mouse_filter = Control.MOUSE_FILTER_IGNORE
		backdrop.add_child(room)
		room.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		get_viewport().size_changed.connect(_fit_android_display)
		_fit_android_display()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture="):
			capture_path = arg.trim_prefix("--capture=")
		elif arg.begins_with("--style="):
			review_style = arg.trim_prefix("--style=")
		elif arg.begins_with("--review="):
			review = arg.trim_prefix("--review=")
	if review != "":
		test_mode = true
		if DisplayServer.get_name()=="headless":
			get_window().mode=Window.MODE_WINDOWED
			get_window().size=Vector2i(1672,941)
		get_window().always_on_top = false
		get_window().unfocusable = true
		get_viewport().gui_disable_input = true
	elif get_window().unfocusable and DisplayServer.get_name() != "headless":
		# Startup itself is non-activating; only a normal, user-facing launch
		# restores focus. Review windows never activate, even before _ready.
		get_window().unfocusable = false
		if get_window().mode == Window.MODE_MINIMIZED:
			get_window().mode = Window.MODE_WINDOWED
		get_window().grab_focus.call_deferred()
	session = Session.new()
	session.persistence = not test_mode
	if review.begins_with("doudizhu-"):
		session.cash_balance=12000
	session.name = "BlackjackSession"
	var online := not test_mode and (DisplayServer.get_name() != "headless" or bool(get_node("/root/ServerClient").cloud_only))
	if online:
		# 仅计算原会话索引路径，禁止从旧目录复制或恢复本地进度。
		session.set_meta(&"account_storage_prepared",true)
		session.add_to_group("card_theme_wallet")
		if not OS.has_feature("editor"):
			var directory:String = "user://save" if OS.has_feature("android") else session.SavePaths.install_root(OS.get_executable_path()).path_join("save")
			session.storage_path = directory.path_join(session.SavePaths.LIVE_FILE)
		get_node("/root/ServerClient").require_cloud()
		get_node("/root/ServerClient").prepare_account(session)
	add_child(session)
	if not test_mode:
		apply_display_mode(session.display_mode)
	session.changed.connect(refresh_ledger)
	Styles.select(review_style if test_mode and review_style != "" else session.ui_style)
	session.feedback.connect(show_notice)
	session.achievements_earned.connect(queue_achievement_notices)
	session.currency_rewarded.connect(queue_currency_reward)
	session.items_acquired.connect(show_acquired_items)
	if session.save_blocked:
		show_notice.call_deferred("存档无法读取，原档已保留。可在设置中读取手动档。")
	audio = Audio.new()
	session.dealer_voice.connect(audio.play_blackjack_voice)
	audio.blackjack_caption.connect(show_blackjack_caption)
	add_child(audio)
	session.double_applied.connect(func(is_super: bool): audio.play("super_double_voice" if is_super else "double_voice"))
	var theme := Theme.new()
	theme.default_font = preload("res://assets/club_ui_font.tres")
	Styles.apply_button_theme(theme)
	self.theme = theme
	slots_model = SlotsModel.new()
	slots_model.wallet = session
	add_child(slots_model)
	dice_model = DiceModel.new()
	dice_model.wallet = session
	add_child(dice_model)
	dice_model.feedback.connect(show_notice)
	doudizhu_model = DoudizhuModel.new()
	doudizhu_model.wallet = session
	add_child(doudizhu_model)
	doudizhu_model.feedback.connect(show_notice)
	doudizhu_model.doubling_selected.connect(func(seat: int,factor: int):
		audio.play_doudizhu_double(factor,"男声" if seat==1 else "女声"))
	# 同一进程中已完成开场的玩家，云档重载直接回到大厅。
	var resume_cloud := bool(get_tree().get_meta(&"cloud_resume_lobby", false))
	if resume_cloud:
		get_tree().remove_meta(&"cloud_resume_lobby")
	if not test_mode and not session.save_blocked and not resume_cloud:
		show_welcome()
		if DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
	show_lobby()
	if not test_mode or review.begins_with("tutorial-"):
		player_guide = preload("res://scripts/player_guide.gd").new()
		player_guide.name = "PlayerGuide"
		player_guide.app = self
		add_child(player_guide)
	get_tree().auto_accept_quit = false
	if test_mode and review == "lobby":
		var layer := CanvasLayer.new()
		layer.layer = 114
		add_child(layer)
		var bars := preload("res://scripts/network_meter.gd").Bars.new()
		layer.add_child(bars)
		bars.level = 4
	if online and not session.save_blocked:
		get_node("/root/ServerClient").attach(self, session)
	if not test_mode and not doudizhu_model.can_leave():
		show_doudizhu.call_deferred()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and session != null:
		request_shutdown()

func request_shutdown() -> void:
	if closing:
		return
	var cloud = get_node_or_null("/root/ServerClient")
	if not test_mode and cloud != null and cloud.cloud_only and cloud.started and not cloud.bootstrap:
		if cloud.draining or cloud.claiming or cloud.busy:
			show_notice("云端正在同步，请稍后退出")
			return
		cloud.draining = true
		cloud.meter.refresh()
		if slots_model != null:
			slots_model.finish()
		session.leave_table()
		var synced:bool = await cloud.flush_cloud()
		cloud.draining = false
		if not synced:
			show_notice("进度尚未同步，已取消退出")
			return
		closing = true
		await stop_audio_and_quit()
		return
	closing = true
	if slots_model != null:
		slots_model.finish()
	session.leave_table()
	await stop_audio_and_quit()

func stop_audio_and_quit(code: int = 0) -> void:
	if audio != null:
		var playback: Array[WeakRef] = []
		for player in audio.music_players:
			if player.has_stream_playback():
				playback.append(weakref(player.get_stream_playback()))
		audio.active = false
		audio.stop_all()
		# Mixer release is asynchronous. Wait for the playback, not the cached stream.
		var deadline := Time.get_ticks_msec() + 1200
		await get_tree().create_timer(0.25, true, false, true).timeout
		while Time.get_ticks_msec() < deadline and playback.any(func(ref): return ref.get_ref() != null):
			await get_tree().process_frame
	get_tree().quit(code)

func _unhandled_key_input(event: InputEvent) -> void:
	if not test_mode and has_node("/root/ServerClient"):
		var cloud = get_node("/root/ServerClient")
		if cloud.started and cloud.panel.mode != "":
			if event.is_action_pressed("ui_cancel"):
				cloud.panel.back()
			get_viewport().set_input_as_handled()
			return
	if is_instance_valid(welcome_overlay):
		if event.is_action_pressed("ui_cancel"):
			welcome_overlay.finish_intro()
			get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("ui_cancel"):
		if modal != null:
			dismiss_modal()
		elif current is Slots:
			if current.paytable != null:
				current.close_paytable()
			elif not slots_model.spinning:
				audio.play("back_home")
				return_to_lobby()
		elif current is Table:
			audio.play("back_home")
			return_to_lobby()
		elif current is Dice:
			if dice_model.phase not in ["revealing", "settling"]:
				audio.play("back_home")
				return_to_lobby()
		elif current is ChipVault or current is Shop:
			return_to_lobby()
		elif current is Doudizhu or current is DarkTable:
			current.leave()
		elif current is DoudizhuMenu:
			return_to_lobby()
		get_viewport().set_input_as_handled()

func navigation_index(page: Control) -> int:
	if page is Lobby: return 0
	if page is CharacterScreen: return 1
	if page is Finance: return 2
	if page is Shop: return 3
	return -1

# Animate only the content, keeping the navigation, currency and backdrop fixed.
func enter_content(previous: int) -> void:
	var index := navigation_index(current)
	if previous < 0 or index < 0 or index == previous: return
	var direction := signi(index - previous)
	var shift := Vector2(10 * direction, 0)
	if current is Lobby:
		for i in 6: current.stage.get_node("GameEntry%d" % i).enter_from(direction)
	elif current is CharacterScreen:
		for key in ["CharacterCollection","CollectionFiligree","CharacterScroll","CollectionCount"]:
			Motion.arrive(current.stage.get_node(key), shift)
	elif current is Finance:
		Motion.arrive(current.pages[0], shift)
	elif current is Shop:
		Motion.arrive(current.section_title, shift)
		Motion.arrive(current.section_hint, shift)

func replace_screen(screen: Control) -> void:
	var last_tab := navigation_index(current)
	if is_instance_valid(player_guide):
		if screen is DoudizhuMenu:
			player_guide.event(1)
		elif current is DoudizhuMenu and not (screen is Lobby or screen is Shop):
			player_guide.event(2)
	close_modal()
	if toast_timer != null:
		toast_timer.stop()
	toast = null
	if current != null:
		current.hide()
		remove_child(current)
		current.queue_free()
	current = screen
	current.session = session
	current.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(current)
	enter_content(last_tab)
	# GUI hit testing follows sibling order, regardless of the opening's z-index.
	if is_instance_valid(welcome_overlay):
		move_child(current, welcome_overlay.get_index())
	if is_instance_valid(player_guide) and current.get_index() > player_guide.get_index():
		move_child(current, player_guide.get_index())
	current.finance_requested.connect(show_finance)
	current.settings_requested.connect(open_settings)
	current.activity_requested.connect(open_activities)
	current.tasks_requested.connect(open_daily_tasks)
	if not (current is ChipVault or current is Shop or current is CharacterScreen or current is Finance) and current.find_child("OpenTasks", true, false) == null:
		preload("res://scripts/game_header.gd").task_button(current, Rect2(1307, 22, 132, 64))
	current.currency_exchange_requested.connect(open_currency_exchange)
	current.notice_requested.connect(show_notice)
	if current is Lobby or current is ChipVault or current is CharacterScreen or current is Finance:
		current.shop_requested.connect(show_shop)
	if current is Lobby:
		current.play_requested.connect(open_table_tiers.bind("blackjack"))
		current.slots_requested.connect(open_table_tiers.bind("slots"))
		current.dice_requested.connect(open_table_tiers.bind("dice"))
		current.doudizhu_requested.connect(show_doudizhu_menu)
		current.profile_requested.connect(show_player)
		current.vault_requested.connect(show_chip_vault)
		current.characters_requested.connect(show_characters)
		current.identity_requested.connect(open_identity_center)
	elif current is Table:
		current.return_requested.connect(return_to_lobby)
		current.profile_requested.connect(open_table_profile)
		current.ledger_requested.connect(open_ledger)
		current.double_confirmation_requested.connect(open_short_double)
	elif current is Slots:
		current.return_requested.connect(return_to_lobby)
	elif current is Dice:
		current.return_requested.connect(func():
			if dice_model.phase in ["revealing", "settling"]:
				show_notice("请等待本局结算完成")
			else: return_to_lobby())
		current.profile_requested.connect(open_table_profile)
		current.ledger_requested.connect(open_dice_ledger)
	elif current is Doudizhu:
		current.return_requested.connect(return_to_lobby)
		current.counter_requested.connect(open_counter_shop)
	elif current is DarkTable:
		current.leave_requested.connect(func():
			show_doudizhu_menu()
			if current is DoudizhuMenu:current.select_mode(3))
	elif current is DoudizhuMenu:
		current.return_requested.connect(return_to_lobby)
		if current.game=="doudizhu":
			current.difficulty_requested.connect(enter_doudizhu)
		else:
			current.difficulty_requested.connect(enter_casino_tier.bind(current.game))
		current.characters_requested.connect(show_characters)
		current.shop_requested.connect(show_shop)
	elif current is ChipVault:
		current.return_requested.connect(return_to_lobby)
		current.characters_requested.connect(show_characters)
	elif current is CharacterScreen or current is Shop or current is Finance:
		current.return_requested.connect(return_to_lobby)
		if current is Shop or current is Finance:
			current.characters_requested.connect(show_characters)
	create_toast()
	queue_graphics_update()
	if audio != null:
		audio.set_enabled(current is Table or current is Slots or current is ChipVault or current is Dice or current is Doudizhu or current is DoudizhuMenu or current is DarkTable, session.muted)
		if current is DoudizhuMenu:
			audio.set_doudizhu_music("menu")
		elif current is DarkTable:
			audio.set_doudizhu_music("table",DarkTable.Names[current.tier])
		elif current is Doudizhu:
			audio.set_doudizhu_music("table",doudizhu_model.ai_difficulty)
		else:
			audio.set_doudizhu_music("")

func open_daily_tasks() -> void:
	if is_instance_valid(player_guide): player_guide.event(4)
	close_modal()
	var tasks := preload("res://scripts/daily_tasks_overlay.gd").new()
	tasks.wallet = session
	tasks.close_requested.connect(dismiss_modal)
	current.place(tasks, "DailyTasks", Rect2(0, 0, 1, 1))
	tasks.z_index = 200
	tasks.mouse_filter = Control.MOUSE_FILTER_STOP
	modal = tasks
	Motion.open_panel(modal)

func open_activities() -> void:
	if is_instance_valid(player_guide): player_guide.event(5)
	close_modal()
	var activities := preload("res://scripts/activity_overlay.gd").new()
	activities.station_requested.connect(open_activity_station)
	activities.wallet = session
	activities.close_requested.connect(dismiss_modal)
	current.place(activities, "Activities", Rect2(0, 0, 1, 1))
	activities.z_index = 200
	if not test_mode and has_node("/root/ServerClient"):
		get_node("/root/ServerClient").add_entry(activities)
	activities.mouse_filter = Control.MOUSE_FILTER_STOP
	modal = activities
	Motion.open_panel(modal)

var return_activity_index := -1

func open_activity_station(game: String, activity: int) -> void:
	return_activity_index = activity
	close_modal()
	if game == "doudizhu":
		show_doudizhu_menu()
	else:
		open_table_tiers(game)

func reopen_station_activity() -> void:
	if return_activity_index < 0 or not current is Lobby:
		return
	var index := return_activity_index
	return_activity_index = -1
	open_activities()
	modal.select_activity(index)

func open_currency_exchange(kind: String) -> void:
	if current is Lobby:
		show_shop()
		current.set_filter(kind)
		return
	var tier := 0
	if current is Table:
		tier = session.table_tier
	elif current is Dice:
		tier = dice_model.table_tier
	elif current is Slots:
		tier = slots_model.table_tier
	elif current is Doudizhu:
		tier = DoudizhuMenu.TIERS.find(doudizhu_model.deal_difficulty)
	else:
		return
	close_modal()
	var popup := preload("res://scripts/quick_exchange.gd").new()
	popup.wallet = session
	popup.kind = kind
	popup.table_tier = maxi(0, tier)
	popup.close_requested.connect(dismiss_modal)
	current.place(popup, "QuickExchange", Rect2(0, 0, 1, 1))
	popup.z_index = 200
	popup.mouse_filter = Control.MOUSE_FILTER_STOP
	modal = popup
	Motion.open_panel(modal)

func open_counter_shop() -> void:
	if not current is Doudizhu or is_instance_valid(modal): return
	var popup := preload("res://scripts/counter_shop.gd").new()
	popup.wallet = session
	popup.close_requested.connect(dismiss_modal)
	popup.purchased.connect(func(days: int):
		dismiss_modal()
		current.counter_preferred_open = true
		current.refresh_balance()
		current.update_counter()
		show_notice("记牌器已生效 · 增加 %d 天" % days))
	doudizhu_model.paused = true
	current.place(popup,"CounterShop",Rect2(0,0,1,1))
	popup.z_index = 200
	popup.mouse_filter = Control.MOUSE_FILTER_STOP
	modal = popup
	Motion.open_panel(modal)

func show_shop() -> void:
	if is_instance_valid(player_guide): player_guide.event(6)
	replace_screen(Shop.new())

func show_finance() -> void:
	if current is Finance:
		current.open_section(0)
		return
	if current is Table:
		session.leave_table()
	replace_screen(Finance.new())

func show_chip_vault() -> void:
	replace_screen(ChipVault.new())

func show_player() -> void:
	open_profile(false)

func show_characters() -> void:
	replace_screen(CharacterScreen.new())

func open_table_profile() -> void:
	if not (current is Table or current is Dice):
		return
	open_profile(true)

func open_profile(at_table: bool) -> void:
	close_modal()
	profile_paused_at = Time.get_unix_time_from_system()
	profile_table_mode = current.process_mode
	profile_session_mode = session.process_mode
	current.process_mode = Node.PROCESS_MODE_DISABLED
	session.process_mode = Node.PROCESS_MODE_DISABLED
	var view := PlayerScreen.new()
	view.session = session
	view.return_caption = "返回牌桌" if at_table else "返回大厅"
	view.name = "TablePlayerDetails"
	view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	view.z_index = 200
	modal = view
	add_child(view)
	Motion.open_panel(view)
	view.return_requested.connect(dismiss_modal)
	view.notice_requested.connect(func(message: String):
		show_notice(message)
		if is_instance_valid(toast): toast.reparent(view.stage, true)
	)

func resume_profile_table() -> void:
	if profile_paused_at <= 0:
		return
	var elapsed := Time.get_unix_time_from_system() - profile_paused_at
	if session.next_at > 0:
		session.next_at += elapsed
	session.now = Time.get_unix_time_from_system()
	session.last_frame_usec = Time.get_ticks_usec()
	session.process_mode = profile_session_mode
	if is_instance_valid(current):
		if is_instance_valid(toast) and toast.get_parent() != current.stage:
			toast.reparent(current.stage, true)
		current.process_mode = profile_table_mode
	profile_paused_at = 0.0

func show_slots() -> void:
	session.leave_table()
	var screen := Slots.new()
	screen.model = slots_model
	replace_screen(screen)

func show_welcome() -> void:
	if is_instance_valid(welcome_overlay): return
	var paused_nodes := [session,slots_model,dice_model,doudizhu_model]
	var previous_modes: Array = []
	for node in paused_nodes:
		previous_modes.append(node.process_mode)
		node.process_mode = Node.PROCESS_MODE_DISABLED
	welcome_overlay = preload("res://scripts/cinematic_title.gd").new()
	welcome_overlay.name = "WelcomePresentation"
	welcome_overlay.session = session
	welcome_overlay.review_mode = test_mode
	welcome_overlay.z_index = 900
	welcome_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	welcome_overlay.completed.connect(func():
		if not is_instance_valid(welcome_overlay): return
		var outgoing := welcome_overlay
		welcome_overlay = null
		for index in paused_nodes.size():
			paused_nodes[index].process_mode = previous_modes[index]
		var fade := Motion.tween(outgoing,"welcome_exit")
		fade.tween_property(outgoing,"modulate:a",0.0,.32)
		fade.tween_callback(outgoing.queue_free))
	add_child(welcome_overlay)

func open_identity_center() -> void:
	if is_instance_valid(player_guide): player_guide.event(7)
	if current.has_node("IdentityCenter"):
		return
	close_modal()
	var center := preload("res://scripts/identity_center.gd").new()
	center.name = "IdentityCenter"
	center.configure(session, theme.default_font)
	center.finance_requested.connect(show_finance)
	current.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	Motion.open_panel(center)

func open_player_help() -> void:
	close_modal()
	if is_instance_valid(player_guide):
		player_guide.open_help()

func show_lobby() -> void:
	replace_screen(Lobby.new())

func show_dice() -> void:
	if not dice_model.recovery_result and dice_model.phase not in ["revealing", "settling"]:
		dice_model.new_round()
		dice_model.clear_ledger()
	dice_model.recovery_result = false
	var screen := Dice.new()
	screen.model = dice_model
	replace_screen(screen)

func show_doudizhu() -> void:
	var screen := Doudizhu.new()
	screen.model = doudizhu_model
	replace_screen(screen)

func open_table_tiers(game: String) -> void:
	if game=="blackjack" and (session.phase in ["dealing","acting","npc-acting","dealer","revealing","collecting"] or has_unviewed_result()):
		show_table()
		return
	if game=="dice" and dice_model.phase in ["revealing","settling"]:
		show_dice()
		return
	var menu:=DoudizhuMenu.new()
	menu.game=game
	replace_screen(menu)

func has_unviewed_result() -> bool:
	return not session.pending_result.is_empty() and not session.pending_result.get("viewed",true)

func table_entry_minimum(game: String, tier: int) -> int:
	if game != "doudizhu":
		return preload("res://scripts/table_tiers.gd").minimum(game, tier)
	var rules = preload("res://scripts/doudizhu_config.gd")
	if tier == 0:
		return rules.RECOVERY_MINIMUM
	var stake: int = rules.STAKES[DoudizhuMenu.TIERS[tier]]
	# One base-stake loss as a farmer is enough to enter the uncapped table.
	return stake if tier == DoudizhuMenu.TIERS.size() - 1 else 2 * stake * rules.MULTIPLIER_CAP

func check_table_entry(game: String, tier: int) -> bool:
	if tier < 0 or tier > int(session.identity_profile.current):
		show_notice("请先在大厅完成对应身份认证")
		return false
	var cash := game == "doudizhu"
	var balance: int = session.cash_balance if cash else session.balance
	var minimum := table_entry_minimum(game, tier)
	if balance >= minimum:
		return true

	var currency := "现金" if cash else "筹码"
	var kind := "cash" if cash else "chips"
	var tier_name: String = DoudizhuMenu.TIERS[tier]
	var fallback := tier > 0 and balance >= table_entry_minimum(game, tier - 1)
	var aid_available: bool = session.cash_recovery_status().available if cash else session.chip_recovery_available()
	close_modal()
	modal = Control.new()
	current.place(modal, "TableEntryShortfall", Rect2(0, 0, 1, 1))
	Motion.open_panel(modal)
	modal.z_index = 200
	modal.mouse_filter = Control.MOUSE_FILTER_STOP
	var shade := ColorRect.new()
	shade.color = Color(0.04, 0.025, 0.022, 0.70)
	current.place(shade, "ModalShade", Rect2(0, 0, 1, 1), modal)
	var frame: Panel = current.panel(Rect2(0.246, 0.30, 0.508, 0.39), 28, Color("241a16"))
	frame.reparent(modal, false)
	var skin := StyleBoxFlat.new()
	skin.bg_color = Color("241a16")
	skin.border_color = Color("d5a36a")
	skin.set_border_width_all(2)
	skin.set_corner_radius_all(28)
	skin.shadow_color = Color(0, 0, 0, 0.55)
	skin.shadow_size = 16
	frame.add_theme_stylebox_override("panel", skin)
	var fabric := TextureRect.new()
	fabric.texture = preload("res://assets/shop/rework_plum_feature.svg")
	fabric.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	current.place(fabric, "EntryDialogFabric", Rect2(0.252, 0.307, 0.496, 0.376), modal)
	var heading: Label = current.label(currency + "不足", Rect2(0.37, 0.332, 0.26, 0.062), 37, Color("ffe1a5"))
	heading.reparent(modal, false)
	current.currency_icon(kind, "EntryCurrency", Rect2(0.414, 0.341, 0.035, 0.044), modal)
	var summary: Label = current.label("%s桌需 %s %s，当前余额 %s" % [tier_name, str(minimum), currency, str(balance)],
		Rect2(0.269, 0.414, 0.462, 0.047), 25, Color("f8deb8"))
	summary.reparent(modal, false)
	var prompt: Label = current.label("可前往金融查看补助，或在商城兑换。" if aid_available else "是否前往商城兑换？", Rect2(0.29, 0.471, 0.42, 0.042), 23, Color("e0b990"))
	prompt.reparent(modal, false)
	if fallback:
		var lower: String = DoudizhuMenu.TIERS[tier - 1]
		current.small_button("您的余额可以进入「%s」" % lower, Rect2(0.270, 0.569, 0.235, 0.063), func():
			close_modal()
			if cash:
				enter_doudizhu(lower)
			else:
				enter_casino_tier(lower, game)
		, modal).name = "EnterLowerTier"
	elif aid_available:
		current.small_button("前往金融", Rect2(0.286, 0.569, 0.210, 0.063), show_finance, modal).name = "OpenFinanceAid"
	var three_actions := fallback or aid_available
	var shop: Button = current.small_button("商城", Rect2(0.516 if three_actions else 0.365, 0.569, 0.104, 0.063), func():
		close_modal()
		show_shop()
		current.set_filter(kind)
	, modal)
	shop.name = "OpenExchangeShop"
	for state in ["normal", "hover", "pressed", "focus"]:
		var button_skin := StyleBoxTexture.new()
		button_skin.texture = preload("res://assets/shop/rework_category_gold.svg")
		for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
			button_skin.set_texture_margin(side, 18)
			button_skin.set_content_margin(side, 0)
		button_skin.modulate_color = Color(1.12, 1.09, 1.0) if state in ["hover", "focus"] else Color.WHITE
		shop.add_theme_stylebox_override(state, button_skin)
	shop.add_theme_color_override("font_color", Color("392012"))
	shop.add_theme_color_override("font_hover_color", Color("392012"))
	shop.add_theme_color_override("font_pressed_color", Color("392012"))
	shop.add_theme_color_override("font_focus_color", Color("392012"))
	current.small_button("取消", Rect2(0.628 if three_actions else 0.485, 0.569, 0.104, 0.063), close_modal, modal).name = "CancelTableEntry"
	if audio != null:
		audio.play("unavailable")
	return false

func enter_casino_tier(tier_name: String,game: String) -> void:
	var tier:=DoudizhuMenu.TIERS.find(tier_name)
	if tier < 0 or not check_table_entry(game, tier): return
	match game:
		"blackjack":
			if not session.select_table_tier(tier): return
			show_table()
		"dice":
			dice_model.table_tier=tier
			show_dice()
		"slots":
			slots_model.table_tier=tier
			slots_model.bet=slots_model.bets()[0]
			show_slots()

func show_doudizhu_menu() -> void:
	if not doudizhu_model.can_leave():
		show_doudizhu()
		return
	replace_screen(DoudizhuMenu.new())

func enter_doudizhu(tier: String) -> void:
	if tier not in DoudizhuMenu.TIERS:
		return
	if doudizhu_model.busy:
		show_notice("正在恢复牌局，请稍候")
		return
	if current is DoudizhuMenu and current.selected_mode==3:
		var level:int=DoudizhuMenu.TIERS.find(tier)
		if level>int(session.identity_profile.current):return
		if session.cash_balance<DarkTable.Match.MINIMUM[level]:
			show_notice("暗牌%s场需要 %d 现金"%[tier,DarkTable.Match.MINIMUM[level]])
			return
		if doudizhu_model.has_round() and not doudizhu_model.discard_round():return
		var dark:=DarkTable.new()
		dark.tier=level
		replace_screen(dark)
		return
	if not check_table_entry("doudizhu", DoudizhuMenu.TIERS.find(tier)):
		return
	if not doudizhu_model.configure_difficulty(tier,tier,current.selected_mode if current is DoudizhuMenu else 0):
		show_notice("请先完成当前牌局")
		return
	if doudizhu_model.has_round() and not doudizhu_model.discard_round(): return
	show_doudizhu()

func open_dice_ledger() -> void:
	create_modal("猜大小 · 本次入座流水", true)
	var net: int = dice_model.seat_net
	var summary: Label = current.label("累计盈亏 %s%s 筹码  ·  已结算 %d 局" % ["+" if net > 0 else "", net, dice_model.ledger.size()], Rect2(0.265, 0.245, 0.47, 0.045), 23)
	summary.reparent(modal, false)
	var rows := build_ledger_rows()
	for i in range(dice_model.ledger.size() - 1, -1, -1):
		var entry: Dictionary = dice_model.ledger[i]
		var amount := int(entry.net)
		var outcome := "赢" if amount > 0 else ("输" if amount < 0 else "和")
		var row := ledger_row([local_ledger_time(entry.at), "第%d局" % (i + 1), str(int(entry.stake)), ("+" if amount > 0 else "") + str(amount), outcome])
		add_ledger_row(rows, row, amount)
	if dice_model.ledger.is_empty():
		add_empty_ledger(rows)

static func local_ledger_time(timestamp: float) -> String:
	var zone_seconds := int(Time.get_time_zone_from_system().bias) * 60
	return Time.get_datetime_string_from_unix_time(int(timestamp) + zone_seconds).replace("T", " ")

func show_blackjack_caption(line: String, duration: float) -> void:
	if current is Table:
		current.show_dealer_voice(line, duration)
	elif current is Lobby and line == Audio.BLACKJACK_LINES.farewell:
		show_notice(line)

var blackjack_welcomed := false

func show_table(_skip_entry: bool = false) -> void:
	var entering: bool = not session.at_table
	if not test_mode:
		session.enter_table()
	replace_screen(Table.new())
	if entering and not test_mode:
		audio.play_blackjack_voice("welcome_back" if blackjack_welcomed else "welcome")
		blackjack_welcomed = true
	review_pending_result()

func return_to_lobby() -> void:
	var leaving_blackjack: bool = current is Table and session.at_table
	if is_instance_valid(current) and current is Doudizhu:
		if not doudizhu_model.discard_round(): return
	session.leave_table()
	show_lobby()
	reopen_station_activity()
	if leaving_blackjack:
		audio.play_blackjack_voice("farewell")

var achievement_notices: Array = []
var achievement_notice_running := false
var achievement_sound: AudioStream
var achievement_audio_checked := false

func queue_achievement_notices(entries: Array) -> void:
	achievement_notices.append_array(entries)
	if not achievement_notice_running:
		show_achievement_notices.call_deferred()

func show_achievement_notices() -> void:
	if achievement_notice_running:
		return
	achievement_notice_running = true
	var layer := CanvasLayer.new()
	layer.layer = 25
	add_child(layer)
	while not achievement_notices.is_empty():
		var entry: Dictionary = achievement_notices.pop_front()
		var viewport_size := get_viewport_rect().size
		var panel := Panel.new()
		panel.size = Vector2(370, 100)
		var anchor := viewport_size - panel.size - Vector2(30, 29)
		panel.position = anchor + Vector2(52, 0)
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var style := StyleBoxFlat.new()
		style.bg_color = Color("112c26")
		style.border_color = Color("cfaa63")
		style.set_border_width_all(2)
		style.set_corner_radius_all(12)
		style.shadow_color = Color(0, 0, 0, 0.48)
		style.shadow_size = 8
		panel.add_theme_stylebox_override("panel", style)
		layer.add_child(panel)
		var words := Label.new()
		words.position = Vector2(20, 12)
		words.size = Vector2(328, 76)
		words.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		words.add_theme_font_override("font", theme.default_font)
		words.add_theme_font_size_override("font_size", 22)
		words.modulate = Color("ffe4ac")
		words.text = "成就解锁  ·  " + str(entry.name)
		if entry.amount > 0:
			words.text += "\n+%s %s" % [entry.amount, "现金" if entry.currency == "cash" else "筹码"]
		panel.add_child(words)
		panel.modulate.a = 0
		var appear := create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		appear.tween_property(panel, "position", anchor, 0.25)
		appear.tween_property(panel, "modulate:a", 1.0, 0.25)
		play_achievement_sound()
		await get_tree().create_timer(1.0).timeout
		if entry.amount > 0:
			fly_currency_reward(layer, panel.position + Vector2(326, 63), entry.currency, int(entry.amount))
		await get_tree().create_timer(1.4).timeout
		var leave := create_tween()
		leave.tween_property(panel, "modulate:a", 0.0, 0.25)
		await leave.finished
		panel.queue_free()
	layer.queue_free()
	achievement_notice_running = false

func queue_currency_reward(currency: String, amount: int) -> void:
	if amount <= 0:
		return
	var source := get_viewport().gui_get_focus_owner()
	var origin := source.get_global_rect().get_center() if is_instance_valid(source) else get_local_mouse_position()
	show_currency_reward.call_deferred(currency, amount, origin)

func show_currency_reward(currency: String, amount: int, origin: Vector2) -> void:
	var layer := CanvasLayer.new()
	layer.layer = 25
	add_child(layer)
	fly_currency_reward(layer, origin, currency, amount)
	await get_tree().create_timer(1.25).timeout
	layer.queue_free()

func fly_currency_reward(layer: CanvasLayer, origin: Vector2, currency: String, amount: int) -> void:
	var names: Array = {
		"cash": ["LobbyCashBalance", "ShopCashBalance", "CashBalance", "CashCapsule", "DoudizhuCurrencyExchange"],
		"chips": ["LobbyChipBalance", "ShopChipBalance", "ChipBalance", "ChipCapsule", "SlotsBalance"],
		"diamonds": ["LobbyDiamondBalance", "ShopDiamondBalance"]
	}.get(currency, [])
	var surface := modal if is_instance_valid(modal) else current
	var target: Control
	for id in names:
		var candidate := surface.find_child(id, true, false) as Control if is_instance_valid(surface) else null
		if candidate != null and candidate.is_visible_in_tree():
			target = candidate
			break
	var temporary_balance := target == null
	if temporary_balance:
		var totals := {"cash":session.cash_balance, "chips":session.balance, "diamonds":session.diamond_balance}
		var labels := {"cash":"现金", "chips":"筹码", "diamonds":"钻石"}
		var wallet := Label.new()
		wallet.name = "RewardWallet_" + currency
		wallet.mouse_filter = Control.MOUSE_FILTER_IGNORE
		wallet.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		wallet.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		wallet.add_theme_font_override("font", theme.default_font)
		wallet.add_theme_font_size_override("font_size", 18)
		wallet.add_theme_color_override("font_color", Color("ffe4ac"))
		var skin := StyleBoxFlat.new()
		skin.bg_color = Color("142e26")
		skin.border_color = Color("cda968")
		skin.set_border_width_all(1)
		skin.set_corner_radius_all(9)
		skin.content_margin_left = 10
		skin.content_margin_right = 10
		wallet.add_theme_stylebox_override("normal", skin)
		wallet.text = "%s  %s   +%s" % [labels[currency], PlayerScreen.number(totals[currency]), PlayerScreen.number(amount)]
		layer.add_child(wallet)
		wallet.size = Vector2(maxf(218, wallet.get_combined_minimum_size().x), 40)
		wallet.position = Vector2(get_viewport_rect().size.x - wallet.size.x - 28, 99 + 46 * ["cash", "chips", "diamonds"].find(currency))
		target = wallet
	var icon := TextureRect.new()
	icon.texture = load("res://assets/ui/currency_" + ("diamond" if currency == "diamonds" else currency) + "_v2.png")
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.size = Vector2(48, 48)
	icon.position = origin - icon.size * 0.5
	layer.add_child(icon)
	icon.pivot_offset = icon.size * .5
	var start := icon.position
	var flight := icon.create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	var destination: WeakRef = weakref(target)
	flight.tween_method(func(progress: float):
		var balance_control := destination.get_ref() as Control
		if balance_control == null or not balance_control.is_visible_in_tree():
			icon.modulate.a = 0
			return
		var end := balance_control.get_global_rect().get_center() - icon.size * 0.5
		icon.position = start.lerp(end, progress) - Vector2(0, sin(progress * PI) * 76)
		icon.scale = Vector2.ONE * (1.0 + .12 * sin(progress * PI) - .38 * smoothstep(.60, 1.0, progress))
		icon.modulate.a = minf(1.0, (1.0 - progress) * 7.0)
	, 0.0, 1.0, 0.65)
	flight.tween_callback(icon.queue_free)
	if temporary_balance:
		var linger := target.create_tween()
		linger.tween_interval(0.95)
		linger.tween_property(target, "modulate:a", 0.0, 0.24)
		linger.tween_callback(target.queue_free)

func play_achievement_sound() -> void:
	if session.muted:
		return
	audio.play("back_home")

func create_toast() -> void:
	toast = current.label("", Rect2(0.30,0.18,0.40,0.052) if current is Slots else Rect2(0.07, 0.660, 0.255, 0.048), 23)
	if current is Doudizhu:
		toast.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
		toast.position = Vector2(450,590)
		toast.size = Vector2(850,44)
	toast.pivot_offset = toast.size * 0.5
	toast.scale = Vector2.ONE * current.UI_SCALE
	toast.name = "FeedbackToast"
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.035, 0.06, 0.035, 0.95)
	style.border_color = Color("d9b66b")
	style.set_border_width_all(1)
	style.set_corner_radius_all(18)
	toast.add_theme_stylebox_override("normal", style)
	toast.visible = false
	if toast_timer == null:
		toast_timer = Timer.new()
		toast_timer.one_shot = true
		toast_timer.timeout.connect(func():
			if is_instance_valid(toast): toast.visible = false)
		add_child(toast_timer)

func show_notice(message: String) -> void:
	if not is_instance_valid(toast):
		return
	toast.text = message
	if audio != null:
		audio.play("unavailable" if "暂未开放" in message or "不足" in message or "最低" in message else "ui")
	toast.visible = true
	toast.move_to_front()
	Motion.enter(toast)
	toast_timer.start(2.0)

func show_acquired_items(entries: Array) -> void:
	if not is_instance_valid(current) or entries.is_empty():
		return
	create_modal("获得物品")
	modal.name = "ItemsAcquired"
	var frame := StyleBoxTexture.new()
	frame.texture = preload("res://assets/ui/club_reward_frame.svg")
	for side in [SIDE_LEFT, SIDE_RIGHT, SIDE_TOP, SIDE_BOTTOM]:
		frame.set_texture_margin(side, 25)
	for child in modal.get_children():
		if child is Panel:
			child.add_theme_stylebox_override("panel", frame)
			break
	var goods_w := 0.105
	var gap := 0.009
	var left := (1.0 - goods_w * entries.size() - gap * (entries.size() - 1)) * 0.5
	for i in entries.size():
		var entry: Dictionary = entries[i]
		var x := left + i * (goods_w + gap)
		var tile: Panel = current.panel(Rect2(x, .38, goods_w, .245), 14, Color("34291e"))
		tile.reparent(modal, false)
		var art := TextureRect.new()
		art.texture = entry.icon if entry.icon is Texture2D else load(entry.icon) as Texture2D
		art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		current.place(art, "AcquiredArt", Rect2(.13, .09, .74, .61), tile)
		var caption: Label = current.label(entry.name, Rect2(0, 0, 1, 1), 18, Color("ffe0a4"))
		caption.reparent(tile, false)
		caption.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		caption.anchor_top = .69
		tile.modulate.a = 0.0
		var tween := tile.create_tween()
		tween.tween_property(tile, "modulate:a", 1.0, .26).set_delay(i * .085)
	var close_button: Button = modal.get_node("CloseModal")
	close_button.text = "收下"
	Styles.use_enamel_action(close_button)
	close_button.grab_focus()

func create_modal(title: String, extended: bool = false) -> void:
	queue_graphics_update()
	close_modal()
	modal = Control.new()
	current.place(modal, "Modal", Rect2(0, 0, 1, 1))
	modal.z_index = 200
	Motion.open_panel(modal)
	modal.mouse_filter = Control.MOUSE_FILTER_STOP
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.65)
	current.place(shade, "ModalShade", Rect2(0, 0, 1, 1), modal)
	var frame: Panel = current.panel(Rect2(0.245, 0.14, 0.51, 0.73) if extended else Rect2(0.265, 0.215, 0.47, 0.57), 24)
	frame.reparent(modal, false)
	var heading: Label = current.label(title, Rect2(0.3, 0.16 if extended else 0.235, 0.4, 0.07), 34)
	heading.reparent(modal, false)
	current.small_button("关闭", Rect2(0.615, 0.79 if extended else 0.708, 0.09, 0.05), func(): Motion.dismiss(modal, dismiss_modal), modal).name = "CloseModal"

func dismiss_modal() -> void:
	close_modal()

func close_modal() -> void:
	var closing := modal
	modal = null
	if is_instance_valid(closing):
		closing.hide()
		if is_instance_valid(toast) and closing.is_ancestor_of(toast):
			toast.hide()
			toast_timer.stop()
	resume_profile_table()
	if is_instance_valid(closing):
		if closing.get_parent() != null:
			closing.get_parent().remove_child(closing)
		closing.queue_free()

func open_ledger() -> void:
	create_modal("本次入座流水", true)
	modal.set_meta("seat_ledger", true)
	var summary: Label = current.label("", Rect2(0.285, 0.245, 0.43, 0.045), 25)
	summary.name = "LedgerSummary"
	summary.reparent(modal, false)
	build_ledger_rows()
	refresh_ledger()

func build_ledger_rows() -> VBoxContainer:
	var header := ledger_row(["下注时间", "对局数", "已押筹码", "净盈亏", "结果"], true)
	current.place(header, "LedgerHeader", Rect2(0.285, 0.315, 0.43, 0.045), modal)
	var scroll := Motion.WheelList.new()
	current.place(scroll, "LedgerScroll", Rect2(0.285, 0.365, 0.43, 0.365), modal)
	scroll.mouse_filter = Control.MOUSE_FILTER_STOP
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var rows := VBoxContainer.new()
	rows.name = "LedgerRows"
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation", 0)
	scroll.add_child(rows)
	var note: Label = current.label("已押筹码已扣除；结算返还入账，输局不再扣款", Rect2(0.285, 0.742, 0.43, 0.032), 18)
	note.reparent(modal, false)
	return rows

func refresh_ledger() -> void:
	if not is_instance_valid(modal) or not modal.has_meta("seat_ledger"):
		return
	var net: int = session.seat_net()
	modal.get_node("LedgerSummary").text = "累计盈亏 %s%s 筹码  ·  已结算 %s 局" % ["+" if net > 0 else "", net, session.seat_rounds()]
	var rows: VBoxContainer = modal.get_node("LedgerScroll/LedgerRows")
	var last: Dictionary = session.seat_ledger.back() if not session.seat_ledger.is_empty() else {}
	var signature := [session.seat_ledger.size(), last.duplicate(true)]
	var previous: Array = rows.get_meta("ledger_snapshot", [])
	if previous == signature:
		return
	rows.set_meta("ledger_snapshot", signature)
	# Only the latest hand changes during play. Reuse completed history.
	var count: int = session.seat_ledger.size()
	var latest_only: bool = count > 0 and previous.size() == 2 and previous[0] == count and rows.get_child_count() == 2 * count and previous[1].round == last.round
	for n in range(2 if latest_only else rows.get_child_count()):
		var child := rows.get_child(0)
		rows.remove_child(child)
		child.queue_free()
	if count == 0:
		add_empty_ledger(rows)
	for i in range(count - 1, count - 2 if latest_only else -1, -1):
		var entry: Dictionary = session.seat_ledger[i]
		var pending: bool = entry.status == "pending"
		var timestamp := "历史局 · 时间未记录"
		if float(entry.started_at) > 0:
			timestamp = local_ledger_time(entry.started_at)
		var amount := int(entry.net)
		var row := ledger_row([timestamp, "第%s局" % (i + 1), str(int(entry.stake)), "—" if pending else ("+" if amount > 0 else "") + str(amount), "待结算" if pending else str(entry.result)])
		row.name = "LedgerRound" + str(int(entry.round))
		add_ledger_row(rows, row, 0 if pending else amount)
		if latest_only:
			rows.move_child(row, 0)
			rows.move_child(rows.get_child(-1), 1)

func add_empty_ledger(rows: VBoxContainer) -> void:
	var empty := Label.new()
	empty.text = "暂无对局 · 确认下注后开始记录"
	empty.custom_minimum_size.y = 90
	empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	empty.add_theme_font_size_override("font_size", 22)
	rows.add_child(empty)

func add_ledger_row(rows: VBoxContainer, row: HBoxContainer, amount: int) -> void:
	if amount != 0:
		row.get_child(3).add_theme_color_override("font_color", current.GOLD.lightened(0.15) if amount > 0 else Color("d9aaa3"))
	rows.add_child(row)
	var separator := HSeparator.new()
	separator.modulate.a = 0.25
	rows.add_child(separator)

func ledger_row(values: Array, heading: bool = false) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.custom_minimum_size.y = 45 if heading else 54
	row.add_theme_constant_override("separation", 12)
	var widths := [210, 92, 112, 124, 104]
	for i in values.size():
		var cell := Label.new()
		cell.text = str(values[i])
		cell.custom_minimum_size.x = widths[i]
		cell.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if i == 0 else HORIZONTAL_ALIGNMENT_RIGHT
		cell.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		cell.add_theme_font_override("font", current.font)
		cell.add_theme_font_size_override("font_size", 20 if heading else 21)
		cell.add_theme_color_override("font_color", current.GOLD.darkened(0.15) if heading else current.CREAM)
		row.add_child(cell)
	return row

func open_short_double(quote: Dictionary) -> void:
	create_modal("超级加倍筹码不足" if bool(quote["super"]) else "加倍筹码不足")
	modal.set_meta("double_quote", quote.duplicate(true))
	modal.get_node("CloseModal").text = "取消"
	var available := int(quote.available)
	var stake := int(quote.stake)
	var detail: Label = current.label("当前押注 %s 筹码，完整加倍还需 %s\n目前仅有 %s 可用筹码\n\n确认后将剩余 %s 全部追加（含零头）\n本局总押注 %s，追加后可用余额为0" % [current.amount_text(stake), current.amount_text(stake), current.amount_text(available), current.amount_text(available), current.amount_text(stake + available)], Rect2(0.30, 0.345, 0.40, 0.27), 23)
	detail.name = "DoubleShortfallDetails"
	detail.reparent(modal, false)
	var confirm: Button = current.small_button("确认追加全部筹码", Rect2(0.30, 0.708, 0.25, 0.05), func():
		var applied: bool = session.confirm_short_double(quote)
		close_modal()
		if applied and audio != null:
			audio.play("chip_place"), modal)
	confirm.name = "ConfirmShortDouble"
	confirm.add_theme_font_size_override("font_size", 23)
	for state in ["normal", "hover", "pressed", "focus"]:
		var style: StyleBoxFlat = confirm.get_theme_stylebox(state).duplicate()
		style.bg_color = Styles.color("hover") if state in ["hover", "pressed"] else Styles.color("primary")
		style.corner_detail = 24
		style.anti_aliasing = true
		confirm.add_theme_stylebox_override(state, style)
	Motion.sound(current, "unavailable")

func open_settings(section: String = "") -> void:
	close_modal()
	if section in ["display", "appearance", "audio", "save", "account", "about"]:
		settings_section = section
	var view := preload("res://scripts/settings_screen.gd").new()
	view.app = self
	view.section = settings_section
	modal = view
	current.place(modal, "Modal", Rect2(0, 0, 1, 1))
	modal.z_index = 200
	modal.mouse_filter = Control.MOUSE_FILTER_STOP
	# Full-window settings stay opaque when switching sections or refreshing options.
	queue_graphics_update()

# 只在大厅空闲时替换完整存档，让各玩法重新从同一份快照恢复。
func account_safe() -> bool:
	return not closing and current is Lobby and doudizhu_model.can_leave() and not session.save_blocked and session.pending_activity_events.is_empty()

func reload_account() -> bool:
	if not account_safe():
		return false
	var tree := get_tree()
	var active: bool = doudizhu_model.active
	closing = true
	session.persistence = false
	doudizhu_model.active = false
	if tree.reload_current_scene() == OK:
		return true
	closing = false
	session.persistence = true
	doudizhu_model.active = active
	return false

func cloud_safe() -> bool:
	return not closing and current is Lobby and not is_instance_valid(modal) and doudizhu_model.can_leave() and not session.save_blocked and session.pending_activity_events.is_empty()

func install_cloud(data: Dictionary) -> bool:
	var cloud = get_node("/root/ServerClient")
	if (not cloud_safe() and not (cloud.cloud_only and cloud.bootstrap and not closing)) or not session._valid_manual_snapshot(data):
		return false
	var old: Dictionary = session.snapshot()
	if not session.write_snapshot(session.storage_path, data):
		return false
	closing = true
	session.persistence = false
	var active: bool = doudizhu_model.active
	doudizhu_model.active = false
	if not is_instance_valid(welcome_overlay):
		get_tree().set_meta(&"cloud_resume_lobby", true)
	if get_tree().reload_current_scene() != OK:
		if get_tree().has_meta(&"cloud_resume_lobby"):
			get_tree().remove_meta(&"cloud_resume_lobby")
		closing = false
		doudizhu_model.active = active
		session.persistence = true
		if not session.write_snapshot(session.storage_path, old):
			session.save_blocked = true
		return false
	return true

func reload_manual_game() -> bool:
	if has_node("/root/ServerClient") and get_node("/root/ServerClient").claiming:
		return false
	if test_mode or closing or not session.load_manual_slot(): return false
	closing = true
	var was_persistent: bool = session.persistence
	var was_active: bool = doudizhu_model.active
	session.persistence = false
	doudizhu_model.active = false
	var error := get_tree().reload_current_scene()
	if error != OK:
		session.persistence = was_persistent
		doudizhu_model.active = was_active
		closing = false
		push_error("Manual load scene reload failed: %s" % error_string(error))
		return false
	if is_instance_valid(saturation_save_timer): saturation_save_timer.stop()
	audio.stop_all()
	return true

func change_graphics_option(value: Variant, key: String) -> void:
	if key not in ["msaa", "sharpen"]:
		return
	session.graphics_options[key] = value
	session.notify()
	open_settings("display")

func preview_saturation(value: float) -> void:
	session.graphics_options.saturation = clampf(value, 0.0, 2.0)
	apply_saturation()
	# Keep the same slider alive while dragging; debounce disk writes.
	if saturation_save_timer == null:
		saturation_save_timer = Timer.new()
		saturation_save_timer.one_shot = true
		saturation_save_timer.wait_time = 0.25
		add_child(saturation_save_timer)
		saturation_save_timer.timeout.connect(session.notify)
	saturation_save_timer.start()

func apply_saturation() -> void:
	var value := float(session.graphics_options.get("saturation", 1.0))
	if saturation_layer == null and not is_equal_approx(value, 1.0):
		saturation_layer = Control.new()
		saturation_layer.name = "GameColorAdjustment"
		saturation_layer.z_index = 4090
		saturation_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(saturation_layer)
		saturation_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		# Capture after the existing result-focus effect and all game/UI layers.
		var copy := BackBufferCopy.new()
		copy.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
		saturation_layer.add_child(copy)
		var surface := ColorRect.new()
		surface.mouse_filter = Control.MOUSE_FILTER_IGNORE
		saturation_layer.add_child(surface)
		surface.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		saturation_material = ShaderMaterial.new()
		saturation_material.shader = preload("res://assets/ui/saturation.gdshader")
		surface.material = saturation_material
	if saturation_layer != null:
		saturation_layer.visible = not is_equal_approx(value, 1.0)
		saturation_material.set_shader_parameter("saturation", value)

func apply_display_mode(mode: String) -> void:
	var window := get_window()
	if OS.has_feature("android"):
		window.mode = Window.MODE_FULLSCREEN
		return
	if mode == "fullscreen":
		window.borderless = false
		window.mode = Window.MODE_FULLSCREEN
	else:
		window.mode = Window.MODE_WINDOWED
		window.borderless = mode == "borderless"

func change_display_mode(mode: String) -> void:
	if mode not in Session.DISPLAY_MODES or mode == session.display_mode:
		return
	var previous: String = session.display_mode
	session.display_mode = mode
	if session.persistence and not session.save_state():
		session.display_mode = previous
		show_notice("保存失败，显示模式保持原样。")
		return
	apply_display_mode(mode)
	open_settings("display")

func change_sound(muted: bool) -> void:
	session.muted = muted
	session.notify()
	if audio != null:
		audio.set_enabled(current is Table or current is Slots or current is Dice or current is Doudizhu or current is DoudizhuMenu, muted)
	open_settings("audio")

func quit_from_settings() -> void:
	request_shutdown()

func open_release_notes() -> void:
	create_modal("更新日志",true)
	var current_version: Label = current.label("当前版本  " + Release.version(),Rect2(0.30,0.235,0.40,0.04),22,current.GOLD)
	current_version.reparent(modal,false)
	if Release.ENTRIES.is_empty():
		var empty: Label = current.label("暂无更新记录",Rect2(0.30,0.40,0.40,0.055),29)
		empty.name = "EmptyReleaseNotes"
		empty.reparent(modal,false)
		var hint: Label = current.label("后续版本的更新内容将在这里显示",Rect2(0.30,0.465,0.40,0.04),19,current.GOLD)
		hint.reparent(modal,false)
	else:
		var scroll := Motion.WheelList.new()
		current.place(scroll,"ReleaseNotesScroll",Rect2(0.29,0.30,0.42,0.43),modal)
		scroll.mouse_filter = Control.MOUSE_FILTER_STOP
		var body := VBoxContainer.new()
		body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		body.add_theme_constant_override("separation",20)
		scroll.add_child(body)
		for entry in Release.ENTRIES:
			var text := Label.new()
			text.text = "%s  ·  %s\n%s" % [entry.version,entry.date,entry.body]
			text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			text.add_theme_font_size_override("font_size",21)
			text.add_theme_color_override("font_color",current.CREAM)
			body.add_child(text)
	modal.get_node("CloseModal").queue_free()
	current.small_button("返回设置",Rect2(0.42,0.79,0.16,0.05),open_settings,modal).name = "BackToSettings"
	compact_modal()

func queue_graphics_update() -> void:
	if graphics_update_queued:
		return
	graphics_update_queued = true
	apply_graphics_quality.call_deferred()

func apply_graphics_quality() -> void:
	graphics_update_queued = false
	if session == null:
		return
	if not is_equal_approx(get_viewport().oversampling_override, 2.0):
		get_viewport().oversampling_override = 2.0
	Graphics.apply(self, session.graphics_options)
	apply_saturation()

func compact_modal() -> void:
	var children := modal.get_children()
	var content := Control.new()
	current.place(content, "ModalContent", Rect2(0, 0, 1, 1), modal)
	for node in children:
		if node.name != "ModalShade":
			node.reparent(content, false)
	content.pivot_offset = current.BASE * 0.5
	content.scale = Vector2.ONE * current.UI_SCALE

func change_style(key: String) -> void:
	if key not in Styles.ORDER:
		return
	if current is Slots and slots_model.spinning:
		show_notice("请等待本次滚轴停稳后再切换风格")
		return
	if current is Dice:
		show_notice("猜大小入座期间请先返回大厅，再切换风格")
		return
	session.ui_style = key
	session.notify()
	Styles.select(key)
	Styles.apply_button_theme(theme)
	var on_table: bool = current is Table
	if current is Slots:
		show_slots()
	else:
		replace_screen(Table.new() if on_table else Lobby.new())
	open_settings()


func review_pending_result() -> void:
	if session.pending_result.is_empty() or session.pending_result.get("viewed", true):
		return
	var result: Dictionary = session.pending_result.duplicate(true)
	create_modal("上一局 · " + str(result.result))
	var detail: Label = current.label("下注 %s    返还 %s" % [int(result.stake), int(result.returned)], Rect2(0.30, 0.31, 0.40, 0.05), 25)
	detail.reparent(modal, false)
	for side in 2:
		var values: Array = result.hand if side == 0 else result.dealer
		var caption: Label = current.label("玩家" if side == 0 else "庄家", Rect2(0.30 + side * 0.22, 0.38, 0.17, 0.04), 23)
		caption.reparent(modal, false)
		for i in values.size():
			var card := CardView.new()
			card.ui_font = current.font
			current.place(card, "LastResultCard" + str(side) + str(i), Rect2(0.31 + side * 0.22 + i * minf(0.04, 0.11 / maxf(1, values.size() - 1)), 0.44, 0.055, 0.11), modal)
			card.set_card(values[i])
	session.acknowledge_result()
	compact_modal()
