extends Node2D
class_name TintinGameHouse

const TintinController = preload("res://scenes/characters/El_Tintin/tintin.gd")
const CITY_GAME := "res://scenes/Game/Game/game.tscn"

const ENTRY_POINTS: Array[StringName] = [
	&"window",
	&"front_door",
	&"chimney",
]

const DEFENSE_SPOTS := {
	&"Mirror": { "defense_id": &"mirror", "entry_point": &"front_door" },
	&"Guitar": { "defense_id": &"guitar", "entry_point": &"chimney" },
	&"Window_seeds": { "defense_id": &"rice_seeds", "entry_point": &"window" },
}

signal wave_started(wave_number: int, entry_point: StringName, clue_entry: StringName, is_decoy: bool, attack_immediately: bool)
signal run_finished(outcome: StringName)

@export var gameplay_config: TintinGameplayConfig = preload("res://resources/gameplay/gameplay_config.tres")

@onready var tintin: TintinController = $Tintin
@onready var entrance: Area2D = $MainDoor
@onready var main_character: CharacterBody2D = $Main_Character

var _config: TintinGameplayConfig
var _rng := RandomNumberGenerator.new()
var _combat: TintinCombatController
var _hud: TintinGameplayHUD
var _whistle_player: AudioStreamPlayer
var _elapsed_seconds := 0.0
var _wave_cooldown := 0.0
var _whistle_cooldown := 0.0
var _wave_number := 0
var _repels := 0
var _last_entry_point: StringName = &""
var _woods_ear_level := 0
var _steady_resolve_level := 0
var _window_open := false
var _wave_active := false
var _upgrade_pending := false
var _run_finished := false
var _run_seed := 1
var transition_started := false
var _nearby_defense_spots: Dictionary[StringName, bool] = {}
var _active_defense_spot: StringName = &""


func _ready() -> void:
	entrance.body_entered.connect(_on_entrance_body_entered)
	_connect_defense_spots()
	_config = gameplay_config
	_combat = TintinCombatController.new()
	add_child(_combat)
	_hud = TintinGameplayHUD.new()
	add_child(_hud)
	_whistle_player = AudioStreamPlayer.new()
	_whistle_player.stream = _make_whistle_stream()
	add_child(_whistle_player)

	_combat.configure(tintin, _config, _rng)
	_combat.encounter_started.connect(_on_encounter_started)
	_combat.encounter_finished.connect(_on_encounter_finished)
	_combat.stats_changed.connect(_refresh_status)
	_combat.combat_log.connect(_hud.set_message)
	tintin.state_changed.connect(_on_tintin_state_changed)
	tintin.whistle_cue_changed.connect(_on_whistle_cue_changed)

	_hud.defense_selected.connect(_on_defense_selected)
	_hud.whistle_back_selected.connect(_on_whistle_back_selected)
	_hud.book_selected.connect(_on_book_selected)
	_hud.upgrade_selected.connect(_on_upgrade_selected)
	_hud.restart_selected.connect(_on_restart_selected)

	_start_new_run(_config.random_seed)


func _process(delta: float) -> void:
	if _run_finished:
		return

	_elapsed_seconds += delta
	if _elapsed_seconds >= _config.dawn_duration_seconds:
		_finish_run(
			"Victoria",
			"Amanece. Has sobrevivido la noche.",
			&"victory"
		)
		return

	_update_whistle(delta)
	if not _wave_active and not _upgrade_pending:
		_wave_cooldown -= delta
		if _wave_cooldown <= 0.0:
			_start_wave()

	_refresh_status()


