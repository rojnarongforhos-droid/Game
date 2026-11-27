extends Node

signal status_changed(message: String, is_connected: bool)
signal match_started(map_seed: int, local_team: int)
signal remote_command_received(cmd: Dictionary)
signal peer_disconnected_notice()

enum Mode {
	SINGLEPLAYER,
	WEB_P2P,
	DESKTOP_ENET
}

var current_mode: Mode = Mode.SINGLEPLAYER
var is_host: bool = true
var local_team: int = 1
var room_code: String = ""
var map_seed: int = 1001
var selected_map_id: int = 0
var _web_connected_notified: bool = false
var _enet_peer: ENetMultiplayerPeer = null
const DEFAULT_PORT: int = 7777


func _ready() -> void:
	multiplayer.peer_connected.connect(_on_enet_peer_connected)
	multiplayer.peer_disconnected.connect(_on_enet_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_enet_connected_ok)
	multiplayer.connection_failed.connect(_on_enet_connection_failed)


func is_web_runtime() -> bool:
	return OS.has_feature("web")


func reset_network() -> void:
	_web_connected_notified = false
	if _enet_peer != null:
		multiplayer.multiplayer_peer = null
		_enet_peer = null
	if is_web_runtime():
		JavaScriptBridge.eval("if(window.RA2PeerBridge){ window.RA2PeerBridge.reset(); }")
	current_mode = Mode.SINGLEPLAYER
	is_host = true
	local_team = 1


func start_singleplayer() -> void:
	reset_network()
	current_mode = Mode.SINGLEPLAYER
	is_host = true
	local_team = 1
	map_seed = int(Time.get_unix_time_from_system()) % 900000 + 1000
	match_started.emit(map_seed, local_team)


func generate_room_code() -> String:
	var chars := "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var code := ""
	for i in range(6):
		code += chars[rng.randi_range(0, chars.length() - 1)]
	return code


func host_room(custom_port: int = DEFAULT_PORT) -> String:
	reset_network()
	is_host = true
	local_team = 1
	map_seed = int(Time.get_unix_time_from_system()) % 900000 + 1000

	if is_web_runtime():
		current_mode = Mode.WEB_P2P
		room_code = generate_room_code()
		var js_cmd := "window.RA2PeerBridge ? (window.RA2PeerBridge.host('%s'), 'ok') : 'missing'" % room_code
		var res = JavaScriptBridge.eval(js_cmd)
		if str(res) == "missing":
			status_changed.emit("ไม่พบโมดูล WebRTC P2P บนหน้าเว็บ", false)
		else:
			status_changed.emit("กำลังรอเพื่อนใส่รหัสห้อง: %s" % room_code, false)
		return room_code
	else:
		current_mode = Mode.DESKTOP_ENET
		_enet_peer = ENetMultiplayerPeer.new()
		var err := _enet_peer.create_server(custom_port, 1)
		if err != OK:
			status_changed.emit("เปิดพอร์ต %d ไม่สำเร็จ (Error %d)" % [custom_port, err], false)
			return ""
		multiplayer.multiplayer_peer = _enet_peer
		room_code = "127.0.0.1:%d" % custom_port
		status_changed.emit("เปิดห้อง LAN สำเร็จ! ให้เพื่อนต่อ IP เครื่องคุณ พอร์ต %d" % custom_port, false)
		return room_code


func join_room(target_code_or_ip: String, custom_port: int = DEFAULT_PORT) -> void:
	reset_network()
	is_host = false
	local_team = 2
	var cleaned := target_code_or_ip.strip_edges()

	if is_web_runtime():
		current_mode = Mode.WEB_P2P
		room_code = cleaned.to_upper()
		if room_code.is_empty():
			status_changed.emit("กรุณากรอกรหัสห้อง 6 หลัก", false)
			return
		JavaScriptBridge.eval("if(window.RA2PeerBridge){ window.RA2PeerBridge.join('%s'); }" % room_code)
		status_changed.emit("กำลังเชื่อมต่อเข้าห้อง %s ..." % room_code, false)
	else:
		current_mode = Mode.DESKTOP_ENET
		var host_ip := "127.0.0.1"
		var port := custom_port
		if not cleaned.is_empty():
			if ":" in cleaned:
				var parts := cleaned.split(":")
				host_ip = parts[0]
				port = int(parts[1]) if parts[1].is_valid_int() else custom_port
			else:
				host_ip = cleaned
		_enet_peer = ENetMultiplayerPeer.new()
		var err := _enet_peer.create_client(host_ip, port)
		if err != OK:
			status_changed.emit("เชื่อมต่อ %s:%d ไม่สำเร็จ" % [host_ip, port], false)
			return
		multiplayer.multiplayer_peer = _enet_peer
		status_changed.emit("กำลังเชื่อมต่อไปยัง %s:%d ..." % [host_ip, port], false)


