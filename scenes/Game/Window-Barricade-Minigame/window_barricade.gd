extends CanvasLayer
class_name TintinFirstWindowBarricadeMinigame

signal barricade_started(entry_point: StringName)
signal barricade_finished(victory: bool)

const DIRECTIONS: Array[StringName] = [&"W", &"S", &"A", &"D"]
const MAPPED_KEYS: Array[Key] = [KEY_W, KEY_S, KEY_A, KEY_D]
const ARROW_GLYPHS: Array[String] = ["W", "S", "A", "D"]
const DEFAULT_MISS_PENALTY_SECONDS := 1.5
const ARROW_COLORS: Array[Color] = [
	Color("#8fd8ff"),
	Color("#8cffb0"),
	Color("#ffe066"),
	Color("#ffb36b"),
]

var _rng := RandomNumberGenerator.new()
var _active := false
var _finished := false
var _entry_point: StringName = &"first_window"
var _wave_number := 1
var _plank_count := 2
var _sequence_length := 4
var _sequence: Array[int] = []
var _sequence_index := 0
var _input_index := 0
var _time_limit := 30.0
var _time_left := 0.0
var _miss_penalty_seconds := DEFAULT_MISS_PENALTY_SECONDS
var _audio_player: AudioStreamPlayer
var _hit_stream: AudioStreamWAV
var _error_stream: AudioStreamWAV
var _win_stream: AudioStreamWAV
var _shake_root: Control
var _flash: ColorRect
var _time_bar: ProgressBar
var _round_label: Label
var _feedback_label: Label
var _arrow_row: HBoxContainer
var _plank_row: HBoxContainer
var _shake_tween: Tween
var _flash_tween: Tween


func _ready() -> void:
	_rng.randomize()
	_build_interface()
	_setup_audio()
	_set_active(false)


func _process(delta: float) -> void:
	if not _active or _finished:
		return
	_time_left = maxf(0.0, _time_left - delta)
	_time_bar.value = _time_left
	if _time_left <= 0.0:
		_finish(false)


func _unhandled_input(event: InputEvent) -> void:
	if not _active or _finished or not (event is InputEventKey):
		return
	var key_event := event as InputEventKey
	if not key_event.pressed or key_event.echo:
		return

	for direction_index in range(DIRECTIONS.size()):
		var matched := false
		if direction_index < MAPPED_KEYS.size() and key_event.keycode == MAPPED_KEYS[direction_index]:
			matched = true
		elif InputMap.has_action(DIRECTIONS[direction_index]) and key_event.is_action_pressed(DIRECTIONS[direction_index], false):
			matched = true

		if matched:
			get_viewport().set_input_as_handled()
			_register_direction(direction_index)
			return


func start_barricade(
	entry: StringName = &"first_window", wave: int = 1, config: TintinGameplayConfig = null
) -> void:
	if _active:
		return
	_entry_point = entry if not entry.is_empty() else &"first_window"
	_wave_number = maxi(1, wave)
	_miss_penalty_seconds = (
		maxf(0.0, config.barricade_miss_penalty_seconds)
		if config != null
		else DEFAULT_MISS_PENALTY_SECONDS
	)
	_plank_count = mini(5, 2 + floori(float(_wave_number - 1) / 2.0))
	_sequence_length = mini(6, 4 + floori(float(_wave_number - 1) / 3.0))
	_time_limit = maxf(14.0, 30.0 - float(_wave_number - 1))
	_time_left = _time_limit
	_sequence_index = 0
	_input_index = 0
	_finished = false
	_active = true
	_feedback_label.text = "Sigue las flechas para clavar los tablones."
	_flash.color = Color(1.0, 0.04, 0.04, 0.0)
	_shake_root.position = Vector2.ZERO
	_time_bar.max_value = _time_limit
	_time_bar.value = _time_left
	_round_label.text = "TABLÓN 1 / %d    ·    OLEADA %d" % [_plank_count, _wave_number]
	_refresh_planks()
	_generate_sequence()
	_set_active(true)
	barricade_started.emit(_entry_point)


