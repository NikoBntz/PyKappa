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

	await _test_seed_replay()
	if _failures > 0:
		quit(1)
		return

	await _test_three_wave_run()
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
	game._on_window_toggled()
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
	_check(not mirror_is_available, "Mirror must stay unavailable while the window is closed.")

	if not await _wait_until(func() -> bool: return waves.size() >= 3, 1.0):
		_check(false, "Third wave did not start.")
		game.queue_free()
		return
	_check(waves[2][4], "Wave three aggression should use the configured immediate-attack chance.")
	_check(waves[2][1] != waves[1][1], "Third wave must not repeat the preceding entry.")
	_check(game._combat.is_in_encounter(), "Aggressive wave should start a combat encounter.")

	game._on_window_toggled()
	_check(game._combat.use_defense(&"mirror", 2, true), "Mirror should work when the window is open.")
	_check(game._combat.use_defense(&"rice_seeds", 2, true), "Rice seeds should be unlocked after two repels.")
	_check(game._combat.use_defense(&"guitar", 2, true), "Guitar should remain available in combat.")
	_check(game._combat.use_defense(&"mirror", 2, true), "Mirror should finish combat when Stalking reaches zero.")
	game._on_upgrade_selected(&"woods_ear")
	_check(await _wait_until(func() -> bool: return not outcomes.is_empty(), 0.5), "Three repels should produce an ending after the book choice.")
	_check(outcomes[0] == &"victory", "Three repels should end in victory.")
	_check(game._repels == 3, "The run should count each successful repel once.")
	_check(game._hud._ending_panel.visible, "Victory should show its ending panel.")
	game._on_book_selected()
	_check(game._hud._ending_panel.visible, "Opening the book must not hide the ending panel.")
	for transition in transitions:
		_check(_is_legal_transition(transition[0], transition[1]), "Observed Tintín transition must be allowed.")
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
