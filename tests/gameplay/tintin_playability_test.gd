extends SceneTree

const GAME_SCENE := preload("res://scenes/Game/Game_House/game_house.tscn")
const DEFAULT_CONFIG: TintinGameplayConfig = preload("res://resources/gameplay/gameplay_config.tres")
const TintinController = preload("res://scenes/characters/El_Tintin/tintin.gd")

var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	await _test_house_exit_setup()
	if _failures > 0:
		quit(1)
		return

	await _test_entry_selection_has_available_defense()
	if _failures > 0:
		quit(1)
		return

	await _test_location_gated_defenses()
	if _failures > 0:
		quit(1)
		return

	await _test_defenses_work_during_combat()
	if _failures > 0:
		quit(1)
		return

	await _test_visual_clue_markers()
	if _failures > 0:
		quit(1)
		return

	await _test_seed_replay()
	if _failures > 0:
		quit(1)
		return

	await _test_three_wave_run()
	if _failures > 0:
		quit(1)
		return

	await _test_dawn_victory()
	if _failures > 0:
		quit(1)
		return

	await _test_charm_defeat()
	if _failures > 0:
		quit(1)
		return

	print("Tintín playability tests passed.")
	quit()


func _test_house_exit_setup() -> void:
	var game := GAME_SCENE.instantiate() as TintinGameHouse
	root.add_child(game)
	_check(game.entrance == game.get_node("MainDoor"), "House exit should bind the root MainDoor.")
	_check((game.entrance.collision_mask & 4) != 0, "House exit should detect the player's collision layer.")
	_check(
		game.entrance.body_entered.is_connected(game._on_entrance_body_entered),
		"House exit should connect body_entered."
	)
	game.queue_free()
	await create_timer(0.1).timeout


func _test_entry_selection_has_available_defense() -> void:
	var config := _fast_config(739)
	config.wave_interval_seconds = 30.0
	var game := _create_game(config)

	for seed_value in range(1, 21):
		game._repels = 0
		game._last_entry_point = &""
		game._rng.seed = seed_value
		_check(
			game._choose_entry_point() == &"chimney",
			"Only chimney should be chosen before Guitar's first repel unlocks other entries."
		)

	for seed_value in range(1, 21):
		game._repels = 1
		game._last_entry_point = &"chimney"
		game._rng.seed = seed_value
		_check(
			game._choose_entry_point() == &"front_door",
			"After one repel, front door should be chosen when chimney was used last."
		)

	for seed_value in range(1, 21):
		game._repels = 2
		game._last_entry_point = &"front_door"
		game._rng.seed = seed_value
		var entry_point: StringName = game._choose_entry_point()
		_check(
			entry_point == &"chimney" or entry_point == &"window",
			"Window and chimney should be valid after two repels, without repeating front door."
		)

	game.queue_free()
	await create_timer(0.1).timeout


func _test_visual_clue_markers() -> void:
	var config := _fast_config(347)
	config.decoy_chance = 1.0
	var game := _create_game(config)
	var woods_marker := game._hud.find_child("Woods", true, false) as Label
	_check(woods_marker != null, "HUD should show a labeled woods clue marker.")
	if woods_marker != null:
		_check(woods_marker.text.begins_with("[~]"), "Hidden Tintín should show a distant woods cue.")

	var waves: Array = []
	game.wave_started.connect(func(number: int, entry: StringName, clue: StringName, decoy: bool, aggression: bool) -> void:
		waves.append([number, entry, clue, decoy, aggression])
	)
	if not await _wait_until(func() -> bool: return not waves.is_empty(), 1.0):
		_check(false, "Wave did not start for visual clue test.")
		game.queue_free()
		return

	var clue_entry: StringName = waves[0][2]
	var true_entry: StringName = waves[0][1]
	var clue_marker := game._hud.find_child(_entry_marker_name(clue_entry), true, false) as Label
	var true_marker := game._hud.find_child(_entry_marker_name(true_entry), true, false) as Label
	_check(clue_marker != null, "HUD should have a marker for each entry point.")
	_check(true_marker != null, "HUD should have a marker for Tintín's true entry.")
	if clue_marker != null:
		_check(clue_marker.text.begins_with("[?]"), "Decoy clue should have a distinct visual marker.")
	if true_marker != null:
		_check(true_marker.text.begins_with("[ ]"), "Decoy clue must not reveal Tintín's true entry.")

	game.queue_free()
	await create_timer(0.1).timeout

	var accurate_config := _fast_config(348)
	accurate_config.decoy_chance = 1.0
	accurate_config.whistle_accuracy_base = 100.0
	accurate_config.whistle_accuracy_max = 100.0
	var accurate_game := _create_game(accurate_config)
	accurate_game._woods_ear_level = 1
	var accurate_waves: Array = []
	accurate_game.wave_started.connect(func(number: int, entry: StringName, clue: StringName, decoy: bool, aggression: bool) -> void:
		accurate_waves.append([number, entry, clue, decoy, aggression])
	)
	if await _wait_until(func() -> bool: return not accurate_waves.is_empty(), 1.0):
		var actual_entry: StringName = accurate_waves[0][1]
		var corrected_marker := accurate_game._hud.find_child(
			_entry_marker_name(actual_entry),
			true,
			false
		) as Label
		_check(corrected_marker != null and corrected_marker.text.begins_with("[!]"), "Woods Ear should mark a correctly recovered clue as reliable.")
	else:
		_check(false, "Wave did not start for Woods Ear visual clue test.")
	accurate_game.queue_free()
	await create_timer(0.1).timeout


