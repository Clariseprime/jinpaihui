extends RefCounted

const NAMES := ["新手","中级","老手","顶富"]
const LABELS := {"blackjack":"21点","slots":"老虎机","dice":"猜大小"}
const MINIMUMS := {"blackjack":[100,200,1000,5000],"dice":[100,300,1000,5000],"slots":[100,200,1000,5000]}
const MAXIMUMS := {"blackjack":[5000,15000,50000,250000],"dice":[5000,15000,50000,250000],"slots":[5000,10000,50000,250000]}
const NET_PERCENT := {"blackjack":[100,102,105,110],"dice":[100,103,106,110],"slots":[100,105,110,115]}
const BLACKJACK_DOUBLE_PROFIT := [83, 68]

static func blackjack_percent(tier: int, doubles: int) -> int:
	return percent("blackjack", tier) if doubles == 0 else BLACKJACK_DOUBLE_PROFIT[clampi(doubles - 1, 0, 1)]

static func minimum(game: String,tier: int) -> int:
	return MINIMUMS[game][maxi(0,tier)]

static func maximum(game: String,tier: int) -> int:
	return 1000000000000 if tier<0 and game!="slots" else MAXIMUMS[game][maxi(0,tier)]

static func npc_stake(base: int, bank: int, game: String, tier: int) -> int:
	var unit := minimum(game,tier)
	if bank<unit: return 0
	var risk_cap := maxi(unit,int(bank*0.18)/unit*unit)
	return mini(base*unit/100,mini(maximum(game,tier),mini(risk_cap,bank/unit*unit)))

static func percent(game: String,tier: int) -> int:
	return NET_PERCENT[game][maxi(0,tier)]

static func factor(game: String,tier: int) -> String:
	var value := percent(game,tier)
	return "1" if value==100 else "%.2f"%(float(value)/100.0)

static func adjusted_return(gross: int, stake: int, p: int) -> int:
	if p == 100 or gross <= stake:
		return gross
	# Payouts are measured in whole currency units. Avoid rounding through a float.
	@warning_ignore("integer_division")
	return stake + (gross - stake) * p / 100

static func slots_bets(tier: int) -> Array:
	var unit := minimum("slots",tier)
	return [unit,2*unit,5*unit,10*unit,20*unit,50*unit]

static func description(game: String,tier: int) -> String:
	return "底倍 ×%s   ·   %d–%d 筹码"%[factor(game,tier),minimum(game,tier),maximum(game,tier)]

static func watermark(view: Control,game: String,tier: int,bounds: Rect2) -> void:
	if tier<0: return
	var mark: Label = view.label("%s桌   ·   底倍 ×%s"%[NAMES[tier],factor(game,tier)],bounds,24,Color("ebd9a4"))
	mark.name="TableTierWatermark"
	mark.modulate.a=0.50
	mark.add_theme_color_override("font_shadow_color",Color.TRANSPARENT)

static func denominations(tier: int) -> Array:
	if tier==3: return [5000,25000,50000]
	if tier==2: return [1000,5000,10000]
	return [100,500,1000]

static func chip_number_size(text: String, typeface: Font, max_size: int, width: float) -> int:
	var pixels := max_size
	while pixels > 1 and typeface.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x > width:
		pixels -= 1
	return pixels

static func chip_texture(value: int,tier: int) -> Texture2D:
	return load(("res://assets/table_tiers/chip_%d.svg" if tier>=2 else "res://assets/chip_%d.svg")%value)
