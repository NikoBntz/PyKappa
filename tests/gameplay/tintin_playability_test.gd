extends SceneTree

const GAME_SCENE := preload("res://scenes/Game/Game_House/game_house.tscn")
const DUEL_SCENE := preload("res://scenes/Game/Tintin_Duel/tintin_duel.tscn")
const BATTLE_SCENE := preload("res://scenes/Game/Ryhtm-Minigame/TintinBattle.tscn")
const HIT_CIRCLE_SCENE := preload("res://scenes/Game/Ryhtm-Minigame/HitCircle.tscn")
const DODGE_SCENE := preload("res://scenes/Game/Dodge-Minigame/ChimneyDodge.tscn")
const DEFAULT_CONFIG: TintinGameplayConfig = preload("res://resources/gameplay/gameplay_config.tres")
const TintinDuel = preload("res://scenes/Game/Tintin_Duel/tintin_duel.gd")
const GAME_STATE_SCRIPT := preload("res://GameState.gd")
const GAME_DATA_SCRIPT := preload("res://scripts/game_data.gd")

var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_reset_session()

	await _test_inventory_state()
	if _failures > 0:
		quit(1)
		return

	await _test_house_inventory_pickups()
	if _failures > 0:
		quit(1)
		return

	await _test_house_inventory_use_disabled()
	if _failures > 0:
		quit(1)
		return

	await _test_duel_inventory_stock()
	if _failures > 0:
		quit(1)
		return

	await _test_house_setup()
	if _failures > 0:
		quit(1)
		return

	await _test_battle_alphabet_only()
	if _failures > 0:
		quit(1)
		return

	await _test_chimney_dodge()
	if _failures > 0:
		quit(1)
		return

	await _test_house_minigame_routing()
	if _failures > 0:
		quit(1)
		return

	await _test_entry_alternation()
	if _failures > 0:
		quit(1)
		return

	await _test_patrol_movement()
	if _failures > 0:
		quit(1)
		return

	await _test_whistle_interval()
	if _failures > 0:
		quit(1)
		return

	await _test_entry_alert_and_timeout()
	if _failures > 0:
		quit(1)
		return

	await _test_escape_qte_failure_and_limit()
	if _failures > 0:
		quit(1)
		return

	await _test_player_prepares_duel()
	if _failures > 0:
		quit(1)
		return

	await _test_duel_victory()
	if _failures > 0:
		quit(1)
		return

	await _test_duel_defeat()
	if _failures > 0:
		quit(1)
		return

	await _test_house_victory_banner()
	if _failures > 0:
		quit(1)
		return

	print("Tintín playability tests passed.")
	quit()


