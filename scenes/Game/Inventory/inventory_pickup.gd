extends Area2D
class_name TintinInventoryPickup

const PICKUP_ICON_SIZE := 16.0

@export var item_definition: TintinMinigameItemDefinition
@export var pickup_id: StringName = &""
@export_range(0.0, 600.0, 0.5) var respawn_seconds: float = 0.0

@onready var _label: Label = $Label
@onready var _marker: Polygon2D = $Marker
@onready var _icon: Sprite2D = $Icon

var _game_state: Node
var _available := true


func _ready() -> void:
	_game_state = get_node_or_null("/root/GameState")
	_connect_respawn_signal()
	if pickup_id.is_empty():
		push_error("Inventory pickup needs a stable pickup ID.")
	if item_definition == null:
		push_error("Inventory pickup needs an item definition.")
		_sync_from_state()
		return
	_label.text = item_definition.display_name.left(2).to_upper()
	_label.tooltip_text = item_definition.display_name
	_apply_world_icon()
	_sync_from_state()


func _apply_world_icon() -> void:
	var icon_texture := item_definition.get_icon_texture()
	if icon_texture == null:
		return
	_icon.texture = icon_texture
	_icon.visible = true
	_marker.visible = false
	_label.visible = false
	var texture_size := icon_texture.get_size()
	var longest_side := maxf(texture_size.x, texture_size.y)
	if longest_side > 0.0:
		var factor := PICKUP_ICON_SIZE / longest_side
		_icon.scale = Vector2(factor, factor)


func is_available() -> bool:
	return _available


func set_available(available: bool) -> void:
	_available = available
	visible = available
	var shape := get_node_or_null("CollisionShape2D") as CollisionShape2D
	if shape != null:
		shape.set_deferred("disabled", not available)
	set_deferred("monitoring", available)
	set_deferred("monitorable", available)


func _connect_respawn_signal() -> void:
	if _game_state == null or not _game_state.has_signal("pickup_respawned"):
		return
	if not _game_state.is_connected("pickup_respawned", _on_pickup_respawned):
		_game_state.connect("pickup_respawned", _on_pickup_respawned)


func _sync_from_state() -> void:
	if _game_state == null:
		return
	set_available(not _game_state.has_collected_pickup(pickup_id))


func _on_pickup_respawned(respawned_id: StringName) -> void:
	if respawned_id == pickup_id:
		set_available(true)
