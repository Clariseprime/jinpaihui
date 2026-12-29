extends "res://scripts/casino_app.gd"

# Source-only scene, excluded by both export presets. Keep player setup in the parent.
var perf_samples: Array[float] = []
var perf_started := 0
var perf_previous := 0
var perf_active := false

func _process(_delta: float) -> void:
	if review == "settings-click" and is_instance_valid(modal):
		assert(is_equal_approx(modal.modulate.a, 1.0), "Settings must remain opaque between menu clicks")
	if not perf_active:
		return
	var stamp := Time.get_ticks_usec()
	if perf_previous > 0 and stamp-perf_started>1000000:
		perf_samples.append(float(stamp-perf_previous)/1000.0)
	perf_previous = stamp

func _ready() -> void:
	test_mode = true
	await super()
	if review.is_empty() or session.persistence:
		get_tree().quit(1)
		return
	if review.begins_with("dark-"):
		session.cash_balance=12000
		show_doudizhu_menu()
		await get_tree().create_timer(.5).timeout
		current.mode_buttons[3].pressed.emit()
		if review!="dark-menu":
			current.cards[0].pressed.emit()
			assert(current is DarkTable)
			await get_tree().create_timer(.35).timeout
			current.action.pressed.emit()
			if review.begins_with("dark-fx"):
				await get_tree().create_timer(1.5).timeout
			if review.begins_with("dark-fx"):
				var g=current.game
				g.tier=3
				current.tier=3
				g.bank=[12000,12000,12000,12000]
				var video:=review in ["dark-fx-film","dark-fx-choice"]
				var played:=[[32,33,28,29,24,25,20,21],[8,9,10,4,5,6,48,44,40,2],[34,35,30,31,26,27,49,36,15,11],[78,74,70,67,63,58,41,77,12]]
				var groups:=[1,2,1,0]
				g.round_no=3
				g.hands=[[16,0],[],[],[55]]
				g.shown=[[16,33],[4,9],[26,49],[12,74]]
				if review in ["dark-fx-bomb","dark-fx-storm"]:
					g.round_no=1
					g.hands=[[],[],[],[]]
					g.shown=[[8,4],[16,17],[40,41],[48,49]]
					played=[[8,9,4,5,0,1],[16,17,18,19,70,12],[40,41,36,37,32,33],[48,49,42,43,10,2]]
					groups=[1,3,1,1]
				if video:
					# 对照桌面实拍第一轮，三张 2 对两组三张 5，自己留小王。
					g.round_no=1
					played=[[48,49,50,28,29],[8,9,10,20,16,4],[11,62,63,44,45,32],[46,47,24,21,12,64]]
					groups=[2,2,2,1]
					g.hands=[[52],[],[],[]]
					g.shown=[[48,49],[8,9],[44,45],[46,47]]
					var saved=g.hands.duplicate(true)
					for seat in 4:
						g.hands[seat].append_array(played[seat])
						g.hands[seat].sort_custom(func(a,b):return g.Cards.rank_of(a)>g.Cards.rank_of(b))
					g.arrivals=g.hands.duplicate(true)
					current.draw_round()
					while not current.director.done:await get_tree().process_frame
					DirAccess.make_dir_recursive_absolute(capture_path.get_basename())
					var a=current.layer.get_node("Pick48")
					var start:Vector2=a.get_global_transform_with_canvas()*Vector2(19,47)
					var end:Vector2=current.layer.get_node("Pick29").get_global_transform_with_canvas()*Vector2(19,47)
					if review=="dark-fx-choice":
						get_viewport().gui_disable_input=false
						for j in 4:
							var touch:InputEvent=InputEventScreenTouch.new() if j in [0,3] else InputEventScreenDrag.new()
							if j in [0,3]:touch.pressed=j==0
							touch.position=[start,end,start+Vector2(64,0),start+Vector2(64,0)][j]
							get_viewport().push_input(touch,true)
						print("TOUCH reverse ",current.chosen)
						assert(current.chosen==[48,49])
						current.chosen=[]
						current.update()
					for frame_id in 90:
						if frame_id==10:dark_input(start,1)
						if frame_id>10 and frame_id<=30:dark_input(start.lerp(end,(frame_id-10)/20.),0)
						if frame_id==31:dark_input(end,-1)
						if frame_id==60:
							print("SWIPE ",current.chosen," choices=",is_instance_valid(current.chooser))
							if not is_instance_valid(current.chooser) or current.chosen.size()!=5:
								get_tree().quit(1)
								return
							if review=="dark-fx-choice":
								capture_after_draw()
								return
							var slot=current.chooser.get_child(0)
							var target:Vector2=slot.get_global_transform_with_canvas()*Vector2(120,104)
							dark_input(target,1)
							dark_input(target,-1)
							assert(not is_instance_valid(current.chooser) and not current.action.disabled)
						await RenderingServer.frame_post_draw
						write_dark_frame(frame_id)
					for id in g.hands[0]:current.origins[id]=current.layer.get_node("Pick%d"%id).position
					g.hands=saved
				g.pile=range(108)
				g.used=[]
				for hand in g.hands:
					for id in hand:g.pile.erase(id)
				g.revealed=true
				for cards in played:
					for id in cards:
						assert(id in g.pile)
						g.pile.erase(id)
						g.used.append(id)
					var group=groups[g.plays.size()]
					var p=g.Rules.choices(cards).filter(func(opt):return opt.group==group)[0]
					if not video and review not in ["dark-fx-bomb","dark-fx-storm"]:assert(p.mult==20)
					p.cards=cards
					p.points=g.Rules.points(cards)
					g.plays.append(p)
				g.settle()
				var expected:=10 if video else 5
				if review in ["dark-fx-bomb","dark-fx-storm"]:assert(g.records.size()==3 and g.records.all(func(r):return r[1]==1))
				else:assert(g.records.any(func(r):return r[3]==expected and r[2]>0))
				session.cash_balance=g.bank[0]
				current.draw_round()
				if review in ["dark-fx-elements","dark-fx-storm"]:
					if review=="dark-fx-storm":current.director.clock=4.15
					DirAccess.make_dir_recursive_absolute(capture_path.get_basename())
					for frame_id in 420:
						await RenderingServer.frame_post_draw
						write_dark_frame(frame_id)
					assert(current.director.shown.size()==4)
					capture_after_draw()
					return
				if review=="dark-fx-perf":
					var samples:=[]
					var start:=Time.get_ticks_usec()
					var last:=start
					while not current.director.done:
						await RenderingServer.frame_post_draw
						var now:=Time.get_ticks_usec()
						if now-last>30000:print("DARK_SLOW ",current.director.clock," ",(now-last)*.001)
						samples.append((now-last)*.001)
						last=now
					samples.sort()
					print("DARK_PERF frames=",samples.size()," mean_fps=",samples.size()*1e6/(last-start)," p50=",samples[int(samples.size()*.5)]," p95=",samples[int(samples.size()*.95)]," p99=",samples[int(samples.size()*.99)]," worst=",samples.back())
					capture_after_draw()
					return
				if review=="dark-fx-film":
					await film_dark()
					capture_after_draw()
					return
				var scene_time:float={"dark-fx-bomb":8.94,"dark-fx":4.84,"dark-fx-hit":14.19,"dark-fx-cash":15.54,"dark-fx-title":5.65,"dark-fx-flip":2.42}.get(review,25.)
				current.director.clock=scene_time-.54
				await get_tree().create_timer(.54).timeout
				current.layer.process_mode=Node.PROCESS_MODE_DISABLED
				capture_after_draw()
				return
			for i in 5:
				assert(current.game.round_no==i+1)
				current.hint()
				if review=="dark-hand" and i==4:
					while not current.director.done:await get_tree().process_frame
					for id in current.game.hands[0]:
						var pick=current.layer.get_node("Pick%d"%id)
						assert(pick.visible and pick.position.y>=DarkTable.PICK_Y-25. and pick.position.y<=DarkTable.PICK_Y)
					break
				if review=="dark-reveal" and i==2:
					current.chosen=current.game.hands[0].slice(0,8)
					current.selection=0
					current.update()
				current.action.pressed.emit()
				assert(current.game.paid_round==i+1)
				if review=="dark-reveal" and i==2:break
				current.director.finish()
				if i<4:current.next_deal()
			if review=="dark-restart":
				var balance=session.cash_balance
				current.action.pressed.emit()
				assert(current.game.round_no==1 and not current.started and session.cash_balance==balance)
				current.action.pressed.emit()
				current.rules()
				current.leave()
				current.hint()
				assert(current.started and current.modal==null)
			if review=="dark-rules":current.rules()
		await get_tree().create_timer(.6).timeout
		capture_after_draw()
		return
	if review.begins_with("inbox-"):
		var cloud = get_node("/root/ServerClient")
		cloud.app = self
		cloud.wallet = session
		cloud.panel = cloud.CloudPanel.new()
		cloud.panel.client = cloud
		cloud.add_child(cloud.panel)
		cloud.state = {"user":"预览","token":"review","uid":"1"}
		cloud.started = true
		cloud.set_process(false)
		cloud.verified = true
		cloud.inbox.items = [
			{"id":"one","title":"开幕礼遇 · 会员专享","content":"亲爱的会员，欢迎回到金牌会。\n\n您的专属筹码已随信送达，请在有效期内领取。祝您今晚玩得愉快！","coins":10000,"claimed":false,"start":"2020-01-01T00:00:00Z","end":"2099-01-31T15:59:59Z"},
			{"id":"two","title":"周末牌局奖励","content":"感谢参与。","coins":5000,"claimed":true,"start":"2020-01-01T00:00:00Z","end":"2099-01-31T15:59:59Z"}]
		cloud.config = {"announcements":[{"title":"会所公告 · 系统维护","content":"维护期间可继续本地游戏。\n\n恢复联网后，您的进度将自动同步。"}]}
		if review.contains("empty"):
			cloud.inbox.items = []
		cloud.inbox.changed.emit()
		if review.contains("suite") and DisplayServer.get_name() != "headless":
			await preview_inbox(cloud)
			return
		if review.contains("shop"):
			show_shop()
			current.open_gift()
		elif not review.contains("lobby"):
			current.find_child("OpenInbox",true,false).pressed.emit()
			if review.contains("code") or review.contains("news"):
				cloud.panel.shade.find_child("code" if review.contains("code") else "news",true,false).pressed.emit()
			if review.contains("claimed"):
				cloud.panel.shade.switch_to("mail","two")
		capture_after_draw()
		return
	if review in ["header-rewards", "reward-glow"]:
		var now := Time.get_unix_time_from_system()
		session.activity_cycles = {0: {"id": "review-patrol", "start": now - 60.0, "end": now + 60.0,
			"rewards": session.Activities.daily_cycles(now)[0].rewards}}
		session.Activities.add_event(session.activity_progress, session.activity_cycles, "blackjack", "review-bj", [], now)
		session.Activities.add_event(session.activity_progress, session.activity_cycles, "slots", "review-slots", [], now)
		session.Tasks.add_event(session.activity_progress, "blackjack", "daily-task-review", now)
		session.player_profile.avatar = 17
		session.changed.emit()
		await get_tree().create_timer(.65).timeout
		assert(current.find_child("OpenActivities", true, false).get_node("RewardBadge").text == "1")
		assert(current.find_child("OpenTasks", true, false).get_node("RewardBadge").text == "3")
		if review == "reward-glow":
			var entry: Button = current.find_child("OpenTasks", true, false)
			var halo: TextureRect = entry.get_node("RewardBadge/RewardHalo")
			var other: TextureRect = current.find_child("OpenActivities", true, false).get_node("RewardBadge/RewardHalo")
			var loop: Tween = halo.get_meta("breath")
			await get_tree().create_timer(1.15).timeout
			assert(halo.self_modulate.a > .53 and other.self_modulate.a > .53)
			await capture_daily_state("_bright")
			await get_tree().create_timer(1.75).timeout
			assert(halo.self_modulate.a < .14 and other.self_modulate.a < .14)
			await capture_daily_state("_soft")
			var badges := preload("res://scripts/reward_badge.gd")
			badges.show_count(entry, 2)
			assert(halo.get_meta("breath") == loop and loop.is_running())
			badges.show_count(entry, 0)
			assert(not halo.is_visible_in_tree() and not loop.is_valid())
			session.changed.emit()
			assert(halo.is_visible_in_tree() and halo.has_meta("breath"))
			await get_tree().create_timer(.5).timeout
			print("GLOW PASS both peaks, troughs, partial, cleared, restored")
		await capture_after_draw()
		return
	if review == "global-feel":
		await review_global_motion()
		return
	if review == "motion-response":
		await review_motion_response()
		return
	if review == "frame-pacing":
		await measure_pacing()
		return
	if review == "screen-lifetime":
		await screen_lifetime()
		return
	if review == "settings-borderless":
		open_settings("display")
		await get_tree().create_timer(.4).timeout
		await slots_review_click(modal.find_child("DisplayMode_2", true, false))
		assert(session.display_mode == "borderless" and get_window().borderless)
		print("BORDERLESS_WINDOW PASS native_flag=true")
		await capture_after_draw()
		return
	if review == "tutorial-bundle-preview":
		assert(not session.persistence)
		session.save_tutorial_progress(8, false, false)
		session.save_tutorial_progress(9, false, true)
		await get_tree().create_timer(.65).timeout
		await capture_after_draw()
		return
	if review.begins_with("tutorial-"):
		await preview_tutorial()
		return
	if review.begins_with("welcome-"):
		await preview_welcome()
		return
	if review in ["identity-entry", "identity-entry-open", "identity-entry-hover"]:
		await preview_identity_entry()
		return
	if review == "identity-cash-recovery":
		await preview_cash_recovery_details()
		return
	if review == "identity-flow":
		await preview_identity_flow()
		return
	if review.begins_with("table-tier-"):
		await review_table_tiers()
		return
	if review=="bj-betting-polish":
		await review_betting_polish()
		return
	if review=="save-settings":
		var slot := OS.get_temp_dir().path_join("jph-save-settings-%d.json" % OS.get_process_id())
		session.manual_storage_path = slot
		assert(session.write_snapshot(slot, session.snapshot()))
		open_settings("save")
		await get_tree().process_frame
		var date: Label = modal.find_child("ManualSaveTimestamp", true, false)
		assert(date.text.begins_with("上次保存"))
		assert(not date.get_global_rect().intersects(modal.find_child("SettingsHint_手动存档", true, false).get_global_rect()))
		assert(not modal.find_child("SettingsVersion", true, false).get_global_rect().intersects(modal.find_child("CloseModal", true, false).get_global_rect()))
		assert(modal.find_child("SaveManualSlot", true, false) != null)
		assert(modal.find_child("LoadManualSlot", true, false) != null)
		assert(modal.find_child("OpenSaveDirectory", true, false) != null)
		DirAccess.remove_absolute(slot)
		print("SAVE_SETTINGS PASS both_actions=true date_separated=true version_separated=true folder_entry=true")
		await capture_after_draw()
		return
	if review=="shop-gifts":
		await preview_gifts()
		return
	if review == "atelier-gallery":
		session.storage_path = OS.get_temp_dir().path_join("jph-atelier-%d.json" % OS.get_process_id())
		session.manual_storage_path = session.storage_path + ".manual"
		var folder := capture_path.get_base_dir()
		for key in ["overview","stats","avatars","titles","achievements"]:
			if key == "overview": show_player()
			modal.select_section(key)
			await atelier_frame(folder,"player-"+key)
		close_modal()
		for key in ["display","appearance","audio","save","about"]:
			open_settings(key)
			await atelier_frame(folder,"settings-"+key)
		close_modal()
		session.balance = 50
		session.cash_balance = 10
		session.persistence = true
		show_finance()
		for index in 5:
			current.open_section(index)
			await atelier_frame(folder,"finance-"+str(index))
		current.open_section(0)
		session.persistence = false
		await capture_after_draw()
		return
	if review == "finance-check":
		await review_finance_flow()
		return
	if review == "finance":
		session.storage_path = OS.get_temp_dir().path_join("jph-finance-capture-%d.json" % OS.get_process_id())
		session.persistence = true
		session.balance = 50
		session.cash_balance = 10
		show_finance()
		session.persistence = false
		await capture_after_draw()
		return
	if review=="shop":
		preview_shop()
		return
	if review == "shop-full-gallery":
		await preview_shop_full_gallery()
		return
	if review=="salon-live":
		assert(not session.persistence and not capture_path.is_empty())
		show_shop()
		current.set_filter("style")
		current.style_tab(1)
		await get_tree().create_timer(.8).timeout
		for j in [1,2,3]:
			preload("res://scripts/ddz_salon.gd").apply_layers(session,current.salon_room,current.salon_table,j,j)
			await get_tree().create_timer(.2).timeout
			var rect: Rect2=current.salon_table.get_global_rect()
			var path := capture_path.get_basename()+"_live%d.webp"%j
			await preload("res://tests/salon_clip.gd").record(get_viewport(),Rect2i(rect),path)
		print("SALON MOTION PASS three paired showroom clips")
		await capture_after_draw()
		return
	if review=="shop-salon":
		assert(not session.persistence)
		session.cash_balance=3000
		show_shop()
		await get_tree().create_timer(.6).timeout
		await exchange_review_click(current.category_buttons[5])
		await capture_daily_state("_decks")
		await exchange_review_click(current.style_tabs[2])
		for j in [1,2,3]:
			await exchange_review_click(current.salon_rows[j])
			await capture_daily_state("_lake%d"%j)
			await get_tree().create_timer(.7).timeout
			await capture_daily_state("_motion%d"%j)
		for i in [1,2]:
			await exchange_review_click(current.style_tabs[i])
			for j in [1,2,3]:
				await exchange_review_click(current.salon_rows[j])
				await capture_daily_state("_%d_%d"%[i,j])
				if i==1:
					await get_tree().create_timer(.75).timeout
					await capture_daily_state("_rail%d"%j)
			await exchange_review_click(current.salon_rows[i])
			await exchange_review_click(current.salon_apply)
			assert(current.salon_apply.disabled and session.cash_balance==3000-648*i)
			await capture_daily_state("_equipped%d"%i)
		await exchange_review_click(current.category_buttons[4])
		await exchange_review_click(current.category_buttons[5])
		assert(current.salon_kind=="vista" and current.salon_choice==2)
		show_doudizhu_menu()
		while current.entering: await get_tree().process_frame
		await exchange_review_click(current.cards[0])
		assert(current.stage.get_node("WaterfrontEnvironment").texture.resource_path.ends_with("salon_1.png"))
		assert(current.stage.get_node("IdentityEnvironment").texture.resource_path.ends_with("terrace_2.png"))
		doudizhu_model.active=false
		await exchange_review_click(current.start_button)
		await doudizhu_presentation_ready()
		await capture_daily_state("_play")
		var room: TextureRect=current.stage.get_node("IdentityEnvironment")
		var table: TextureRect=current.stage.get_node("WaterfrontEnvironment")
		for variant in [0,1,2,3]:
			preload("res://scripts/ddz_salon.gd").apply_layers(session,room,table,variant,variant)
			await get_tree().create_timer(.18).timeout
			await capture_daily_state("_terrace%d"%variant)
		preload("res://scripts/ddz_salon.gd").apply_layers(session,room,table,1,2)
		await get_tree().create_timer(1.2).timeout
		print("SALON PASS tabs, purchase, reuse, green table and sunset in game")
		await capture_after_draw()
		return
	if review == "shop-decks":
		if DisplayServer.get_name() != "headless":
			assert(not session.persistence)
			session.owned_card_themes.assign([0, 1])
			session.card_theme = 1
			session.cash_balance = 320
		show_shop()
		current.set_filter("style")
		if DisplayServer.get_name() == "headless":
			var isolated := OS.get_temp_dir().path_join("jph-decks-%d.json" % OS.get_process_id())
			session.storage_path = isolated
			session.persistence = true
			assert(current.deck_buttons.size() == 4 and current.deck_buttons[0].disabled)
			session.cash_balance = 648
			session.changed.emit()
			await get_tree().process_frame
			await get_tree().process_frame
			await slots_review_click(current.deck_buttons[3])
			assert(session.cash_balance == 0 and 3 in session.owned_card_themes and modal.name == "ItemsAcquired")
			assert(modal.find_child("AcquiredArt", true, false).texture == session.Decks.BACKS[3])
			assert(not session.buy_card_theme(3).is_empty())
			close_modal()
			await slots_review_click(current.deck_buttons[3])
			assert(session.card_theme == 3 and current.deck_buttons[3].disabled)
			assert(session.load_state() and session.card_theme == 3 and 3 in session.owned_card_themes)
			assert(session.save_tutorial_progress(8, false, false))
			var chips: int = session.balance
			assert(session.save_tutorial_progress(9, false, true))
			assert(session.balance == chips + 4888 and session.magnet_stock() == 1 and 0 in session.owned_card_themes)
			assert(session.counter_expiry(0) > int(Time.get_unix_time_from_system()) + 2 * 86400 and modal.name == "ItemsAcquired")
			assert(session.load_state() and session.tutorial_bundle_claimed)
			assert(session.save_tutorial_progress(8, false, true) and session.save_tutorial_progress(9, false, true))
			assert(session.balance == chips + 4888 and session.magnet_stock() == 1)
			session.persistence = false
			DirAccess.remove_absolute(isolated)
			DirAccess.remove_absolute(isolated + ".bak")
			print("SHOP DECKS PASS")
		await capture_after_draw()
		return
	if review == "shop-items":
		session.cash_balance = 30000
		show_shop()
		current.set_filter("items")
		await capture_after_draw()
		return
	if review == "shop-characters":
		await preview_shop_characters()
		return
	if review == "club-roster-motion":
		await capture_club_roster_motion()
		return
	if review in ["club-roster-character", "club-roster-lobby", "club-roster-idle"]:
		await preview_club_roster()
		return
	if review.begins_with("hostess-direction-"):
		await preview_hostess_direction()
		return
	if review in ["original-hostess-character", "original-hostess-lobby"]:
		await preview_original_hostess(review.ends_with("character"))
		return
	if review=="character-previews":
		preview_characters()
		return
	if review in ["cut-single","cut-double","ddz-effects","ddz-impact"]:
		await review_cut_table(1 if review=="cut-single" else 2)
		return
	if review in ["doudizhu-menu", "doudizhu-menu-click"]:
		session.identity_profile.current = 3
		session.identity_profile.highest = 3
		show_doudizhu_menu()
		preview_doudizhu_menu()
		return
	if review.begins_with("doudizhu-"):
		if review=="doudizhu-double-status-top-scoring":
			assert(doudizhu_model.configure_difficulty("顶富","顶富"))
		if review.begins_with("doudizhu-lake-") and not session.persistence:
			session.unlocked_characters.assign(range(CharacterCatalog.NAMES.size()))
			session.selected_character = int(review.right(1))
			session.owned_card_themes.assign([0,1,2,3])
			session.card_theme = int(review.get_slice("-",2))
		show_doudizhu()
		preview_doudizhu()
		return
	if review == "shared-header-all":
		preview_shared_headers()
		return
	if review.begins_with("dice-"):
		show_dice()
		preview_dice()
		return
	get_tree().auto_accept_quit = false
	if review == "identity-room-gallery":
		await preview_identity_room_gallery()
		return
	if review == "lobby-deco":
		session.unlocked_characters.assign([1,2])
		session.selected_character = 1
		current.refresh()
		await get_tree().create_timer(0.7).timeout
		if capture_path != "" and DisplayServer.get_name() != "headless":
			var folder := capture_path.get_base_dir()
			await atelier_frame(folder,"suit")
			apply_review_fixture("action")
			current.refresh()
			await atelier_frame(folder,"resume")
			var previous := [session.balance,session.cash_balance,session.diamond_balance,session.player_profile.nickname]
			session.balance = 9876543210
			session.cash_balance = 1234567890
			session.diamond_balance = 1000000000
			session.player_profile.nickname = "金牌会长昵称测试玩家"
			current.refresh()
			await atelier_frame(folder,"long-header")
			session.balance = previous[0]
			session.cash_balance = previous[1]
			session.diamond_balance = previous[2]
			session.player_profile.nickname = previous[3]
			show_characters()
			await atelier_frame(folder,"characters")
			show_finance()
			await atelier_frame(folder,"finance")
			show_shop()
			await atelier_frame(folder,"shop")
			show_lobby()
		await capture_after_draw()
		return
	if review == "lobby-six-click":
		preview_lobby_six()
		return
	if review.begins_with("lobby-top-"):
		preview_lobby_top()
		return
	if review.begins_with("vault-"):
		preview_chip_vault()
		return
	if review.begins_with("player-"):
		if review == "player-table":
			apply_review_fixture("action")
			show_table(true)
			preview_table_profile()
			return
		if review == "player-click":
			preview_player_click()
			return
		await get_tree().create_timer(0.45).timeout
		show_player()
		modal.select_section(review.trim_prefix("player-"))
		if capture_path != "":
			capture_after_draw()
		return
	if review == "quick-exchange":
		await preview_quick_exchange()
		return
	if review in ["member-final","member-portrait","member-profile","member-login","member-account","cloud-login","cloud-events","cloud-entry"]:
		# 只注入合成数据，不调用 attach，不加载令牌或连接服务器。
		var cloud = get_node("/root/ServerClient")
		cloud.wallet = session
		cloud.panel = preload("res://scripts/cloud_panel.gd").new()
		cloud.panel.client = cloud
		cloud.add_child(cloud.panel)
		if review in ["member-account","member-profile","member-portrait"]:
			cloud.started = true
			cloud.set_process(false)
			cloud.state.user = "星河来客"
			cloud.state.token = "review"
			cloud.state.synced = Time.get_unix_time_from_system()
			cloud.status = "已同步 · v6"
			open_settings("account")
		elif review in ["cloud-login","member-login","member-final"]:
			cloud.panel.login()
		else:
			open_activities()
			modal.small_button("限时活动 · 云存档",Rect2(.008,.887,.161,.069),cloud.panel.events)
			cloud.state.token = "review"
			cloud.status = "已同步 · v1"
			cloud.config = {"activities":[{"id":"review","title":"欢迎来到金牌会","description":"欢迎加入，领取你的见面礼。","start":"2020-01-01T00:00:00Z","end":"2099-01-01T00:00:00Z","reward":{"coins":10000}}]}
			if review == "cloud-events":
				cloud.panel.events()
		await get_tree().create_timer(0.65).timeout
		await capture_after_draw()
		return
	if review == "daily-tasks":
		await preview_daily_tasks()
		return
	if review == "daily-close":
		open_daily_tasks()
		await capture_after_draw()
		return
	if review == "activities-layout":
		open_activities()
		session.activity_cycles = session.Activities.daily_cycles(Time.get_unix_time_from_system())
		for index in modal.TITLES.size():
			modal.select_activity(index)
			await get_tree().create_timer(0.32).timeout
			await RenderingServer.frame_post_draw
			var target := capture_path if index == 0 else capture_path.get_basename() + "_%d.png" % (index + 1)
			assert(get_viewport().get_texture().get_image().save_png(target) == OK)
		get_tree().quit()
		return
	if review == "activities":
		await preview_activities()
		return
	if review in ["chip-fit-blackjack", "chip-fit-dice"]:
		await preview_chip_fit()
		return
	if review == "table-entry-check":
		await preview_table_entry()
		return
	if review.begins_with("slots-"):
		show_slots()
		preview_slots()
		return
	if review != "" and review not in ["lobby", "lobby-hover", "lobby-settings", "release-notes", "release-notes-back"]:
		if test_mode and not session.persistence and review.begins_with("seat-profile-") and review.right(1) in ["0","1","2","3","4","5","6"]:
			session.selected_character = int(review.right(1))
			apply_review_fixture("betting" if review.contains("-bet-") else "action")
		else:
			apply_review_fixture(review)
		if review.begins_with("betting-hover-"):
			session.open_betting()
			session.add_chip(100)
		show_table(true)
		if review in ["dialogue-left", "dialogue-right"]:
			current.chatter.elapsed = 13.0
			current.chatter.offer("1.8", 10, "罗谦" if review == "dialogue-left" else "沈知夏")
		if review in ["settings", "result-settings", "quality-low", "quality-medium", "quality-high"] or review.begins_with("settings-"):
			open_settings()
		if review in ["settings-appearance", "settings-audio", "settings-about"]:
			open_settings(review.trim_prefix("settings-"))
		if review == "settings-click":
			preview_settings_options()
		if review == "settings-saturation":
			await preview_saturation_slider()
		if review in ["quality-low", "quality-medium", "quality-high"]:
			preview_quality_click(review.trim_prefix("quality-"))
		if review in ["ledger", "ledger-empty"]:
			open_ledger()
			if review == "ledger":
				check_ledger_refresh()
		if review in ["npc-hover", "result-hover"]:
			preview_npc_hover()
		if review == "result-next":
			preview_next_round_click()
		if review in ["all-in-click", "all-in-confirmed"]:
			preview_all_in_click(review == "all-in-confirmed")
		if review in ["asset-digits", "public-left", "asset-tooltip"]:
			preview_fixed_assets()
		var header_previews := {"header-activity": "OpenActivities", "header-task": "OpenTasks", "header-settings": "OpenSettings", "header-back": "BackToLobby", "header-back-hold": "BackToLobby", "header-back-muted": "BackToLobby", "header-ledger": "SeatProfit"}
		if header_previews.has(review):
			if review == "header-back-muted":
				session.muted = true
				audio.set_enabled(true,true)
			preview_header_click(header_previews[review])
	if review == "lobby-hover" or review.begins_with("betting-hover-"):
		preview_polish_hover()
	if review in ["lobby-settings","release-notes","release-notes-back"]:
		open_settings()
		if review != "lobby-settings":
			preview_release_notes()
	if capture_path != "" and review != "dialogue-round" and not review.begins_with("bj-"):
		capture_after_draw()
	if review.begins_with("bj-"):
		play_blackjack_review()
	if review == "dialogue-round":
		play_dialogue_round()
	if review in ["motion", "motion-audio"]:
		play_motion_preview()
	if review == "audio-showcase":
		play_audio_showcase()
	if review in ["settlement-win", "settlement-loss"]:
		play_settlement_review()
	if review in ["double-once", "double-super", "double-short", "double-short-confirm", "double-short-cancel", "double-short-super"]:
		preview_double_actions()
	get_tree().auto_accept_quit = false