func _test_house_setup() -> void:
	var config := _fast_config(123)
	config.entry_attempt_delay_min_seconds = 30.0
	config.entry_attempt_delay_max_seconds = 30.0
	var game := _create_game(config)
	await process_frame

	_check(game.entrance == game.get_node("MainDoor"), "House exit should bind the root MainDoor.")
	_check((game.entrance.collision_mask & 4) != 0, "House exit should detect the player's collision layer.")
	var kitchen_wall := game.get_node_or_null("House/Boundaries/KitchenLowerWall") as CollisionShape2D
	_check(kitchen_wall != null, "The kitchen's lower wall should have a dedicated collision shape.")
	if kitchen_wall != null:
		var kitchen_wall_shape := kitchen_wall.shape as RectangleShape2D
		_check(
			kitchen_wall_shape != null
				and kitchen_wall_shape.size.is_equal_approx(Vector2(208.0, 2.0))
				and kitchen_wall.position.is_equal_approx(Vector2(136.0, -15.0)),
			"The kitchen wall collision should stay thin and align with cells x=2..14, y=-2."
		)
	var chimney_footprint := game.get_node_or_null("House/Boundaries/ChimneyFootprint") as CollisionShape2D
	_check(chimney_footprint != null, "The chimney should have a collision footprint.")
	if chimney_footprint != null:
		var chimney_shape := chimney_footprint.shape as RectangleShape2D
		_check(
			chimney_shape != null
				and chimney_shape.size.is_equal_approx(Vector2(16.0, 2.0))
				and chimney_footprint.position.is_equal_approx(Vector2(200.0, 47.0)),
			"The chimney collision should align with its bottom edge."
		)
	_check(game.tintin.is_patrolling(), "Tintín should start patrolling outside the house.")
	_check(
		not game.tintin._visual.visible,
		"Tintín should stay hidden so the player must follow his whistle."
	)
	_check(
		game._whistle_player is AudioStreamPlayer2D,
		"The whistle should be positional audio."
	)
	_check(
		game._whistle_player.get_parent() == game.tintin,
		"The whistle should move with Tintín."
	)
	_check(game.tintin._patrol_points.size() == 4, "Tintín should have a patrol route around the house.")
	_check(
		game.second_window_entry.position.is_equal_approx(Vector2(-48, -112)),
		"The second-window interaction area should match tiles (-3,-10) and (-4,-10)."
	)
	_check(
		game.first_window_entry.position.is_equal_approx(Vector2(-200, -144)),
		"The first-window interaction area should match tiles (-13,-9) and (-12,-9)."
	)
	_check(
		game.chimney_entry.position.is_equal_approx(Vector2(-120, -96)),
		"The chimney interaction area should sit inside the chimney rectangle."
	)
	_check((game.second_window_entry.collision_mask & 4) != 0, "The second window should detect the player.")
	_check((game.first_window_entry.collision_mask & 4) != 0, "The first window should detect the player.")
	_check((game.chimney_entry.collision_mask & 4) != 0, "The chimney should detect the player.")
	_check(
		TintinGameHouse.ENTRY_POINTS[&"second_window"]["outside_position"].is_equal_approx(Vector2(-48, -184)),
		"Tintín should interact with the second window from outside the top wall."
	)
	_check(
		TintinGameHouse.ENTRY_POINTS[&"first_window"]["outside_position"].is_equal_approx(Vector2(-200, -192)),
		"Tintín should interact with the first window from outside."
	)
	_check(
		TintinGameHouse.ENTRY_POINTS[&"chimney"]["outside_position"].is_equal_approx(Vector2(-120, -192)),
		"Tintín should interact with the chimney from outside."
	)

	var interval := game._roll_whistle_interval()
	_check(interval >= 3.0 and interval <= 8.0, "Whistles should be scheduled between 3 and 8 seconds.")
	_check(game.tintin_battle != null, "The house should embed the music battle minigame.")
	_check(game.chimney_dodge != null, "The house should embed the chimney dodge minigame.")

	game.queue_free()
	await create_timer(0.05).timeout


func _test_inventory_state() -> void:
	var state := _get_game_state()
	state.call("reset")
	for method in ["get_item_count", "add_item", "consume_item", "collect_pickup", "has_collected_pickup"]:
		_check(state.has_method(method), "GameState should expose %s." % method)
	if (
		not state.has_method("get_item_count")
		or not state.has_method("add_item")
		or not state.has_method("consume_item")
		or not state.has_method("collect_pickup")
		or not state.has_method("has_collected_pickup")
	):
		return

	_check(int(state.call("get_item_count", &"timing_tea")) == 0, "Inventory should start empty.")
	_check(bool(state.call("add_item", &"timing_tea", 2)), "Inventory should accept valid items.")
	_check(int(state.call("get_item_count", &"timing_tea")) == 2, "Inventory should track item quantities.")
	_check(bool(state.call("consume_item", &"timing_tea")), "Owned items should be consumable.")
	_check(int(state.call("get_item_count", &"timing_tea")) == 1, "Consuming an item should reduce its count.")
	_check(not bool(state.call("consume_item", &"pocket_umbrella")), "Inventory should reject items with no stock.")
	_check(not bool(state.call("add_item", &"", 1)), "Inventory should reject empty item identifiers.")
	state.call("reset")
	_check(int(state.call("get_item_count", &"timing_tea")) == 0, "Reset should clear inventory.")
	_check(bool(state.call("collect_pickup", &"house_timing_tea", &"timing_tea", 45.0)), "A pickup should be collectable once.")
	_check(not bool(state.call("collect_pickup", &"house_timing_tea", &"timing_tea", 45.0)), "A collected pickup should not grant stock twice.")
	_check(bool(state.call("has_collected_pickup", &"house_timing_tea")), "Collected pickups should be tracked.")
	_check(int(state.call("get_item_count", &"timing_tea")) == 1, "Duplicate pickup collection should not add stock.")
	_check(not bool(state.call("is_pickup_available", &"house_timing_tea")), "Collected pickups should be unavailable.")
	state.call("_process", 44.0)
	_check(
		not bool(state.call("is_pickup_available", &"house_timing_tea")),
		"Pickups should stay collected before the respawn timer expires."
	)
	state.call("_process", 1.5)
	_check(
		bool(state.call("is_pickup_available", &"house_timing_tea")),
		"Pickups should respawn after the respawn timer expires."
	)
	_check(
		bool(state.call("collect_pickup", &"house_timing_tea", &"timing_tea", 45.0)),
		"Respawned pickups should be collectable again."
	)
	_check(
		int(state.call("get_item_count", &"timing_tea")) == 2,
		"Collecting a respawned pickup should add stock again."
	)
	state.call("reset")
	_check(not bool(state.call("has_collected_pickup", &"house_timing_tea")), "New game reset should restore pickups.")


