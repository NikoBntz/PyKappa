extends CanvasLayer
class_name ChurchRitualMinigame

signal ritual_started
signal ritual_finished(won: bool)

const CANDLE_COUNT := 5
const MAX_HEALTH := 100
const MISTAKE_DAMAGE := 20

@export_range(1.0, 120.0, 1.0) var ritual_duration := 30.0
@export_range(0.1, 1.0, 0.05) var hint_flash_duration := 0.5
@export_range(0.0, 0.5, 0.05) var hint_gap_duration := 0.2
@export_range(0.1, 3.0, 0.1) var victory_reveal_duration := 1.5
@export var auto_start := true
@export var hint_sound: AudioStream
@export var candle_sound: AudioStream
@export var mistake_sound: AudioStream
@export var victory_sound: AudioStream
@export var defeat_sound: AudioStream

@onready var _candles: Array[AnimatedSprite2D] = [
	$RitualRoot/ShakeRoot/CandlesRow/Candle1/CandleAnim,
	$RitualRoot/ShakeRoot/CandlesRow/Candle2/CandleAnim,
	$RitualRoot/ShakeRoot/CandlesRow/Candle3/CandleAnim,
	$RitualRoot/ShakeRoot/CandlesRow/Candle4/CandleAnim,
	$RitualRoot/ShakeRoot/CandlesRow/Candle5/CandleAnim,
]
@onready var _candle_buttons: Array[TextureButton] = [
	$RitualRoot/ShakeRoot/CandlesRow/Candle1/CandleButtom,
	$RitualRoot/ShakeRoot/CandlesRow/Candle2/CandleButtom,
	$RitualRoot/ShakeRoot/CandlesRow/Candle3/CandleButtom,
	$RitualRoot/ShakeRoot/CandlesRow/Candle4/CandleButtom,
	$RitualRoot/ShakeRoot/CandlesRow/Candle5/CandleButtom,
]
@onready var _cross_reward: Sprite2D = $RitualRoot/ShakeRoot/CrossReward
@onready var _shake_root: Control = $RitualRoot/ShakeRoot
@onready var _player_bar: ProgressBar = $RitualRoot/HUD/PlayerBar
@onready var _time_bar: ProgressBar = $RitualRoot/HUD/TimeBar
@onready var _time_value: Label = $RitualRoot/HUD/TimeValue
@onready var _step_label: Label = $RitualRoot/HUD/StepLabel
@onready var _feedback_label: Label = $RitualRoot/HUD/FeedbackLabel
@onready var _red_flash: ColorRect = $RitualRoot/RedFlash
@onready var _result_panel: PanelContainer = $RitualRoot/ResultPanel
@onready var _result_title: Label = $RitualRoot/ResultPanel/VBox/ResultTitle
@onready var _result_body: Label = $RitualRoot/ResultPanel/VBox/ResultBody
@onready var _continue_button: Button = $RitualRoot/ResultPanel/VBox/ResultButtons/ContinueButton
@onready var _audio: AudioStreamPlayer = $AudioStreamPlayer

var sequence: Array[int] = []
var current_step := 0
var _player_health := MAX_HEALTH
var _time_left := 0.0
var _active := false
var _finished := false
var _won := false
var _showing_hint := false
var _rng := RandomNumberGenerator.new()
var _default_sound: AudioStream
var _flash_tween: Tween
var _shake_tween: Tween
var _feedback_tween: Tween


func _ready() -> void:
	_rng.randomize()
	_default_sound = _audio.stream
	for index in range(CANDLE_COUNT):
		_candle_buttons[index].pressed.connect(_on_candle_pressed.bind(index))
	_continue_button.pressed.connect(_on_continue_pressed)
	_result_panel.visible = false
	_cross_reward.visible = false
	_feedback_label.text = ""
	_feedback_label.modulate.a = 0.0
	_red_flash.color = Color(1.0, 0.06, 0.06, 0.0)
	_player_bar.max_value = MAX_HEALTH
	_player_bar.value = MAX_HEALTH
	_set_candle_buttons_disabled(true)
	_reset_candles()
	if auto_start:
		call_deferred("start_ritual")
	else:
		_set_visible(false)


func _process(delta: float) -> void:
	if not _active or _finished:
		return

	_time_left = maxf(0.0, _time_left - delta)
	_time_bar.value = _time_left
	_time_value.text = "%ds" % ceili(_time_left)
	if _time_left <= 0.0:
		_flash_red()
		_finish_ritual(false)


func start_ritual() -> void:
	if _active:
		return

	_set_visible(true)
	_active = true
	_finished = false
	_won = false
	_showing_hint = true
	current_step = 0
	_player_health = MAX_HEALTH
	_time_left = maxf(ritual_duration, 0.1)
	_player_bar.max_value = MAX_HEALTH
	_player_bar.value = _player_health
	_time_bar.max_value = _time_left
	_time_bar.value = _time_left
	_time_value.text = "%ds" % ceili(_time_left)
	_step_label.text = "Velas: 0 / %d" % CANDLE_COUNT
	_result_panel.visible = false
	_cross_reward.visible = false
	_shake_root.position = Vector2.ZERO
	_red_flash.color = Color(1.0, 0.06, 0.06, 0.0)
	_feedback_label.text = ""
	_feedback_label.modulate.a = 0.0
	_reset_candles()
	_set_candle_buttons_disabled(true)

	sequence.clear()
	var available_candles: Array[int] = [0, 1, 2, 3, 4]
	for _index in range(CANDLE_COUNT):
		var random_index := _rng.randi_range(0, available_candles.size() - 1)
		sequence.append(available_candles[random_index])
		available_candles.remove_at(random_index)

	ritual_started.emit()
	_show_sequence_hint()


