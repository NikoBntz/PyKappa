extends CharacterBody2D

enum State {
	HIDDEN,
	STALKING,
	ATTACKING,
	RETREATED,
	PATROL,
	CHASE,
}

signal state_changed(previous_state: State, new_state: State)
signal entry_point_changed(entry_point: StringName)
signal stalking_changed(current: float, maximum: float)
signal encounter_started(entry_point: StringName)
signal arrived_at_target

## Velocidad de patrulla en la ciudad (la casa usa su propia configuración).
@export var patrol_speed: float = 50.0
## Menor que la velocidad del jugador (75) para que la huida sea posible.
@export var chase_speed: float = 65.0
## Distancia a la que Tintín detecta al jugador y pasa de PATROL a CHASE.
@export var detection_radius: float = 120.0
## Si el jugador se aleja más de esta distancia, Tintín vuelve a patrullar.
@export var chase_leash_radius: float = 260.0
@export var visible_to_player: bool = true:
	set(value):
		visible_to_player = value
		if _visual != null:
			_visual.visible = value

var _config: TintinGameplayConfig
var _rng: RandomNumberGenerator
var _state: State = State.HIDDEN
var _entry_point: StringName = &""
var _stalking: float = 0.0
var _timer_generation: int = 0

var _patrol_points: Array[Vector2] = []
var _patrol_index := 0
var _patrol_active := false
var _move_target := Vector2.ZERO
var _has_move_target := false
var _facing := "front"
var _chase_target: Node2D

@onready var _visual := get_node_or_null("AnimatedSprite2D") as AnimatedSprite2D
@onready var _collision_shape := get_node_or_null("CollisionShape2D") as CollisionShape2D


func _ready() -> void:
	if _collision_shape != null:
		_collision_shape.disabled = true
	show_character(true)
	_play_idle()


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
	_patrol_active = false
	_has_move_target = false
	_chase_target = null
	_patrol_points.clear()
	entry_point_changed.emit(_entry_point)
	stalking_changed.emit(_stalking, _config.maximum_stalking)
	show_character(true)
	_play_idle()


func setup_patrol(points: Array[Vector2], speed: float = -1.0) -> void:
	_patrol_points = points.duplicate()
	_patrol_index = 0
	if speed > 0.0:
		patrol_speed = speed


func start_patrol() -> void:
	if _patrol_points.is_empty():
		push_warning("Tintin needs at least one patrol point before patrolling.")
		return
	_patrol_active = true
	_has_move_target = false
	_state = State.HIDDEN
	show_character(true)
	_play_idle()


func stop_patrol() -> void:
	_patrol_active = false
	_has_move_target = false
	_play_idle()


## Inicia el patrullaje nocturno de la ciudad. A diferencia del patrullaje de
## la casa, este sí usa el estado PATROL para poder pasar a CHASE.
func start_city_patrol(points: Array[Vector2], speed: float = -1.0) -> void:
	if points.is_empty():
		push_warning("Tintin needs at least one patrol point before patrolling.")
		return
	_patrol_points = points.duplicate()
	_patrol_index = 0
	if speed > 0.0:
		patrol_speed = speed
	_patrol_active = true
	_has_move_target = false
	_chase_target = null
	if _state != State.PATROL:
		_transition_to(State.PATROL)
	show_character(true)
	_play_idle()


func start_chase(target: Node2D) -> bool:
	if target == null or not is_instance_valid(target):
		push_warning("Tintin needs a valid target to start chasing.")
		return false
	_chase_target = target
	_patrol_active = false
	_has_move_target = false
	if _state != State.CHASE:
		_transition_to(State.CHASE)
	show_character(true)
	return true


func resume_city_patrol() -> void:
	_chase_target = null
	_has_move_target = false
	_patrol_active = not _patrol_points.is_empty()
	if _state == State.CHASE:
		_transition_to(State.PATROL)
	_play_idle()


func can_detect(target: Node2D) -> bool:
	if target == null or not is_instance_valid(target):
		return false
	return global_position.distance_to(target.global_position) <= detection_radius


func is_target_in_chase_range(target: Node2D) -> bool:
	if target == null or not is_instance_valid(target):
		return false
	return global_position.distance_to(target.global_position) <= chase_leash_radius


func is_chasing() -> bool:
	return _state == State.CHASE


func get_chase_target() -> Node2D:
	return _chase_target


func walk_to(target: Vector2) -> void:
	_patrol_active = false
	_move_target = target
	_has_move_target = true
	show_character(true)


func is_patrolling() -> bool:
	return _patrol_active


func is_moving() -> bool:
	return _has_move_target


func show_character(is_visible: bool) -> void:
	if _visual != null:
		_visual.visible = is_visible and visible_to_player


func look_toward(target: Vector2) -> void:
	var direction := global_position.direction_to(target)
	if direction.is_zero_approx():
		return
	if absf(direction.x) > absf(direction.y):
		_facing = "right" if direction.x > 0.0 else "left"
	else:
		_facing = "front" if direction.y > 0.0 else "back"
	_play_idle()


func get_state() -> State:
	return _state


func get_entry_point() -> StringName:
	return _entry_point


func get_stalking() -> float:
	return _stalking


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

	stop_patrol()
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


func _physics_process(delta: float) -> void:
	if _state == State.CHASE:
		if _chase_target == null or not is_instance_valid(_chase_target):
			resume_city_patrol()
			return
		_advance_toward(_chase_target.global_position, delta, chase_speed)
		return

	if _has_move_target:
		_advance_toward(_move_target, delta)
		if global_position.distance_to(_move_target) <= 0.5:
			global_position = _move_target
			_has_move_target = false
			_play_idle()
			arrived_at_target.emit()
		return

	if not _patrol_active or _patrol_points.is_empty():
		return

	var patrol_target := _patrol_points[_patrol_index]
	_advance_toward(patrol_target, delta)
	if global_position.distance_to(patrol_target) <= 0.5:
		global_position = patrol_target
		_patrol_index = (_patrol_index + 1) % _patrol_points.size()


func _advance_toward(target: Vector2, delta: float, speed: float = -1.0) -> void:
	var direction := global_position.direction_to(target)
	if direction.is_zero_approx():
		return
	var movement_speed := patrol_speed if speed <= 0.0 else speed
	global_position = global_position.move_toward(target, movement_speed * delta)
	_update_walk_animation(direction)


func _update_walk_animation(direction: Vector2) -> void:
	if absf(direction.x) > absf(direction.y):
		_facing = "right" if direction.x > 0.0 else "left"
	else:
		_facing = "front" if direction.y > 0.0 else "back"
	_play_animation("walk_%s" % _facing)


func _play_idle() -> void:
	_play_animation("idle_%s" % _facing)


func _play_animation(animation_name: String) -> void:
	if _visual == null:
		return
	if _visual.animation != animation_name:
		_visual.play(animation_name)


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

	if next_state == State.ATTACKING:
		encounter_started.emit(_entry_point)
	return true


func _is_transition_allowed(next_state: State) -> bool:
	match _state:
		State.HIDDEN:
			return next_state == State.STALKING or next_state == State.PATROL
		State.STALKING:
			return next_state == State.HIDDEN or next_state == State.ATTACKING
		State.ATTACKING:
			return next_state == State.RETREATED
		State.RETREATED:
			return next_state == State.HIDDEN
		State.PATROL:
			return next_state == State.CHASE or next_state == State.HIDDEN
		State.CHASE:
			return next_state == State.PATROL or next_state == State.HIDDEN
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
