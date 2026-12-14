extends Node2D
class_name TintinGameHouse

const TintinController = preload("res://scenes/characters/El_Tintin/tintin.gd")
const TintinDuel = preload("res://scenes/Game/Tintin_Duel/tintin_duel.gd")
const EscapeQTE = preload("res://scenes/Game/Game_House/escape_qte.gd")
const FirstWindowBarricadeMinigame = preload("res://scenes/Game/Window-Barricade-Minigame/window_barricade.gd")
const OLDMAN_PORTRAIT := preload("res://sprites/Character_Sprites/OldMan_portrait.png")
const PLAYER_PORTRAIT := preload("res://sprites/Character_Sprites/MainCharacter_portrait.png")
const INTRO_TEXT := "Tras celebrar sus 18 años en el pueblo, cae la noche..."
const CITY_GAME := "res://scenes/Game/Game/game.tscn"
const DUEL_SCENE := "res://scenes/Game/Tintin_Duel/tintin_duel.tscn"
const MAIN_MENU_SCENE := "res://scenes/MainMenu/MainMenu.tscn"
const CREDITS_SCENE := "res://scenes/Credits/Credits.tscn"
const DAY_EXIT_MESSAGE := "Aún es de día. La noche todavía no ha caído."
const NIGHT_FADE_DURATION := 0.6
const NIGHT_WAKE_MESSAGE := "La noche ha caído. La puerta ya está abierta."
const MAX_ESCAPES := 3
const INVENTORY_PANEL_SCENE := preload("res://scenes/Game/Inventory/inventory_panel.tscn")
const INTRO_DIALOGUE: Array[Dictionary] = [
	{
		"speaker": "Abuelo",
		"left_portrait": OLDMAN_PORTRAIT,
		"right_portrait": PLAYER_PORTRAIT,
		"active_side": "left",
		"text": "Estuvo bonita la reunión por tus dieciocho, mija... pero ya es tarde y la noche en el campo no perdona.",
	},
	{
		"speaker": "{player}",
		"left_portrait": OLDMAN_PORTRAIT,
		"right_portrait": PLAYER_PORTRAIT,
		"active_side": "right",
		"text": "Ay, abuelo, todavía tengo energía de la fiesta. No pasa nada, ya estoy grande.",
	},
	{
		"speaker": "Abuelo",
		"left_portrait": OLDMAN_PORTRAIT,
		"right_portrait": PLAYER_PORTRAIT,
		"active_side": "left",
		"text": "Por eso mismo te lo digo. A las muchachas de tu edad es a las que busca el Tintín.",
	},
	{
		"speaker": "Abuelo",
		"left_portrait": OLDMAN_PORTRAIT,
		"right_portrait": PLAYER_PORTRAIT,
		"active_side": "left",
		"text": "Es chaparro, lleva un sombrero enorme que le tapa la cara y siempre anda silbando o tirando piedritas en las ventanas para engañarte.",
	},
	{
		"speaker": "Abuelo",
		"left_portrait": OLDMAN_PORTRAIT,
		"right_portrait": PLAYER_PORTRAIT,
		"active_side": "left",
		"text": "No le abras por nada del mundo. Si escuchas ruidos afuera, revisa bien, asegura las entradas y usa este libro si se acerca demasiado.",
	},
	{
		"speaker": "{player}",
		"left_portrait": OLDMAN_PORTRAIT,
		"right_portrait": PLAYER_PORTRAIT,
		"active_side": "right",
		"text": "Está bien, abuelo, tendré cuidado. Vaya a descansar tranquilo.",
	},
]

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