func _test_house_inventory_pickups() -> void:
	var state := _get_game_state()
	state.call("reset")
	var config := _fast_config(140)
	config.entry_attempt_delay_min_seconds = 30.0
	config.entry_attempt_delay_max_seconds = 30.0
	var game := _create_game(config)
	await process_frame

	var pickup_root := game.get_node_or_null("InventoryPickups")
	_check(pickup_root != null, "The house should contain fixed minigame item pickups.")
	if pickup_root == null:
		game.queue_free()
		return

	var tea_pickup: TintinInventoryPickup = null
	for pickup in pickup_root.get_children():
		var definition = pickup.get("item_definition")
		if definition != null and definition.item_id == &"timing_tea":
			tea_pickup = pickup as TintinInventoryPickup
			break
	_check(tea_pickup != null, "The house should place a rhythm item pickup.")
	if tea_pickup == null:
		game.queue_free()
		return

	game.main_character.global_position = tea_pickup.global_position
	for _frame in 3:
		await physics_frame
	var interact := InputEventKey.new()
	interact.physical_keycode = KEY_E
	interact.pressed = true
	game._unhandled_input(interact)
	await process_frame

	_check(int(state.call("get_item_count", &"timing_tea")) == 1, "Pressing E near a pickup should add one item.")
	_check(not tea_pickup.visible, "Collected world pickups should be hidden.")
	var pickup_shape := tea_pickup.get_node_or_null("CollisionShape2D") as CollisionShape2D
	_check(
		pickup_shape != null and pickup_shape.disabled,
		"Collected world pickups should disable their collision."
	)
	game._start_round()
	_check(
		int(state.call("get_item_count", &"timing_tea")) == 1,
		"Inventory should persist when a new wave starts."
	)
	game.queue_free()
	await create_timer(0.05).timeout
	var reloaded := _create_game(config)
	await process_frame
	await process_frame
	_check(
		int(state.call("get_item_count", &"timing_tea")) == 1,
		"Inventory should persist after the house scene reloads."
	)
	var reloaded_pickup := reloaded.get_node_or_null(
		"InventoryPickups/TimingTeaPickup"
	) as TintinInventoryPickup
	_check(
		reloaded_pickup != null,
		"Collected pickups should stay in the scene after a house scene reload."
	)
	_check(
		reloaded_pickup != null and not reloaded_pickup.visible,
		"Collected pickups should stay hidden after a house scene reload."
	)
	reloaded.queue_free()
	await create_timer(0.05).timeout


func _test_house_inventory_use_disabled() -> void:
	_reset_session()
	var state := _get_game_state()
	state.call("add_item", &"timing_tea")
	var config := _fast_config(141)
	config.entry_attempt_delay_min_seconds = 30.0
	config.entry_attempt_delay_max_seconds = 30.0
	var game := _create_game(config)
	await process_frame

	_check(
		not game.has_method("use_defense_item"),
		"House exploration should not expose an inventory-use action."
	)
	_check(
		not game._hud._inventory_panel.visible,
		"House exploration should not show a quick-use inventory row."
	)
	_check(
		int(state.call("get_item_count", &"timing_tea")) == 1,
		"House exploration should not consume minigame items."
	)
	game.queue_free()
	await create_timer(0.05).timeout
	_reset_session()


func _test_duel_inventory_stock() -> void:
	_reset_session()
	var state := _get_game_state()
	var config := _fast_config(142)
	var empty_duel := DUEL_SCENE.instantiate()
	empty_duel.gameplay_config = config
	root.add_child(empty_duel)
	await process_frame
	_check(empty_duel._available_defenses.is_empty(), "The duel should not offer unowned defenses.")
	empty_duel.queue_free()
	await create_timer(0.05).timeout

	state.call("add_item", &"guitar")
	var duel := DUEL_SCENE.instantiate()
	duel.gameplay_config = config
	root.add_child(duel)
	await process_frame
	_check(duel._available_defenses.size() == 1, "The duel should offer owned defenses only.")
	_check(duel._defense_row.get_child_count() == 1, "The duel should render one button per owned defense.")
	duel._use_defense(&"mirror")
	_check(int(state.call("get_item_count", &"guitar")) == 1, "Rejected duel use should not consume stock.")
	var button := duel._defense_row.get_child(0) as Button
	_check(button.text.contains("(1)"), "Duel choices should show item quantities.")
	button.emit_signal("pressed")
	await process_frame
	_check(int(state.call("get_item_count", &"guitar")) == 0, "Successful duel use should consume one item.")
	duel.queue_free()
	await create_timer(0.05).timeout
	_reset_session()


