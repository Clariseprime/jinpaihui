extends SceneTree

func _initialize() -> void:
	check.call_deferred()

func check() -> void:
	var audio := preload("res://scripts/table_audio.gd").new()
	root.add_child(audio)
	audio.set_enabled(true,false)
	var stage := Control.new()
	root.add_child(stage)
	stage.size=Vector2(1672,941)
	var fx := preload("res://scripts/doudizhu_effects.gd").new()
	fx.model=preload("res://scripts/doudizhu_model.gd").new()
	stage.add_child(fx)
	var heard := []
	fx.sound.connect(func(key,level):
		heard.append(key)
		audio.play_doudizhu_effect(key,level))
	for count in [4,5,6,7,8,2,4]:
		var rocket: bool=heard.size()>=10
		fx.play({"pattern":"rocket" if rocket else "bomb","cards":range(count)},count%3)
		fx._process(.21 if rocket else .46)
		assert(fx.shaking and stage.position==Vector2.ZERO)
		var key := "lift" if rocket else "blast"
		assert(audio.voices.any(func(v): return v.playing and v.stream==audio.IMPACT_AUDIO[key]))
		fx.model.paused=true
		var age: float=fx.active[0].age
		fx._process(.1)
		assert(not fx.shaking and fx.active[0].age==age)
		fx.model.paused=false
		fx._process(1.5)
		assert(not fx.shaking and fx.active.is_empty())
		audio.stop_all()
	assert(heard.size()==12)
	audio.set_enabled(true,true)
	for key in audio.IMPACT_AUDIO:
		audio.play_doudizhu_effect(key)
	assert(not audio.voices.any(func(v): return v.playing))
	for i in 12:
		fx.play({"pattern":"bomb","cards":range(4)},i%3)
		fx._process(.17)
		assert(fx.active.size()<=3)
	fx.clear()
	assert(not fx.shaking and not fx.is_processing())
	fx.model.free()
	stage.free()
	audio.free()
	print("IMPACT PASS 4-8 bombs, rockets, audio, mute, pause, chain, reset")
	quit()
