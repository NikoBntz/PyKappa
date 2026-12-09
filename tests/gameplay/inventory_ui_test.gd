extends SceneTree

const CITY_SCENE := preload("res://scenes/Game/Game/game.tscn")
const HOUSE_SCENE := preload("res://scenes/Game/Game_House/game_house.tscn")
const DUEL_SCENE := preload("res://scenes/Game/Tintin_Duel/tintin_duel.tscn")
const GAME_STATE_SCRIPT := preload("res://GameState.gd")
const DEFAULT_CONFIG: TintinGameplayConfig = preload("res://resources/gameplay/gameplay_config.tres")

var _failures := 0
var _state: Node


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_state = root.get_node_or_null("GameState")
	if _state == null:
		_state = GAME_STATE_SCRIPT.new()
		_state.name = "GameState"
		root.add_child(_state)
	_state.reset()
	_state.add_item(&"guitar", 2)

	await _test_city_inventory_panel()
	if _failures > 0:
		_finish()
		return

	await _test_house_inventory_use()
	if _failures > 0:
		_finish()
		return

	await _test_duel_inventory_use()
	if _failures > 0:
		_finish()
		return

	await _test_toggle_disabled_during_music_battle()
	_finish()


func _test_city_inventory_panel() -> void:
	var city := CITY_SCENE.instantiate()
	root.add_child(city)
	await process_frame

	var panel := city.get_node_or_null("InventoryPanel")
	_check(panel != null, "The city should mount the shared inventory panel.")
	if panel == null:
		city.queue_free()
		return

	_check(
		_uses_inventory_gui_texture(panel._panel.get_theme_stylebox("panel")),
		"The inventory panel should use a framed texture from the supplied GUI sheet."
	)
	var guitar_row = panel._item_rows[&"guitar"]
	_check(
		_uses_inventory_gui_texture(guitar_row.get_parent().get_theme_stylebox("panel")),
		"Inventory item rows should use slot strips from the supplied GUI sheet."
	)
	var use_button := guitar_row.get_node("UseButton") as Button
	_check(
		_uses_inventory_gui_texture(use_button.get_theme_stylebox("normal")),
		"Inventory action buttons should use slot textures from the supplied GUI sheet."
	)

	_check(not panel.is_open(), "The inventory panel should start closed.")
	_check(
		panel.get_node_or_null("Overlay/ToggleHint") == null,
		"The persistent B: INVENTARIO hint should not be displayed."
	)
	_check(panel._item_rows.size() == 3, "The panel should list all configured defense items.")
	_check(
		panel._item_rows[&"guitar"].get_node("Count").text == "2",
		"The panel should display current stock."
	)
	_check(
		panel._item_rows[&"mirror"].get_node("Count").text == "0",
		"The panel should show zero stock for unowned items."
	)
	_check(
		(panel._item_rows[&"guitar"].get_node("UseButton") as Button).disabled,
		"Items should not be usable in the city."
	)

	panel._input(_key_event(KEY_B))
	_check(panel.is_open(), "B should open the inventory panel.")
	_check(paused, "Opening inventory should pause gameplay.")
	panel._input(_key_event(KEY_ESCAPE))
	_check(not panel.is_open(), "Escape should close the inventory panel.")
	_check(not paused, "Closing inventory should resume gameplay.")
	panel._input(_key_event(KEY_B))
	panel._input(_key_event(KEY_B))
	_check(not paused, "B should close the panel and resume gameplay.")

	city.queue_free()
	await create_timer(0.05).timeout


func _test_house_inventory_use() -> void:
	_state.reset()
	_state.add_item(&"guitar")
	var house := HOUSE_SCENE.instantiate() as TintinGameHouse
	house.gameplay_config = DEFAULT_CONFIG.duplicate(true)
	root.add_child(house)
	await process_frame

	var panel = house.get_node_or_null("InventoryPanel")
	_check(panel != null, "The house should mount the shared inventory panel.")
	if panel == null:
		house.queue_free()
		return

	house._state = TintinGameHouse.RunState.ENTRY_ALERT
	house._active_entry = &"window"
	house._wave_number = 2
	panel.refresh_inventory()
	panel._input(_key_event(KEY_B))
	var use_button := panel._item_rows[&"guitar"].get_node("UseButton") as Button
	_check(not use_button.disabled, "Owned items should be usable during a valid house alert.")
	use_button.emit_signal("pressed")
	_check(int(_state.get_item_count(&"guitar")) == 0, "House panel use should consume one item.")
	_check(house._state == TintinGameHouse.RunState.PATROLLING, "House panel use should repel Tintín.")
	_check(house._wave_number == 2, "House panel use should not advance the wave.")
	panel._input(_key_event(KEY_B))

	house.queue_free()
	await create_timer(0.05).timeout


func _test_duel_inventory_use() -> void:
	_state.reset()
	_state.add_item(&"guitar")
	var duel := DUEL_SCENE.instantiate()
	duel.gameplay_config = DEFAULT_CONFIG.duplicate(true)
	root.add_child(duel)
	await process_frame

	var panel = duel.get_node_or_null("InventoryPanel")
	_check(panel != null, "The duel should mount the shared inventory panel.")
	if panel == null:
		duel.queue_free()
		return

	panel.refresh_inventory()
	panel._input(_key_event(KEY_B))
	var use_button := panel._item_rows[&"guitar"].get_node("UseButton") as Button
	_check(not use_button.disabled, "Owned items should be usable during the player's duel turn.")
	use_button.emit_signal("pressed")
	_check(int(_state.get_item_count(&"guitar")) == 0, "Duel panel use should consume one item.")
	panel._input(_key_event(KEY_B))

	duel.queue_free()
	await create_timer(0.05).timeout


func _test_toggle_disabled_during_music_battle() -> void:
	var house := HOUSE_SCENE.instantiate() as TintinGameHouse
	house.gameplay_config = DEFAULT_CONFIG.duplicate(true)
	root.add_child(house)
	await process_frame

	var panel = house.get_node_or_null("InventoryPanel")
	_check(panel != null, "The house should mount the shared inventory panel.")
	if panel == null:
		house.queue_free()
		return

	house._on_tintin_encounter_started(&"window")
	panel._input(_key_event(KEY_B))
	_check(not panel.is_open(), "B must remain available to the alphabet-key music minigame.")
	house.queue_free()
	await create_timer(0.05).timeout


func _key_event(key_code: Key) -> InputEventKey:
	var event := InputEventKey.new()
	event.physical_keycode = key_code
	event.pressed = true
	return event


func _uses_inventory_gui_texture(style: StyleBox) -> bool:
	if not style is StyleBoxTexture:
		return false
	var texture := (style as StyleBoxTexture).texture
	return (
		texture is AtlasTexture
		and (texture as AtlasTexture).atlas.resource_path
			== "res://sprites/Map_Sprites/gui/inventory_gui.png"
	)


func _finish() -> void:
	if _failures == 0:
		print("Inventory UI tests passed.")
		quit(0)
	else:
		push_error("%d inventory UI test(s) failed." % _failures)
		quit(1)


func _check(condition: bool, message: String) -> void:
	if condition:
		return
	_failures += 1
	push_error(message)
