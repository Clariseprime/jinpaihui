extends CanvasLayer

# 测量游戏服务器的完整请求耗时，包含 TLS 和服务处理，不代表无线信号强度。
class Bars extends Control:
	var level := -1
	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_preset(Control.PRESET_CENTER_TOP)
		offset_left = -21
		offset_right = 21
		offset_top = 6
		offset_bottom = 32
	func _draw() -> void:
		var box := StyleBoxFlat.new()
		box.bg_color = Color("17101cd9")
		box.set_corner_radius_all(10)
		draw_style_box(box, Rect2(0,0,42,26))
		for i in 4:
			var h := 5 + i * 4
			var ink := Color("786b66")
			if i < level:
				ink = Color("69e6ae") if level >= 3 else Color("ffc467")
			draw_line(Vector2(10+i*7,20),Vector2(10+i*7,20-h),ink,4,true)
		if level == 0:
			draw_line(Vector2(7,21),Vector2(35,5),Color("ff6868"),3,true)

var bars := Bars.new()
var curtain := ColorRect.new()
var notice := Label.new()
var next_check := 0
var offline := false
var probing := false
var latency := -1
var client
var frozen := false

func _ready() -> void:
	client = get_parent()
	layer = 114
	curtain.color = Color("100b16d9")
	add_child(curtain)
	curtain.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	curtain.add_child(notice)
	notice.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	notice.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	notice.add_theme_font_override("font",preload("res://assets/club_ui_font.tres"))
	notice.add_theme_font_size_override("font_size",26)
	notice.add_theme_color_override("font_color",Color("ffe0aa"))
	add_child(bars)
	refresh()

func sample(code:int,ms:int) -> void:
	var failed := code == 0 or code >= 500
	if failed and not offline and client.state.token != "":
		client.verified = false
		client.due = Time.get_ticks_msec()+1500
	offline = failed
	next_check = Time.get_ticks_msec() + (4000 if failed else 12000)
	latency = ms if latency < 0 or failed else roundi(ms*0.55 + latency*0.45)
	bars.level = 0 if failed else (4 if latency < 220 else (3 if latency < 500 else (2 if latency < 1000 else 1)))
	bars.queue_redraw()
	refresh()

func refresh() -> void:
	var locked:bool = offline or (not client.verified and not client.waiting_for_lobby) or client.state.token == "" or client.draining
	if locked != frozen:
		frozen = locked
		get_tree().paused = locked
	curtain.visible = locked
	if locked:
		notice.text = "网络中断  ·  对局已暂停\n\n正在重连，请勿关闭游戏" if offline else ("正在同步云档，请稍候…" if client.draining else client.status)

func _process(_delta:float) -> void:
	if OS.has_feature("android") and is_instance_valid(client.app):
		bars.position.y = 6 + maxf(0,client.app.offset_top)
	refresh()
	if not probing and Time.get_ticks_msec() >= next_check and not client.checking and not client.busy and not client.claiming:
		probing = true
		next_check = Time.get_ticks_msec()+12000
		await client.get_config()
		probing = false
