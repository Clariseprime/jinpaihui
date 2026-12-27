extends RefCounted

const Store = preload("res://scripts/account_store.gd")

# 路由索引只保留当前登录令牌。旧版已绑定的档位仍归原账号。
static func load_index(path: String) -> Dictionary:
	var record := Store.first_valid(path, func(d): return d.get("user") is String and d.get("token") is String and d.get("hash") is String and (d.get("version") is int or d.get("version") is float) and d.get("profiles",{}) is Dictionary)
	var data: Dictionary = record.get("data",{"user":"","token":"","hash":"","version":-1})
	if not data.has("original"):
		data.original = data.user
		data.profiles = {}
	if record.get("backup",false):
		data.token = ""
	return data

# 登录响应中的稳定 ID 关联旧档位，规范用户名仅用于显示。保留旧文件路径。
static func select(previous: Dictionary, user: String, token: String, uid := "", entered := "") -> Dictionary:
	var profiles: Dictionary = previous.get("profiles",{}).duplicate(true)
	if previous.user != "":
		var old_slot := str(previous.get("slot",previous.user))
		profiles[old_slot] = {"hash":previous.hash,"version":previous.version,"synced":previous.get("synced",0),"uid":str(previous.get("uid",""))}
	var slot := user
	if uid != "" and user != "":
		# 老版可能按规范化前的输入保存。已归属其他 ID 的同名档不可复用。
		if not profiles.has(user) and entered != "" and profiles.has(entered):
			slot = entered
		var owner := str(profiles.get(slot,{}).get("uid",""))
		if owner != "" and owner != uid:
			slot = "id/" + uid.sha256_text()
		for key in profiles:
			if profiles[key] is Dictionary and profiles[key].get("uid","") == uid:
				slot = key
				break
	var meta: Dictionary = profiles.get(slot,{})
	return {"user":user,"uid":uid,"slot":slot,"token":token,"original":previous.get("original",""),"profiles":profiles,
		"hash":meta.get("hash",""),"version":meta.get("version",-1),"synced":meta.get("synced",0)}

static func route(account, data: Dictionary) -> void:
	var slot := str(data.get("slot",data.user))
	if slot == data.original:
		return
	# 不将用户名用作文件路径。访客、自动档和手动档分别隔离。
	var tag := ("jph/account/" + slot).sha256_text()
	account.storage_path += "." + tag
	account.manual_storage_path += "." + tag

static func persist_switch(path: String, data: Dictionary) -> bool:
	if not Store.write(path,data):
		return false
	# 覆盖旧令牌备份，备用索引从不自动登录。
	var backup := data.duplicate(true)
	backup.token = ""
	var file := FileAccess.open(path + ".bak",FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(backup))
		file.close()
	return true
