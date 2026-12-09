extends Node2D
class_name TintinGameHouse

const TintinController = preload("res://scenes/characters/El_Tintin/tintin.gd")
const TintinDefensePickup = preload("res://scenes/Game/Game_House/defense_pickup.gd")
const TintinDuel = preload("res://scenes/Game/Tintin_Duel/tintin_duel.gd")
const INVENTORY_PANEL_SCENE := preload("res://scenes/Game/Inventory/inventory_panel.tscn")
const CITY_GAME := "res://scenes/Game/Game/game.tscn"
const DUEL_SCENE := "res://scenes/Game/Tintin_Duel/tintin_duel.tscn"
const MAIN_MENU_SCENE := "res://scenes/MainMenu/MainMenu.tscn"
const DAY_EXIT_MESSAGE := "Aún es de día, mejor descanso un rato en el sofá"
const NIGHT_FADE_DURATION := 0.6
const NIGHT_WAKE_MESSAGE := "La noche ha caído. La puerta ya está abierta."

# Tintín rodea la casa por fuera, sin atravesar las paredes.
const PATROL_POINTS: Array[Vector2] = [
	Vector2(-264, -208),
	Vector2(264, -208),
	Vector2(264, 168),
	Vector2(-264, 168),
]
const HOUSE_TOP_Y := -176.0
const WHISTLE_MAX_DISTANCE := 1400.0
const WHISTLE_2D_GAIN_DB := 14.0

# La ventana ocupa las celdas (-3, -10) y (-4, -10).
# La chimenea ocupa el rectángulo (-9, -8) a (-7, -11).
const ENTRY_POINTS := {
	&"window": {
		"label": "la ventana",
		"outside_position": Vector2(-48, -184),
		"inside_position": Vector2(-48, -112),
	},
	&"chimney": {
		"label": "la chimenea",
		"outside_position": Vector2(-120, -192),
		"inside_position": Vector2(-120, -96),
	},
}

enum RunState {
	PATROLLING,
	MOVING_TO_ENTRY,
	ENTRY_ALERT,
	FINISHED,
}

signal duel_requested(entry_point: StringName)

@export var gameplay_config: TintinGameplayConfig = preload("res://resources/gameplay/gameplay_config.tres")

@onready var tintin: TintinController = $Tintin
@onready var entrance: Area2D = $MainDoor
@onready var main_character: CharacterBody2D = $Main_Character
@onready var window_entry: Area2D = $WindowEntry
@onready var chimney_entry: Area2D = $ChimneyEntry
@onready var defense_pickups_root: Node2D = $DefensePickups
@onready var tintin_battle: TintinBattleMinigame = $TintinBattle
@onready var chimney_dodge: TintinChimneyDodgeMinigame = $TintinChimneyDodge
@onready var sofa_area: Area2D = $SofaInteractArea
@onready var tintin_laugh_audio: AudioStreamPlayer2D = $TintinLaughAudio
@onready var fade_rect: ColorRect = $NightTransitionLayer/FadeRect

var _config: TintinGameplayConfig
var _rng := RandomNumberGenerator.new()
var _hud: TintinGameplayHUD
var _inventory_panel: Node
var _whistle_player: AudioStreamPlayer2D
var _battle_active := false
var _player_in_sofa := false
var _cinematic_active := false
var _game_state = null

var _state: RunState = RunState.PATROLLING
var _wave_number := 1
var _active_entry: StringName = &""
var _last_entry: StringName = &""
var _near_entries: Dictionary[StringName, bool] = {}
var _near_defense_pickups: Array[TintinDefensePickup] = []
var _whistle_cooldown := 0.0
var _attempt_cooldown := 0.0
var _entry_timeout := 0.0
var _initial_message := ""
var _run_finished := false
var _transition_started := false


func _state_node():
	if _game_state == null or not is_instance_valid(_game_state):
		_game_state = get_node_or_null("/root/GameState")
	return _game_state


