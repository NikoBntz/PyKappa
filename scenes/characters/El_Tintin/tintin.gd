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
signal stalking_changed(current: float, maximum: float)
signal encounter_started(entry_point: StringName)

var _config: TintinGameplayConfig
var _rng: RandomNumberGenerator
var _state: State = State.HIDDEN
var _entry_point: StringName = &""
var _stalking: float = 0.0
var _timer_generation: int = 0

@onready var _visual := get_node_or_null("AnimatedSprite2D") as AnimatedSprite2D
@onready var _collision_shape := get_node_or_null("CollisionShape2D") as CollisionShape2D


func _ready() -> void:
	if _visual != null:
		_visual.hide()
	if _collision_shape != null:
		_collision_shape.disabled = true


func configure(gameplay_config: TintinGameplayConfig, run_rng: RandomNumberGenerator) -> void:
	_config = gameplay_config
	_rng = run_rng
	_stalking = _config.initial_stalking


func reset_for_new_run(gameplay_config: TintinGameplayConfig, run_rng: RandomNumberGenerator) -> void:
	_timer_generation += 1
	_config = gameplay_config
	_rng = run_rng
	_entry_point = &""
	_stalking = _config.initial_stalking
	_state = State.HIDDEN
	entry_point_changed.emit(_entry_point)
	stalking_changed.emit(_stalking, _config.maximum_stalking)
	whistle_cue_changed.emit(WhistleCue.DISTANT)


func get_state() -> State:
	return _state


func get_entry_point() -> StringName:
	return _entry_point


func get_stalking() -> float:
	return _stalking


func get_whistle_cue() -> WhistleCue:
	match _state:
		State.HIDDEN:
			return WhistleCue.DISTANT
		State.STALKING:
			return WhistleCue.CLOSE
		_:
			return WhistleCue.SILENT


func start_stalking(entry_point: StringName, attack_immediately: bool = false) -> bool:
	if _state != State.HIDDEN:
		push_warning("Tintin can only start stalking from HIDDEN.")
		return false
	if str(entry_point).is_empty():
		push_warning("Tintin needs an entry-point identifier to start stalking.")
		return false
	if _config == null or _rng == null:
		push_error("Tintin must be configured before a wave starts.")
		return false

	_entry_point = entry_point
	_stalking = _config.initial_stalking
	_transition_to(State.STALKING)
	entry_point_changed.emit(_entry_point)
	stalking_changed.emit(_stalking, _config.maximum_stalking)

	if attack_immediately:
		_transition_to(State.ATTACKING)
	else:
		_wait_for_stalking_timeout(_timer_generation)
	return true


func apply_stalking_defense(reduction: float) -> bool:
	if _state != State.STALKING:
		push_warning("Stalking defense can only be used while Tintin is STALKING.")
		return false
	if not is_finite(reduction) or reduction <= 0.0:
		push_warning("Stalking defense reduction must be a finite, positive value.")
		return false
	return change_stalking(-reduction)


func change_stalking(amount: float) -> bool:
	if _state != State.STALKING and _state != State.ATTACKING:
		push_warning("Tintin's Stalking can only change while he is STALKING or ATTACKING.")
		return false
	if not is_finite(amount) or is_zero_approx(amount):
		push_warning("Tintin's Stalking change must be a finite, non-zero value.")
		return false

	_stalking = clampf(_stalking + amount, 0.0, _config.maximum_stalking)
	stalking_changed.emit(_stalking, _config.maximum_stalking)
	if is_zero_approx(_stalking):
		if _state == State.STALKING:
			_transition_to(State.HIDDEN)
		else:
			_transition_to(State.RETREATED)
			_wait_for_retreat_timeout(_timer_generation)
	return true


func dismiss_from_stalking() -> bool:
	if _state != State.STALKING:
		push_warning("Tintin can only be dismissed without combat while STALKING.")
		return false
	_transition_to(State.HIDDEN)
	return true


func resolve_encounter() -> bool:
	if _state != State.ATTACKING:
		push_warning("Tintin's encounter can only be resolved while he is ATTACKING.")
		return false
	return change_stalking(-_stalking)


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
	var delay_min := minf(_config.stalking_delay_min_seconds, _config.stalking_delay_max_seconds)
	var delay_max := maxf(_config.stalking_delay_min_seconds, _config.stalking_delay_max_seconds)
	await get_tree().create_timer(_rng.randf_range(delay_min, delay_max)).timeout

	if generation != _timer_generation or _state != State.STALKING:
		return
	_transition_to(State.ATTACKING)


func _wait_for_retreat_timeout(generation: int) -> void:
	await get_tree().create_timer(_config.retreat_duration_seconds).timeout

	if generation != _timer_generation or _state != State.RETREATED:
		return
	_transition_to(State.HIDDEN)