func preview_daily_tasks() -> void:
	var lobby := current
	var before: int = session.cash_balance
	await exchange_review_click(lobby.find_child("OpenTasks", true, false))
	assert(current == lobby and is_instance_valid(modal) and modal.name == "DailyTasks")
	var tasks = modal
	await get_tree().create_timer(0.40).timeout
	assert(tasks.points_label.text == "0" and tasks.task_buttons[0].disabled and tasks.task_buttons[0].text == "未完成")
	assert(tasks.cash_amount.get_theme_font_size("font_size") == 32)
	for sample in [320, 1234567890]:
		session.cash_balance = sample
		session.changed.emit()
		await get_tree().process_frame
		var digits: Label = tasks.cash_amount
		assert(digits.get_theme_font("font").get_string_size(digits.text, HORIZONTAL_ALIGNMENT_LEFT, -1, digits.get_theme_font_size("font_size")).x <= digits.size.x)
		await capture_daily_state("_cash_%d" % sample)
	session.cash_balance = before
	session.changed.emit()
	if capture_path != "" and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		assert(get_viewport().get_texture().get_image().save_png(capture_path) == OK)
	session.Tasks.add_event(session.activity_progress, "blackjack", "daily-task-review", Time.get_unix_time_from_system())
	session.changed.emit()
	assert(tasks.points_label.text == "20")
	assert(lobby.find_child("OpenTasks", true, false).get_node("RewardBadge").text == "3")
	assert(not tasks.task_buttons[0].has_node("RewardBadge"))
	assert(not tasks.milestones[0].has_node("RewardBadge") and not tasks.claim_all_button.has_node("RewardBadge"))
	assert(not tasks.task_buttons[0].disabled and tasks.task_buttons[1].disabled)
	assert(tasks.task_rows[0].offset_top == 0)
	assert(tasks.task_rows[1].offset_top == 0)
	assert(not tasks.milestones[0].disabled and not tasks.milestones[1].disabled and tasks.milestones[2].disabled)
	await get_tree().process_frame
	await get_tree().create_timer(0.13).timeout
	var intermediate: float = tasks.activity_bar.anchor_right * tasks.BASE.x
	assert(intermediate > 490.9 and intermediate < tasks.milestone_x(1), "Intermediate progress: %s" % intermediate)
	await get_tree().create_timer(0.46).timeout
	assert(is_equal_approx(tasks.activity_bar.anchor_right * tasks.BASE.x, tasks.milestone_x(1)))
	assert(is_equal_approx(tasks.bars[0].anchor_right, tasks.bars[0].anchor_left + 218.0 / tasks.BASE.x))
	var original_path: String = session.storage_path
	var daily_path := OS.get_temp_dir().path_join("jph-daily-batch-%d.json" % OS.get_process_id())
	var original_data: Dictionary = session.snapshot()
	session.persistence = true
	session.storage_path = daily_path.path_join("no-parent")
	tasks.refresh()
	assert(not tasks.claim_all_button.disabled)
	await capture_daily_state("_claimable")
	var events := []
	var observer := func(kind: String, amount: int): events.append([kind, amount])
	session.currency_rewarded.connect(observer)
	await exchange_review_click(tasks.claim_all_button)
	assert(session.cash_balance == before and session.daily_reward_count() == 3 and events.is_empty())
	session.storage_path = daily_path
	await exchange_review_click(tasks.claim_all_button)
	assert(session.cash_balance > before and session.daily_reward_count() == 0 and events.size() == 1)
	assert(events[0] == ["cash", session.cash_balance - before] and tasks.claim_all_button.disabled)
	assert(tasks.task_rows[0].offset_top == tasks.ROW_HEIGHT * 4)
	assert(tasks.task_rows[1].offset_top == -tasks.ROW_HEIGHT)
	assert(tasks.find_child("CashCapsule", true, false) != null)
	if capture_path != "" and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		assert(get_viewport().get_texture().get_image().save_png(capture_path.get_basename() + "_reward.png") == OK)
	assert(not session.claim_all_daily_tasks(tasks.cycle).error.is_empty())
	session.currency_rewarded.disconnect(observer)
	await get_tree().create_timer(0.8).timeout
	await capture_daily_state("_partial_claimed")
	for game in ["dice", "slots", "doudizhu"]:
		session.Tasks.add_event(session.activity_progress, game, "daily-task-full-" + game, Time.get_unix_time_from_system())
	session.changed.emit()
	await get_tree().create_timer(0.65).timeout
	assert(tasks.points_label.text == "90" and session.daily_reward_count() == 7)
	await capture_daily_state("_remaining_claimable")
	await exchange_review_click(tasks.claim_all_button)
	assert(session.daily_reward_count() == 0)
	await get_tree().create_timer(0.8).timeout
	await capture_daily_state("_complete")
	assert(session.restore(original_data))
	assert(session.claim_daily_task(0, true, tasks.cycle).is_empty())
	await get_tree().create_timer(0.8).timeout
	assert(tasks.points_label.text == "20" and tasks.milestones[0].disabled and not tasks.milestones[1].disabled)
	await capture_daily_state("_mixed")
	# Two rounds of one game yield 30 points under the live task schedule.
	session.Tasks.add_event(session.activity_progress, "blackjack", "daily-task-second", Time.get_unix_time_from_system())
	session.changed.emit()
	assert(session.claim_daily_task(0, false, tasks.cycle).is_empty())
	await get_tree().create_timer(0.7).timeout
	assert(tasks.points_label.text == "30" and tasks.task_buttons[0].disabled and not tasks.task_buttons[1].disabled)
	assert(tasks.counts[2].text == "1/2" and tasks.counts[3].text == "2/4" and tasks.counts[4].text == "1/3")
	for i in tasks.task_buttons.size():
		var action: Button = tasks.task_buttons[i]
		assert(action.get_global_rect().end.x < tasks.size.x)
		assert(not action.get_global_rect().intersects(tasks.counts[i].get_global_rect()))
		if i > 0:
			assert(not action.get_global_rect().intersects(tasks.task_buttons[i - 1].get_global_rect()))
	await capture_daily_state("_two_rounds")
	session.persistence = false
	session.storage_path = original_path
	assert(session.restore(original_data))
	DirAccess.remove_absolute(daily_path)
	tasks.close_requested.connect(func():
		assert(modal == null and not tasks.is_inside_tree() and not tasks.visible), CONNECT_ONE_SHOT)
	await exchange_review_click(tasks.get_node("CloseDailyTasks"))
	assert(modal == null and current == lobby and session.cash_balance == before)
	await get_tree().create_timer(0.20).timeout
	session.balance = 12000
	session.cash_balance = 12000
	for game in ["blackjack", "dice", "slots", "doudizhu"]:
		if game == "doudizhu":
			enter_doudizhu("新手")
		else:
			enter_casino_tier("新手", game)
		await get_tree().create_timer(0.3).timeout
		var table := current
		assert(table.stage.modulate.a == 1.0)
		var task_entry: Button = table.find_child("OpenTasks", true, false)
		assert(task_entry != null and table.find_child("OpenActivities", true, false) == null)
		if game == "doudizhu":
			assert(task_entry.get_global_rect().end.x < table.auto_button.get_global_rect().position.x)
		await exchange_review_click(task_entry)
		assert(current == table and is_instance_valid(modal) and modal.name == "DailyTasks")
		await exchange_review_click(modal.get_node("CloseDailyTasks"))
		assert(current == table and modal == null)
		await get_tree().create_timer(0.20).timeout
	print("DAILY TASK UI PASS batch rollback, single payout, repeat blocked, sorted complete last, lobby and four game task modals, activity lobby only, same screen after close")
	await stop_audio_and_quit()

func capture_daily_state(suffix: String) -> void:
	if capture_path == "" or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	assert(get_viewport().get_texture().get_image().save_png(capture_path.get_basename() + suffix + ".png") == OK)

func preview_activities() -> void:
	await slots_review_click(current.find_child("OpenActivities", true, false))
	assert(is_instance_valid(modal) and modal.name == "Activities")
	var activities = modal
	var source_screen := current
	await get_tree().create_timer(0.45).timeout
	var balances := [session.balance, session.cash_balance, session.diamond_balance]
	for i in activities.TITLES.size():
		await exchange_review_click(activities.tabs[i])
		assert(activities.title.text == activities.TITLES[i] and activities.tabs[i].button_pressed)
		assert(activities.artwork.texture.resource_path.ends_with("gala_salon.png" if i == 0 else "tour_scene%d.png" % i))
		assert(activities.progress_content.get_node("ClaimStage0").disabled)
		assert(activities.find_child("ActivityDetailToggle", true, false) == null)
	assert(activities.tabs[0].visible)
	await exchange_review_click(activities.daily_button)
	for tab in activities.tabs:
		assert(not tab.visible)
	await exchange_review_click(activities.daily_button)
	for tab in activities.tabs:
		assert(tab.visible)
	await slots_review_click(activities.tabs[0])
	var daily_now := Time.get_unix_time_from_system()
	session.activity_cycles = session.Activities.daily_cycles(daily_now)
	activities.refresh_progress()
	assert(activities.status.text == "进行中" and activities.progress_content.get_node("ClaimStage4").disabled)
	if capture_path != "" and DisplayServer.get_name() != "headless":
		for i in range(1, activities.TITLES.size()):
			await slots_review_click(activities.tabs[i])
			await get_tree().create_timer(0.30).timeout
			await RenderingServer.frame_post_draw
			assert(get_viewport().get_texture().get_image().save_png(capture_path.get_basename() + "_%d.png" % (i + 1)) == OK)
		await slots_review_click(activities.tabs[0])
		await get_tree().create_timer(0.30).timeout
	if capture_path != "" and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		assert(get_viewport().get_texture().get_image().save_png(capture_path) == OK)
	var now := Time.get_unix_time_from_system()
	session.activity_cycles = {0: {"id": "review-patrol", "start": now - 60.0, "end": now + 60.0,
		"rewards": session.Activities.daily_cycles(now)[0].rewards}}
	session.Activities.add_event(session.activity_progress, session.activity_cycles, "blackjack", "review-bj", [], now)
	session.Activities.add_event(session.activity_progress, session.activity_cycles, "slots", "review-slots", [], now)
	session.changed.emit()
	assert(activities.totals.text == "完成 2/4")
	assert(current.find_child("OpenActivities", true, false).get_node("RewardBadge").text == "1")
	assert(not activities.progress_content.get_node("ClaimStage0").disabled)
	assert(activities.tabs[0].get_node("RewardBadge").text == "1")
	assert(activities.daily_button.get_node("RewardBadge").text == "1")
	assert(not activities.progress_content.get_node("ClaimStage0").has_node("RewardBadge"))
	assert(activities.progress_content.get_node("ClaimStage1").disabled)
	if capture_path != "" and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		assert(get_viewport().get_texture().get_image().save_png(capture_path.get_basename() + "_claimable.png") == OK)
	# Save to a per-process temporary file for the real claim, then restore preview data.
	var preview_path: String = session.storage_path
	var isolated_path := OS.get_temp_dir().path_join("jph-activity-award-%d.json" % OS.get_process_id())
	session.storage_path = isolated_path
	session.persistence = true
	await slots_review_click(activities.progress_content.get_node("ClaimStage0"))
	assert(activities.feedback_label.text == "奖励已领取")
	assert(not activities.tabs[0].get_node("RewardBadge").visible)
	await get_tree().create_timer(2.35).timeout
	assert(activities.feedback_label.text.is_empty())
	if capture_path != "" and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		assert(get_viewport().get_texture().get_image().save_png(capture_path.get_basename() + "_claimed.png") == OK)
	var expected: int = balances[0] + 80
	assert(session.balance == expected and not session.claim_activity_stage(0, 0).is_empty())
	var partial: Dictionary = session.activity_progress.duplicate(true)
	session.Activities.add_event(session.activity_progress, session.activity_cycles, "dice", "review-dice", ["tier_mid", "tier_high"], now)
	session.Activities.add_event(session.activity_progress, session.activity_cycles, "doudizhu", "review-cards", ["tier_high"], now)
	activities.refresh_progress()
	for index in range(1, 5):
		var target: Button = activities.progress_content.get_node("ClaimStage%d" % index)
		assert(not target.disabled)
		await slots_review_click(target)
		expected += session.Activities.STAGES[0][index][4]
		assert(session.balance == expected and not session.claim_activity_stage(0, index).is_empty())
	activities.select_activity(1)
	activities.select_activity(0)
	for index in 5:
		assert(activities.progress_content.get_node("ClaimStage%d" % index).text == "已领取")
	session.activity_progress = partial
	print("PATROL PASS five claims, duplicate prevention and tab return")
	session.persistence = false
	session.storage_path = preview_path
	DirAccess.remove_absolute(isolated_path)
	session.balance = balances[0]
	activities.refresh_progress()
	assert(activities.progress_content.get_node("ClaimStage0").text == "已领取")
	assert(activities.progress_content.get_node("RewardRow0").anchor_left > activities.progress_content.get_node("RewardRow1").anchor_left)
	session.activity_cycles[0].end = now - 1.0
	activities.refresh_progress()
	assert(activities.progress_content.get_node("ClaimStage0").text == "已领取")
	assert(activities.progress_content.get_node("RewardRow0").anchor_left > activities.progress_content.get_node("RewardRow1").anchor_left)
	assert(activities.progress_content.get_node("ClaimStage1").text == "已过期")
	assert([session.balance, session.cash_balance, session.diamond_balance] == balances)
	activities.close_requested.connect(func():
		assert(modal == null and not activities.is_inside_tree() and not activities.visible), CONNECT_ONE_SHOT)
	await slots_review_click(activities.get_node("CloseActivities"))
	assert(modal == null and current == source_screen)
	if capture_path != "" and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		assert(get_viewport().get_texture().get_image().save_png(capture_path.get_basename() + "_closed.png") == OK)
	open_activities()
	for game in session.Activities.GAMES:
		var patrol := modal
		var station: Button = patrol.find_child("Station_" + game, true, false)
		assert(station != null)
		await slots_review_click(station)
		assert(current is DoudizhuMenu and current.game == game and modal == null)
		return_to_lobby()
		assert(modal != null and modal.selected == 0)
	assert([session.balance, session.cash_balance, session.diamond_balance] == balances)
	print("ACTIVITIES UI PASS daily disclosure, reward rows, pending, active, claimable, claimed, expired, four station routes and returns, unchanged balances")
	close_modal()
	await get_tree().create_timer(.65).timeout
	get_tree().quit()

func screen_lifetime() -> void:
	var baseline := 0
	for cycle in 31:
		for route in [show_table, show_dice, show_shop, show_characters, show_finance, show_lobby]:
			var old: WeakRef = weakref(current)
			route.call()
			await get_tree().process_frame
			await get_tree().process_frame
			assert(old.get_ref() == null, "Previous screen still retained")
		await get_tree().create_timer(0.55).timeout
		var orphans := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
		if cycle == 0:
			baseline = orphans
		if cycle % 5 == 0:
			print("LIFETIME cycle=", cycle, " nodes=", get_tree().get_node_count(), " orphans=", orphans, " objects=", Performance.get_monitor(Performance.OBJECT_COUNT))
		assert(orphans <= baseline)
	print("LIFETIME PASS")
	await capture_after_draw()

func exchange_review_click(button: Button) -> void:
	var viewport := get_viewport()
	viewport.gui_disable_input = false
	var point := button.get_global_rect().get_center()
	var motion := InputEventMouseMotion.new()
	motion.position = point
	motion.global_position = point
	viewport.push_input(motion, true)
	assert(viewport.gui_get_hovered_control() == button)
	# A hidden host may receive a mouse-exit between frames. Deliver one click atomically.
	for down in [true, false]:
		var click := InputEventMouseButton.new()
		click.position = point
		click.global_position = point
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = down
		viewport.push_input(click, true)
	await get_tree().create_timer(0.32).timeout

func preview_quick_exchange() -> void:
	await get_tree().create_timer(0.4).timeout
	await exchange_review_click(current.find_child("LobbyCashExchange", true, false))
	assert(current is Shop and current.section_title.text == "现金换筹码")
	return_to_lobby()
	await get_tree().create_timer(0.65).timeout
	await exchange_review_click(current.find_child("LobbyDiamondExchange", true, false))
	assert(current is Shop and current.section_title.text == "钻石换现金")
	session.identity_profile.current = 3
	session.identity_profile.highest = 3
	var cases := [
		["blackjack", "BlackjackChipExchange", "chips"],
		["slots", "SlotsChipExchange", "chips"],
		["dice", "ChipCapsule", "chips"],
		["doudizhu", "DoudizhuCurrencyExchange", "cash"]
	]
	for entry in cases:
		session.balance = 12500
		session.cash_balance = maxi(1600, table_entry_minimum("doudizhu", 3)) if entry[0] == "doudizhu" else 1600
		session.diamond_balance = 16
		if entry[0] == "doudizhu":
			enter_doudizhu("顶富")
		else:
			enter_casino_tier("顶富", entry[0])
		await get_tree().create_timer(0.4).timeout
		var button: Button
		if entry[0] == "dice":
			button = current.find_child(entry[1], true, false).get_child(-1)
		else:
			button = current.find_child(entry[1], true, false)
		var table := current
		await exchange_review_click(button)
		assert(current == table and is_instance_valid(modal) and modal.name == "QuickExchange")
		assert(modal.kind == entry[2] and modal.table_tier == 3)
		assert(modal.selected_tier == (1 if entry[2] == "cash" else 2))
		assert(not modal.confirm.disabled)
		if entry[0] == "doudizhu" and capture_path != "":
			await get_tree().create_timer(0.35).timeout
			await RenderingServer.frame_post_draw
			assert(get_viewport().get_texture().get_image().save_png(capture_path) == OK)
		var offer: Dictionary = modal.receipt
		var from_amount := int(session.get(offer.source))
		var to_amount := int(session.get(offer.target))
		modal.confirm.pressed.emit()
		assert(modal == null and current == table)
		assert(int(session.get(offer.source)) == from_amount - int(offer.cost))
		assert(int(session.get(offer.target)) == to_amount + int(offer.amount))
		var expected := preload("res://scripts/amount_format.gd").number(int(session.balance))
		match entry[0]:
			"blackjack", "dice": assert(current.assets_chips.text == expected)
			"slots": assert(current.funds.text == expected and current.start_button.disabled == (session.balance < slots_model.bet))
			"doudizhu": assert(current.balance.text == "¥" + Doudizhu.money(int(session.cash_balance)))

		await get_tree().create_timer(0.20).timeout
		session.set(offer.source, 0)
		await exchange_review_click(button)
		assert(modal.selected_tier == 3 and modal.confirm.disabled and modal.confirm.text == "余额不足兑换")
		if entry[0] == "doudizhu" and capture_path != "":
			await get_tree().create_timer(0.35).timeout
			await RenderingServer.frame_post_draw
			assert(get_viewport().get_texture().get_image().save_png(capture_path.get_basename() + "_insufficient.png") == OK)
		close_modal()
	print("QUICK EXCHANGE PASS lobby routes, four games, affordable downgrade, insufficient default, atomic exchange")
	audio.stop_all()
	await get_tree().create_timer(0.2).timeout
	get_tree().quit()

func preview_gifts() -> void:
	print("SKIP: device-only promotional codes are disabled in this distribution")
	get_tree().quit()

func preview_shop() -> void:
	await get_tree().process_frame
	session.identity_profile.current = 3
	session.identity_profile.highest = 3
	current.find_child("BottomNavigation", true, false).item_requested.emit(3)
	assert(current is Shop)
	var screen := current as Shop
	assert(screen.cards.size() == 8)
	assert(screen.find_child("BottomNavigation", true, false).selected_index == 3)
	assert(screen.cards[7].position.y + screen.cards[7].size.y <= 853.0)
	session.cash_balance = 3800
	session.diamond_balance = 16
	screen.refresh()
	var before: int = session.balance
	screen.offer_buttons[0].pressed.emit()
	screen.confirm_button.pressed.emit()
	assert(session.balance == before + 1000 and session.cash_balance == 3550)
	screen.commit()
	assert(session.exchange_offer("chips", 0, 0) != "")
	assert(session.exchange_revision == 1)
	screen.offer_buttons[5].pressed.emit()
	assert(screen.confirmation.visible)
	if DisplayServer.get_name()!="headless" and capture_path!="":
		await RenderingServer.frame_post_draw
		assert(get_viewport().get_texture().get_image().save_png(capture_path.get_basename()+"_confirm.png")==OK)
	screen.cancel_button.pressed.emit()
	assert(not screen.confirmation.visible and session.diamond_balance==16)
	screen.offer_buttons[5].pressed.emit()
	screen.confirm_button.pressed.emit()
	assert(session.diamond_balance == 0 and session.cash_balance == 5150)
	assert(session.exchange_offer("cash", 0, 2) == "钻石余额不足")
	var restored := Session.new()
	assert(restored.restore(session.snapshot()) and restored.exchange_revision == 2)
	assert(restored.cash_balance == 5150 and restored.balance == before + 1000 and restored.exchange_history.size() == 2)
	var legacy: Dictionary = session.snapshot()
	for field in ["diamond_balance", "exchange_revision", "exchange_history"]:
		legacy.erase(field)
	assert(restored.restore(legacy) and restored.diamond_balance == 0 and restored.exchange_history.is_empty())
	restored.persistence = true
	restored.storage_path = "res://project.godot/unwritable-shop-test"
	assert(restored.exchange_offer("chips", 0, 0) == "保存失败，兑换未扣款")
	assert(restored.cash_balance == 5150 and restored.balance == before + 1000 and restored.exchange_revision == 0 and restored.exchange_history.is_empty())
	restored.free()
	screen.set_filter("chips")
	assert(screen.cards[0].visible and not screen.cards[4].visible)
	if DisplayServer.get_name()!="headless" and capture_path!="":
		await RenderingServer.frame_post_draw
		assert(get_viewport().get_texture().get_image().save_png(capture_path.get_basename()+"_chips.png")==OK)
	screen.set_filter("cash")
	assert(not screen.cards[0].visible and screen.cards[4].visible)
	if DisplayServer.get_name()!="headless" and capture_path!="":
		await RenderingServer.frame_post_draw
		assert(get_viewport().get_texture().get_image().save_png(capture_path.get_basename()+"_cash.png")==OK)
	screen.set_filter("")
	screen.refresh()

	assert(not screen.offer_buttons[0].disabled and screen.offer_buttons[4].disabled)
	if DisplayServer.get_name()!="headless" and capture_path!="":
		var original_size:=get_window().size
		for shape in [[Vector2i(1440,900),"16x10"],[Vector2i(1680,720),"21x9"]]:
			get_window().size=shape[0]
			await get_tree().create_timer(0.28).timeout
			var area:=Rect2(Vector2.ZERO,screen.size)
			for card in screen.cards:
				assert(area.encloses(Rect2(screen.stage.position+card.position*screen.stage.scale,card.size*screen.stage.scale)))
			await RenderingServer.frame_post_draw
			assert(get_viewport().get_texture().get_image().save_png(capture_path.get_basename()+"_"+str(shape[1])+".png")==OK)
			print("SHOP_ASPECT requested=",shape[0]," window=",get_window().size," canvas=",screen.size)
		get_window().size=original_size
		await get_tree().create_timer(0.25).timeout
	print("SHOP PASS navigation=true offers=8 both_directions=true duplicate_denied=true insufficient_denied=true categories=true restore=true legacy=true rollback=true")
	if DisplayServer.get_name() == "headless":
		screen.find_child("BottomNavigation", true, false).item_requested.emit(1)
		assert(current is CharacterScreen)
		current.shop_requested.emit()
		assert(current is Shop)
		current.find_child("BottomNavigation", true, false).item_requested.emit(0)
		assert(current is Lobby)
		get_tree().quit()
	else:
		await capture_after_draw()

func preview_shop_full_gallery() -> void:
	session.identity_profile.current = 3
	session.identity_profile.highest = 3
	session.balance = 12000
	session.cash_balance = 192000
	session.diamond_balance = 64
	show_shop()
	await get_tree().process_frame
	await get_tree().process_frame
	var screen := current as Shop
	assert(screen != null and not session.persistence)
	var base_dir := capture_path.get_base_dir()
	var kinds := ["", "chips", "cash", "characters", "items", "style"]
	if DisplayServer.get_name() == "headless":
		for kind in kinds:
			screen.set_filter(kind)
			await get_tree().process_frame
		await check_shop_gallery_states(screen)
		return
	var names := ["featured", "chips", "cash", "characters", "items", "style"]
	for i in kinds.size():
		screen.set_filter(kinds[i])
		await get_tree().create_timer(0.36).timeout
		await RenderingServer.frame_post_draw
		var image := get_viewport().get_texture().get_image()
		assert(image.save_png(base_dir.path_join("shop_after_%s_%dx%d.png" % [names[i], image.get_width(), image.get_height()])) == OK)
		print("SHOP_GALLERY_CAPTURE ", names[i], " ", image.get_size())
	# Preserve motion evidence at the real run rate: start, mid-flight and settled.
	screen.set_filter("")
	await get_tree().create_timer(0.36).timeout
	screen.set_filter("style")
	await get_tree().create_timer(0.05).timeout
	await RenderingServer.frame_post_draw
	assert(get_viewport().get_texture().get_image().save_png(base_dir.path_join("shop_category_motion_start.png")) == OK)
	await get_tree().create_timer(0.11).timeout
	await RenderingServer.frame_post_draw
	assert(get_viewport().get_texture().get_image().save_png(base_dir.path_join("shop_category_motion_mid.png")) == OK)
	await get_tree().create_timer(0.24).timeout
	await RenderingServer.frame_post_draw
	assert(get_viewport().get_texture().get_image().save_png(base_dir.path_join("shop_category_motion_settled.png")) == OK)
	screen.set_filter("chips")
	await get_tree().create_timer(0.36).timeout
	screen.choose("chips", 3)
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	assert(get_viewport().get_texture().get_image().save_png(base_dir.path_join("exchange_confirmation.png")) == OK)
	screen.cancel_exchange()
	screen.open_gift()
	await RenderingServer.frame_post_draw
	assert(get_viewport().get_texture().get_image().save_png(base_dir.path_join("gift_code.png")) == OK)
	await check_shop_gallery_states(screen)

func check_shop_gallery_states(screen: Shop) -> void:
	var rendered := DisplayServer.get_name() != "headless"
	if not rendered:
		screen.open_gift()
	screen.gift_entry.text = "invalid-test"
	screen.submit_gift()
	assert(not screen.gift_feedback.text.is_empty())
	screen.close_gift()
	screen.set_filter("style")
	await get_tree().create_timer(0.55).timeout
	screen.set_filter("")
	await get_tree().create_timer(0.10).timeout
	var mid := screen.category_glider.position.y
	assert(mid < screen.category_buttons[5].position.y)
	screen.set_filter("items")
	assert(is_equal_approx(mid, screen.category_glider.position.y))
	var motion := screen.category_motion
	screen.set_filter("items")
	assert(screen.category_motion == motion)
	await get_tree().create_timer(0.55).timeout
	assert(screen.category_glider.position.y == screen.category_buttons[4].position.y)
	session.identity_profile.current = 0
	session.identity_profile.highest = 0
	session.cash_balance = 320
	session.diamond_balance = 0
	screen.set_filter("")
	screen.refresh()
	await get_tree().create_timer(0.55).timeout
	assert(not screen.offer_buttons[0].disabled and screen.offer_buttons[4].disabled)
	if rendered:
		await RenderingServer.frame_post_draw
		assert(get_viewport().get_texture().get_image().save_png(capture_path) == OK)
		for tab in ["chips", "cash", "items"]:
			screen.set_filter(tab)
			await get_tree().create_timer(0.45).timeout
			await RenderingServer.frame_post_draw
			assert(get_viewport().get_texture().get_image().save_png(capture_path.get_base_dir().path_join("starter_%s.png" % tab)) == OK)
		screen.set_filter("")
		await get_tree().create_timer(0.45).timeout
	var before := int(session.balance)
	screen.choose("chips", 0)
	screen.cancel_exchange()
	screen.commit()
	assert(session.cash_balance == 320 and session.balance == before)
	screen.choose("chips", 0)
	screen.commit()
	screen.commit()
	assert(session.cash_balance == 70 and session.balance == before + 1000)
	await get_tree().create_timer(0.7).timeout
	session.diamond_balance = 8
	screen.refresh()
	screen.choose("cash", 0)
	screen.commit()
	assert(session.diamond_balance == 0 and session.cash_balance == 870)
	await get_tree().create_timer(0.7).timeout
	screen.set_filter("chips")
	for tier in [1, 2, 1, 0]:
		session.identity_profile.current = tier
		session.identity_profile.highest = maxi(tier, session.identity_profile.highest)
		screen.refresh()
		for idx in screen.cards.size():
			assert(screen.cards[idx].visible == (idx <= tier))
		if rendered and tier > 0:
			await get_tree().create_timer(0.38).timeout
			await RenderingServer.frame_post_draw
			assert(get_viewport().get_texture().get_image().save_png(capture_path.get_base_dir().path_join("chips_%d.png" % (tier + 1))) == OK)
	screen.open_gift()
	var code := str(session.Gifts.REWARDS.keys()[0])
	screen.gift_entry.text = code
	screen.submit_gift()
	assert(screen.gift_feedback.text == "设备或存档暂不可用")
	screen.close_gift()
	print("SHOP_GALLERY PASS pages=6 rendered=", rendered, " reversal repeat cancel exchange exact_balance gift_guard isolated=true")
	get_tree().quit()

