extends SceneTree

const Wallet = preload("res://scripts/blackjack_session.gd")
const Profile = preload("res://scripts/player_profile.gd")
var failures := 0
var checks := 0

func expect(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error("WELCOME FAIL " + message)

func _initialize() -> void:
	var wallet := Wallet.new()
	wallet.persistence = false
	wallet.open_betting()
	wallet.cash_balance = 800
	var initial := wallet.snapshot().duplicate(true)
	expect(not wallet.player_profile.welcome_complete, "fresh profile requires a name")
	for value in ["", "   ", "1234567890123", "名字\n换行", "x\u200by", "x\u202ey"]:
		expect(not Profile.valid_nickname(value), "invalid nickname rejected")
	for value in ["星河来客", "Alice_07", "王", "123456789012"]:
		expect(Profile.valid_nickname(value), "supported name accepted")
	var legacy: Dictionary = initial.player_profile.duplicate(true)
	legacy.erase("nickname")
	legacy.erase("welcome_complete")
	var migrated: Dictionary = Profile.upgrade(legacy)
	expect(migrated.welcome_complete and migrated.nickname == "玩家", "legacy player skips first-time form")
	expect(not legacy.has("welcome_complete"), "legacy source not modified")
	var legacy_named := legacy.duplicate(true)
	legacy_named["nickname"] = "老朋友"
	expect(Profile.upgrade(legacy_named).nickname == "老朋友", "legacy custom nickname retained")
	legacy_named.nickname = "这是一位在旧存档中已经拥有长昵称的宾客"
	var long_legacy: Dictionary = Profile.upgrade(legacy_named)
	expect(Profile.valid(long_legacy) and long_legacy.nickname == legacy_named.nickname, "legacy long nickname preserved without invalidating save")
	wallet.persistence = true
	var prefix := OS.get_temp_dir().path_join("jph-welcome-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	wallet.storage_path = prefix.path_join("missing/save.json")
	var old_profile: Dictionary = wallet.player_profile.duplicate(true)
	expect(not wallet.complete_welcome("星河来客").is_empty(), "write failure reported")
	expect(wallet.player_profile == old_profile, "nickname and completion roll back together")
	wallet.save_blocked = true
	expect(not wallet.complete_welcome("星河来客").is_empty(), "blocked save cannot complete onboarding")
	wallet.save_blocked = false
	wallet.storage_path = prefix + "-save.json"
	wallet.manual_storage_path = prefix + "-manual.json"
	expect(Wallet.write_snapshot(wallet.manual_storage_path,initial), "isolated old manual slot written")
	expect(wallet.complete_welcome("  星河来客  ").is_empty(), "valid name commits")
	expect(wallet.player_profile.nickname == "星河来客" and wallet.player_profile.welcome_complete, "trimmed name and completion committed together")
	var persisted: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(wallet.storage_path))
	var restored := Wallet.new()
	expect(restored.restore(persisted), "full wallet snapshot reloads")
	expect(restored.player_profile.nickname == "星河来客" and restored.player_profile.welcome_complete, "relaunch does not ask again")
	expect(restored.balance == initial.balance and restored.cash_balance == initial.cash_balance and restored.diamond_balance == initial.diamond_balance, "funds survive welcome")
	expect(wallet.complete_welcome("另一个名字").is_empty() and wallet.player_profile.nickname == "星河来客", "duplicate completion cannot rename player")
	expect(wallet.load_manual_slot(), "old manual slot loads")
	var rewound: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(wallet.storage_path))
	expect(rewound.player_profile.nickname == "星河来客" and rewound.player_profile.welcome_complete, "manual rewind cannot undo welcome")
	var oldest := initial.duplicate(true)
	oldest.erase("player_profile")
	expect(restored.restore(oldest) and restored.player_profile.welcome_complete, "pre-profile legacy save skips naming")
	for path in [wallet.storage_path, wallet.storage_path + ".bak", wallet.manual_storage_path]:
		DirAccess.remove_absolute(path)
	wallet.free()
	restored.free()
	print("WELCOME_SAVE checks=",checks," failures=",failures," isolated=true")
	quit(1 if failures else 0)
