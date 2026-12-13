extends Node
class_name TintinCombatController

const TintinController = preload("res://scenes/characters/El_Tintin/tintin.gd")

signal stats_changed(charm: float, charm_max: float, stalking: float, stalking_max: float)
signal combat_log(message: String)
signal encounter_started(entry_point: StringName)
signal encounter_finished(victory: bool)

var _tintin: TintinController
var _config: TintinGameplayConfig
var _rng: RandomNumberGenerator
var _in_encounter := false
var _player_turn := false
var _charm := 0.0
var _steady_resolve_level := 0
var _suppressed_enemy_turns := 0
var _skip_next_enemy_attack := false
var _light_defense_active := false


func configure(tintin: TintinController, gameplay_config: TintinGameplayConfig, run_rng: RandomNumberGenerator) -> void:
	_tintin = tintin
	_config = gameplay_config
	_rng = run_rng
	if not _tintin.state_changed.is_connected(_on_tintin_state_changed):
		_tintin.state_changed.connect(_on_tintin_state_changed)
	if not _tintin.encounter_started.is_connected(_on_tintin_encounter_started):
		_tintin.encounter_started.connect(_on_tintin_encounter_started)


func reset_for_new_run(run_rng: RandomNumberGenerator) -> void:
	_rng = run_rng
	_in_encounter = false
	_player_turn = false
	_charm = _config.initial_charm
	_steady_resolve_level = 0
	_suppressed_enemy_turns = 0
	_skip_next_enemy_attack = false
	_light_defense_active = false
	_emit_stats()


func set_steady_resolve_level(level: int) -> void:
	_steady_resolve_level = maxi(0, level)


func is_in_encounter() -> bool:
	return _in_encounter


func is_player_turn() -> bool:
	return _in_encounter and _player_turn


func get_charm() -> float:
	return _charm


func get_stalking() -> float:
	return _tintin.get_stalking()


func get_available_defenses(repels: int, window_open: bool) -> Array[TintinDefenseDefinition]:
	var available: Array[TintinDefenseDefinition] = []
	for defense in _config.defense_definitions:
		if defense.unlock_after_repels > repels:
			continue
		if defense.requires_open_window and not window_open:
			continue
		available.append(defense)
	return available


func use_defense(defense_id: StringName, repels: int, window_open: bool) -> bool:
	var defense = _find_defense(defense_id)
	if defense == null or defense not in get_available_defenses(repels, window_open):
		combat_log.emit("Esa defensa no está disponible.")
		return false

	var tintin_state := _tintin.get_state()
	if tintin_state == TintinController.State.STALKING:
		if defense.dismisses_stalking_without_combat:
			combat_log.emit("La guitarra hace retroceder a Tintín.")
			return _tintin.dismiss_from_stalking()
		return _tintin.apply_stalking_defense(defense.stalking_reduction)

	if tintin_state != TintinController.State.ATTACKING:
		combat_log.emit("Esa defensa no se puede usar ahora.")
		return false
	if not is_player_turn():
		combat_log.emit("Espera tu turno antes de elegir una defensa.")
		return false

	_light_defense_active = defense.is_light_defense
	_skip_next_enemy_attack = defense.prevents_next_enemy_attack
	_suppressed_enemy_turns = maxi(_suppressed_enemy_turns, defense.suppressed_enemy_turns)
	combat_log.emit("%s reduce el Acecho de Tintín en %s." % [
		defense.display_name,
		_format_number(defense.stalking_reduction),
	])
	_tintin.change_stalking(-defense.stalking_reduction)
	_emit_stats()

	if _in_encounter:
		_run_enemy_turn()
	return true


func whistle_back() -> bool:
	if _tintin.get_state() != TintinController.State.STALKING:
		combat_log.emit("No hay un silbido cercano al que responder.")
		return false
	combat_log.emit("Respondes con un silbido. El silbido cercano se aleja.")
	return _tintin.dismiss_from_stalking()