func _is_night() -> bool:
	var state = _state_node()
	return bool(state.is_night) if state != null else false


func _set_night(value: bool) -> void:
	var state = _state_node()
	if state != null:
		state.is_night = value


func _set_spawn_at_house_exit(value: bool) -> void:
	var state = _state_node()
	if state != null:
		state.spawn_at_house_exit = value


## El flujo narrativo de día solo se activa cuando la casa es la escena
## principal. Así los tests que instancian la casa siguen usando el minijuego.
func _should_start_day_flow() -> bool:
	if _is_night():
		return false
	var tree := get_tree()
	return tree != null and tree.current_scene == self


func _ready() -> void:
	_game_state = get_node_or_null("/root/GameState")
	entrance.body_entered.connect(_on_entrance_body_entered)
	_configure_entry_area(window_entry, &"window")
	_configure_entry_area(chimney_entry, &"chimney")
	_configure_sofa_area()
	_configure_defense_pickups()

	_config = gameplay_config
	_rng.seed = _config.random_seed

	_hud = TintinGameplayHUD.new()
	add_child(_hud)
	_hud.restart_selected.connect(_on_restart_selected)
	_hud.menu_selected.connect(_on_menu_selected)
	_hud.defense_item_selected.connect(_on_defense_item_selected)

	_inventory_panel = INVENTORY_PANEL_SCENE.instantiate()
	add_child(_inventory_panel)
	_inventory_panel.configure(
		_config,
		Callable(self, "can_use_inventory_item"),
		Callable(self, "use_defense_item")
	)

	_whistle_player = AudioStreamPlayer2D.new()
	_whistle_player.stream = _make_whistle_stream()
	_whistle_player.max_distance = WHISTLE_MAX_DISTANCE
	_whistle_player.attenuation = 0.8
	_whistle_player.panning_strength = 1.0
	_whistle_player.position = Vector2(0.0, -6.0)
	tintin.add_child(_whistle_player)

	tintin.arrived_at_target.connect(_on_tintin_arrived)
	tintin.encounter_started.connect(_on_tintin_encounter_started)
	tintin_battle.battle_finished.connect(_on_battle_finished)
	chimney_dodge.dodge_finished.connect(_on_battle_finished)
	if _should_start_day_flow():
		_start_day_mode()
	else:
		_apply_pending_result()
		_start_round()


func _process(delta: float) -> void:
	if _battle_active or _cinematic_active:
		return
	if _should_start_day_flow():
		return
	if _run_finished or _transition_started:
		return

	_update_whistle(delta)

	match _state:
		RunState.PATROLLING:
			_attempt_cooldown -= delta
			if _attempt_cooldown <= 0.0:
				_begin_entry_attempt()
		RunState.ENTRY_ALERT:
			_entry_timeout -= delta
			if _entry_timeout <= 0.0:
				_on_entry_timeout()

	_refresh_hud()


func _unhandled_input(event: InputEvent) -> void:
	if _cinematic_active:
		return
	if not _is_interact_event(event):
		return
	if _collect_nearby_defense_pickup():
		get_viewport().set_input_as_handled()
		return

	if _should_start_day_flow():
		if _player_in_sofa:
			_start_night_cinematic()
			get_viewport().set_input_as_handled()
		return

	if _battle_active or _run_finished or _transition_started or _state != RunState.ENTRY_ALERT:
		return
	if not _near_entries.has(_active_entry):
		_hud.set_message("Acércate a %s para defenderte." % _entry_label(_active_entry))
		return

	_prepare_duel()
	if not tintin.start_stalking(_active_entry, true):
		_hud.set_message("No se pudo iniciar el duelo musical.")
		return
	get_viewport().set_input_as_handled()


func _is_interact_event(event: InputEvent) -> bool:
	if event.is_action_pressed("ui_accept"):
		return true
	if not (event is InputEventKey):
		return false
	var key_event := event as InputEventKey
	return (
		key_event.pressed
		and not key_event.echo
		and key_event.physical_keycode == KEY_E
	)


