extends SceneTree

const GAME_STATE_SCRIPT := preload("res://GameState.gd")

var _failures := 0
var _repel_ended_events := 0
var _state: Node


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_state = GAME_STATE_SCRIPT.new()
	_state.name = "ChurchWaveTestState"
	root.add_child(_state)
	_state.tintin_repel_ended.connect(_on_tintin_repel_ended)

	_check(
		GAME_STATE_SCRIPT.CHURCH_SPECIAL_WAVES == [8, 12],
		"The church wave should occur on waves 8 and 12."
	)
	_check(not _state.begin_church_wave(), "A church wave should require night mode.")
	_state.is_night = true
	_check(_state.begin_church_wave(), "The church wave should start during the night.")
	_check(_state.church_wave_pending, "The church wave should remain pending until won.")
	_check(_state.complete_church_wave(), "Winning should complete the church wave.")
	_check(not _state.complete_church_wave(), "A church wave should only complete once.")

	_state.repel_tintin_for(30.0)
	_state._process(10.0)
	_check(
		is_equal_approx(_state.tintin_repel_remaining, 20.0),
		"Tintin's repel timer should continue across scenes."
	)
	_state._process(20.0)
	_check(
		_state.tintin_repel_remaining == 0.0 and _repel_ended_events == 1,
		"Tintin should return when the repel timer expires."
	)

	_state.queue_free()
	await process_frame
	if _failures == 0:
		print("Church wave tests passed.")
		quit(0)
	else:
		quit(1)


func _on_tintin_repel_ended() -> void:
	_repel_ended_events += 1


func _check(condition: bool, message: String) -> void:
	if condition:
		return
	_failures += 1
	push_error(message)
