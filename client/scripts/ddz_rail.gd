extends RefCounted

# Half profiles measured on the 1672 x 941 source paintings, clockwise from the crest.
# The last point lies past the crop, so the profile stays smooth at the bottom edge.
const EDGES := [
	[836,474, 440,474, 400,475, 360,477, 320,482, 280,488, 240,495, 200,506, 160,520, 125,537, 97,560, 72,580, 52,600, 36,620, 23,640, 14,660, 6,680, 1,700, -2,720, -1,740, 2,760, 8,780, 16,800, 27,820, 41,840, 59,860, 81,880, 108,900, 144,920, 189,940, 245,960, 836,1000],
	[836,466, 808,468, 340,469, 300,470, 260,473, 220,479, 180,487, 140,498, 100,515, 80,528, 60,541, 36,560, 16,580, 1,600, -16,630, -38,720, -15,820, 1,840, 15,860, 32,880, 52,900, 78,920, 109,940, 145,960, 836,1010],
	[836,470, 816,473, 422,475, 380,477, 340,479, 300,482, 260,488, 220,496, 180,508, 140,524, 108,541, 78,560, 54,580, 35,600, 20,620, 6,640, -5,660, -14,720, -6,780, 4,800, 16,820, 30,840, 46,860, 65,880, 89,900, 121,920, 161,940, 208,960, 836,1010],
	[836,461, 807,468, 430,470, 380,471, 340,473, 300,477, 260,484, 220,493, 180,506, 140,523, 106,541, 79,560, 56,580, 38,600, 24,620, 14,640, 5,660, -2,680, -6,720, -3,760, 4,780, 12,800, 22,820, 35,840, 52,860, 74,880, 103,900, 138,920, 185,940, 240,960, 836,1000]
]
const CENTER := Vector2(836,730)
const AXES := Vector2(836,260)
const RES := 1536
static var cache := {}

static func profile(felt: int) -> Texture2D:
	if cache.has(felt): return cache[felt]
	var points: Array=EDGES[felt]
	var lut := Image.create(RES,1,false,Image.FORMAT_RGBAF)
	var edge := PackedVector2Array()
	for j in range(0,points.size(),2):
		edge.append((Vector2(points[j],points[j+1])-CENTER)/AXES)
	var segment := 0
	var travelled := 0.0
	for i in RES:
		var angle := PI*i/(RES-1)
		var ray := Vector2(-sin(angle),-cos(angle))
		while segment+2<edge.size() and ray.cross(edge[segment+1])>0.0:
			travelled+=((edge[segment+1]-edge[segment])*AXES).length()
			segment+=1
		var p := edge[segment]
		var tangent := edge[segment+1]-p
		var radius := p.cross(tangent)/ray.cross(tangent)
		var along := travelled+((ray*radius-p)*AXES).length()
		var slope := absf((ray*AXES).cross((tangent*AXES).normalized()))
		lut.set_pixel(i,0,Color(radius,slope,along,1))
	cache[felt]=ImageTexture.create_from_image(lut)
	return cache[felt]