func copy_to_clipboard(text: String) -> void:
	DisplayServer.clipboard_set(text)
	if is_web_runtime():
		var safe := text.replace("'", "")
		JavaScriptBridge.eval("if(window.RA2PeerBridge){ window.RA2PeerBridge.copyText('%s'); }" % safe)


func send_game_command(cmd: Dictionary) -> void:
	if current_mode == Mode.SINGLEPLAYER:
		return
	var payload := cmd.duplicate(true)
	payload["team"] = local_team
	var json_str := JSON.stringify(payload)

	if current_mode == Mode.WEB_P2P and is_web_runtime():
		var escaped := json_str.replace("\\", "\\\\").replace("'", "\\'")
		JavaScriptBridge.eval("if(window.RA2PeerBridge){ window.RA2PeerBridge.send('%s'); }" % escaped)
	elif current_mode == Mode.DESKTOP_ENET:
		_rpc_receive_command.rpc(json_str)


func _process(_delta: float) -> void:
	if current_mode != Mode.WEB_P2P or not is_web_runtime():
		return

	var state_str := str(JavaScriptBridge.eval("window.RA2PeerBridge ? window.RA2PeerBridge.state : 'idle'"))
	if state_str == "connected" and not _web_connected_notified:
		_web_connected_notified = true
		status_changed.emit("เชื่อมต่อสำเร็จ! กำลังเริ่มสงคราม...", true)
		if is_host:
			var start_pkt := JSON.stringify({"_sys": "start_match", "seed": map_seed, "map_id": selected_map_id})
			var escaped := start_pkt.replace("\\", "\\\\").replace("'", "\\'")
			JavaScriptBridge.eval("window.RA2PeerBridge.send('%s')" % escaped)
			match_started.emit(map_seed, local_team)
	elif state_str == "error":
		var err_msg := str(JavaScriptBridge.eval("window.RA2PeerBridge ? window.RA2PeerBridge.errorMsg : ''"))
		status_changed.emit("เกิดข้อผิดพลาด P2P: %s" % err_msg, false)
		current_mode = Mode.SINGLEPLAYER
	elif state_str == "disconnected" and _web_connected_notified:
		_web_connected_notified = false
		peer_disconnected_notice.emit()
		current_mode = Mode.SINGLEPLAYER

	# Drain incoming messages
	for _i in range(32):
		var raw := str(JavaScriptBridge.eval("window.RA2PeerBridge ? window.RA2PeerBridge.poll() : ''"))
		if raw.is_empty():
			break
		_handle_incoming_json(raw)


func _handle_incoming_json(raw: String) -> void:
	var parsed = JSON.parse_string(raw)
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	var dict: Dictionary = parsed
	if dict.get("_sys", "") == "start_match":
		map_seed = int(dict.get("seed", 1001))
		selected_map_id = int(dict.get("map_id", 0))
		match_started.emit(map_seed, local_team)
	else:
		remote_command_received.emit(dict)


@rpc("any_peer", "reliable")
func _rpc_receive_command(json_str: String) -> void:
	_handle_incoming_json(json_str)


func _on_enet_peer_connected(_id: int) -> void:
	if current_mode == Mode.DESKTOP_ENET and is_host:
		status_changed.emit("ผู้เล่นฝ่ายตรงข้ามเชื่อมต่อแล้ว! เริ่มเกม...", true)
		var start_pkt := JSON.stringify({"_sys": "start_match", "seed": map_seed, "map_id": selected_map_id})
		_rpc_receive_command.rpc(start_pkt)
		match_started.emit(map_seed, local_team)


func _on_enet_peer_disconnected(_id: int) -> void:
	if current_mode == Mode.DESKTOP_ENET:
		peer_disconnected_notice.emit()


func _on_enet_connected_ok() -> void:
	status_changed.emit("เชื่อมต่อสำเร็จ! รอหัวหน้าห้องเริ่มเกม...", true)


func _on_enet_connection_failed() -> void:
	status_changed.emit("เชื่อมต่อล้มเหลว ตรวจสอบ IP/พอร์ตอีกครั้ง", false)