func _test_location_gated_defenses() -> void:
	var config := _fast_config(419)
	config.wave_interval_seconds = 30.0
	config.stalking_delay_min_seconds = 30.0
	config.stalking_delay_max_seconds = 30.0
	var game := _create_game(config)
	var mirror := game.get_node("Mirror") as Area2D
	var guitar := game.get_node("Guitar") as Area2D
	var seeds := game.get_node("Window_seeds") as Area2D
	for spot in [mirror, guitar, seeds]:
		_check((spot.collision_mask & 4) != 0, "%s should detect the player." % spot.name)
		_check(not spot.body_entered.get_connections().is_empty(), "%s should handle player proximity." % spot.name)
	_check(
		_find_button(game._hud, "Ventana cerrada") == null,
		"Window state must not be controlled by a HUD button."
	)

	game.tintin.start_stalking(&"front_door")
	_press_interact(game)
	_check(not game._window_open, "Window must not open when the player is away from it.")
	_press_key(game, KEY_Q)
	_check(not game._window_open, "Q outside the window must not change its state.")
	await _move_player_to_spot(game, &"Window_seeds")
	var guitar_button := _find_button(game._hud, "Guitarra")
	_check(guitar_button != null and guitar_button.disabled, "HUD defense buttons should stay disabled at the wrong entry.")
	_press_interact(game)
	_check(game._window_open, "E at the window should open it.")
	_check(
		game.tintin.get_state() == TintinController.State.STALKING,
		"Opening a closed window must not also use Rice Seeds."
	)
	_press_interact(game)
	_check(game._window_open, "Unavailable Rice Seeds must not close the window.")
	_check(
		game._hud._message_label.text == "La amenaza aún no está en esta entrada.",
		"E with an open window should report when Tintín is not at the window."
	)

	await _move_player_to_spot(game, &"Mirror")
	_press_key(game, KEY_Q)
	_check(game._window_open, "Q outside the window must not close it.")

	await _move_player_to_spot(game, &"Window_seeds")
	_press_key(game, KEY_Q)
	_check(not game._window_open, "Q at the window should close it.")
	_check(
		game.tintin.get_state() == TintinController.State.STALKING,
		"A defense must not work when Tintín is stalking a different entry."
	)

	game._start_new_run(config.random_seed + 1)
	game._repels = 1
	game.tintin.start_stalking(&"front_door")
	await _move_player_to_spot(game, &"Mirror")
	_press_interact(game)
	_check(is_equal_approx(game.tintin.get_stalking(), 35.0), "Mirror should work at the front door while the window is closed.")

	game._start_new_run(config.random_seed + 2)
	game._repels = 2
	game.tintin.start_stalking(&"window")
	await _move_player_to_spot(game, &"Window_seeds")
	_press_interact(game)
	_check(game._window_open, "E at the window should open it before Rice Seeds can be used.")
	_check(is_equal_approx(game.tintin.get_stalking(), 60.0), "Opening the window must not also use Rice Seeds.")
	_press_interact(game)
	_check(is_equal_approx(game.tintin.get_stalking(), 50.0), "Rice seeds should work at the configured window entry.")
	game._on_defense_selected(&"rice_seeds")
	_check(is_equal_approx(game.tintin.get_stalking(), 40.0), "Nearby HUD defense action should still throw Rice Seeds.")
	_press_key(game, KEY_Q)
	_check(not game._window_open, "Q at the window should close it.")
	var stalking_after_seeds := game.tintin.get_stalking()
	game._on_defense_selected(&"rice_seeds")
	_check(
		is_equal_approx(game.tintin.get_stalking(), stalking_after_seeds),
		"Rice Seeds must not work while the window is closed."
	)
	_check(
		game._hud._message_label.text == "Abre la ventana antes de usar las semillas de arroz.",
		"Closed-window Rice Seeds should explain how to become available."
	)
	_press_interact(game)
	_check(game._window_open, "E should open the window after it was closed.")
	game._repels = 1
	_press_interact(game)
	_check(game._window_open, "Locked Rice Seeds must not close an open window.")
	_check(
		game._hud._message_label.text == "Esta defensa se desbloquea tras 2 repelido(s).",
		"E should explain why Rice Seeds cannot be used."
	)
	await _move_player_to_spot(game, &"Mirror")
	_press_key(game, KEY_Q)
	_check(game._window_open, "Q outside the window must not close it.")
	await _move_player_to_spot(game, &"Window_seeds")
	_press_key(game, KEY_Q)
	_check(not game._window_open, "Q at the window should close it.")

	game._start_new_run(config.random_seed + 3)
	game.tintin.start_stalking(&"chimney")
	await _move_player_to_spot(game, &"Guitar")
	guitar_button = _find_button(game._hud, "Guitarra")
	_check(guitar_button != null and not guitar_button.disabled, "The matching defense should be enabled at its entry.")
	_press_interact(game)
	_check(
		game.tintin.get_state() == TintinController.State.HIDDEN,
		"Guitar at the chimney should dismiss Tintín when E is pressed nearby."
	)
	_check(game._repels == 1, "Successful physical defense should count one repel.")
	game.queue_free()
	await create_timer(0.1).timeout


