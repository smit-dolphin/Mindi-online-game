extends Node
## Autoload "Chips": this phone's wallet, saved after every change.

signal changed

const SAVE_PATH := "user://wallet.json"

var wallet: Wallet

var _path: String


func _init() -> void:
	load_from(JsonStore.user_path(SAVE_PATH))


func load_from(path: String) -> void:
	_path = path
	wallet = Wallet.from_dict(JsonStore.read(path))
	if wallet == null:
		wallet = Wallet.create_new()
		_save()
	wallet.changed.connect(_on_wallet_changed)
	changed.emit()


func _on_wallet_changed() -> void:
	_save()
	changed.emit()


func _save() -> void:
	JsonStore.write(_path, wallet.to_dict())
