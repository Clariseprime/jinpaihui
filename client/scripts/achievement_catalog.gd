extends RefCounted

# Each entry is earned by a specific settlement or consecutive pair of settlements.
const ENTRIES := [
	["club_blackjack_0","让庄家先出题","两张牌软 17 点直接停牌，全程不加倍，靠庄家爆牌获胜",0,"稳得住","feat.club_blackjack_0",1,"21 点",2,false,"chips"],
	["club_blackjack_1","两张牌的特权","经历天然对天然打平；也赢过一手五张牌凑成的 21 点",0,"","collection.club_blackjack_1",2,"21 点",3,false,"chips"],
	["club_blackjack_2","留一点余地","不加倍，从含 A 的起手补牌，最后用软 18 点恰好赢庄家一点",0,"点数裁缝","feat.club_blackjack_2",1,"21 点",3,false,"chips"],
	["club_blackjack_3","加倍有两种结局","单次加倍凑到 21 点赢；超级加倍在双方 20 点时打平",0,"","collection.club_blackjack_3",2,"21 点",3,false,"chips"],
	["club_blackjack_4","下班路上捡到班","先打出双爆；之后五张牌不爆获胜；最后赢一手三张牌 21 点",0,"","feat.club_blackjack_4",3,"21 点",3,false,"chips"],
	["club_blackjack_5","从容不迫","先以低点守到庄家爆牌获胜；之后用软 18 点赢庄家",0,"不慌不忙","feat.club_blackjack_5",2,"21 点",2,false,"chips"],
	["club_blackjack_6","不加钱，也加戏","同一手不加倍，至少五张牌凑成 21 点，且庄家恰好 20 点",0,"","feat.club_blackjack_6",1,"21 点",3,false,"chips"],
	["club_blackjack_7","小本翻身","同一手不加倍，至少三张牌凑到 16 点或以下，靠庄家爆牌获胜",0,"","feat.club_blackjack_7",1,"21 点",3,false,"chips"],
	["club_dice_0","十四点的两副面孔","押中两类 14 点：四枚各不相同、两对相同骰面",0,"","collection.club_dice_0",2,"猜大小",2,false,"chips"],
	["club_dice_1","边界管理大师","分别押中 13 点小、15 点大，还曾押大小被 14 点截住",0,"","collection.club_dice_1",3,"猜大小",2,false,"chips"],
	["club_dice_2","盅里没有中间商","押中非豹子的两道极限：5 点小与 23 点大",0,"","collection.club_dice_2",2,"猜大小",3,false,"chips"],
	["club_dice_3","一桌两场戏","见过一次豹子判负，也押中过三枚一样的 14 点",0,"","collection.club_dice_3",2,"猜大小",2,false,"chips"],
	["club_dice_4","三道门","依次押中 13 点小、任意 14 点和、15 点大",0,"","feat.club_dice_4",3,"猜大小",2,false,"chips"],
	["club_dice_5","和点变奏","依次押中两对的和点、四枚不同的和点、三带一的和点",0,"盅声作曲家","feat.club_dice_5",3,"猜大小",3,false,"chips"],
	["club_dice_6","四枚排成队","押和，并开出恰好能排成顺子的四枚骰子",0,"","feat.club_dice_6",1,"猜大小",3,true,"chips"],
	["club_dice_7","反差太大了","上一局押中最小的 5 点，这一局立刻押中 14 点",0,"","feat.club_dice_7",1,"猜大小",3,true,"chips"],
	["club_slots_0","话说一半又续上","经历首尾返本后同图案三连；也经历三连后同图案只剩两枚",0,"","collection.club_slots_0",2,"老虎机",3,false,"chips"],
	["club_slots_1","一个也不服一个","见过皇冠钻石幸运 7 全异落空，也见过两皇冠一钻石返本",0,"","collection.club_slots_1",2,"老虎机",2,false,"chips"],
	["club_slots_2","机台剪辑师","见过全异空转接三连，也见过首尾返本接同款三连",0,"","collection.club_slots_2",2,"老虎机",3,false,"chips"],
	["club_slots_3","三张海报","分别见过三金铃、三幸运 7、三钻石净赢",0,"","collection.club_slots_3",3,"老虎机",3,false,"chips"],
	["club_slots_4","从左到右读一遍","依次经历左两轴返本、首尾返本、右两轴返本",0,"","feat.club_slots_4",3,"老虎机",1,false,"chips"],
	["club_slots_5","先出预告片","先见两顶皇冠一枚钻石返本；之后见三皇冠净赢",0,"机台剧透员","feat.club_slots_5",2,"老虎机",3,false,"chips"],
	["club_slots_6","续集是同一班人","上一转是三金铃，这一转是三幸运 7，两转都净赢",0,"","feat.club_slots_6",1,"老虎机",3,true,"chips"],
	["club_slots_7","聚是一团火","上一转是三钻石净赢，这一转钻石各散一边、首尾相同返本",0,"","feat.club_slots_7",1,"老虎机",3,true,"chips"],
	["club_doudizhu_0","助攻比进球好看","当农民，先打过顺子，再由队友用飞机收尾并净赢",0,"金牌助攻","feat.club_doudizhu_0",1,"斗地主",2,false,"cash"],
	["club_doudizhu_1","炸弹的正确用途","当农民炸回地主的炸弹并赢；也用王炸收过一次胜局",0,"","collection.club_doudizhu_1",2,"斗地主",3,false,"cash"],
	["club_doudizhu_2","春天轻拿轻放","当地主，全程不打炸弹或王炸，以一手连对收尾打出春天并净赢",0,"无声春雷","feat.club_doudizhu_2",1,"斗地主",3,false,"cash"],
	["club_doudizhu_3","翻车也能当素材","体验无炸弹被春天横扫；另一次当地主被至少两炸的反春击败",0,"","collection.club_doudizhu_3",2,"斗地主",3,false,"cash"],
	["club_doudizhu_4","借道回家","先当农民由队友飞机收尾获胜；之后当地主亲自用长顺收尾获胜",0,"","feat.club_doudizhu_4",2,"斗地主",2,false,"cash"],
	["club_doudizhu_5","客气一局就够了","先被地主无炸弹春天横扫；之后当农民炸回地主的炸弹并净赢",0,"分寸拿捏","feat.club_doudizhu_5",2,"斗地主",3,false,"cash"],
	["club_doudizhu_6","全程不单飞","亲自出完手牌获胜，自己的出牌里一张单牌也没有单独打出",0,"","feat.club_doudizhu_6",1,"斗地主",3,false,"cash"],
	["club_doudizhu_7","海陆空自己来","同一局自己打过顺子、也打过飞机，并亲自收尾净赢",0,"","feat.club_doudizhu_7",1,"斗地主",3,false,"cash"],
	["club_mixed_0","三张结局截图","集齐 21 点的双天然平局、猜大小四枚各异的和点、老虎机首尾返本",0,"","collection.club_mixed_0",3,"综合",3,false,"chips"],
	["club_mixed_1","故意慢半拍","先在 21 点靠低点守赢；之后当农民让队友用飞机收尾赢牌",0,"慢半拍大师","feat.club_mixed_1",2,"综合",2,false,"chips"],
	["v3_feat_blackjack_0","刚刚好","三张牌凑成 21 点并获胜",40,"","feat.feat_blackjack_0",1,"21 点",1,false,"chips"],
	["v3_feat_blackjack_2","庄家先走一步","自己停在 16 点或以下，等到庄家爆牌获胜",40,"","feat.feat_blackjack_2",1,"21 点",1,false,"chips"],
	["v3_feat_blackjack_4","二十也能翻车","自己 20 点，被非天然 21 点击败",0,"","feat.feat_blackjack_4",1,"21 点",2,true,"chips"],
	["v3_feat_blackjack_12","光速复盘","上一手爆牌，这一手天然 Blackjack 获胜",150,"复盘专家","feat.feat_blackjack_12",1,"21 点",3,false,"chips"],
	["v3_feat_dice_0","擦边进球","押小，恰好开出 13 点并猜中",40,"","feat.feat_dice_0",1,"猜大小",1,false,"chips"],
	["v3_feat_dice_1","刚过及格线","押大，恰好开出 15 点并猜中",40,"","feat.feat_dice_1",1,"猜大小",1,false,"chips"],
	["v3_feat_dice_5","全网统一答案","亲眼见到四骰同点，押注被豹子规则判负",80,"","feat.feat_dice_5",1,"猜大小",2,false,"chips"],
	["v3_feat_dice_12","起猛了","上一局遇到豹子，这一局改写剧本，押中和点",150,"盅里乾坤","feat.feat_dice_12",1,"猜大小",3,false,"chips"],
	["v3_feat_slots_0","乐，原来没亏","首尾对上，派彩刚好退回本金",40,"","feat.feat_slots_0",1,"老虎机",1,false,"chips"],
	["v3_feat_slots_3","空有排面","皇冠、钻石、幸运 7 各占一轴，结果没有派彩",0,"","feat.feat_slots_3",1,"老虎机",1,true,"chips"],
	["v3_feat_slots_5","红红火火恍恍惚惚","三个幸运 7 同屏并取得净收益",80,"","feat.feat_slots_5",1,"老虎机",2,false,"chips"],
	["v3_feat_slots_9","彩虹假动作","三轴各不相同的空转，下一转直接摇出三同净赢",150,"","feat.feat_slots_9",1,"老虎机",3,false,"chips"],
	["v3_feat_doudizhu_0","春风一键清桌","当地主打出春天并净赢",25,"","feat.feat_doudizhu_0",1,"斗地主",1,false,"cash"],
	["v3_feat_doudizhu_4","这把有点炸","当农民，用炸弹或王炸压过地主的炸弹，最后净赢",0,"","feat.feat_doudizhu_4",1,"斗地主",2,true,"cash"],
	["v3_feat_doudizhu_5","王炸留到最后","用王炸打完自己最后两张牌并净赢",50,"","feat.feat_doudizhu_5",1,"斗地主",2,false,"cash"],
	["v3_feat_doudizhu_12","抄底反击","上一局遭遇春天或反春落败，下一局赢下普通局",90,"紫幕翻盘手","feat.feat_doudizhu_12",1,"斗地主",3,false,"cash"],
	["club_comeback_reel","这段掐了重播","以下翻盘任意两种：光速复盘、起猛了、彩虹假动作、抄底反击",0,"返场嘉宾","reel.comebacks",2,"综合",2,false,"chips"],
	["club_one_point_club","就差一点点","集齐一线之差、擦边进球、刚过及格线三种险胜",0,"压线专业户","reel.close_calls",3,"综合",1,false,"chips"],
	["club_bad_beat_reel","素材有了，笑吧","有些倒霉牌局，过了当时才好笑。",0,"节目效果担当","reel.outtakes",2,"综合",2,true,"chips"]
]

