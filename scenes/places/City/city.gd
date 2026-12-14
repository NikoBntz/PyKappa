extends Node2D
class_name CityNightController

signal forcejeo_started

const FORCEJEO_TRIGGER_DISTANCE := 20.0
const NAV_GRID_CELL_SIZE := 16.0
const NAV_GRID_MARGIN := 160.0
const NAV_REPATH_INTERVAL := 0.7
const NAV_TARGET_REPATH_DISTANCE := 48.0
const NAV_WAYPOINT_REACHED_DISTANCE := 9.0


const TintinController = preload("res://scenes/characters/El_Tintin/tintin.gd")
const NIGHT_COLOR := Color("#1b2847")

@onready var house_exit_spawn: Marker2D = $HouseExitSpawn
@onready var night_tint: CanvasModulate = $NightTint
@onready var tintin: TintinController = $Tintin
@onready var church_entrance: Area2D = $Church

var _patrol_markers: Array[Node2D] = []
var _player: Node2D
var _night_active := false
var _forcejeo_active := false
var _church_ritual_active := false
var _tintin_repelled := false
var _navigation_grid: AStarGrid2D
var _navigation_region := Rect2i()
var _navigation_origin := Vector2.ZERO
var _navigation_path: Array[Vector2i] = []
var _navigation_path_index := 0
var _navigation_repath_timer := 0.0
var _navigation_last_target := Vector2(INF, INF)


func _ready() -> void:
	_patrol_markers = [
		$PatrolPoint1,
		$PatrolPoint2,
		$PatrolPoint3,
		$PatrolPoint4,
	]
	activate_day()


func set_church_access_enabled(enabled: bool) -> void:
	if church_entrance == null:
		return
	church_entrance.monitoring = enabled


func activate_day() -> void:
	_night_active = false
	_forcejeo_active = false
	_church_ritual_active = false
	_tintin_repelled = false
	set_church_access_enabled(false)
	_clear_navigation_path()
	if night_tint != null:
		night_tint.visible = false
	if tintin == null:
		return
	tintin.visible = false
	tintin.set_physics_process(false)
	tintin.set_city_collision_profile(null, false)
	tintin.stop_patrol()
	tintin.show_character(false)


func activate_night(player: Node2D) -> void:
	_player = player
	_forcejeo_active = false
	_church_ritual_active = false
	_tintin_repelled = false
	_clear_navigation_path()
	if night_tint != null:
		night_tint.color = NIGHT_COLOR
		night_tint.visible = true
	if tintin == null:
		return

	var patrol_points: Array[Vector2] = []
	for marker in _patrol_markers:
		patrol_points.append(marker.global_position)
	if patrol_points.is_empty():
		push_warning("City needs PatrolPoint1..PatrolPoint4 to activate Tintin.")
		return

	tintin.set_city_collision_profile(_player, true)
	tintin.visible = true
	tintin.set_physics_process(true)
	tintin.global_position = patrol_points[0]
	tintin.start_city_patrol(patrol_points, tintin.patrol_speed)
	# De noche Tintín siempre conoce la posición del jugador: no depende de
	# estar cerca de su zona de patrulla para iniciar la persecución.
	tintin.start_chase(player)
	_night_active = true


func get_house_exit_position() -> Vector2:
	return house_exit_spawn.global_position


func is_night_active() -> bool:
	return _night_active


func pause_for_church_ritual() -> void:
	if not _night_active or tintin == null:
		return
	_church_ritual_active = true
	_forcejeo_active = false
	_clear_navigation_path()
	tintin.set_city_collision_profile(_player, false)
	tintin.set_physics_process(false)


func resume_after_church_ritual() -> void:
	if not _night_active or tintin == null or _player == null:
		return
	_church_ritual_active = false
	tintin.set_city_collision_profile(_player, true)
	tintin.set_physics_process(true)
	tintin.start_chase(_player)


