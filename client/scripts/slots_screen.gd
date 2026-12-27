extends "res://scripts/screen_base.gd"

signal return_requested
signal settings_requested
signal notice_requested(message: String)
const Model = preload("res://scripts/slots_session.gd")
const ORDER := [0,4,1,5,2,6,3,7]
const FAST_TURNS := [6,8,10]
const EXTRA_CRUISE_MIN := 2.0
const EXTRA_CRUISE_MAX := 4.0
const BASE_STOP_TIMES := Vector3(4.25,5.45,7.45)
const FINAL_NUDGE_PERCENT := 35
var motion_rng := RandomNumberGenerator.new()
var session: Node
var model: Node
var reels: Control
var positions := Vector3(0,3,5)
var starts := Vector3.ZERO
var destinations := Vector3.ZERO
var durations := BASE_STOP_TIMES
var stopped := [false,false,false]
var elapsed := 0.0
var spinning := false
var suspense := false
var suspense_started := false
var tease_held := false
var final_nudge_started := false
var extra_nudge := false
var review_nudge_override := -1
var last_ticks := Vector3.ZERO
var time_since_result := 10.0
var sheen_time := 0.0
var message: Label
var funds: Label
var stake: Label
var start_button: Button
var back_button: Button
var minus_button: Button
var plus_button: Button
var paytable: Control
var result_label: Label
var result_back: Panel
var line_fx: Node2D

func _ready() -> void:
	motion_rng.randomize()
	stage = Control.new()
	stage.name = "SlotsSafeComposition"
	stage.size = BASE
	add_child(stage)
	var shell := TextureRect.new()
	shell.texture = preload("res://assets/slots/machine_shell.png")
	var housing_light := ShaderMaterial.new()
	housing_light.shader = preload("res://assets/slots/housing_light.gdshader")
	shell.material = housing_light
	shell.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	var environment := preload("res://scripts/identity_room.gd").new()
	environment.configure(session, null, housing_light)
	place(environment, "IdentityEnvironment", Rect2(0, 0, 1, 1))
	place(shell,"MachineHousing",Rect2(0,0,1,1))
	reels = preload("res://scripts/slots_reels_3d.gd").new()
	place(reels,"PhysicalReels3D",Rect2(0.167,0.168,0.666,0.480))
	label("老虎机",Rect2(0.424,0.083,0.152,0.054),41,Color("f4d58e"))
	back_button = preload("res://scripts/game_header.gd").build(self,true,false)
	message = label("祝你好运",Rect2(0.323,0.665,0.354,0.056),28,Color("ffe3a2"))
	message.name = "SlotResultMessage"
	var tiers = preload("res://scripts/table_tiers.gd")
	var tier: int = maxi(0, model.table_tier)
	var room := label("%s桌  ·  底倍 ×%s" % [tiers.NAMES[tier], tiers.factor("slots", tier)],
		Rect2(0.344, 0.870, 0.248, 0.028), 21, Color("ffe3a4"))
	room.name = "TableTierWatermark"
	room.add_theme_color_override("font_outline_color", Color("10231a"))
	room.add_theme_constant_override("outline_size", 5)
	build_console()
	line_fx = Node2D.new()
	line_fx.draw.connect(draw_effects)
	stage.add_child(line_fx)
	var footer := label("两个相同返还本金  ·  三个相同赢取奖励",Rect2(0.26,0.925,0.48,0.030),20,Color("ffe4ac"))
	footer.add_theme_color_override("font_outline_color",Color("211407"))
	footer.add_theme_constant_override("outline_size",5)
	if model.table_tier>=2:
		footer.position.x -= 320.0
		footer.add_theme_font_size_override("font_size", 17)
		var ladder: Array=model.bets()
		for i in 3:
			var amount: int=ladder[[0,2,4][i]]
			var hot:=hit_area("SlotQuickChip"+str(amount),Rect2(0.51+0.105*i,0.924,0.10,0.046),model.choose_bet.bind(amount))
			button_content(hot,comma(amount),preload("res://scripts/table_tiers.gd").chip_texture(amount,model.table_tier),18,34,false,false)
	resized.connect(fit_safe_area)
	fit_safe_area()
	model.changed.connect(refresh)
	session.changed.connect(refresh)
	model.settled.connect(show_result)
	refresh()
	if not session.slots_last.is_empty():
		set_symbols(session.slots_last.symbols)
	if model.spinning:
		animate_spin()