const RETIRED_ENTRIES := [
	["v3_feat_blackjack_1","过五关","至少五张牌而不爆，赢下这手",40,"","feat.feat_blackjack_1",1,"21 点",1,false,"chips"],
	["v3_feat_blackjack_3","一线之差","双方都未爆牌，恰好高庄家一点获胜",40,"","feat.feat_blackjack_3",1,"21 点",1,false,"chips"],
	["v3_feat_blackjack_5","双向奔赴","玩家与庄家同时拿到天然 Blackjack",80,"","feat.feat_blackjack_5",1,"21 点",2,false,"chips"],
	["v3_feat_blackjack_6","我全都接","单次加倍后，以三张或更多牌凑成 21 点获胜",80,"","feat.feat_blackjack_6",1,"21 点",2,false,"chips"],
	["v3_feat_blackjack_7","收手吧阿祖","超级加倍后爆牌，留下这手教训",0,"","feat.feat_blackjack_7",1,"21 点",2,true,"chips"],
	["v3_feat_blackjack_8","顶住了","超级加倍后，双方以 20 点打平",80,"","feat.feat_blackjack_8",1,"21 点",2,false,"chips"],
	["v3_feat_blackjack_9","软着陆","手中有按 11 点计的 A，以 18 点赢过未爆牌的庄家",150,"","feat.feat_blackjack_9",1,"21 点",3,false,"chips"],
	["v3_feat_blackjack_10","庄家也是人","自己和庄家同一手都爆牌",0,"","feat.feat_blackjack_10",1,"21 点",3,true,"chips"],
	["v3_feat_blackjack_11","一张都不能少","至少五张牌恰好 21 点，且以非天然牌型获胜",150,"","feat.feat_blackjack_11",1,"21 点",3,false,"chips"],
	["v3_feat_dice_2","中间派","押和，开出四个各不相同的骰面并猜中",40,"","feat.feat_dice_2",1,"猜大小",1,false,"chips"],
	["v3_feat_dice_3","对对碰","押和，靠两对相同点数组成 14 点",40,"","feat.feat_dice_3",1,"猜大小",1,false,"chips"],
	["v3_feat_dice_4","三缺一","押和，三个相同点数与另一枚骰子组成 14 点",0,"","feat.feat_dice_4",1,"猜大小",2,true,"chips"],
	["v3_feat_dice_6","左右为难","上一局押中 13 点小，下一局押中 15 点大",80,"","feat.feat_dice_6",1,"猜大小",2,false,"chips"],
	["v3_feat_dice_7","反向走位","上一局押中 15 点大，下一局押中 13 点小",0,"","feat.feat_dice_7",1,"猜大小",2,true,"chips"],
	["v3_feat_dice_8","偏偏是十四","押大或押小，恰好被 14 点截住",80,"","feat.feat_dice_8",1,"猜大小",2,false,"chips"],
	["v3_feat_dice_9","小到没朋友","押小，在最低非豹子点数 5 点命中",150,"","feat.feat_dice_9",1,"猜大小",3,false,"chips"],
	["v3_feat_dice_10","大到离谱","押大，在最高非豹子点数 23 点命中",0,"","feat.feat_dice_10",1,"猜大小",3,true,"chips"],
	["v3_feat_dice_11","镜像剧本","上一局命中 14 点，这一局押小命中 7 点",150,"","feat.feat_dice_11",1,"猜大小",3,false,"chips"],
	["v3_feat_slots_1","后半拍","右边两轴樱桃重合，左轴不同，只返本金",40,"","feat.feat_slots_1",1,"老虎机",1,false,"chips"],
	["v3_feat_slots_2","差一点当上国王","两顶皇冠与一枚钻石同屏，只返本金",0,"","feat.feat_slots_2",1,"老虎机",1,true,"chips"],
	["v3_feat_slots_4","这下真响了","三枚金铃同时落下并取得净收益",0,"","feat.feat_slots_4",1,"老虎机",2,true,"chips"],
	["v3_feat_slots_6","布豪，爆了","三钻石同屏并取得净收益",80,"","feat.feat_slots_6",1,"老虎机",2,false,"chips"],
	["v3_feat_slots_7","皇冠有点重","三皇冠同屏并取得净收益",0,"","feat.feat_slots_7",1,"老虎机",2,true,"chips"],
	["v3_feat_slots_8","左右互搏","上一转左两轴相同返本，这转换到右两轴相同返本",80,"","feat.feat_slots_8",1,"老虎机",2,false,"chips"],
	["v3_feat_slots_10","落地成章","上一转首尾相同返本，这转使用同一图案组成三同净赢",0,"","feat.feat_slots_10",1,"老虎机",3,true,"chips"],
	["v3_feat_slots_11","影分身","上一转三同净赢，这转同图案只剩两枚并返本",150,"","feat.feat_slots_11",1,"老虎机",3,false,"chips"],
	["v3_feat_slots_12","七上八下","恰好两个幸运 7 返本，下一转三轴都没有幸运 7 且落空",150,"转轴编剧","feat.feat_slots_12",1,"老虎机",3,false,"chips"],
	["v3_feat_doudizhu_1","你们管这叫配合","当农民打出反春并净赢",25,"","feat.feat_doudizhu_1",1,"斗地主",1,false,"cash"],
	["v3_feat_doudizhu_2","顺风车到站","当地主，用至少六张牌的顺子打完最后一手并净赢",25,"","feat.feat_doudizhu_2",1,"斗地主",1,false,"cash"],
	["v3_feat_doudizhu_3","懂的都懂","当农民，自己还有牌时让队友用飞机收尾并净赢",25,"","feat.feat_doudizhu_3",1,"斗地主",1,false,"cash"],
	["v3_feat_doudizhu_6","一个回合的距离","农民在有至少一次炸弹的局里以反春净赢",50,"","feat.feat_doudizhu_6",1,"斗地主",2,false,"cash"],
	["v3_feat_doudizhu_7","我牌都没捂热","当农民被地主春天横扫，整桌未出现炸弹",0,"","feat.feat_doudizhu_7",1,"斗地主",2,true,"cash"],
	["v3_feat_doudizhu_8","反向教材","当地主被反春，而且全桌至少打过两次炸弹",50,"","feat.feat_doudizhu_8",1,"斗地主",2,false,"cash"],
	["v3_feat_doudizhu_9","换个身份再来","上一局当地主落败，下一局当农民赢下非反春局",90,"","feat.feat_doudizhu_9",1,"斗地主",3,false,"cash"],
	["v3_feat_doudizhu_10","这回我做东","上一局当农民落败，下一局当地主赢下非春天局",0,"","feat.feat_doudizhu_10",1,"斗地主",3,true,"cash"],
	["v3_feat_doudizhu_11","全桌都记住了","含炸弹的对局中净赢，并有一名对手结算破产",90,"","feat.feat_doudizhu_11",1,"斗地主",3,false,"cash"]
]

