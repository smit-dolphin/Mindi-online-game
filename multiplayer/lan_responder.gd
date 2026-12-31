class_name LanResponder
extends RefCounted
## Host side of table discovery: answers phones that ask which tables exist.

var _socket := PacketPeerUDP.new()
## Returns the listing, or an empty dictionary to stay hidden.
var _get_listing: Callable


func _init(get_listing: Callable) -> void:
	_get_listing = get_listing


## False when no port is free. The table still works by address.
func open() -> bool:
	for i in LanNetwork.PORT_TRIES:
		if _socket.bind(LanNetwork.DISCOVERY_PORT + i, "0.0.0.0") == OK:
			return true
	return false


func poll() -> void:
	while _socket.is_bound() and _socket.get_available_packet_count() > 0:
		var bytes := _socket.get_packet()
		if bytes != LanScanner.QUESTION.to_utf8_buffer():
			continue
		var listing: Dictionary = _get_listing.call()
		if listing.is_empty():
			continue
		_socket.set_dest_address(_socket.get_packet_ip(), _socket.get_packet_port())
		_socket.put_packet(var_to_bytes(listing))


func close() -> void:
	_socket.close()