func _test_battle_alphabet_only() -> void:
	for code in [KEY_A, KEY_M, KEY_Z]:
		_check(TintinHitCircle.is_alphabet_key(code), "Letters must be playable keys.")
	for code in [KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN, KEY_1, KEY_SPACE, KEY_ENTER]:
		_check(
			not TintinHitCircle.is_alphabet_key(code),
			"Non-letter keys must not be playable."
		)
	for code in TintinHitCircle.KEY_CHOICES:
		_check(TintinHitCircle.is_alphabet_key(code), "Every note key must be a letter.")
	_check(
		TintinBattleMinigame.MAX_ACTIVE_NOTES == 3,
		"The window minigame should allow at most 3 bubbles at once."
	)
	_check(
		TintinBattleMinigame.SPAWN_INTERVAL_MIN > 1.0,
		"Bubbles should spawn staggered in time."
	)

	var battle := BATTLE_SCENE.instantiate()
	battle.auto_start = false
	root.add_child(battle)
	await process_frame
	battle.start_battle(&"second_window")

	var circle := HIT_CIRCLE_SCENE.instantiate()
	battle._spawn_area.add_child(circle)
	circle.configure(battle._rng, 1.0, false)
	circle.note_type = TintinHitCircle.NoteType.KEY
	circle.keycode = KEY_A
	circle.set_managed_key_input(true)
	battle._active_circles.append(circle)

	var ignored := InputEventKey.new()
	ignored.keycode = KEY_LEFT
	ignored.physical_keycode = KEY_LEFT
	ignored.pressed = true
	battle._unhandled_input(ignored)
	_check(not circle.is_resolved(), "Non-letter keys must not resolve a note.")
	_check(battle._player_hp == 100, "Non-letter keys must not damage the player.")

	var letter := InputEventKey.new()
	letter.keycode = KEY_A
	letter.pressed = true
	battle._unhandled_input(letter)
	_check(circle.is_resolved(), "Alphabetic keys must still resolve notes.")

	battle.queue_free()
	await create_timer(0.05).timeout


func _test_chimney_dodge() -> void:
	var dodge := DODGE_SCENE.instantiate()
	dodge.auto_start = false
	root.add_child(dodge)
	await process_frame

	var results: Array[bool] = []
	dodge.dodge_finished.connect(func(victory: bool) -> void: results.append(victory))

	dodge.start_dodge(&"chimney")
	_check(dodge.is_running(), "The chimney dodge should start.")
	_check(dodge.visible, "The chimney dodge should be visible while running.")
	_check(dodge._hp == 100, "The chimney dodge should start with full health.")
	_check(
		not dodge._result_panel.visible,
		"The result panel should stay hidden during the dodge."
	)

	var start_x: float = dodge._player.position.x
	dodge.set_move_input(true, false)
	for _frame in range(10):
		await process_frame
	dodge.set_move_input(false, false)
	_check(dodge._player.position.x < start_x, "A should move the player to the left.")

	var ignored := InputEventKey.new()
	ignored.keycode = KEY_LEFT
	ignored.pressed = true
	dodge._unhandled_input(ignored)
	_check(
		not dodge._move_left and not dodge._move_right,
		"Non-letter keys must not move the player in the dodge."
	)

	dodge._spawn_projectile()
	_check(dodge._objects.size() == 1, "Tintín should throw objects.")
	dodge._take_hit()
	_check(dodge._hp == 80, "Hits should reduce the player's health.")

	dodge._finish_dodge(true)
	_check(dodge._result_panel.visible, "Finishing the dodge should show the result panel.")
	_check(dodge._result_title.text == "VICTORIA", "A survived round should be a victory.")
	dodge._on_continue_pressed()
	_check(results.size() == 1 and results[0], "Continuing should report the dodge result.")
	_check(not dodge.visible, "Continuing should hide the dodge overlay.")

	dodge.queue_free()
	await create_timer(0.05).timeout


