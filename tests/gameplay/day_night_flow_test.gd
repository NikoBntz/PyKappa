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
	game_data.set("intro_completed", false)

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
	_check(not bool(_state.spawn_at_house_exit), "The day exit must not request a night spawn.")

	# La puerta debe frenar físicamente al jugador, no solo mostrar el aviso.
	# Durante la introducción la física está desactivada, así que se habilita
	# solo para comprobar el bloqueo.
	house.main_character.set_physics_process(true)
	house.main_character.global_position = Vector2(0, 110)
	Input.action_press("move_down")
	await create_timer(0.6).timeout
	Input.action_release("move_down")
	_check(
		house.main_character.global_position.y < 125.0,
		"The house door should physically block the player."
	)
	house.main_character.set_physics_process(false)
	house.main_character.global_position = Vector2(0, 104)

	# La noche no puede empezar mientras el abuelo sigue hablando.
	await _wait_until(func() -> bool: return house.dialogue_box.visible, 5.0)
	_check(house.dialogue_box.visible, "The grandfather's dialogue should start.")
	_check(
		not bool(_state.is_night),
		"Night must not start while the grandfather is still speaking."
	)

	house.tintin_laugh_audio.stream = null
	for _line in range(house.INTRO_DIALOGUE.size()):
		house.dialogue_box._next_line()

	await _wait_until(func() -> bool: return bool(_state.is_night), 3.0)
	_check(_state.is_night, "Night should start after the grandfather's dialogue ends.")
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
	await physics_frame
	_check(city.is_night_active(), "The city should activate its night mode.")
	_check(city.night_tint.visible, "The night CanvasModulate should be visible.")
	_check(city.tintin.visible, "Tintín should be visible at night in the city.")
	_check(
		city.tintin.collision_layer == player.collision_layer
			and city.tintin.collision_mask == player.collision_mask,
		"Tintín should use the same collision layers and mask as the player in the city."
	)
	_check(
		not city.tintin.get_node("CollisionShape2D").disabled,
		"Tintín's collision shape should be enabled while chasing in the city."
	)
	_check(
		city.tintin.chase_speed < player.speed,
		"Tintín should chase slower than the player so escaping stays possible."
	)
	_check(
		city.tintin.get_state() == TINTIN_SCRIPT.State.CHASE,
		"Tintín should chase the player as soon as night starts in the city."
	)
	_check(
		player.global_position.distance_to(city.get_house_exit_position()) <= 1.0,
		"The player should spawn at HouseExitSpawn after leaving the house."
	)
	_check(not _state.spawn_at_house_exit, "The house-exit spawn flag should be consumed.")

	# Aísla la comprobación de la persecución sin la colisión del límite del mapa.
	var tintin_collision: CollisionShape2D = city.tintin.get_node("CollisionShape2D")
	var tintin_collision_mask: int = city.tintin.collision_mask
	tintin_collision.set_deferred("disabled", true)
	city.tintin.collision_mask = 0
	await physics_frame
	# Aunque el jugador esté lejos de la zona de patrulla, Tintín debe seguirle.
	player.global_position = city.tintin.global_position + Vector2(800.0, 0.0)
	await process_frame
	await process_frame
	_check(
		city.tintin.get_state() == TINTIN_SCRIPT.State.CHASE,
		"Tintín should keep chasing the player no matter how far away he is."
	)
	_check(
		not city.tintin.is_target_in_chase_range(player),
		"The player should be beyond the old chase leash for this check."
	)

	var distance_before: float = city.tintin.global_position.distance_to(player.global_position)
	await create_timer(0.4).timeout
	var distance_after: float = city.tintin.global_position.distance_to(player.global_position)
	_check(
		distance_after < distance_before,
		"Tintín should actively follow the player from any distance."
	)
	tintin_collision.set_deferred("disabled", false)
	city.tintin.collision_mask = tintin_collision_mask
	await physics_frame

	var test_wall := StaticBody2D.new()
	test_wall.collision_layer = 1
	test_wall.collision_mask = 0
	var test_wall_shape := CollisionShape2D.new()
	var test_wall_rectangle := RectangleShape2D.new()
	test_wall_rectangle.size = Vector2(12.0, 100.0)
	test_wall_shape.shape = test_wall_rectangle
	test_wall.add_child(test_wall_shape)
	game.add_child(test_wall)
	test_wall.global_position = Vector2(-940.0, -1000.0)
	city.tintin.set_physics_process(false)
	city.tintin.global_position = Vector2(-1000.0, -1000.0)
	player.global_position = Vector2(-880.0, -1000.0)
	await physics_frame
	_check(
		not city.tintin.has_clear_path_to(player),
		"A wall between Tintín and the player should block direct line of sight."
	)
	city._update_chase_navigation(0.0)
	_check(
		city._navigation_path.size() > 1,
		"Tintín should calculate a route around a wall instead of relying only on steering."
	)
	var detour_direction: Vector2 = city.tintin._get_chase_direction(player)
	_check(
		absf(detour_direction.x) < 0.1 and absf(detour_direction.y) > 0.9,
		"Tintín should steer along the wall instead of pushing directly into it."
	)
	var position_before_detour: Vector2 = city.tintin.global_position
	city.tintin.set_physics_process(true)
	await create_timer(0.6).timeout
	_check(
		absf(city.tintin.global_position.y - position_before_detour.y) > 20.0,
		"Tintín should move along the wall to find a way around it."
	)
	city.tintin.set_physics_process(false)
	test_wall.queue_free()
	await physics_frame

	var forcejeo_triggered := [false]
	city.forcejeo_started.connect(func() -> void: forcejeo_triggered[0] = true)
	city.tintin.set_physics_process(false)
	city.tintin.global_position = player.global_position + Vector2(10.0, 0.0)
	city._process(0.0)
	_check(forcejeo_triggered[0], "Tintín should start a forcejeo when he reaches the player at night.")
	_check(game._city_forcejeo_active, "The city should open the escape QTE when Tintín catches the player.")
	_check(
		bool(game._escape_qte.call("is_active")),
		"The escape QTE should become active when the city forcejeo starts."
	)
	game._escape_qte.call("_finish", true)
	_check(int(_state.get("escape_count")) == 1, "A successful city forcejeo should consume one escape.")
	_check(not game._city_forcejeo_active, "Tintín should resume chasing after a successful escape.")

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
