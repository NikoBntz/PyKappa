extends Area2D
class_name TintinDefensePickup

@export var defense_definition: TintinDefenseDefinition
@export var pickup_id: StringName = &""
@export_range(0.0, 600.0, 0.5) var respawn_seconds: float = 0.0

@onready var _label: Label = $Label

var _game_state: Node
var _available := true


func _ready() -> void:
	add_to_group("defense_pickups")
	_game_state = get_node_or_null("/root/GameState")
	_connect_respawn_signal()
	if pickup_id.is_empty():
		push_error("Defense pickup needs a stable pickup ID.")
	if defense_definition == null:
		push_error("Defense pickup needs a defense definition.")
		_sync_from_state()
		return
	_label.text = _pickup_label(defense_definition.display_name)
	_label.tooltip_text = defense_definition.display_name
	_sync_from_state()


func _pickup_label(display_name: String) -> String:
	var initials := ""
	for word in display_name.strip_edges().split(" ", false):
		initials += word.left(1).to_upper()
	return initials.left(2) if not initials.is_empty() else "?"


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