func _test_defenses_work_during_combat() -> void:
	var config := _fast_config(587)
	config.wave_interval_seconds = 30.0
	config.whistle_action_weight = 1.0
	config.reinforce_action_weight = 0.0
	config.attack_action_weight = 0.0
	var game := _create_game(config)

	for test_case in [
		[0, &"chimney", &"Guitar", 45.0, 10.0],
		[1, &"front_door", &"Mirror", 35.0, 10.0],
		[2, &"window", &"Window_seeds", 50.0, 0.0],
	]:
		game._start_new_run(game._run_seed + 1)
		game._repels = test_case[0]
		if test_case[1] == &"front_door":
			await _move_player_to_spot(game, &"Window_seeds")
			_press_interact(game)
		await _move_player_to_spot(game, test_case[2])
		game.tintin.start_stalking(test_case[1], true)
		_check(game._combat.is_player_turn(), "%s should allow a player action when combat starts." % test_case[2])
		if test_case[1] == &"window":
			_press_interact(game)
			_check(game._window_open, "Window entry defense should first require opening the window.")
			game._on_defense_selected(&"rice_seeds")
		else:
			_press_interact(game)
		_check(
			is_equal_approx(game.tintin.get_stalking(), test_case[3]),
			"%s should reduce Tintín's Stalking during combat." % test_case[2]
		)
		_check(
			is_equal_approx(game._combat.get_charm(), test_case[4]),
			"%s should resolve its configured enemy-turn effect." % test_case[2]
		)
		_check(game._combat.is_player_turn(), "Player turn should return after the enemy acts.")

	game.queue_free()
	await create_timer(0.1).timeout


func _move_player_to_spot(game: TintinGameHouse, spot_name: StringName) -> void:
	var spot := game.get_node(str(spot_name)) as Area2D
	game.main_character.global_position = spot.global_position
	for _frame in 5:
		await physics_frame
	_check(
		game._nearby_defense_spots.has(spot_name),
		"%s should detect the player through physics overlap." % spot_name
	)


func _press_interact(game: TintinGameHouse) -> void:
	_press_key(game, KEY_E)


