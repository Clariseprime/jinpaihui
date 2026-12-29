extends Node

signal blackjack_caption(text: String, duration: float)

const BLACKJACK_LINES := {
	"welcome": "晚上好。请坐。",
	"welcome_back": "回来了？请坐。",
	"bet": "各位，请下注。",
	"deal": "下注结束。现在发牌。",
	"turn": "到您了。",
	"hit": "再一张。",
	"stand": "好，停牌。",
	"double": "加倍确认。",
	"twenty_one": "二十一点。漂亮。",
	"bust": "爆牌。",
	"next": "准备好了，就开下一手。",
	"farewell": "慢走，位子给您留着。",
}


# Foley leads the mix; brief, quiet mallet accents communicate turn and result.
const PROFILES := {
	"dice_lift": {"files": ["dice-grab-1"], "db": -8.0, "cooldown": 150},
	"dice_shake": {"files": ["dice-shake-1", "dice-shake-2", "dice-shake-3"], "db": -5.0, "cooldown": 240},
	"dice_land": {"files": ["dice-throw-1"], "db": -3.0, "cooldown": 200},
	"slot_start": {"files": ["card-fan-1"], "db": -9.0, "cooldown": 120},
	"slot_tick": {"files": ["chip-lay-1","chip-lay-2","chip-lay-3"], "db": -24.0, "cooldown": 55},
	"slot_creep": {"files": ["chip-lay-1","chip-lay-2"], "db": -17.0, "cooldown": 180},
	"slot_stop": {"files": ["card-place-3"], "db": -5.0, "cooldown": 150},
	"slot_latch": {"files": ["bj_impact_v3"], "extension": "wav", "db": -18.0, "cooldown": 150},
	"slot_suspense": {"files": ["bj_charge_v3"], "extension": "wav", "db": -17.0, "cooldown": 150},
	"slot_win": {"files": ["win"], "extension": "wav", "db": -6.0, "cooldown": 150},
	"slot_miss": {"files": ["card-shove-1"], "db": -19.0, "cooldown": 150},
	"back_home": {"files": ["card-place-1"], "db": -8.0, "cooldown": 150},
	"double_voice": {"files": ["voice/double"], "db": -5.0, "cooldown": 150, "extension": "mp3"},
	"super_double_voice": {"files": ["voice/super_double"], "db": -5.0, "cooldown": 150, "extension": "mp3"},
	"bj_land": {"files": ["card-place-3"], "db": -6.0, "cooldown": 600},
	"bj_impact": {"files": ["bj_impact_v3"], "db": -10.0, "cooldown": 600, "extension": "wav"},
	"bj_charge": {"files": ["bj_charge_v3"], "db": -13.0, "cooldown": 600, "extension": "wav"},
	"bj_rise": {"files": ["bj_rise_v3"], "db": -12.0, "cooldown": 600, "extension": "wav"},
	"bj_rise_soft": {"files": ["bj_rise_v3"], "db": -19.0, "cooldown": 600, "extension": "wav"},
	"bj_orbit": {"files": ["bj_orbit_v3"], "db": -12.0, "cooldown": 600, "extension": "wav"},
	"bj_orbit_soft": {"files": ["bj_orbit_v3"], "db": -19.0, "cooldown": 600, "extension": "wav"},
	"bj_seal": {"files": ["bj_seal_v3"], "db": -11.0, "cooldown": 600, "extension": "wav"},
	"bj_stream": {"files": ["bj_stream_v3"], "db": -13.0, "cooldown": 600, "extension": "wav"},
	"bj_balance": {"files": ["bj_balance_v3"], "db": -15.0, "cooldown": 600, "extension": "wav"},
	"bj_npc": {"files": ["bj_npc_v3"], "db": -18.0, "cooldown": 100, "extension": "wav"},
	"ui": {"files": ["chip-lay-1", "chip-lay-2"], "db": -19.0, "cooldown": 70},
	"deal": {"files": ["card-slide-1", "card-slide-2", "card-slide-3", "card-slide-4"], "db": -8.0, "cooldown": 35},
	"land": {"files": ["card-place-1", "card-place-2", "card-place-3"], "db": -11.0, "cooldown": 35},
	"flip": {"files": ["card-fan-1", "card-slide-2"], "db": -9.0, "cooldown": 65},
	"collect": {"files": ["card-shove-1", "card-slide-4"], "db": -15.0, "cooldown": 65},
	"shuffle": {"files": ["card-fan-1"], "db": -10.0, "cooldown": 300},
	"chip_pick": {"files": ["chips-handle-1", "chips-handle-2"], "db": -8.0, "cooldown": 50},
	"chip_place": {"files": ["chip-lay-1", "chip-lay-2", "chip-lay-3"], "db": -6.0, "cooldown": 50},
	"payout": {"files": ["chips-stack-1", "chips-stack-2", "chips-stack-3"], "db": -6.0, "cooldown": 150},
	"stand": {"files": ["card-place-2"], "db": -13.0, "cooldown": 150},
	"unavailable": {"files": ["card-place-1"], "db": -17.0, "cooldown": 180},
	"turn": {"files": ["turn"], "db": -11.0, "cooldown": 400},
	"win": {"files": ["win"], "db": -6.0, "cooldown": 600},
	"lose": {"files": ["lose"], "db": -10.0, "cooldown": 600},
	"draw": {"files": ["draw"], "db": -10.0, "cooldown": 600}
}
var muted := false
var active := false
var voices: Array[AudioStreamPlayer] = []
var samples := {}
var last_played := {}
var last_choice := {}
var random := RandomNumberGenerator.new()
var announcer: AudioStreamPlayer
var speech_queue: Array[Dictionary] = []
var playable_files: Dictionary = {}
var duck_db := 0.0
var music_players: Array[AudioStreamPlayer] = []
var music_fade: Tween
var music_index := 0
var music_mode := ""
var music_tier := ""
var music_track := ""
var music_cache := {}
const DDZ_PACK := "res://assets/audio/doudizhu/score_pack/"
const DDZ_MUSIC := {
	"normal":"normal.mp3", "normal_low":"normal_low.mp3", "welcome":"welcome.mp3",
	"tense":"tense.mp3", "loss":"loss.mp3", "win_01":"win_01.mp3",
	"win_02":"win_02.mp3", "top_win":"top_win.mp3", "spring":"spring.mp3",
	"pattern":"pattern.mp3"
}