func _apply_pending_result() -> void:
	# Restaurar la última entrada de la sesión para que la alternancia
	# ventana/chimenea se mantenga aunque la escena se recargue entre oleadas.
	_last_entry = TintinDuel.last_entry_point
	_wave_number = maxi(1, TintinDuel.next_wave)
	if TintinDuel.last_result == &"victory":
		if TintinDuel.cleared_wave <= 1:
			_initial_message = "¡Has ganado la primera oleada!"
		else:
			_initial_message = "¡Has ganado la oleada %d!" % TintinDuel.cleared_wave
		TintinDuel.last_result = &""
	elif TintinDuel.last_result == &"defeat":
		_initial_message = "El Tintín te ha vencido."
		TintinDuel.last_result = &""


func _configure_sofa_area() -> void:
	sofa_area.collision_layer = 0
	sofa_area.collision_mask = 4
	sofa_area.body_entered.connect(_on_sofa_body_entered)
	sofa_area.body_exited.connect(_on_sofa_body_exited)
	if fade_rect != null:
		fade_rect.modulate.a = 0.0


func _configure_defense_pickups() -> void:
	var state = _state_node()
	for child in defense_pickups_root.get_children():
		var pickup := child as TintinDefensePickup
		if pickup == null:
			continue
		if state != null and state.has_collected_pickup(pickup.pickup_id):
			pickup.queue_free()
			continue
		pickup.body_entered.connect(_on_defense_pickup_body_entered.bind(pickup))
		pickup.body_exited.connect(_on_defense_pickup_body_exited.bind(pickup))


func _on_defense_pickup_body_entered(body: Node2D, pickup: TintinDefensePickup) -> void:
	if body != main_character or pickup in _near_defense_pickups:
		return
	_near_defense_pickups.append(pickup)
	_refresh_interaction_prompt()


func _on_defense_pickup_body_exited(body: Node2D, pickup: TintinDefensePickup) -> void:
	if body != main_character:
		return
	_near_defense_pickups.erase(pickup)
	_refresh_interaction_prompt()


func _collect_nearby_defense_pickup() -> bool:
	var pickup := _nearest_defense_pickup()
	if pickup == null or pickup.defense_definition == null:
		return false
	var state = _state_node()
	if state == null:
		push_error("GameState is required to collect defense pickups.")
		return false
	if not state.collect_pickup(pickup.pickup_id, pickup.defense_definition.defense_id):
		return false

	_near_defense_pickups.erase(pickup)
	_hud.set_message("Recogiste %s." % pickup.defense_definition.display_name)
	pickup.queue_free()
	_refresh_alert_inventory()
	_refresh_interaction_prompt()
	return true


func _nearest_defense_pickup() -> TintinDefensePickup:
	var nearest: TintinDefensePickup = null
	var nearest_distance := INF
	for pickup in _near_defense_pickups:
		if not is_instance_valid(pickup) or pickup.defense_definition == null:
			continue
		var distance := main_character.global_position.distance_squared_to(pickup.global_position)
		if distance < nearest_distance:
			nearest = pickup
			nearest_distance = distance
	return nearest


func use_defense_item(defense_id: StringName) -> bool:
	if not can_use_inventory_item(defense_id):
		return false
	var defense := _find_defense(defense_id)
	if defense == null:
		return false
	var state = _state_node()
	if state == null or not state.consume_item(defense_id):
		return false

	_initial_message = "%s repela a Tintín. La misma oleada continúa." % defense.display_name
	_start_round()
	return true


func can_use_inventory_item(defense_id: StringName) -> bool:
	if _state != RunState.ENTRY_ALERT or _battle_active or _run_finished:
		return false
	var defense := _find_defense(defense_id)
	if defense == null or (defense.requires_open_window and _active_entry != &"window"):
		return false
	var state = _state_node()
	return state != null and state.get_item_count(defense_id) > 0


