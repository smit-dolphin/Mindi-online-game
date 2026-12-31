class_name Transport
extends RefCounted
## Sends dictionaries over any Godot MultiplayerPeer. Online play can pass in a
## WebSocketMultiplayerPeer without changing the sessions built on top.

signal connected
signal closed
signal peer_joined(peer: int)
signal peer_left(peer: int)
signal received(peer: int, message: Dictionary)

const SERVER := MultiplayerPeer.TARGET_PEER_SERVER
const MAX_MESSAGE_BYTES := 32_768

var _peer: MultiplayerPeer
var _was_connected := false


func _init(peer: MultiplayerPeer) -> void:
	_peer = peer
	_peer.peer_connected.connect(peer_joined.emit)
	_peer.peer_disconnected.connect(peer_left.emit)


## Call every frame.
func poll() -> void:
	if _peer == null:
		return
	_peer.poll()
	# A handler may close the transport, so check again on every round.
	while _peer != null and _peer.get_available_packet_count() > 0:
		var sender := _peer.get_packet_peer()
		var bytes := _peer.get_packet()
		if bytes.size() < 4 or bytes.size() > MAX_MESSAGE_BYTES:
			continue
		# Never decodes objects, so a message cannot carry code.
		var message: Variant = bytes_to_var(bytes)
		if message is Dictionary:
			received.emit(sender, message)
	if _peer == null:
		return
	match _peer.get_connection_status():
		MultiplayerPeer.CONNECTION_CONNECTED:
			if not _was_connected:
				_was_connected = true
				connected.emit()
		MultiplayerPeer.CONNECTION_DISCONNECTED:
			_peer = null
			closed.emit()


func send(peer: int, message: Dictionary) -> void:
	if _peer == null or _peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
		return
	_peer.set_target_peer(peer)
	_peer.transfer_mode = MultiplayerPeer.TRANSFER_MODE_RELIABLE
	_peer.put_packet(var_to_bytes(message))


func drop(peer: int) -> void:
	if _peer != null:
		_peer.disconnect_peer(peer)


func is_closed() -> bool:
	return _peer == null


func close() -> void:
	if _peer != null:
		# Hands over messages that are still waiting to be sent.
		if _peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
			_peer.poll()
		_peer.close()
		_peer = null