func machine_button(value: String, area: Rect2, callback: Callable, node_name: String, primary: bool = false) -> Button:
	var button := small_button(value,area,callback)
	button.name = node_name
	button.set_meta("hover_scale",1.012)
	if primary: button.set_meta("press_scale", .945)
	button.add_theme_font_size_override("font_size",26 if primary else 20)
	button.add_theme_color_override("font_color",Color("ffe5ac"))
	button.add_theme_color_override("font_disabled_color",Color("a49479"))
	var texture: Texture2D = preload("res://assets/ui/club_enamel_action.svg") if primary else preload("res://assets/slots/button_jade.svg")
	if node_name in ["SlotBetMinus","SlotBetPlus"]:
		texture = preload("res://assets/slots/button_gold.svg")
	for state in ["normal","hover","pressed","focus","disabled"]:
		var skin := StyleBoxTexture.new()
		skin.texture = texture
		for side in [SIDE_LEFT,SIDE_TOP,SIDE_RIGHT,SIDE_BOTTOM]:
			skin.set_texture_margin(side,23 if primary else 18)
		skin.content_margin_top = 7
		skin.content_margin_bottom = 7
		skin.content_margin_left = 20
		skin.content_margin_right = 20
		skin.modulate_color = Color(1.14,1.10,1.03) if state in ["hover","focus"] else (Color(0.55,0.54,0.53) if state == "disabled" else (Color(0.80,0.80,0.80) if state == "pressed" else Color.WHITE))
		button.add_theme_stylebox_override(state,skin)
	if node_name in ["SlotBetMinus","SlotBetPlus"]:
		button.add_theme_color_override("font_color",Color("37210d"))
		button_content(button, "", load("res://assets/ui/control_minus.svg" if node_name == "SlotBetMinus" else "res://assets/ui/control_plus.svg"), 20, 22, false, false)
		button.tooltip_text = "减少下注" if node_name == "SlotBetMinus" else "增加下注"
		button.accessibility_name = button.tooltip_text
	if node_name == "BackToLobby":
		button_content(button, "返回大厅", preload("res://assets/ui/header_home.svg"), 20, 24)
	if node_name == "SlotStart":
		button_content(button, "开始", preload("res://assets/ui/control_play.svg"), 26, 32)
	if node_name == "OpenSettings":
		button_content(button, "设置", preload("res://assets/ui/header_settings.svg"), 20, 24)
	return button

func build_console() -> void:
	var balance_frame := panel(Rect2(0.105,0.770,0.234,0.114),13,Color("102535"))
	var glass_skin := StyleBoxTexture.new()
	glass_skin.texture = preload("res://assets/slots/balance_glass.svg")
	for side in [SIDE_LEFT,SIDE_TOP,SIDE_RIGHT,SIDE_BOTTOM]:
		glass_skin.set_texture_margin(side,26)
	balance_frame.add_theme_stylebox_override("panel",glass_skin)
	currency_icon("chips","SlotBalanceChip",Rect2(0.122,0.797,0.046,0.066))
	label("可用筹码",Rect2(0.168,0.787,0.155,0.030),19,Color("b9dbed"))
	funds = label("",Rect2(0.166,0.812,0.158,0.059),34,Color("e3f5ff"))
	funds.name = "SlotsBalance"
	funds.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	hit_area("SlotsChipExchange", Rect2(0.105, 0.770, 0.234, 0.114), currency_exchange_requested.emit.bind("chips")).tooltip_text = "现金换筹码"
	label("单次下注",Rect2(0.383,0.779,0.177,0.022),20)
	minus_button = machine_button("−",Rect2(0.370,0.807,0.044,0.062),func(): model.adjust(-1),"SlotBetMinus")
	plus_button = machine_button("＋",Rect2(0.522,0.807,0.044,0.062),func(): model.adjust(1),"SlotBetPlus")
	var glass := panel(Rect2(0.421,0.807,0.094,0.062),8,Color("e8d5a5"))
	glass.name = "SlotBetGlass"
	var bet_skin := StyleBoxTexture.new()
	bet_skin.texture = preload("res://assets/slots/bet_glass.svg")
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		bet_skin.set_texture_margin(side, 16)
	glass.add_theme_stylebox_override("panel", bet_skin)
	stake = label("100",Rect2(0.421,0.807,0.094,0.062),30,Color("2b1d0c"))
	stake.name = "SlotBetValue"
	machine_button("赔率表",Rect2(0.597,0.804,0.090,0.065),open_paytable,"SlotPaytable")
	start_button = machine_button("开始",Rect2(0.725,0.775,0.190,0.109),spin,"SlotStart",true)
	result_back = panel(Rect2(0.397,0.744,0.206,0.029),5)
	var result_box := StyleBoxFlat.new()
	result_box.bg_color = Color(0.025,0.045,0.03,0.93)
	result_box.border_color = Color(0.55,0.43,0.22,0.6)
	result_box.set_border_width_all(1)
	result_box.set_corner_radius_all(5)
	result_back.add_theme_stylebox_override("panel",result_box)
	result_back.visible = false
	result_label = label("",Rect2(0.36,0.744,0.34,0.027),19,Color("ffe6a6"))
	result_label.add_theme_color_override("font_outline_color",Color("152016"))
	result_label.add_theme_constant_override("outline_size",5)
	result_label.name = "SlotNetResult"

