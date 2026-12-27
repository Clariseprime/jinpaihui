extends RefCounted

const Rules = preload("res://scripts/cloud_rules.gd")
const Tx = preload("res://scripts/wallet_transaction.gd")

static func stale(c, generation: int) -> bool:
	return generation != c.epoch or not is_instance_valid(c.wallet) or not is_instance_valid(c.app) or c.app.closing

# 先刷新能力。不能因请求失败或开关切换，在同一次领取中改为本地加钱。
static func redeem(c, id: String, generation: int) -> String:
	var cfg: Dictionary = await c.get_config()
	if stale(c,generation):
		return "当前账号已变更"
	if not c._ok(cfg) or not cfg.body.get("activities") is Array:
		return "活动配置不可用，请稍后重试"
	var caps: Variant = cfg.body.get("capabilities",{})
	if not caps is Dictionary or not caps.get("server_claim",false) is bool:
		return "活动服务配置异常"
	c.config = cfg.body
	if not caps.get("server_claim",false):
		return c.claim(id)
	c.server_required = true
	if not c.events().any(func(row): return str(row.id) == id):
		return "活动未开始或已结束"
	# 先刷出尚处于防抖窗口的存档，领奖时不能上传旧版本。
	if c.due >= 0 or Rules.digest(c.snapshot) != c.state.hash:
		await c._sync()
	if stale(c,generation) or not c.verified or c.busy or c.due >= 0 or c.state.token == "":
		return "请完成存档同步后再领取"
	var rev := int(c.state.version)
	var body := {"activity_id":id,"version":rev}
	c.status = "正在核对领取记录…"
	var repaired := false
	# 最多一次版本重试和一次旧余额类型修复。
	for attempt in 3:
		var reply: Dictionary = await c._request("claim",HTTPClient.METHOD_POST,body,true)
		if stale(c,generation):
			return "当前账号已变更"
		var data: Dictionary = reply.body
		if c._ok(reply) and data.get("ok") == true and str(data.get("activity_id","")) == id and Rules.integer(data.get("version")) and Rules.integer(data.get("balance")) and data.get("already_claimed") is bool:
			if not data.already_claimed and int(data.version) == rev + 1 and c.due < 0:
				return apply_reward(c,id,int(data.balance),int(data.version),false)
			break
		if reply.code == 429:
			c.status = data.detail
			return c.status
		if reply.code == 403 and data.get("detail") == "账号已停用":
			c._retry(403)
			return c.status
		if reply.code == 401:
			c._retry(401)
			return "登录已失效"
		if reply.code in [403,404,422,500]:
			c.refresh_at = 0
			c.status = "领取未完成"
			var detail := str(data.get("code",data.get("detail",data.get("error",""))))
			# 旧客户端回写过 22000.0 这样的整数值。仅当云端版本及整档一致时
			# 重写一次数字类型，真实小数、负数和超限值一律不修正。
			if reply.code == 422 and detail == "invalid_balance" and not repaired and attempt < 2 and c.due < 0:
				var check: Dictionary = await c.get_save()
				if stale(c,generation):
					return "当前账号已变更"
				var original: Variant = check.body.get("data")
				if c._ok(check) and check.body.get("version") == rev and original is Dictionary and Rules.integer(original.get("balance")) and c.due < 0 and Rules.digest(original) == c.state.hash and c.wallet._valid_manual_snapshot(original):
					var fixed: Dictionary = await c.put_save(original,rev)
					if stale(c,generation):
						return "当前账号已变更"
					if c._ok(fixed) and Rules.integer(fixed.body.get("version")) and int(fixed.body.version) > rev and c.due < 0:
						rev = int(fixed.body.version)
						c._ack(rev,original)
						repaired = true
						body.version = rev
						continue
					c._retry(fixed.code)
					return "存档有变化，请完成同步后再领取"
			match detail:
				"activity_not_started": return "活动尚未开始"
				"activity_ended": return "活动已结束"
				"invalid_balance","balance_overflow": return "账户余额异常，未发放奖励"
				"config_error": return "活动奖励配置异常，暂时无法领取"
			match reply.code:
				403: return "服务端领奖暂未开放"
				404: return "活动不存在"
				422: return "活动时间或账户余额不满足领取条件"
				500: return "发奖服务暂不可用，请稍后重试"
		if attempt >= 1 and not repaired:
			break
		if reply.code == 409:
			# save_not_initialized 也必须经由完整快照同步，禁止只提交余额和凭证。
			await c._sync()
			if stale(c,generation) or c.due >= 0 or c.busy or not c.verified:
				return "存档有变化，请回到大厅完成同步"
			if id in c.wallet.claimed:
				return "已领取"
			rev = int(c.state.version)
			body.version = rev
		elif reply.code != 0:
			break
	# 响应丢失或重复领取时必须回读。其他设备还改了牌局时走整档恢复。
	var read: Dictionary = await c.get_save()
	if stale(c,generation):
		return "当前账号已变更"
	if c._ok(read) and Rules.integer(read.body.get("version")) and int(read.body.version) >= rev and read.body.get("data") is Dictionary:
		var remote: Dictionary = read.body.data
		if remote.get("claimed") is Array and id in remote.claimed and Rules.integer(remote.get("balance")) and c.due < 0:
			var expected: Dictionary = c.snapshot.duplicate(true)
			expected.balance = remote.balance
			expected.claimed.append(id)
			if Rules.digest(expected) == Rules.digest(remote):
				return apply_reward(c,id,int(remote.balance),int(read.body.version),true)
	c.verified = false
	c._retry(read.code)
	return "正在核对云档，请回大厅查看结果"

static func apply_reward(c,id: String,balance: int,version: int,repeat: bool) -> String:
	var amount := balance - int(c.wallet.balance)
	var ids: Array = c.wallet.claimed.duplicate()
	if id not in ids:
		ids.append(id)
	# 使用服务端绝对余额，禁止再次叠加配置中的奖励金额。
	if not Tx.commit(c.wallet,{"balance":balance,"claimed":ids}):
		c.verified = false
		c._retry(0)
		return "服务器已处理，本地保存失败，正在重新同步"
	c.due = -1
	c._ack(version,c.snapshot)
	if repeat:
		return "已领取，余额已核对"
	if amount > 0:
		c.wallet.currency_rewarded.emit("chips",amount)
	return "领取成功 · 当前 %d 筹码" % balance