# La primera ventana está en las celdas (-13, -9) y (-12, -9).
# La segunda ventana ocupa las celdas (-3, -10) y (-4, -10).
# La zona de interacción de la chimenea corresponde al centro de la celda (12, 2)
# en House/Decoration (200, 40 píxeles en coordenadas del mundo).
const ENTRY_POINTS := {
	&"second_window": {
		"label": "la segunda ventana",
		"outside_position": Vector2(-48, -184),
		"inside_position": Vector2(-48, -112),
	},
	&"first_window": {
		"label": "la primera ventana",
		"outside_position": Vector2(-200, -192),
		"inside_position": Vector2(-200, -144),
	},
	&"chimney": {
		"label": "la chimenea",
		"outside_position": Vector2(-120, -192),
		"inside_position": Vector2(200, 40),
	},
}

enum RunState {
	PATROLLING,
	MOVING_TO_ENTRY,
	ENTRY_ALERT,
	ESCAPE_QTE,
	CHURCH_OBJECTIVE,
	FINISHED,
}

signal duel_requested(entry_point: StringName)

@export var gameplay_config: TintinGameplayConfig = preload("res://resources/gameplay/gameplay_config.tres")

@onready var tintin: TintinController = $Tintin
@onready var entrance: Area2D = $MainDoor
@onready var main_character: CharacterBody2D = $Main_Character
@onready var second_window_entry: Area2D = $SecondWindowEntry
@onready var first_window_entry: Area2D = $FirstWindowEntry
@onready var chimney_entry: Area2D = $ChimneyEntry
@onready var tintin_battle: TintinBattleMinigame = $TintinBattle
@onready var chimney_dodge: TintinChimneyDodgeMinigame = $TintinChimneyDodge
@onready var first_window_barricade: FirstWindowBarricadeMinigame = $FirstWindowBarricade
@onready var inventory_pickups: Node2D = $InventoryPickups
@onready var dialogue_box: GameDialogueBox = $DialogueBox
@onready var old_man: CharacterBody2D = $OldMan
@onready var intro_overlay: Control = $IntroTransition/Overlay
@onready var intro_label: Label = $IntroTransition/Overlay/IntroLabel
@onready var tintin_laugh_audio: AudioStreamPlayer2D = $TintinLaughAudio
@onready var fade_rect: ColorRect = $NightTransitionLayer/FadeRect

var _config: TintinGameplayConfig
var _game_data: Node
var _game_state: Node
var _rng := RandomNumberGenerator.new()
var _hud: TintinGameplayHUD
var _pickup_prompt: TintinPickupPrompt
var _whistle_player: AudioStreamPlayer2D
var _battle_active := false
var _escape_qte: TintinEscapeQTE
var _qte_active := false

var _state: RunState = RunState.PATROLLING
var _wave_number := 1
var _active_entry: StringName = &""
var _last_entry: StringName = &""
var _near_entries: Dictionary[StringName, bool] = {}
var _near_inventory_pickups: Dictionary[StringName, TintinInventoryPickup] = {}
var _inventory_panel: Node
var _whistle_cooldown := 0.0
var _attempt_cooldown := 0.0
var _entry_timeout := 0.0
var _initial_message := ""
var _run_finished := false
var _transition_started := false
var _run_started := false
var _cinematic_active := false


func _is_night() -> bool:
	return bool(_game_state.is_night) if _game_state != null else false


func _set_night(value: bool) -> void:
	if _game_state != null:
		_game_state.is_night = value


func _set_spawn_at_house_exit(value: bool) -> void:
	if _game_state != null:
		_game_state.spawn_at_house_exit = value