func refresh() -> void:
	funds.text = comma(int(session.balance))
	var target: int = model.next_pity_target()
	funds.tooltip_text = "可用筹码 %s\n本桌保底累计 %s / %s" % [comma(int(session.balance)), comma(model.pity_stake()), comma(target)]
	find_child("SlotsChipExchange", true, false).tooltip_text = funds.tooltip_text + "\n点击快捷兑换"
	stake.text = comma(int(model.bet))
	var pending: bool = not session.slots_pending.is_empty()
	minus_button.disabled = model.spinning or pending or model.bet == model.bets()[0]
	plus_button.disabled = model.spinning or pending or model.bet == model.bets()[-1]
	back_button.disabled = model.spinning
	start_button.disabled = model.spinning or (not pending and session.balance < model.bet)
	set_button_caption(start_button, "转动中" if model.spinning else ("重试结算" if pending else "开始"))
	if pending and not model.spinning:
		start_button.tooltip_text = "重试保存已完成的转动，无需再次下注"
	elif session.balance < model.bet and not model.spinning:
		start_button.tooltip_text = "可用筹码不足，请降低下注"
	else:
		start_button.tooltip_text = "空格键开始" if not model.spinning else "等待本次滚轴停稳"

func spin(forced: Array = []) -> void:
	if paytable != null or model.spinning:
		return
	if not spinning and not session.slots_pending.is_empty():
		model.finish()
		return
	if not model.begin(forced):
		notice_requested.emit(model.begin_error if not model.begin_error.is_empty() else "可用筹码不足，当前仅有 %s 筹码" % comma(int(session.balance)))
		return
	Motion.sound(self,"slot_start")
	animate_spin()

func animate_spin() -> void:
	spinning = true
	elapsed = 0.0
	stopped = [false,false,false]
	suspense_started = false
	tease_held = false
	final_nudge_started = false
	var symbols: Array = session.slots_pending.symbols
	suspense = symbols[0] == symbols[1]
	extra_nudge = nudge_for_roll(motion_rng.randi_range(0,99))
	if not session.persistence and review_nudge_override >= 0:
		extra_nudge = review_nudge_override == 1
	print("SLOT_ENDING extra_nudge=",extra_nudge," chance_percent=",FINAL_NUDGE_PERCENT)
	durations = Vector3(4.25,5.45,8.15 if suspense else 7.45)
	starts = positions
	# Presentation randomness is separate from the outcome RNG.
	var extra_cruise := motion_rng.randf_range(EXTRA_CRUISE_MIN,EXTRA_CRUISE_MAX)
	for i in 3:
		var target_index: int = ORDER.find(int(symbols[i]))
		var plan := spin_plan(starts[i],float(target_index),i,suspense,extra_cruise,extra_nudge)
		destinations[i] = plan.x
		durations[i] = plan.y
	reels.prepare_tease(int(symbols[0]) if suspense and extra_nudge else -1,starts.z,destinations.z)
	last_ticks = positions.floor()
	message.text = "好运转动中"
	result_label.text = ""
	result_back.visible = false
	refresh()

static func nudge_for_roll(roll: int) -> bool:
	return roll < FINAL_NUDGE_PERCENT

