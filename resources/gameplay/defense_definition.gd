extends Resource
class_name TintinDefenseDefinition

@export var defense_id: StringName = &""
@export var display_name: String = ""
@export_range(0.0, 100.0, 1.0) var stalking_reduction: float = 0.0
@export_range(0, 3, 1) var unlock_after_repels: int = 0
@export var requires_open_window: bool = false
@export var is_light_defense: bool = false
@export var prevents_next_enemy_attack: bool = false
@export_range(0, 10, 1) var suppressed_enemy_turns: int = 0
@export var dismisses_stalking_without_combat: bool = false
