extends SceneTree

const Growth = preload("res://scripts/identity_growth.gd")
const Profile = preload("res://scripts/player_profile.gd")
const Wallet = preload("res://scripts/blackjack_session.gd")
var failures := 0
var checks := 0
var persisted: Dictionary = {}
var policy := {"remind":2, "review":3, "demote":4, "recover":2,
	"rules":[
		{"cash":100,"chips":400,"count":2,"stage_count":2,"cash_wagered":20,"chips_wagered":80},
		{"cash":200,"chips":800,"count":4,"stage_count":2,"cash_wagered":40,"chips_wagered":160},
		{"cash":300,"chips":1200,"count":6,"stage_count":2,"cash_wagered":60,"chips_wagered":240}]}

func expect(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error("IDENTITY FAIL " + message)

func event(id: String, tier: int = 0, game: String = "blackjack") -> Dictionary:
	return {"type":"settlement", "event_id":id, "tier":tier, "game":game,
		"player":true, "completed":true, "wager":40}

func write_memory(value: Dictionary) -> bool:
	persisted = value.duplicate(true)
	return true

func advance(wallet: Dictionary, action: Dictionary) -> Dictionary:
	var result := Growth.commit(wallet, action, policy, write_memory)
	expect(result.ok, "transaction " + str(action))
	return result.get("snapshot", wallet)

func _initialize() -> void:
	var wallet := {"cash_balance":150, "balance":400, "diamond_balance":10000,
		"player_profile":Profile.fresh(), "identity_profile":Growth.fresh()}
	var original := wallet.duplicate(true)
	var failed := Growth.commit(wallet, event("failed"), policy, func(_value): return false)
	expect(not failed.ok and failed.reason == "save_failed" and wallet == original, "save failure leaves wallet and receipt unchanged")
	var path := OS.get_temp_dir().path_join("jph-identity-%s.json" % OS.get_process_id())
	var disk := Growth.commit(wallet, event("disk"), policy, func(value): return Wallet.write_snapshot(path, value))
	expect(disk.ok, "atomic writer accepts isolated snapshot")
	if not disk.ok:
		quit(1)
		return
	var reloaded: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	expect(reloaded is Dictionary and Growth.valid(reloaded.identity_profile), "disk JSON roundtrip")
	expect(not Growth.propose(reloaded, event("disk"), policy).ok, "receipt survives disk reload")
	wallet = advance(wallet, event("a"))
	expect(wallet.identity_profile.chips_wagered == 40 and wallet.identity_profile.cash_wagered == 0, "chips remain separate")
	wallet = advance(wallet, event("b"))
	expect(wallet.identity_profile.tickets.get("1") == "available", "real participation grants ticket")
	expect(not Growth.propose(wallet, event("b"), policy).ok, "duplicate event rejected")
	var npc := event("npc")
	npc.player = false
	expect(not Growth.propose(wallet, npc, policy).ok, "NPC settlement rejected")
	var canceled := event("canceled")
	canceled.completed = false
	expect(not Growth.propose(wallet, canceled, policy).ok, "unfinished settlement rejected")
	var before_application := wallet.duplicate(true)
	wallet.cash_balance = 0
	wallet.balance = 0
	wallet = advance(wallet, {"type":"apply"})
	expect(wallet.identity_profile.current == 0 and wallet.identity_profile.applications["1"] == "returned" and wallet.identity_profile.tickets["1"] == "available", "insufficient current assets returns ticket")
	expect(wallet.diamond_balance == 10000, "diamonds do not substitute cash")
	wallet.cash_balance = 150
	wallet.balance = 400
	wallet = advance(wallet, {"type":"apply"})
	expect(wallet.identity_profile.current == 1 and wallet.cash_balance == 150, "certification does not debit principal")
	expect(wallet.identity_profile.tickets["1"] == "used", "ticket consumed once")
	expect(not Growth.propose(wallet, {"type":"apply"}, policy).ok, "cannot apply repeatedly or skip level")
	expect(Growth.visible_tiers(wallet.identity_profile) == [0,1], "only certified tiers visible")
	expect(not Growth.can_enter(wallet.identity_profile,"doudizhu",1,{"cash_balance":0,"balance":10000,"diamond_balance":999},100), "chips cannot satisfy cash table")
	expect(not Growth.can_enter(wallet.identity_profile,"slots",1,{"cash_balance":150,"balance":0,"diamond_balance":0},100), "cash cannot satisfy chip table")
	expect(not Growth.can_enter(wallet.identity_profile,"doudizhu",2,wallet,1), "direct high-tier entry blocked")
	wallet = advance(wallet, event("low-1"))
	wallet = advance(wallet, event("low-2"))
	expect(wallet.identity_profile.notice == "reminder", "reminder counts settlements")
	wallet = advance(wallet, {"type":"refresh"})
	expect(wallet.identity_profile.low_count == 2, "page refresh and elapsed time do not count")
	wallet = advance(wallet, event("own",1,"doudizhu"))
	expect(wallet.identity_profile.low_count == 0 and wallet.identity_profile.cash_wagered == 40, "own-tier play resets review and records cash separately")
	for i in 4:
		wallet = advance(wallet, event("demote-" + str(i)))
		if i == 2: expect(wallet.identity_profile.notice == "review", "review before demotion")
	expect(wallet.identity_profile.current == 0 and wallet.identity_profile.highest == 1, "one-level demotion retains highest")
	expect(wallet.cash_balance == 150 and wallet.diamond_balance == 10000, "demotion retains currencies")
	var manual := Growth.manual_candidate(before_application, wallet)
	expect(manual.identity_profile == wallet.identity_profile, "manual rewind preserves latest demotion and receipts")
	expect(not Growth.propose(manual, event("a"), policy).ok, "manual rewind cannot recount old event")
	wallet = advance(wallet, event("recovery-1"))
	expect(not wallet.identity_profile.tickets.has("1"), "no premature recovery ticket")
	wallet = advance(wallet, event("recovery-2"))
	wallet = advance(wallet, {"type":"apply"})
	expect(wallet.identity_profile.current == 1, "recovery preserves long-term growth")
	var public := Growth.public_view(wallet.identity_profile)
	for hidden in ["rules","cash_wagered","chips_wagered","tiers","score","count"]:
		expect(not public.has(hidden), "public view hides " + hidden)
	var old := {"cash_balance":800,"balance":12000,"diamond_balance":0,"player_profile":Profile.fresh()}
	Profile.record(old.player_profile,"blackjack",{"stake":100,"returned":0,"result":"输"})
	var migrated := Growth.migrate(old)
	expect(not migrated.is_empty() and migrated.identity_profile.count == 1 and migrated.identity_profile.chips_wagered == 100, "legacy trustworthy count and wager imported")
	expect(migrated.identity_profile.tiers == [0,0,0,0] and migrated.identity_profile.migration.unknown_tier_count == 1, "unknown history not fabricated")
	expect(Growth.migrate(migrated) == migrated and not old.has("identity_profile"), "migration repeatable without mutating source")
	var corrupt := wallet.duplicate(true)
	corrupt.identity_profile.current = 4
	expect(not Growth.propose(corrupt,{"type":"refresh"},policy).ok, "corrupt state refused")
	var overflow := wallet.duplicate(true)
	overflow.identity_profile.chips_wagered = Growth.MAX_INTEGER
	expect(not Growth.propose(overflow,event("overflow"),policy).ok, "overflow rejected")
	expect(not Growth.propose(wallet,event("missing-policy"),{}).ok, "no unapproved default policy")
	var journey := {"cash_balance":1000,"balance":0,"diamond_balance":0,"identity_profile":Growth.fresh()}
	for tier in 3:
		for i in 2: journey = advance(journey, event("journey-%d-%d" % [tier,i],tier,"doudizhu"))
		journey = advance(journey, {"type":"apply"})
		expect(journey.identity_profile.current == tier + 1, "cash-only player advances without forced other games")
	expect(Growth.visible_tiers(journey.identity_profile) == [0,1,2,3], "all four tiers after final certification")
	expect(journey.identity_profile.cash_wagered == 240 and journey.identity_profile.chips_wagered == 0, "cash journey does not fabricate chips")
	var cash_snapshot := journey.duplicate(true)
	journey.cash_balance = 0
	journey = advance(journey, {"type":"refresh"})
	expect(journey.identity_profile.current == 3, "low balance alone never demotes")
	expect(not Growth.can_enter(journey.identity_profile,"doudizhu",3,journey,10), "certified player still needs actual entry money")
	expect(cash_snapshot.cash_balance == 1000, "candidate transitions do not mutate original")
	var no_growth := {"cash_balance":Growth.MAX_INTEGER,"balance":Growth.MAX_INTEGER,"diamond_balance":0,"identity_profile":Growth.fresh()}
	no_growth = advance(no_growth, {"type":"refresh"})
	expect(no_growth.identity_profile.current == 0 and no_growth.identity_profile.tickets.is_empty(), "funds and exchange alone cannot skip experience")
	print("IDENTITY_GROWTH checks=",checks," failures=",failures," isolated=true production_policy=false")
	quit(1 if failures else 0)