static func spin_plan(start: float, target: float, reel: int, has_suspense: bool, extra_cruise: float = 3.0, with_nudge: bool = true) -> Vector2:
	var base_duration := 8.15 if reel == 2 and has_suspense else BASE_STOP_TIMES[reel]
	var base_distance := 8.0*float(FAST_TURNS[reel])+fposmod(target-start,8.0)
	if reel == 2 and not with_nudge:
		base_duration -= 0.8
		base_distance += 16.0
	var cruise_speed := (travel_at(0.5,base_duration,base_distance,reel,has_suspense,with_nudge)-travel_at(0.4,base_duration,base_distance,reel,has_suspense,with_nudge))/0.1
	var min_turns := int(ceil(EXTRA_CRUISE_MIN*cruise_speed/8.0))
	var max_turns := int(floor(EXTRA_CRUISE_MAX*cruise_speed/8.0))
	var extra_turns := clampi(int(round(clampf(extra_cruise,EXTRA_CRUISE_MIN,EXTRA_CRUISE_MAX)*cruise_speed/8.0)),min_turns,max_turns)
	var added_distance := 8.0*float(extra_turns)
	# Whole extra turns preserve the target face; distance/speed extends ONLY
	# the constant-speed section, preserving acceleration and the entire ending.
	return Vector2(start+base_distance+added_distance,base_duration+added_distance/cruise_speed)

static func travel_at(time: float, duration: float, distance: float, reel: int, has_suspense: bool, with_nudge: bool = true) -> float:
	if time >= duration:
		return distance
	if reel == 2:
		if not with_nudge:
			return travel_at(time,duration,distance,1,has_suspense)
		var hold_at := duration-1.65
		var nudge_at := duration-1.05
		if time < hold_at:
			return travel_at(time,hold_at,distance-1.0,1,has_suspense)
		if time < nudge_at:
			return distance-1.0
		var p := clampf((time-nudge_at)/1.05,0.0,1.0)
		return distance-1.0+p*p*p*(10.0+p*(-15.0+6.0*p))
	var ramp := 0.12
	var tail: float = [1.85,2.55,5.3 if has_suspense else 3.6][reel]
	var tail_distance: float = [1.8,2.4,3.4 if has_suspense else 2.8][reel]
	var transition := 1.6
	var final_brake := 0.95 if reel == 2 else 0.55
	var early := duration-tail
	var crawl := tail_distance/(tail-final_brake*0.5)
	var fast := (distance-tail_distance-crawl*transition*0.5)/(early-ramp*0.5-transition*0.5)
	var t := maxf(time,0.0)
	if t < ramp:
		return fast*t*t/(2.0*ramp)
	if t < early-transition:
		return fast*(t-ramp*0.5)
	if t < early:
		var u := t-(early-transition)
		return fast*(early-transition-ramp*0.5)+brake_travel(u,transition,fast,crawl)
	var u := t-early
	var tail_travel := 0.0
	if u < tail-final_brake:
		tail_travel = crawl*u
	else:
		var brake_time := u-(tail-final_brake)
		tail_travel = crawl*(tail-final_brake+brake_time-brake_time*brake_time/(2.0*final_brake))
	var tail_start := distance-tail_distance
	# A smooth periodic dwell at each symbol centre creates mechanical clicks,
	# without dropping frames, reversing the rotor, or snapping its position.
	var start_warp := tail_start-0.55*sin(TAU*tail_start)/TAU
	var end_warp := distance-0.55*sin(TAU*distance)/TAU
	var position := tail_start+tail_travel
	var warped := (position-0.55*sin(TAU*position)/TAU-start_warp)/(end_warp-start_warp)*tail_distance
	return tail_start+lerpf(tail_travel,warped,smoothstep(0.0,0.30,u))

static func brake_travel(time: float, duration: float, fast: float, crawl: float) -> float:
	var segment := duration/3.0
	var speeds := [fast,lerpf(fast,crawl,0.35),lerpf(fast,crawl,0.65),crawl]
	var covered := 0.0
	for i in 3:
		var u := clampf(time-float(i)*segment,0.0,segment)
		covered += float(speeds[i])*u+(float(speeds[i+1])-float(speeds[i]))*u*u/(2.0*segment)
	return covered

static func landing_offset(time: float) -> float:
	if time<=0.0 or time>=0.28:
		return 0.0
	return 0.075*smoothstep(0.0,0.06,time)*sin(time*32.0)*exp(-time*15.0)*(1.0-smoothstep(0.20,0.28,time))