func _ready() -> void:
	add_to_group("casino_audio")
	random.randomize()
	announcer = AudioStreamPlayer.new()
	add_child(announcer)
	announcer.finished.connect(play_next_announcement)
	for i in 2:
		var music := AudioStreamPlayer.new()
		music.name = "DoudizhuMusic"+str(i)
		music.volume_db = -80.0
		add_child(music)
		music_players.append(music)
	for i in 8:
		var voice := AudioStreamPlayer.new()
		add_child(voice)
		voices.append(voice)
	for kind in PROFILES:
		var profile: Dictionary = PROFILES[kind]
		var available: Array = []
		for file in profile.files:
			if not samples.has(file):
				var extension: String = profile.get("extension", "wav" if file in ["turn", "win", "lose", "draw"] else "ogg")
				var path := "res://assets/audio/" + str(file) + "." + extension
				if str(file).begins_with("voice/"):
					path = ""
					for suffix in ["wav","ogg","mp3"]:
						var candidate := "res://assets/audio/" + str(file) + "." + str(suffix)
						if ResourceLoader.exists(candidate):
							path = candidate
							break
					if path == "":
						continue
				var sample := load(path) as AudioStream if ResourceLoader.exists(path) else null
				if sample == null:
					continue
				samples[file] = sample
			available.append(file)
		playable_files[kind] = available

func set_enabled(table_active: bool, is_muted: bool) -> void:
	var was_muted := muted
	var was_active := active
	active = table_active
	muted = is_muted
	if muted or not active:
		speech_queue.clear()
		announcer.stop()
		announcer.stream=null
	for voice in voices:
		if muted or (not active and voice.get_meta("kind", "") not in ["ui", "unavailable", "back_home"]):
			voice.stop()
			voice.stream=null
	if muted:
		stop_doudizhu_music(0.0)
	elif not active:
		stop_doudizhu_music()
	elif was_muted or not was_active:
		resume_doudizhu_music()

func set_doudizhu_music(mode: String, tier: String = "") -> void:
	if mode not in ["menu", "table", "tense"]:
		music_mode = ""
		music_tier = ""
		stop_doudizhu_music()
		return
	music_mode = mode
	music_tier = tier
	if muted or not active: return
	var track := "welcome" if mode=="menu" else ("tense" if mode=="tense" else "normal")
	if mode=="table" and random.randf()<0.08: track="normal_low"
	_crossfade_doudizhu_music(track)