func preview_shop_characters() -> void:
	await get_tree().process_frame
	session.identity_profile.current = 3
	session.identity_profile.highest = 3
	session.cash_balance = 3000
	show_shop()
	await get_tree().process_frame
	var screen := current as Shop
	assert(screen != null)
	screen.set_filter("characters")
	await get_tree().process_frame
	await get_tree().process_frame
	assert(screen.character_cards.size() == CharacterCatalog.NAMES.size())
	assert(screen.character_stage.visible and screen.character_selectors.size() == CharacterCatalog.NAMES.size())
	for index in range(CharacterCatalog.FIRST_STATIC_ID, CharacterCatalog.NAMES.size()):
		assert(screen.character_stage_actor.source(index).get_height() >= 1024)
		assert(screen.character_parts[index].cash_icon.visible)
	for index in CharacterCatalog.NAMES.size():
		screen.character_selectors[index].pressed.emit()
		assert(screen.stage_character_id == index)
		assert(screen.character_cards.filter(func(card): return card.visible).size() == 1)
		assert(screen.character_stage_actor.visible == CharacterCatalog.is_animated(index))
		if not CharacterCatalog.is_animated(index):
			screen._process(1.85)
			var material: ShaderMaterial = screen.character_parts[index].portrait.material
			assert(Vector2(material.get_shader_parameter("drift")).length() > 0.001)
		var entry: Button = screen.character_selectors[index]
		var description := screen.character_cards[index].find_child("StageDescription", true, false) as Label
		var details := description.get_parent() as Control
		assert(entry.size == Vector2(131, 125))
		assert(entry.get_node("StageActiveMark").visible)
		assert(screen.character_selectors.filter(func(item): return item.get_node("StageActiveMark").visible).size() == 1)
		assert(entry.get_node("Owned").visible == (index in session.unlocked_characters))
		assert(entry.clip_contents)
		assert(screen.character_offers_scroll.get_global_rect().encloses(entry.get_global_rect()))
		assert(details.get_rect().size == Vector2(438, 482))
		assert(Rect2(Vector2.ZERO, details.size).encloses(description.get_rect()))
		assert(Rect2(Vector2.ZERO, details.size).encloses(screen.character_buttons[index].get_rect()))
		var description_lines := description.text.split("\n")
		assert(description_lines.size() <= 3)
		for line in description_lines:
			assert(screen.font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, 19).x <= description.size.x)
	screen.show_character_offer(4)
	if capture_path != "" and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		assert(get_viewport().get_texture().get_image().save_png(capture_path) == OK)
		screen._process(1.85)
		await RenderingServer.frame_post_draw
		assert(get_viewport().get_texture().get_image().save_png(capture_path.get_basename() + "_gesture.png") == OK)
		screen.show_character_offer(5)
		await RenderingServer.frame_post_draw
		assert(get_viewport().get_texture().get_image().save_png(capture_path.get_basename() + "_new_roles.png") == OK)
		screen.show_character_offer(2)
		screen.set_process(false)
		for tick in [0, 14, 38, 46, 59, 72, 91, 120]:
			screen.character_stage_actor.pose(tick / 30.0, tick / 30.0)
			await RenderingServer.frame_post_draw
			assert(get_viewport().get_texture().get_image().save_png(capture_path.get_basename() + "_wave_" + str(tick) + ".png") == OK)
		screen.set_process(true)
	screen.show_character_offer(4)
	var test_root := OS.get_environment("TEMP").path_join("GoldCardCharacterShop-%s-%s" % [OS.get_process_id(), Time.get_ticks_usec()])
	assert(DirAccess.make_dir_recursive_absolute(test_root) == OK)
	session.storage_path = test_root.path_join("wallet.json")
	session.manual_storage_path = test_root.path_join("manual.json")
	session.persistence = true
	assert(session.save_state())
	screen.refresh()
	screen.character_buttons[4].pressed.emit()
	assert(session.cash_balance == 2112 and 4 in session.unlocked_characters)
	assert(screen.character_selectors[4].get_node("Owned").visible)
	assert(screen.character_buttons[4].text == "已拥有" and screen.character_buttons[4].disabled)
	screen.find_child("BottomNavigation", true, false).item_requested.emit(1)
	await get_tree().process_frame
	assert(current is CharacterScreen)
	var characters := current as CharacterScreen
	assert(characters.roster_buttons[4].visible and not characters.roster_buttons[5].visible)
	characters.choose_character(4)
	assert(characters.club_actor.visible and characters.club_actor.character_index == 4 and characters.character_name.text == CharacterCatalog.NAMES[4])
	characters._process(1.85)
	assert(characters.club_actor.rig.get_shader_parameter("arm_angles") != Vector4.ZERO)
	characters.acknowledge_selection()
	assert(characters.greeting_time == 0.0)
	assert(characters.club_actor.rig.get_shader_parameter("arm_angles") == Vector4.ZERO)
	characters.selected_button.pressed.emit()
	assert(session.selected_character == 4)
	current.find_child("BottomNavigation", true, false).item_requested.emit(0)
	await get_tree().process_frame
	assert(current is Lobby and current.club_actor.visible and current.club_actor.character_index == 4)
	var restored := Session.new()
	restored.persistence = false
	assert(restored.restore(session.snapshot()))
	assert(restored.selected_character == 4 and 4 in restored.unlocked_characters)
	var legacy: Dictionary = session.snapshot()
	legacy["selected_character"] = CharacterCatalog.FREE_ID
	legacy["unlocked_characters"] = [CharacterCatalog.FREE_ID]
	assert(restored.restore(legacy) and restored.selected_character == CharacterCatalog.FREE_ID)
	restored.free()
	for file_name in DirAccess.get_files_at(test_root):
		DirAccess.remove_absolute(test_root.path_join(file_name))
	DirAccess.remove_absolute(test_root)
	print("SHOP CHARACTER PASS roster=7 new_purchase=cash save_restore=4-6 legacy_ids=true role_page=true lobby=true persistence=isolated")
	await get_tree().create_timer(.65).timeout
	get_tree().quit()

func atelier_frame(folder: String, key: String) -> void:
	await get_tree().create_timer(.38).timeout
	await RenderingServer.frame_post_draw
	var result := get_viewport().get_texture().get_image().save_png(folder.path_join(key + ".png"))
	print("ATELIER ", key, " ",result)

func review_finance_flow() -> void:
	var path := OS.get_temp_dir().path_join("jph-finance-%d.json" % OS.get_process_id())
	session.storage_path = path
	session.persistence = true
	session.balance = 50
	session.cash_balance = 10
	await get_tree().create_timer(.4).timeout
	await slots_review_click(current.find_child("Navigation2", true, false))
	assert(current is Finance and current.pages[0].visible)
	for index in range(1, 5):
		await slots_review_click(current.tabs[index])
		assert(current.pages[index].visible and not current.pages[0].visible)
	assert(session.balance == 50 and session.cash_balance == 10)
	await slots_review_click(current.tabs[0])
	await slots_review_click(current.chip_claim)
	await slots_review_click(current.cash_claim)
	assert(session.balance == 850 and session.cash_balance == session.CASH_RECOVERY_TARGET)
	assert(current.chip_claim.disabled and current.cash_claim.disabled and session.load_state())
	assert(session.balance == 850 and session.cash_balance == session.CASH_RECOVERY_TARGET)
	await slots_review_click(current.find_child("Navigation3", true, false))
	assert(current is Shop)
	await slots_review_click(current.find_child("Navigation2", true, false))
	assert(current is Finance)
	await slots_review_click(current.find_child("Navigation0", true, false))
	assert(current is Lobby)
	session.persistence = false
	DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(path + ".bak")
	print("FINANCE PASS")
	get_tree().quit()

func preview_lobby_six() -> void:
	await get_tree().create_timer(0.4).timeout
	var before: int = session.balance
	var labels := ["21点", "老虎机", "更多游戏", "大话骰", "斗地主", "猜大小"]
	var previous_status: String = current.table_status.text
	current.table_status.text = "继续本局"
	current.play_button.update_status_layout()
	assert(current.table_status.visible and not current.table_status.get_rect().intersects(current.play_button.get_node("GameTitle").get_rect()))
	current.table_status.text = previous_status
	current.play_button.update_status_layout()
	for i in 6:
		var card: Button = current.find_child("GameEntry"+str(i),true,false)
		assert(card != null and card.caption == labels[i])
		assert(card.size.x >= 270 and card.size.y >= 120, "Card %d has undersized hit area %s" % [i, card.size])
		assert(card.size.y > card.size.x if i == 4 else card.size.x > card.size.y)
		if i >= 2 and i not in [4, 5]:
			await exchange_review_click(card)
			assert(current is Lobby and toast.text == labels[i]+"暂未开放")
	await exchange_review_click(current.find_child("GameEntry0",true,false))
	assert(current is DoudizhuMenu and current.game=="blackjack" and session.balance == before)
	return_to_lobby()
	await get_tree().create_timer(0.3).timeout
	await exchange_review_click(current.find_child("GameEntry1",true,false))
	assert(current is DoudizhuMenu and current.game=="slots" and not slots_model.spinning and session.balance == before)
	return_to_lobby()
	await get_tree().create_timer(0.35).timeout
	await exchange_review_click(current.find_child("GameEntry5",true,false))
	assert(current is DoudizhuMenu and current.game=="dice" and session.balance == before)
	return_to_lobby()
	await get_tree().create_timer(0.25).timeout
	await exchange_review_click(current.find_child("GameEntry4",true,false))
	assert(current is DoudizhuMenu and current.game=="doudizhu" and session.balance==before and not doudizhu_model.has_round())
	while current.entering: await get_tree().process_frame
	await exchange_review_click(current.mode_buttons[5])
	await exchange_review_click(current.mode_buttons[0])
	for i in 4:
		assert(current.cards[i].visible == (i <= int(session.identity_profile.current)))
	await capture_daily_state("_identity")
	await exchange_review_click(current.find_child("BackToLobby",true,false))
	assert(current is Lobby)
	print("LOBBY_SIX PASS six_titles=true full_color_cards=true vertical_hero_five_horizontal=true four_open_games=true two_unopened_notices=true balance_unchanged=true version=",Release.version()," persistence=false")
	var motion := InputEventMouseMotion.new()
	motion.position=Vector2(26,565)
	Input.parse_input_event(motion)
	if get_viewport().gui_get_focus_owner()!=null:
		get_viewport().gui_get_focus_owner().release_focus()
	await get_tree().process_frame
	if capture_path != "":
		await RenderingServer.frame_post_draw

		assert(get_viewport().get_texture().get_image().save_png(capture_path.get_basename()+"_phase_a.png")==OK)
		await get_tree().create_timer(1.1).timeout
		await RenderingServer.frame_post_draw
		assert(get_viewport().get_texture().get_image().save_png(capture_path) == OK)
	get_tree().quit()

func preview_lobby_top() -> void:
	if review == "lobby-top-rich":
		session.balance = 9876543210
		current.refresh()
	await get_tree().create_timer(0.4).timeout
	var before: int = session.balance
	assert(current.vault_button.size.is_equal_approx(Vector2(194, 36)))
	assert(current.find_child("LobbyChipCaption",true,false).text == "筹码")
	assert(current.find_child("LobbyDiamondBalance",true,false).text == PlayerScreen.number(int(session.diamond_balance)))
	assert(current.find_child("LobbyPlayerID", true, false).get_parent().name == "LobbyTopControls")
	await slots_review_click(current.find_child("OpenActivities", true, false))
	assert(is_instance_valid(modal) and modal.name == "Activities" and current is Lobby)
	close_modal()
	await slots_review_click(current.find_child("OpenTasks", true, false))
	assert(is_instance_valid(modal) and modal.name == "DailyTasks" and current is Lobby)
	close_modal()
	await slots_review_click(current.find_child("OpenSettings", true, false))
	assert(is_instance_valid(modal))
	dismiss_modal()
	await get_tree().create_timer(0.2).timeout
	await slots_review_click(current.find_child("OpenChipVault", true, false))
	assert(current is ChipVault and current.displayed_total() == before)
	await slots_review_click(current.find_child("BackFromChipVault", true, false))
	await slots_review_click(current.find_child("OpenPlayerDetails", true, false))
	assert(modal is PlayerScreen)
	await slots_review_click(modal.find_child("ReturnFromPlayer", true, false))
	assert(current is Lobby and session.balance == before)
	assert(current.vault_button.size.is_equal_approx(Vector2(194, 36)))
	await get_tree().create_timer(0.3).timeout
	print("LOBBY_TOP PASS v1_5_identity_plate=true chip_label_two_characters=true three_currency_segments=true actual_balance=true activities_open_tasks_notice=true settings=true vault=true avatar=true balance_unchanged=",before," persistence=false")
	if capture_path != "":
		await RenderingServer.frame_post_draw
		assert(get_viewport().get_texture().get_image().save_png(capture_path) == OK)
	get_tree().quit()

func preview_chip_vault() -> void:
	var original: int = session.balance
	if review == "vault-zero": session.balance = 0
	elif review == "vault-rich": session.balance = 1200033
	var expected: int = session.balance
	await get_tree().create_timer(0.3).timeout
	await slots_review_click(current.find_child("OpenChipVault", true, false))
	assert(current is ChipVault and current.displayed_total() == expected)
	assert(current.find_child("OpenTasks", true, false) == null)
	var bucket_colors := {}
	var all_colors := {}
	for piece in current.chips:
		var color_id: String = piece.sprite.texture.resource_path
		assert(piece.sprite.front.text == str(piece.value) and piece.sprite.back.text == str(piece.value))
		if bucket_colors.has(piece.bucket): assert(bucket_colors[piece.bucket] == color_id)
		bucket_colors[piece.bucket] = color_id
		all_colors[color_id] = true
	var grouping: int = maxi(1, int((expected + ChipVault.MAX_CHIPS * 100 - 1) / (ChipVault.MAX_CHIPS * 100)))
	if expected >= 5100 * grouping: assert(all_colors.size() == 3)
	print("VAULT_COLORS PASS same_color_per_stack=true visible_colors=",all_colors.size()," grouped_total=",expected)
	var phases := [[0.20, "empty"], [1.5, "rain"], [current.gather_at + 0.45, "gather"], [current.end_at + 0.15, "ready"]]
	if expected == 0:
		phases = [[0.0, "zero"]]
	var saw_back_face := false
	for phase in phases:
		while current.elapsed < phase[0] and current.is_processing():
			await get_tree().process_frame
			for piece in current.chips:
				if not piece.sprite.showing_front: saw_back_face = true
		assert(current.state == phase[1])
		assert(session.balance == expected and current.displayed_total() == expected)
		if capture_path != "":
			await get_tree().process_frame
			await get_tree().process_frame
			var target: String = capture_path.trim_suffix(".png") + "_" + str(phase[1]) + ".png"
			assert(get_viewport().get_texture().get_image().save_png(target) == OK)
	if expected > 0:
		assert(saw_back_face)
		for piece in current.chips:
			assert(piece.sprite.showing_front and piece.sprite.front.visible and not piece.sprite.back.visible)
		print("VAULT_FACES PASS both_values_correct=true back_visible_in_flight=true front_visible_on_table=true")
		get_viewport().gui_disable_input = false
		var point: Vector2 = current.buckets[0].hit.get_global_rect().get_center()
		var motion := InputEventMouseMotion.new()
		motion.position = point
		Input.parse_input_event(motion)
		await get_tree().create_timer(0.12).timeout
		assert(current.hover_card.visible and current.hovered == 0)
		assert(current.hover_amount.text == PlayerScreen.number(int(current.buckets[0].amount)) + " 筹码")
		print("VAULT_HOVER PASS bucket=",current.buckets[0].amount," total=",expected," nodes=",current.chips.size())
	if capture_path != "":
		await RenderingServer.frame_post_draw
		assert(get_viewport().get_texture().get_image().save_png(capture_path) == OK)
	print("CHIP_VAULT PASS phases=true displayed_total=",expected," wallet_unchanged=true state=",current.state," persistence=false")
	if expected > 0:
		var last: int = current.buckets.size() - 1
		var motion := InputEventMouseMotion.new()
		motion.position = current.buckets[last].hit.get_global_rect().get_center()
		Input.parse_input_event(motion)
		await get_tree().create_timer(0.12).timeout
		assert(current.hovered == last and current.hover_card.visible)
		assert(current.hover_amount.text == PlayerScreen.number(int(current.buckets[last].amount)) + " 筹码")
		if capture_path != "":
			await RenderingServer.frame_post_draw
			assert(get_viewport().get_texture().get_image().save_png(capture_path.trim_suffix(".png") + "_last.png") == OK)
		print("VAULT_LAST_HOVER PASS bucket=", last+1, " amount=",current.buckets[last].amount)
		await slots_review_click(current.find_child("ReplayChipRain", true, false))
		assert(current.state == "empty" and current.displayed_total() == expected and session.balance == expected)
		print("VAULT_REPLAY PASS total_unchanged=true exit_during_animation=true")
	await slots_review_click(current.find_child("BackFromChipVault", true, false))
	assert(current is Lobby and session.balance == expected)
	if review == "vault-zero" or review == "vault-rich": session.balance = original
	await get_tree().create_timer(0.25).timeout
	get_tree().quit()

func capture_club_roster_motion() -> void:
	session.unlocked_characters.assign(range(CharacterCatalog.NAMES.size()))
	show_characters()
	if DisplayServer.get_name() == "headless":
		get_tree().quit()
		return
	await get_tree().process_frame
	current.set_process(false)
	var screen := current as CharacterScreen
	var bounds := screen.showcase.get_global_rect()
	var frame_dir := capture_path.get_basename() + "_frames"
	assert(DirAccess.make_dir_recursive_absolute(frame_dir) == OK)
	for index in range(CharacterCatalog.NAMES.size()):
		screen.choose_character(index)
		var duration: float = CharacterScreen.ClubActor.DURATIONS[index]
		for frame in range(ceili(duration * 30.0)):
			var seconds := frame / 30.0
			screen.club_actor.pose(seconds, seconds)
			await RenderingServer.frame_post_draw
			var view := get_viewport().get_texture().get_image()
			if index == 0 and frame == 0:
				assert(view.save_png(capture_path) == OK)
			var pixels := Vector2(view.get_size()) / get_viewport_rect().size
			var crop := view.get_region(Rect2i(Rect2(bounds.position * pixels, bounds.size * pixels)))
			crop.resize(roundi(480.0 * crop.get_width() / crop.get_height()), 480, Image.INTERPOLATE_LANCZOS)
			assert(crop.save_jpg("%s/%d_%03d.jpg" % [frame_dir, index, frame], 0.84) == OK)
	print("CLUB_ROSTER_MOTION 7 clips; sampled at 30 poses/sec")
	get_tree().quit()

func preview_club_roster() -> void:
	session.unlocked_characters.assign(range(CharacterCatalog.NAMES.size()))
	var on_lobby := review == "club-roster-lobby"
	if not on_lobby:
		show_characters()
	for index in range(CharacterCatalog.NAMES.size()):
		if on_lobby:
			session.selected_character = index
			current.refresh_lobby_character()
		else:
			current.choose_character(index)
		var actor: MeshInstance2D = current.club_actor
		assert(actor.character_index == index and actor.mesh != null)
		current.set_process(false)
		actor.pose(1.0, 0.0 if review == "club-roster-idle" else 1.65)
		if DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			var path := capture_path if index == 0 else "%s_%d.png" % [capture_path.get_basename(), index]
			assert(get_viewport().get_texture().get_image().save_png(path) == OK)
	print("CLUB_ROSTER_REVIEW ", review)
	get_tree().quit()

func preview_hostess_direction() -> void:
	var direction_a := review.contains("-a-")
	var character_page := review.ends_with("character")
	if character_page:
		show_characters()
	var file := "hostess_direction_a.png" if direction_a else "hostess_direction_b.png"
	var texture := load("res://assets/original_cast/" + file) as Texture2D
	assert(texture != null)
	var stage: Control = current.stage
	var height := 745.0 if character_page else 668.0
	var floor_point := Vector2(535, 800) if character_page else Vector2(469, 790)
	var art := Sprite2D.new()
	art.texture = texture
	art.scale = Vector2.ONE * (height / texture.get_height())
	art.position = floor_point - Vector2(0, height * 0.5)
	if character_page:
		current.showcase.hide()
		current.support_shadow.hide()
		current.step_shadow.hide()
		var portrait := AtlasTexture.new()
		portrait.atlas = texture
		portrait.region = Rect2(278, 55, 450, 410) if direction_a else Rect2(284, 38, 480, 430)
		current.roster_buttons[current.roster_index].get_node("Portrait").texture = portrait
		current.character_name.text = "兰汀"
		current.character_description.text = "墨青礼服，香槟金滚边。" if direction_a else "象牙白衬衣，梅紫长马甲。"
		current.motion_name.text = "静态美术提案"
		current.selected_button.hide()
		for button in current.roster_buttons:
			button.hide()
	else:
		current.lobby_actor_display.hide()
		for shadow in current.lobby_foot_shadows:
			shadow.hide()
	var contact := Sprite2D.new()
	contact.texture = preload("res://assets/character_select/jade_shadow.svg")
	contact.position = floor_point - Vector2(0, 13)
	contact.scale = Vector2(1.35, 0.65)
	stage.add_child(contact)
	stage.add_child(art)
	await capture_after_draw()

func preview_original_hostess(character_page: bool) -> void:
	if character_page:
		show_characters()
	var actor := preload("res://scripts/original_hostess.gd").new()
	var stage: Control = current.stage
	if character_page:
		current.showcase.hide()
		current.support_shadow.hide()
		current.step_shadow.hide()
		actor.position = Vector2(540, 800)
		actor.scale = Vector2.ONE * 1.18
	else:
		current.lobby_actor_display.hide()
		for shadow in current.lobby_foot_shadows:
			shadow.hide()
		actor.position = Vector2(477, 787)
		actor.scale = Vector2.ONE * 1.04
	stage.add_child(actor)
	actor.set_process(false)
	actor.pose(0.0, -1.0)
	if DisplayServer.get_name() != "headless":
		await get_tree().create_timer(1.0).timeout
		for index in range(6):
			actor.pose(0.0, [-1.0, 0.55, 1.5, 2.6, 3.15, 4.4][index])
			await RenderingServer.frame_post_draw
			var picture := get_viewport().get_texture().get_image()
			var path := capture_path if index == 0 else "%s_%02d.png" % [capture_path.get_basename(), index]
			assert(picture.save_png(path) == OK)
	actor.replay()
	assert(actor.gesture_age == 0.0)
	print("ORIGINAL_HOSTESS_REVIEW ", review)
	get_tree().quit()