func _ready() -> void:
	intro_overlay.visible = false
	entrance.body_entered.connect(_on_entrance_body_entered)
	if fade_rect != null:
		fade_rect.modulate.a = 0.0
	_configure_entry_area(second_window_entry, &"second_window")
	_configure_entry_area(first_window_entry, &"first_window")
	_configure_entry_area(chimney_entry, &"chimney")

	_config = gameplay_config
	_game_data = get_node_or_null("/root/GameData")
	_game_state = get_node_or_null("/root/GameState")
	if _game_data == null:
		push_error("GameData is required to start the house scene.")
	if _game_state == null:
		push_error("GameState is required to collect inventory items.")
	else:
		_update_hearts_hud()
	_configure_inventory_pickups()
	tintin_battle.configure_inventory(_config.minigame_items)
	chimney_dodge.configure_inventory(_config.minigame_items)
	_rng.seed = _config.random_seed

	_hud = TintinGameplayHUD.new()
	add_child(_hud)
	_hud.restart_selected.connect(_on_restart_selected)
	_hud.menu_selected.connect(_on_menu_selected)
	_hud.credits_selected.connect(_on_credits_selected)

	_pickup_prompt = TintinPickupPrompt.new()
	_pickup_prompt.name = "PickupPromptLayer"
	add_child(_pickup_prompt)

	var qte_layer := CanvasLayer.new()
	qte_layer.layer = 30
	add_child(qte_layer)
	_escape_qte = EscapeQTE.new()
	_escape_qte.name = "EscapeQTE"
	qte_layer.add_child(_escape_qte)
	_escape_qte.escape_finished.connect(_on_escape_finished)

	_inventory_panel = INVENTORY_PANEL_SCENE.instantiate()
	add_child(_inventory_panel)
	_inventory_panel.configure(_config)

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
	first_window_barricade.barricade_finished.connect(_on_battle_finished)
	_apply_pending_result()
	# Durante el día Tintín permanece fuera de escena hasta que el abuelo
	# termina de contar lo que pasa y cae la noche.
	tintin.visible = false
	tintin.show_character(false)
	if _game_data != null and bool(_game_data.get("intro_completed")):
		old_man.queue_free()
		_start_round()
	else:
		main_character.set_physics_process(false)
		dialogue_box.dialogue_finished.connect(_on_intro_dialogue_finished, CONNECT_ONE_SHOT)
		intro_label.text = INTRO_TEXT
		intro_overlay.visible = true
		intro_overlay.modulate.a = 1.0
		call_deferred("_play_intro_transition")


func _play_intro_transition() -> void:
	intro_overlay.visible = true
	intro_overlay.modulate.a = 1.0
	await get_tree().create_timer(1.25).timeout

	var tween := create_tween()
	tween.tween_property(intro_overlay, "modulate:a", 0.0, 1.0)
	await tween.finished
	intro_overlay.visible = false
	dialogue_box.start_dialogue(INTRO_DIALOGUE)


func _process(delta: float) -> void:
	if not _run_started or _battle_active or _qte_active or _cinematic_active:
		return
	if _run_finished or _transition_started:
		return

	if _state == RunState.CHURCH_OBJECTIVE:
		_refresh_hud()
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


func _on_intro_dialogue_finished() -> void:
	if _game_data == null:
		push_error("GameData is required to finish the house introduction.")
		return
	_game_data.set("intro_completed", true)
	old_man.queue_free()
	# La noche solo empieza cuando terminan los diálogos del abuelo.
	if _is_night():
		main_character.set_physics_process(true)
		_start_round()
		return
	_start_night_cinematic()


func _start_night_cinematic() -> void:
	if _cinematic_active or _is_night():
		return
	_cinematic_active = true
	main_character.set_physics_process(false)
	if _whistle_player != null:
		_whistle_player.stop()
	tintin.stop_patrol()
	if _hud != null:
		_hud.set_interaction_prompt("")
		_hud.set_message("")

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
	if _hud != null:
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


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var key_event := event as InputEventKey
	if not key_event.pressed or key_event.echo:
		return
	if key_event.physical_keycode != KEY_E:
		return
	if _battle_active or _qte_active or _run_finished or _transition_started:
		return
	if _state == RunState.PATROLLING:
		if not _near_inventory_pickups.is_empty() and _collect_inventory_pickup():
			get_viewport().set_input_as_handled()
		return
	if _state != RunState.ENTRY_ALERT:
		return
	if not _near_entries.has(_active_entry):
		_hud.set_message("Acércate a %s para defenderte." % _entry_label(_active_entry))
		return

	_prepare_duel()
	if not tintin.start_stalking(_active_entry, true):
		_hud.set_message("No se pudo iniciar el duelo musical.")
		return
	get_viewport().set_input_as_handled()


