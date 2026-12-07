extends Node

## Autoload Net: Host-authoritative multiplayer untuk Elementa.
## Mendukung 2 mode transportasi secara otomatis lewat kode room 4 angka (tanpa IP):
## 1) Online Relay (WebSocket WSS) — bekerja antar jaringan/internet berbeda bila RELAY_URL diisi.
## 2) LAN Auto-Discovery (ENet)    — fallback otomatis bila RELAY_URL kosong & pemain di WiFi yang sama.

const PORT := 24567
const GAME_VERSION := "0.3.0"

## Masukkan URL server WebSocket relay (mis. "wss://elementa-relay.onrender.com")
## agar 2 pemain bisa bermain dari jaringan internet berbeda hanya dengan kode room!
## Lihat panduan singkat 2 menit di folder `server/README.md`.
const RELAY_URL := "wss://elementa-o65x.onrender.com/"

signal opponent_joined
signal opponent_left
signal client_ready
signal version_rejected(msg: String)

signal online_room_created(code: String)
signal online_joined
signal online_error(msg: String)
signal game_action_received(action: Dictionary)
signal game_view_received(view: Dictionary)
signal game_error_received(msg: String)

var client_loaded := false
var local_test := false
var vs_ai := false
var tutorial_mode := false
var puzzle_id := ""
var ai_difficulty := "normal"  # easy | normal | hard | extreme
var room_code := ""

# Status WebSocket Online Relay
var online_mode := false
var is_host_role := false
var _ws: WebSocketPeer = null
var _ws_connected := false
var _ws_pending_op := {}

func _ready() -> void:
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)

func _process(_delta: float) -> void:
	if _ws == null:
		return
	_ws.poll()
	var st := _ws.get_ready_state()
	if st == WebSocketPeer.STATE_OPEN:
		if not _ws_connected:
			_ws_connected = true
			if not _ws_pending_op.is_empty():
				_ws_send_json(_ws_pending_op)
				_ws_pending_op = {}
		while _ws.get_available_packet_count() > 0:
			var raw := _ws.get_packet().get_string_from_utf8()
			_handle_ws_text(raw)
	elif st == WebSocketPeer.STATE_CLOSED:
		var was_connected := _ws_connected
		_ws = null
		_ws_connected = false
		_ws_pending_op = {}
		if online_mode:
			if not was_connected:
				online_error.emit("Tidak dapat terhubung ke server online.")
			else:
				opponent_left.emit()

func get_relay_url() -> String:
	var custom := String(Settings.get_value("net", "relay_url", "")).strip_edges()
	return custom if not custom.is_empty() else RELAY_URL.strip_edges()

func has_online_relay() -> bool:
	return not get_relay_url().is_empty()

func is_multiplayer_active() -> bool:
	if online_mode and _ws != null:
		return true
	return not (multiplayer.multiplayer_peer is OfflineMultiplayerPeer)

func is_match_host() -> bool:
	if online_mode:
		return is_host_role
	return multiplayer.is_server()

# --- Online Relay (Beda Jaringan via Kode Room) ------------------------------

func host_online(code: String) -> Error:
	_close_ws()
	multiplayer.multiplayer_peer = null
	var url := get_relay_url()
	if url.is_empty():
		return ERR_UNCONFIGURED
	var ws := WebSocketPeer.new()
	var err := ws.connect_to_url(url)
	if err != OK:
		return err
	_ws = ws
	_ws_connected = false
	online_mode = true
	is_host_role = true
	room_code = code
	_ws_pending_op = {"op": "create", "code": code}
	return OK

func join_online(code: String) -> Error:
	_close_ws()
	multiplayer.multiplayer_peer = null
	var url := get_relay_url()
	if url.is_empty():
		return ERR_UNCONFIGURED
	var ws := WebSocketPeer.new()
	var err := ws.connect_to_url(url)
	if err != OK:
		return err
	_ws = ws
	_ws_connected = false
	online_mode = true
	is_host_role = false
	room_code = code
	_ws_pending_op = {"op": "join", "code": code}
	return OK

func _ws_send_json(obj: Dictionary) -> void:
	if _ws != null and _ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
		_ws.send_text(JSON.stringify(obj))

func _ws_relay(msg: Dictionary) -> void:
	if _ws == null or _ws.get_ready_state() != WebSocketPeer.STATE_OPEN:
		return
	var b64 := Marshalls.raw_to_base64(var_to_bytes(msg))
	_ws_send_json({"op": "relay", "payload": b64})

