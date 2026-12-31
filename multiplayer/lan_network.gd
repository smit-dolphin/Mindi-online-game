class_name LanNetwork
extends RefCounted
## Everything specific to playing on the same Wi-Fi: ports, addresses, ENet.

const GAME_PORT := 45870
const DISCOVERY_PORT := 45880
## Further ports are tried when one is taken, for example two hosts on one PC.
const PORT_TRIES := 4
## More than any table needs, so late arrivals are told "full" politely, and
## old attempts of reconnecting phones do not block new ones.
const MAX_CONNECTIONS := 32
const DROP_AFTER_MSEC := 8_000

const SKIPPED_INTERFACES: Array[String] = ["lo", "docker", "br-", "veth", "virbr", "tun", "rmnet", "ccmni", "pdp_ip", "dummy", "p2p-dev"]


## Returns {transport, port}, or an empty dictionary when no port is free.
static func open_host() -> Dictionary:
	for i in PORT_TRIES:
		var peer := ENetMultiplayerPeer.new()
		if peer.create_server(GAME_PORT + i, MAX_CONNECTIONS) == OK:
			_detect_drops(peer)
			return {"transport": Transport.new(peer), "port": GAME_PORT + i}
	return {}


## Returns null when the address cannot be used.
static func open_client(address: String, port: int) -> Transport:
	var peer := ENetMultiplayerPeer.new()
	if peer.create_client(address, port) != OK:
		return null
	_detect_drops(peer)
	return Transport.new(peer)


## Accepts "192.168.1.5" or "192.168.1.5:45871".
## Returns {address, port}, or an empty dictionary.
static func parse_address(text: String) -> Dictionary:
	var parts := text.strip_edges().split(":")
	if parts.size() > 2 or not parts[0].is_valid_ip_address():
		return {}
	var port := GAME_PORT
	if parts.size() == 2:
		if not parts[1].is_valid_int():
			return {}
		port = int(parts[1])
		if port < 1 or port > 65_535:
			return {}
	return {"address": parts[0], "port": port}


## This device's addresses on local networks, most likely Wi-Fi first.
static func local_addresses() -> Array[String]:
	var found: Array[String] = []
	for interface in IP.get_local_interfaces():
		var name := str(interface["name"])
		if SKIPPED_INTERFACES.any(func(prefix: String) -> bool: return name.begins_with(prefix)):
			continue
		for address: String in interface["addresses"]:
			if _is_private_ipv4(address) and not found.has(address):
				if name.begins_with("wl") or name.begins_with("ap") or name.begins_with("en0"):
					found.push_front(address)
				else:
					found.append(address)
	return found


static func _is_private_ipv4(address: String) -> bool:
	var parts := address.split(".")
	if parts.size() != 4:
		return false
	return parts[0] == "10" or (parts[0] == "192" and parts[1] == "168") \
			or (parts[0] == "172" and int(parts[1]) >= 16 and int(parts[1]) <= 31)


## ENet's own default can take half a minute to notice a lost phone.
static func _detect_drops(peer: ENetMultiplayerPeer) -> void:
	# Weak, because a callback holding its own peer would never be freed.
	var weak: WeakRef = weakref(peer)
	peer.peer_connected.connect(func(id: int) -> void:
		var owner: ENetMultiplayerPeer = weak.get_ref()
		var connection: ENetPacketPeer = owner.get_peer(id)
		if connection != null:
			connection.set_timeout(0, DROP_AFTER_MSEC / 2, DROP_AFTER_MSEC))
