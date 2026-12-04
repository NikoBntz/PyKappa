extends Node2D
class_name TintinGameHouse

const TintinController = preload("res://scenes/characters/El_Tintin/tintin.gd")
const CITY_GAME := "res://scenes/Game/Game/game.tscn"

const ENTRY_POINTS: Array[StringName] = [
	&"window",
	&"front_door",
	&"chimney",
]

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
var _pending_victory := false
var _run_finished := false
var _run_seed := 1
var transition_started := false


func _ready() -> void:
	entrance.body_entered.connect(_on_entrance_body_entered)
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
	_hud.window_toggled.connect(_on_window_toggled)
	_hud.upgrade_selected.connect(_on_upgrade_selected)
	_hud.restart_selected.connect(_on_restart_selected)

	_start_new_run(_config.random_seed)


func _process(delta: float) -> void:
	if _run_finished:
		return
	if _pending_victory:
		_refresh_status()
		return

	_elapsed_seconds += delta
	if _elapsed_seconds >= _config.dawn_duration_seconds:
		_finish_run(
			"Final ambiguo",
			"Amanece. El silbido se pierde entre los árboles."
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
	_pending_victory = false
	_run_finished = false

	_combat.configure(tintin, _config, _rng)
	_combat.reset_for_new_run(_rng)
	_combat.set_steady_resolve_level(_steady_resolve_level)
	tintin.reset_for_new_run(_config, _rng)
	_hud.hide_overlays()
	_hud.set_window_open(_window_open)
	_hud.set_message("Semilla: %d. El silbido aún está lejos." % _run_seed)
	_hud.set_clue("Silbido lejano: bosque")
	_refresh_hud()


func _start_wave() -> void:
	if _run_finished or _wave_active or _combat.is_in_encounter():
		return

	var entry_point := _choose_entry_point()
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

	tintin.start_stalking(entry_point, attack_immediately)
	var clue_description := "Silbido cercano junto a %s." % _entry_point_label(clue_entry)
	if is_decoy and clue_entry == entry_point:
		clue_description = "El Oído del monte detecta el engaño. El silbido real viene de %s." % _entry_point_label(entry_point)
	elif is_decoy:
		clue_description = "Un silbido fuerte suena junto a %s. Podría ser un engaño." % _entry_point_label(clue_entry)
	_hud.set_clue(clue_description)
	_hud.set_message("Oleada %d: escucha antes de elegir." % _wave_number)
	if is_decoy:
		_play_whistle(_config.decoy_whistle_volume_db)
	_refresh_hud()
	wave_started.emit(_wave_number, entry_point, clue_entry, is_decoy, attack_immediately)


func _choose_entry_point() -> StringName:
	var choices := ENTRY_POINTS.duplicate()
	if not _last_entry_point.is_empty():
		choices.erase(_last_entry_point)
	return choices[_rng.randi_range(0, choices.size() - 1)]


func _choose_different_entry(entry_point: StringName) -> StringName:
	var choices := ENTRY_POINTS.duplicate()
	choices.erase(entry_point)
	return choices[_rng.randi_range(0, choices.size() - 1)]


func _on_tintin_state_changed(previous_state: int, new_state: int) -> void:
	if _run_finished:
		return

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
			"El encanto llega a su límite. La noche termina aquí."
		)
	_refresh_hud()


func _on_whistle_cue_changed(cue: int) -> void:
	match cue:
		TintinController.WhistleCue.DISTANT:
			_hud.set_clue("Silbido lejano: bosque")
			_whistle_cooldown = _config.distant_whistle_interval_seconds
			_play_whistle(_config.distant_whistle_volume_db)
		TintinController.WhistleCue.CLOSE:
			_hud.set_clue("Silbido cercano junto a %s." % _entry_point_label(tintin.get_entry_point()))
			_whistle_cooldown = _config.close_whistle_interval_seconds
			_play_whistle(_config.close_whistle_volume_db)
		TintinController.WhistleCue.SILENT:
			_hud.set_clue("El silbido se corta.")


func _on_defense_selected(defense_id: StringName) -> void:
	if _run_finished or _upgrade_pending:
		return
	if _combat.use_defense(defense_id, _repels, _window_open):
		_refresh_hud()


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


func _on_window_toggled() -> void:
	if _run_finished or _upgrade_pending:
		return
	_window_open = not _window_open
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
	if _pending_victory:
		_finish_run(
			"Victoria",
			"Has repelido a Tintín tres veces antes del amanecer."
		)
		return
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
	_pending_victory = _repels >= _config.repels_to_victory
	_hud.show_upgrade_choices(_woods_ear_level, _steady_resolve_level)
	_hud.set_message("Tintín retrocede. Elige qué aprender del libro.")
	_refresh_actions()


func _complete_wave() -> void:
	_wave_active = false
	_wave_cooldown = _config.wave_interval_seconds
	_refresh_actions()


func _finish_run(title_text: String, body_text: String) -> void:
	if _run_finished:
		return
	_run_finished = true
	_wave_active = false
	_upgrade_pending = false
	_hud.show_ending(title_text, body_text)
	_refresh_actions()
	var outcome: StringName = &"ambiguous"
	if title_text == "Victoria":
		outcome = &"victory"
	elif title_text == "Derrota":
		outcome = &"defeat"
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
		_repels,
		_config.repels_to_victory,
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
	_hud.set_defenses(defenses, can_defend)
	_hud.set_whistle_available(
		not _run_finished
		and not _upgrade_pending
		and current_state == TintinController.State.STALKING
	)
	_hud.set_noncombat_actions_available(not _run_finished and not _upgrade_pending)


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


func _entry_point_label(entry_point: StringName) -> String:
	match entry_point:
		&"window":
			return "la ventana"
		&"front_door":
			return "la puerta"
		&"chimney":
			return "la chimenea"
		_:
			return str(entry_point)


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