func repel_tintin() -> void:
	if not _night_active or tintin == null or _player == null:
		return
	_church_ritual_active = false
	_tintin_repelled = true
	_forcejeo_active = false
	_clear_navigation_path()
	var retreat_position := tintin.global_position
	for marker in _patrol_markers:
		if marker.global_position.distance_squared_to(_player.global_position) > retreat_position.distance_squared_to(_player.global_position):
			retreat_position = marker.global_position
	tintin.global_position = retreat_position
	tintin.stop_patrol()
	tintin.set_city_collision_profile(_player, false)
	tintin.set_physics_process(false)


func resume_tintin_chase() -> void:
	if not _night_active or tintin == null or _player == null:
		return
	_tintin_repelled = false
	_church_ritual_active = false
	_clear_navigation_path()
	tintin.visible = true
	tintin.set_city_collision_profile(_player, true)
	tintin.set_physics_process(true)
	tintin.start_chase(_player)


func _process(delta: float) -> void:
	if (
		not _night_active
		or tintin == null
		or _player == null
		or _forcejeo_active
		or _church_ritual_active
		or _tintin_repelled
	):
		return

	# Persecución permanente: Tintín detecta al jugador en cualquier punto del
	# mapa y no abandona la persecución por distancia.
	if tintin.get_state() != TintinController.State.CHASE:
		tintin.start_chase(_player)
		_clear_navigation_path()
		return

	_update_chase_navigation(delta)
	if (
		tintin.global_position.distance_to(_player.global_position) <= FORCEJEO_TRIGGER_DISTANCE
		and tintin.has_clear_path_to(_player)
	):
		_forcejeo_active = true
		tintin.set_physics_process(false)
		forcejeo_started.emit()


func _update_chase_navigation(delta: float) -> void:
	if tintin.has_clear_path_to(_player):
		_clear_navigation_path()
		return

	_navigation_repath_timer -= delta
	var target_moved := _navigation_last_target.distance_to(_player.global_position) >= NAV_TARGET_REPATH_DISTANCE
	if _navigation_grid == null or target_moved or _navigation_repath_timer <= 0.0:
		_rebuild_navigation_path()

	while _navigation_path_index < _navigation_path.size():
		var waypoint := _navigation_id_to_world(_navigation_path[_navigation_path_index])
		if tintin.global_position.distance_to(waypoint) > NAV_WAYPOINT_REACHED_DISTANCE:
			tintin.set_chase_navigation_waypoint(waypoint)
			return
		_navigation_path_index += 1
	tintin.clear_chase_navigation_waypoint()