func is_running() -> bool:
	return _active and not _finished


func _register_direction(direction_index: int) -> void:
	if direction_index == _sequence[_input_index]:
		_input_index += 1
		_play_tone(_hit_stream)
		_feedback_label.text = "¡Clavo colocado!  %d / %d" % [_input_index, _sequence.size()]
		if _input_index >= _sequence.size():
			_sequence_index += 1
			_refresh_planks()
			if _sequence_index >= _plank_count:
				_finish(true)
				return
			_input_index = 0
			_round_label.text = "TABLÓN %d / %d    ·    OLEADA %d" % [
				_sequence_index + 1,
				_plank_count,
				_wave_number,
			]
			_generate_sequence()
		return

	_input_index = 0
	var penalty := maxf(0.0, _miss_penalty_seconds)
	_time_left = maxf(0.0, _time_left - penalty)
	_time_bar.value = _time_left
	_feedback_label.text = "¡Flecha incorrecta! -%.1f s. Repite este tablón." % penalty
	_flash_red()
	_shake_ui(5.0)
	_play_tone(_error_stream)
	if _time_left <= 0.0:
		_finish(false)


func _generate_sequence() -> void:
	_sequence.clear()
	for _index in range(_sequence_length):
		_sequence.append(_rng.randi_range(0, DIRECTIONS.size() - 1))
	_refresh_arrows()


func _refresh_arrows() -> void:
	for child in _arrow_row.get_children():
		child.queue_free()
	for index in range(_sequence.size()):
		var chip := PanelContainer.new()
		chip.custom_minimum_size = Vector2(48.0, 42.0)
		var style := StyleBoxFlat.new()
		style.bg_color = Color("#293744") if index >= _input_index else Color("#315443")
		style.border_color = ARROW_COLORS[_sequence[index]]
		style.set_border_width_all(2)
		style.set_corner_radius_all(4)
		chip.add_theme_stylebox_override("panel", style)
		_arrow_row.add_child(chip)

		var glyph := Label.new()
		glyph.text = ARROW_GLYPHS[_sequence[index]]
		glyph.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		glyph.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		glyph.add_theme_font_size_override("font_size", 24)
		glyph.add_theme_color_override("font_color", ARROW_COLORS[_sequence[index]])
		chip.add_child(glyph)


func _refresh_planks() -> void:
	for child in _plank_row.get_children():
		child.queue_free()
	for index in range(_plank_count):
		var plank := Label.new()
		plank.text = "━━━━" if index < _sequence_index else "────"
		plank.add_theme_font_size_override("font_size", 18)
		plank.add_theme_color_override(
			"font_color",
			Color("#d49a57") if index < _sequence_index else Color("#59636d")
		)
		_plank_row.add_child(plank)


func _finish(victory: bool) -> void:
	if _finished:
		return
	_finished = true
	_active = false
	_feedback_label.text = "¡VENTANA SELLADA!" if victory else "¡Tintín ha entrado!"
	_play_tone(_win_stream if victory else _error_stream)
	_set_active(false)
	barricade_finished.emit(victory)


func _set_active(value: bool) -> void:
	visible = value
	process_mode = Node.PROCESS_MODE_INHERIT if value else Node.PROCESS_MODE_DISABLED