func _find_defense(defense_id: StringName) -> TintinDefenseDefinition:
	for defense in _config.defense_definitions:
		if defense.defense_id == defense_id:
			return defense
	return null


func _available_house_defenses() -> Array[TintinDefenseDefinition]:
	var available: Array[TintinDefenseDefinition] = []
	var state = _state_node()
	if state == null:
		return available
	for defense in _config.defense_definitions:
		if defense.requires_open_window and _active_entry != &"window":
			continue
		if state.get_item_count(defense.defense_id) <= 0:
			continue
		available.append(defense)
	return available


func _refresh_alert_inventory() -> void:
	if _hud == null:
		return
	var counts: Dictionary = {}
	var state = _state_node()
	if state != null:
		for defense in _config.defense_definitions:
			counts[defense.defense_id] = state.get_item_count(defense.defense_id)
	_hud.set_defense_inventory(
		_available_house_defenses(),
		counts,
		_state == RunState.ENTRY_ALERT
	)


func _on_defense_item_selected(defense_id: StringName) -> void:
	if not use_defense_item(defense_id):
		_hud.set_message("No puedes usar ese objeto ahora.")
		_refresh_alert_inventory()


func _start_day_mode() -> void:
	_run_finished = false
	_transition_started = false
	_state = RunState.PATROLLING
	_near_entries.clear()
	if _whistle_player != null:
		_whistle_player.stop()
	tintin.stop_patrol()
	tintin.visible = false
	tintin.show_character(false)

	_hud.hide_overlays()
	_hud.clear_alert()
	_hud.set_status(_wave_number, "Día", 0.0)
	_hud.set_interaction_prompt(DAY_EXIT_MESSAGE)
	_hud.set_message(DAY_EXIT_MESSAGE)


func _on_sofa_body_entered(body: Node2D) -> void:
	if body != main_character:
		return
	_player_in_sofa = true
	if _should_start_day_flow() and not _cinematic_active:
		_hud.set_interaction_prompt("Presiona E para descansar en el sofá.")


func _on_sofa_body_exited(body: Node2D) -> void:
	if body != main_character:
		return
	_player_in_sofa = false
	if _should_start_day_flow() and not _cinematic_active:
		_hud.set_interaction_prompt(DAY_EXIT_MESSAGE)


func _start_night_cinematic() -> void:
	if _cinematic_active or _is_night():
		return
	_cinematic_active = true
	main_character.set_physics_process(false)
	if _whistle_player != null:
		_whistle_player.stop()
	tintin.stop_patrol()
	_hud.set_interaction_prompt("")

	var fade := _ensure_fade_rect()
	fade.modulate.a = 0.0
	var fade_out := create_tween()
	fade_out.tween_property(fade, "modulate:a", 1.0, NIGHT_FADE_DURATION).set_trans(
		Tween.TRANS_SINE
	).set_ease(Tween.EASE_IN_OUT)
	await fade_out.finished

	if tintin_laugh_audio != null and tintin_laugh_audio.stream != null:
		tintin_laugh_audio.stop()
		tintin_laugh_audio.play()
		await tintin_laugh_audio.finished

	_set_night(true)
	# La puerta queda desbloqueada al comprobar el estado nocturno en el área.

	var fade_in := create_tween()
	fade_in.tween_property(fade, "modulate:a", 0.0, NIGHT_FADE_DURATION).set_trans(
		Tween.TRANS_SINE
	).set_ease(Tween.EASE_IN_OUT)
	await fade_in.finished

	main_character.set_physics_process(true)
	_cinematic_active = false
	# A partir de la noche se recupera el minijuego original de Tintín.
	_start_round()
	_hud.set_message(NIGHT_WAKE_MESSAGE)


func _ensure_fade_rect() -> ColorRect:
	if fade_rect != null:
		return fade_rect

	var layer := CanvasLayer.new()
	layer.name = "NightTransitionLayer"
	layer.layer = 100
	add_child(layer)

	fade_rect = ColorRect.new()
	fade_rect.name = "FadeRect"
	fade_rect.color = Color.BLACK
	fade_rect.modulate.a = 0.0
	fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fade_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(fade_rect)
	return fade_rect