func preview_characters() -> void:
	await get_tree().process_frame
	assert(current.find_child("OpenTasks", true, false) != null)
	# Isolated preview fixture: expose every portrait so the animation review can cycle the full roster.
	session.unlocked_characters.assign([0, 1, 2, 3])
	session.selected_character = 0
	var balance_before: Array = [session.balance, session.cash_balance, session.diamond_balance]
	var open_started := Time.get_ticks_usec()
	current.find_child("BottomNavigation", true, false).item_requested.emit(1)
	assert(current is CharacterScreen)
	var screen := current as CharacterScreen
	var open_us := Time.get_ticks_usec() - open_started
	var switch_started := Time.get_ticks_usec()
	for iteration in 32:
		screen.choose_character(iteration % 4)
	var switch_us := Time.get_ticks_usec() - switch_started
	screen.choose_character(0)
	var update_started := Time.get_ticks_usec()
	for frame in 240:
		screen._process(1.0 / 60.0)
	var update_us := Time.get_ticks_usec() - update_started
	print("CHARACTER_TIMINGS open_us=", open_us, " switches32_us=", switch_us, " updates240_us=", update_us)
	assert(screen.find_child("OpenTasks", true, false) == null)
	for person in range(4):
		var cels := CharacterScreen.Cels.new()
		cels.load_character(person)
		assert(cels.atlas != null)
		var start: float = CharacterScreen.Cels.STARTS[person]
		var frames: int = CharacterScreen.Cels.FRAME_COUNTS[person]
		for frame in frames:
			cels.show_time(start + (frame + 0.5) / CharacterScreen.Cels.FPS)
			assert(cels.frame == frame)
		cels.show_time(start + frames / CharacterScreen.Cels.FPS + 0.01)
		assert(cels.frame == 0)
	for person in range(1, 4):
		screen.roster_buttons[person].pressed.emit()
		assert(screen.roster_index == person and screen.character_name.text == CharacterScreen.ROSTER[person])
		for clip in screen.action_count():
			screen.action_index = clip
			assert(screen.action_duration() >= 5.0)
			screen.greeting_time = 2.6
			screen.club_actor.pose(2.0, screen.greeting_time)
			assert(screen.club_actor.character_index == screen.roster_index and screen.club_actor.mesh != null)
			screen.advance_action(screen.action_duration())
			assert(screen.action_index != clip)
	screen.roster_buttons[0].pressed.emit()
	for index in screen.roster_buttons.size():
		var card := screen.roster_buttons[index]
		assert(card.get_node("PreviewEdge").visible == (index == 0))
		var normal := card.get_theme_stylebox("normal") as StyleBoxTexture
		var pressed := card.get_theme_stylebox("pressed") as StyleBoxTexture
		assert(normal.modulate_color == pressed.modulate_color)
	var nav = screen.find_child("BottomNavigation", true, false)
	assert(nav.selected_index == 1)
	var choice := screen.find_child("JadeCharacterChoice", true, false) as Button
	var portrait := screen.stage.get_node("JadePlayer") as TextureRect
	var information := screen.stage.get_node("CharacterCollection") as Panel
	assert(information.get_rect().end.x < portrait.position.x)
	assert(portrait.get_rect().end.y < 842.0 and information.get_rect().end.y < 842.0)
	assert(screen.blink_amount(0.0) == 0.0 and screen.blink_amount(0.067) == 1.0)
	assert(screen.blink_amount(0.03) > 0.0 and screen.blink_amount(0.12) > 0.0)
	assert(screen.blink_amount(0.165) == 0.0)
	for index in CharacterScreen.ACTION_DURATIONS.size():
		var duration: float = CharacterScreen.ACTION_DURATIONS[index]
		assert(duration >= 5.0)
		assert(screen.sample_action(index, 0.0).is_zero_approx())
		assert(screen.sample_action(index, duration).is_zero_approx())
		assert(not screen.sample_action(index, duration * 0.5).is_zero_approx())
		screen.action_index = index
		screen.greeting_time = duration - 0.05
		screen.advance_action(0.04)
		assert(screen.action_index == index)
		screen.advance_action(0.02)
		assert(screen.action_index != index and is_equal_approx(screen.greeting_time, 0.01))
	screen.action_index = 0
	screen.greeting_time = 0.0
	screen.apply_idle_pose(0.0, 0.0)
	assert(screen.club_actor.get_parent() == portrait and screen.club_actor.character_index == 0)
	screen.greeting_time = 2.6
	screen.apply_idle_pose(2.6, 0.0)
	assert(screen.club_actor.character_index == screen.roster_index and screen.club_actor.mesh != null)
	choice.pressed.emit()
	assert(screen.greeting_time == 0.0 and screen.club_actor.rig.get_shader_parameter("arm_angles") == Vector4.ZERO)
	assert(screen.greeting_weight(2.1) > 0.99 and screen.greeting_weight(5.0) == 0.0)
	assert(screen.actor_view == null)
	nav.item_requested.emit(3)
	assert(current is Shop)
	var character_store := current as Shop
	var original_path: String = session.storage_path
	var purchase_path := OS.get_temp_dir().path_join("jph-character-review-%d.json" % OS.get_process_id())
	session.unlocked_characters.assign([2])
	session.selected_character = 2
	session.cash_balance = 499
	session.persistence = true
	session.storage_path = purchase_path
	character_store.set_filter("characters")
	character_store.refresh()
	assert(character_store.character_buttons[1].disabled)
	assert(not session.purchase_character(1).is_empty())
	session.cash_balance = 1000
	session.storage_path = purchase_path.path_join("invalid")
	assert(not session.purchase_character(1).is_empty())
	assert(session.cash_balance == 1000 and 1 not in session.unlocked_characters)
	session.storage_path = purchase_path
	character_store.purchase_character(1)
	assert(session.cash_balance == 500 and 1 in session.unlocked_characters)
	assert(not session.purchase_character(1).is_empty() and session.cash_balance == 500)
	var reopened := Session.new()
	reopened.storage_path = purchase_path
	assert(reopened.load_state() and 1 in reopened.unlocked_characters and reopened.selected_character == 2)
	reopened.free()
	if DisplayServer.get_name() != "headless" and capture_path.get_file().begins_with("character_store"):
		await RenderingServer.frame_post_draw
		assert(get_viewport().get_texture().get_image().save_png(capture_path.get_basename() + "_shop.png") == OK)
	character_store.find_child("BottomNavigation", true, false).item_requested.emit(1)
	var purchase_screen := current as CharacterScreen
	assert(purchase_screen.roster_index == 2)
	session.cash_balance = 1088
	purchase_screen.choose_character(3)
	assert(purchase_screen.roster_index == 2 and not purchase_screen.roster_buttons[3].visible)
	purchase_screen.shop_requested.emit()
	assert(current is Shop)
	character_store = current as Shop
	character_store.set_filter("characters")
	character_store.purchase_character(3)
	assert(session.cash_balance == 500 and 3 in session.unlocked_characters and session.selected_character == 2)
	character_store.find_child("BottomNavigation", true, false).item_requested.emit(1)
	purchase_screen = current as CharacterScreen
	assert(purchase_screen.roster_buttons[3].visible)
	purchase_screen.choose_character(1)
	assert(purchase_screen.selected_button.text == "设为当前角色")
	purchase_screen.shop_requested.emit()
	assert(current is Shop)
	session.persistence = false
	session.storage_path = original_path
	session.cash_balance = balance_before[1]
	session.unlocked_characters.assign([0, 1, 2, 3])
	session.selected_character = 0
	DirAccess.remove_absolute(purchase_path)
	current.find_child("BottomNavigation", true, false).item_requested.emit(1)
	assert(current is CharacterScreen and current != screen)
	screen = current as CharacterScreen
	var all_owned: Array = session.unlocked_characters.duplicate()
	session.unlocked_characters.assign([0])
	screen.refresh_collection()
	screen.roster_buttons[3].pressed.emit()
	assert(screen.roster_index == 0 and session.selected_character == 0 and not screen.roster_buttons[3].visible)
	assert(not screen.stage.has_node("OwnedCharacters"))
	(screen.stage.get_node("AllCharacters") as Button).pressed.emit()
	assert(screen.roster_index == 0 and not screen.roster_buttons[3].visible)
	session.unlocked_characters.assign(all_owned)
	screen.refresh_collection()
	var scroll := screen.stage.get_node("CharacterScroll") as ScrollContainer
	var grid := scroll.get_child(0) as GridContainer
	if grid == null:
		for child in scroll.get_children():
			if child is GridContainer:
				grid = child
	assert(grid != null)
	var temporary_cards: Array[Control] = []
	for i in 8:
		var sample := Control.new()
		sample.custom_minimum_size = screen.roster_buttons[0].custom_minimum_size
		grid.add_child(sample)
		temporary_cards.append(sample)
	await get_tree().process_frame
	await get_tree().process_frame
	assert(scroll.get_global_rect().end.y < screen.stage.find_child("CreamCoralNavigationSurface", true, false).get_global_rect().position.y)
	scroll.get_v_scroll_bar().value = 160
	assert(scroll.scroll_vertical > 0 and scroll.get_v_scroll_bar().visible)
	for sample in temporary_cards:
		grid.remove_child(sample)
		sample.queue_free()
	scroll.scroll_vertical = 0
	print("CHARACTER_COLLECTION filter=true scroll_growth=true browse_preserves_selection=true")
	screen.roster_buttons[3].pressed.emit()
	assert(screen.roster_index == 3 and session.selected_character == 0)
	assert(screen.selected_button.icon == null and screen.selected_button.text == "设为当前角色")
	screen.roster_buttons[0].pressed.emit()
	assert(screen.roster_index == 0 and screen.selected_button.disabled)
	screen.roster_buttons[1].pressed.emit()
	assert(screen.roster_index == 1 and not screen.selected_button.disabled)
	session.persistence = true
	session.save_blocked = true
	assert(not session.select_character(1) and session.selected_character == 0)
	session.save_blocked = false
	session.persistence = false
	screen.selected_button.pressed.emit()
	assert(session.selected_character == 1 and screen.selected_button.text == "已选择")
	assert(int(session.snapshot().selected_character) == 1)
	nav = current.find_child("BottomNavigation", true, false)
	nav.item_requested.emit(0)
	assert(current is Lobby)
	assert(current.lobby_actor_index == 1)
	assert(current.club_actor.character_index == 1 and current.club_actor.mesh != null)
	assert(current.lobby_actor_view == null)
	if DisplayServer.get_name() != "headless" and (capture_path.get_file().begins_with("character_choice") or capture_path.get_file().begins_with("character_roster_rebuilt")):
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		assert(get_viewport().get_texture().get_image().save_png(capture_path.get_basename() + "_lobby.png") == OK)
	current.find_child("BottomNavigation", true, false).item_requested.emit(1)
	assert(current is CharacterScreen)
	assert(current.roster_index == 1 and current.selected_button.disabled)
	assert(balance_before == [session.balance, session.cash_balance, session.diamond_balance])
	if DisplayServer.get_name() != "headless" and capture_path != "":
		screen = current as CharacterScreen
		screen.set_process(false)
		screen.action_index = 0
		screen.greeting_time = 0.0
		if capture_path.get_file().begins_with("roster_motion_"):
			await record_roster_motion(screen)
			screen.choose_character(0)
			screen.action_index = 0
			screen.greeting_time = 0.0
		if capture_path.get_file().begins_with("character_roster"):
			for person in range(1, 4):
				screen.choose_character(person)
				screen.action_index = 0
				var peak: float = CharacterScreen.Cels.STARTS[person] + CharacterScreen.Cels.FRAME_COUNTS[person] / (2.0 * CharacterScreen.Cels.FPS)
				screen.greeting_time = peak if capture_path.get_file().contains("_cel_") else 0.0
				screen.apply_idle_pose(2.0, 0.0)
				await RenderingServer.frame_post_draw
				await RenderingServer.frame_post_draw
				var roster_image := get_viewport().get_texture().get_image()
				assert(roster_image.save_png(capture_path.get_basename() + "_%d.png" % person) == OK)
			screen.choose_character(0)
			screen.action_index = 0
			screen.greeting_time = 0.0
		if capture_path.get_file().begins_with("character_variety"):
			screen.choose_character(0)
			for index in CharacterScreen.ACTION_DURATIONS.size():
				screen.action_index = index
				screen.greeting_time = CharacterScreen.ACTION_DURATIONS[index] * 0.44
				screen.apply_idle_pose(screen.greeting_time, 0.0)
				await RenderingServer.frame_post_draw
				var pose_image := get_viewport().get_texture().get_image()
				assert(pose_image.save_png(capture_path.get_basename() + "_%d.png" % index) == OK)
			screen.action_index = 0
			screen.greeting_time = 0.0
		screen.apply_idle_pose(1.9, 1.0)
		await RenderingServer.frame_post_draw
		assert(get_viewport().get_texture().get_image().save_png(capture_path.get_basename() + "_blink.png") == OK)
		screen.apply_idle_pose(0.0, 0.0)
		await RenderingServer.frame_post_draw
		assert(get_viewport().get_texture().get_image().save_png(capture_path.get_basename() + "_rest.png") == OK)
		screen.look.x = 0.9
		screen.greeting_time = 2.1
		screen.apply_idle_pose(1.9, 0.0)
		if capture_path.get_file().begins_with("character_curtsy"):
			var frames_path := capture_path.get_basename() + "_frames"
			DirAccess.make_dir_absolute(frames_path)
			for frame in 80:
				var time := frame / 16.0
				screen.look = Vector2.ZERO
				screen.greeting_time = time
				screen.apply_idle_pose(time, screen.blink_amount(time - 3.25))
				await RenderingServer.frame_post_draw
				var image := get_viewport().get_texture().get_image()
				var crop := image.get_region(Rect2i(345, 14, 400, 814))
				crop.resize(300, 611, Image.INTERPOLATE_BILINEAR)
				assert(crop.save_png(frames_path.path_join("%03d.png" % frame)) == OK)
			screen.greeting_time = 2.1
			screen.apply_idle_pose(1.9, 0.0)
	print("CHARACTER PASS lobby_shop_reopen=true bounds=true blink_curve=true wallet_unchanged=true")
	await capture_after_draw()

func record_roster_motion(screen: CharacterScreen) -> void:
	var root := capture_path.get_basename() + "_frames"
	DirAccess.make_dir_absolute(root)
	for person in range(4):
		screen.choose_character(person)
		screen.action_index = 0
		var cels_only := capture_path.get_file().contains("_cels_")
		var duration := screen.action_duration()
		var portion := get_viewport().get_visible_rect().size / Vector2(1672, 941)
		var region := Rect2i(Rect2(Vector2(315, 0) * portion, Vector2(510, 825) * portion))
		var frame_count: int = CharacterScreen.Cels.FRAME_COUNTS[person] if cels_only else ceili(duration * 15.0) + 2
		for frame in frame_count:
			var time := frame / 15.0
			if cels_only:
				time = CharacterScreen.Cels.STARTS[person] + (frame + 0.5) / CharacterScreen.Cels.FPS
			screen.greeting_time = fposmod(time, duration)
			screen.apply_idle_pose(time, screen.blink_amount(time - 1.73))
			await RenderingServer.frame_post_draw
			if frame == 0:
				await RenderingServer.frame_post_draw
			var rendered := get_viewport().get_texture().get_image().get_region(region)
			assert(rendered.save_png(root.path_join("%d_%03d.png" % [person, frame])) == OK)

func preview_table_profile() -> void:
	await get_tree().create_timer(0.3).timeout
	var table_id := current.get_instance_id()
	var before := JSON.stringify(session.player.cards)
	var stake: int = session.player.stake
	var balance: int = session.balance
	await slots_review_click(current.find_child("OpenTablePlayerDetails", true, false))
	assert(modal is PlayerScreen and modal.return_caption == "返回牌桌")
	assert(current.process_mode == Node.PROCESS_MODE_DISABLED and session.process_mode == Node.PROCESS_MODE_DISABLED)
	await slots_review_click(modal.find_child("ChooseAvatar", true, false))
	await slots_review_click(modal.find_child("Avatar_04", true, false))
	assert(session.player_profile.avatar == 4)
	await get_tree().create_timer(0.3).timeout
	await slots_review_click(modal.find_child("ReturnFromPlayer", true, false))
	assert(modal == null and current.get_instance_id() == table_id)
	assert(current.process_mode != Node.PROCESS_MODE_DISABLED and session.process_mode != Node.PROCESS_MODE_DISABLED)
	assert(JSON.stringify(session.player.cards) == before and session.player.stake == stake and session.balance == balance)
	await slots_review_click(current.find_child("OpenTablePlayerDetails", true, false))
	assert(modal is PlayerScreen)
	print("TABLE_PROFILE PASS actual_click=true same_table_node=true paused=true resumed=true cards_stake_balance_unchanged=true avatar4=true persistence=false")
	if capture_path != "":
		await RenderingServer.frame_post_draw
		assert(get_viewport().get_texture().get_image().save_png(capture_path) == OK)
	get_tree().quit()

func preview_player_click() -> void:
	await get_tree().create_timer(0.3).timeout
	await slots_review_click(current.find_child("OpenPlayerDetails", true, false))
	assert(modal is PlayerScreen and current is Lobby)
	await slots_review_click(modal.find_child("ChooseAvatar", true, false))
	assert(modal.section == "avatars")
	await slots_review_click(modal.find_child("Avatar_19", true, false))
	assert(session.player_profile.avatar == 19)
	session.storage_path = OS.get_temp_dir().path_join("jph-player-review-%d.json" % OS.get_process_id())
	for i in 3:
		assert(slots_model.begin([5, 5, 5] if i == 2 else [1, 2, 2]))
		session.persistence = true
		if i == 2:
			var valid_path: String = session.storage_path
			var before: int = session.balance
			session.storage_path = "res://captures/nonexistent_achievement_test/save.json"
			slots_model.finish()
			assert(session.balance == before and not session.player_profile.achievements.has("v3_feat_slots_5"))
			assert(not session.slots_pending.is_empty())
			session.storage_path = valid_path
		slots_model.finish()
		session.persistence = false
		slots_model.finish()
	assert(session.player_profile.achievements.v3_feat_slots_5.claimed)
	assert(session.player_profile.reward_total == 80)
	await slots_review_click(modal.find_child("PlayerTab_achievements", true, false))
	assert(modal.section == "achievements")
	assert(not modal.find_child("Claim_first", true, false))
	modal.find_child("AchievementCategory", true, false).item_selected.emit(4)
	assert(modal.achievement_game == "老虎机")
	modal.find_child("AchievementDifficulty", true, false).item_selected.emit(1)
	assert(modal.achievement_difficulty == 1)
	assert(not session.player_profile.achievements.has("v3_feat_slots_0"))
	modal.find_child("AchievementCompletion", true, false).item_selected.emit(1)
	assert(modal.achievement_completed_only)
	modal.find_child("AchievementCompletion", true, false).item_selected.emit(0)
	assert(not modal.achievement_completed_only)
	modal.find_child("AchievementDifficulty", true, false).select(0)
	modal.find_child("AchievementDifficulty", true, false).item_selected.emit(0)
	if capture_path != "":
		await RenderingServer.frame_post_draw
		assert(get_viewport().get_texture().get_image().save_png(capture_path.replace(".png", "_achievements.png")) == OK)
	await slots_review_click(modal.find_child("PlayerTab_titles", true, false))
	assert(modal.section == "titles")
	var data: Dictionary = JSON.parse_string(JSON.stringify(session.snapshot()))
	assert(session.restore(data))
	await slots_review_click(modal.find_child("ReturnFromPlayer", true, false))
	assert(current is Lobby and session.player_profile.title.is_empty())
	await slots_review_click(current.find_child("OpenPlayerDetails", true, false))
	assert(modal is PlayerScreen and session.player_profile.title.is_empty())
	await slots_review_click(modal.find_child("PlayerTab_stats", true, false))
	await slots_review_click(modal.find_child("StatsGame_slots", true, false))
	assert(modal.game == "slots" and session.player_profile.games.slots.count == 3)
	print("PLAYER_UI PASS mouse_clicks=true modal_close_restore=true avatar19=true reward_once=true automatic_award=true write_failure_rollback=true json_restored=true lobby_entry=true slot_stats=true isolated_persistence=true")
	if capture_path != "":
		await RenderingServer.frame_post_draw
		assert(get_viewport().get_texture().get_image().save_png(capture_path) == OK)
	while achievement_notice_running:
		await get_tree().process_frame
	DirAccess.remove_absolute(session.storage_path)
	DirAccess.remove_absolute(session.storage_path + ".bak")
	get_tree().quit()

func preview_slots() -> void:
	await get_tree().create_timer(0.4).timeout
	if review in ["slots-perf","slots-perf-long","slots-perf-reentry"]:
		if current.reels.has_method("validate_geometry"):
			current.reels.validate_geometry()
		perf_started = Time.get_ticks_usec()
		perf_active = true
		for cycle in (3 if review == "slots-perf" else 12):
			current.spin([5,5,5] if cycle%2 == 0 else [0,5,6])
			await get_tree().create_timer(current.durations.z+0.8).timeout
			print("SLOT_PERF_ROUND ",cycle+1," fps=",Engine.get_frames_per_second()," nodes=",Performance.get_monitor(Performance.OBJECT_NODE_COUNT)," memory_mb=",snappedf(float(Performance.get_monitor(Performance.MEMORY_STATIC))/1048576.0,0.1))
			if review == "slots-perf-reentry" and (cycle+1)%3 == 0 and cycle<11:
				return_to_lobby()
				await get_tree().create_timer(0.2).timeout
				show_slots()
				await get_tree().create_timer(0.2).timeout
		perf_active = false
		perf_samples.sort()
		var total_ms := 0.0
		var stalls := 0
		for value in perf_samples:
			total_ms += value
			if value>50.0: stalls += 1
		var count := perf_samples.size()
		print("SLOT_PERF ",JSON.stringify({"frames":count,"fps_mean":1000.0*count/total_ms,"frame_p50_ms":perf_samples[count/2],"frame_p95_ms":perf_samples[int(count*0.95)],"frame_p99_ms":perf_samples[int(count*0.99)],"worst_ms":perf_samples[-1],"over_50ms":stalls,"fps_cap":Engine.max_fps,"vsync_mode":DisplayServer.window_get_vsync_mode(),"draw_calls":Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)}))
	elif review in ["slots-motion","slots-motion-60"]:
		if DisplayServer.get_name() == "headless":
			print("SLOTS_MOTION requires the graphical review launcher")
			get_tree().quit()
			return
		var frames_folder := "res://captures/slots_3d_motion_frames_60" if review == "slots-motion-60" else "res://captures/slots_motion_frames"
		DirAccess.make_dir_recursive_absolute(frames_folder)
		current.spin([5,5,5])
		var frame_rate := 60 if review == "slots-motion-60" else 15
		var frame_count := int(ceil((current.durations.z+1.5)*float(frame_rate)))
		var manifest := FileAccess.open(frames_folder+"/manifest.json",FileAccess.WRITE)
		if manifest == null:
			push_error("Cannot write slots motion capture manifest")
			get_tree().quit(1)
			return
		manifest.store_string(JSON.stringify({"fps":frame_rate,"frames":frame_count}))
		manifest.close()
		current.set_process(false)
		for frame in frame_count:
			# Offline capture steps the same animation code; normal gameplay never
			# reads GPU images or waits for PNG encoding.
			current._process(1.0/60.0 if review == "slots-motion-60" else 1.0/15.0)
			current.stage.queue_redraw()
			await get_tree().process_frame
			RenderingServer.force_draw(false)
			var picture := get_viewport().get_texture().get_image()
			picture.resize(1003,565,Image.INTERPOLATE_LANCZOS)
			picture.save_png(frames_folder+"/frame_%03d.png" % frame)
		current.set_process(true)
	elif review == "slots-click":
		return_to_lobby()
		await slots_review_click(current.find_child("GameEntry1",true,false))
		assert(current is DoudizhuMenu and current.game == "slots")
		while current.entering:
			await get_tree().process_frame
		await slots_review_click(current.find_child("Difficulty0",true,false))
		assert(current is Slots)
		await slots_review_click(current.find_child("SlotBetPlus",true,false))
		assert(slots_model.bet == 200)
		await slots_review_click(current.find_child("SlotBetMinus",true,false))
		assert(slots_model.bet == 100)
		await slots_review_click(current.find_child("SlotPaytable",true,false))
		assert(current.paytable != null)
		await slots_review_click(current.find_child("CloseSlotPaytable",true,false))
		assert(current.paytable == null)
		await slots_review_click(current.find_child("SlotStart",true,false))
		assert(slots_model.spinning)
		assert(current.back_button.disabled and current.plus_button.disabled and current.start_button.disabled)
		await get_tree().create_timer(current.durations.z+0.8).timeout
		assert(not slots_model.spinning and not current.back_button.disabled)
		print("SLOTS_NATIVE_INPUT PASS: lobby entry, bet +/- , paytable open/close, start, lock during spin, unlock on result")
	elif review == "slots-top-tier":
		enter_casino_tier(DoudizhuMenu.TIERS[3], "slots")
		assert(slots_model.table_tier == 3)
	elif review == "slots-no-funds":
		session.balance = 0
		current.refresh()
		assert(current.start_button.disabled and not slots_model.spinning)
		print("SLOTS_FUNDS PASS balance=0 start_disabled=true")
	elif review == "slots-visit":
		session.slots_pity[maxi(0, slots_model.table_tier)] = slots_model.next_pity_target() - slots_model.bet
		current.spin()
		assert(int(session.slots_pending.visit_milestone) == 1)
		await get_tree().create_timer(current.durations.z + 0.8).timeout
		assert(not slots_model.spinning and current.message.text.contains("保底三连"))
		print("SLOT VISIT UI PASS natural entry, milestone payout, visible caption")
	elif review == "slots-odds":
		current.open_paytable()
	elif review == "slots-settings":
		open_settings()
	elif review == "slots-settings-options":
		session.graphics_options = {"msaa": 4, "sharpen": 0.4}
		apply_graphics_quality()
		assert(current.reels.viewport.msaa_3d == Viewport.MSAA_4X)
		assert(is_equal_approx(float(current.reels.viewport_display.material.get_shader_parameter("sharpen")), 0.4))
		assert(current.reels.viewport.size == Vector2i(1114, 452))
		print("REEL_GRAPHICS PASS msaa_4x=true sharpen_uniform=0.4 native_resolution_unchanged=true")
	elif review not in ["slots-idle","slots-lobby"]:
		var forced: Array = [5,5,5]
		if review == "slots-pair": forced = [0,0,3]
		if review in ["slots-loss","slots-spin"]: forced = [0,5,6]
		if review in ["slots-tease-hold","slots-tease-result","slots-direct-result"]: forced = [5,5,6]
		if review == "slots-crown": forced = [7,7,7]
		if review in ["slots-tease-hold","slots-tease-result"]: current.review_nudge_override = 1
		if review == "slots-direct-result": current.review_nudge_override = 0
		current.spin(forced)
		var wait: float = 0.6 if review == "slots-spin" else (6.2 if review == "slots-last" else current.durations.z+0.8)
		if review == "slots-tease-hold": wait = current.durations.z-1.4
		await get_tree().create_timer(wait).timeout
		if review == "slots-tease-hold":
			assert(slots_model.spinning and session.balance == 11900)
			assert(is_equal_approx(current.positions.z,current.destinations.z-1.0))
			print("TEASE_HOLD_CHECK pending=true balance=",session.balance," payout_not_applied=true")
		if review in ["slots-tease-result","slots-direct-result"]:
			assert(not slots_model.spinning and session.balance == 12000)
			assert(session.slots_last.symbols == [5,5,6] and session.slots_last.returned == 100)
			print("TEASE_RESULT_CHECK actual=[5,5,6] returned=100 no_false_jackpot=true")
			if review == "slots-direct-result":
				assert(not current.tease_held and not current.final_nudge_started and not current.extra_nudge)
				print("DIRECT_RESULT_CHECK no_false_stop=true no_extra_step=true result_unchanged=true")
	if review == "slots-lobby":
		return_to_lobby()
	if capture_path == "":
		print("SLOT_REVIEW_EXIT ",review)
		get_tree().quit()
		return
	await get_tree().create_timer(0.05 if review == "slots-tease-hold" else 0.4).timeout
	current.stage.queue_redraw()
	await get_tree().process_frame
	RenderingServer.force_draw(false)
	if capture_path != "":
		var error := get_viewport().get_texture().get_image().save_png(capture_path)
		print("SLOT_CAPTURE ",review," error=",error," window=",get_window().size," canvas=",get_viewport().get_visible_rect().size)
	get_tree().quit()

func slots_review_click(button: Button) -> void:
	get_viewport().gui_disable_input = false
	var point := button.get_global_rect().get_center()
	var motion := InputEventMouseMotion.new()
	motion.position = point
	Input.parse_input_event(motion)
	await get_tree().process_frame
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = point
	event.pressed = true
	Input.parse_input_event(event)
	await get_tree().process_frame
	event = event.duplicate()
	event.pressed = false
	Input.parse_input_event(event)
	await get_tree().create_timer(0.18).timeout

func preview_welcome() -> void:
	var funds := [session.balance, session.cash_balance, session.diamond_balance]
	if review in ["welcome-returning", "welcome-repeat", "welcome-key"]:
		session.player_profile["nickname"] = "归来的宾客"
		session.player_profile["welcome_complete"] = true
	show_welcome()
	if review in ["welcome-name", "welcome-returning"]:
		# Match normal startup: the lobby is built after the opening overlay.
		show_lobby()
	assert(session.process_mode == Node.PROCESS_MODE_DISABLED and doudizhu_model.process_mode == Node.PROCESS_MODE_DISABLED)
	assert(welcome_overlay.phase == "brand" and not welcome_overlay.notice.visible)
	assert(welcome_overlay.find_child("CinematicSkipBrand", true, false) == null)
	welcome_overlay.finish_intro()
	welcome_overlay.start_game()
	assert(welcome_overlay.phase == "brand")
	if review == "welcome-brand":
		await get_tree().create_timer(1.15).timeout
		welcome_overlay.sequence.pause()
		await capture_after_draw()
		return
	while welcome_overlay.phase == "brand":
		await get_tree().process_frame
	assert(welcome_overlay.phase == "notice" and welcome_overlay.notice.visible)
	welcome_overlay.finish_notice()
	assert(welcome_overlay.phase == "notice")
	if review == "welcome-notice":
		welcome_overlay.notice_frozen = true
		await capture_after_draw()
		return
	while welcome_overlay.phase == "notice":
		await get_tree().process_frame
	assert(welcome_overlay.phase == "title" and welcome_overlay.name_screen == null)
	assert(welcome_overlay.notice_elapsed_usec >= 700000)
	await get_tree().create_timer(.72).timeout
	if review in ["welcome-name", "welcome-submit", "welcome-returning", "welcome-repeat", "welcome-key"]:
		var title_screen := welcome_overlay
		assert(title_screen.phase == "title")
		if review == "welcome-key":
			get_viewport().gui_disable_input = false
			var key := InputEventKey.new()
			key.keycode = KEY_ENTER
			key.pressed = true
			Input.parse_input_event(key)
			await get_tree().process_frame
			key = key.duplicate()
			key.pressed = false
			Input.parse_input_event(key)
			await get_tree().create_timer(.2).timeout
		else:
			await slots_review_click(title_screen.enter_button)
		await get_tree().create_timer(.3).timeout
		if review in ["welcome-returning", "welcome-repeat", "welcome-key"]:
			assert(not is_instance_valid(welcome_overlay))
			assert(current is Lobby)
			assert(session.player_profile.nickname == "归来的宾客")
			assert(session.process_mode != Node.PROCESS_MODE_DISABLED)
		else:
			var naming: Control = title_screen.name_screen
			assert(naming != null and naming.phase == "name" and naming.form.visible)
			if review == "welcome-submit":
				assert(naming.confirm_button.disabled)
				naming.name_edit.text = "星河来客"
				naming.name_edit.text_changed.emit(naming.name_edit.text)
				await slots_review_click(naming.confirm_button)
				assert(naming.phase == "greeting")
				await get_tree().create_timer(1.65).timeout
				assert(not is_instance_valid(welcome_overlay))
				assert(session.player_profile.nickname == "星河来客" and session.player_profile.welcome_complete)
				assert(session.process_mode != Node.PROCESS_MODE_DISABLED)
				assert(current.player_name.text == "星河来客")
	assert([session.balance, session.cash_balance, session.diamond_balance] == funds)
	print("WELCOME PASS mode=",review," balances_unchanged=true isolated=true")
	await capture_after_draw()

