extends Area2D
class_name TintinInventoryPickup

const PICKUP_ICON_SIZE := 16.0

@export var item_definition: TintinMinigameItemDefinition
@export var pickup_id: StringName = &""

@onready var _label: Label = $Label
@onready var _marker: Polygon2D = $Marker
@onready var _icon: Sprite2D = $Icon


func _ready() -> void:
	if item_definition == null:
		push_error("Inventory pickup needs an item definition.")
		return
	if pickup_id.is_empty():
		push_error("Inventory pickup needs a stable pickup ID.")
	_label.text = item_definition.display_name.left(2).to_upper()
	_label.tooltip_text = item_definition.display_name
	_apply_world_icon()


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
