extends RefCounted

# Atlas regions use clipped sampling to prevent bleeding from adjacent artwork.
static func tile(sheet: Texture2D, area: Rect2) -> AtlasTexture:
	var texture := AtlasTexture.new()
	texture.atlas = sheet
	texture.region = area
	texture.filter_clip = true
	return texture