func set_doudizhu_tension(tense: bool, fewest: int=99) -> void:
	if music_mode not in ["table", "tense"]: return
	var next_mode := "tense" if tense else "table"
	if music_mode!=next_mode: set_doudizhu_music(next_mode,music_tier)
	if muted or not active or music_players.is_empty(): return
	var tempo:=1.0
	if tense and fewest in [1,2]: tempo=1.055 if fewest==1 else 1.028
	var playing:=music_players[music_index]
	playing.pitch_scale=move_toward(playing.pitch_scale,tempo,get_process_delta_time()*.064)

func resume_doudizhu_music() -> void:
	if music_mode in ["menu", "table", "tense"]:
		set_doudizhu_music(music_mode,music_tier)

func _load_doudizhu_track(key: String) -> AudioStreamMP3:
	if not DDZ_MUSIC.has(key): return null
	if music_cache.has(key): return music_cache[key] as AudioStreamMP3
	if not ResourceLoader.exists(DDZ_PACK+str(DDZ_MUSIC[key])): return null
	var stream := load(DDZ_PACK+str(DDZ_MUSIC[key])) as AudioStreamMP3
	if stream==null:
		push_warning("斗地主音频载入失败: "+str(DDZ_MUSIC[key]))
		return null
	music_cache[key]=stream
	return stream

func _crossfade_doudizhu_music(key: String, duration: float = 1.15) -> void:
	if music_track==key and music_players[music_index].playing: return
	var stream := _load_doudizhu_track(key)
	if stream==null: return
	if music_fade!=null and music_fade.is_valid(): music_fade.kill()
	var old := music_players[music_index]
	var next_index := 1-music_index
	var next := music_players[next_index]
	next.pitch_scale=1.0
	stream.loop=true
	if not next.playing or next.stream != stream:
		next.stop()
		next.stream=stream
		next.volume_db=-80.0
		next.play()
	music_index=next_index
	music_track=key
	var fade := create_tween().set_parallel(true)
	music_fade=fade
	_fade_doudizhu_player(fade,next,-20.0+linear_to_db(1.2*1.3),duration)
	if old.playing:
		_fade_doudizhu_player(fade,old,-80.0,duration)
		fade.chain().tween_callback(old.stop)

