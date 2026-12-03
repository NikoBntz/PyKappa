extends Node2D

enum State {
	HIDDEN,
	STALKING,
	ATTACKING,
	RETREATED,
}

enum WhistleCue {
	SILENT,
	DISTANT,
	CLOSE,
}

signal state_changed(previous_state: State, new_state: State)
signal whistle_cue_changed(cue: WhistleCue)
signal entry_point_changed(entry_point: StringName)
signal defense_meter_changed(current: float, maximum: float)
signal encounter_started(entry_point: StringName)

@export_range(0.1, 120.0, 0.1) var stalking_delay_min: float = 5.0
@export_range(0.1, 120.0, 0.1) var stalking_delay_max: float = 12.0
@export_range(1.0, 1000.0, 1.0) var defense_meter_max: float = 100.0
@export_range(0.1, 60.0, 0.1) var retreat_duration: float = 3.0

var _state: State = State.HIDDEN
var _entry_point: StringName = &""
var _defense_meter: float = 100.0
var _timer_generation: int = 0


func _ready() -> void:
	_defense_meter = defense_meter_max


func get_state() -> State:
	return _state


func get_entry_point() -> StringName:
	return _entry_point


func get_defense_meter() -> float:
	return _defense_meter


func get_whistle_cue() -> WhistleCue:
	match _state:
		State.HIDDEN:
			return WhistleCue.DISTANT
		State.STALKING:
			return WhistleCue.CLOSE
		_:
			return WhistleCue.SILENT


func start_stalking(entry_point: StringName) -> bool:
	if _state != State.HIDDEN:
		push_warning("Tintin can only start stalking from HIDDEN.")
		return false
	if str(entry_point).is_empty():
		push_warning("Tintin needs an entry-point identifier to start stalking.")
		return false

	_entry_point = entry_point
	_defense_meter = defense_meter_max
	_transition_to(State.STALKING)
	entry_point_changed.emit(_entry_point)
	defense_meter_changed.emit(_defense_meter, defense_meter_max)
	_wait_for_stalking_timeout(_timer_generation)
	return true


func apply_stalking_defense(reduction: float) -> bool:
	if _state != State.STALKING:
		push_warning("Stalking defense can only be applied while Tintin is STALKING.")
		return false
	if not is_finite(reduction) or reduction <= 0.0:
		push_warning("Stalking defense reduction must be greater than zero.")
		return false

	_defense_meter = maxf(0.0, _defense_meter - reduction)
	defense_meter_changed.emit(_defense_meter, defense_meter_max)
	if is_zero_approx(_defense_meter):
		_transition_to(State.HIDDEN)
	return true


func resolve_encounter() -> bool:
	if _state != State.ATTACKING:
		push_warning("Tintin's encounter can only be resolved while he is ATTACKING.")
		return false

	_transition_to(State.RETREATED)
	_wait_for_retreat_timeout(_timer_generation)
	return true


func _transition_to(next_state: State) -> bool:
	if not _is_transition_allowed(next_state):
		push_warning("Invalid Tintin state transition: %s -> %s." % [
			State.keys()[_state],
			State.keys()[next_state],
		])
		return false

	var previous_state := _state
	_state = next_state
	_timer_generation += 1

	if next_state == State.HIDDEN:
		_entry_point = &""
		entry_point_changed.emit(_entry_point)

	state_changed.emit(previous_state, _state)
	whistle_cue_changed.emit(get_whistle_cue())

	if next_state == State.ATTACKING:
		encounter_started.emit(_entry_point)
	return true


func _is_transition_allowed(next_state: State) -> bool:
	match _state:
		State.HIDDEN:
			return next_state == State.STALKING
		State.STALKING:
			return next_state == State.HIDDEN or next_state == State.ATTACKING
		State.ATTACKING:
			return next_state == State.RETREATED
		State.RETREATED:
			return next_state == State.HIDDEN
	return false


func _wait_for_stalking_timeout(generation: int) -> void:
	var delay_min := maxf(0.1, minf(stalking_delay_min, stalking_delay_max))
	var delay_max := maxf(delay_min, maxf(stalking_delay_min, stalking_delay_max))
	var delay := randf_range(delay_min, delay_max)
	await get_tree().create_timer(delay).timeout

	if generation != _timer_generation or _state != State.STALKING:
		return
	_transition_to(State.ATTACKING)


func _wait_for_retreat_timeout(generation: int) -> void:
	await get_tree().create_timer(maxf(0.1, retreat_duration)).timeout

	if generation != _timer_generation or _state != State.RETREATED:
		return
	_transition_to(State.HIDDEN)