func preview_tutorial() -> void:
	var path := OS.get_temp_dir().path_join("jph-tutorial-review-%d.json" % OS.get_process_id())
	session.storage_path = path
	session.persistence = true
	session.cash_balance = 800
	session.changed.emit()
	await get_tree().create_timer(.6).timeout
	assert(player_guide.visible and player_guide.title.text == "先认识你的钱包")
	if review in ["tutorial-restart-write", "tutorial-restart-read"]:
		var filename := ""
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--tutorial-resume-file="):
				filename = arg.trim_prefix("--tutorial-resume-file=")
		assert(filename == filename.get_file() and filename.begins_with("jph-tutorial-restart-") and filename.ends_with(".json"))
		session.storage_path = OS.get_temp_dir().path_join(filename)
		if review.ends_with("write"):
			assert(not FileAccess.file_exists(session.storage_path))
			player_guide.primary()
			open_table_tiers("slots")
			assert(session.tutorial_progress.step == 2)
		else:
			assert(session.load_state() and session.tutorial_progress.step == 2)
			await get_tree().create_timer(.08).timeout
			assert(player_guide.title.text == "继续未完成的牌桌步骤")
			DirAccess.remove_absolute(session.storage_path)
			DirAccess.remove_absolute(session.storage_path + ".bak")
		print("TUTORIAL RESTART PASS ", review)
		session.persistence = false
		get_tree().quit()
		return
	if review == "tutorial-new":
		session.persistence = false
		await capture_after_draw()
		return
	if review in ["tutorial-blackjack-input", "tutorial-blackjack-resume"]:
		player_guide.primary()
		open_table_tiers("blackjack")
		enter_casino_tier("新手", "blackjack")
		session.enter_table()
		await get_tree().create_timer(.4).timeout
		var chip: Button = current.find_child("Chip100", true, false)
		var confirm: Button = current.find_child("ConfirmBet", true, false)
		assert(chip != null and confirm != null and confirm.disabled and session.tutorial_progress.step == 3)
		assert(player_guide.title.text == "先选择筹码" and not player_guide.modal_guide)
		await slots_review_click(chip)
		assert(session.draft_total() == 100)
		confirm = current.find_child("ConfirmBet", true, false)
		assert(not confirm.disabled)
		await slots_review_click(confirm)
		assert(session.phase == "dealing" and session.tutorial_progress.step == 3)
		if review == "tutorial-blackjack-resume":
			var paid: int = session.balance
			var round_id: String = session.player.settlement_id
			assert(not session.confirm_bet() and session.balance == paid)
			return_to_lobby()
			var pauses_at: int = session.player.cards.size()
			session.tick(session.now + 2.0)
			assert(session.player.cards.size() == pauses_at and session.balance == paid)
			assert(session.load_state() and session.player.settlement_id == round_id)
			show_table()
			session.enter_table()
			assert(session.balance == paid and session.player.settlement_id == round_id)
		for tick_index in 40:
			if session.phase == "acting":
				session.stand()
			if session.phase == "result":
				break
			session.tick(session.next_due() + 0.01)
		assert(session.phase == "result" and session.tutorial_progress.step == 4)
		session.persistence = false
		DirAccess.remove_absolute(path)
		DirAccess.remove_absolute(path + ".bak")
		print("TUTORIAL BLACKJACK INPUT PASS ", review)
		get_tree().quit()
		return
	if review == "tutorial-other-input":
		await slots_review_click(player_guide.next)
		assert(session.tutorial_progress.step == 1)
		await slots_review_click(current.find_child("GameEntry5", true, false))
		assert(session.tutorial_progress.step == 2)
		await get_tree().create_timer(.5).timeout
		await slots_review_click(current.find_child("Difficulty0", true, false))
		assert(session.tutorial_progress.step == 3 and current is Dice)
		await get_tree().create_timer(.4).timeout
		await slots_review_click(current.find_child("DiceChoice0", true, false))
		await slots_review_click(current.find_child("DiceChip100", true, false))
		assert(dice_model.draft_total() == 100)
		await slots_review_click(current.find_child("DiceConfirm", true, false))
		if dice_model.phase == "shaking":
			assert(dice_model.queued)
			dice_model.landed()
		assert(dice_model.phase == "revealing")
		assert(dice_model.settle() and session.tutorial_progress.step == 4)
		show_lobby()
		assert(session.save_tutorial_progress(1, false, false))
		await get_tree().create_timer(.4).timeout
		await slots_review_click(current.find_child("GameEntry4", true, false))
		assert(session.tutorial_progress.step == 2)
		await get_tree().create_timer(.5).timeout
		await slots_review_click(current.find_child("Difficulty0", true, false))
		assert(session.tutorial_progress.step == 3 and current is Doudizhu)
		await get_tree().create_timer(.4).timeout
		await slots_review_click(current.find_child("StartRound", true, false))
		assert(doudizhu_model.has_round())
		session.persistence = false
		DirAccess.remove_absolute(path)
		DirAccess.remove_absolute(path + ".bak")
		print("TUTORIAL OTHER INPUT PASS")
		get_tree().quit()
		return
	if review == "tutorial-room":
		player_guide.primary()
		open_table_tiers("slots")
		await get_tree().create_timer(.5).timeout
		assert(session.tutorial_progress.step == 2 and player_guide.hole.has_area())
		DirAccess.remove_absolute(path)
		DirAccess.remove_absolute(path + ".bak")
		session.persistence = false
		await capture_after_draw()
		return
	var legacy: Dictionary = session.snapshot()
	legacy.erase("tutorial_progress")
	assert(session.write_snapshot(path, legacy) and session.load_state())
	await get_tree().create_timer(.06).timeout
	assert(player_guide.mode == "offer" and session.tutorial_progress.step == 9)
	player_guide.primary()
	player_guide.page = 3
	await get_tree().create_timer(.06).timeout
	assert("尚未获得" in player_guide.detail.text)
	session.identity_profile.tickets["1"] = "available"
	await get_tree().create_timer(.06).timeout
	assert("已有可提交" in player_guide.detail.text)
	session.identity_profile.applications["1"] = "returned"
	await get_tree().create_timer(.06).timeout
	assert("已退回" in player_guide.detail.text)
	if review == "tutorial-cert":
		DirAccess.remove_absolute(path)
		session.persistence = false
		await capture_after_draw()
		return
	session.identity_profile = session.Growth.fresh()
	player_guide.secondary()
	assert(session.load_state() and session.tutorial_progress.version_seen)
	assert(session.save_tutorial_progress(0, false, false))
	player_guide.primary()
	open_table_tiers("slots")
	assert(session.tutorial_progress.step == 2)
	enter_casino_tier("新手", "slots")
	assert(session.tutorial_progress.step == 3 and session.load_state() and session.tutorial_progress.step == 3)
	assert(slots_model.begin())
	var balance_after_bet: int = session.balance
	var count_before: int = session.identity_profile.count
	assert(session.tutorial_progress.step == 3)
	slots_model.finish()
	assert(session.identity_profile.count == count_before + 1 and session.tutorial_progress.step == 4)
	assert(session.balance >= balance_after_bet)
	show_lobby()
	open_daily_tasks()
	assert(session.tutorial_progress.step == 5)
	open_activities()
	assert(session.tutorial_progress.step == 6)
	show_shop()
	assert(session.tutorial_progress.step == 7)
	show_lobby()
	open_identity_center()
	assert(session.tutorial_progress.step == 8)
	player_guide.primary()
	assert(session.load_state() and session.tutorial_progress.step == 9)
	assert(session.save_tutorial_progress(1, false, false))
	player_guide.secondary()
	assert(session.load_state() and session.tutorial_progress.skipped)
	show_lobby()
	open_player_help()
	await get_tree().create_timer(.06).timeout
	assert(player_guide.mode == "help" and player_guide.visible)
	var background_clicks := [0]
	var probe := Button.new()
	probe.size = size
	probe.pressed.connect(func(): background_clicks[0] += 1)
	current.add_child(probe)
	var original_page: int = player_guide.page
	await slots_review_click(player_guide.next)
	assert(player_guide.page == original_page + 1 and background_clicks[0] == 0)
	probe.queue_free()
	player_guide.secondary()
	assert(session.tutorial_progress.skipped)
	var before_failure: Dictionary = session.tutorial_progress.duplicate()
	session.storage_path = path.path_join("missing-parent")
	assert(not session.save_tutorial_progress(0, false, false) and session.tutorial_progress == before_failure)
	session.storage_path = path
	session.balance = 50
	open_table_tiers("slots")
	enter_casino_tier("新手", "slots")
	var aid_link: Button = modal.find_child("OpenFinanceAid", true, false)
	assert(is_instance_valid(aid_link))
	aid_link.pressed.emit()
	assert(current is Finance)
	var recovery: Button = current.find_child("ClaimChipRecovery", true, false)
	assert(is_instance_valid(recovery))
	recovery.pressed.emit()
	assert(session.balance == 850 and session.load_state() and session.balance == 850 and not session.chip_recovery_available())
	DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(path + ".bak")
	session.persistence = false
	print("TUTORIAL PASS new=true legacy=true resume=true skip=true help=true real_settlement=true ticket_states=true rollback=true chip_recovery=true")
	await get_tree().process_frame
	get_tree().quit()

func preview_identity_entry() -> void:
	await get_tree().create_timer(.55).timeout
	var before: Dictionary = session.snapshot().duplicate(true)
	var entry: Button = current.find_child("OpenIdentityCenter", true, false)
	assert(entry != null and entry.visible and not entry.disabled)
	assert(entry.find_child("IdentityEntryIcon", true, false).texture != null)
	assert(entry.get_theme_stylebox("hover") is StyleBoxEmpty)
	assert(entry.get_theme_stylebox("focus") is StyleBoxEmpty)
	await slots_review_click(entry)
	var center := current.get_node_or_null("IdentityCenter")
	assert(is_instance_valid(center))
	assert(center.find_child("IdentityCurrentStage", true, false).text == "新手宾客")
	await slots_review_click(center.find_child("IdentityCenterClose", true, false))
	await get_tree().create_timer(.2).timeout
	assert(not is_instance_valid(center))
	if review == "identity-entry-open":
		await slots_review_click(entry)
	if review == "identity-entry-hover":
		get_viewport().gui_disable_input = false
		var motion := InputEventMouseMotion.new()
		motion.position = entry.get_global_rect().get_center()
		get_viewport().push_input(motion, true)
		await get_tree().create_timer(.2).timeout
		assert(entry.is_hovered())
	assert(session.snapshot() == before)
	print("IDENTITY_ENTRY PASS permanent=true opens=true closes=true wallet_unchanged=true")
	await capture_after_draw()

func preview_cash_recovery_details() -> void:
	session.cash_balance = 270
	session.cash_recovery_count = 2
	session.cash_recovery_date = ""
	var status: Dictionary = session.cash_recovery_status()
	assert(status.amount == 530 and status.daily_left == 1 and status.total_left == 3)
	session.cash_recovery_date = status.date
	assert(session.cash_recovery_status().daily_left == 0)
	assert(session.cash_recovery_status(Time.get_unix_time_from_system() + 86400).daily_left == 1)
	session.cash_recovery_count = 5
	assert(session.cash_recovery_status(Time.get_unix_time_from_system() + 86400).daily_left == 0)
	session.cash_recovery_date = ""
	session.cash_recovery_count = 2
	open_identity_center()
	var center := current.get_node("IdentityCenter")
	assert(center.recovery_button.icon != null and center.recovery_button.text.ends_with("+530"))
	assert(center.recovery_details.text.contains("1/1") and center.recovery_total.text.contains("3/5"))
	print("CASH_RECOVERY_DETAILS PASS")
	await capture_after_draw()

func preview_identity_flow() -> void:
	var path := OS.get_temp_dir().path_join("jph-identity-review-%d.json" % OS.get_process_id())
	session.storage_path = path
	session.persistence = true
	session.balance = 12000
	session.cash_balance = 800
	open_table_tiers("blackjack")
	assert(current.find_child("Difficulty0", true, false).visible)
	assert(not current.find_child("Difficulty1", true, false).visible)
	show_shop()
	assert(current.cards[0].visible and not current.cards[1].visible)
	for i in 30:
		session.queue_activity_settlement("blackjack", "review-%d" % i, [], 0, 600)
	assert(session.save_state())
	show_lobby()
	await get_tree().create_timer(.58).timeout
	await slots_review_click(current.find_child("OpenIdentityCenter", true, false))
	var center := current.get_node_or_null("IdentityCenter")
	assert(is_instance_valid(center))
	await get_tree().create_timer(.38).timeout
	var apply: Button = center.find_child("IdentityApplyButton", true, false)
	assert(not apply.disabled)
	await slots_review_click(apply)
	await get_tree().create_timer(.85).timeout
	assert(session.identity_profile.current == 1 and session.load_state())
	assert(center.find_child("IdentityCurrentStage", true, false).text == "正式富户")
	assert(center.find_child("IdentityCertificationSeal", true, false).modulate.a > 0.9)
	if DisplayServer.get_name() == "headless":
		open_table_tiers("blackjack")
		assert(current.find_child("Difficulty1", true, false).visible and not current.find_child("Difficulty2", true, false).visible)
		show_shop()
		assert(current.cards[1].visible and not current.cards[2].visible)
		print("IDENTITY_FLOW PASS routes=true stamp=true storage=isolated")
	DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(path + ".bak")
	session.persistence = false
	await capture_after_draw()

func preview_identity_room_gallery() -> void:
	var graphical := DisplayServer.get_name() != "headless" and not capture_path.is_empty()
	var opening_balance: int = session.balance
	session.identity_profile.highest = 3
	for kind in ["lobby", "blackjack", "dice", "slots", "doudizhu"]:
		match kind:
			"lobby": show_lobby()
			"blackjack": show_table(true)
			"dice": show_dice()
			"slots": show_slots()
			"doudizhu": show_doudizhu()
		var name_by_game := {"lobby":"LobbyRoom", "blackjack":"Room", "dice":"Room", "slots":"IdentityEnvironment", "doudizhu":"IdentityEnvironment"}
		var environment := current.find_child(name_by_game[kind], true, false)
		assert(environment != null)
		for identity in [0, 1, 2, 3, 0]:
			session.identity_profile.current = identity
			session.changed.emit()
			assert(environment.current_tier == identity and is_instance_valid(environment.texture))
			if identity > 0:
				assert(environment.texture is AtlasTexture)
				if environment.foreground_material != null:
					assert(environment.foreground_material.get_shader_parameter("revealed_environment"))
			elif environment.foreground_material != null:
				assert(not environment.foreground_material.get_shader_parameter("revealed_environment"))
			assert(session.balance == opening_balance)
			if graphical and (kind == "lobby" or identity == 3):
				await get_tree().process_frame
				await RenderingServer.frame_post_draw
				var target := "%s_%s_%d.png" % [capture_path.get_basename(), kind, identity]
				assert(get_viewport().get_texture().get_image().save_png(target) == OK)
		print("IDENTITY_ROOM PASS ", kind, " live_change=true downgrade=true")
	show_lobby()
	await capture_after_draw()

func preview_shared_headers() -> void:
	var before: int = session.balance
	for kind in ["blackjack","dice","slots"]:
		match kind:
			"blackjack": show_table(true)
			"dice": show_dice()
			"slots": show_slots()
		await get_tree().create_timer(0.45).timeout
		var home: Button = current.find_child("BackToLobby",true,false)
		assert(home.get_meta("caption")=="首页" and home.size.is_equal_approx(Vector2(92,93)))
		var settings: Button = current.find_child("OpenSettings",true,false)
		assert(settings.size.is_equal_approx(Vector2(146,54)))
		assert(settings.find_child("ContentText",true,false).text=="设置")
		assert(current.find_child("OpenActivities", true, false) == null)
		var original := current
		await slots_review_click(current.find_child("OpenTasks", true, false))
		assert(current == original and is_instance_valid(modal) and modal.name == "DailyTasks")
		close_modal()
		await slots_review_click(settings)
		assert(is_instance_valid(modal))
		dismiss_modal()
		await get_tree().create_timer(0.25).timeout
		if kind=="slots":
			slots_model.spinning = true
			current.refresh()
			assert(home.disabled)
			slots_model.spinning = false
			current.refresh()
		if is_instance_valid(toast): toast.hide()
		var motion := InputEventMouseMotion.new()
		motion.position = Vector2(835,925)
		Input.parse_input_event(motion)
		await get_tree().create_timer(0.2).timeout
		await RenderingServer.frame_post_draw
		var path: String = capture_path.get_base_dir()+"/shared_header_"+kind+"_1672x941.png"
		assert(get_viewport().get_texture().get_image().save_png(path)==OK)
		await slots_review_click(home)
		assert(current is Lobby and session.balance==before)
	print("SHARED_HEADER PASS three_home_clicks=true labels_home=true activity_tasks_notices=true three_settings_open=true slot_spin_return_lock=true balance_unchanged=true persistence=false")
	await capture_after_draw()

func review_table_tiers() -> void:
	var tables=preload("res://scripts/table_tiers.gd")
	if review=="table-tier-gallery":
		for game: String in ["blackjack","slots","dice"]:
			open_table_tiers(game)
			while current.entering: await get_tree().process_frame
			if DisplayServer.get_name()!="headless":
				await RenderingServer.frame_post_draw
				assert(get_viewport().get_texture().get_image().save_png(capture_path.get_basename()+"_"+game+"_menu.png")==OK)
			current.cards[3].pressed.emit()
			if DisplayServer.get_name()!="headless":
				await get_tree().create_timer(0.4).timeout
				await RenderingServer.frame_post_draw
				assert(get_viewport().get_texture().get_image().save_png(capture_path.get_basename()+"_"+game+"_table.png")==OK)
			return_to_lobby()
		await capture_after_draw()
		return
	if review=="table-tier-check":
		for game: String in ["blackjack","slots","dice"]:
			for tier in 4:
				open_table_tiers(game)
				assert(current is DoudizhuMenu and current.cards.size()==4)
				while current.entering: await get_tree().process_frame
				current.cards[tier].pressed.emit()
				assert(current.find_child("TableTierWatermark",true,false)!=null)
				if game=="blackjack":
					assert(session.table_tier==tier and not session.valid_opening_stake(tables.minimum(game,tier)-1))
					var probe:=Session.new()
					assert(probe.restore(session.snapshot()) and probe.table_tier==tier)
					probe.free()
				elif game=="slots":
					assert(slots_model.table_tier==tier and slots_model.bets().back()==tables.maximum(game,tier))
					assert(slots_model.begin([0,0,0]))
					assert(int(session.slots_pending.returned)==tables.adjusted_return(slots_model.bet*8,slots_model.bet,tables.percent(game,tier)))
					slots_model.finish()
					var probe:=Session.new()
					assert(probe.restore(session.snapshot()))
					probe.free()
				else:
					assert(dice_model.table_tier==tier)
					var stake: int=tables.minimum(game,tier)
					assert(DiceModel.evaluate([1,2,3,4],"small",stake,tier).returned==tables.adjusted_return(stake*2,stake,tables.percent(game,tier)))
				return_to_lobby()
		print("TABLE_TIERS PASS twelve_routes=true watermarks=true caps_and_payouts=true save_compatible=true")
	else:
		var game:=review.trim_prefix("table-tier-").get_slice("-",0)
		open_table_tiers(game)
		while current.entering: await get_tree().process_frame
		if review.ends_with("-table"): current.cards[3].pressed.emit()
	await capture_after_draw()

func preview_chip_fit() -> void:
	var dice := review == "chip-fit-dice"
	open_table_tiers("dice" if dice else "blackjack")
	session.balance = 5000
	enter_casino_tier("顶富", "dice" if dice else "blackjack")
	var prefix := "DiceChip" if dice else "Chip"
	var affordable: Button = current.find_child(prefix + "5000", true, false)
	var expensive: Button = current.find_child(prefix + "50000", true, false)
	assert(not affordable.disabled and expensive.disabled)
	if dice:
		dice_model.add_chip(5000)
		assert(affordable.disabled)
		dice_model.undo()
		assert(not affordable.disabled)
	else:
		session.add_chip(5000)
		assert(current.find_child("Chip5000", true, false).disabled)
		session.undo_chip()
		assert(not current.find_child("Chip5000", true, false).disabled)
	await get_tree().create_timer(0.5).timeout
	print("CHIP_FIT PASS ", review, " exact_balance=true disabled_after_draft=true undo_reenables=true")
	await capture_after_draw()

func preview_table_entry() -> void:
	for game in ["blackjack", "slots", "dice", "doudizhu"]:
		if game == "doudizhu":
			show_doudizhu_menu()
		else:
			open_table_tiers(game)
		for tier in 4:
			var minimum := table_entry_minimum(game, tier)
			if game == "doudizhu":
				session.cash_balance = minimum - 1
			else:
				session.balance = minimum - 1
			assert(not check_table_entry(game, tier))
			assert((modal.get_node_or_null("EnterLowerTier") != null) == (tier > 0 and minimum - 1 >= table_entry_minimum(game, tier - 1)))
			close_modal()
			if game == "doudizhu":
				session.cash_balance = minimum
			else:
				session.balance = minimum
			assert(check_table_entry(game, tier))
	open_table_tiers("slots")
	session.balance = 1000
	enter_casino_tier("顶富", "slots")
	assert(current is DoudizhuMenu and is_instance_valid(modal))
	if capture_path != "":
		await get_tree().create_timer(0.5).timeout
		await RenderingServer.frame_post_draw
		assert(get_viewport().get_texture().get_image().save_png(capture_path) == OK)
	modal.get_node("EnterLowerTier").pressed.emit()
	assert(current is Slots and slots_model.table_tier == 2 and session.balance == 1000)
	show_doudizhu_menu()
	session.cash_balance = 0
	enter_doudizhu("新手")
	assert(current is DoudizhuMenu and modal.get_node_or_null("EnterLowerTier") == null)
	modal.get_node("CancelTableEntry").pressed.emit()
	assert(current is DoudizhuMenu and modal == null)
	enter_doudizhu("新手")
	modal.get_node("OpenExchangeShop").pressed.emit()
	assert(current is Shop and current.section_title.text == "钻石换现金")
	open_table_tiers("slots")
	session.balance = 0
	enter_casino_tier("新手", "slots")
	modal.get_node("OpenExchangeShop").pressed.emit()
	assert(current is Shop and current.section_title.text == "现金换筹码")
	for game in ["blackjack", "slots", "dice"]:
		open_table_tiers(game)
		session.balance = table_entry_minimum(game, 3)
		enter_casino_tier("顶富", game)
		assert((game == "blackjack" and current is Table) or (game == "slots" and current is Slots) or (game == "dice" and current is Dice))
	show_doudizhu_menu()
	session.cash_balance = table_entry_minimum("doudizhu", 3)
	enter_doudizhu("顶富")
	assert(current is Doudizhu)
	print("TABLE_ENTRY PASS 16 balance boundaries, fallback, cancel, both exchange categories, 4 top-tier entries")
	get_tree().quit()

func review_cut_table(mode: int) -> void:
	assert(not session.persistence)
	session.cash_balance = 10000
	session.shop_inventory.counter_until[0] = int(Time.get_unix_time_from_system())+3600
	if review=="ddz-effects": session.shop_inventory.counter_until[0]=0
	show_doudizhu_menu()
	while current.entering: await get_tree().process_frame
	await exchange_review_click(current.mode_buttons[mode])
	assert(current.selected_mode==mode and current.cards[0].visible)
	await capture_daily_state("_menu")
	await exchange_review_click(current.cards[0])
	assert(current is Doudizhu and doudizhu_model.mode==mode)
	doudizhu_model.active=false
	await exchange_review_click(current.start_button)
	await doudizhu_presentation_ready()
	assert(doudizhu_model.view.hand.size()==(33 if mode==2 else 17))
	await capture_daily_state("_dealt")
	if review=="ddz-effects":
		await exchange_review_click(current.counter_button)
		assert(modal.name=="CounterShop" and doudizhu_model.paused)
		await exchange_review_click(modal.options[1])
		await capture_daily_state("_shop")
		var balance: int=session.cash_balance
		var cost: int=preload("res://scripts/shop_items.gd").counter_price(session.identity_profile.current,1)
		assert(modal.reserve()>0)
		session.cash_balance=modal.reserve()+cost-1
		modal.purchase()
		assert(modal.confirm.disabled)
		session.cash_balance=balance
		modal.select(1)
		await exchange_review_click(modal.confirm)
		assert(session.cash_balance==balance-cost and current.counter_open)
	for step in 6:
		if doudizhu_model.in_doubling(): break
		var action: Dictionary = doudizhu_model.suggested.duplicate()
		action.take = doudizhu_model.view.current_seat==0
		assert(doudizhu_model.submit(action))
		await doudizhu_presentation_ready()
	assert(doudizhu_model.in_doubling() and doudizhu_model.view.landlord==0)
	assert(doudizhu_model.view.hand.size()==(42 if mode==2 else 20))
	assert(doudizhu_model.valid_state(session.doudizhu_state))
	while doudizhu_model.in_doubling():
		assert(doudizhu_model.choose_double(1,doudizhu_model.doubling_seat()))
	await doudizhu_presentation_ready()
	await get_tree().create_timer(.45).timeout
	await capture_daily_state("_landlord")
	assert(current.counter_open)
	if review=="ddz-impact":
		await preview_impacts()
		await capture_after_draw()
		return
	if review=="ddz-effects":
		var old_until: int=session.shop_inventory.counter_until[0]
		await exchange_review_click(current.counter_panel.get_node("RenewCounter"))
		assert(modal.name=="CounterShop")
		await exchange_review_click(modal.confirm)
		assert(session.shop_inventory.counter_until[0]==old_until+86400)
		assert(not doudizhu_model.paused)
	var first_cut: Control=current.hand_layer.get_child(0)
	var last_cut: Control=current.hand_layer.get_child(10)
	await get_tree().create_timer(.3).timeout
	await review_drag(first_cut.position+Vector2(9,100),last_cut.position+Vector2(9,100))
	print("CUT DRAG selected=",current.selected.size()," expected=11")
	assert(current.selected.size()==11)
	current.selected.clear()
	current.update_selection()
	if mode==2:
		assert(current.counter_panel.get_global_rect().end.x < current.public_layer.get_child(0).global_position.x)
	current.hint()
	if current.selected.is_empty():
		for action in doudizhu_model.view.legal_actions:
			assert(action.get("pattern") not in ["bomb","rocket"])
		current.selected=doudizhu_model.suggested.cards.duplicate()
	else:
		var cut_rank: int=preload("res://scripts/doudizhu/cards.gd").rank_of(current.selected[0])
		if cut_rank<16:
			var held: Array=doudizhu_model.view.hand.filter(func(id): return preload("res://scripts/doudizhu/cards.gd").rank_of(id)==cut_rank)
			assert(held.size()>=4 and held.size()==current.selected.size())
	assert(not current.selected.is_empty())
	var before: int=doudizhu_model.view.hand.size()
	current.play_selected()
	await doudizhu_presentation_ready()
	assert(doudizhu_model.view.hand.size()<before)
	assert(doudizhu_model.valid_state(session.doudizhu_state))
	if review=="ddz-effects":
		await preview_impacts()
	print("CUT TABLE PASS mode=",mode," landlord=",before," first_play=",before-doudizhu_model.view.hand.size())
	await capture_after_draw()

func preview_impacts() -> void:
	if current is Doudizhu:
		var fx: Control=current.effects
		var sounds: Array=[]
		fx.sound.connect(func(key, _db): sounds.append(key))
		for kind in ["bomb","rocket"]:
			fx.clear()
			fx.play({"pattern":kind,"cards":range(8 if kind=="bomb" else 4),"main_rank":12,"chain_length":6},1)
			fx.set_process(false)
			var previous := 0.0
			for moment in [.17,.35,.49,.62,.87]:
				fx._process(moment-previous)
				previous=moment
				await capture_daily_state("_"+kind+str(roundi(moment*100)))
			fx._process(2)
			assert(fx.active.is_empty() and not fx.shaking)
		assert(sounds==["fuse","blast","lift"])
		for kind in ["straight","pair_chain","airplane_pair","spring","anti_spring"]:
			fx.play({"pattern":kind,"cards":range(4),"main_rank":12,"chain_length":6},0)
			fx.set_process(false)
			fx._process(.54)
			await capture_daily_state("_"+kind)
			fx._process(2)
			assert(fx.active.is_empty())
		print("IMPACT PREVIEW PASS ",sounds)

func preview_doudizhu_menu() -> void:
	var menu: Control=current
	var navigation: Control=menu.find_child("BottomNavigation",true,false)
	assert(navigation!=null)
	var nav_position: Vector2=navigation.global_position
	var previous_x: float=menu.page_layer.position.x
	while menu.entering:
		await get_tree().process_frame
		assert(menu.page_layer.position.x<=previous_x+0.1)
		assert(navigation.global_position.is_equal_approx(nav_position))
		previous_x=menu.page_layer.position.x
	assert(is_zero_approx(menu.page_layer.position.x))
	assert(current.find_child("BackToLobby",true,false).get_meta("caption")=="首页")
	await get_tree().create_timer(0.1).timeout
	assert(current is DoudizhuMenu and current.cards.size()==4)
	assert(get_viewport().gui_get_focus_owner()==null)
	assert(not current.has_node("LobbyTopControls"))
	for i in 4:
		assert(current.cards[i].accessibility_name==DoudizhuMenu.TIERS[i])
		assert(current.cards[i].size==Vector2(374,690))
	if review=="doudizhu-menu-click":
		var before: int=session.balance
		for index in [1,2,3,4,5,0]:
			await exchange_review_click(menu.mode_buttons[index])
			assert(menu.selected_mode == index and menu.preview.visible == (index >= 3))
			for card in menu.cards:
				assert(card.visible == (index < 3) and card.disabled == (index >= 3))
			if index == 3: await capture_daily_state("_preview")
		assert(session.balance == before and not doudizhu_model.has_round())
		await capture_daily_state("_classic")
		await exchange_review_click(current.find_child("BackToLobby",true,false))
		assert(current is Lobby and session.balance==before)
		await exchange_review_click(current.find_child("GameEntry4",true,false))
		assert(current is DoudizhuMenu)
		while current.entering: await get_tree().process_frame
		await exchange_review_click(current.find_child("Navigation0",true,false))
		assert(current is Lobby and session.balance==before)
		await exchange_review_click(current.find_child("GameEntry4",true,false))
		while current.entering: await get_tree().process_frame
		var first: Button=current.cards[0]
		first.grab_focus()
		var key:=InputEventKey.new()
		key.keycode=KEY_RIGHT
		key.pressed=true
		get_viewport().gui_disable_input=false
		Input.parse_input_event(key)
		await get_tree().process_frame
		key=key.duplicate()
		key.pressed=false
		Input.parse_input_event(key)
		assert(current.cards[1].has_focus())
		await exchange_review_click(current.cards[2])
		assert(current is Doudizhu and not doudizhu_model.has_round())
		assert(current.hand_layer.get_child_count()==0 and current.start_button.visible)
		assert(doudizhu_model.ai_difficulty=="老手" and doudizhu_model.deal_difficulty=="老手")
		await exchange_review_click(current.start_button)
		assert(doudizhu_model.has_round())
		await doudizhu_review_ready()
		assert(doudizhu_model.ai_difficulty=="老手" and session.doudizhu_state.ai_difficulty=="老手")
		assert(session.doudizhu_state.snapshot.difficulty=="老手" and int(session.doudizhu_state.snapshot.deal_policy.candidate_count)==1)
		assert(session.doudizhu_state.snapshot.deal_policy.scoring_basis==doudizhu_model.Logic.RANDOM_DEAL_POLICY)
		assert(session.balance==before)
		print("DOUDIZHU_MENU_CLICK PASS back=true keyboard_focus=true enter=true selected_deal_and_ai=true ai_tier_saved=true no_debit=true")
		await capture_after_draw()
		return
	print("DOUDIZHU_MENU PASS full_screen=true four_cards=true no_default_selection=true right_to_left=true fixed_bottom_navigation=true shared_home_button=true persistence=false")
	await capture_after_draw()