func _start_round() -> void:
	_run_finished = false
	_transition_started = false
	_state = RunState.PATROLLING
	_active_entry = &""
	# No borrar _last_entry: debe sobrevivir entre oleadas para que Tintín
	# alterne entre la ventana y la chimenea en lugar de repetir al azar.
	_near_entries.clear()
	_entry_timeout = 0.0
	_hud.hide_defense_inventory()
	_attempt_cooldown = _roll_attempt_delay()
	_whistle_cooldown = _roll_whistle_interval()

	tintin.visible = true
	tintin.reset_for_new_run(_config, _rng)
	tintin.setup_patrol(PATROL_POINTS, _config.patrol_speed)
	tintin.global_position = PATROL_POINTS[0]
	tintin.start_patrol()

	_hud.hide_overlays()
	_hud.clear_alert()
	_hud.set_interaction_prompt("Vigila la ventana y la chimenea.")
	_hud.set_message(
		_initial_message if not _initial_message.is_empty()
		else "Escucha el silbido de Tintín."
	)
	_initial_message = ""
	_refresh_hud()


func _update_whistle(delta: float) -> void:
	_whistle_cooldown -= delta
	if _whistle_cooldown > 0.0:
		return

	var volume_db := (
		_config.close_whistle_volume_db
		if _state == RunState.ENTRY_ALERT
		else _config.distant_whistle_volume_db
	)
	_play_whistle(volume_db)
	_whistle_cooldown = _roll_whistle_interval()


func _roll_whistle_interval() -> float:
	var interval_min := minf(
		_config.whistle_interval_min_seconds,
		_config.whistle_interval_max_seconds
	)
	var interval_max := maxf(
		_config.whistle_interval_min_seconds,
		_config.whistle_interval_max_seconds
	)
	return _rng.randf_range(interval_min, interval_max)


func _roll_attempt_delay() -> float:
	var delay_min := minf(
		_config.entry_attempt_delay_min_seconds,
		_config.entry_attempt_delay_max_seconds
	)
	var delay_max := maxf(
		_config.entry_attempt_delay_min_seconds,
		_config.entry_attempt_delay_max_seconds
	)
	return _rng.randf_range(delay_min, delay_max)


func _begin_entry_attempt() -> void:
	if _run_finished or _state != RunState.PATROLLING:
		return
	# Espera a estar en la zona superior para que el trayecto hasta la
	# ventana o la chimenea no atraviese la casa.
	if tintin.global_position.y > HOUSE_TOP_Y:
		return

	var entry_point := _choose_entry_point()
	if entry_point.is_empty():
		return

	_active_entry = entry_point
	_last_entry = entry_point
	TintinDuel.last_entry_point = entry_point
	_state = RunState.MOVING_TO_ENTRY
	_entry_timeout = 0.0
	tintin.walk_to(ENTRY_POINTS[entry_point]["outside_position"])
	_refresh_hud()


func _choose_entry_point() -> StringName:
	var choices: Array[StringName] = [&"window", &"chimney"]
	if not _last_entry.is_empty():
		choices.erase(_last_entry)
	return choices[_rng.randi_range(0, choices.size() - 1)]


func _on_tintin_arrived() -> void:
	if _battle_active or _state != RunState.MOVING_TO_ENTRY:
		return

	_state = RunState.ENTRY_ALERT
	_entry_timeout = _config.defense_timeout_seconds
	tintin.look_toward(ENTRY_POINTS[_active_entry]["inside_position"])
	_hud.show_alert(_entry_label(_active_entry), _entry_timeout)
	_refresh_alert_inventory()
	_play_whistle(_config.close_whistle_volume_db)
	_refresh_hud()