func _start_new_run(seed_value: int) -> void:
	_run_seed = maxi(1, seed_value)
	_rng = RandomNumberGenerator.new()
	_rng.seed = _run_seed
	_elapsed_seconds = 0.0
	_wave_cooldown = _config.wave_interval_seconds
	_whistle_cooldown = 0.0
	_wave_number = 0
	_repels = 0
	_last_entry_point = &""
	_woods_ear_level = 0
	_steady_resolve_level = 0
	_window_open = false
	_wave_active = false
	_upgrade_pending = false
	_run_finished = false

	_combat.configure(tintin, _config, _rng)
	_combat.reset_for_new_run(_rng)
	_combat.set_steady_resolve_level(_steady_resolve_level)
	tintin.reset_for_new_run(_config, _rng)
	_hud.hide_overlays()
	_hud.set_window_open(_window_open)
	_hud.set_message("Semilla: %d. El silbido aún está lejos." % _run_seed)
	_hud.set_entry_cue(&"woods")
	_refresh_hud()


func _start_wave() -> void:
	if _run_finished or _wave_active or _combat.is_in_encounter():
		return

	var entry_point := _choose_entry_point()
	if entry_point.is_empty():
		_wave_cooldown = _config.wave_interval_seconds
		return
	_last_entry_point = entry_point
	_wave_number += 1
	_wave_active = true

	var clue_entry := entry_point
	var is_decoy := _rng.randf() < _config.decoy_chance
	if is_decoy:
		clue_entry = _choose_different_entry(entry_point)
		if _woods_ear_level > 0:
			var accuracy := minf(
				_config.whistle_accuracy_max,
				_config.whistle_accuracy_base
				+ (_woods_ear_level - 1) * _config.whistle_accuracy_per_woods_ear_level
			)
			if _rng.randf_range(0.0, 100.0) < accuracy:
				clue_entry = entry_point

	var attack_immediately := false
	if _wave_number >= _config.aggression_start_wave:
		attack_immediately = _rng.randf() < _config.wave_three_aggression_chance

	_hud.set_entry_cue(clue_entry, is_decoy and clue_entry != entry_point)
	tintin.start_stalking(entry_point, attack_immediately)
	_hud.set_message("Oleada %d: escucha antes de elegir." % _wave_number)
	if is_decoy:
		_play_whistle(_config.decoy_whistle_volume_db)
	_refresh_hud()
	wave_started.emit(_wave_number, entry_point, clue_entry, is_decoy, attack_immediately)


func _choose_entry_point() -> StringName:
	var choices: Array[StringName] = []
	for entry_point in ENTRY_POINTS:
		if _has_unlocked_defense_at_entry(entry_point):
			choices.append(entry_point)
	if not _last_entry_point.is_empty():
		choices.erase(_last_entry_point)
	if choices.is_empty():
		push_error("No unlocked defense is available for a non-repeating entry point.")
		return &""
	return choices[_rng.randi_range(0, choices.size() - 1)]


func _has_unlocked_defense_at_entry(entry_point: StringName) -> bool:
	var available_defenses := _combat.get_available_defenses(_repels, true)
	for spot_data in DEFENSE_SPOTS.values():
		if spot_data.entry_point != entry_point:
			continue
		for defense in available_defenses:
			if defense.defense_id == spot_data.defense_id:
				return true
	return false


func _choose_different_entry(entry_point: StringName) -> StringName:
	var choices := ENTRY_POINTS.duplicate()
	choices.erase(entry_point)
	return choices[_rng.randi_range(0, choices.size() - 1)]


func _on_tintin_state_changed(previous_state: int, new_state: int) -> void:
	if _run_finished:
		return

	if new_state == TintinController.State.HIDDEN:
		_hud.set_entry_cue(&"woods")
	elif new_state == TintinController.State.ATTACKING or new_state == TintinController.State.RETREATED:
		_hud.set_entry_cue(&"")

	if previous_state == TintinController.State.STALKING and new_state == TintinController.State.HIDDEN:
		_register_repel()
		_complete_wave()
	elif previous_state == TintinController.State.ATTACKING and new_state == TintinController.State.RETREATED:
		_register_repel()
	elif previous_state == TintinController.State.RETREATED and new_state == TintinController.State.HIDDEN:
		_complete_wave()

	_refresh_hud()


func _on_encounter_started(_entry_point: StringName) -> void:
	_refresh_hud()
	_hud.set_message("Turno de defensa. Elige un objeto.")