func _build_interface() -> void:
	var backdrop := ColorRect.new()
	backdrop.color = Color(0.015, 0.025, 0.04, 0.78)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(backdrop)

	_shake_root = Control.new()
	_shake_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_shake_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_shake_root)

	var panel := PanelContainer.new()
	panel.anchor_left = 0.5
	panel.anchor_top = 0.5
	panel.anchor_right = 0.5
	panel.anchor_bottom = 0.5
	panel.offset_left = -218.0
	panel.offset_top = -112.0
	panel.offset_right = 218.0
	panel.offset_bottom = 112.0
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color("#18232d")
	panel_style.border_color = Color("#a87945")
	panel_style.set_border_width_all(3)
	panel_style.set_corner_radius_all(8)
	panel_style.content_margin_left = 14.0
	panel_style.content_margin_right = 14.0
	panel_style.content_margin_top = 9.0
	panel_style.content_margin_bottom = 9.0
	panel.add_theme_stylebox_override("panel", panel_style)
	_shake_root.add_child(panel)

	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 4)
	panel.add_child(content)

	var title := Label.new()
	title.text = "¡BARRICA LA PRIMERA VENTANA!"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 18)
	title.add_theme_color_override("font_color", Color("#ffe4a6"))
	content.add_child(title)

	_round_label = Label.new()
	_round_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_round_label.add_theme_font_size_override("font_size", 12)
	_round_label.add_theme_color_override("font_color", Color("#b9d8e8"))
	content.add_child(_round_label)

	_time_bar = ProgressBar.new()
	_time_bar.show_percentage = false
	_time_bar.custom_minimum_size = Vector2(0.0, 15.0)
	content.add_child(_time_bar)

	_arrow_row = HBoxContainer.new()
	_arrow_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_arrow_row.add_theme_constant_override("separation", 6)
	content.add_child(_arrow_row)

	_plank_row = HBoxContainer.new()
	_plank_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_plank_row.add_theme_constant_override("separation", 5)
	content.add_child(_plank_row)

	_feedback_label = Label.new()
	_feedback_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_feedback_label.add_theme_font_size_override("font_size", 11)
	_feedback_label.add_theme_color_override("font_color", Color("#fff1c2"))
	content.add_child(_feedback_label)

	var instruction := Label.new()
	instruction.text = "Usa W S A D en el orden indicado; un error reinicia el tablón y resta tiempo."
	instruction.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	instruction.add_theme_font_size_override("font_size", 9)
	instruction.add_theme_color_override("font_color", Color("#9baab5"))
	content.add_child(instruction)

	_flash = ColorRect.new()
	_flash.color = Color(1.0, 0.04, 0.04, 0.0)
	_flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_flash)

	_audio_player = AudioStreamPlayer.new()
	add_child(_audio_player)


func _flash_red() -> void:
	_flash.color = Color(1.0, 0.04, 0.04, 0.42)
	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()
	_flash_tween = create_tween()
	_flash_tween.tween_property(_flash, "color:a", 0.0, 0.3)


func _shake_ui(strength: float) -> void:
	if _shake_tween != null and _shake_tween.is_valid():
		_shake_tween.kill()
	_shake_root.position = Vector2.ZERO
	_shake_tween = create_tween()
	for _index in range(6):
		var shake_offset := Vector2(
			_rng.randf_range(-strength, strength),
			_rng.randf_range(-strength, strength)
		)
		_shake_tween.tween_property(_shake_root, "position", shake_offset, 0.025)
	_shake_tween.tween_property(_shake_root, "position", Vector2.ZERO, 0.025)


func _setup_audio() -> void:
	_hit_stream = _make_tone(760.0, 0.055, 0.18)
	_error_stream = _make_tone(145.0, 0.18, 0.28)
	_win_stream = _make_tone(990.0, 0.25, 0.22)


func _play_tone(stream: AudioStreamWAV) -> void:
	if _audio_player == null or stream == null:
		return
	_audio_player.stream = stream
	_audio_player.play()


func _make_tone(frequency: float, duration: float, amplitude: float) -> AudioStreamWAV:
	var sample_rate := 22050
	var sample_count := maxi(1, roundi(sample_rate * duration))
	var data := PackedByteArray()
	data.resize(sample_count * 2)
	for index in range(sample_count):
		var time := float(index) / float(sample_rate)
		var envelope := 1.0 - float(index) / float(sample_count)
		var sample := sin(TAU * frequency * time) * envelope * envelope * amplitude
		data.encode_s16(index * 2, roundi(clampf(sample, -1.0, 1.0) * 32767.0))
	var tone := AudioStreamWAV.new()
	tone.format = AudioStreamWAV.FORMAT_16_BITS
	tone.mix_rate = sample_rate
	tone.data = data
	return tone
