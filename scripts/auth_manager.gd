extends Node

signal auth_changed()

const SAVE_FILE: String = "user://accounts_db.json"
const LS_KEY: String = "ra2_horizon_auth_v1"

var accounts: Dictionary = {}
var current_user: String = ""


func _ready() -> void:
	_load_db()
	_ensure_default_admin()


func _ensure_default_admin() -> void:
	if not accounts.has("admin"):
		accounts["admin"] = {
			"username": "admin",
			"pass_hash": _hash_pw("1234"),
			"alt_hash": _hash_pw("admin1234"),
			"display_name": "ผู้บัญชาการสูงสุด (ADMIN)",
			"role": "admin",
			"wins": 0,
			"losses": 0,
			"last_map": 0,
			"last_diff": 1,
			"last_credits": 5000
		}
		_save_db()


func _hash_pw(pw: String) -> String:
	return ("ra2_salt_" + pw.strip_edges()).sha256_text()


func is_logged_in() -> bool:
	return current_user != "" and accounts.has(current_user)


func is_admin() -> bool:
	if not is_logged_in():
		return false
	return str(accounts[current_user].get("role", "player")) == "admin"


func get_profile() -> Dictionary:
	if is_logged_in():
		return accounts[current_user]
	return {}


func login(username: String, password: String, remember: bool = true) -> Dictionary:
	var u_key: String = username.strip_edges().to_lower()
	if u_key.is_empty() or password.strip_edges().is_empty():
		return {"ok": false, "msg": "กรุณากรอกชื่อผู้ใช้และรหัสผ่าน"}
	if not accounts.has(u_key):
		return {"ok": false, "msg": "ไม่พบบัญชี '%s' กรุณากดสมัครสมาชิกใหม่" % u_key}

	var acc: Dictionary = accounts[u_key]
	var h: String = _hash_pw(password)
	var ok_pw: bool = (h == str(acc.get("pass_hash", ""))) or (h == str(acc.get("alt_hash", "")))
	if not ok_pw:
		return {"ok": false, "msg": "รหัสผ่านไม่ถูกต้อง!"}

	current_user = u_key
	if remember:
		_save_db()
	else:
		_save_db_without_session()
	auth_changed.emit()
	return {"ok": true, "msg": "เข้าสู่ระบบสำเร็จ! ยินดีต้อนรับ %s" % str(acc.get("display_name", u_key))}


func register(username: String, password: String, display_name: String = "") -> Dictionary:
	var u_key: String = username.strip_edges().to_lower()
	var pw_clean: String = password.strip_edges()
	if u_key.length() < 3:
		return {"ok": false, "msg": "ชื่อผู้ใช้ต้องมีอย่างน้อย 3 ตัวอักษร"}
	if pw_clean.length() < 4:
		return {"ok": false, "msg": "รหัสผ่านต้องมีอย่างน้อย 4 ตัวอักษร"}
	if accounts.has(u_key):
		return {"ok": false, "msg": "ชื่อผู้ใช้ '%s' มีอยู่ในระบบแล้ว" % u_key}

	var d_name: String = display_name.strip_edges()
	if d_name.is_empty():
		d_name = username.strip_edges()

	accounts[u_key] = {
		"username": u_key,
		"pass_hash": _hash_pw(pw_clean),
		"display_name": d_name,
		"role": "player",
		"wins": 0,
		"losses": 0,
		"last_map": 0,
		"last_diff": 1,
		"last_credits": 5000
	}
	current_user = u_key
	_save_db()
	auth_changed.emit()
	return {"ok": true, "msg": "สมัครสมาชิกและเข้าสู่ระบบเรียบร้อย!"}


func logout() -> void:
	current_user = ""
	_save_db()
	auth_changed.emit()


func record_match_result(victory: bool) -> void:
	if not is_logged_in():
		return
	var acc: Dictionary = accounts[current_user]
	if victory:
		acc["wins"] = int(acc.get("wins", 0)) + 1
	else:
		acc["losses"] = int(acc.get("losses", 0)) + 1
	_save_db()


func save_preferences(map_idx: int, ai_diff: int, start_credits: int) -> void:
	if not is_logged_in():
		return
	var acc: Dictionary = accounts[current_user]
	acc["last_map"] = map_idx
	acc["last_diff"] = ai_diff
	acc["last_credits"] = start_credits
	_save_db()


func _save_db() -> void:
	_write_payload({"current_user": current_user, "accounts": accounts})


func _save_db_without_session() -> void:
	_write_payload({"current_user": "", "accounts": accounts})


func _write_payload(payload: Dictionary) -> void:
	var raw_json: String = JSON.stringify(payload)
	var f := FileAccess.open(SAVE_FILE, FileAccess.WRITE)
	if f != null:
		f.store_string(raw_json)
		f.close()

	if OS.has_feature("web"):
		# Store base64 of the UTF-8 JSON. (The old code stored atob(...), a Latin-1 byte string,
		# which corrupted Thai text a little more on every save/load round trip.)
		var b64: String = Marshalls.utf8_to_base64(raw_json)
		JavaScriptBridge.eval("try{ localStorage.setItem('%s', 'b64:%s'); }catch(e){}" % [LS_KEY, b64])


# Undo repeated "UTF-8 bytes read as Latin-1" corruption from older saves.
static func _repair_mojibake(text: String) -> String:
	var cur: String = text
	for _i in range(12):
		var bytes := PackedByteArray()
		var ok: bool = true
		for i in range(cur.length()):
			var code: int = cur.unicode_at(i)
			if code > 255:
				ok = false
				break
			bytes.append(code)
		if not ok:
			break
		var dec: String = bytes.get_string_from_utf8()
		if dec.is_empty() or dec == cur or dec.length() >= cur.length():
			break
		cur = dec
	return cur


static func _clean_name(n: String) -> String:
	var fixed: String = _repair_mojibake(n)
	# Still garbage (e.g. lost bytes)? fall back to something readable
	if fixed.count("Ã") + fixed.count("Â") > 2:
		return ""
	return fixed.left(32)


func _load_db() -> void:
	var raw_json: String = ""
	if OS.has_feature("web"):
		var res = JavaScriptBridge.eval("try{ localStorage.getItem('%s') || ''; }catch(e){ ''; }" % LS_KEY)
		raw_json = str(res)
		if raw_json.begins_with("b64:"):
			raw_json = Marshalls.base64_to_utf8(raw_json.substr(4))
		else:
			raw_json = _repair_mojibake(raw_json)

	if raw_json.is_empty() and FileAccess.file_exists(SAVE_FILE):
		raw_json = FileAccess.get_file_as_string(SAVE_FILE)

	if raw_json.is_empty():
		return

	var parsed = JSON.parse_string(raw_json)
	if typeof(parsed) == TYPE_DICTIONARY:
		var dict: Dictionary = parsed
		if typeof(dict.get("accounts")) == TYPE_DICTIONARY:
			accounts = dict["accounts"]
			for k in accounts.keys():
				var acc: Dictionary = accounts[k]
				var nm: String = _clean_name(str(acc.get("display_name", "")))
				if k == "admin" and nm == "":
					nm = "ผู้บัญชาการสูงสุด (ADMIN)"
				acc["display_name"] = nm if nm != "" else str(k)
		var saved_u: String = str(dict.get("current_user", ""))
		if saved_u != "" and accounts.has(saved_u):
			current_user = saved_u