func _handle_ws_text(raw: String) -> void:
	var parsed: Variant = JSON.parse_string(raw)
	if not (parsed is Dictionary):
		return
	var d: Dictionary = parsed
	match String(d.get("op", "")):
		"created":
			online_room_created.emit(String(d.get("code", room_code)))
		"joined":
			online_joined.emit()
			# Langsung kirim hello (cek versi & hash kartu) ke host
			_ws_relay({
				"t": "hello",
				"v": GAME_VERSION,
				"h": CardDB.cards_hash(),
				"c": room_code,
			})
		"peer_joined":
			opponent_joined.emit()
		"peer_left":
			opponent_left.emit()
		"error":
			online_error.emit(String(d.get("msg", "Gagal terhubung ke room.")))
		"relay":
			var b64 := String(d.get("payload", ""))
			if b64.is_empty():
				return
			var unpacked: Variant = bytes_to_var(Marshalls.base64_to_raw(b64))
			if unpacked is Dictionary:
				_handle_relay_msg(unpacked)

func _handle_relay_msg(m: Dictionary) -> void:
	match String(m.get("t", "")):
		"hello":
			if not is_host_role:
				return
			if String(m.get("v", "")) != GAME_VERSION or int(m.get("h", 0)) != CardDB.cards_hash():
				_ws_relay({"t": "rejected", "msg": "Versi game berbeda. Perbarui game kamu."})
				return
			_ws_relay({"t": "start_game"})
			get_tree().change_scene_to_file("res://scenes/screens/game.tscn")
		"rejected":
			version_rejected.emit(String(m.get("msg", "Ditolak oleh host.")))
		"start_game":
			get_tree().change_scene_to_file("res://scenes/screens/game.tscn")
		"game_loaded":
			if is_host_role:
				client_loaded = true
				client_ready.emit()
		"action":
			if is_host_role:
				game_action_received.emit(m.get("a", {}))
		"view":
			if not is_host_role:
				game_view_received.emit(m.get("v", {}))
		"err":
			if not is_host_role:
				game_error_received.emit(String(m.get("msg", "")))

func _close_ws() -> void:
	if _ws != null:
		_ws.close()
		_ws = null
	_ws_connected = false
	_ws_pending_op = {}

# --- Pengiriman Pesan Game (Otomatis Online Relay atau ENet LAN) -------------

func send_game_loaded() -> void:
	if online_mode:
		_ws_relay({"t": "game_loaded"})
	else:
		game_loaded.rpc_id(1)

func send_action_online(action: Dictionary) -> void:
	if online_mode:
		_ws_relay({"t": "action", "a": action})

func send_view_online(v: Dictionary) -> void:
	if online_mode:
		_ws_relay({"t": "view", "v": v})

func send_error_online(msg: String) -> void:
	if online_mode:
		_ws_relay({"t": "err", "msg": msg})

# --- LAN Fallback (ENet — WiFi yang sama) ------------------------------------

func _on_peer_connected(_id: int) -> void:
	opponent_joined.emit()

func _on_peer_disconnected(_id: int) -> void:
	opponent_left.emit()

func host(code: String = "") -> Error:
	_close_ws()
	online_mode = false
	is_host_role = true
	multiplayer.multiplayer_peer = null
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(PORT, 1)   # maksimal 1 klien
	if err == OK:
		multiplayer.multiplayer_peer = peer
		room_code = code
	return err

func join(ip: String, code: String = "") -> Error:
	_close_ws()
	online_mode = false
	is_host_role = false
	multiplayer.multiplayer_peer = null
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(ip, PORT)
	if err == OK:
		multiplayer.multiplayer_peer = peer
		room_code = code
	return err

func reset() -> void:
	_close_ws()
	online_mode = false
	is_host_role = false
	client_loaded = false
	local_test = false
	vs_ai = false
	tutorial_mode = false
	puzzle_id = ""
	ai_difficulty = "normal"
	room_code = ""

func send_hello() -> void:
	hello.rpc_id(1, GAME_VERSION, CardDB.cards_hash(), room_code)

@rpc("any_peer", "call_remote", "reliable")
func hello(version: String, cards_hash: int, code: String) -> void:
	if not multiplayer.is_server():
		return
	var id := multiplayer.get_remote_sender_id()
	if version != GAME_VERSION or cards_hash != CardDB.cards_hash():
		rejected.rpc_id(id, "Versi game berbeda. Perbarui game kamu.")
		multiplayer.multiplayer_peer.disconnect_peer(id)
		return
	if not room_code.is_empty() and not code.is_empty() and code != room_code:
		rejected.rpc_id(id, "Kode room salah. Minta ulang kode dari host.")
		multiplayer.multiplayer_peer.disconnect_peer(id)
		return
	start_game.rpc()

@rpc("authority", "call_remote", "reliable")
func rejected(msg: String) -> void:
	version_rejected.emit(msg)

@rpc("authority", "call_local", "reliable")
func start_game() -> void:
	get_tree().change_scene_to_file("res://scenes/screens/game.tscn")

@rpc("any_peer", "call_remote", "reliable")
func game_loaded() -> void:
	if not multiplayer.is_server():
		return
	client_loaded = true
	client_ready.emit()