func _on_encounter_finished(victory: bool) -> void:
	if not victory and not _run_finished:
		_finish_run(
			"Derrota",
			"El encanto llega a su límite. La noche termina aquí.",
			&"defeat"
		)
	_refresh_hud()


func _on_whistle_cue_changed(cue: int) -> void:
	match cue:
		TintinController.WhistleCue.DISTANT:
			_whistle_cooldown = _config.distant_whistle_interval_seconds
			_play_whistle(_config.distant_whistle_volume_db)
		TintinController.WhistleCue.CLOSE:
			_whistle_cooldown = _config.close_whistle_interval_seconds
			_play_whistle(_config.close_whistle_volume_db)
		TintinController.WhistleCue.SILENT:
			pass


func _on_defense_selected(defense_id: StringName) -> void:
	if _run_finished or _upgrade_pending:
		return
	if _active_defense_spot.is_empty():
		_hud.set_message("Acércate a una defensa para usarla.")
		return
	var spot_data: Dictionary = DEFENSE_SPOTS[_active_defense_spot]
	if defense_id != spot_data.defense_id:
		_hud.set_message("Esa defensa no está en este lugar.")
		return
	_use_defense_at_spot(_active_defense_spot)


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var key_event := event as InputEventKey
	if not key_event.pressed or key_event.echo:
		return

	if key_event.physical_keycode == KEY_Q:
		if _active_defense_spot != &"Window_seeds":
			return
		if _window_open:
			_set_window_open(false)
		else:
			_hud.set_message("La ventana ya está cerrada.")
		get_viewport().set_input_as_handled()
		return

	if key_event.physical_keycode != KEY_E:
		return
	if _active_defense_spot.is_empty():
		_hud.set_message("Acércate a la ventana o a una defensa y presiona E.")
		return

	if _active_defense_spot == &"Window_seeds" and not _window_open:
		_set_window_open(true)
		get_viewport().set_input_as_handled()
		return

	_use_defense_at_spot(_active_defense_spot)
	get_viewport().set_input_as_handled()


func _connect_defense_spots() -> void:
	for spot_name in DEFENSE_SPOTS:
		var spot := get_node_or_null(NodePath(str(spot_name))) as Area2D
		if spot == null:
			push_error("Missing defense interaction area: %s" % spot_name)
			continue
		spot.collision_layer = 0
		spot.collision_mask = 4
		spot.body_entered.connect(_on_defense_spot_body_entered.bind(spot_name))
		spot.body_exited.connect(_on_defense_spot_body_exited.bind(spot_name))


func _on_defense_spot_body_entered(body: Node2D, spot_name: StringName) -> void:
	if body != main_character:
		return
	_nearby_defense_spots[spot_name] = true
	_active_defense_spot = spot_name
	_refresh_actions()


func _on_defense_spot_body_exited(body: Node2D, spot_name: StringName) -> void:
	if body != main_character:
		return
	_nearby_defense_spots.erase(spot_name)
	if _active_defense_spot == spot_name:
		_active_defense_spot = &""
		for nearby_spot in _nearby_defense_spots:
			_active_defense_spot = nearby_spot
			break
	_refresh_actions()


func _use_defense_at_spot(spot_name: StringName) -> bool:
	if _run_finished or _upgrade_pending or not _nearby_defense_spots.has(spot_name):
		return false

	var spot_data: Dictionary = DEFENSE_SPOTS[spot_name]
	if tintin.get_entry_point() != spot_data.entry_point:
		_hud.set_message("La amenaza aún no está en esta entrada.")
		return false
	var unavailable_message := _defense_unavailable_message(spot_data.defense_id)
	if not unavailable_message.is_empty():
		_hud.set_message(unavailable_message)
		return false
	if not _combat.use_defense(spot_data.defense_id, _repels, _window_open):
		return false
	_refresh_hud()
	return true


func _on_whistle_back_selected() -> void:
	if _run_finished or _upgrade_pending:
		return
	_combat.whistle_back()
	_refresh_hud()


