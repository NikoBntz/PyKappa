extends SceneTree

const GAME_SCENE := "res://scenes/Game/Game/game.tscn"
const GAME_STATE_SCRIPT := preload("res://GameState.gd")
const GAME_DATA_SCRIPT := preload("res://scripts/game_data.gd")
const TINTIN_SCRIPT := preload("res://scenes/characters/El_Tintin/tintin.gd")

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
	var game_data := root.get_node_or_null("GameData")
	if game_data == null:
		game_data = GAME_DATA_SCRIPT.new()
		game_data.name = "GameData"
		root.add_child(game_data)
	game_data.set("intro_completed", true)

	change_scene_to_file(GAME_SCENE)
	await process_frame
	await process_frame

	var game_start := current_scene
	_check(
		game_start != null and game_start.name == "Game",
		"The city scene should be the starting scene."
	)
	if game_start == null:
		_finish()
		return

	var starting_city = game_start.get_node("City")
	_check(not _state.is_night, "The game should start during the day.")
	_check(not starting_city.is_night_active(), "The city should stay in day mode.")
	_check(not starting_city.tintin.visible, "Tintín should be hidden in the city during the day.")

	# La puerta de la ciudad se arma con un pequeño margen para no rebotar al
	# jugador cuando aparece justo delante de ella.
	await create_timer(0.5).timeout
	game_start._on_entrance_body_entered(game_start.main_character)
	await _wait_until(
		func() -> bool: return current_scene != null and current_scene.name == "GameHouse",
		3.0
	)
	await process_frame

	var house := current_scene
	_check(house != null and house.name == "GameHouse", "The house scene should load when entering its door.")
	if house == null:
		_finish()
		return

	_check(not _state.is_night, "The house should start during the day.")
	_check(not house.tintin.is_patrolling(), "Tintín should be inactive during the day.")
	_check(not house.tintin.visible, "Tintín should be hidden during the day.")

	house._on_entrance_body_entered(house.main_character)
	_check(not house._transition_started, "The exit door should stay locked during the day.")

	# La puerta debe frenar físicamente al jugador, no solo mostrar el aviso.
	house.main_character.global_position = Vector2(0, 110)
	Input.action_press("move_down")
	await create_timer(0.6).timeout
	Input.action_release("move_down")
	_check(
		house.main_character.global_position.y < 125.0,
		"The house door should physically block the player."
	)

	house.tintin_laugh_audio.stream = null
	house.main_character.global_position = house.sofa_area.global_position
	house._on_sofa_body_entered(house.main_character)

	var interact := InputEventAction.new()
	interact.action = &"ui_accept"
	interact.pressed = true
	house._unhandled_input(interact)

	await _wait_until(func() -> bool: return bool(_state.is_night), 3.0)
	_check(_state.is_night, "Resting on the sofa should switch the game to night.")
	await _wait_until(func() -> bool: return not house._cinematic_active, 3.0)
	await process_frame
	_check(house.tintin.is_patrolling(), "Tintín should resume activity at night in the house.")
	_check(house.fade_rect.modulate.a <= 0.01, "The black fade should be removed after waking up.")

	# La puerta debe seguir detectando la salida nocturna aunque el bloqueo
	# físico impida atravesarla.
	house.main_character.global_position = Vector2(0, 110)
	Input.action_press("move_down")
	await _wait_until(func() -> bool: return bool(_state.spawn_at_house_exit), 2.0)
	Input.action_release("move_down")
	_check(bool(_state.spawn_at_house_exit), "Leaving at night should request the house-exit spawn.")

	await _wait_until(func() -> bool: return current_scene != null and current_scene.name == "Game", 3.0)
	var game := current_scene
	_check(game != null and game.name == "Game", "The city scene should load after leaving the house.")
	if game == null:
		_finish()
		return
	await process_frame

	var city = game.get_node("City")
	var player: Node2D = game.get_node("Main_Character")
	_check(city.is_night_active(), "The city should activate its night mode.")
	_check(city.night_tint.visible, "The night CanvasModulate should be visible.")
	_check(city.tintin.visible, "Tintín should be visible at night in the city.")
	_check(
		city.tintin.chase_speed < player.speed,
		"Tintín should chase slower than the player so escaping stays possible."
	)
	_check(
		city.tintin.get_state() == TINTIN_SCRIPT.State.PATROL,
		"Tintín should start in PATROL state in the city."
	)
	_check(
		player.global_position.distance_to(city.get_house_exit_position()) <= 1.0,
		"The player should spawn at HouseExitSpawn after leaving the house."
	)
	_check(not _state.spawn_at_house_exit, "The house-exit spawn flag should be consumed.")

	player.global_position = city.tintin.global_position + Vector2(8.0, 0.0)
	await _wait_until(
		func() -> bool: return city.tintin.get_state() == TINTIN_SCRIPT.State.CHASE,
		2.0
	)
	_check(
		city.tintin.get_state() == TINTIN_SCRIPT.State.CHASE,
		"Tintín should switch from PATROL to CHASE when the player enters his detection range."
	)

	_finish()


func _wait_until(condition: Callable, timeout_seconds: float) -> void:
	var deadline := Time.get_ticks_msec() + int(timeout_seconds * 1000.0)
	while Time.get_ticks_msec() < deadline:
		if condition.call():
			return
		await process_frame


func _finish() -> void:
	if _failures == 0:
		print("Day/night flow tests passed.")
		quit(0)
	else:
		push_error("%d day/night flow test(s) failed." % _failures)
		quit(1)


func _check(condition: bool, message: String) -> void:
	if condition:
		return
	_failures += 1
	push_error(message)
