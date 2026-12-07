extends Control

## Lobby Main Berdua menggunakan Kode Room 4 angka (tanpa IP).
## - Jika Net.RELAY_URL sudah diisi: otomatis memakai Online Relay (bisa beda jaringan/internet).
## - Jika belum diisi: fallback otomatis ke pencarian kode room di WiFi yang sama (LAN).

const CONNECT_TIMEOUT := 10.0

@onready var _title: Label = $CenterWrap/V/Header/Title
@onready var _hint: Label = $CenterWrap/V/Header/Hint
@onready var _divider: Panel = $CenterWrap/V/Header/Divider
@onready var _host_box: PanelContainer = $CenterWrap/V/Panels/HostBox
@onready var _join_box: PanelContainer = $CenterWrap/V/Panels/JoinBox
@onready var _btn_host: Button = $CenterWrap/V/Panels/HostBox/HostV/BtnHost
@onready var _code: Label = $CenterWrap/V/Panels/HostBox/HostV/CodePanel/CodeBox/Code
@onready var _code_hint: Label = $CenterWrap/V/Panels/HostBox/HostV/CodeHint
@onready var _rooms: ItemList = $CenterWrap/V/Panels/JoinBox/JoinV/Rooms
@onready var _code_edit: LineEdit = $CenterWrap/V/Panels/JoinBox/JoinV/Row/CodeEdit
@onready var _btn_code: Button = $CenterWrap/V/Panels/JoinBox/JoinV/Row/BtnCode
@onready var _btn_refresh: Button = $CenterWrap/V/Panels/JoinBox/JoinV/BtnRefresh
@onready var _status: Label = $CenterWrap/V/StatusPanel/Status
@onready var _btn_back: Button = $CenterWrap/V/Footer/BtnBack

var _timeout := Timer.new()
var _hosting := false
var _joining := false
var _last_count := -1
var _reject_msg := ""
var _status_stamp := 0

func _ready() -> void:
	Audio.play_music("menu")
	_btn_host.pressed.connect(_on_host)
	_btn_code.pressed.connect(_on_join_code)
	_code_edit.text_submitted.connect(func(_t: String): _on_join_code())
	_btn_refresh.pressed.connect(_on_refresh)
	_rooms.item_activated.connect(_on_room_pick)
	_btn_back.pressed.connect(_on_back)

	Lan.rooms_changed.connect(_refresh_rooms)
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(_on_failed)
	multiplayer.server_disconnected.connect(_on_server_gone)
	Net.opponent_joined.connect(_on_opponent_joined)
	Net.version_rejected.connect(_on_rejected)
	Net.online_room_created.connect(_on_online_created)
	Net.online_joined.connect(_on_online_joined)
	Net.online_error.connect(_on_online_error)

	_timeout.one_shot = true
	_timeout.wait_time = CONNECT_TIMEOUT
	_timeout.timeout.connect(_on_timeout)
	add_child(_timeout)

	if Net.has_online_relay():
		_hint.text = "ONLINE BEDA JARINGAN  •  KODE ROOM"
		_rooms.visible = false
		_btn_refresh.visible = false
		_status_text("Mode Online aktif. Buat room atau masukkan kode room 4 angka lawan.")
	else:
		_hint.text = "KODE ROOM  •  WIFI LOKAL (PASANG RELAY UNTUK BEDA JARINGAN)"
		Lan.start_scan()
		_refresh_rooms()

	call_deferred("_play_entrance")