func _on_book_selected() -> void:
	if _run_finished or _upgrade_pending:
		return
	var unlocked_names: Array[String] = []
	for defense in _combat.get_available_defenses(_repels, _window_open):
		unlocked_names.append(defense.display_name)
	_hud.show_book(_woods_ear_level, _steady_resolve_level, unlocked_names)


func _set_window_open(is_open: bool) -> void:
	if (
		_run_finished
		or _upgrade_pending
		or not _nearby_defense_spots.has(&"Window_seeds")
		or _window_open == is_open
	):
		return
	_window_open = is_open
	_hud.set_window_open(_window_open)
	_hud.set_message("La ventana está abierta." if _window_open else "La ventana está cerrada.")
	_refresh_actions()


func _on_upgrade_selected(upgrade_id: StringName) -> void:
	if not _upgrade_pending or _run_finished:
		return
	match upgrade_id:
		&"woods_ear":
			_woods_ear_level += 1
			_hud.set_message("Oído del monte mejora al nivel %d." % _woods_ear_level)
		&"steady_resolve":
			_steady_resolve_level += 1
			_combat.set_steady_resolve_level(_steady_resolve_level)
			_hud.set_message("Temple mejora al nivel %d." % _steady_resolve_level)
		_:
			push_warning("Unknown book upgrade: %s" % upgrade_id)
			return

	_upgrade_pending = false
	_hud.hide_overlays()
	if not _wave_active:
		_wave_cooldown = _config.wave_interval_seconds
	_refresh_hud()


func _on_restart_selected() -> void:
	_start_new_run(_run_seed + 1)


func _register_repel() -> void:
	if _run_finished or _upgrade_pending:
		return

	_repels += 1
	_upgrade_pending = true
	_hud.show_upgrade_choices(_woods_ear_level, _steady_resolve_level)
	_hud.set_message("Tintín retrocede. Elige qué aprender del libro.")
	_refresh_actions()


func _complete_wave() -> void:
	_wave_active = false
	_wave_cooldown = _config.wave_interval_seconds
	_refresh_actions()


func _finish_run(title_text: String, body_text: String, outcome: StringName) -> void:
	if _run_finished:
		return
	_run_finished = true
	_wave_active = false
	_upgrade_pending = false
	_hud.show_ending(title_text, body_text)
	_refresh_actions()
	run_finished.emit(outcome)


func _refresh_hud() -> void:
	_refresh_status()
	_refresh_actions()


func _refresh_status(_charm: float = 0.0, _charm_max: float = 0.0, _stalking: float = 0.0, _stalking_max: float = 0.0) -> void:
	if _hud == null or _config == null:
		return
	var state_name: String = TintinController.State.keys()[tintin.get_state()]
	var player_state := _state_label(state_name)
	_hud.set_status(
		_config.dawn_duration_seconds - _elapsed_seconds,
		_wave_number,
		player_state,
		tintin.get_stalking(),
		_config.maximum_stalking,
		_combat.get_charm(),
		_config.maximum_charm
	)


func _refresh_actions() -> void:
	if _hud == null or _combat == null or _config == null:
		return
	var current_state := tintin.get_state()
	var can_defend := not _run_finished and not _upgrade_pending and (
		current_state == TintinController.State.STALKING or _combat.is_player_turn()
	)
	var defenses := _combat.get_available_defenses(_repels, _window_open)
	var usable_defense_id: StringName = &""
	if can_defend and not _active_defense_spot.is_empty():
		var spot_data: Dictionary = DEFENSE_SPOTS[_active_defense_spot]
		if tintin.get_entry_point() == spot_data.entry_point:
			usable_defense_id = spot_data.defense_id
	_hud.set_defenses(defenses, usable_defense_id)
	_hud.set_whistle_available(
		not _run_finished
		and not _upgrade_pending
		and current_state == TintinController.State.STALKING
	)
	_hud.set_noncombat_actions_available(not _run_finished and not _upgrade_pending)
	_refresh_interaction_prompt(can_defend, usable_defense_id)