func _rebuild_navigation_path() -> void:
	_navigation_path.clear()
	_navigation_path_index = 0
	_navigation_repath_timer = NAV_REPATH_INTERVAL
	_navigation_last_target = _player.global_position

	var start_position := tintin.global_position
	var target_position := _player.global_position
	var bounds_min := Vector2(
		minf(start_position.x, target_position.x) - NAV_GRID_MARGIN,
		minf(start_position.y, target_position.y) - NAV_GRID_MARGIN
	)
	var bounds_max := Vector2(
		maxf(start_position.x, target_position.x) + NAV_GRID_MARGIN,
		maxf(start_position.y, target_position.y) + NAV_GRID_MARGIN
	)
	_navigation_origin = Vector2(
		floorf(bounds_min.x / NAV_GRID_CELL_SIZE) * NAV_GRID_CELL_SIZE,
		floorf(bounds_min.y / NAV_GRID_CELL_SIZE) * NAV_GRID_CELL_SIZE
	)
	var grid_size := Vector2i(
		ceili((bounds_max.x - _navigation_origin.x) / NAV_GRID_CELL_SIZE) + 1,
		ceili((bounds_max.y - _navigation_origin.y) / NAV_GRID_CELL_SIZE) + 1
	)
	_navigation_region = Rect2i(Vector2i.ZERO, grid_size)
	_navigation_grid = AStarGrid2D.new()
	_navigation_grid.region = _navigation_region
	_navigation_grid.cell_size = Vector2.ONE * NAV_GRID_CELL_SIZE
	_navigation_grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_navigation_grid.update()

	var collision_shape := tintin.get_node_or_null("CollisionShape2D") as CollisionShape2D
	if collision_shape == null or collision_shape.shape == null:
		return

	var excluded: Array[RID] = [tintin.get_rid()]
	var player_collision := _player as CollisionObject2D
	if player_collision != null:
		excluded.append(player_collision.get_rid())
	var shape_query := PhysicsShapeQueryParameters2D.new()
	shape_query.shape = collision_shape.shape
	shape_query.collision_mask = tintin.collision_mask
	shape_query.collide_with_bodies = true
	shape_query.collide_with_areas = false
	shape_query.exclude = excluded
	var shape_transform := collision_shape.global_transform
	var shape_offset := collision_shape.global_position - tintin.global_position
	var space_state := get_world_2d().direct_space_state

	for y in grid_size.y:
		for x in grid_size.x:
			var id := Vector2i(x, y)
			var cell_center := _navigation_origin + Vector2(id) * NAV_GRID_CELL_SIZE + Vector2.ONE * (NAV_GRID_CELL_SIZE * 0.5)
			shape_transform.origin = cell_center + shape_offset
			shape_query.transform = shape_transform
			if not space_state.intersect_shape(shape_query, 1).is_empty():
				_navigation_grid.set_point_solid(id, true)

	var start_id := _nearest_walkable_cell(_navigation_world_to_id(start_position))
	var target_id := _nearest_walkable_cell(_navigation_world_to_id(target_position))
	if start_id.x < 0 or target_id.x < 0:
		return
	_navigation_path = _navigation_grid.get_id_path(start_id, target_id)
	if _navigation_path.size() > 1:
		_navigation_path_index = 1


func _nearest_walkable_cell(origin_id: Vector2i) -> Vector2i:
	for radius in 6:
		for y in range(-radius, radius + 1):
			for x in range(-radius, radius + 1):
				if maxi(absi(x), absi(y)) != radius:
					continue
				var candidate := origin_id + Vector2i(x, y)
				if not _navigation_region.has_point(candidate):
					continue
				if not _navigation_grid.is_point_solid(candidate):
					return candidate
	return Vector2i(-1, -1)


func _navigation_world_to_id(position: Vector2) -> Vector2i:
	return Vector2i(
		floori((position.x - _navigation_origin.x) / NAV_GRID_CELL_SIZE),
		floori((position.y - _navigation_origin.y) / NAV_GRID_CELL_SIZE)
	)


func _navigation_id_to_world(id: Vector2i) -> Vector2:
	return _navigation_origin + Vector2(id) * NAV_GRID_CELL_SIZE + Vector2.ONE * (NAV_GRID_CELL_SIZE * 0.5)


func _clear_navigation_path() -> void:
	_navigation_grid = null
	_navigation_path.clear()
	_navigation_path_index = 0
	_navigation_repath_timer = 0.0
	_navigation_last_target = Vector2(INF, INF)
	if tintin != null:
		tintin.clear_chase_navigation_waypoint()


func resolve_forcejeo(escaped: bool) -> void:
	_clear_navigation_path()
	if not _forcejeo_active:
		return
	if not escaped or not _night_active or tintin == null or _player == null:
		return

	# La oportunidad ganada aleja a Tintín; después reanuda la persecución.
	var retreat_position := tintin.global_position
	for marker in _patrol_markers:
		if marker.global_position.distance_squared_to(_player.global_position) > retreat_position.distance_squared_to(_player.global_position):
			retreat_position = marker.global_position
	tintin.global_position = retreat_position
	_forcejeo_active = false
	tintin.start_chase(_player)
	tintin.set_physics_process(true)
