extends Resource
class_name TintinMinigameItemDefinition

enum Target {
	RHYTHM,
	DODGE,
	BOTH,
}

enum Effect {
	TIMING_GRACE,
	SINGLE_HIT_SHIELD,
	HEALTH_RESTORE,
	CLEAR_TRAPS,
	ENEMY_DAMAGE,
}

@export var item_id: StringName = &""
@export var display_name: String = ""
@export var target: Target = Target.BOTH
@export var effect: Effect = Effect.HEALTH_RESTORE
@export_range(0.0, 100.0, 0.1) var magnitude: float = 0.0


func is_available_in(minigame_target: Target) -> bool:
	return target == minigame_target or target == Target.BOTH