func _configure_inventory_pickups() -> void:
	if _game_state == null:
		return
	for child in inventory_pickups.get_children():
		var pickup := child as TintinInventoryPickup
		if pickup == null:
			continue
		if pickup.respawn_seconds <= 0.0 and _config != null:
			pickup.respawn_seconds = _config.pickup_respawn_seconds
		pickup.body_entered.connect(_on_inventory_pickup_body_entered.bind(pickup))
		pickup.body_exited.connect(_on_inventory_pickup_body_exited.bind(pickup))
		if _game_state.has_collected_pickup(pickup.pickup_id):
			pickup.set_available(false)


func _on_inventory_pickup_body_entered(body: Node2D, pickup: TintinInventoryPickup) -> void:
	if body != main_character or _battle_active or _state != RunState.PATROLLING:
		return
	if not pickup.is_available():
		return
	_near_inventory_pickups[pickup.pickup_id] = pickup
	_refresh_pickup_prompt()


func _on_inventory_pickup_body_exited(body: Node2D, pickup: TintinInventoryPickup) -> void:
	if body != main_character:
		return
	if _near_inventory_pickups.erase(pickup.pickup_id):
		_refresh_pickup_prompt()


func _refresh_pickup_prompt() -> void:
	if _pickup_prompt == null:
		return
	if not _run_started or _battle_active or _state != RunState.PATROLLING:
		_pickup_prompt.hide_prompt()
		return
	for pickup in _near_inventory_pickups.values():
		if not is_instance_valid(pickup) or not pickup.is_available():
			continue
		_pickup_prompt.show_prompt("E: recoger %s" % pickup.item_definition.display_name)
		return
	_pickup_prompt.hide_prompt()


func _collect_inventory_pickup() -> bool:
	if _game_state == null or _state != RunState.PATROLLING or not _run_started:
		return false
	for pickup in _near_inventory_pickups.values():
		if not is_instance_valid(pickup):
			continue
		if not pickup.is_available():
			_near_inventory_pickups.erase(pickup.pickup_id)
			continue
		if not _game_state.collect_pickup(
			pickup.pickup_id, pickup.item_definition.item_id, pickup.respawn_seconds
		):
			push_warning("Could not collect inventory pickup '%s'." % pickup.pickup_id)
			_pickup_prompt.show_confirmation("No se pudo recoger el objeto.")
			return false
		_near_inventory_pickups.erase(pickup.pickup_id)
		var display_name: String = pickup.item_definition.display_name
		pickup.set_available(false)
		_pickup_prompt.show_confirmation("%s recogido." % display_name)
		return true
	return false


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


func _start_round() -> void:
	_run_started = true
	_run_finished = false
	_transition_started = false
	if GameState.CHURCH_SPECIAL_WAVES.has(_wave_number):
		if _game_state == null or not _game_state.begin_church_wave():
			push_error("Could not start the special church wave.")
			return
		TintinDuel.wave_number = _wave_number
		_state = RunState.CHURCH_OBJECTIVE
		_active_entry = &""
		_near_entries.clear()
		if _whistle_player != null:
			_whistle_player.stop()
		tintin.stop_patrol()
		tintin.set_physics_process(false)
		tintin.visible = false
		_hud.hide_overlays()
		_hud.clear_alert()
		_hud.set_interaction_prompt("Sal a la ciudad por la puerta y busca el acceso.")
		_hud.set_message("Oleada %d: completa el ritual en la ciudad." % _wave_number)
		_initial_message = ""
		_refresh_hud()
		_pickup_prompt.hide_prompt()
		return

	_state = RunState.PATROLLING
	_active_entry = &""
	# No borrar _last_entry: debe sobrevivir entre oleadas para que Tintín
	# alterne entre la ventana y la chimenea en lugar de repetir al azar.
	_near_entries.clear()
	_entry_timeout = 0.0
	_attempt_cooldown = _roll_attempt_delay()
	_whistle_cooldown = _roll_whistle_interval()

	tintin.visible = true
	tintin.set_physics_process(true)
	tintin.reset_for_new_run(_config, _rng)
	tintin.setup_patrol(PATROL_POINTS, _config.patrol_speed)
	tintin.global_position = PATROL_POINTS[0]
	tintin.start_patrol()

	_hud.hide_overlays()
	_hud.clear_alert()
	_hud.set_interaction_prompt("Vigila las ventanas y la chimenea.")
	_hud.set_message(
		_initial_message if not _initial_message.is_empty()
		else "Escucha el silbido de Tintín."
	)
	_initial_message = ""
	_refresh_hud()
	_refresh_pickup_prompt()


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
	_pickup_prompt.hide_prompt()