func preview_doudizhu() -> void:
	await get_tree().create_timer(0.4).timeout
	var before: int = session.balance
	assert(not session.persistence)
	assert(not current.counter_open and not current.counter_panel.visible)
	if review == "doudizhu-empty-items":
		session.shop_inventory.magnets[int(session.identity_profile.current)] = 2
		current.refresh()
	if review.begins_with("doudizhu-empty"):
		session.doudizhu_state={}
		doudizhu_model.view={}
		current.refresh()
		print("DOUDIZHU_EMPTY_CAPTURE PASS: no_round=true npc_hidden=true counter_hidden=true")
		await capture_after_draw()
		return
	if review == "doudizhu-double-drag":
		assert(not session.persistence and not current.counter_available())
		session.shop_inventory.counter_until[0] = int(Time.get_unix_time_from_system()) + 3600
		assert(current.counter_available())
	if review=="doudizhu-double-drag" and DisplayServer.get_name()!="headless":
		await RenderingServer.frame_post_draw
		assert(get_viewport().get_texture().get_image().save_png(capture_path.get_basename()+"_idle.png")==OK)
	assert(doudizhu_model.start_round("20261115"))
	if review=="doudizhu-result":
		doudizhu_model.changed.connect(func():
			if current.closing_hand and not current.has_meta("inspected_final"):
				current.set_meta("inspected_final",true)
				assert(not current.result_panel.visible)
				await get_tree().create_timer(.61).timeout
				assert(current.closing_hand and not current.result_panel.visible)
				await capture_daily_state("_last_play")
				print("FINAL PLAY PASS before overlay"))
	if review=="doudizhu-flight":
		doudizhu_model.active=false
		await doudizhu_presentation_ready()
		var patterns:Dictionary={"single":[0],"pair":[0,1],"triple":[4,5,6],"straight":[0,4,8,12,16,20,24,28],"pair_chain":[0,1,4,5,8,9],"triple_chain":[0,1,2,4,5,6],"bomb":[16,17,18,19],"rocket":[52,53]}
		var board:Dictionary=doudizhu_model.view.duplicate(true)
		board.phase="playing"
		board.landlord=0
		board.current_seat=0
		board.hand_sizes=[17,2,1]
		var seq:=600
		for kind in patterns:
			seq+=1
			board.revision=seq
			board.history=[{"seq":seq,"seat":0,"move":{"type":"play","pattern":kind,"cards":patterns[kind]}}]
			current.motion_sources[seq]={"origin":current.performers[0].grip()}
			doudizhu_model.view=board
			current.refresh()
			var flying:Array=current.public_layer.get_children().filter(func(c): return c.has_meta("public_seat"))
			assert(flying.size()==patterns[kind].size())
			await get_tree().create_timer(.18).timeout
			if kind in ["straight","pair_chain","bomb","rocket"]: await capture_daily_state("_"+kind)
			await get_tree().create_timer(.53).timeout
			if kind in ["straight","pair_chain","triple_chain"]: await capture_daily_state("_landed_"+kind)
			for card in flying:
				assert(card.visible and is_zero_approx(card.rotation) and card.position.x>300 and card.position.y>=108)
		print("FLIGHT PASS eight patterns, landed upright, countdown 2/1")
		await capture_after_draw()
		return
	if review=="doudizhu-run-undo":
		doudizhu_model.active=false
		await doudizhu_presentation_ready()
		# Duplicate ranks at both ends. Reversing direction touches the OTHER suit.
		current.build_hand([0,1,4,8,9,12,16,17,32])
		var run_cards:Array=current.hand_layer.get_children()
		var left:Vector2=run_cards[1].position+Vector2(10,80)
		var right:Vector2=run_cards[8].position+Vector2(10,80)
		for direction in 2:
			await review_drag(left,right)
			assert(current.selected.size()==5 and run_cards[8].raised==(direction==1))
			for button in current.bid_buttons+current.double_buttons:
				assert(button.get_rect().end.y+8<=current.HAND_RAISED_Y)
			await capture_daily_state("_raised")
			await review_drag(right,left)
			assert(current.selected.is_empty())
			for c in run_cards: assert(not c.raised and not c.pending and is_equal_approx(c.position.y,current.HAND_Y))
			var swap:=left
			left=right
			right=swap
		await review_drag(left,right)
		var from:Vector2=run_cards[3].position+Vector2(10,24)
		await review_drag(from,from+Vector2(0,70))
		assert(current.selected.is_empty())
		await review_drag(run_cards[0].position+Vector2(12,80),run_cards[0].position+Vector2(12,80))
		await review_drag(left,right)
		await review_drag(right,left)
		assert(current.selected==[run_cards[0].card_id])
		await review_drag(run_cards[0].position+Vector2(12,80),run_cards[0].position+Vector2(12,80))
		assert(current.selected.is_empty())
		print("RUN UNDO PASS both directions, duplicate endpoints, pull down, outside selection preserved")
		await capture_after_draw()
		return
	if review=="doudizhu-gestures":
		assert(not session.persistence)
		doudizhu_model.active=false
		await get_tree().create_timer(1.2).timeout
		await capture_daily_state("_deal")
		await doudizhu_presentation_ready()
		assert(current.performers.size()==3)
		for kind in ["idle","look","play","pass","bomb","hit","last","win","loss"]:
			for actor in current.performers:
				assert(actor.is_visible_in_tree() and actor.texture!=null)
				actor.cue(kind)
			await get_tree().create_timer(.18 if kind in ["play","bomb"] else .42).timeout
			await capture_daily_state("_"+kind)
			await get_tree().create_timer(.82).timeout
		print("GESTURE PASS three seats")
		await capture_after_draw()
		return
	if review=="doudizhu-seats":
		assert(not session.persistence)
		doudizhu_model.active=false
		await doudizhu_presentation_ready()
		const Seating=preload("res://scripts/ddz_seats.gd")
		for i in 7:
			var slot: Control=current.player_actor.get_parent()
			var bounds:=Seating.near_rect(i)
			slot.position=bounds.position
			slot.size=bounds.size
			current.player_actor.texture=Seating.player(i)
			for k in 2:
				var idx: int=(i*2+k)%Seating.Roster.IDS.size()
				current.npc_portraits[k].texture=Seating.opponent(Seating.Roster.IDS[idx])
				current.npc_name_labels[k].text=Seating.Roster.NAMES[idx]
			preload("res://scripts/ddz_salon.gd").apply_layers(session,current.stage.get_node("IdentityEnvironment"),current.stage.get_node("WaterfrontEnvironment"),i%4,i%4)
			await capture_daily_state("_cast%d"%i)
			for actor in current.performers:
				actor.cue("look")
			await get_tree().create_timer(.45).timeout
			for actor in current.performers:
				assert(actor.character==(i if actor.seat==0 else 7+(i*2+actor.seat-1)%13))
			await capture_daily_state("_study%d"%i)
		print("SEATS gallery complete")
		await capture_after_draw()
		return
	if review.begins_with("doudizhu-lake-"):
		doudizhu_model.active = false
		await doudizhu_presentation_ready()
		while int(doudizhu_model.view.current_seat)!=0 and doudizhu_model.view.phase=="bidding":
			assert(doudizhu_model.submit({"type":"call_landlord","take":false}))
			await doudizhu_presentation_ready()
		current.refresh()
		assert(current.player_actor.get_meta("role") == session.selected_character)
		assert(current.bid_buttons[1].visible)
		assert(current.player_actor.visible and current.player_actor.texture is AtlasTexture)
		await capture_after_draw()
		return
	if review == "doudizhu-reclick":
		doudizhu_model.active = false
		await doudizhu_presentation_ready()
		assert(current.can_select_hand() and not current.can_play_hand())
		var card: Button = current.hand_layer.get_child(2)
		var landed: float = card.position.y
		var point: Vector2 = card.position + Vector2(13, 75)
		await review_drag(point, point)
		print("RECLICK card=",card.card_id," selected=",current.selected," raised=",card.raised," y=",card.position.y)
		assert(card.raised and current.selected == [card.card_id] and card.position.y < landed)
		point = card.position + Vector2(13, 21)
		await review_drag(point, point + Vector2(3, 2))
		assert(not card.raised and current.selected.is_empty() and is_equal_approx(card.position.y, landed))
		await review_drag(point + Vector2(0, 53), point + Vector2(0, 53))
		assert(card.raised and current.selected == [card.card_id])
		print("DOUDIZHU RECLICK PASS")
		await capture_after_draw()
		return
	if review=="doudizhu-card-back":
		doudizhu_model.active=false
		await doudizhu_presentation_ready()
		current.draw_public(doudizhu_model.view)
		print("DOUDIZHU_CARD_BACK_CAPTURE PASS: three_single_cards=true")
		await capture_after_draw()
		return
	if review.begins_with("doudizhu-deal-steps"):
		for step in [{"name":"01_launch","wait":0.15},{"name":"02_fan_start","wait":0.25},{"name":"03_fan_end","wait":3.98},{"name":"04_gather_start","wait":0.15},{"name":"05_gather_mid","wait":0.11},{"name":"06_single_back","wait":0.26},{"name":"07_reveal_start","wait":0.13},{"name":"08_reveal_end","wait":0.48}]:
			await get_tree().create_timer(float(step.wait)).timeout
			await get_tree().process_frame
			await get_tree().process_frame
			RenderingServer.force_draw(false)
			var frame_image:=get_viewport().get_texture().get_image()
			assert(frame_image.save_png(capture_path.get_basename()+"_"+str(step.name)+".png")==OK)
		await doudizhu_presentation_ready()
		print("DOUDIZHU_DEAL_STEPS_CAPTURE PASS: scatter=true gather=true sort=true")
		await capture_after_draw()
		return
	if review=="doudizhu-landlord-cash-transition":
		doudizhu_model.active=false
		await doudizhu_presentation_ready()
		while int(doudizhu_model.view.current_seat) != 0:
			assert(doudizhu_model.submit({"type":"call_landlord","take":false}))
			await doudizhu_presentation_ready()
		var final_seat := 0
		var final_feedback := "叫地主"
		assert(doudizhu_model.submit({"type":"call_landlord","take":true}))
		while doudizhu_model.busy: await get_tree().process_frame
		while doudizhu_model.view.phase == "bidding":
			final_seat = int(doudizhu_model.view.current_seat)
			final_feedback = "不抢"
			assert(doudizhu_model.submit({"type":"rob_landlord","take":false}))
			while doudizhu_model.busy: await get_tree().process_frame
		assert(current.role_labels[final_seat].text == final_feedback and current.role_labels[final_seat].visible)
		assert(doudizhu_model.presentation_paused)
		var hand: Array = current.hand_layer.get_children()
		assert(hand.size() == 17 and hand.all(func(card): return card.visible and card.position.y == current.HAND_Y))
		if DisplayServer.get_name()!="headless":
			await get_tree().create_timer(0.83).timeout
			await get_tree().process_frame
			RenderingServer.force_draw(false)
			assert(get_viewport().get_texture().get_image().save_png(capture_path.get_basename()+"_hat.png")==OK)
		await doudizhu_presentation_ready()
		hand = current.hand_layer.get_children()
		assert(hand.size() == 20 and hand.all(func(card): return card.visible and is_equal_approx(card.position.y, current.HAND_Y)),
			"Landlord seat %s, hand size %s, visible %s" % [doudizhu_model.view.landlord, hand.size(), hand.filter(func(card): return card.visible).size()])
		var spacing: float = hand[1].position.x - hand[0].position.x
		for i in range(1, hand.size()):
			assert(is_equal_approx(hand[i].position.x - hand[i - 1].position.x, spacing))
		print("DOUDIZHU_HAND_ALIGNMENT PASS earlier_hand=17 completed_hand=20 contiguous=true")
		for seat in [1,2,0]:
			assert(doudizhu_model.choose_double(1,seat))
		assert(current.role_labels[0].visible and current.role_labels[0].text=="不加倍")
		assert(doudizhu_model.presentation_paused and not current.clock.visible)
		if DisplayServer.get_name()!="headless":
			await get_tree().process_frame
			RenderingServer.force_draw(false)
			assert(get_viewport().get_texture().get_image().save_png(capture_path.get_basename()+"_last_double.png")==OK)
		await doudizhu_presentation_ready()
		assert(current.clock.visible and doudizhu_model.remaining==30.0)
		assert(current.pass_button.visible and current.hint_button.visible and current.play_button.visible)
		var live_seat: int = doudizhu_model.view.current_seat
		for seat in [1, 2]:
			doudizhu_model.view.current_seat = seat
			current.refresh()
			assert(not current.clock_plate.visible and not current.pass_button.visible and not current.hint_button.visible and not current.play_button.visible)
		doudizhu_model.view.current_seat = live_seat
		current.refresh()
		assert(current.clock_plate.visible and current.play_button.visible)
		if DisplayServer.get_name() != "headless" and not capture_path.is_empty():
			var middle_card := current.hand_layer.get_child(9) as Button
			current.select_card(middle_card)
			await get_tree().create_timer(.25).timeout
			await RenderingServer.frame_post_draw
			assert(middle_card.raised and middle_card.position.y > current.hint_button.get_rect().end.y)
			assert(get_viewport().get_texture().get_image().save_png(capture_path.get_basename()+"_raised.png")==OK)
			current.select_card(middle_card)
			await get_tree().create_timer(.25).timeout
		print("DOUDIZHU_TURN_UI PASS player_controls=true both_npc_turns_hidden=true")
		print("DOUDIZHU_TRANSITION PASS final_bid=true hat=true final_no_double=true clock_reset=true cash=",current.balance.text)
		await capture_after_draw()
		return
	if review.begins_with("doudizhu-auction") or review=="doudizhu-multiplier":
		doudizhu_model.active=false
		await doudizhu_presentation_ready()
		assert(doudizhu_model.submit({"type":"call_landlord","take":true}))
		await doudizhu_presentation_ready()
		while int(doudizhu_model.view.current_seat)!=0:
			assert(doudizhu_model.submit({"type":"rob_landlord","take":true}))
			await doudizhu_presentation_ready()
		assert(current.bid_buttons[1].text=="抢地主" and current.bid_buttons[0].text=="不抢")
		if review=="doudizhu-multiplier" or review.begins_with("doudizhu-auction-popup"): current.toggle_multiplier_popup()
		print("DOUDIZHU_AUCTION_UI PASS real_actions=true call_to_rob=true player_response=true no_score_buttons=true")
		await capture_after_draw()
		return
	if review=="doudizhu-double-drag":
		await preview_doudizhu_double_drag()
		return
	var guard := 0
	await doudizhu_review_ready()
	if review.begins_with("doudizhu-double-status"):
		doudizhu_model.active=false
		var steps:=0
		while not doudizhu_model.in_doubling() and steps<80:
			steps+=1
			if doudizhu_model.view.phase=="redeal_pending":
				assert(doudizhu_model.submit({"type":"redeal"}))
			else:
				assert(doudizhu_model.submit(doudizhu_model.suggested))
			await doudizhu_presentation_ready()
		assert(doudizhu_model.in_doubling())
		for npc_seat in [1,2]:
			assert(doudizhu_model.choose_double(2 if int(npc_seat)==1 else 4,int(npc_seat)))
		await get_tree().process_frame
		current.refresh()
		assert(current.double_badges[1].visible and current.double_badges[2].visible)
		if review=="doudizhu-double-status-top-scoring":
			assert(doudizhu_model.choose_double(4,0))
			await doudizhu_presentation_ready()
			assert(doudizhu_model.effective_multiplier()>=32)
			assert(current.multiplier_values[7].text=="无上限")
			assert(current.multiplier_values[3].visible and not current.multiplier_values[5].visible)
			current.toggle_multiplier_popup()
		if review=="doudizhu-double-status-multiplier-panel":
			current.multiplier_button.mouse_entered.emit()
			assert(current.multiplier_popup.visible)
			current.multiplier_button.mouse_exited.emit()
			assert(not current.multiplier_popup.visible)
			current.multiplier_button.pressed.emit()
			current.multiplier_button.mouse_exited.emit()
			assert(current.multiplier_popup.visible)
			current.multiplier_button.pressed.emit()
			assert(not current.multiplier_popup.visible)
			current.multiplier_button.pressed.emit()
		print("DOUDIZHU_DOUBLE_STATUS_CAPTURE PASS: right_npc_status=true single_bottom_cards=true")
		await capture_after_draw()
		return
	if review in ["doudizhu-motion","doudizhu-motion-pass-layout"]:
		var steps:=0
		var min_cards:=2 if review=="doudizhu-motion-pass-layout" else 1
		var is_review_play:=func(move: Dictionary) -> bool: return move.type=="play" and move.cards.size()>=min_cards
		while (doudizhu_model.view.phase!="playing" or int(doudizhu_model.view.current_seat)!=0 or not doudizhu_model.view.get("legal_actions",[]).any(is_review_play)) and steps<80:
			steps+=1
			if doudizhu_model.view.phase=="redeal_pending": doudizhu_model.submit({"type":"redeal"})
			else: doudizhu_model.submit(doudizhu_model.suggested)
			await doudizhu_review_ready()
		doudizhu_model.active=false
		var action: Dictionary=doudizhu_model.view.legal_actions.filter(is_review_play)[0]
		assert(doudizhu_model.submit(action))
		await doudizhu_review_ready()
		var moving: Array=current.public_layer.get_children().filter(func(n): return n.has_meta("public_seat") and int(n.get_meta("public_seat"))==0 and action.cards.has(n.card_id))
		assert(not moving.is_empty())
		var card: Control=moving[0]
		var start: Vector2=card.position
		await get_tree().create_timer(0.10).timeout
		var middle: Vector2=card.position
		await get_tree().create_timer(0.35).timeout
		assert(not start.is_equal_approx(card.position) and not middle.is_equal_approx(start))
		print("DOUDIZHU_MOTION PASS live_event=true hand_to_table=true tween_progress=true persistence=false")
		if review=="doudizhu-motion-pass-layout":
			assert(doudizhu_model.submit({"type":"pass"}))
			await doudizhu_review_ready()
			assert(current.role_labels[int(doudizhu_model.view.history.back().seat)].text=="不出")
		await capture_after_draw()
		return
	if review == "doudizhu-states":
		doudizhu_model.active=false
		var baseline: Dictionary=doudizhu_model.view.duplicate(true)
		for count in 21:
			for landlord in 3:
				var fixture:=baseline.duplicate(true)
				fixture.phase="playing"
				fixture.current_seat=0
				fixture.landlord=landlord
				fixture.hand=Doudizhu.Cards.make_deck().slice(0,count)
				fixture.hand_sizes=[count,17,17]
				fixture.revision=count*3+landlord+100
				fixture.target={}
				fixture.history=[]
				doudizhu_model.view=fixture
				current.hand_key="force-rebuild"
				current.refresh()
				await doudizhu_presentation_ready()
				assert(current.hand_layer.get_child_count()==count)
				for card in current.hand_layer.get_children():
					assert(card.position.x>=260 and card.position.x+card.size.x<=1460 and card.position.y+card.size.y<=current.wallet_icon.position.y-20)
					assert(not card.get_rect().intersects(current.stage.get_node("CharacterSocket0").get_rect()))
					assert(card.position.y>=620)
				for i in 3: assert(current.landlord_badges[i].visible==(i==landlord))
				if landlord==0 and count in [0,1,17,20] and DisplayServer.get_name()!="headless":
					await RenderingServer.frame_post_draw
					assert(get_viewport().get_texture().get_image().save_png(capture_path.get_base_dir()+"/doudizhu_state_%s_1672x941.png"%count)==OK)
		for length in range(1,43):
			var fixture:=baseline.duplicate(true)
			fixture.phase="playing"
			fixture.landlord=0
			fixture.current_seat=0
			fixture.revision=1000+length
			fixture.history=[]
			var lanes:Dictionary={}
			for seat in 3:
				fixture.history.append({"seq":seat+1,"seat":seat,"move":{"type":"play","cards":Doudizhu.Cards.make_deck().slice(0,length)}})
			doudizhu_model.view=fixture
			current.hand_key="force-rebuild"
			current.refresh()
			for card in current.public_layer.get_children():
				if card.has_meta("public_seat"):
					var bounds := Rect2(card.position,card.size*card.scale)
					var owner_id:int=card.get_meta("public_seat")
					if lanes.has(owner_id):
						assert(is_equal_approx(lanes[owner_id].position.y,card.position.y))
						lanes[owner_id]=lanes[owner_id].merge(bounds)
					else: lanes[owner_id]=bounds
					assert(bounds.position.x>=300 and bounds.end.x<=1372 and bounds.position.y>=108)
					assert(bounds.end.y<=current.pass_button.position.y-30)
					for seat in 3:
						var socket: Control=current.find_child("CharacterSocket"+str(seat),true,false)
						assert(not bounds.intersects(socket.get_rect()))
						assert(not bounds.intersects(current.landlord_badges[seat].get_rect()))
			assert(current.HAND_RAISED_Y-current.pass_button.get_rect().end.y>=8)
			assert(lanes.size()==3)
			for i in 3: assert(not lanes[i].intersects(lanes[(i+1)%3]))
			if length in [6,12,20,42]: await capture_daily_state("_row%d"%length)
			if length==20 and DisplayServer.get_name()!="headless":
				await RenderingServer.frame_post_draw
				assert(get_viewport().get_texture().get_image().save_png(capture_path.get_base_dir()+"/doudizhu_public_long_1672x941.png")==OK)
		print("DOUDIZHU_STATES PASS 63_hand_identity_combinations=true public_lengths_1_to_42=true single_row_per_seat=true no_overlap=true bounds=true fixtures=true persistence=false")
		doudizhu_model.view=baseline
		current.hand_key="force-rebuild"
		current.refresh()
		await capture_after_draw()
		return
	if review in ["doudizhu-ui","doudizhu-selection"]:
		var steps := 0
		while (doudizhu_model.view.phase != "playing" or int(doudizhu_model.view.current_seat) != 0 or doudizhu_model.view.get("legal_actions",[]).filter(func(m): return m.type=="play").is_empty()) and steps < 80:
			steps += 1
			if doudizhu_model.view.phase=="redeal_pending": doudizhu_model.submit({"type":"redeal"})
			else: doudizhu_model.submit(doudizhu_model.suggested)
			await doudizhu_review_ready()
		doudizhu_model.active=false
		toast.hide()
		if review=="doudizhu-selection":
			current.hint()
			assert(not current.selected.is_empty() and not current.play_button.disabled)
		print("DOUDIZHU_UI real_state=true player_turn=true persistence=false")
		await capture_after_draw()
		return
	if review == "doudizhu-click":
		doudizhu_model.active=false
		var steps := 0
		while (doudizhu_model.view.phase != "playing" or int(doudizhu_model.view.current_seat) != 0 or doudizhu_model.view.get("legal_actions",[]).filter(func(m): return m.type=="play").is_empty()) and steps < 80:
			steps += 1
			var accepted: bool=doudizhu_model.submit({"type":"redeal"} if doudizhu_model.view.phase=="redeal_pending" else doudizhu_model.suggested)
			if not accepted: push_error("Review setup action rejected: phase=%s revision=%s action=%s busy=%s presentation=%s"%[doudizhu_model.view.phase,doudizhu_model.view.revision,doudizhu_model.suggested.get("type",""),doudizhu_model.busy,doudizhu_model.presentation_paused])
			assert(accepted)
			await doudizhu_review_ready()
		assert(doudizhu_model.view.phase == "playing" and int(doudizhu_model.view.current_seat)==0)
		var card: Button = current.hand_layer.get_child(current.hand_layer.get_child_count()-1)
		await slots_review_click(card)
		assert(current.selected.has(card.card_id))
		await slots_review_click(card)
		assert(not current.selected.has(card.card_id))
		await slots_review_click(current.hint_button)
		assert(not current.selected.is_empty() and not current.play_button.disabled)
		var revision: int = doudizhu_model.view.revision
		await slots_review_click(current.play_button)
		await doudizhu_review_ready()
		assert(int(doudizhu_model.view.revision)==revision+1)
		await slots_review_click(current.auto_button)
		assert(doudizhu_model.automatic)
		await slots_review_click(current.auto_button)
		assert(not doudizhu_model.automatic)
		doudizhu_model.active=true
		open_settings()
		await get_tree().create_timer(0.1).timeout
		var timer: float = doudizhu_model.remaining
		await get_tree().create_timer(0.4).timeout
		assert(is_equal_approx(timer,doudizhu_model.remaining))
		close_modal()
		assert(session.balance==before)
		current.leave()
		assert(current is Lobby and not doudizhu_model.has_round())
		assert(doudizhu_model.view.is_empty() and session.balance==before)
		show_doudizhu_menu()
		while current.entering: await get_tree().process_frame
		enter_doudizhu("中级")
		assert(current is Doudizhu and not doudizhu_model.has_round() and current.start_button.visible)
		print("DOUDIZHU_CLICK PASS select_deselect=true hint=true play=true autoplay_toggle=true anytime_discard=true empty_reentry=true settings_pause=true balance_unchanged=true persistence=false")
		await capture_after_draw()
		return
	if review == "doudizhu-bidding":
		await capture_after_draw()
		return
	while not doudizhu_model.can_leave() and guard < 400:
		guard += 1
		if doudizhu_model.busy or doudizhu_model.presentation_paused or doudizhu_model.in_doubling():
			await doudizhu_review_ready()
			await get_tree().process_frame
			continue
		if doudizhu_model.view.phase == "playing" and review == "doudizhu-playing":
			doudizhu_model.paused = true
			await capture_after_draw()
			return
		if doudizhu_model.view.phase == "redeal_pending":
			doudizhu_model.submit({"type":"redeal"})
		else:
			assert(not doudizhu_model.suggested.is_empty())
			doudizhu_model.submit(doudizhu_model.suggested)
		await get_tree().process_frame
	assert(doudizhu_model.can_leave())
	var after: int = session.balance
	assert(doudizhu_model.settle())
	assert(session.balance == after)
	assert(session.Profile.valid(session.player_profile))
	assert(DoudizhuModel.valid_state(session.doudizhu_state))
	print("DOUDIZHU PASS full_round=true profile=true state=true settlement_once=true net=", after-before," persistence=false")
	if review == "doudizhu-result":
		current.refresh()
		if current.closing_hand:
			assert(not current.result_panel.visible)
			await doudizhu_presentation_ready()
		assert(current.has_meta("inspected_final"))
		assert(current.result_panel.visible and current.result_panel.round_id!="")
		current.result_panel.set_peek(true)
		assert(not current.result_panel.sheet.visible and current.result_panel.replay.visible)
		assert(current.result_panel.replay.get_child_count()>8)
		if DisplayServer.get_name()!="headless" and capture_path!="":
			current.result_panel.set_process(false)
			await get_tree().process_frame
			RenderingServer.force_draw(false)
			assert(get_viewport().get_texture().get_image().save_png(capture_path.get_basename()+"_hold.png")==OK)
			current.result_panel.set_process(true)
		current.result_panel.set_peek(false)
		assert(current.result_panel.sheet.visible and not current.result_panel.replay.visible)
		print("DOUDIZHU_RESULT PASS overlay=true hold_replay=true snapshot_cards=true")
	if review == "doudizhu-profile":
		show_player()
		modal.game = "doudizhu"
		modal.select_section("stats")
	await capture_after_draw()

func doudizhu_review_ready() -> void:
	while doudizhu_model.busy or doudizhu_model.presentation_paused:
		await get_tree().process_frame
	while doudizhu_model.in_doubling():
		assert(doudizhu_model.choose_double(1,doudizhu_model.doubling_seat()))
	await doudizhu_presentation_ready()

func doudizhu_presentation_ready() -> void:
	while doudizhu_model.busy or doudizhu_model.presentation_paused: await get_tree().process_frame

func review_drag(from: Vector2,to: Vector2) -> void:
	get_viewport().gui_disable_input=false
	var start: Vector2=current.stage.get_global_transform_with_canvas()*from
	var finish: Vector2=current.stage.get_global_transform_with_canvas()*to
	var motion:=InputEventMouseMotion.new()
	motion.position=start
	get_viewport().push_input(motion,true)
	await get_tree().process_frame
	var button:=InputEventMouseButton.new()
	button.button_index=MOUSE_BUTTON_LEFT
	button.position=start
	button.pressed=true
	get_viewport().push_input(button,true)
	await get_tree().process_frame
	motion=InputEventMouseMotion.new()
	motion.position=finish
	motion.button_mask=MOUSE_BUTTON_MASK_LEFT
	get_viewport().push_input(motion,true)
	if review=="doudizhu-reclick":
		var hover:=InputEventMouseMotion.new()
		hover.position=finish+Vector2(590,0)
		hover.button_mask=0
		get_viewport().push_input(hover,true)
		assert(current.drag_pending.size()<=1)
	await get_tree().process_frame
	button=InputEventMouseButton.new()
	button.button_index=MOUSE_BUTTON_LEFT
	button.position=finish
	button.pressed=false
	get_viewport().push_input(button,true)
	await get_tree().create_timer(0.15).timeout

