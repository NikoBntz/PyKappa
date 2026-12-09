extends Area2D
class_name TintinDefensePickup

@export var defense_definition: TintinDefenseDefinition
@export var pickup_id: StringName = &""

@onready var _label: Label = $Label


func _ready() -> void:
	add_to_group("defense_pickups")
	if defense_definition == null:
		push_error("Defense pickup needs a defense definition.")
		return
	if pickup_id.is_empty():
		push_error("Defense pickup needs a stable pickup ID.")
	_label.text = _pickup_label(defense_definition.display_name)
	_label.tooltip_text = defense_definition.display_name


func _pickup_label(display_name: String) -> String:
	var initials := ""
	for word in display_name.strip_edges().split(" ", false):
		initials += word.left(1).to_upper()
	return initials.left(2) if not initials.is_empty() else "?"