func _choose_entry_point() -> StringName:
	var choices: Array[StringName] = [&"second_window", &"first_window", &"chimney"]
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
	_play_whistle(_config.close_whistle_volume_db)
	_refresh_hud()


func _on_entry_timeout() -> void:
	if _battle_active or _qte_active or _state != RunState.ENTRY_ALERT:
		return
	if _run_finished or _transition_started:
		return
	_start_escape_attempt()


func _start_escape_attempt() -> void:
	if _run_finished or _qte_active:
		return
	if _game_state == null:
		push_error("GameState is required to track escape attempts.")
		_finish_run("DERROTA", "No se pudo iniciar el forcejeo. Fin del juego.")
		return
	if _escape_count() >= MAX_ESCAPES:
		_finish_run("DERROTA", "Tintín ha entrado por cuarta vez. Fin del juego.")
		return

	_qte_active = true
	_state = RunState.ESCAPE_QTE
	if _inventory_panel != null:
		_inventory_panel.set_minigame_active(true)
	tintin.stop_patrol()
	if _whistle_player != null:
		_whistle_player.stop()
	main_character.set_physics_process(false)
	_hud.clear_alert()
	_hud.set_interaction_prompt("")
	_hud.set_message("")
	_hud.visible = false
	_escape_qte.start_escape(_escape_count(), MAX_ESCAPES, _config)
	_refresh_hud()


func _on_escape_finished(success: bool) -> void:
	if not _qte_active:
		return
	_qte_active = false
	if _inventory_panel != null:
		_inventory_panel.set_minigame_active(false)
	if not success:
		_hud.visible = true
		_finish_run("DERROTA", "Fallaste el forcejeo. Tintín te atrapó. Fin del juego.")
		return

	_game_state.set("escape_count", _escape_count() + 1)
	_update_hearts_hud()
	main_character.set_physics_process(true)
	_hud.visible = true
	_initial_message = "¡Escapaste! (%d/%d)" % [maxi(0, MAX_ESCAPES - _escape_count()), MAX_ESCAPES]
	_start_round()


func _escape_count() -> int:
	if _game_state == null:
		return 0
	return int(_game_state.get("escape_count"))


func _on_entry_area_body_entered(body: Node2D, entry_point: StringName) -> void:
	if body != main_character or _battle_active or _qte_active:
		return
	_near_entries[entry_point] = true
	_refresh_hud()


func _on_entry_area_body_exited(body: Node2D, entry_point: StringName) -> void:
	if body != main_character or _battle_active or _qte_active:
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
	if _inventory_panel != null:
		_inventory_panel.set_minigame_active(true)
	tintin.stop_patrol()
	if _whistle_player != null:
		_whistle_player.stop()
	main_character.set_physics_process(false)
	_hud.visible = false
	if entry_point == &"chimney":
		chimney_dodge.start_dodge(entry_point)
	elif entry_point == &"first_window":
		first_window_barricade.start_barricade(entry_point, _wave_number, _config)
	else:
		tintin_battle.start_battle(entry_point)


