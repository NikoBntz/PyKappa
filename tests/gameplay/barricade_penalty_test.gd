extends SceneTree

const BARRICADE_SCENE := preload("res://scenes/Game/Window-Barricade-Minigame/WindowBarricade.tscn")
const DEFAULT_CONFIG: TintinGameplayConfig = preload("res://resources/gameplay/gameplay_config.tres")

var _failures := 0
var _barricade: TintinFirstWindowBarricadeMinigame
var _finished_events: Array[bool] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_barricade = BARRICADE_SCENE.instantiate() as TintinFirstWindowBarricadeMinigame
	_barricade.barricade_finished.connect(_on_barricade_finished)
	root.add_child(_barricade)
	await process_frame

	var config := DEFAULT_CONFIG.duplicate(true) as TintinGameplayConfig
	config.barricade_miss_penalty_seconds = 2.25
	_barricade.start_barricade(&"first_window", 1, config)
	_set_sequence([0, 1, 2, 3])
	_check(
		is_equal_approx(_barricade._miss_penalty_seconds, 2.25),
		"The barricade should read its miss penalty from the gameplay config."
	)

	var time_before := _barricade._time_left
	_barricade._input_index = 1
	_barricade._register_direction(2)
	_check(
		is_equal_approx(_barricade._time_left, time_before - 2.25),
		"A wrong arrow should subtract the configured penalty from the timer."
	)
	_check(
		_barricade._input_index == 0,
		"A wrong arrow should still reset the current plank sequence."
	)
	_check(_barricade.is_running(), "A non-fatal miss should keep the minigame running.")

	time_before = _barricade._time_left
	_barricade._register_direction(0)
	_check(
		is_equal_approx(_barricade._time_left, time_before),
		"A correct arrow should not penalize the timer."
	)

	time_before = _barricade._time_left
	var non_arrow := InputEventKey.new()
	non_arrow.physical_keycode = KEY_A
	non_arrow.pressed = true
	_barricade._unhandled_input(non_arrow)
	_check(
		is_equal_approx(_barricade._time_left, time_before),
		"Non-arrow keys should not drain the barricade timer."
	)

	_barricade._input_index = 0
	_barricade._time_left = 1.0
	_finished_events.clear()
	_barricade._register_direction(3)
	_check(
		not _barricade.is_running(),
		"A miss that empties the timer should finish the minigame."
	)
	_check(
		_finished_events.size() == 1 and _finished_events[0] == false,
		"Emptying the timer on a miss should report a barricade loss."
	)

	_barricade.start_barricade(&"first_window", 1)
	_check(
		is_equal_approx(
			_barricade._miss_penalty_seconds,
			TintinFirstWindowBarricadeMinigame.DEFAULT_MISS_PENALTY_SECONDS
		),
		"Starting without a config should use the default miss penalty."
	)

	_barricade.queue_free()
	await process_frame
	if _failures == 0:
		print("Barricade penalty tests passed.")
		quit(0)
	else:
		quit(1)


func _set_sequence(directions: Array[int]) -> void:
	_barricade._sequence.clear()
	for direction in directions:
		_barricade._sequence.append(direction)
	_barricade._input_index = 0


func _on_barricade_finished(victory: bool) -> void:
	_finished_events.append(victory)


func _check(condition: bool, message: String) -> void:
	if condition:
		return
	_failures += 1
	push_error(message)