func _fade_doudizhu_player(fade: Tween, player: AudioStreamPlayer, target_db: float, duration: float) -> void:
	fade.tween_method(func(gain: float): player.volume_db=linear_to_db(gain),
		db_to_linear(player.volume_db),db_to_linear(target_db),duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

func stop_doudizhu_music(duration: float = 0.55) -> void:
	if music_fade!=null and music_fade.is_valid(): music_fade.kill()
	music_track=""
	if duration <= 0.0:
		for player in music_players: player.stop()
		return
	var fade:=create_tween().set_parallel(true)
	music_fade=fade
	for player in music_players:
		if player.playing:
			_fade_doudizhu_player(fade,player,-80.0,duration)
	fade.chain().tween_callback(func():
		for player in music_players: player.stop()
		)

const IMPACT_AUDIO := {
	"dark_deal0": preload("res://assets/doudizhu/dark_deal0.res"),
	"dark_deal1": preload("res://assets/doudizhu/dark_deal1.res"),
	"dark_deal2": preload("res://assets/doudizhu/dark_deal2.res"),
	"dark_deal3": preload("res://assets/doudizhu/dark_deal3.res"),
	"dark_pick": preload("res://assets/doudizhu/dark_pick.res"),
	"dark_flip": preload("res://assets/doudizhu/dark_flip.res"),
	"dark_payout": preload("res://assets/doudizhu/dark_payout.res"),

	"dark_ice": preload("res://assets/doudizhu/dark_ice.res"),
	"dark_rock": preload("res://assets/doudizhu/dark_rock.res"),
	"dark_fire": preload("res://assets/doudizhu/dark_fire.res"),
	"dark_crit": preload("res://assets/doudizhu/dark_crit.res"),
	"dark_rush": preload("res://assets/doudizhu/dark_rush.res"),
	"dark_notes": preload("res://assets/doudizhu/dark_notes.res"),
	"dark_round": preload("res://assets/doudizhu/dark_round.res"),

	"fuse": preload("res://assets/doudizhu/fuse.wav"),
	"blast": preload("res://assets/doudizhu/blast.wav"),
	"lift": preload("res://assets/doudizhu/lift.wav")
}

# 暗牌每拍四家共用一次声音，连续发牌避开上一张的样本。
var last_dark_deal:=-1
var dark_pick_time:=-100
func play_dark_effect(key:String, db:float=-8.) -> void:
	if muted or not active:return
	match key:
		"deal":
			last_dark_deal=(last_dark_deal+random.randi_range(1,3))%4
			key="deal%d"%last_dark_deal
			db+=random.randf_range(-1.6,.8)
		"stand":
			var now:=Time.get_ticks_msec()
			if now-dark_pick_time<45:return
			dark_pick_time=now
			key="pick"
		"land","shuffle":
			key="flip"
			db-=2.
		"collect":
			play("collect")
			return
	play_doudizhu_effect("dark_"+key,db)

func play_doudizhu_effect(key: String, db: float = -7.0) -> void:
	if muted or not active: return
	var stream: AudioStream = IMPACT_AUDIO[key] if IMPACT_AUDIO.has(key) else _load_doudizhu_track(key)
	if stream==null: return
	var player: AudioStreamPlayer=voices[0]
	for candidate in voices:
		if not candidate.playing:
			player=candidate
			break
	player.stop()
	player.stream=stream
	player.volume_db=db
	player.set_meta("nominal_db",db)
	player.pitch_scale=random.randf_range(.955,1.06) if key.begins_with("dark_") else 1.0
	player.set_meta("kind","doudizhu_pack_effect")
	player.set_meta("started",Time.get_ticks_msec())
	player.play()

func play_doudizhu_result(won: bool, top_tier: bool, spring: bool) -> void:
	if muted or not active: return
	if spring: play_doudizhu_effect("spring",-5.0)
	if not won:
		play_doudizhu_effect("loss",-4.0)
		return
	var roll:=random.randf()
	var key := "top_win" if top_tier and roll<0.65 else ("win_01" if roll<(0.85 if top_tier else 0.8) else "win_02")
	play_doudizhu_effect(key,-3.5)

func play_doudizhu_pattern(move: Dictionary) -> void:
	if move.get("type","")!="play" or move.get("pattern","") in ["single", "pair", "triple","bomb","rocket"]: return
	play_doudizhu_effect("pattern",-8.0)

func stop_all() -> void:
	# A shutdown can interrupt a crossfade while both players own a stream.
	if music_fade != null and music_fade.is_valid():
		music_fade.kill()
	music_fade = null
	music_mode = ""
	music_track = ""
	music_tier = ""
	for player in music_players:
		if is_instance_valid(player):
			player.stop()
			player.stream = null
	music_cache.clear()
	speech_queue.clear()
	if is_instance_valid(announcer):
		announcer.stop()
		announcer.stream=null
	for voice in voices:
		if is_instance_valid(voice):
			voice.stop()
			voice.stream=null

func _exit_tree() -> void:
	stop_all()

func play(kind: String) -> void:
	if muted or not PROFILES.has(kind) or (not active and kind not in ["ui", "unavailable", "back_home"]):
		return
	var files: Array = playable_files.get(kind, [])
	if files.is_empty():
		return
	var profile: Dictionary = PROFILES[kind]
	var now := Time.get_ticks_msec()
	if now - int(last_played.get(kind, -10000)) < int(profile.cooldown):
		return
	last_played[kind] = now
	if kind in ["double_voice", "super_double_voice"]:
		speech_queue.append({"sample":samples[files[0]],"db":float(profile.db),"kind":kind})
		if not announcer.playing:
			play_next_announcement()
		return
	var index := 0
	if files.size() > 1:
		if not last_choice.has(kind):
			index = random.randi_range(0, files.size() - 1)
		else:
			index = random.randi_range(0, files.size() - 2)
			if index >= int(last_choice[kind]):
				index += 1
	last_choice[kind] = index
	var voice: AudioStreamPlayer = voices[0]
	for candidate in voices:
		if not candidate.playing:
			voice = candidate
			break
		if int(candidate.get_meta("started", 0)) < int(voice.get_meta("started", 0)):
			voice = candidate
	voice.stop()
	voice.stream = samples[files[index]]
	voice.volume_db = float(profile.db)
	voice.set_meta("nominal_db",float(profile.db))
	voice.pitch_scale = 1.0 if kind.begins_with("bj_") or kind in ["turn", "win", "lose", "draw", "back_home"] else random.randf_range(0.98, 1.02)
	voice.set_meta("kind", kind)
	voice.set_meta("started", now)
	voice.play()

func play_doudizhu(move: Dictionary, voice: String) -> void:
	var path: String=preload("res://scripts/doudizhu_voice.gd").path_for(move,voice)
	queue_doudizhu(path,"doudizhu_voice",1.1 if path.contains("/03_三张/") else 1.0)

func play_doudizhu_command(command: String, voice: String) -> void:
	var voice_map=preload("res://scripts/doudizhu_voice.gd")
	var path: String=voice_map.pass_path(voice) if command in ["pass","skip","cannot_beat"] else voice_map.command_path(command,voice)
	queue_doudizhu(path,"doudizhu_command")

func queue_doudizhu(path: String, kind: String, pitch: float = 1.0) -> void:
	if muted or not active: return
	if path.is_empty() or not ResourceLoader.exists(path): return
	if not samples.has(path): samples[path]=load(path)
	last_played[kind]=Time.get_ticks_msec()
	last_choice[kind]=path
	play_doudizhu_speech_now(samples[path],kind,pitch)

func play_doudizhu_double(factor: int, voice: String) -> void:
	if factor<=1:
		play_doudizhu_command("no_double",voice)
		return
	var kind: String = "super_double_voice" if factor==4 else "double_voice"
	var key: String = PROFILES[kind].files[0]
	if muted or not active or not samples.has(key): return
	last_played[kind]=Time.get_ticks_msec()
	play_doudizhu_speech_now(samples[key],kind,1.0)

func play_doudizhu_speech_now(sample: AudioStream, kind: String, pitch: float) -> void:
	var voice: AudioStreamPlayer = voices[0]
	for candidate in voices:
		if not candidate.playing:
			voice=candidate
			break
		if int(candidate.get_meta("started",0))<int(voice.get_meta("started",0)): voice=candidate
	voice.stop()
	voice.stream=sample
	voice.set_meta("nominal_db",-5.0)
	voice.set_meta("kind",kind)
	voice.set_meta("started",Time.get_ticks_msec())
	voice.volume_db=-5.0
	voice.pitch_scale=pitch
	voice.play()

func play_blackjack_voice(kind: String) -> void:
	if not BLACKJACK_LINES.has(kind) or (not active and kind != "farewell"):
		return
	if announcer.playing and kind != "double" and (kind in ["hit", "turn", "next"] or announcer.get_meta("protected_double", false)):
		return
	var path := "res://assets/audio/voice/blackjack/%s.mp3" % kind
	if not samples.has(path):
		var stream := load(path) as AudioStream if ResourceLoader.exists(path) else null
		if stream == null:
			return
		samples[path] = stream
	if muted:
		blackjack_caption.emit(BLACKJACK_LINES[kind], samples[path].get_length())
		return
	if kind == "double":
		speech_queue.append({"sample": samples[path], "db": -5.0, "kind": "blackjack_voice_double", "caption": BLACKJACK_LINES[kind]})
		if not announcer.playing:
			play_next_announcement()
		last_played["blackjack_voice_double"] = Time.get_ticks_msec()
		return
	announcer.stop()
	announcer.set_meta("protected_double", false)
	announcer.stream = samples[path]
	announcer.volume_db = -5.0
	announcer.pitch_scale = 1.0
	announcer.play()
	last_played["blackjack_voice_" + kind] = Time.get_ticks_msec()
	blackjack_caption.emit(BLACKJACK_LINES[kind], announcer.stream.get_length())

func play_next_announcement() -> void:
	if muted or not active or speech_queue.is_empty():
		return
	var entry: Dictionary = speech_queue.pop_front()
	announcer.stream = entry.sample
	announcer.set_meta("protected_double", entry.kind in ["double_voice", "super_double_voice"])
	announcer.volume_db = float(entry.db)
	announcer.pitch_scale = float(entry.get("pitch",1.0))
	announcer.play()
	if entry.has("caption"):
		blackjack_caption.emit(entry.caption, announcer.stream.get_length())
	if entry.kind in ["double_voice","super_double_voice"]: print("DOUBLE_VOICE ",entry.kind," seconds=",announcer.stream.get_length())

func _process(delta: float) -> void:
	duck_db = move_toward(duck_db,-8.0 if announcer.playing else 0.0,delta*65)
	for voice in voices:
		if voice.playing:
			voice.volume_db = float(voice.get_meta("nominal_db",-12.0))+duck_db