func _on_battle_finished(victory: bool) -> void:
	_battle_active = false
	if _inventory_panel != null:
		_inventory_panel.set_minigame_active(false)
	_hud.visible = true
	if victory:
		main_character.set_physics_process(true)
		if tintin.get_state() == TintinController.State.ATTACKING:
			tintin.resolve_encounter()
		TintinDuel.last_result = &"victory"
		TintinDuel.cleared_wave = _wave_number
		TintinDuel.next_wave = _wave_number + 1
		if _wave_number >= 15:
			_finish_run("¡VICTORIA!", "Has sobrevivido hasta el amanecer. El Tintín no te volverá a perseguir")
			return
		_initial_message = "¡Has ganado la oleada %d!" % _wave_number
		_wave_number += 1
		_start_round()
	else:
		_start_escape_attempt()


func _finish_run(title_text: String, body_text: String) -> void:
	if _run_finished:
		return
	_run_finished = true
	_state = RunState.FINISHED
	tintin.stop_patrol()
	_hud.clear_alert()
	_hud.set_interaction_prompt("")
	_hud.show_ending(title_text, body_text)


func _on_restart_selected() -> void:
	_reset_duel_session()
	get_tree().reload_current_scene()


func _on_menu_selected() -> void:
	_reset_duel_session()
	get_tree().change_scene_to_file(MAIN_MENU_SCENE)


func _on_credits_selected() -> void:
	_reset_duel_session()
	get_tree().change_scene_to_file(CREDITS_SCENE)


func _reset_duel_session() -> void:
	TintinDuel.last_result = &""
	TintinDuel.entry_point = &"second_window"
	TintinDuel.last_entry_point = &""
	TintinDuel.wave_number = 1
	TintinDuel.next_wave = 1
	TintinDuel.cleared_wave = 0
	if _game_state != null:
		_game_state.set("escape_count", 0)
	_update_hearts_hud(true)


func _update_hearts_hud(reset: bool = false) -> void:
	var hearts := get_node_or_null("/root/BarraCorazones")
	if hearts == null:
		return
	if reset:
		hearts.call("reiniciar_forcejeos")
	else:
		hearts.call("actualizar_forcejeos", MAX_ESCAPES - _escape_count(), MAX_ESCAPES)


func _refresh_hud() -> void:
	if _hud == null or _config == null:
		return

	_hud.set_status(
		_wave_number,
		_state_label(),
		_whistle_cooldown,
		_escape_count(),
		MAX_ESCAPES
	)
	if _state == RunState.ENTRY_ALERT:
		_hud.show_alert(_entry_label(_active_entry), _entry_timeout)
	else:
		_hud.clear_alert()
	_refresh_interaction_prompt()


func _refresh_interaction_prompt() -> void:
	if _run_finished:
		_hud.set_interaction_prompt("")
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
		RunState.ESCAPE_QTE:
			_hud.set_interaction_prompt("")
		RunState.CHURCH_OBJECTIVE:
			_hud.set_interaction_prompt(
				"Sal a la ciudad por la puerta y busca el acceso."
			)
		_:
			_hud.set_interaction_prompt("Vigila las ventanas y la chimenea.")


func _state_label() -> String:
	match _state:
		RunState.PATROLLING:
			return "Rondando la casa"
		RunState.MOVING_TO_ENTRY:
			return "Acercándose a %s" % _entry_label(_active_entry)
		RunState.ENTRY_ALERT:
			return "¡Intentando entrar por %s!" % _entry_label(_active_entry)
		RunState.ESCAPE_QTE:
			return "Forcejeando con Tintín"
		RunState.CHURCH_OBJECTIVE:
			return "Ritual especial"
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
	if body != main_character or _cinematic_active or _transition_started:
		return
	if not _is_night():
		if _hud != null:
			_hud.set_message(DAY_EXIT_MESSAGE)
		return
	if _battle_active or _qte_active or _run_finished:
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
