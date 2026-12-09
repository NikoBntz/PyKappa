extends Node2D

const HOUSE_SCENE := "res://scenes/Game/Game_House/game_house.tscn"
const INVENTORY_PANEL_SCENE := preload("res://scenes/Game/Inventory/inventory_panel.tscn")
const DEFAULT_GAMEPLAY_CONFIG: TintinGameplayConfig = preload("res://resources/gameplay/gameplay_config.tres")
## Al volver de la casa el jugador aparece junto a la puerta; este margen evita
## que el área de la puerta lo devuelva a la casa en el mismo instante.
const DOOR_ARM_DELAY := 0.4

@onready var entrance: Area2D = $City/MainHouse_door
@onready var main_character: CharacterBody2D = $Main_Character
@onready var city: CityNightController = $City

var _inventory_panel: Node
var transition_started := false
var _game_state = null
var _door_enabled := false


func _ready() -> void:
	_game_state = get_node_or_null("/root/GameState")
	entrance.body_entered.connect(_on_entrance_body_entered)
	_inventory_panel = INVENTORY_PANEL_SCENE.instantiate()
	add_child(_inventory_panel)
	_inventory_panel.configure(DEFAULT_GAMEPLAY_CONFIG)
	_apply_night_state()
	_arm_door.call_deferred()


func _arm_door() -> void:
	await get_tree().create_timer(DOOR_ARM_DELAY).timeout
	_door_enabled = true


func _is_night() -> bool:
	return bool(_game_state.is_night) if _game_state != null else false


func _set_spawn_at_house_exit(value: bool) -> void:
	if _game_state != null:
		_game_state.spawn_at_house_exit = value


func _apply_night_state() -> void:
	if not _is_night():
		_set_spawn_at_house_exit(false)
		city.activate_day()
		return

	if bool(_game_state.spawn_at_house_exit):
		main_character.global_position = city.get_house_exit_position()
		_set_spawn_at_house_exit(false)
	city.activate_night(main_character)


func _on_entrance_body_entered(body: Node2D) -> void:
	if body != main_character or transition_started or not _door_enabled:
		return

	transition_started = true
	call_deferred("_change_to_house")


func _change_to_house() -> void:
	var error := get_tree().change_scene_to_file(HOUSE_SCENE)
	if error != OK:
		transition_started = false
		push_error("Could not change to the house scene: %s" % error)