func _test_house_minigame_routing() -> void:
	var config := _fast_config(131)
	config.entry_attempt_delay_min_seconds = 30.0
	config.entry_attempt_delay_max_seconds = 30.0
	var game := _create_game(config)
	await process_frame

	_start_house_encounter(game, &"chimney")
	_check(game.chimney_dodge.is_running(), "The chimney must start the dodge minigame.")
	_check(
		not game.tintin_battle._battle_active,
		"The chimney must not start the music battle."
	)
	game.chimney_dodge._finish_dodge(true)
	game.chimney_dodge._on_continue_pressed()
	await process_frame
	_check(not game._battle_active, "Finishing the chimney dodge should unlock the house.")
	_check(game._wave_number == 2, "Winning the chimney dodge should advance the wave.")

	game.queue_free()
	await create_timer(0.05).timeout
	_reset_session()

	var window_config := _fast_config(132)
	window_config.entry_attempt_delay_min_seconds = 30.0
	window_config.entry_attempt_delay_max_seconds = 30.0
	var window_game := _create_game(window_config)
	await process_frame

	_start_house_encounter(window_game, &"second_window")
	_check(
		window_game.tintin_battle._battle_active,
		"The window must start the music battle."
	)
	_check(
		not window_game.chimney_dodge.is_running(),
		"The window must not start the chimney dodge."
	)

	window_game.queue_free()
	await create_timer(0.05).timeout
	_reset_session()

	var first_window_config := _fast_config(134)
	first_window_config.entry_attempt_delay_min_seconds = 30.0
	first_window_config.entry_attempt_delay_max_seconds = 30.0
	var first_window_game := _create_game(first_window_config)
	await process_frame

	_start_house_encounter(first_window_game, &"first_window")
	_check(
		first_window_game.first_window_barricade.is_running(),
		"The first window must start the barricade minigame."
	)
	_check(
		not first_window_game.tintin_battle._battle_active,
		"The first window must not start the music battle."
	)

	first_window_game.queue_free()
	await create_timer(0.05).timeout
	_reset_session()


func _test_entry_alternation() -> void:
	_reset_session()
	var config := _fast_config(133)
	config.entry_attempt_delay_min_seconds = 30.0
	config.entry_attempt_delay_max_seconds = 30.0
	var game := _create_game(config)
	await process_frame

	# Simula seis oleadas seguidas por la misma ruta que usa una victoria
	# (_choose_entry_point -> _begin_entry_attempt -> _start_round). Tintín
	# debe poder elegir cualquiera de las dos ventanas o la chimenea,
	# sin repetir la misma entrada en oleadas consecutivas.
	var seen: Array[StringName] = []
	for _wave in range(6):
		var entry_point := game._choose_entry_point()
		_check(
			entry_point == &"first_window"
				or entry_point == &"second_window"
				or entry_point == &"chimney",
			"Cada oleada debe elegir una ventana o la chimenea."
		)
		if not seen.is_empty():
			_check(
				entry_point != seen.back(),
				"Tintín no debe repetir la misma entrada en dos oleadas seguidas."
			)
		seen.append(entry_point)

		game._active_entry = entry_point
		game._last_entry = entry_point
		TintinDuel.last_entry_point = entry_point
		game._start_round()
		_check(
			game._last_entry == entry_point,
			"Empezar una oleada nueva no debe borrar la última entrada."
		)

	_check(seen.size() == 6, "Deben procesarse las seis oleadas de prueba.")

	# La alternancia también debe sobrevivir a una recarga de la escena.
	var last_seen: StringName = seen.back()
	game.queue_free()
	await create_timer(0.05).timeout

	var reloaded := _create_game(config)
	await process_frame
	_check(
		reloaded._last_entry == last_seen,
		"La última entrada debe restaurarse desde la sesión al recargar la casa."
	)
	_check(
		reloaded._choose_entry_point() != last_seen,
		"Tras recargar, Tintín debe seguir alternando la entrada."
	)

	reloaded.queue_free()
	await create_timer(0.05).timeout
	_reset_session()


func _start_house_encounter(game: TintinGameHouse, entry_point: StringName) -> void:
	game._state = TintinGameHouse.RunState.ENTRY_ALERT
	game._active_entry = entry_point
	game._near_entries[entry_point] = true
	game._entry_timeout = 30.0
	game.tintin.start_stalking(entry_point, true)


func _test_patrol_movement() -> void:
	var config := _fast_config(124)
	config.patrol_speed = 100.0
	config.entry_attempt_delay_min_seconds = 30.0
	config.entry_attempt_delay_max_seconds = 30.0
	var game := _create_game(config)
	await process_frame

	var start_position := game.tintin.global_position
	await create_timer(0.3).timeout
	var moved_distance := game.tintin.global_position.distance_to(start_position)
	_check(moved_distance > 10.0, "Tintín should move along his patrol route.")
	_check(
		str(game.tintin._visual.animation).begins_with("walk_"),
		"Tintín should use his walking animation while patrolling."
	)

	game.queue_free()
	await create_timer(0.05).timeout