const COLLECTIONS := {
  "club_blackjack_1": ["blackjack_5", "blackjack_11"],
  "club_blackjack_3": ["blackjack_6", "blackjack_8"],
  "club_dice_0": ["dice_2", "dice_3"],
  "club_dice_1": ["dice_0", "dice_1", "dice_8"],
  "club_dice_2": ["dice_9", "dice_10"],
  "club_dice_3": ["dice_5", "dice_4"],
  "club_slots_0": ["slots_10", "slots_11"],
  "club_slots_1": ["slots_3", "slots_2"],
  "club_slots_2": ["slots_9", "slots_10"],
  "club_slots_3": ["slots_4", "slots_5", "slots_6"],
  "club_doudizhu_1": ["doudizhu_4", "doudizhu_5"],
  "club_doudizhu_3": ["doudizhu_7", "doudizhu_8"],
  "club_mixed_0": ["blackjack_5", "dice_2", "slots_0"]
}
const ROUTES := {
  "club_blackjack_4": ["blackjack_10", "blackjack_1", "blackjack_0"],
  "club_blackjack_5": ["blackjack_2", "blackjack_9"],
  "club_dice_4": ["dice_0", "dice_any_tie", "dice_1"],
  "club_dice_5": ["dice_3", "dice_2", "dice_4"],
  "club_slots_4": ["slots_left", "slots_0", "slots_right"],
  "club_slots_5": ["slots_2", "slots_7"],
  "club_doudizhu_4": ["doudizhu_3", "doudizhu_2"],
  "club_doudizhu_5": ["doudizhu_7", "doudizhu_4"],
  "club_mixed_1": ["blackjack_2", "doudizhu_3"]
}