func is_running() -> bool:
	return _active and not _finished


func _show_sequence_hint() -> void:
	for index in sequence:
		if not _active or _finished:
			return
		_candles[index].play(&"burning")
		_play_sound(hint_sound)
		await get_tree().create_timer(hint_flash_duration).timeout
		if not _active or _finished:
			return
		_candles[index].play(&"off")
		if hint_gap_duration > 0.0:
			await get_tree().create_timer(hint_gap_duration).timeout

	if not _active or _finished:
		return
	_showing_hint = false
	_set_candle_buttons_disabled(false)
	_show_feedback("¡Repite el orden!", Color("#9fd8ff"))


func _on_candle_pressed(index: int) -> void:
	if not _active or _finished or _showing_hint:
		return
	if index < 0 or index >= CANDLE_COUNT:
		return

	if sequence[current_step] != index:
		_handle_mistake()
		return

	_candles[index].play(&"burning")
	_play_sound(candle_sound)
	current_step += 1
	_step_label.text = "Velas: %d / %d" % [current_step, CANDLE_COUNT]
	if current_step == CANDLE_COUNT:
		_cross_reward.visible = true
		GameData.has_cross = true
		_finish_ritual(true)


func _handle_mistake() -> void:
	_flash_red()
	_shake_screen(4.0)
	_play_sound(mistake_sound)
	_player_health = maxi(0, _player_health - MISTAKE_DAMAGE)
	_player_bar.value = _player_health
	_reset_candles()
	current_step = 0
	_step_label.text = "Velas: 0 / %d" % CANDLE_COUNT
	_show_feedback(
		"Error: -%d vida. ¡Empieza de nuevo!" % MISTAKE_DAMAGE,
		Color("#ff6b6b")
	)
	if _player_health <= 0:
		_finish_ritual(false, "Te has quedado sin vida.")


func _finish_ritual(won: bool, defeat_message: String = "") -> void:
	if _finished:
		return
	_finished = true
	_active = false
	_won = won
	_showing_hint = false
	_set_candle_buttons_disabled(true)
	if won:
		_cross_reward.visible = true
		GameData.has_cross = true
		_play_sound(victory_sound)
	else:
		_play_sound(defeat_sound)

	_result_title.text = "VICTORIA" if won else "DERROTA"
	_result_title.add_theme_color_override(
		"font_color",
		Color("#ffe066") if won else Color("#ff6b6b")
	)
	if won:
		_result_body.text = "Has encendido las cinco velas y encontrado la cruz."
	else:
		_result_body.text = (
			defeat_message
			if not defeat_message.is_empty()
			else "Se ha agotado el tiempo del ritual."
		)
	if won:
		await get_tree().create_timer(victory_reveal_duration).timeout
		if not is_inside_tree():
			return
	_result_panel.visible = true
	_continue_button.grab_focus()


func _on_continue_pressed() -> void:
	if not _finished:
		return
	_set_visible(false)
	ritual_finished.emit(_won)


func _reset_candles() -> void:
	for candle in _candles:
		candle.play(&"off")


func _set_candle_buttons_disabled(disabled: bool) -> void:
	for button in _candle_buttons:
		button.disabled = disabled


func _set_visible(value: bool) -> void:
	visible = value
	process_mode = Node.PROCESS_MODE_INHERIT if value else Node.PROCESS_MODE_DISABLED


func _show_feedback(text: String, color: Color) -> void:
	_feedback_label.text = text
	_feedback_label.add_theme_color_override("font_color", color)
	_feedback_label.modulate.a = 1.0
	if _feedback_tween != null and _feedback_tween.is_valid():
		_feedback_tween.kill()
	_feedback_tween = create_tween()
	_feedback_tween.tween_property(_feedback_label, "modulate:a", 0.0, 1.0).set_delay(1.0)


func _flash_red() -> void:
	_red_flash.color = Color(1.0, 0.06, 0.06, 0.55)
	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()
	_flash_tween = create_tween()
	_flash_tween.tween_property(_red_flash, "color:a", 0.0, 0.35)


func _shake_screen(strength: float) -> void:
	if _shake_tween != null and _shake_tween.is_valid():
		_shake_tween.kill()
	_shake_root.position = Vector2.ZERO
	_shake_tween = create_tween()
	for _i in range(6):
		var offset := Vector2(
			_rng.randf_range(-strength, strength),
			_rng.randf_range(-strength, strength)
		)
		_shake_tween.tween_property(_shake_root, "position", offset, 0.025)
		_shake_tween.tween_property(_shake_root, "position", Vector2.ZERO, 0.05)


func _play_sound(stream: AudioStream) -> void:
	if _audio == null:
		return
	var chosen_stream := stream if stream != null else _default_sound
	if chosen_stream == null:
		return
	_audio.stream = chosen_stream
	_audio.play()
