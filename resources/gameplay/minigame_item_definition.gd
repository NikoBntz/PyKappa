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
@export var icon: Texture2D = null
@export var icon_region: Rect2 = Rect2()


func is_available_in(minigame_target: Target) -> bool:
	return target == minigame_target or target == Target.BOTH


func get_icon_texture() -> Texture2D:
	if icon == null:
		return null
	if icon_region.size.x <= 0.0 or icon_region.size.y <= 0.0:
		return icon
	var atlas := AtlasTexture.new()
	atlas.atlas = icon
	atlas.region = icon_region
	return atlas


func get_target_label() -> String:
	match target:
		Target.RHYTHM:
			return "Ritmo"
		Target.DODGE:
			return "Esquiva"
		_:
			return "Ritmo y esquiva"


func get_effect_description() -> String:
	match effect:
		Effect.TIMING_GRACE:
			return "Amplía la ventana de acierto de la nota activa en +%s s." % _format_magnitude()
		Effect.SINGLE_HIT_SHIELD:
			return "Bloquea el siguiente golpe recibido."
		Effect.HEALTH_RESTORE:
			return "Recupera %s de vida." % _format_magnitude()
		Effect.CLEAR_TRAPS:
			return _clear_traps_description()
		Effect.ENEMY_DAMAGE:
			return "Daña a Tintín con %s de daño." % _format_magnitude()
		_:
			return ""


func _clear_traps_description() -> String:
	var amount := maxi(1, roundi(magnitude))
	if amount >= 10:
		return "Elimina todas las trampas y proyectiles en pantalla."
	match target:
		Target.RHYTHM:
			if amount == 1:
				return "Elimina una nota trampa."
			return "Elimina hasta %d notas trampa." % amount
		Target.DODGE:
			if amount == 1:
				return "Elimina el proyectil más cercano."
			return "Elimina hasta %d proyectiles cercanos." % amount
		_:
			if amount == 1:
				return "Elimina una trampa o proyectil."
			return "Elimina hasta %d trampas o proyectiles." % amount


func _format_magnitude() -> String:
	if is_equal_approx(magnitude, roundf(magnitude)):
		return str(roundi(magnitude))
	return "%.1f" % magnitude
