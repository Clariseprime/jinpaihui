extends SceneTree
const Voice=preload("res://scripts/doudizhu_voice.gd")
const Audio=preload("res://scripts/table_audio.gd")

func _initialize() -> void: run.call_deferred()

func run() -> void:
	var paths := {}
	for voice in ["男声","女声"]:
		for pattern in ["single","pair","triple"]:
			for rank in range(3,18 if pattern=="single" else 16):
				var path: String=Voice.path_for({"type":"play","pattern":pattern,"main_rank":rank},voice)
				assert(ResourceLoader.exists(path))
				var stream: AudioStream=load(path)
				assert(stream!=null and stream.get_length()>0.05)
				paths[path]=true
		for pattern in Voice.PATTERN_FILES:
			var path: String=Voice.path_for({"type":"play","pattern":pattern,"main_rank":10},voice)
			var stream: AudioStream=load(path)
			assert(stream!=null and stream.get_length()>0.05)
			paths[path]=true
	assert(paths.size()==100)
	for voice in ["男声","女声"]:
		for command in Voice.COMMAND_FILES:
			var stream: AudioStream=load(Voice.command_path(command,voice))
			assert(stream!=null and stream.get_length()>0.05)
		assert(ResourceLoader.exists(Voice.command_path("no_bid",voice)))
		assert(ResourceLoader.exists(Voice.command_path("no_rob",voice)))
		assert(Voice.command_path("no_rob",voice)==Voice.command_path("no_bid",voice))
	assert(Voice.path_for({"type":"pass"},"女声")=="")
	assert(Voice.path_for({"type":"play","pattern":"pair","main_rank":17},"男声")=="")
	var audio:=Audio.new()
	root.add_child(audio)
	audio.set_enabled(true,false)
	var move: Dictionary={"type":"play","pattern":"single","main_rank":14}
	audio.play_doudizhu(move,"女声")
	assert(audio.voices.any(func(voice): return voice.playing and voice.get_meta("kind", "") == "doudizhu_voice"))
	assert(audio.last_choice.doudizhu_voice==Voice.path_for(move,"女声"))
	audio.play("double_voice")
	assert(audio.announcer.playing)
	audio.play("super_double_voice")
	assert(audio.speech_queue.size()==1)
	audio.play_doudizhu_command("no_double","男声")
	assert(audio.speech_queue.size()==1 and audio.last_choice.doudizhu_command==Voice.command_path("no_double","男声"))
	audio.set_enabled(true,true)
	assert(not audio.announcer.playing and audio.speech_queue.is_empty())
	audio.last_played.erase("doudizhu_voice")
	audio.play_doudizhu(move,"男声")
	assert(not audio.last_played.has("doudizhu_voice"))
	audio.set_enabled(true,false)
	audio.play_doudizhu(move,"男声")
	audio.set_enabled(false,false)
	assert(not audio.announcer.playing and audio.speech_queue.is_empty())
	assert(not audio.voices.any(func(voice): return voice.playing))
	audio.set_enabled(true,false)
	audio.last_played.erase("double_voice")
	audio.play("double_voice")
	assert(audio.announcer.playing and audio.announcer.stream==audio.samples["voice/double"])
	audio.set_doudizhu_music("table")
	audio.set_doudizhu_music("tense")
	assert(audio.music_players.all(func(p): return p.stream == null))
	audio.stop_all()
	assert(audio.music_players.all(func(p): return not p.playing and p.stream == null))
	assert(audio.music_fade == null and audio.music_cache.is_empty())
	audio.queue_free()
	await create_timer(0.15).timeout
	print("DOUDIZHU_VOICE PASS 100_legal_clips=true command_clips=true no_bid=true no_rob=true 14_patterns=true seat_voice=true queued_with_double=true mute=true exit_stops=true")
	quit()