func _on_tintin_encounter_started(entry_point: StringName) -> void:
	_in_encounter = true
	_player_turn = true
	_charm = _config.initial_charm
	_suppressed_enemy_turns = 0
	_skip_next_enemy_attack = false
	_light_defense_active = false
	combat_log.emit("Tintín ataca desde %s. Elige una defensa." % _entry_point_label(entry_point))
	_emit_stats()
	encounter_started.emit(entry_point)


func _on_tintin_state_changed(previous_state: int, new_state: int) -> void:
	if previous_state == TintinController.State.ATTACKING and new_state == TintinController.State.RETREATED:
		_finish_encounter(true)


func _run_enemy_turn() -> void:
	if not _in_encounter or not _player_turn:
		return
	_player_turn = false

	if _suppressed_enemy_turns > 0:
		_suppressed_enemy_turns -= 1
		combat_log.emit("Las semillas de arroz inmovilizan a Tintín.")
		_finish_enemy_turn()
		return

	var action := _choose_enemy_action()
	match action:
		&"whistle":
			_charm = minf(_config.maximum_charm, _charm + _config.whistle_charm)
			combat_log.emit("Tintín silba. El Encanto sube.")
		&"reinforce":
			_tintin.change_stalking(_config.reinforce_stalking)
			combat_log.emit("Tintín refuerza su presencia.")
		&"attack":
			if _skip_next_enemy_attack:
				combat_log.emit("La guitarra distrae a Tintín; su ataque falla.")
			else:
				var charm_gain := _config.attack_charm
				if not _light_defense_active:
					charm_gain += _config.unprotected_attack_charm_bonus
				charm_gain = maxf(
					0.0,
					charm_gain - _steady_resolve_level * _config.steady_resolve_reduction_per_level
				)
				_charm = minf(_config.maximum_charm, _charm + charm_gain)
				combat_log.emit("Tintín ataca. El Encanto sube %s." % _format_number(charm_gain))

	if _skip_next_enemy_attack:
		_skip_next_enemy_attack = false
	_light_defense_active = false
	_emit_stats()

	if _charm >= _config.maximum_charm:
		_in_encounter = false
		_player_turn = false
		combat_log.emit("El Encanto te supera.")
		encounter_finished.emit(false)
		return

	if _in_encounter:
		_player_turn = true


func _finish_enemy_turn() -> void:
	_light_defense_active = false
	_emit_stats()
	if _in_encounter:
		_player_turn = true


func _choose_enemy_action() -> StringName:
	var total_weight := (
		_config.whistle_action_weight
		+ _config.reinforce_action_weight
		+ _config.attack_action_weight
	)
	var roll := _rng.randf_range(0.0, total_weight)
	if roll < _config.whistle_action_weight:
		return &"whistle"
	roll -= _config.whistle_action_weight
	if roll < _config.reinforce_action_weight:
		return &"reinforce"
	return &"attack"


func _find_defense(defense_id: StringName) -> TintinDefenseDefinition:
	for defense in _config.defense_definitions:
		if defense.defense_id == defense_id:
			return defense
	return null


func _finish_encounter(victory: bool) -> void:
	if not _in_encounter:
		return
	_in_encounter = false
	_player_turn = false
	_light_defense_active = false
	combat_log.emit("Tintín retrocede." if victory else "El enfrentamiento termina.")
	encounter_finished.emit(victory)


func _emit_stats() -> void:
	if _config == null or _tintin == null:
		return
	stats_changed.emit(
		_charm,
		_config.maximum_charm,
		_tintin.get_stalking(),
		_config.maximum_stalking
	)


func _format_number(value: float) -> String:
	if is_equal_approx(value, roundf(value)):
		return str(int(roundf(value)))
	return str(snappedf(value, 0.1))


func _entry_point_label(entry_point: StringName) -> String:
	match entry_point:
		&"second_window":
			return "la segunda ventana"
		&"first_window":
			return "la primera ventana"
		&"chimney":
			return "la chimenea"
		_:
			return str(entry_point)