func _press_key(game: TintinGameHouse, keycode: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = keycode
	event.physical_keycode = keycode
	event.pressed = true
	game.call("_unhandled_input", event)


func _entry_marker_name(entry_point: StringName) -> String:
	match entry_point:
		&"window":
			return "Window"
		&"front_door":
			return "FrontDoor"
		&"chimney":
			return "Chimney"
		_:
			return "Woods"


func _find_button(parent: Node, button_text: String) -> Button:
	for child_index in range(parent.get_child_count() - 1, -1, -1):
		var child := parent.get_child(child_index)
		if child is Button and (child as Button).text == button_text:
			return child as Button
		var nested := _find_button(child, button_text)
		if nested != null:
			return nested
	return null


func _test_seed_replay() -> void:
	var first := await _first_wave_record(_fast_config(9137))
	var replay := await _first_wave_record(_fast_config(9137))
	_check(first == replay, "Same seed must reproduce the first wave and decoy.")


func _first_wave_record(config: TintinGameplayConfig) -> Array:
	var game := _create_game(config)
	var waves: Array = []
	game.wave_started.connect(func(number: int, entry: StringName, clue: StringName, decoy: bool, aggression: bool) -> void:
		waves.append([number, entry, clue, decoy, aggression])
	)
	var started := await _wait_until(func() -> bool: return not waves.is_empty(), 1.0)
	_check(started, "A wave should start after its configured interval.")
	var record: Array = waves[0] if not waves.is_empty() else []
	game.queue_free()
	await create_timer(0.1).timeout
	return record


func _test_three_wave_run() -> void:
	var game := _create_game(_fast_config(417317))
	var waves: Array = []
	var transitions: Array = []
	var outcomes: Array[StringName] = []
	game.tintin.state_changed.connect(func(previous: int, current: int) -> void:
		transitions.append([previous, current])
	)
	game.wave_started.connect(func(number: int, entry: StringName, clue: StringName, decoy: bool, aggression: bool) -> void:
		waves.append([number, entry, clue, decoy, aggression])
	)
	game.run_finished.connect(func(outcome: StringName) -> void: outcomes.append(outcome))

	if not await _wait_until(func() -> bool: return waves.size() >= 1, 1.0):
		_check(false, "First wave did not start.")
		game.queue_free()
		return
	_check(waves[0][3], "Configured decoy chance must produce one decoy in the first wave.")
	_check(waves[0][1] != waves[0][2], "A decoy clue must identify a different entry before Woods Ear.")
	_check(not waves[0][4], "Aggression must not skip the stalking delay before wave three.")

	_check(game._combat.use_defense(&"guitar", 0, false), "Starting guitar should dismiss Tintín during STALKING.")
	_check(game._upgrade_pending, "A repel should require a book upgrade before the next wave.")
	_check(game._hud._book_button.disabled, "Book access should be locked while choosing an upgrade.")
	game._on_book_selected()
	_press_interact(game)
	_check(not game._window_open, "Window state should not change while choosing an upgrade.")
	_check(game._hud._upgrade_panel.visible, "Opening the book must not hide a pending upgrade choice.")
	game._on_upgrade_selected(&"woods_ear")

	if not await _wait_until(func() -> bool: return waves.size() >= 2, 1.0):
		_check(false, "Second wave did not start.")
		game.queue_free()
		return
	_check(waves[1][1] != waves[0][1], "Consecutive waves must use different entries.")
	_check(game._combat.whistle_back(), "Whistling back should dismiss a stalking Tintín.")
	game._on_upgrade_selected(&"steady_resolve")
	var mirror_is_available := false
	for defense in game._combat.get_available_defenses(1, false):
		mirror_is_available = mirror_is_available or defense.defense_id == &"mirror"
	_check(mirror_is_available, "Mirror should remain available while the window is closed.")

	if not await _wait_until(func() -> bool: return waves.size() >= 3, 1.0):
		_check(false, "Third wave did not start.")
		game.queue_free()
		return
	_check(waves[2][4], "Wave three aggression should use the configured immediate-attack chance.")
	_check(waves[2][1] != waves[1][1], "Third wave must not repeat the preceding entry.")
	_check(game._combat.is_in_encounter(), "Aggressive wave should start a combat encounter.")

	await _move_player_to_spot(game, &"Window_seeds")
	_press_interact(game)
	_check(game._combat.use_defense(&"mirror", 2, true), "Mirror should work when the window is open.")
	_check(game._combat.use_defense(&"rice_seeds", 2, true), "Rice seeds should be unlocked after two repels.")
	_check(game._combat.use_defense(&"guitar", 2, true), "Guitar should remain available in combat.")
	_check(game._combat.use_defense(&"mirror", 2, true), "Mirror should finish combat when Stalking reaches zero.")
	game._on_upgrade_selected(&"woods_ear")
	_check(outcomes.is_empty(), "Three repels must not end the run before dawn.")
	_check(not game._hud._ending_panel.visible, "Three repels must not show an ending before dawn.")
	_check(game._repels == 3, "The run should count each successful repel once.")
	game._on_book_selected()
	_check(not game._hud._ending_panel.visible, "Opening the book must not trigger an ending.")
	for transition in transitions:
		_check(_is_legal_transition(transition[0], transition[1]), "Observed Tintín transition must be allowed.")
	game.queue_free()
	await create_timer(0.1).timeout


func _test_dawn_victory() -> void:
	var config := _fast_config(831)
	config.wave_interval_seconds = 60.0
	var game := _create_game(config)
	game._start_wave()
	game._elapsed_seconds = config.dawn_duration_seconds - 0.01
	var outcomes: Array[StringName] = []
	game.run_finished.connect(func(outcome: StringName) -> void: outcomes.append(outcome))

	_check(
		game.tintin.get_state() == TintinController.State.STALKING,
		"Tintín should still be stalking when the player reaches dawn."
	)
	_check(
		await _wait_until(func() -> bool: return not outcomes.is_empty(), 0.5),
		"Surviving until dawn should finish the run."
	)
	if not outcomes.is_empty():
		_check(outcomes[0] == &"victory", "Dawn survival must produce victory, even while Tintín is active.")
	_check(game._hud._ending_panel.visible, "Dawn victory should show its ending panel.")
	_check(not game._hud._status_label.text.contains("Repelidos"), "HUD must not show a repel-to-victory count.")
	game.queue_free()
	await create_timer(0.1).timeout


func _test_charm_defeat() -> void:
	var config := _fast_config(521)
	config.whistle_action_weight = 0.0
	config.reinforce_action_weight = 0.0
	config.attack_action_weight = 1.0
	config.attack_charm = config.maximum_charm
	config.unprotected_attack_charm_bonus = 0.0
	config.defense_definitions[0].prevents_next_enemy_attack = false
	var game := _create_game(config)
	var outcomes: Array[StringName] = []
	game.run_finished.connect(func(outcome: StringName) -> void: outcomes.append(outcome))

	if not await _wait_until(func() -> bool: return game._combat.is_in_encounter(), 1.0):
		_check(false, "Combat did not start for the defeat-path test.")
		game.queue_free()
		return

	_check(game._combat.use_defense(&"guitar", 0, false), "Player should be able to act before the enemy attack.")
	_check(not outcomes.is_empty(), "Charm reaching its maximum must end the run.")
	if not outcomes.is_empty():
		_check(outcomes[0] == &"defeat", "Charm maximum must produce the defeat ending.")
	game.queue_free()
	await create_timer(0.1).timeout


func _create_game(config: TintinGameplayConfig) -> TintinGameHouse:
	var game := GAME_SCENE.instantiate() as TintinGameHouse
	game.gameplay_config = config
	root.add_child(game)
	return game


func _fast_config(seed_value: int) -> TintinGameplayConfig:
	var config := DEFAULT_CONFIG.duplicate(true) as TintinGameplayConfig
	config.random_seed = seed_value
	config.dawn_duration_seconds = 60.0
	config.wave_interval_seconds = 0.05
	config.stalking_delay_min_seconds = 0.05
	config.stalking_delay_max_seconds = 0.05
	config.retreat_duration_seconds = 0.05
	config.decoy_chance = 1.0
	config.wave_three_aggression_chance = 1.0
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


func _check(condition: bool, message: String) -> void:
	if condition:
		return
	_failures += 1
	push_error(message)


func _is_legal_transition(previous_state: int, new_state: int) -> bool:
	match previous_state:
		TintinController.State.HIDDEN:
			return new_state == TintinController.State.STALKING
		TintinController.State.STALKING:
			return (
				new_state == TintinController.State.HIDDEN
				or new_state == TintinController.State.ATTACKING
			)
		TintinController.State.ATTACKING:
			return new_state == TintinController.State.RETREATED
		TintinController.State.RETREATED:
			return new_state == TintinController.State.HIDDEN
	return false