func _process(delta: float) -> void:
	if reels == null:
		return
	sheen_time += delta
	var glow := 0.0
	var suspense_glow := 0.0
	if spinning:
		elapsed += delta
		if extra_nudge and elapsed >= durations.z-1.65 and not tease_held:
			tease_held = true
			message.text = ""
			set_button_caption(start_button, "…")
			Motion.sound(self,"slot_creep")
			print("TEASE_HOLD time=",snappedf(elapsed,0.01)," phase=",destinations.z-1.0," settled=false")
		if extra_nudge and elapsed >= durations.z-1.05 and not final_nudge_started:
			final_nudge_started = true
			set_button_caption(start_button, "转动中")
			Motion.sound(self,"slot_creep")
			print("TEASE_NUDGE time=",snappedf(elapsed,0.01)," extra_symbols=1")
		for i in 3:
			var duration: float = durations[i]
			var distance: float = destinations[i] - starts[i]
			var t := minf(elapsed,duration)
			positions[i] = starts[i]+travel_at(t,duration,distance,i,suspense,extra_nudge)
			if t < duration and int(floor(positions[i])) != int(last_ticks[i]):
				var slow_click := (i<2 and elapsed>=duration-(1.85 if i == 0 else 2.55)) or (i == 2 and elapsed>=durations.y)
				Motion.sound(self,"slot_creep" if slow_click else "slot_tick")
				last_ticks[i] = floor(positions[i])
			if elapsed >= duration:
				var landed: float = elapsed-duration
				positions[i] = destinations[i]+(landing_offset(landed) if i<2 or extra_nudge else 0.0)
				if not stopped[i]:
					stopped[i] = true
					Motion.sound(self,"slot_stop")
					Motion.sound(self,"slot_latch")
					if i == 2:
						message.text = "落轴结算中"
					print("SLOT_STOP reel=",i," time=",snappedf(elapsed,0.01)," symbol=",Model.NAMES[int(session.slots_pending.symbols[i])])
		if elapsed >= durations.y and not suspense_started:
			suspense_started = true
			message.text = "最后一轴……"
			if suspense:
				Motion.sound(self,"slot_suspense")
		suspense_glow = 0.22+0.18*sin(elapsed*3.0) if suspense_started else 0.0
		if elapsed > durations.z+0.30:
			positions = destinations.posmod(8.0)
			spinning = false
			model.finish()
	else:
		time_since_result += delta
		var won: bool = not session.slots_last.is_empty() and int(session.slots_last.multiplier)>1
		glow = maxf(0.0,1.0-time_since_result/2.8)*(0.6+0.4*sin(time_since_result*9.0)) if won else 0.0
	reels.set_motion(positions,glow,suspense_glow)
	line_fx.queue_redraw()

func show_result(result: Dictionary) -> void:
	time_since_result = 0.0
	var multiplier := int(result.multiplier)
	if multiplier == 0:
		message.text = "本次未中奖"
		Motion.sound(self,"slot_miss")
	elif multiplier == 1:
		message.text = "两个相同 · 返还本金 %s" % comma(int(result.returned))
		Motion.sound(self,"payout")
	else:
		var title := "皇冠大奖" if multiplier == 300 else ("超级大奖" if multiplier == 150 else ("大获全胜" if multiplier >= 50 else "恭喜中奖"))
		if result.has("visit_milestone"):
			title = "第 %d 档保底三连" % int(result.visit_milestone)
		message.text = "%s  ×%s  ·  %s" % [title,payout_factor(multiplier,int(result.get("tier",-1))),comma(int(result.returned))]
		Motion.sound(self,"slot_win")
		Motion.sound(self,"payout")
	result_label.text = "本局净赢 +%s" % comma(int(result.net)) if int(result.net)>0 else ("本局收支持平" if int(result.net)==0 else "本局下注 %s" % comma(int(result.stake)))
	result_back.visible = true
	refresh()
	print("SLOT_RESULT symbols=",result.symbols," stake=",result.stake," returned=",result.returned," balance=",session.balance)

func set_symbols(symbols: Array) -> void:
	for i in 3:
		positions[i] = float(ORDER.find(int(symbols[i])))