func _on_entry_timeout() -> void:
	if _battle_active or _state != RunState.ENTRY_ALERT or _run_finished or _transition_started:
		return
	_finish_run("Derrota", "Tintín ha entrado en la casa. Fin del juego.")


func _on_entry_area_body_entered(body: Node2D, entry_point: StringName) -> void:
	if body != main_character or _battle_active:
		return
	_near_entries[entry_point] = true
	_refresh_hud()


func _on_entry_area_body_exited(body: Node2D, entry_point: StringName) -> void:
	if body != main_character or _battle_active:
		return
	_near_entries.erase(entry_point)
	_refresh_hud()


func _configure_entry_area(area: Area2D, entry_point: StringName) -> void:
	area.position = ENTRY_POINTS[entry_point]["inside_position"]
	area.collision_layer = 0
	area.collision_mask = 4
	area.body_entered.connect(_on_entry_area_body_entered.bind(entry_point))
	area.body_exited.connect(_on_entry_area_body_exited.bind(entry_point))


func _prepare_duel() -> void:
	_hud.hide_defense_inventory()
	TintinDuel.entry_point = _active_entry
	TintinDuel.wave_number = _wave_number
	TintinDuel.last_result = &""
	duel_requested.emit(_active_entry)


func _change_to_duel() -> void:
	if _transition_started:
		return
	_transition_started = true
	var error := get_tree().change_scene_to_file(DUEL_SCENE)
	if error != OK:
		_transition_started = false
		push_error("Could not change to the duel scene: %s" % error)


func _on_tintin_encounter_started(entry_point: StringName) -> void:
	if _battle_active:
		return
	_battle_active = true
	_inventory_panel.set_toggle_enabled(false)
	tintin.stop_patrol()
	if _whistle_player != null:
		_whistle_player.stop()
	main_character.set_physics_process(false)
	_hud.visible = false
	if entry_point == &"chimney":
		chimney_dodge.start_dodge(entry_point)
	else:
		tintin_battle.start_battle(entry_point)


func _on_battle_finished(victory: bool) -> void:
	_battle_active = false
	_inventory_panel.set_toggle_enabled(true)
	_hud.visible = true
	if victory:
		main_character.set_physics_process(true)
		if tintin.get_state() == TintinController.State.ATTACKING:
			tintin.resolve_encounter()
		TintinDuel.last_result = &"victory"
		TintinDuel.cleared_wave = _wave_number
		TintinDuel.next_wave = _wave_number + 1
		_initial_message = "¡Has ganado la oleada %d!" % _wave_number
		_wave_number += 1
		_start_round()
	else:
		TintinDuel.last_result = &"defeat"
		_finish_run("Derrota", "El Tintín te ha vencido.")


func _finish_run(title_text: String, body_text: String) -> void:
	if _run_finished:
		return
	_run_finished = true
	_state = RunState.FINISHED
	tintin.stop_patrol()
	_hud.clear_alert()
	_hud.set_interaction_prompt("")
	_hud.hide_defense_inventory()
	_hud.show_ending(title_text, body_text)


func _on_restart_selected() -> void:
	_reset_duel_session()
	get_tree().reload_current_scene()


func _on_menu_selected() -> void:
	_reset_duel_session()
	get_tree().change_scene_to_file(MAIN_MENU_SCENE)


func _reset_duel_session() -> void:
	TintinDuel.last_result = &""
	TintinDuel.entry_point = &"window"
	TintinDuel.last_entry_point = &""
	TintinDuel.wave_number = 1
	TintinDuel.next_wave = 1
	TintinDuel.cleared_wave = 0
	var state = _state_node()
	if state != null:
		state.clear_inventory()


func _refresh_hud() -> void:
	if _hud == null or _config == null:
		return
	if _should_start_day_flow():
		return

	_hud.set_status(_wave_number, _state_label(), _whistle_cooldown)
	if _state == RunState.ENTRY_ALERT:
		_hud.show_alert(_entry_label(_active_entry), _entry_timeout)
	else:
		_hud.clear_alert()
	_refresh_interaction_prompt()