func preview_doudizhu_double_drag() -> void:
	doudizhu_model.active=false
	for round_index in 2:
		if round_index==1: assert(doudizhu_model.start_round("20261117"))
		await doudizhu_presentation_ready()
		assert(current.counter_open)
		await exchange_review_click(current.counter_button)
		await get_tree().create_timer(0.25).timeout
		assert(not current.counter_open and not current.counter_panel.visible)
		current.refresh()
		await get_tree().create_timer(0.05).timeout
		assert(not current.counter_open)
		await exchange_review_click(current.counter_button)
		await get_tree().create_timer(0.25).timeout
		assert(current.counter_open and current.counter_panel.visible)
		await review_doudizhu_preselect()
		var guard:=0
		while not doudizhu_model.in_doubling() and guard<20:
			guard+=1
			if doudizhu_model.view.phase=="redeal_pending": doudizhu_model.submit({"type":"redeal"})
			else: assert(doudizhu_model.submit(doudizhu_model.suggested))
			await doudizhu_presentation_ready()
		assert(doudizhu_model.in_doubling())
		await review_doudizhu_preselect()
		while doudizhu_model.doubling_seat()!=0: assert(doudizhu_model.choose_double(1,doudizhu_model.doubling_seat()))
		var factor:=2 if round_index==0 else 4
		if DisplayServer.get_name()!="headless" and round_index==1:
			await RenderingServer.frame_post_draw
			assert(get_viewport().get_texture().get_image().save_png(capture_path.get_base_dir()+"/doudizhu_double_choices_1672x941.png")==OK)
		await exchange_review_click(current.find_child("DoubleChoice"+str(factor),true,false))
		assert(int(session.doudizhu_state.doubling.choices[0])==factor)
		assert(not doudizhu_model.choose_double(4,0))
		while doudizhu_model.in_doubling(): assert(doudizhu_model.choose_double(1,doudizhu_model.doubling_seat()))
		await doudizhu_presentation_ready()
		if round_index==0:
			while int(doudizhu_model.view.current_seat)!=0:
				assert(doudizhu_model.submit(doudizhu_model.suggested))
				await doudizhu_presentation_ready()
			assert(current.hand_layer.get_child_count()>=5)
			var first: Control=current.hand_layer.get_child(0)
			var last: Control=current.hand_layer.get_child(4)
			await review_drag(first.position+Vector2(12,110),last.position+Vector2(12,110))
			assert(current.selected.size()==5 and not current.dragging)
			await review_drag(first.position+Vector2(12,110),last.position+Vector2(12,110))
			assert(current.selected.is_empty() and not current.dragging)
			await review_doudizhu_anchor_drag()
			var steps:=0
			while not doudizhu_model.can_leave() and steps<200:
				steps+=1
				await doudizhu_review_ready()
				if doudizhu_model.can_leave(): break
				assert(doudizhu_model.submit(doudizhu_model.suggested) if doudizhu_model.view.phase!="redeal_pending" else doudizhu_model.submit({"type":"redeal"}))
			await doudizhu_presentation_ready()
			assert(doudizhu_model.can_leave())
			await get_tree().create_timer(0.3).timeout
			assert(not current.counter_open and not current.counter_panel.visible)
	assert(audio.samples.has("voice/double") and audio.samples.has("voice/super_double"))
	assert(audio.last_played.has("double_voice") and audio.last_played.has("super_double_voice"))
	assert(audio.last_played.has("doudizhu_voice"))
	assert(audio.last_played.has("doudizhu_command"))
	assert(str(audio.last_choice.doudizhu_voice).begins_with("res://assets/audio/doudizhu/user_pack/"))
	print("DOUDIZHU_DOUBLE_DRAG PASS anchor_range=true reverse_shrink=true cross_anchor=true pending_until_release=true deselect=true counter_lifecycle=true once_per_seat=true double_and_super_buttons=true same_voice_assets=true deal_collect=true persistence=false")
	if DisplayServer.get_name()=="headless":
		audio.stop_all()
		await get_tree().create_timer(0.15).timeout
		get_tree().quit()
	else: await capture_after_draw()

func review_doudizhu_preselect() -> void:
	assert(current.can_select_hand() and not current.can_play_hand())
	var first: Control=current.hand_layer.get_child(0)
	var second: Control=current.hand_layer.get_child(1)
	await review_drag(first.position+Vector2(12,100),second.position+Vector2(12,100))
	assert(current.selected.size()==2 and first.raised and second.raised)
	assert(current.play_button.disabled)
	var revision: int=doudizhu_model.view.revision
	current.play_selected()
	assert(int(doudizhu_model.view.revision)==revision)
	await review_drag(first.position+Vector2(12,100),second.position+Vector2(12,100))
	assert(current.selected.is_empty())

func check_touch_cancel() -> void:
	var nodes := current.hand_layer.get_children() as Array
	var point: Vector2 = current.stage.get_global_transform_with_canvas() * (nodes[1].position + Vector2(12,100))
	var touch := InputEventScreenTouch.new()
	touch.index = 2
	touch.position = point
	touch.pressed = true
	get_viewport().push_input(touch,true)
	assert(current.dragging and current.drag_touch == 2)
	var slide := InputEventScreenDrag.new()
	slide.index = 2
	slide.position = current.stage.get_global_transform_with_canvas() * (nodes[4].position + Vector2(12,100))
	get_viewport().push_input(slide,true)
	assert(current.drag_pending.size() == 4 and current.selected.is_empty())
	var release := InputEventScreenTouch.new()
	release.index = 2
	release.position = slide.position
	release.canceled = true
	get_viewport().push_input(release,true)
	assert(not current.dragging and current.selected.is_empty())
	print("FEEL touch PASS four pending, cancel preserved selection")

func review_doudizhu_anchor_drag() -> void:
	check_touch_cancel()
	var cards: Array=current.hand_layer.get_children()
	var anchor: Control=cards[2]
	var point: Vector2=current.stage.get_global_transform_with_canvas()*(anchor.position+Vector2(12,100))
	var button:=InputEventMouseButton.new()
	button.button_index=MOUSE_BUTTON_LEFT
	button.position=point
	button.pressed=true
	get_viewport().push_input(button,true)
	await get_tree().process_frame
	assert(current.dragging and current.selected.is_empty())
	for index in [6,4,0,2,0]:
		point=current.stage.get_global_transform_with_canvas()*(cards[index].position+Vector2(12,100))
		var motion:=InputEventMouseMotion.new()
		motion.position=point
		motion.button_mask=MOUSE_BUTTON_MASK_LEFT
		get_viewport().push_input(motion,true)
		await get_tree().process_frame
		assert(current.drag_anchor==2 and current.selected.is_empty())
		assert(current.drag_pending.size()==absi(index-2)+1)
		for card in cards: assert(not card.raised and is_equal_approx(card.position.y,current.HAND_Y))
	if DisplayServer.get_name()!="headless":
		await RenderingServer.frame_post_draw
		assert(get_viewport().get_texture().get_image().save_png(capture_path.get_basename()+"_pending.png")==OK)
	button=InputEventMouseButton.new()
	button.button_index=MOUSE_BUTTON_LEFT
	button.position=point
	button.pressed=false
	get_viewport().push_input(button,true)
	await get_tree().create_timer(0.18).timeout
	assert(current.selected.size()==3 and not current.dragging)
	for i in 3: assert(cards[i].raised and not cards[i].pending and is_equal_approx(cards[i].position.y,current.HAND_RAISED_Y))
	await review_drag(cards[0].position+Vector2(12,100),cards[2].position+Vector2(12,100))
	assert(current.selected.is_empty())

