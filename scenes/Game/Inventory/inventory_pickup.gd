extends Area2D
class_name TintinInventoryPickup

@export var item_definition: TintinMinigameItemDefinition
@export var pickup_id: StringName = &""

@onready var _label: Label = $Label


func _ready() -> void:
	if item_definition == null:
		push_error("Inventory pickup needs an item definition.")
		return
	if pickup_id.is_empty():
		push_error("Inventory pickup needs a stable pickup ID.")
	_label.text = item_definition.display_name.left(2).to_upper()
	_label.tooltip_text = item_definition.display_name
