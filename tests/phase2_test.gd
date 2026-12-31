extends Node
## Run: godot --headless --path . res://tests/phase2_test.tscn
## Uses its own save files, so your real profile and chips are not touched.
## Pass "-- --shots=/some/dir" (without --headless) to also save screenshots.

const PROFILE := "user://test_profile.json"
const WALLET := "user://test_wallet.json"

var _failures := 0


func _ready() -> void:
	_clean()
	_test_wallet()
	_test_format()
	_test_saving()
	await _test_screen()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--shots="):
			await _save_shots(arg.trim_prefix("--shots="))
	_clean()
	print("PASSED" if _failures == 0 else "FAILED: %d" % _failures)
	get_tree().quit(mini(_failures, 1))


func _clean() -> void:
	JsonStore.erase(PROFILE)
	JsonStore.erase(WALLET)


func _check(ok: bool, what: String) -> void:
	print("%s  %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		_failures += 1


func _test_wallet() -> void:
	var w := Wallet.create_new()
	_check(w.balance == 10_000, "a new wallet has 10,000 chips")
	_check(not w.hold("a", 10_001) and w.balance == 10_000, "cannot bet more than the balance")
	_check(not w.hold("a", 0) and not w.hold("a", -5), "cannot bet zero or less")
	_check(w.hold("a", 600) and w.balance == 9_400 and w.held_total() == 600, "a bet moves chips into hold")
	_check(w.hold("a", 600) and w.balance == 9_400, "the same bet sent twice is taken once")
	_check(not w.hold("a", 700), "the same bet id with another amount is refused")
	_check(not w.settle("a", -1) and w.held.has("a"), "a negative payout is refused")
	_check(w.settle("a", 800) and w.balance == 10_200 and w.held.is_empty(), "settling pays out")
	_check(not w.settle("a", 800) and w.balance == 10_200, "the same reward sent twice is paid once")
	_check(not w.refund("a") and w.balance == 10_200, "a settled bet cannot also be refunded")
	_check(not w.hold("a", 600), "a closed bet id cannot be reused")
	w.hold("b", 200)
	_check(w.refund("b") and w.balance == 10_200, "a refund gives the whole bet back")
	_check(not w.refill(), "no refill with plenty of chips")
	w.hold("c", 10_200)
	_check(not w.refill(), "no refill while chips are held")
	w.settle("c", 0)
	_check(w.balance == 0 and w.refill() and w.balance == 10_000, "refill works at zero chips")
	for i in 300:
		w.hold("h%d" % i, 1)
		w.refund("h%d" % i)
	_check(w.history.size() == Wallet.HISTORY_LIMIT and w.balance == 10_000, "history stays bounded")


func _test_format() -> void:
	_check(ChipFormat.amount(0) == "0" and ChipFormat.amount(999) == "999", "small amounts")
	_check(ChipFormat.amount(10_000) == "10,000", "10,000")
	_check(ChipFormat.amount(12_345_678) == "1,23,45,678", "1,23,45,678")
	_check(ChipFormat.signed(-1_500) == "-1,500" and ChipFormat.signed(5) == "+5", "signed amounts")


func _test_saving() -> void:
	Player.load_from(PROFILE)
	var id := Player.id
	_check(id.length() == 32 and not Player.display_name.is_empty(), "first launch creates a player")
	_check(Player.set_display_name("  Asha\n ") and Player.display_name == "Asha", "names are cleaned")
	_check(not Player.set_display_name("   ") and Player.display_name == "Asha", "an empty name is refused")
	Player.set_avatar(3)
	Player.load_from(PROFILE)
	_check(Player.id == id and Player.display_name == "Asha" and Player.avatar == 3, "profile survives a restart")

	Chips.load_from(WALLET)
	Chips.wallet.hold("deal", 300)
	Chips.load_from(WALLET)
	_check(Chips.wallet.balance == 9_700 and Chips.wallet.held.get("deal") == 300, "chips and open bets survive a restart")
	_check(Chips.wallet.hold("deal", 300) and Chips.wallet.balance == 9_700, "no double bet after a restart")
	Chips.wallet.settle("deal", 600)
	Chips.load_from(WALLET)
	_check(not Chips.wallet.hold("deal", 300) and Chips.wallet.balance == 10_300, "closed bets stay closed after a restart")

	var file := FileAccess.open(WALLET, FileAccess.WRITE)
	file.store_string("{broken")
	file.close()
	Chips.load_from(WALLET)
	_check(Chips.wallet.balance == 9_700, "a damaged save falls back to the previous one")


func _test_screen() -> void:
	JsonStore.erase(WALLET)
	Chips.load_from(WALLET)
	add_child(load("res://core/main.tscn").instantiate())
	await get_tree().process_frame
	_check(Nav.current_screen.get_node("%Header").get_node("%Avatar").player_name == "Asha", "the first screen shows the player")
	Nav.current_screen.get_node("%Header").get_node("%Profile").pressed.emit()
	var screen := Nav.current_screen
	_check(Nav.current_route() == &"profile", "Profile opens")
	screen.get_node("%NameField").text_changed.emit("")
	_check(not screen.get_node("%NameError").text.is_empty(), "an empty name shows an error")
	screen.get_node("%NameField").text_changed.emit("Ravi")
	_check(Player.display_name == "Ravi" and screen.get_node("%NameError").text.is_empty(), "typing saves the name")
	screen.get_node("%Choices").get_child(5).pressed.emit()
	_check(Player.avatar == 5, "tapping a colour saves it")
	_check(screen.get_node("%Refill").disabled, "refill is locked at 10,000 chips")
	Chips.wallet.hold("x", 9_500)
	_check(screen.get_node("%Held").visible, "held chips are shown")
	Chips.wallet.settle("x", 0)
	_check(not screen.get_node("%Refill").disabled, "refill unlocks when chips are low")
	screen.get_node("%Refill").pressed.emit()
	_check(Chips.wallet.balance == 10_000, "the refill button refills")
	Nav.back()
	_check(Nav.current_screen.get_node("%Header").get_node("%Avatar").player_name == "Ravi", "the first screen shows the new name")


func _save_shots(dir: String) -> void:
	for window_size: Vector2i in [Vector2i(1200, 540), Vector2i(960, 540), Vector2i(720, 540)]:
		get_window().size = window_size
		for route: StringName in [&"game_select", &"profile"]:
			Nav.go(route)
			await get_tree().create_timer(0.5).timeout
			get_viewport().get_texture().get_image().save_png("%s/p2_%d_%s.png" % [dir, window_size.x, route])