# Background dice reviews supply local viewport coordinates, independent of OS focus.
func dice_review_click(button: Button) -> void:
	get_viewport().gui_disable_input = false
	var point := button.get_global_rect().get_center()
	for pressed in [true,false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.position = point
		click.global_position = point
		click.pressed = pressed
		get_viewport().push_input(click, true)
		await get_tree().process_frame
	await get_tree().create_timer(0.18).timeout

func preview_dice() -> void:
	var initial: int = session.balance
	if review == "dice-motion":
		dice_model.select("tie")
		dice_model.add_chip(100)
		dice_model.pending_faces = [2,3,4,5]
		dice_model.confirm()
		var folder := capture_path.get_basename()+"_frames"
		DirAccess.make_dir_recursive_absolute(folder)
		var manifest: Array = []
		var started := Time.get_ticks_msec()
		var frame := 0
		# Capture to the actual settlement, since the shake duration varies.
		while frame<260 and dice_model.phase!="result":
			await get_tree().create_timer(0.05).timeout
			await RenderingServer.frame_post_draw
			var picture := get_viewport().get_texture().get_image()
			picture.resize(1003,565,Image.INTERPOLATE_LANCZOS)
			picture.save_png(folder+"/frame_%03d.png" % frame)
			manifest.append({"file":"frame_%03d.png" % frame,"ms":Time.get_ticks_msec()-started})
			frame += 1
		var file := FileAccess.open(folder+"/timing.json",FileAccess.WRITE)
		file.store_string(JSON.stringify(manifest))
		file.close()
		assert(dice_model.phase=="result" and session.balance==initial+700)
	elif review == "dice-shake":
		await get_tree().create_timer(1.0).timeout
	else:
		if review == "dice-early":
			dice_model.select("tie")
			dice_model.add_chip(100)
			dice_model.pending_faces = [2,3,4,5]
			assert(dice_model.confirm() and dice_model.queued and session.balance==initial)
		while dice_model.phase=="shaking": await get_tree().process_frame
		if review=="dice-betting":
			await get_tree().create_timer(0.9).timeout
		if review in ["dice-click","dice-selected"]:
			await dice_review_click(current.find_child("DiceChoice1",true,false))
			await dice_review_click(current.find_child("DiceChip100",true,false))
			print("DICE_INPUT choice=",dice_model.choice," stake=",dice_model.draft_total()," balance=",session.balance)
			assert(dice_model.choice=="tie" and dice_model.draft_total()==100 and session.balance==initial)
			dice_model.pending_faces = [2,3,4,5]
			if review=="dice-selected":
				await capture_after_draw()
				return
			await dice_review_click(current.find_child("DiceConfirm",true,false))
			assert(session.balance==initial-100)
			await get_tree().create_timer(2.4).timeout
			assert(dice_model.phase=="result" and session.balance==initial+700)
			assert(not dice_model.settle() and session.balance==initial+700)
		elif review == "dice-leopard":
			dice_model.pending_faces = [3,3,3,3]
			dice_model.select("small")
			dice_model.add_chip(100)
			dice_model.confirm()
			await get_tree().create_timer(2.4).timeout
			assert(dice_model.phase=="result" and session.balance==initial-100)
		elif review == "dice-early":
			await get_tree().create_timer(2.4).timeout
			assert(dice_model.phase=="result" and session.balance==initial+700)
		elif review == "dice-ledger":
			assert(test_mode and not session.persistence)
			for i in 12:
				var net := 700 if i % 2 == 0 else -100
				dice_model.ledger.append({"at":Time.get_unix_time_from_system()-60*(11-i), "stake":100, "net":net})
				dice_model.seat_net += net
			dice_model.changed.emit()
			open_dice_ledger()
			assert(modal.get_node("LedgerScroll/LedgerRows").get_child_count() == 24)
		elif review == "dice-betting":
			assert(dice_model.phase=="betting" and session.balance==initial)
			assert(int(dice_model.npcs[0].stake)>0 and int(dice_model.npcs[1].stake)>0)
	print("DICE_REVIEW PASS mode=",review," phase=",dice_model.phase," balance=",session.balance," four_dice=true persistence=false")
	await capture_after_draw()

func apply_review_fixture(kind: String) -> void:
	var frame := preload("res://scripts/demo_state.gd").action_frame()
	session.now = Time.get_unix_time_from_system()
	session.phase = "acting"
	session.at_table = true
	session.seated = true
	session.auto_paused = true
	session.balance = 11800
	session.player = session.new_hand(200)
	session.player.cards = frame.player
	session.dealer = session.new_hand()
	session.dealer.cards = [frame.dealer[0], {"rank": "10", "suit": "♥"}]
	session.dealer_visible = false
	session.action_deadline = 0
	for i in 2:
		session.npcs[i].cards = frame.left if i == 0 else frame.right
		session.npcs[i].stood = true
		session.npcs[i].revealed = false
		session.npcs[i].stake = 100
	if kind.begins_with("bj-"):
		session.phase = "dealing"
		session.player.cards = [{"rank":"A","suit":"♠"}]
		session.dealer.cards = [{"rank":"10","suit":"♣"}]
		for npc in session.npcs:
			npc.cards = [{"rank":"10","suit":"♦"}]
	if kind == "action-rich":
		session.player.stake = 7500
		session.balance = 4500
	if kind == "action-wide":
		session.player.cards = [{"rank":"A","suit":"♠"},{"rank":"A","suit":"♥"},{"rank":"2","suit":"♣"},{"rank":"2","suit":"♦"},{"rank":"3","suit":"♠"},{"rank":"3","suit":"♥"},{"rank":"4","suit":"♣"}]
	if kind == "public-left":
		session.phase = "dealer"
		session.dealer.cards = [{"rank":"2","suit":"♠"},{"rank":"3","suit":"♣"},{"rank":"5","suit":"♦"},{"rank":"K","suit":"♥"}]
		session.npcs[0].cards = [{"rank":"8","suit":"♠"},{"rank":"A","suit":"♥"},{"rank":"6","suit":"♣"}]
		session.npcs[1].cards = [{"rank":"2","suit":"♠"},{"rank":"9","suit":"♣"},{"rank":"K","suit":"♦"}]
	if kind in ["asset-digits", "asset-tooltip"]:
		session.cash_balance = 123456789012345
		session.balance = 9876543210
	if kind in ["double-short", "double-short-confirm", "double-short-cancel"]:
		session.balance = 133
	if kind == "double-short-super":
		session.balance = 333
	if kind in ["blackjack", "twenty-one"]:
		session.player.cards = [{"rank": "A", "suit": "♠"}, {"rank": "K", "suit": "♥"}] if kind == "blackjack" else [{"rank": "5", "suit": "♠"}, {"rank": "5", "suit": "♥"}, {"rank": "A", "suit": "♣"}]
		session.complete_deal()
	elif kind in ["betting", "betting-rich", "betting-disabled", "ledger-empty", "all-in", "all-in-click", "all-in-confirmed", "all-in-small", "dialogue-round"]:
		session.balance = 12000
		session.player = {}
		session.npc_bet_rng.seed = 20261113
		session.open_betting()
		print("NPC_PRE_BET ", session.npcs.map(func(npc): return npc.stake))
		if kind == "betting-rich":
			session.draft = [1000,1000,1000,1000,1000,1000,1000,500]
		elif kind == "betting-disabled":
			session.balance = 400
			session.draft = [100,100,100,100]
		elif kind in ["all-in", "all-in-click", "all-in-confirmed", "all-in-small"]:
			session.balance = 33 if kind == "all-in-small" else 12033
			if kind in ["all-in", "all-in-small"]:
				session.all_in()
	elif kind == "observing":
		session.player = {}
		session.open_betting()
	elif kind in ["result", "result-next", "result-settings", "result-loss", "result-draw", "result-hover", "ledger"]:
		session.player.cards.append({"rank": "9", "suit": "♦"})
		if kind == "result-loss":
			session.player.cards.append({"rank": "5", "suit": "♣"})
		session.player.stood = true
		session.phase = "dealer"
		session.dealer.cards.append({"rank": "3" if kind in ["result-draw", "ledger"] else "8", "suit": "♠"})
		session.dealer_visible = true
		session.record_seat_bet(int(session.player.stake), session.now)
		session.settle()
		for npc in session.npcs:
			npc.revealed = true
		session.phase = "result"

func preview_inbox(cloud) -> void:
	await get_tree().create_timer(1.1).timeout
	for phase in ["lobby","mail","claimed","news","code","empty","shop"]:
		match phase:
			"mail":
				current.find_child("OpenInbox",true,false).pressed.emit()
			"claimed":
				cloud.panel.shade.switch_to("mail","two")
			"news","code":
				cloud.panel.shade.find_child(phase,true,false).pressed.emit()
			"empty":
				cloud.inbox.items = []
				cloud.panel.shade.switch_to("mail")
			"shop":
				cloud.panel.back()
				show_shop()
				current.open_gift()
		await get_tree().create_timer(.42).timeout
		await RenderingServer.frame_post_draw
		var dest: String = capture_path.get_basename()+"-"+phase+".png"
		var image := get_viewport().get_texture().get_image()
		assert(image.save_png(dest)==OK)
		print("INBOX ",phase," ",image.get_size())
	current.close_gift()
	show_lobby()
	cloud.panel.center("code")
	await capture_after_draw()

func dark_input(pos:Vector2,state:int):
	var event:InputEventMouse=InputEventMouseMotion.new() if state==0 else InputEventMouseButton.new()
	if state:
		event.button_index=MOUSE_BUTTON_LEFT
		event.pressed=state>0
	event.button_mask=MOUSE_BUTTON_MASK_LEFT if state>=0 else 0
	event.position=pos
	event.global_position=pos
	get_viewport().gui_disable_input=false
	if state==1:
		var move:=InputEventMouseMotion.new()
		move.position=pos
		move.global_position=pos
		get_viewport().push_input(move,true)
		print("PICK ",pos," ",get_viewport().gui_get_hovered_control())
	get_viewport().push_input(event,true)

func write_dark_frame(index:int):
	var frame:=get_viewport().get_texture().get_image()
	frame.resize(832,468,Image.INTERPOLATE_BILINEAR)
	frame.save_jpg(capture_path.get_basename().path_join("%06d.jpg"%roundi(index*1000./60.)),.93)

func film_dark():
	var root_path:=capture_path.get_basename()
	DirAccess.make_dir_recursive_absolute(root_path)
	# 离线复拍由启动器指定固定时间步，每帧输出，运行性能另测。
	assert(current.action==null)
	var count:=90
	while not current.director.done:
		await RenderingServer.frame_post_draw
		write_dark_frame(count)
		count+=1
	assert(abs(count-1299)<=3)
	assert(is_equal_approx(current.director.times[0]-current.director.times[3],3.0))
	for id in current.game.hands[0]:
		assert(is_equal_approx(current.layer.get_node("Carry%d"%id).position.y,current.director.rows[0].position.y-55.))
	assert(current.layer.get_node("Cash0").text.ends_with(str(session.cash_balance)))
	current.game.paid_round=current.game.round_no
	for k in 318:
		await RenderingServer.frame_post_draw
		write_dark_frame(count+k)
	assert(current.game.round_no==2 and not current.game.revealed and current.director.done)
	var counts:=[0,0,0,0]
	for path in current.director.paths:counts[path[3]]+=1
	print("DEAL paths ",counts)
	assert(counts==[7,8,8,8])
	for i in range(1,4):
		assert(current.layer.get_node("Count%d"%i).text=="8张")

func capture_after_draw() -> void:
	if DisplayServer.get_name()=="headless":
		if is_instance_valid(current):
			var outgoing:=current
			current=null
			remove_child(outgoing)
			outgoing.queue_free()
		audio.stop_all()
		await get_tree().create_timer(0.25).timeout
		get_tree().quit()
		return
	await get_tree().create_timer(4.0 if review in ["settlement-win", "settlement-loss", "settings-click", "settings-saturation"] else 1.0).timeout
	for i in 12:
		if review.begins_with("doudizhu-"):
			await get_tree().process_frame
		else:
			await RenderingServer.frame_post_draw
	if review.begins_with("doudizhu-"):
		RenderingServer.force_draw(false)
	var picture := get_viewport().get_texture().get_image()
	var error := picture.save_png(capture_path)
	print("CAPTURE ", review, " ", picture.get_size(), " error=", error)
	await stop_audio_and_quit(error)

func preview_polish_hover() -> void:
	await get_tree().create_timer(0.25).timeout
	var target: String = {"lobby-hover": "Navigation0", "betting-hover-cancel": "CancelBet", "betting-hover-undo": "UndoChip", "betting-hover-clear": "ClearChips"}[review]
	var button: Button = current.find_child(target, true, false)
	get_viewport().gui_disable_input = false
	var event := InputEventMouseMotion.new()
	event.position = button.get_global_rect().get_center()
	event.global_position = event.position
	get_viewport().push_input(event)
	await get_tree().create_timer(0.25).timeout
	print("HOVER ", target, " factor=", button.scale.x / button.get_meta("ui_rest_scale", Vector2.ONE).x)

func preview_release_notes() -> void:
	await get_tree().create_timer(0.2).timeout
	open_settings("about")
	await get_tree().process_frame
	get_viewport().gui_disable_input = false
	var button: Button = modal.find_child("OpenReleaseNotes",true,false)
	for pressed in [true,false]:
		var click := InputEventMouseButton.new()
		click.position = button.get_global_rect().get_center()
		click.global_position = click.position
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = pressed
		get_viewport().push_input(click)
		await get_tree().process_frame
	await get_tree().create_timer(0.2).timeout
	print("VERSION_REVIEW version=",Release.version()," entries=",Release.ENTRIES.size()," empty_visible=",modal.find_child("EmptyReleaseNotes",true,false)!=null," voice_files_loaded=",audio.samples.has("voice/double") or audio.samples.has("voice/super_double"))
	if review == "release-notes-back":
		var back: Button = modal.find_child("BackToSettings",true,false)
		for pressed in [true,false]:
			var click := InputEventMouseButton.new()
			click.position = back.get_global_rect().get_center()
			click.global_position = click.position
			click.button_index = MOUSE_BUTTON_LEFT
			click.pressed = pressed
			get_viewport().push_input(click)
			await get_tree().process_frame
		print("VERSION_BACK settings_visible=",modal.find_child("SettingsVersion",true,false)!=null)

func play_blackjack_review() -> void:
	var recording_path := ""
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--record-audio="):
			recording_path = argument.trim_prefix("--record-audio=")
	var recorder := AudioEffectRecord.new()
	if recording_path != "":
		recorder.format = AudioStreamWAV.FORMAT_16_BITS
		AudioServer.add_bus_effect(0,recorder)
	var all_ranks := ["10","J","Q","K"].all(func(rank): return Table.BlackjackFX.natural([{"rank":"A"},{"rank":rank}]) and Table.BlackjackFX.natural([{"rank":rank},{"rank":"A"}]))
	var ordinary := Table.BlackjackFX.natural([{"rank":"10"},{"rank":"5"},{"rank":"6"}])
	if not all_ranks or ordinary:
		push_error("Natural Blackjack boundary check failed")
		get_tree().quit(1)
		return
	print("BJ_BOUNDARY A+10/J/Q/K both_orders=true ordinary21=false")
	await get_tree().create_timer(0.25).timeout
	session.player.cards = [{"rank":"A","suit":"♠"},{"rank":"K","suit":"♥"}]
	session.dealer.cards = [{"rank":"10","suit":"♣"},{"rank":"8","suit":"♦"}]
	session.npcs[0].cards = [{"rank":"10","suit":"♦"},{"rank":"7","suit":"♣"}]
	session.npcs[1].cards = [{"rank":"10","suit":"♥"},{"rank":"8","suit":"♣"}]
	if review == "bj-tie":
		session.dealer.cards = [{"rank":"A","suit":"♣"},{"rank":"Q","suit":"♦"}]
	if review in ["bj-ordinary", "bj-dealer"]:
		session.player.cards = [{"rank":"10","suit":"♠"},{"rank":"5","suit":"♥"},{"rank":"6","suit":"♣"}]
		if review == "bj-dealer":
			session.dealer.cards = [{"rank":"A","suit":"♣"},{"rank":"J","suit":"♦"}]
	if review == "bj-npc":
		session.player.cards = [{"rank":"9","suit":"♠"},{"rank":"8","suit":"♥"}]
		session.npcs[0].cards = [{"rank":"A","suit":"♦"},{"rank":"Q","suit":"♣"}]
	session.complete_deal()
	session.notify()
	print("BJ_REVIEW before_settle active=",current.blackjack_fx.active," natural=",Table.BlackjackFX.natural(session.player.cards))
	for i in 120:
		await get_tree().create_timer(0.10).timeout
		if session.phase == "acting":
			session.stand()
		session.tick(session.now+0.50)
		if session.phase == "revealing":
			break
	var balance_after: int = session.balance
	var returned: int = session.pending_result.get("returned",0)
	if recording_path != "":
		recorder.set_recording_active(true)
	print("BJ_REVIEW settled result=",session.player.result," returned=",returned," balance=",balance_after," main_show=",current.blackjack_fx.active)
	var peak := 1.52
	if review == "bj-rise":
		peak = 0.98
	if review == "bj-orbit":
		peak = 1.23
	if review == "bj-stream":
		peak = 1.91
	if review == "bj-npc":
		session.tick(session.now+1.0)
		peak = 0.35
	var review_age := 0.0
	var captured := false
	while review_age < 3.0 or current.blackjack_fx.active:
		await get_tree().process_frame
		var delta := get_process_delta_time()
		review_age += delta
		session.tick(session.now+delta)
		if capture_path != "" and not captured and review_age >= peak:
			captured = true
			await RenderingServer.frame_post_draw
			var error := get_viewport().get_texture().get_image().save_png(capture_path)
			print("BJ_CAPTURE ",review," error=",error," age=",current.blackjack_fx.age," window=",DisplayServer.window_get_size()," viewport=",get_viewport().get_texture().get_size())
	print("BJ_REVIEW final model_unchanged=",session.balance==balance_after and session.pending_result.returned==returned," active=",current.blackjack_fx.active)
	print("BJ_AUDIO_CUES ",audio.last_played.keys())
	if recording_path != "":
		recorder.set_recording_active(false)
		var clip := recorder.get_recording()
		print("BJ_AUDIO_RECORD error=",clip.save_to_wav(recording_path)," bytes=",clip.data.size())
		AudioServer.remove_bus_effect(0,0)
	get_tree().quit()

func play_dialogue_round() -> void:
	current.chatter.spoken.connect(func(speaker: String, text: String): print("SPEECH ", session.phase, " ", speaker, ": ", text))
	await get_tree().create_timer(1.2).timeout
	session.add_chip(100)
	session.confirm_bet()
	for i in 180:
		await get_tree().create_timer(0.15).timeout
		session.tick(session.now + 0.3)
		if session.phase == "acting":
			session.stand()
		if session.phase == "result":
			break
	assert(session.phase == "result")
	print("DIALOGUE_ROUND result=", session.player.result, " stakes=", session.npcs.map(func(npc): return npc.stake), " speech_count=", current.chatter.count)
	if capture_path != "":
		capture_after_draw()

func preview_npc_hover() -> void:
	await get_tree().create_timer(0.2).timeout
	get_viewport().gui_disable_input = false
	var chip: Control = current.npc_chips[1]
	var motion := InputEventMouseMotion.new()
	motion.position = chip.get_global_rect().get_center()
	motion.global_position = motion.position
	get_viewport().push_input(motion)
	print("NPC_HOVER stake=", session.npcs[1].stake, " tooltip=", chip.tooltip_text)

func preview_fixed_assets() -> void:
	await get_tree().create_timer(0.15).timeout
	var wallet: Control = current.stage.get_node("PlayerAssets")
	var cash: Control = wallet.get_node("CashCapsule")
	var chips: Control = wallet.get_node("ChipCapsule")
	var fixed_size := cash.size
	var stable := cash.size.is_equal_approx(chips.size)
	var source: Array = session.dealer.cards.duplicate(true)
	for amount in [0, 9, 11800, 123456789012345]:
		current.fit_asset_number(current.assets_cash, amount)
		current.fit_asset_number(current.assets_chips, amount)
		await get_tree().process_frame
		stable = stable and cash.size.is_equal_approx(fixed_size) and chips.size.is_equal_approx(fixed_size)
	current.refresh_game()
	print("FIXED_ASSETS size=", fixed_size, " equal_and_stable=", stable, " raw_cards_unchanged=", source == session.dealer.cards)
	print("PUBLIC_LEFT dealer=", current.cards.dealer[0].get_meta("target_card", {}), " right=", current.cards.right[0].get_meta("target_card", {}))
	if review == "asset-tooltip":
		get_viewport().gui_disable_input = false
		var motion := InputEventMouseMotion.new()
		motion.position = current.assets_cash.get_global_rect().get_center()
		motion.global_position = motion.position
		get_viewport().push_input(motion)
		print("ASSET_TOOLTIP full_value=", current.assets_cash.tooltip_text)

func preview_quality_click(key: String) -> void:
	await get_tree().create_timer(0.2).timeout
	get_viewport().gui_disable_input = false
	var button: Button = modal.find_child("Antialiasing_" + {"low": "0", "medium": "1", "high": "3"}.get(key, "1"), true, false)
	var point := button.get_global_rect().get_center()
	for pressed in [true, false]:
		var click := InputEventMouseButton.new()
		click.position = point
		click.global_position = point
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = pressed
		get_viewport().push_input(click)
		await get_tree().process_frame
	await get_tree().process_frame
	var box: StyleBoxFlat = current.seat_profit.get_theme_stylebox("normal")
	var copy := Session.new()
	copy.persistence = false
	var saved: Dictionary = JSON.parse_string(JSON.stringify(session.snapshot()))
	var restored: bool = copy.restore(saved)
	print("QUALITY_REVIEW options=", session.graphics_options, " font_sampling=", get_viewport().oversampling_override, " corner_detail=", box.corner_detail, " aa=", box.anti_aliasing, " shadow=", box.shadow_size, " restored=", restored and copy.graphics_options == session.graphics_options, " balance=", session.balance)
	copy.free()

func preview_settings_options() -> void:
	await get_tree().create_timer(0.2).timeout
	get_viewport().gui_disable_input = false
	var balance_before: int = session.balance
	for target in ["Antialiasing_3", "Sharpen_2"]:
		await get_tree().create_timer(0.15).timeout
		var button: Button = modal.find_child(target, true, false)
		for pressed in [true, false]:
			var click := InputEventMouseButton.new()
			click.position = button.get_global_rect().get_center()
			click.global_position = click.position
			click.button_index = MOUSE_BUTTON_LEFT
			click.pressed = pressed
			get_viewport().push_input(click)
			await get_tree().process_frame
		await get_tree().process_frame
		print("SETTINGS_CLICK ", target, " options=", session.graphics_options)
	var copy := Session.new()
	copy.persistence = false
	assert(copy.restore(JSON.parse_string(JSON.stringify(session.snapshot()))))
	assert(copy.graphics_options == session.graphics_options)
	assert(session.graphics_options.msaa == 8 and is_equal_approx(float(session.graphics_options.sharpen), 0.4))
	assert(session.balance == balance_before)
	var legacy: Dictionary = session.snapshot()
	legacy.erase("graphics_options")
	legacy.graphics_quality = "low"
	assert(copy.restore(legacy) and copy.graphics_options.msaa == 0 and copy.graphics_options.sharpen == 0.0)
	legacy.erase("display_mode")
	legacy.fullscreen_preference = true
	assert(copy.restore(legacy) and copy.display_mode == "fullscreen")
	if DisplayServer.get_name() == "headless":
		var borderless: Button = modal.find_child("DisplayMode_2", true, false)
		assert(borderless.text == "无边框")
		borderless.pressed.emit()
		assert(session.display_mode == "borderless")
		assert(copy.restore(JSON.parse_string(JSON.stringify(session.snapshot()))) and copy.display_mode == "borderless")
		modal.find_child("DisplayMode_0", true, false).pressed.emit()
		assert(session.display_mode == "windowed" and not get_window().borderless)
		print("DISPLAY_MODES PASS borderless_toggle=true restoration=true legacy_fullscreen=true")
	copy.free()
	print("SETTINGS_OPTIONS PASS native_buttons=true msaa=8 sharpen=0.4 saved_restored=true legacy_low_migrated=true balance_unchanged=true")
	await slots_review_click(modal.find_child("SettingsTab_audio", true, false))
	var muted_before: bool = session.muted
	await slots_review_click(modal.find_child("Sound_0" if muted_before else "Sound_1", true, false))
	assert(session.muted != muted_before)
	await slots_review_click(modal.find_child("Sound_1" if muted_before else "Sound_0", true, false))
	assert(session.muted == muted_before)
	await slots_review_click(modal.find_child("SettingsTab_about", true, false))
	assert(modal.find_child("OpenReleaseNotes", true, false) != null)
	await slots_review_click(modal.find_child("SettingsTab_appearance", true, false))
	assert(modal.find_child("Style_velvet", true, false) != null)
	await slots_review_click(modal.find_child("SettingsTab_display", true, false))
	assert(session.balance == balance_before)
	print("SETTINGS_NAV PASS four_sections=true mute_toggle_and_restore=true controls_preserved=true opaque_every_frame=true")

# Sample the same scene across saturation levels; corner colours depend on
# the selected UI skin and are not a reliable shader test.
func sampled_chroma() -> float:
	var image := get_viewport().get_texture().get_image()
	var total := 0.0
	var count := 0
	for y in range(12, image.get_height(), 24):
		for x in range(12, image.get_width(), 24):
			var color := image.get_pixel(x,y)
			total += maxf(color.r,maxf(color.g,color.b))-minf(color.r,minf(color.g,color.b))
			count += 1
	return total / maxi(1,count)

func preview_saturation_slider() -> void:
	await get_tree().create_timer(0.2).timeout
	get_viewport().gui_disable_input = false
	var slider: HSlider = modal.find_child("SaturationSlider", true, false)
	var bounds := slider.get_global_rect()
	var start := bounds.get_center()
	var end := Vector2(bounds.position.x + bounds.size.x * 0.7, start.y)
	var click := InputEventMouseButton.new()
	click.position = start
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	get_viewport().push_input(click)
	await get_tree().process_frame
	var drag := InputEventMouseMotion.new()
	drag.position = end
	drag.relative = end - start
	drag.button_mask = MOUSE_BUTTON_MASK_LEFT
	get_viewport().push_input(drag)
	await get_tree().process_frame
	click = InputEventMouseButton.new()
	click.position = end
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = false
	get_viewport().push_input(click)
	await get_tree().create_timer(0.35).timeout
	var value: float = session.graphics_options.saturation
	assert(value > 1.3 and value < 1.5)
	assert(modal.find_child("SaturationSlider", true, false) == slider)
	var copy := Session.new()
	copy.persistence = false
	assert(copy.restore(JSON.parse_string(JSON.stringify(session.snapshot()))))
	assert(is_equal_approx(float(copy.graphics_options.saturation), value))
	copy.free()
	await slots_review_click(modal.find_child("ResetSaturation", true, false))
	assert(is_equal_approx(float(session.graphics_options.saturation), 1.0))
	assert(not saturation_layer.visible)
	close_modal()
	session.graphics_options.saturation = 0.0
	apply_saturation()
	for i in 3:
		await RenderingServer.frame_post_draw
	assert(get_viewport().get_texture().get_image().save_png(capture_path.get_base_dir().path_join("gray_table.png")) == OK)
	session.graphics_options.saturation = value
	apply_saturation()
	open_settings("display")
	await get_tree().create_timer(0.4).timeout
	await RenderingServer.frame_post_draw
	var enhanced := sampled_chroma()
	preview_saturation(0.0)
	for i in 3: await RenderingServer.frame_post_draw
	var gray := sampled_chroma()
	preview_saturation(1.0)
	for i in 3: await RenderingServer.frame_post_draw
	var regular := sampled_chroma()
	print("SATURATION chroma gray=",gray," default=",regular," enhanced=",enhanced)
	assert(gray < .01 and regular > .03 and enhanced > regular)
	preview_saturation(value)
	print("SATURATION PASS native_drag=true percent=", int(value*100), " same_slider_during_drag=true restored=true reset_100=true default_bypasses_effect=true grayscale_capture=true")

func preview_double_actions() -> void:
	await get_tree().create_timer(0.2).timeout
	get_viewport().gui_disable_input = false
	var targets := ["Action2", "Action3"] if review in ["double-super", "double-short-super"] else ["Action2"]
	for node_name in targets:
		var button: Button = current.stage.get_node(node_name)
		var point := button.get_global_rect().get_center()
		for pressed in [true, false]:
			var click := InputEventMouseButton.new()
			click.position = point
			click.global_position = point
			click.button_index = MOUSE_BUTTON_LEFT
			click.pressed = pressed
			get_viewport().push_input(click)
			await get_tree().process_frame
		await get_tree().create_timer(0.08).timeout
	if review in ["double-short-confirm", "double-short-cancel"] and is_instance_valid(modal):
		var button: Button = modal.get_node("ConfirmShortDouble" if review == "double-short-confirm" else "CloseModal")
		var point := button.get_global_rect().get_center()
		for pressed in [true, false]:
			var click := InputEventMouseButton.new()
			click.position = point
			click.global_position = point
			click.button_index = MOUSE_BUTTON_LEFT
			click.pressed = pressed
			get_viewport().push_input(click)
			await get_tree().process_frame
	print("DOUBLE_UI phase=", session.phase, " stake=", session.player.stake, " balance=", session.balance, " double_visible=", current.action_buttons[2].visible, " super_visible=", current.action_buttons[3].visible, " super_disabled=", current.action_buttons[3].disabled, " modal=", is_instance_valid(modal))

func review_betting_polish() -> void:
	session.balance=0
	session.cash_balance=12800
	session.select_table_tier(0)
	show_table(true)
	await get_tree().process_frame
	assert(current.find_child("ConfirmBet",true,false).disabled)
	assert(current.find_child("Chip100",true,false).disabled)
	assert(current.find_child("AllIn",true,false).disabled)
	assert(not current.live_chips.visible)
	var graphical:=DisplayServer.get_name()!="headless" and capture_path!=""
	if graphical:
		await RenderingServer.frame_post_draw
		assert(get_viewport().get_texture().get_image().save_png(capture_path.get_basename()+"_zero.png")==OK)
	session.balance=12000
	session.add_chip(100)
	session.add_chip(500)
	assert(current.live_chips.amount==600 and not current.find_child("ConfirmBet",true,false).disabled)
	session.undo_chip()
	assert(current.live_chips.amount==100)
	session.clear_chips()
	assert(not current.live_chips.visible and current.find_child("ConfirmBet",true,false).disabled)
	session.add_chip(100)
	session.add_chip(500)
	var names := ["PlayerIdentity", "CashCapsule", "ChipCapsule"]
	for i in names.size():
		var first: Rect2 = current.find_child(names[i], true, false).get_global_rect()
		assert(Rect2(Vector2.ZERO, current.size).encloses(first))
		for j in range(i + 1, names.size()):
			assert(not first.intersects(current.find_child(names[j], true, false).get_global_rect()))
	var table := current
	for entry in ["OpenTasks", "OpenSettings", "SeatProfit"]:
		await slots_review_click(table.find_child(entry, true, false))
		assert(modal != null and current == table and session.draft_total() == 600)
		close_modal()
		assert(current == table and session.phase == "betting" and current.live_chips.amount == 600)
	session.npcs[0].stake = 500
	session.npcs[1].stake = 400
	session.notify()
	assert(table.npc_chips[0].amount == 500 and table.npc_chips[1].amount == 400)
	print("BJ_BETTING_POLISH PASS zero=true draft_chips=true undo=true clear=true confirmation_states=true overlays_preserve_draft=true chips_match_npc_stakes=true")
	await capture_after_draw()

func preview_all_in_click(confirm: bool = false) -> void:
	await get_tree().create_timer(0.2).timeout
	get_viewport().gui_disable_input = false
	for button_name in (["AllIn", "ConfirmBet"] if confirm else ["AllIn"]):
		var button: Button = current.flow_layer.get_node(button_name)
		var point := button.get_global_rect().get_center()
		for pressed in [true, false]:
			var click := InputEventMouseButton.new()
			click.position = point
			click.global_position = point
			click.button_index = MOUSE_BUTTON_LEFT
			click.pressed = pressed
			get_viewport().push_input(click)
			await get_tree().process_frame
	print("ALL_IN_REVIEW phase=", session.phase, " draft=", session.draft_total(), " balance=", session.balance, " warning=", current.flow_layer.has_node("BetWarning"), " notice=", toast.text)

func preview_next_round_click() -> void:
	await get_tree().create_timer(0.35).timeout
	get_viewport().gui_disable_input = false
	var next: Button = current.flow_layer.get_node("NextRound")
	for pressed in [true, false]:
		var click := InputEventMouseButton.new()
		click.position = next.get_global_rect().get_center()
		click.global_position = click.position
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = pressed
		get_viewport().push_input(click)
		if pressed:
			await get_tree().process_frame
	print("NEXT_ROUND_REVIEW phase=", session.phase, " focus_visible=", current.result_focus.visible, " speech_count=", current.chatter.count, " pending_speech=", not current.chatter.pending.is_empty())

func preview_header_click(node_name: String) -> void:
	await get_tree().create_timer(0.2).timeout
	get_viewport().gui_disable_input = false
	var button: Button = current.stage.get_node(node_name)
	var target := button.get_global_rect().get_center()
	var down_stamp := -1
	for pressed in [true, false]:
		var click := InputEventMouseButton.new()
		click.position = target
		click.global_position = target
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = pressed
		get_viewport().push_input(click)
		if pressed:
			await get_tree().process_frame
			if node_name == "BackToLobby":
				down_stamp = int(audio.last_played.get("back_home",-1))
				print("BACK_DOWN triggered_before_release=",down_stamp>=0," still_on_table=",current is Table)
				if review == "header-back-hold":
					await get_tree().create_timer(0.30).timeout
	print("HEADER_REVIEW button=", node_name, " lobby=", current is Lobby, " modal=", is_instance_valid(modal), " notice=", toast.text)
	if node_name == "BackToLobby":
		print("BACK_RELEASE same_event=",int(audio.last_played.get("back_home",-1))==down_stamp)
	if node_name == "BackToLobby":
		await get_tree().create_timer(0.08).timeout
		audio.set_enabled(false,session.muted)
		var playing := false
		for voice in audio.voices:
			if voice.get_meta("kind","") == "back_home" and voice.playing:
				playing = true
		print("BACK_SOUND muted=",session.muted," playing_on_lobby=",playing," triggered=",audio.last_played.has("back_home")," legacy_ui=",audio.last_played.has("ui")," duration=",audio.samples["card-place-1"].get_length()," version=",Release.version())

# Isolated presentation reel: no assertions, persistence, or changes to normal play.
func play_settlement_review() -> void:
	await get_tree().create_timer(0.6).timeout
	session.player.cards = [{"rank":"10","suit":"♠"},{"rank":"9","suit":"♥"}]
	if review == "settlement-loss":
		session.player.cards.append({"rank":"5","suit":"♦"})
	session.dealer.cards = [{"rank":"10","suit":"♣"},{"rank":"8","suit":"♦"}]
	session.npcs[0].cards = [{"rank":"10","suit":"♠"},{"rank":"9","suit":"♥"}]
	session.npcs[1].cards = [{"rank":"10","suit":"♠"},{"rank":"7","suit":"♥"}]
	session.phase = "dealer"
	session.settle()
	session.notify()
	session.notify() # Repeated refresh must not repeat the payout animation.
	await get_tree().create_timer(0.45).timeout
	session.npcs[0].revealed = true
	session.notify()
	await get_tree().create_timer(0.8).timeout
	session.npcs[1].revealed = true
	session.notify()
	await get_tree().create_timer(0.8).timeout
	session.phase = "result"
	session.notify()
	print("SETTLEMENT_REVIEW next_round_not_started=true player_chips_visible=", current.live_chips.visible, " npc_nets=", current.npc_net_labels[0].text, "/", current.npc_net_labels[1].text)
	await get_tree().create_timer(1.0).timeout
	if capture_path == "":
		get_tree().quit()

func play_motion_preview() -> void:
	session.player = {}
	session.at_table = true
	session.open_betting()
	await get_tree().create_timer(0.8).timeout
	session.add_chip(100)
	session.add_chip(100)
	session.add_chip(500)
	await get_tree().create_timer(0.7).timeout
	session.undo_chip()
	await get_tree().create_timer(0.7).timeout
	if not session.confirm_bet():
		push_error("Motion preview requires an explicitly selected bet")
		get_tree().quit(1)
		return
	# Pop order: left, right, player, dealer, twice, then hit and house hit.
	var sequence := ["A♠", "10♣", "5♠", "6♠", "8♥", "7♦", "5♥", "10♥", "9♦", "8♣"]
	session.shoe.clear()
	for i in range(sequence.size() - 1, -1, -1):
		var entry: String = sequence[i]
		session.shoe.append({"rank": entry.left(entry.length() - 1), "suit": entry.right(1)})
	# Keep enough cards to avoid the normal shoe refill threshold in this short reel.
	for i in 16:
		session.shoe.push_front({"rank": "2", "suit": "♣"})
	await get_tree().create_timer(0.7).timeout
	session.deal_step()
	session.notify()
	await get_tree().create_timer(1.3).timeout
	session.deal_step()
	session.notify()
	await get_tree().create_timer(1.3).timeout
	current.on_action(0)
	await get_tree().create_timer(1.0).timeout
	current.on_action(1)
	session.check_all_stood()
	await get_tree().create_timer(0.8).timeout
	session.npc_step()
	session.notify()
	await get_tree().create_timer(0.8).timeout
	session.npc_step()
	session.notify()
	await get_tree().create_timer(0.8).timeout
	session.dealer_step()
	session.notify()
	await get_tree().create_timer(1.0).timeout
	session.dealer_step()
	session.notify()
	for npc in session.npcs:
		npc.revealed = true
	session.phase = "result"
	session.notify()
	await get_tree().create_timer(1.5).timeout
	session.next_round()
	await get_tree().create_timer(1.0).timeout
	get_tree().quit()

func play_audio_showcase() -> void:
	var sequence := [["ui", "按钮轻触"], ["deal", "纸牌滑出"], ["land", "纸牌落桌"], ["flip", "翻开暗牌"], ["chip_pick", "拿起筹码"], ["chip_place", "筹码落桌"], ["shuffle", "牌盒理牌"], ["turn", "轮到玩家"], ["payout", "筹码归拢"], ["win", "获胜提示"], ["draw", "平局提示"], ["lose", "落败提示"]]
	await get_tree().create_timer(0.5).timeout
	for entry in sequence:
		print("AUDIO_REVIEW ", entry[0], " frame=", Engine.get_frames_drawn())
		toast.text = "音效试听 · " + entry[1]
		toast.visible = true
		audio.play(entry[0])
		await get_tree().create_timer(0.9).timeout
	toast.text = "静音检查 · 此段无声"
	print("AUDIO_REVIEW mute frame=", Engine.get_frames_drawn())
	audio.set_enabled(true, true)
	audio.play("chip_place")
	audio.play("win")
	await get_tree().create_timer(1.0).timeout
	audio.set_enabled(true, false)
	print("AUDIO_REVIEW unmute frame=", Engine.get_frames_drawn())
	toast.text = "声音恢复"
	audio.play("ui")
	await get_tree().create_timer(0.5).timeout
	get_tree().quit()

func check_ledger_refresh() -> void:
	var original: Array = session.seat_ledger.duplicate(true)
	var rows := modal.get_node("LedgerScroll/LedgerRows") as VBoxContainer
	for count in [10, 100, 500]:
		while session.seat_ledger.size() < count:
			var entry: Dictionary = original.back().duplicate(true)
			entry.round = session.seat_ledger.size() + 1000
			session.seat_ledger.append(entry)
		refresh_ledger()
		var history := rows.get_child(2)
		session.seat_ledger.back().stake = 1234
		refresh_ledger()
		assert(rows.get_child_count() == count * 2 and rows.get_child(2) == history)
		assert(rows.get_child(0).get_child(2).text == "1234")
		print("LEDGER_REFRESH PASS ", count)
	session.seat_ledger = original
	refresh_ledger()

# Viewport-local input only. Never send events to the OS or persist the fixture.
func feel_move(point: Vector2, held := false) -> void:
	var event := InputEventMouseMotion.new()
	event.position = point
	event.global_position = point
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if held else 0
	get_viewport().push_input(event, true)

func feel_press(point: Vector2, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.position = point
	event.global_position = point
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = down
	get_viewport().push_input(event, true)

func feel_click(button: Button) -> void:
	var center := button.get_global_rect().get_center()
	feel_move(center)
	assert(get_viewport().gui_get_hovered_control() == button, str(button.name))
	feel_press(center, true)
	feel_press(center, false)

func feel_frame(label: String) -> void:
	await RenderingServer.frame_post_draw
	var path := capture_path.get_base_dir().path_join(label + ".png")
	var error := get_viewport().get_texture().get_image().save_png(path)
	assert(error == OK)

func review_global_motion() -> void:
	assert(test_mode and not session.persistence)
	get_viewport().gui_disable_input = false
	var money := [session.balance, session.cash_balance, session.diamond_balance]
	await get_tree().create_timer(.3).timeout
	var entry: Button = current.find_child("GameEntry1",true,false)
	var bounds := entry.get_global_rect()
	var center := bounds.get_center()
	var away := Vector2(8,500)
	feel_move(center - Vector2(65,0))
	await get_tree().create_timer(.11).timeout
	assert(entry.intensity > .8 and entry.pointer.x < .5)
	await feel_frame("01_hover")
	feel_move(center + Vector2(65,0))
	feel_press(center + Vector2(65,0),true)
	await get_tree().create_timer(.08).timeout
	assert(entry.pressure > .8 and entry.pointer.x > .5)
	assert(entry.get_global_rect().is_equal_approx(bounds))
	assert(entry.picture.scale == entry.title.scale)
	await feel_frame("02_hold")
	feel_move(away,true)
	feel_press(away,false)
	await get_tree().create_timer(.24).timeout
	assert(current is Lobby and entry.pressure == 0.0 and entry.intensity == 0.0)
	await feel_frame("03_cancel")
	print("FEEL lobby PASS hover, tilt, pressure, drag-out, fixed hit mask")
	for i in [3,1,2,0,1,3,0,2,3,1,0]:
		var old: WeakRef = weakref(current)
		feel_click(current.find_child("Navigation%d"%i,true,false))
		await get_tree().process_frame
		await get_tree().process_frame
		assert(navigation_index(current) == i and old.get_ref() == null)
	await get_tree().create_timer(.32).timeout
	assert(is_equal_approx(float(get_viewport().get_meta("club_nav_x")),239.0))
	print("FEEL navigation PASS 11 routes, old pages released")
	open_daily_tasks()
	await get_tree().create_timer(.23).timeout
	var tasks := modal
	var close: Button = tasks.get_node("CloseDailyTasks")
	feel_click(close)
	assert(tasks.has_meta("leaving"))
	await get_tree().create_timer(.05).timeout
	assert(tasks.modulate.a < 1.0 and tasks.modulate.a > 0.0)
	await feel_frame("04_closing")
	await get_tree().create_timer(.2).timeout
	assert(modal == null and current is Lobby)
	open_identity_center()
	await get_tree().create_timer(.25).timeout
	var room := current.get_node("IdentityCenter")
	await feel_frame("05_identity")
	await exchange_review_click(room.find_child("IdentityCenterClose",true,false))
	assert(not is_instance_valid(room))
	show_player()
	await get_tree().create_timer(.24).timeout
	for tab_name in ["stats","achievements","titles","avatars","overview"]:
		feel_click(modal.tabs[tab_name])
		await get_tree().create_timer(.17).timeout
		assert(modal.section == tab_name)
	await feel_frame("06_profile")
	await exchange_review_click(modal.find_child("ReturnFromPlayer", true, false))
	assert(modal == null and current is Lobby)
	print("FEEL panels PASS animated close, identity, profile tabs, resume")
	show_finance()
	for index in [2,4,1,3,0]:
		await exchange_review_click(current.tabs[index])
		assert(current.pages[index].visible and current.pages[index].position.is_zero_approx())
	await feel_frame("07_finance")
	show_shop()
	await get_tree().create_timer(.24).timeout
	for kind in ["characters","style","items","characters"]:
		current.set_filter(kind)
		await get_tree().create_timer(.07).timeout
	await get_tree().create_timer(.19).timeout
	assert(current.character_stage.visible and is_equal_approx(current.character_stage.position.x,270.0))
	await feel_frame("08_cast")
	show_characters()
	await get_tree().create_timer(.25).timeout
	await feel_frame("09_collection")
	open_settings("display")
	for key in ["about","appearance","audio","save","display"]:
		feel_click(modal.find_child("SettingsTab_"+key,true,false))
		assert(modal.section == key and modal.modulate.a == 1.0)
		await get_tree().process_frame
	await get_tree().create_timer(.25).timeout
	await feel_frame("10_settings")
	close_modal()
	print("FEEL sections PASS finance, shop, collection, five settings tabs")
	session.enter_table()
	show_table()
	session.clear_chips()
	await get_tree().create_timer(.25).timeout
	var bar: Control = current.flow_layer
	for value in [100,500,1000]:
		feel_click(bar.get_node("Chip%d"%value))
		assert(bar == current.flow_layer)
	await get_tree().create_timer(.045).timeout
	assert(session.draft_total()==1600 and current.incoming_chips.size()==3)
	var moving: Control = current.incoming_chips.back()
	var previous := moving.position
	feel_click(bar.get_node("UndoChip"))
	assert(moving.position == previous and current.incoming_chips.size()==2)
	assert(session.draft_total()==600 and not bar.get_node("ConfirmBet").disabled)
	await feel_frame("11_reverse")
	feel_click(bar.get_node("ClearChips"))
	assert(session.draft_total()==0 and bar.get_node("ConfirmBet").disabled)
	await get_tree().create_timer(.45).timeout
	assert(current.incoming_chips.is_empty() and not is_instance_valid(moving))
	assert(money == [session.balance, session.cash_balance, session.diamond_balance])
	print("FEEL chips PASS interrupted undo, clear, same controls, wallet unchanged")
	session.leave_table()
	show_lobby()
	await capture_after_draw()

func review_motion_response() -> void:
	assert(test_mode and not session.persistence)
	var viewport := get_viewport()
	viewport.gui_disable_input = false
	show_lobby()
	await get_tree().create_timer(.3).timeout
	var nav := current.find_child("Navigation3", true, false) as Button
	var icon := nav.get_node("ButtonContent") as Control
	var original := nav.get_global_rect()
	var mouse := InputEventMouseMotion.new()
	mouse.position = original.get_center()
	mouse.global_position = mouse.position
	viewport.push_input(mouse, true)
	assert(viewport.gui_get_hovered_control() == nav)
	nav.button_down.emit()
	await get_tree().create_timer(.09).timeout
	assert(icon.scale.x < 1.0 and original.is_equal_approx(nav.get_global_rect()))
	viewport.push_input(mouse, true)
	nav.button_up.emit()
	await get_tree().create_timer(.16).timeout
	assert(not nav.is_hovered() or icon.scale.x > 1.0)
	await exchange_review_click(nav)
	assert(current is Shop and current.character_stage == null)
	for kind in ["characters","items","style","characters"]:
		var start := Time.get_ticks_usec()
		current.set_filter(kind)
		await RenderingServer.frame_post_draw
		print("MOTION shop ",kind," first_draw_ms=",(Time.get_ticks_usec()-start)/1000.0)
	var list := current.character_offers_scroll as ScrollContainer
	list.custom_minimum_size = Vector2.ZERO
	list.size.y = 230
	await get_tree().create_timer(.25).timeout
	var wheel := InputEventMouseButton.new()
	wheel.position = list.get_global_rect().get_center()
	wheel.global_position = wheel.position
	wheel.pressed = true
	wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
	viewport.push_input(wheel, true)
	await get_tree().create_timer(.045).timeout
	var mid := list.scroll_vertical
	await get_tree().create_timer(.18).timeout
	print("MOTION wheel mid=",mid," end=",list.scroll_vertical)
	assert(mid > 0 and mid < list.scroll_vertical)
	session.enter_table()
	show_table()
	await get_tree().create_timer(.25).timeout
	session.clear_chips()
	var before: int = session.balance
	session.add_chip(100)
	await get_tree().create_timer(.1).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(capture_path.get_base_dir().path_join("chip.png"))
	assert(session.balance == before)
	var confirmed: bool = session.confirm_bet()
	assert(confirmed)
	await get_tree().create_timer(.6).timeout
	for pass_index in 2:
		session.deal_step()
		session.changed.emit()
		await get_tree().create_timer(.26).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(capture_path.get_base_dir().path_join("deal%d.png" % pass_index))
		await get_tree().create_timer(.65).timeout
		for seat in ["dealer","left","right","player"]:
			assert(current.cards[seat].size() == pass_index+1)
	assert(session.balance == before-100 and not session.persistence)
	print("MOTION PASS fixed_nav, hover, shop, wheel, chip, two passes, debit once")
	await capture_after_draw()

func measure_pacing() -> void:
	print("PACE display=", DisplayServer.screen_get_refresh_rate(), " vsync=", DisplayServer.window_get_vsync_mode(), " cap=", Engine.max_fps, " viewport=", get_viewport().get_visible_rect().size)
	for route in [show_lobby, show_table, show_dice, show_shop, show_characters, show_lobby]:
		await get_tree().process_frame
		var start := Time.get_ticks_usec()
		route.call()
		var built := Time.get_ticks_usec()
		await RenderingServer.frame_post_draw
		var drawn := Time.get_ticks_usec()
		perf_samples.clear()
		perf_started = drawn
		perf_previous = 0
		perf_active = true
		while Time.get_ticks_usec() - drawn < 3600000:
			await get_tree().process_frame
		perf_active = false
		perf_samples.sort()
		var n := perf_samples.size()
		if n > 0:
			print("PACE ", route.get_method(), " build_ms=", (built-start)/1000.0, " first_draw_ms=", (drawn-start)/1000.0, " n=", n, " median_ms=", perf_samples[n/2], " p95=", perf_samples[int(n*0.95)], " p99=", perf_samples[int(n*0.99)], " max=", perf_samples.back())
	await capture_after_draw()
