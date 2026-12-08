extends Node2D
class_name CityNightController

## Controla el aspecto nocturno de la ciudad y la persecución de Tintín.
## Durante el día la ciudad se ve normal y Tintín permanece oculto e inactivo.

const TintinController = preload("res://scenes/characters/El_Tintin/tintin.gd")
const NIGHT_COLOR := Color("#1b2847")

@onready var house_exit_spawn: Marker2D = $HouseExitSpawn
@onready var night_tint: CanvasModulate = $NightTint
@onready var tintin: TintinController = $Tintin

var _patrol_markers: Array[Node2D] = []
var _player: Node2D
var _night_active := false


func _ready() -> void:
	_patrol_markers = [
		$PatrolPoint1,
		$PatrolPoint2,
		$PatrolPoint3,
		$PatrolPoint4,
	]
	activate_day()


func activate_day() -> void:
	_night_active = false
	if night_tint != null:
		night_tint.visible = false
	if tintin == null:
		return
	tintin.visible = false
	tintin.set_physics_process(false)
	tintin.stop_patrol()
	tintin.show_character(false)


func activate_night(player: Node2D) -> void:
	_player = player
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

	tintin.visible = true
	tintin.set_physics_process(true)
	tintin.global_position = patrol_points[0]
	tintin.start_city_patrol(patrol_points, tintin.patrol_speed)
	_night_active = true


func get_house_exit_position() -> Vector2:
	return house_exit_spawn.global_position


func is_night_active() -> bool:
	return _night_active


func _process(_delta: float) -> void:
	if not _night_active or tintin == null or _player == null:
		return

	if tintin.get_state() == TintinController.State.PATROL and tintin.can_detect(_player):
		tintin.start_chase(_player)
	elif tintin.get_state() == TintinController.State.CHASE and not tintin.is_target_in_chase_range(_player):
		tintin.resume_city_patrol()
