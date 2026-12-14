extends SceneTree

const CHURCH_RITUAL_SCENE := preload("res://scenes/Game/Church - Minigame/ChurchRitual.tscn")

var _failures := 0
var _game_data: Node


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_game_data = root.get_node_or_null("GameData")
	_check(_game_data != null, "GameData autoload should be available.")
	if _game_data == null:
		quit(1)
		return

	_game_data.set("has_cross", false)
	var ritual = CHURCH_RITUAL_SCENE.instantiate()
	ritual.auto_start = false
	root.add_child(ritual)
	await process_frame

	ritual.start_ritual()
	ritual.sequence = [0, 1, 2, 3, 4]
	ritual._showing_hint = false
	for candle_index in ritual.sequence:
		ritual._on_candle_pressed(candle_index)

	_check(
		not bool(_game_data.get("has_cross")),
		"Winning the church ritual should not award a cross."
	)
	_check(
		ritual._result_body.text == "Has completado el ritual. Tintín se aleja por un rato.",
		"The church victory should explain that Tintin is only repelled temporarily."
	)

	ritual.queue_free()
	await process_frame
	if _failures == 0:
		print("Church ritual tests passed.")
		quit(0)
	else:
		quit(1)


func _check(condition: bool, message: String) -> void:
	if condition:
		return
	_failures += 1
	push_error(message)