static func collection_progress(id: String, feats: Dictionary) -> int:
	var count := 0
	for scene in COLLECTIONS.get(id, []):
		if feats.has("feat_" + scene):
			count += 1
	return count

static func record(profile: Dictionary, game: String, event: Dictionary) -> void:
	var feats: Dictionary = profile.get("feats", {})
	var hits := {}
	var last_key := "challenge_previous_" + game
	var previous := int(feats.get(last_key, 1)) - 1
	var next := 0
	var win: bool = event.result in ["赢", "Blackjack"]
	var loss: bool = event.result == "输"
	if game == "blackjack":
		if not event.has("points"):
			return
		var points: int = event.points
		var dealer: int = event.dealer_points
		var cards: int = event.card_count
		var soft: bool = event.soft
		var doubles: int = event.doubles
		var natural: bool = event.natural
		var dealer_natural: bool = event.dealer_natural
		var draw: bool = event.result == "和"
		var bust: bool = event.bust
		next = 1 if bust else 0
		if win and points == 21 and cards == 3:
			hits["blackjack_0"] = true
		if win and points <= 21 and cards >= 5:
			hits["blackjack_1"] = true
		if win and points <= 16 and dealer > 21:
			hits["blackjack_2"] = true
		if win and dealer <= 20 and points == dealer + 1:
			hits["blackjack_3"] = true
		if loss and points == 20 and dealer == 21 and not dealer_natural:
			hits["blackjack_4"] = true
		if natural and dealer_natural and draw:
			hits["blackjack_5"] = true
		if doubles == 1 and win and cards >= 3 and points == 21:
			hits["blackjack_6"] = true
		if doubles == 2 and bust:
			hits["blackjack_7"] = true
		if doubles == 2 and draw and points == 20 and dealer == 20:
			hits["blackjack_8"] = true
		if soft and points == 18 and win and dealer <= 21:
			hits["blackjack_9"] = true
		if bust and dealer > 21:
			hits["blackjack_10"] = true
		if win and points == 21 and cards >= 5:
			hits["blackjack_11"] = true
		if previous == 1 and win and natural:
			hits["blackjack_12"] = true
		if doubles == 0 and win and soft and points == 17 and cards == 2 and dealer > 21:
			hits["club_blackjack_0"] = true
		if doubles == 0 and win and soft and points == 18 and cards >= 3 and dealer == 17 and event.get("opening_ace", false):
			hits["club_blackjack_2"] = true
		if doubles == 0 and win and cards >= 5 and points == 21 and dealer == 20:
			hits["club_blackjack_6"] = true
		if doubles == 0 and win and cards >= 3 and points <= 16 and dealer > 21:
			hits["club_blackjack_7"] = true
	elif game == "dice":
		var faces: Array = event.get("faces", [])
		if faces.size() != 4:
			return
		var sum := 0
		var frequency := {}
		for face in faces:
			sum += int(face)
			frequency[face] = int(frequency.get(face, 0)) + 1
		var unique := frequency.size()
		var pairs := unique == 2 and frequency.values().has(2)
		var triple := unique == 2 and frequency.values().has(3)
		var leopard := unique == 1
		var choice: String = event.choice
		next = -1 if leopard else (sum if win else 0)
		if win and sum == 13:
			hits["dice_0"] = true
		if win and sum == 15:
			hits["dice_1"] = true
		if win and sum == 14 and unique == 4:
			hits["dice_2"] = true
		if win and sum == 14 and pairs:
			hits["dice_3"] = true
		if win and sum == 14 and triple:
			hits["dice_4"] = true
		if leopard and loss:
			hits["dice_5"] = true
		if previous == 13 and win and sum == 15:
			hits["dice_6"] = true
		if previous == 15 and win and sum == 13:
			hits["dice_7"] = true
		if sum == 14 and choice != "tie" and loss:
			hits["dice_8"] = true
		if win and sum == 5:
			hits["dice_9"] = true
		if win and sum == 23:
			hits["dice_10"] = true
		if previous == 14 and win and sum == 7:
			hits["dice_11"] = true
		if previous == -1 and win and sum == 14:
			hits["dice_12"] = true
		if win and sum == 14 and faces.has(2) and faces.has(3) and faces.has(4) and faces.has(5):
			hits["club_dice_6"] = true
		if previous == 5 and win and sum == 14:
			hits["club_dice_7"] = true
		if win and sum == 14:
			hits["dice_any_tie"] = true
	elif game == "slots":
		var symbols: Array = event.get("symbols", [])
		if symbols.size() != 3:
			return
		var a := int(symbols[0])
		var b := int(symbols[1])
		var c := int(symbols[2])
		var triple := a == b and b == c
		var push: bool = event.result == "和"
		if win and triple:
			next = 20 + a
		elif push and a == b:
			next = 55 if a == 5 else 1
		elif push and a == c:
			next = 45 if a == 5 else 10 + a
		elif push and b == c and b == 5:
			next = 30
		elif loss and a != b and b != c and a != c:
			next = 4
		if push and a == c and a != b:
			hits["slots_0"] = true
		if push and b == 0 and c == 0 and a != 0:
			hits["slots_1"] = true
		if push and symbols.count(7) == 2 and symbols.has(6):
			hits["slots_2"] = true
		if loss and symbols.has(7) and symbols.has(6) and symbols.has(5):
			hits["slots_3"] = true
		if win and triple and a == 3:
			hits["slots_4"] = true
		if win and triple and a == 5:
			hits["slots_5"] = true
		if win and triple and a == 6:
			hits["slots_6"] = true
		if win and triple and a == 7:
			hits["slots_7"] = true
		if previous in [1, 55] and push and b == c and a != b:
			hits["slots_8"] = true
		if previous == 4 and win and triple:
			hits["slots_9"] = true
		if win and triple and (previous == 10 + a or (a == 5 and previous == 45)):
			hits["slots_10"] = true
		if push and previous >= 20 and symbols.count(previous - 20) == 2:
			hits["slots_11"] = true
		if (previous == 30 or previous == 45 or previous == 55) and loss and not symbols.has(5):
			hits["slots_12"] = true
		if previous == 23 and win and triple and a == 5:
			hits["club_slots_6"] = true
		if previous == 26 and push and a == 6 and c == 6 and b != 6:
			hits["club_slots_7"] = true
		if push and a == b and b != c:
			hits["slots_left"] = true
		if push and b == c and a != b:
			hits["slots_right"] = true
	elif game == "doudizhu":
		var landlord: bool = event.role == "landlord"
		var spring: bool = event.spring
		var anti: bool = event.anti_spring
		var bombs: int = event.bomb_count
		var bankrupt: bool = event.get("bankrupt", false)
		var counter_bomb: bool = event.get("counter_bomb", false)
		var last_kind: String = event.get("last_kind", "")
		var last_size: int = event.get("last_size", 0)
		var last_seat: int = event.get("last_seat", -1)
		next = (1 if landlord else 2) if loss else 0
		if loss and (spring or anti):
			next += 2
		if win and landlord and spring:
			hits["doudizhu_0"] = true
		if win and not landlord and anti:
			hits["doudizhu_1"] = true
		if win and landlord and last_kind == "straight" and last_size >= 6:
			hits["doudizhu_2"] = true
		if win and not landlord and last_seat != 0 and last_kind.begins_with("airplane"):
			hits["doudizhu_3"] = true
		if win and not landlord and counter_bomb:
			hits["doudizhu_4"] = true
		if win and last_seat == 0 and last_kind == "rocket" and last_size == 2:
			hits["doudizhu_5"] = true
		if win and not landlord and anti and bombs > 0:
			hits["doudizhu_6"] = true
		if loss and not landlord and spring and bombs == 0:
			hits["doudizhu_7"] = true
		if loss and landlord and anti and bombs >= 2:
			hits["doudizhu_8"] = true
		if previous in [1, 3] and win and not landlord and not anti:
			hits["doudizhu_9"] = true
		if previous in [2, 4] and win and landlord and not spring:
			hits["doudizhu_10"] = true
		if win and bombs > 0 and bankrupt:
			hits["doudizhu_11"] = true
		if previous in [3, 4] and win and not spring and not anti:
			hits["doudizhu_12"] = true
		if win and not landlord and last_seat > 0 and last_kind.begins_with("airplane") and event.get("player_straight", false):
			hits["club_doudizhu_0"] = true
		if win and landlord and spring and last_seat == 0 and last_kind == "pair_chain" and not event.get("player_explosive", true):
			hits["club_doudizhu_2"] = true
		if win and last_seat == 0 and event.get("no_single_finish", false):
			hits["club_doudizhu_6"] = true
		if win and last_seat == 0 and event.get("straight_and_plane", false):
			hits["club_doudizhu_7"] = true
	feats[last_key] = next + 1
	for scene in hits:
		var key: String = scene if scene.begins_with("club_") else "feat_" + scene
		feats[key] = 1
	for id in ROUTES:
		var route: Array = ROUTES[id]
		var step := clampi(int(feats.get(id, 0)), 0, route.size())
		if step < route.size() and hits.has(route[step]):
			feats[id] = step + 1
	profile["feats"] = feats

