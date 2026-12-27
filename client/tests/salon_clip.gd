extends RefCounted

# Review only. Mux the engine's own lossy WebP frames into a looping preview.
static func u24(f: FileAccess, n: int) -> void:
	f.store_16(n & 65535)
	f.store_8(n>>16)

static func record(viewport: Viewport, rect: Rect2i, path: String) -> void:
	var f := FileAccess.open(path,FileAccess.WRITE)
	assert(f!=null)
	f.store_buffer("RIFF".to_ascii_buffer())
	f.store_32(0)
	f.store_buffer("WEBPVP8X".to_ascii_buffer())
	f.store_32(10)
	f.store_32(2)
	u24(f,rect.size.x-1)
	u24(f,rect.size.y-1)
	f.store_buffer("ANIM".to_ascii_buffer())
	f.store_32(6)
	f.store_32(0)
	f.store_16(0)
	var last := 0
	var last_duration := 0
	var began := Time.get_ticks_msec()
	var count := 0
	while Time.get_ticks_msec()-began<4400:
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_msec()
		if now-last<55: continue
		var frame := viewport.get_texture().get_image().get_region(rect)
		frame.convert(Image.FORMAT_RGB8)
		var buf := frame.save_webp_to_buffer(true,.87)
		assert(buf.slice(12,16).get_string_from_ascii()=="VP8 ")
		if last_duration:
			var end := f.get_position()
			f.seek(last_duration)
			u24(f,now-last)
			f.seek(end)
		f.store_buffer("ANMF".to_ascii_buffer())
		f.store_32(16+buf.size()-12)
		u24(f,0)
		u24(f,0)
		u24(f,rect.size.x-1)
		u24(f,rect.size.y-1)
		last_duration=f.get_position()
		u24(f,65)
		f.store_8(2)
		f.store_buffer(buf.slice(12))
		count+=1
		last=now
	var length := f.get_position()
	f.seek(4)
	f.store_32(length-8)
	f.close()
	print("SALON CLIP frames=",count," size=",rect.size," bytes=",length)
	assert(count>3)