func _refresh_interaction_prompt() -> void:
	if _run_finished:
		_hud.set_interaction_prompt("")
		return
	var pickup := _nearest_defense_pickup()
	if pickup != null and pickup.defense_definition != null:
		_hud.set_interaction_prompt(
			"Presiona E para recoger %s." % pickup.defense_definition.display_name
		)
		return

	match _state:
		RunState.ENTRY_ALERT:
			if _near_entries.has(_active_entry):
				_hud.set_interaction_prompt("Presiona E para interactuar")
			else:
				_hud.set_interaction_prompt(
					"Ve a %s y presiona E" % _entry_label(_active_entry)
				)
		RunState.MOVING_TO_ENTRY:
			_hud.set_interaction_prompt(
				"Tintín va a %s..." % _entry_label(_active_entry)
			)
		_:
			_hud.set_interaction_prompt("Vigila la ventana y la chimenea.")


func _state_label() -> String:
	match _state:
		RunState.PATROLLING:
			return "Rondando la casa"
		RunState.MOVING_TO_ENTRY:
			return "Acercándose a %s" % _entry_label(_active_entry)
		RunState.ENTRY_ALERT:
			return "¡Intentando entrar por %s!" % _entry_label(_active_entry)
		RunState.FINISHED:
			return "Fin"
		_:
			return ""


func _entry_label(entry_point: StringName) -> String:
	if entry_point.is_empty():
		return "la casa"
	var entry_data: Dictionary = ENTRY_POINTS.get(entry_point, {})
	return str(entry_data.get("label", entry_point))


func _play_whistle(volume_db: float) -> void:
	if _run_finished or _whistle_player == null:
		return
	# El silbido vive en el mundo y sale de la posición de Tintín. El volumen
	# base se compensa para que siga siendo audible a distancia; la dirección
	# y la caída por distancia las aporta el AudioStreamPlayer2D.
	_whistle_player.volume_db = clampf(volume_db + WHISTLE_2D_GAIN_DB, -60.0, 0.0)
	_whistle_player.play()


func _make_whistle_stream() -> AudioStreamWAV:
	var sample_rate := 22050
	var sample_count := roundi(sample_rate * _config.whistle_duration_seconds)
	var samples := PackedByteArray()
	samples.resize(sample_count * 2)
	var phase := 0.0

	for sample_index in range(sample_count):
		var time_seconds := sample_index / float(sample_rate)
		var envelope := sin(PI * time_seconds / _config.whistle_duration_seconds)
		var frequency := _config.whistle_frequency_hz + sin(
			TAU * _config.whistle_vibrato_hz * time_seconds
		) * _config.whistle_vibrato_depth_hz
		phase += TAU * frequency / sample_rate
		var sample := (
			sin(phase) * _config.whistle_fundamental_mix
			+ sin(phase * 2.0) * _config.whistle_harmonic_mix
		)
		var pcm_value := roundi(
			clampf(sample * envelope * _config.whistle_wave_amplitude, -1.0, 1.0) * 32767.0
		)
		samples.encode_s16(sample_index * 2, pcm_value)

	var stream := AudioStreamWAV.new()
	stream.mix_rate = sample_rate
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.data = samples
	return stream


func _on_entrance_body_entered(body: Node2D) -> void:
	if body != main_character or _transition_started or _cinematic_active:
		return
	if not _is_night():
		if _hud != null:
			_hud.set_message(DAY_EXIT_MESSAGE)
		return
	if _battle_active or _run_finished:
		return
	if _state == RunState.ENTRY_ALERT:
		if _hud != null:
			_hud.set_message("Tintín está entrando: no puedes huir.")
		return

	_transition_started = true
	_set_spawn_at_house_exit(true)
	call_deferred("_change_to_city")


func _change_to_city() -> void:
	var error := get_tree().change_scene_to_file(CITY_GAME)
	if error != OK:
		_transition_started = false
		push_error("Could not change to the city scene: %s" % error)
