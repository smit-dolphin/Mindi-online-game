class_name LanScanner
extends RefCounted
## Player side of table discovery. Asks the whole network once a second and
## keeps the tables that keep answering.

signal changed

const QUESTION := "card-games:tables?"
const ASK_EVERY_MSEC := 1_000
const FORGET_AFTER_MSEC := 3_500

## Table id -> listing, with "address" added.
var tables: Dictionary[String, Dictionary] = {}

var _socket := PacketPeerUDP.new()
var _last_seen: Dictionary[String, int] = {}
var _next_ask := 0


func open() -> bool:
	if _socket.bind(0, "0.0.0.0") != OK:
		return false
	_socket.set_broadcast_enabled(true)
	return true


func poll() -> void:
	if not _socket.is_bound():
		return
	var now := Time.get_ticks_msec()
	if now >= _next_ask:
		_next_ask = now + ASK_EVERY_MSEC
		_ask()
	while _socket.get_available_packet_count() > 0:
		_read(_socket.get_packet(), _socket.get_packet_ip(), now)
	for id: String in _last_seen.keys():
		if now - _last_seen[id] > FORGET_AFTER_MSEC:
			_last_seen.erase(id)
			tables.erase(id)
			changed.emit()


func close() -> void:
	_socket.close()


func _ask() -> void:
	# The general broadcast address can leave by the wrong interface on a phone
	# running a hotspot, so each local network is asked directly as well.
	var targets: Array[String] = ["255.255.255.255", "127.0.0.1"]
	for address in LanNetwork.local_addresses():
		targets.append(address.get_slice(".", 0) + "." + address.get_slice(".", 1) + "." + address.get_slice(".", 2) + ".255")
	for target in targets:
		for i in LanNetwork.PORT_TRIES:
			_socket.set_dest_address(target, LanNetwork.DISCOVERY_PORT + i)
			_socket.put_packet(QUESTION.to_utf8_buffer())


func _read(bytes: PackedByteArray, address: String, now: int) -> void:
	if bytes.size() < 4 or bytes.size() > 2_048:
		return
	var listing: Variant = bytes_to_var(bytes)
	if not listing is Dictionary or not _is_listing(listing):
		return
	var id: String = listing["table_id"]
	_last_seen[id] = now
	# The same table may answer on several addresses. Keep the first.
	listing["address"] = tables[id]["address"] if tables.has(id) else address
	if tables.get(id) != listing:
		tables[id] = listing
		changed.emit()


static func _is_listing(data: Dictionary) -> bool:
	return data.get("table_id") is String and data.get("version") is int and data.get("port") is int \
			and data.get("table_name") is String and data.get("game_id") is String \
			and data.get("summary") is String and data.get("players") is int \
			and data.get("seat_count") is int and data.get("locked") is bool
