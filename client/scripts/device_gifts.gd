extends RefCounted

const REWARDS := {}

static func directory(wallet: Node) -> String:
	if wallet.gift_directory != "":
		return wallet.gift_directory
	if not wallet.persistence:
		return ""
	return ""

static func redeem(wallet: Node, input: String) -> String:
	var code := input.strip_edges().to_lower()
	if not REWARDS.has(code):
		return "兑换码无效，请核对后重试"
	var root := directory(wallet)
	if wallet.has_meta(&"cloud_reward_lock"):
		return "在线奖励正在同步，请稍候"
	if root.is_empty() or wallet.save_blocked:
		return "设备或存档暂不可用"
	var key := code.sha256_text()
	var pending := root.path_join(key + ".pending")
	if wallet.gift_receipts.has(key) or DirAccess.dir_exists_absolute(root.path_join(key)):
		return "本机已经领取过此兑换码"
	if DirAccess.make_dir_recursive_absolute(root) != OK:
		return "无法保存本机领取记录"
	if DirAccess.make_dir_absolute(pending) != OK:
		return "本机有一笔兑换待恢复，请重新启动游戏"
	if DirAccess.dir_exists_absolute(root.path_join(key)):
		DirAccess.remove_absolute(pending)
		return "本机已经领取过此兑换码"
	return credit(wallet, code, root)

static func credit(wallet: Node, code: String, root: String) -> String:
	var key := code.sha256_text()
	var pending := root.path_join(key + ".pending")
	var reward: Dictionary = REWARDS[code]
	if not wallet.gift_receipts.has(key):
		if int(reward.diamonds) > 9007199254740991 - int(wallet.diamond_balance) or int(reward.cash) > 9007199254740991 - int(wallet.cash_balance):
			DirAccess.remove_absolute(pending)
			return "奖励超过当前余额上限"
		wallet.diamond_balance += int(reward.diamonds)
		wallet.cash_balance += int(reward.cash)
		wallet.gift_receipts[key] = true
		if not wallet.save_state():
			wallet.diamond_balance -= int(reward.diamonds)
			wallet.cash_balance -= int(reward.cash)
			wallet.gift_receipts.erase(key)
			DirAccess.remove_absolute(pending)
			return "存档失败，奖励未发放"
		wallet.changed.emit()
		if int(reward.cash) > 0:
			wallet.currency_rewarded.emit("cash", int(reward.cash))
		if int(reward.diamonds) > 0:
			wallet.currency_rewarded.emit("diamonds", int(reward.diamonds))
	# A crash after saving the wallet leaves a pending marker. The receipt makes replay idempotent.
	DirAccess.rename_absolute(pending, root.path_join(key))
	return ""

static func recover(wallet: Node) -> void:
	var root := directory(wallet)
	if root.is_empty():
		return
	for code: String in REWARDS:
		var key := code.sha256_text()
		if DirAccess.dir_exists_absolute(root.path_join(key + ".pending")) and not DirAccess.dir_exists_absolute(root.path_join(key)):
			credit(wallet, code, root)