func draw_effects() -> void:
	var active_line := spinning or time_since_result < 2.8
	var color := Color("efb35e") if active_line else Color("8f744b")
	color.a = 0.9 if active_line else 0.8
	for x in [0.176,0.824]:
		var center := Vector2(x,0.408)*BASE
		line_fx.draw_colored_polygon(PackedVector2Array([center+Vector2(0,-8),center+Vector2(8,0),center+Vector2(0,8),center+Vector2(-8,0)]),color)
	# Premium symbols glint only after their respective rotor has stopped.
	for column in 3:
		if spinning and (not stopped[column] or elapsed - durations[column] < 0.20):
			continue
		var symbol: int = ORDER[posmod(roundi(positions[column]), ORDER.size())]
		if symbol < 5:
			continue
		var center := Vector2(0.282 + column * 0.219, 0.407) * BASE
		for detail in symbol - 4:
			var offsets := [Vector2(41, -42), Vector2(-48, 3), Vector2(0, 50)]
			var pulse := pow(maxf(0.0, sin(sheen_time * 2.1 + column * 0.85 + detail * 1.6)), 7.0)
			var color_glint := Color(0.73, 0.93, 1.0, pulse * 0.80) if symbol == 6 else Color(1.0, 0.91, 0.65, pulse * 0.84)
			var point: Vector2 = center + offsets[detail]
			var radius := (4.0 + float(symbol - 5)) * pulse
			line_fx.draw_line(point - Vector2(radius, 0), point + Vector2(radius, 0), color_glint, 1.3, true)
			line_fx.draw_line(point - Vector2(0, radius), point + Vector2(0, radius), color_glint, 1.3, true)
			line_fx.draw_circle(point, radius * 0.27, color_glint)
	var multiplier := int(session.slots_last.get("multiplier", 0))
	if not spinning and time_since_result < 2.8 and multiplier > 1:
		var fade := 1.0 - time_since_result / 2.8
		var count := 5 if multiplier >= 300 else (3 if multiplier >= 80 else 2)
		for column in 3:
			var center := Vector2(0.282 + column * 0.219, 0.407) * BASE
			for detail in count:
				var angle := TAU * float(detail) / count + time_since_result * 0.33 + column
				var radius := 0.85 + time_since_result * 0.10
				var point := center + Vector2(cos(angle) * 113.0, sin(angle) * 80.0) * radius
				var pulse := 0.45 + 0.55 * absf(sin(angle * 3.0 + time_since_result * 4.0))
				line_fx.draw_circle(point, 2.5 * pulse, Color(1.0, 0.77, 0.30, fade * pulse))

func payout_factor(base: int,tier: int = -2) -> String:
	var p:=preload("res://scripts/table_tiers.gd").percent("slots",model.table_tier if tier==-2 else tier)
	return str(base) if p==100 else "%.2f"%(1.0+float((base-1)*p)/100.0)

func open_paytable() -> void:
	if paytable != null:
		return
	paytable = Control.new()
	place(paytable,"SlotPaytableOverlay",Rect2(0,0,1,1))
	paytable.mouse_filter = Control.MOUSE_FILTER_STOP
	paytable.z_index = 100
	Motion.open_panel(paytable)
	var shade := ColorRect.new()
	shade.color = Color(0,0,0,0.74)
	place(shade,"PaytableShade",Rect2(0,0,1,1),paytable)
	var frame := panel(Rect2(0.22,0.12,0.56,0.76),22,Color("102a22"))
	frame.reparent(paytable,false)
	var heading := label("奖励与赔率",Rect2(0.3,0.145,0.4,0.06),33)
	heading.reparent(paytable,false)
	for i in 8:
		var column: int = i%2
		var row: int = i/2
		var atlas := AtlasTexture.new()
		atlas.atlas = preload("res://assets/slots/symbols_atlas.png")
		atlas.region = Rect2(Vector2(i%4,i/4)*atlas.atlas.get_size()/Vector2(4,2),atlas.atlas.get_size()/Vector2(4,2))
		var art := TextureRect.new()
		art.texture = atlas
		art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		place(art,"PaytableSymbol"+str(i),Rect2(0.26+column*0.25,0.235+row*0.115,0.06,0.085),paytable)
		var item := label("%s  ×%s" % [Model.NAMES[i],payout_factor(int(Model.MULTIPLIERS[i]))],Rect2(0.32+column*0.25,0.25+row*0.115,0.16,0.055),24)
		item.reparent(paytable,false)
	var hint := label("中央单线 · 两个相同 ×1 · 三个不同 ×0\n倍率含本金，按最高档结算，不叠加",Rect2(0.29,0.713,0.42,0.075),20)
	hint.reparent(paytable,false)
	var close := machine_button("返回",Rect2(0.443,0.800,0.114,0.05),func(): Motion.dismiss(paytable, close_paytable),"CloseSlotPaytable")
	close.reparent(paytable,false)
	Motion.enter(paytable)

func close_paytable() -> void:
	if paytable != null:
		paytable.queue_free()
		paytable = null

func _unhandled_key_input(event: InputEvent) -> void:
	if get_parent().modal != null:
		return
	if event is InputEventKey and event.echo:
		return
	if event.is_action_pressed("ui_accept") and not model.spinning:
		spin()
		get_viewport().set_input_as_handled()

static func comma(value: int) -> String:
	return preload("res://scripts/amount_format.gd").number(value)