func _test_whistle_interval() -> void:
	var config := _fast_config(125)
	var game := _create_game(config)
	await process_frame

	for _attempt in range(100):
		var interval := game._roll_whistle_interval()
		_check(interval >= 3.0 and interval <= 8.0, "Every whistle interval must stay between 3 and 8 seconds.")
	_check(
		game._whistle_cooldown >= 3.0 and game._whistle_cooldown <= 8.0,
		"The first whistle should wait a random 3-8 seconds."
	)

	game._whistle_cooldown = 0.001
	await create_timer(0.05).timeout
	_check(
		game._whistle_cooldown >= 3.0 and game._whistle_cooldown <= 8.0,
		"After whistling, Tintín should schedule another 3-8 second interval."
	)

	game.queue_free()
	await create_timer(0.05).timeout


func _test_entry_alert_and_timeout() -> void:
	var config := _fast_config(126)
	config.entry_attempt_delay_min_seconds = 0.1
	config.entry_attempt_delay_max_seconds = 0.1
	config.defense_timeout_seconds = 0.2
	config.patrol_speed = 300.0
	var game := _create_game(config)

	var reached_alert := await _wait_until(
		func() -> bool: return game._state == TintinGameHouse.RunState.ENTRY_ALERT,
		2.0
	)
	_check(reached_alert, "Tintín should reach the window or chimney and alert the player.")
	if not reached_alert:
		game.queue_free()
		return

	_check(
		game._active_entry == &"first_window"
			or game._active_entry == &"second_window"
			or game._active_entry == &"chimney",
		"Tintín should only target a window or the chimney."
	)
	var active_label: String = game._entry_label(game._active_entry)
	_check(
		game._hud._status_label.text.contains(active_label.to_upper()),
		"The alert should tell the player where Tintín is trying to enter."
	)
	_check(
		game.tintin.global_position.is_equal_approx(
			TintinGameHouse.ENTRY_POINTS[game._active_entry]["outside_position"]
		),
		"Tintín should wait outside the targeted entry."
	)

	var reached_qte := await _wait_until(func() -> bool: return game._qte_active, 1.0)
	_check(reached_qte, "Ignoring the alert should start the escape quick time event.")
	_check(not game._run_finished, "A timeout should no longer end the game immediately.")
	if not reached_qte:
		game.queue_free()
		return

	var qte := game._escape_qte
	_check(qte.is_active(), "The escape quick time event should be running.")
	_check(
		qte.is_showing_instructions(),
		"The escape QTE should explain the controls before starting."
	)
	_check(qte.get_total_hits() == config.escape_qte_hits, "The QTE should use the configured hit count.")
	_check(qte.size.x > 0.0 and qte.size.y > 0.0, "The QTE overlay should fill the viewport.")
	_check(
		qte.get_marker_position() == 0.0,
		"The marker should stay still while the instructions are shown."
	)

	qte.continue_after_instructions()
	await process_frame
	_check(not qte.is_showing_instructions(), "E or Space should dismiss the instructions.")
	_check(qte.is_active(), "Dismissing the instructions should keep the QTE running.")

	for _hit in range(config.escape_qte_hits):
		qte._marker_t = qte.get_target_center()
		qte.try_hit()
	await process_frame

	_check(not game._run_finished, "Passing every hit should let the player escape.")
	_check(game._qte_active == false, "A successful escape should close the QTE.")
	_check(game._state == TintinGameHouse.RunState.PATROLLING, "A successful escape should resume the wave.")
	_check(
		int(_get_game_state().get("escape_count")) == 1,
		"A successful escape should use one of the three allowed escapes."
	)

	game.queue_free()
	await create_timer(0.05).timeout

	var reload_config := _fast_config(134)
	reload_config.entry_attempt_delay_min_seconds = 30.0
	reload_config.entry_attempt_delay_max_seconds = 30.0
	var reloaded := _create_game(reload_config)
	await process_frame
	_check(
		reloaded._escape_count() == 1,
		"The escape count should persist when the house scene reloads."
	)
	reloaded.queue_free()
	await create_timer(0.05).timeout
	_reset_session()


