extends RefCounted

# Stable save IDs: the original four remain 0..3; newly purchased roles append.
const NAMES := ["翡翠佳人", "墨弦", "青瓷", "赤雀", "星仪", "弦歌", "清荷"]
const LINES := [
	"翡翠织金，绣花短衫。",
	"墨紫燕尾西装，金链垂饰。",
	"瓷白短外套，青玉阔腿裤。",
	"铜红马甲，利落短靴。",
	"宫廷天文师 · 星象仪与织金礼服。",
	"当代小提琴手 · 花绣短裙与紫缎发带。",
	"植物药师 · 莲纹长衣与桂花香囊。",
]
const DESCRIPTIONS := [
	"翡翠长马甲，香槟金滚边。",
	"墨紫燕尾礼服，金色链饰。",
	"象牙短外套，青瓷色高腰裤。",
	"酒红收腰马甲，铜色短发。",
	"她以铜制星仪观测夜空，将星图写进宫廷编年。",
	"她在当代舞台与录音室间往返，以琴声讲述自己的故事。",
	"她研习草木与花期，采集本草并调制日常香方。",
]
const DISPLAY_LINES := ["翡翠织金，金花簪发。","墨紫燕尾，金链垂饰。","象牙短衫，青瓷阔腿裤。","酒红马甲，铜色短发。","星蓝长裙，掌托金色星仪。","紫藤礼裙，手持小提琴。","桃粉广袖，手捧桂花香囊。"]
const PRICES := [666, 500, 0, 588, 888, 1088, 1288]
const FREE_ID := 2
const FIRST_STATIC_ID := 4
const ART_PATHS := [
	"", "", "", "",
	"res://assets/character_select/new_roles/court_astronomer.png",
	"res://assets/character_select/new_roles/violinist.png",
	"res://assets/character_select/new_roles/botanist.png",
]

static func portrait_path(index: int) -> String:
	if index < 0 or index >= ART_PATHS.size():
		return ""
	return ART_PATHS[index]

static func is_animated(index: int) -> bool:
	return index >= 0 and index < NAMES.size()