func _refresh_interaction_prompt(can_defend: bool, usable_defense_id: StringName) -> void:
	if _run_finished:
		_hud.set_interaction_prompt("")
		return
	if _upgrade_pending:
		_hud.set_interaction_prompt("Elige una mejora del libro.")
		return
	if _active_defense_spot.is_empty():
		_hud.set_interaction_prompt("Acércate a la ventana o a una defensa y presiona E.")
		return

	if _active_defense_spot == &"Window_seeds":
		if not _window_open:
			_hud.set_interaction_prompt("Presiona E para abrir la ventana.")
			return

		var unavailable_message := _defense_unavailable_message(&"rice_seeds")
		if not unavailable_message.is_empty():
			_hud.set_interaction_prompt(
				"%s Presiona Q para cerrar la ventana." % unavailable_message
			)
		elif tintin.get_entry_point() != &"window":
			_hud.set_interaction_prompt(
				"La amenaza aún no está en la ventana. Presiona Q para cerrar."
			)
		elif not can_defend:
			_hud.set_interaction_prompt("Espera tu turno; presiona Q para cerrar la ventana.")
		else:
			_hud.set_interaction_prompt("Presiona E para lanzar las semillas o Q para cerrar.")
		return

	var spot_data: Dictionary = DEFENSE_SPOTS[_active_defense_spot]
	var defense_name := _defense_display_name(spot_data.defense_id)
	if tintin.get_entry_point() != spot_data.entry_point:
		_hud.set_interaction_prompt("%s: espera la señal en esta entrada." % defense_name)
	elif not can_defend:
		_hud.set_interaction_prompt("%s: espera tu turno." % defense_name)
	else:
		var unavailable_message := _defense_unavailable_message(spot_data.defense_id)
		if not unavailable_message.is_empty() or usable_defense_id != spot_data.defense_id:
			_hud.set_interaction_prompt(
				unavailable_message if not unavailable_message.is_empty()
				else "%s: aún no está disponible." % defense_name
			)
		else:
			_hud.set_interaction_prompt("Presiona E para usar %s." % defense_name)


func _defense_display_name(defense_id: StringName) -> String:
	match defense_id:
		&"guitar":
			return "la guitarra"
		&"mirror":
			return "el espejo"
		&"rice_seeds":
			return "las semillas de arroz"
		_:
			return str(defense_id)


func _defense_unavailable_message(defense_id: StringName) -> String:
	for defense in _config.defense_definitions:
		if defense.defense_id != defense_id:
			continue
		if defense.unlock_after_repels > _repels:
			return "Esta defensa se desbloquea tras %d repelido(s)." % defense.unlock_after_repels
		if defense.requires_open_window and not _window_open:
			return "Abre la ventana antes de usar las semillas de arroz."
		return ""
	return "Esta defensa no está configurada."


func _state_label(state_name: String) -> String:
	match state_name:
		"HIDDEN":
			return "Oculto"
		"STALKING":
			return "Acechando"
		"ATTACKING":
			return "Atacando"
		"RETREATED":
			return "Retirado"
		_:
			return state_name


func _update_whistle(delta: float) -> void:
	var cue := tintin.get_whistle_cue()
	if cue == TintinController.WhistleCue.SILENT:
		return
	_whistle_cooldown -= delta
	if _whistle_cooldown > 0.0:
		return
	if cue == TintinController.WhistleCue.CLOSE:
		_play_whistle(_config.close_whistle_volume_db)
		_whistle_cooldown = _config.close_whistle_interval_seconds
	else:
		_play_whistle(_config.distant_whistle_volume_db)
		_whistle_cooldown = _config.distant_whistle_interval_seconds


func _play_whistle(volume_db: float) -> void:
	if _run_finished or _whistle_player == null:
		return
	_whistle_player.volume_db = volume_db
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
	if body != main_character or transition_started:
		return

	transition_started = true
	call_deferred("_change_to_city")

func _change_to_city() -> void:
	var error := get_tree().change_scene_to_file(CITY_GAME)
	if error != OK:
		transition_started = false
		push_error("Could not change to the city scene: %s" % error)