func _test_escape_qte_failure_and_limit() -> void:
	_reset_session()
	var minigame_config := _fast_config(137)
	minigame_config.entry_attempt_delay_min_seconds = 30.0
	minigame_config.entry_attempt_delay_max_seconds = 30.0
	var minigame_game := _create_game(minigame_config)
	await process_frame
	minigame_game._on_battle_finished(false)
	_check(
		minigame_game._qte_active,
		"Losing a house minigame should start the escape QTE instead of ending the run."
	)
	_check(
		not minigame_game._run_finished,
		"Losing a minigame should not end the run before the escape QTE is resolved."
	)
	minigame_game.queue_free()
	await create_timer(0.05).timeout
	_reset_session()

	var failure_config := _fast_config(135)
	failure_config.entry_attempt_delay_min_seconds = 30.0
	failure_config.entry_attempt_delay_max_seconds = 30.0
	var failure_game := _create_game(failure_config)
	await process_frame

	failure_game._start_escape_attempt()
	_check(failure_game._qte_active, "The house should start the escape QTE.")
	_check(failure_game._escape_qte.is_active(), "The QTE should accept input while active.")
	_check(
		failure_game._escape_qte.is_showing_instructions(),
		"The QTE should explain the controls before the first hit."
	)
	failure_game._escape_qte.continue_after_instructions()
	failure_game._escape_qte._marker_t = -1.0
	failure_game._escape_qte.try_hit()
	await process_frame

	_check(failure_game._run_finished, "Missing a hit should end the run.")
	_check(failure_game._hud._ending_panel.visible, "A failed escape should show the ending panel.")
	_check(
		failure_game._hud._ending_title_label.text == "DERROTA",
		"A failed escape should end with a defeat."
	)

	failure_game.queue_free()
	await create_timer(0.05).timeout
	_reset_session()

	var limit_config := _fast_config(136)
	limit_config.entry_attempt_delay_min_seconds = 30.0
	limit_config.entry_attempt_delay_max_seconds = 30.0
	var limit_game := _create_game(limit_config)
	await process_frame
	_get_game_state().set("escape_count", TintinGameHouse.MAX_ESCAPES)
	limit_game._state = TintinGameHouse.RunState.ENTRY_ALERT
	limit_game._active_entry = &"second_window"
	limit_game._entry_timeout = 0.01
	await _wait_until(func() -> bool: return limit_game._run_finished, 0.5)

	_check(limit_game._run_finished, "The fourth entry should trigger Game Over immediately.")
	_check(
		not limit_game._qte_active,
		"The fourth entry should not offer another escape QTE."
	)
	_check(
		limit_game._hud._ending_title_label.text == "DERROTA",
		"The fourth entry should show the full Game Over panel."
	)

	limit_game.queue_free()
	await create_timer(0.05).timeout
	_reset_session()


func _test_player_prepares_duel() -> void:
	var config := _fast_config(127)
	config.entry_attempt_delay_min_seconds = 0.1
	config.entry_attempt_delay_max_seconds = 0.1
	config.defense_timeout_seconds = 30.0
	config.patrol_speed = 300.0
	var game := _create_game(config)

	var reached_alert := await _wait_until(
		func() -> bool: return game._state == TintinGameHouse.RunState.ENTRY_ALERT,
		2.0
	)
	_check(reached_alert, "Tintín should reach an entry before the duel can start.")
	if not reached_alert:
		game.queue_free()
		return

	var entry_point: StringName = game._active_entry
	game.main_character.global_position = TintinGameHouse.ENTRY_POINTS[entry_point]["inside_position"]
	for _frame in 6:
		await physics_frame
	_check(
		game._near_entries.has(entry_point),
		"The player should detect the active entry when standing next to it."
	)

	var requested_entries: Array[StringName] = []
	game.duel_requested.connect(func(requested_entry: StringName) -> void:
		requested_entries.append(requested_entry)
	)
	game._prepare_duel()
	_check(
		requested_entries.size() == 1 and requested_entries[0] == entry_point,
		"Preparing the duel should request the active entry."
	)
	_check(TintinDuel.entry_point == entry_point, "The duel should receive the active entry.")
	_check(TintinDuel.wave_number == game._wave_number, "The duel should receive the current wave.")

	game.queue_free()
	await create_timer(0.05).timeout
	_reset_session()


func _test_duel_victory() -> void:
	_reset_session()
	_get_game_state().call("add_item", &"mirror", 4)
	TintinDuel.entry_point = &"second_window"
	TintinDuel.wave_number = 1

	var config := _fast_config(128)
	config.whistle_action_weight = 1.0
	config.reinforce_action_weight = 0.0
	config.attack_action_weight = 0.0
	config.whistle_charm = 0.0
	var duel := DUEL_SCENE.instantiate()
	duel.gameplay_config = config
	root.add_child(duel)
	await process_frame

	_check(duel._combat != null and duel._combat.is_in_encounter(), "The duel should start in combat.")
	_check(duel._combat.is_player_turn(), "The player should act first in the duel.")
	_check(duel._result_panel.visible == false, "The result panel should stay hidden during combat.")

	for _turn in range(4):
		if duel._combat_finished:
			break
		duel._use_defense(&"mirror")
		await process_frame

	_check(duel._combat_finished, "The duel should finish when Tintín's Stalking reaches zero.")
	_check(TintinDuel.last_result == &"victory", "Winning the duel should store a victory.")
	_check(TintinDuel.cleared_wave == 1, "The first victory should clear wave one.")
	_check(TintinDuel.next_wave == 2, "Winning wave one should unlock wave two.")
	_check(duel._result_panel.visible, "Winning should show the result panel.")
	_check(
		duel._result_title.text.contains("primera oleada"),
		"Winning wave one should announce that the first wave was cleared."
	)

	duel.queue_free()
	await create_timer(0.05).timeout
	_reset_session()