const ARCHIVED_ENTRIES := [
	["v2_0_0", "四排缺一", "四种玩法各完成一次真实结算", 60, "", "variety", 4, "综合", 1, false, "chips"],
	["v2_0_1", "存档点！", "跨过 36 次结算，成为大厅常客", 60, "", "participations", 36, "综合", 1, false, "chips"],
	["v2_0_2", "左右横跳", "任意三种玩法分别结算至少 12 次", 140, "", "balanced", 12, "综合", 2, false, "chips"],
	["v2_0_3", "你管这叫休息？", "累计完成 180 次真实结算", 140, "", "participations", 180, "综合", 2, false, "chips"],
	["v2_0_4", "这把真的最后一局", "四种玩法分别完成至少 30 次结算", 320, "", "all_balanced", 30, "综合", 3, false, "chips"],
	["v2_0_5", "高端局见", "在顶富场完成 12 次有效结算", 320, "", "feat.tier3", 12, "综合", 3, false, "chips"],
	["v2_0_6", "好家伙，四连发", "任一玩法连胜四局", 140, "", "best_streak", 4, "综合", 2, false, "chips"],
	["v2_0_7", "万事俱备", "累计完成 600 次真实结算", 320, "", "participations", 600, "综合", 3, false, "chips"],
	["v2_0_8", "老登的排班表", "在老手场完成 48 次有效结算", 320, "", "feat.tier2", 48, "综合", 3, false, "chips"],
	["v2_0_9", "差不多得了", "任一玩法连胜八局", 0, "", "best_streak", 8, "综合", 3, true, "chips"],
	["v2_0_10", "从中间做起", "在中级场完成 20 次有效结算", 140, "", "feat.tier1", 20, "综合", 2, false, "chips"],
	["v2_0_11", "全图点亮", "四种玩法分别完成至少 60 次结算", 320, "全图点亮", "all_balanced", 60, "综合", 3, false, "chips"],
	["v2_1_0", "软手硬气", "累计拿到 3 次天然 21 点", 60, "", "blackjack.naturals", 3, "21 点", 1, false, "chips"],
	["v2_1_1", "今日份的数字美学", "累计拿到 12 次天然 21 点", 140, "", "blackjack.naturals", 12, "21 点", 2, false, "chips"],
	["v2_1_2", "这也能和？", "与庄家累计打和 9 次", 60, "", "blackjack.draws", 9, "21 点", 1, false, "chips"],
	["v2_1_3", "稳如老狗", "累计赢下 28 手 21 点", 140, "", "blackjack.wins", 28, "21 点", 2, false, "chips"],
	["v2_1_4", "上桌再说", "累计结算 18 手 21 点", 60, "", "blackjack.count", 18, "21 点", 1, false, "chips"],
	["v2_1_5", "有点东西", "21 点连胜六手", 320, "", "blackjack.best_win_streak", 6, "21 点", 3, false, "chips"],
	["v2_1_6", "布豪，爆了", "累计出现 12 次爆牌", 0, "", "blackjack.busts", 12, "21 点", 1, true, "chips"],
	["v2_1_7", "双倍奉还", "加倍后获胜 8 手", 140, "", "feat.bj_double_win", 8, "21 点", 2, false, "chips"],
	["v2_1_8", "大脑超频", "超级加倍后获胜 4 手", 320, "", "feat.bj_super_win", 4, "21 点", 3, false, "chips"],
	["v2_1_9", "掉线式握手", "天然 21 点与庄家打和一次", 0, "", "feat.bj_natural_push", 1, "21 点", 3, true, "chips"],
	["v2_1_10", "一手一手来", "在 21 点中级场完成 24 手", 140, "", "feat.blackjack1", 24, "21 点", 2, false, "chips"],
	["v2_1_11", "二十一号常驻席", "在 21 点老手场完成 45 手", 320, "", "feat.blackjack2", 45, "21 点", 3, false, "chips"],
	["v2_1_12", "给庄家上强度", "累计获胜 120 手", 320, "给庄家上强度", "blackjack.wins", 120, "21 点", 3, false, "chips"],
	["v2_2_0", "摇匀了没", "完成 18 次猜大小结算", 60, "", "dice.count", 18, "猜大小", 1, false, "chips"],
	["v2_2_1", "卡在十四", "猜中两次和点", 60, "", "dice.sevens", 2, "猜大小", 1, false, "chips"],
	["v2_2_2", "你骰子真有眼", "猜中和点累计 10 次", 140, "", "dice.sevens", 10, "猜大小", 2, false, "chips"],
	["v2_2_3", "两头都尝过", "押大与押小分别猜中至少五次", 140, "", "feat.dice_both", 5, "猜大小", 2, false, "chips"],
	["v2_2_4", "连续剧更新", "连续猜中四次", 140, "", "dice.best_win_streak", 4, "猜大小", 2, false, "chips"],
	["v2_2_5", "连续剧大结局", "连续猜中七次", 0, "", "dice.best_win_streak", 7, "猜大小", 3, true, "chips"],
	["v2_2_6", "糟了，是豹子", "亲历一次四骰同点", 0, "", "feat.leopard", 1, "猜大小", 2, true, "chips"],
	["v2_2_7", "大小之间有门道", "累计猜中 32 次", 140, "", "dice.wins", 32, "猜大小", 2, false, "chips"],
	["v2_2_8", "听声不如看结果", "中级猜大小结算 24 局", 140, "", "feat.dice1", 24, "猜大小", 2, false, "chips"],
	["v2_2_9", "四骰观察员", "老手猜大小结算 45 局", 320, "", "feat.dice2", 45, "猜大小", 3, false, "chips"],
	["v2_2_10", "十四次十四", "猜中和点累计 14 次", 320, "", "dice.sevens", 14, "猜大小", 3, false, "chips"],
	["v2_2_11", "四骰长跑", "累计结算 240 局猜大小", 320, "四骰长跑", "dice.count", 240, "猜大小", 3, false, "chips"],
	["v2_3_0", "乐，原来没亏", "一转恰好取回本金", 0, "", "feat.slot_push", 1, "老虎机", 1, true, "chips"],
	["v2_3_1", "两个也算数", "累计 15 次恰好取回本金", 60, "", "feat.slot_push", 15, "老虎机", 1, false, "chips"],
	["v2_3_2", "三个一模一样", "收集 3 次三同", 60, "", "feat.slot_triple", 3, "老虎机", 1, false, "chips"],
	["v2_3_3", "再转一次，就一次", "累计完成 60 转", 140, "", "slots.count", 60, "老虎机", 2, false, "chips"],
	["v2_3_4", "含金量还在上涨", "三同累计出现 12 次", 140, "", "feat.slot_triple", 12, "老虎机", 2, false, "chips"],
	["v2_3_5", "皇冠有点重", "摇出一次三皇冠", 0, "", "feat.slot_crown", 1, "老虎机", 3, true, "chips"],
	["v2_3_6", "宝石警报", "摇出一次三钻石", 0, "", "feat.slot_gem", 1, "老虎机", 3, true, "chips"],
	["v2_3_7", "红红火火恍恍惚惚", "出现一次三个幸运 7", 320, "", "feat.slot_seven", 1, "老虎机", 3, false, "chips"],
	["v2_3_8", "有回音", "连续五转都有派彩，含返本", 140, "", "slots.best_streak", 5, "老虎机", 2, false, "chips"],
	["v2_3_9", "看盘很久了", "中级老虎机完成 35 转", 140, "", "feat.slots1", 35, "老虎机", 2, false, "chips"],
	["v2_3_10", "机台认得我", "老手老虎机完成 70 转", 320, "", "feat.slots2", 70, "老虎机", 3, false, "chips"],
	["v2_3_11", "转轮考古学家", "完成 350 次老虎机结算", 320, "转轮考古学家", "slots.count", 350, "老虎机", 3, false, "chips"],
	["v2_4_0", "你也来抢？", "以地主身份赢下 3 局", 30, "", "doudizhu.landlord_wins", 3, "斗地主", 1, false, "cash"],
	["v2_4_1", "队友是懂我的", "以农民身份赢下 6 局", 30, "", "doudizhu.farmer_wins", 6, "斗地主", 1, false, "cash"],
	["v2_4_2", "两面都能站", "地主与农民分别赢下至少 12 局", 70, "", "roles", 12, "斗地主", 2, false, "cash"],
	["v2_4_3", "春天来得太突然", "赢下一个自己一方的春天", 0, "", "feat.ddz_spring", 1, "斗地主", 2, true, "cash"],
	["v2_4_4", "反向春天", "以农民身份赢下反春", 0, "", "feat.ddz_anti", 1, "斗地主", 2, true, "cash"],
	["v2_4_5", "这把有点炸", "赢下一局出现过两次及以上炸弹的牌桌", 70, "", "feat.ddz_bombs", 1, "斗地主", 2, false, "cash"],
	["v2_4_6", "我牌都没捂热", "累计经历三次春天或反春的落败", 0, "", "feat.ddz_swept", 3, "斗地主", 2, true, "cash"],
	["v2_4_7", "不愧是我方队友", "以农民身份赢下 40 局", 160, "", "doudizhu.farmer_wins", 40, "斗地主", 3, false, "cash"],
	["v2_4_8", "帽子焊在头上", "以地主身份赢下 30 局", 160, "", "doudizhu.landlord_wins", 30, "斗地主", 3, false, "cash"],
	["v2_4_9", "继续，好戏在后头", "中级斗地主结算 25 局", 70, "", "feat.doudizhu1", 25, "斗地主", 2, false, "cash"],
	["v2_4_10", "别慌，问题不大", "老手斗地主结算 45 局", 160, "", "feat.doudizhu2", 45, "斗地主", 3, false, "cash"],
	["v2_4_11", "开麦结算", "累计完成 200 局斗地主", 160, "开麦结算", "doudizhu.count", 200, "斗地主", 3, false, "cash"],
]