func _play_entrance() -> void:
	_title.modulate.a = 0.0
	_hint.modulate.a = 0.0
	_divider.pivot_offset = _divider.size * 0.5
	_divider.scale.x = 0.01
	_host_box.pivot_offset = _host_box.size * 0.5
	_host_box.modulate.a = 0.0
	_host_box.scale = Vector2(0.94, 0.94)
	_join_box.pivot_offset = _join_box.size * 0.5
	_join_box.modulate.a = 0.0
	_join_box.scale = Vector2(0.94, 0.94)

	var tw := create_tween().set_parallel(true)
	tw.tween_property(_title, "modulate:a", 1.0, 0.36)
	tw.tween_property(_hint, "modulate:a", 1.0, 0.36).set_delay(0.08)
	tw.tween_property(_divider, "scale:x", 1.0, 0.44).set_delay(0.12).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(_host_box, "modulate:a", 1.0, 0.34).set_delay(0.14)
	tw.tween_property(_host_box, "scale", Vector2.ONE, 0.38).set_delay(0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(_join_box, "modulate:a", 1.0, 0.34).set_delay(0.22)
	tw.tween_property(_join_box, "scale", Vector2.ONE, 0.38).set_delay(0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _unhandled_input(e: InputEvent) -> void:
	if e.is_action_pressed("ui_cancel"):
		_on_back()

func _exit_tree() -> void:
	_timeout.stop()
	Lan.stop_scan()
	Lan.stop_room()

func _status_text(t: String) -> void:
	_status.text = t
	_status_stamp = Time.get_ticks_msec()

func _status_quiet(ms: int) -> bool:
	return Time.get_ticks_msec() - _status_stamp < ms

# --- Host -------------------------------------------------------------------

func _on_host() -> void:
	if _hosting or _joining:
		return
	var code := "%04d" % randi_range(1000, 9999)

	if Net.has_online_relay():
		if Net.host_online(code) != OK:
			_status_text("Gagal menghubungkan ke server online.")
			return
		_hosting = true
		_code.text = code
		_btn_host.disabled = true
		_btn_code.disabled = true
		_code_hint.text = "Menyiapkan room online %s..." % code
		_status_text("Menghubungkan ke server online...")
		return

	if Net.host(code) != OK:
		_status_text("Gagal membuat room. Port 24567 mungkin sedang dipakai.")
		return
	_hosting = true
	Lan.stop_scan()
	_code.text = code
	_btn_host.disabled = true
	_btn_code.disabled = true
	_btn_refresh.disabled = true
	Lan.start_room(code)
	_code_hint.text = "Bagikan kode %s ke lawan untuk bergabung." % code
	_status_text("Menunggu lawan...")

func _on_online_created(code: String) -> void:
	_code.text = code
	_code_hint.text = "Bagikan kode %s. Lawan bisa bergabung dari jaringan mana saja." % code
	_status_text("Room online %s siap. Menunggu lawan..." % code)

func _on_opponent_joined() -> void:
	if _hosting:
		_status_text("Lawan masuk! Memulai pertandingan...")

# --- Tamu -------------------------------------------------------------------

func _on_refresh() -> void:
	Lan.rescan()
	_status_text("Mencari room di WiFi ini...")

func _on_room_pick(index: int) -> void:
	var room: Dictionary = _rooms.get_item_metadata(index)
	_code_edit.text = String(room.get("code", ""))
	_connect_lan(String(room.get("ip", "")), String(room.get("code", "")))

func _on_join_code() -> void:
	if _joining or _hosting:
		return
	var code := _code_edit.text.strip_edges()
	if code.is_empty():
		if not Net.has_online_relay():
			var sel := _rooms.get_selected_items()
			if not sel.is_empty():
				code = String(_rooms.get_item_metadata(sel[0]).get("code", ""))
		if code.is_empty():
			_status_text("Masukkan kode room 4 angka dulu.")
			return

	if Net.has_online_relay():
		if Net.join_online(code) != OK:
			_status_text("Gagal membuka koneksi ke server online.")
			return
		_joining = true
		_btn_host.disabled = true
		_btn_code.disabled = true
		_status_text("Menghubungkan ke room online %s..." % code)
		_timeout.start()
		return

	var room := Lan.find_room(code)
	if room.is_empty():
		_status_text("Room %s belum ditemukan. Pastikan host sudah menekan \"Buat Room\"." % code)
		Lan.rescan()
		return
	_connect_lan(String(room["ip"]), String(room["code"]))

func _connect_lan(ip: String, code: String) -> void:
	if ip.is_empty():
		_status_text("Room belum siap. Coba \"Cari Ulang Room\".")
		return
	if Net.join(ip, code) != OK:
		_status_text("Tidak bisa terhubung ke room %s." % code)
		return
	_joining = true
	_btn_host.disabled = true
	_btn_code.disabled = true
	_btn_refresh.disabled = true
	_status_text("Menghubungkan ke room %s..." % code)
	_timeout.start()

func _on_online_joined() -> void:
	_timeout.stop()
	_status_text("Terhubung ke room! Memulai pertandingan...")

func _on_online_error(msg: String) -> void:
	_timeout.stop()
	_hosting = false
	_code.text = "----"
	_reset_connection()
	_status_text(msg)

func _on_connected() -> void:
	if not _joining:
		return
	_timeout.stop()
	_status_text("Terhubung. Mengecek kode & versi game...")
	Net.send_hello()

func _on_failed() -> void:
	if not _joining:
		return
	_timeout.stop()
	_reset_connection()
	_status_text("Gagal terhubung ke room. Coba lagi.")

func _on_timeout() -> void:
	if not _joining:
		return
	_reset_connection()
	_status_text("Host tidak menjawab. Pastikan kode room benar.")

func _on_server_gone() -> void:
	if not _joining:
		return
	_reset_connection()
	if _reject_msg.is_empty():
		_status_text("Host keluar. Coba gabung lagi.")
	else:
		_status_text(_reject_msg)
		_reject_msg = ""

func _on_rejected(msg: String) -> void:
	_timeout.stop()
	_reject_msg = msg
	_reset_connection()
	_status_text(msg)

func _reset_connection() -> void:
	_joining = false
	_btn_host.disabled = _hosting
	_btn_code.disabled = false
	_btn_refresh.disabled = false
	multiplayer.multiplayer_peer = null
	Net.reset()
	if not _hosting and not Net.has_online_relay():
		Lan.start_scan()

# --- Daftar Room LAN (fallback bila tanpa relay) -----------------------------

func _refresh_rooms() -> void:
	if _hosting or Net.has_online_relay():
		return
	var selected := _rooms.get_selected_items()
	var keep_code := ""
	if not selected.is_empty():
		keep_code = String(_rooms.get_item_metadata(selected[0]).get("code", ""))

	var list := Lan.rooms.duplicate()
	list.sort_custom(func(a, b): return String(a["code"]) < String(b["code"]))

	_rooms.clear()
	var keep := -1
	for r in list:
		var label := "%s    %s" % [r["code"], r.get("name", "Host")]
		var idx := _rooms.add_item(label)
		_rooms.set_item_metadata(idx, r)
		if keep_code != "" and String(r["code"]) == keep_code:
			keep = idx
	if keep >= 0:
		_rooms.select(keep)

	if _joining or _status_quiet(2500) or list.size() == _last_count:
		return
	_last_count = list.size()
	if list.is_empty():
		_status_text("Belum ada room. Tekan \"Buat Room\" atau ketik kode room.")
	else:
		_status_text("Ada %d room ditemukan. Klik dua kali untuk gabung." % list.size())

func _on_back() -> void:
	Lan.stop_scan()
	Lan.stop_room()
	multiplayer.multiplayer_peer = null
	Net.reset()
	get_tree().change_scene_to_file("res://scenes/screens/main_menu.tscn")