func _test_duel_defeat() -> void:
	_reset_session()
	_get_game_state().call("add_item", &"mirror")
	TintinDuel.entry_point = &"chimney"
	TintinDuel.wave_number = 1

	var config := _fast_config(129)
	config.whistle_action_weight = 0.0
	config.reinforce_action_weight = 0.0
	config.attack_action_weight = 1.0
	config.attack_charm = 100.0
	config.unprotected_attack_charm_bonus = 0.0
	config.initial_charm = 0.0
	var duel := DUEL_SCENE.instantiate()
	duel.gameplay_config = config
	root.add_child(duel)
	await process_frame

	duel._use_defense(&"mirror")
	await process_frame

	_check(duel._combat_finished, "Tintín winning should finish the duel.")
	_check(TintinDuel.last_result == &"defeat", "Losing the duel should store a defeat.")
	_check(duel._result_panel.visible, "Losing should show the result panel.")
	_check(duel._result_title.text == "Has perdido", "Losing should tell the player the game is over.")

	duel.queue_free()
	await create_timer(0.05).timeout
	_reset_session()


func _test_house_victory_banner() -> void:
	_reset_session()
	TintinDuel.last_result = &"victory"
	TintinDuel.next_wave = 2
	TintinDuel.cleared_wave = 1

	var config := _fast_config(130)
	config.entry_attempt_delay_min_seconds = 30.0
	config.entry_attempt_delay_max_seconds = 30.0
	var game := _create_game(config)
	await process_frame

	_check(game._wave_number == 2, "Returning after a victory should advance to the next wave.")
	_check(
		game._hud._prompt_label.text.contains("PRIMERA OLEADA"),
		"Returning after wave one should announce the first wave victory."
	)
	_check(TintinDuel.last_result == &"", "The house should consume the pending duel result.")

	game.queue_free()
	await create_timer(0.05).timeout
	_reset_session()


func _create_game(config: TintinGameplayConfig) -> TintinGameHouse:
	var game := GAME_SCENE.instantiate() as TintinGameHouse
	game.gameplay_config = config
	root.add_child(game)
	return game


func _fast_config(seed_value: int) -> TintinGameplayConfig:
	var config := DEFAULT_CONFIG.duplicate(true) as TintinGameplayConfig
	config.random_seed = seed_value
	config.entry_attempt_delay_min_seconds = 0.05
	config.entry_attempt_delay_max_seconds = 0.05
	config.defense_timeout_seconds = 30.0
	config.patrol_speed = 120.0
	config.whistle_interval_min_seconds = 3.0
	config.whistle_interval_max_seconds = 8.0
	config.stalking_delay_min_seconds = 0.05
	config.stalking_delay_max_seconds = 0.05
	config.retreat_duration_seconds = 0.05
	config.whistle_action_weight = 1.0
	config.reinforce_action_weight = 0.0
	config.attack_action_weight = 0.0
	return config


func _wait_until(condition: Callable, timeout_seconds: float) -> bool:
	var elapsed := 0.0
	while elapsed < timeout_seconds:
		if condition.call():
			return true
		await create_timer(0.01).timeout
		elapsed += 0.01
	return condition.call()


func _reset_session() -> void:
	TintinDuel.last_result = &""
	TintinDuel.entry_point = &"second_window"
	TintinDuel.last_entry_point = &""
	TintinDuel.wave_number = 1
	TintinDuel.next_wave = 1
	TintinDuel.cleared_wave = 0
	var state := root.get_node_or_null("GameState")
	if state != null and state.has_method("reset"):
		state.call("reset")
	var game_data := root.get_node_or_null("GameData")
	if game_data == null:
		game_data = GAME_DATA_SCRIPT.new()
		game_data.name = "GameData"
		root.add_child(game_data)
	game_data.set("intro_completed", true)


func _get_game_state() -> Node:
	var state := root.get_node_or_null("GameState")
	if state == null:
		state = GAME_STATE_SCRIPT.new()
		state.name = "GameState"
		root.add_child(state)
	return state


func _check(condition: bool, message: String) -> void:
	if condition:
		return
	_failures += 1
	push_error(message)
