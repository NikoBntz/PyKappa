extends Control
class_name TintinEscapeQTE

## Quick time event de escape: tres golpes de precisión seguidos.
## Antes de empezar muestra una explicación; el jugador la cierra con E o Espacio.
## Después debe pulsar E o Espacio cuando el marcador cruza la zona verde.

signal escape_finished(success: bool)

const PIXEL_FONT = preload("res://scenes/Game/Ryhtm-Minigame/PressStart2P-Regular.ttf")
const BAR_WIDTH := 300.0
const BAR_HEIGHT := 18.0
const MIN_ZONE_RATIO := 0.06
const MIN_HIT_SECONDS := 0.35
const TITLE_COLOR := Color("#ff514d")
const ZONE_COLOR := Color("#6ee7a8")
const MARKER_COLOR := Color("#fff6d5")
const CONTINUE_COLOR := Color("#ffd166")
const INSTRUCTIONS_PROMPT := "PULSA E O ESPACIO EN LA ZONA VERDE"
const INSTRUCTIONS_CONTINUE := "PULSA E O ESPACIO PARA CONTINUAR"

var _config: TintinGameplayConfig
var _rng := RandomNumberGenerator.new()
var _active := false
var _showing_instructions := false
var _instruction_time := 0.0
var _total_hits := 3
var _hit_index := 0
var _escape_number := 0
var _max_escapes := 3
var _marker_t := 0.0
var _hit_duration := 1.0
var _target_center := 0.5
var _zone_width := 0.3

var _panel: PanelContainer
var _title_label: Label
var _prompt_label: Label
var _hit_label: Label
var _escape_label: Label
var _continue_label: Label
var _timer_label: Label


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_ui()
	visible = false
	set_process(false)
	set_process_input(true)


func _build_ui() -> void:
	_panel = PanelContainer.new()
	_panel.anchor_left = 0.06
	_panel.anchor_top = 0.08
	_panel.anchor_right = 0.94
	_panel.anchor_bottom = 0.52
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.025, 0.035, 0.05, 0.92)
	style.border_color = Color("#ff514d")
	style.set_border_width_all(2)
	style.set_content_margin_all(10.0)
	_panel.add_theme_stylebox_override("panel", style)
	add_child(_panel)

	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 5)
	content.add_theme_font_override("font", PIXEL_FONT)
	content.add_theme_font_size_override("font_size", 7)
	_panel.add_child(content)

	_title_label = _make_label("¡TINTÍN TE HA ATRAPADO!", 11, TITLE_COLOR)
	content.add_child(_title_label)

	_prompt_label = _make_label("", 7, Color("#ffd166"))
	_prompt_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(_prompt_label)

	_continue_label = _make_label("PULSA E O ESPACIO PARA CONTINUAR", 8, CONTINUE_COLOR)
	_continue_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(_continue_label)

	_hit_label = _make_label("GOLPE 1/3", 7, Color("#9fd8ff"))
	content.add_child(_hit_label)

	_escape_label = _make_label("ESCAPES: 0/3", 7, Color("#c6f6d5"))
	content.add_child(_escape_label)

	_timer_label = _make_label("", 9, Color("#ffffff"))
	_timer_label.anchor_left = 0.5
	_timer_label.anchor_top = 0.67
	_timer_label.anchor_right = 0.5
	_timer_label.anchor_bottom = 0.67
	_timer_label.offset_left = -60.0
	_timer_label.offset_right = 60.0
	_timer_label.offset_top = -10.0
	_timer_label.offset_bottom = 10.0
	add_child(_timer_label)


func _make_label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_override("font", PIXEL_FONT)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label


func start_escape(
		escape_number: int,
		max_escapes: int,
		gameplay_config: TintinGameplayConfig
	) -> void:
	if gameplay_config == null:
		push_error("Escape QTE needs a gameplay config.")
		return
	_config = gameplay_config
	_escape_number = maxi(0, escape_number)
	_max_escapes = maxi(1, max_escapes)
	_total_hits = maxi(1, gameplay_config.escape_qte_hits)
	_hit_index = 0
	_active = true
	_showing_instructions = true
	_instruction_time = 0.0
	visible = true
	set_process(true)
	set_process_input(true)
	_rng.randomize()
	_escape_label.text = "ESCAPES: %d/%d" % [maxi(0, _max_escapes - _escape_number), _max_escapes]
	_title_label.text = "¡TINTÍN TE HA ATRAPADO!"
	_prompt_label.text = _instructions_text()
	_continue_label.text = INSTRUCTIONS_CONTINUE
	_continue_label.modulate.a = 1.0
	_continue_label.visible = true
	_hit_label.visible = false
	_timer_label.text = ""
	queue_redraw()


func is_active() -> bool:
	return _active


func is_showing_instructions() -> bool:
	return _showing_instructions


func continue_after_instructions() -> void:
	if not _active or not _showing_instructions:
		return
	_showing_instructions = false
	_prompt_label.text = INSTRUCTIONS_PROMPT
	_continue_label.visible = false
	_hit_label.visible = true
	_begin_hit()


func _instructions_text() -> String:
	return (
		"Tintín forcejea contigo. Cuando aparezca la barra, pulsa E o ESPACIO "
		+ "justo cuando el marcador blanco cruce la zona verde. Necesitas %d "
		+ "golpes seguidos: si fallas uno, pierdes."
	) % _total_hits


func get_hit_index() -> int:
	return _hit_index


func get_total_hits() -> int:
	return _total_hits


func get_hits_remaining() -> int:
	return maxi(0, _total_hits - _hit_index)


func get_target_center() -> float:
	return _target_center


func get_zone_width() -> float:
	return _zone_width


func get_marker_position() -> float:
	return _marker_t


func try_hit() -> bool:
	if not _active or _showing_instructions:
		return false
	var half_width := _zone_width * 0.5
	if absf(_marker_t - _target_center) > half_width:
		_finish(false)
		return false
	_hit_index += 1
	if _hit_index >= _total_hits:
		_finish(true)
		return true
	_begin_hit()
	return true


func _begin_hit() -> void:
	if _config == null:
		_finish(false)
		return
	var hit_zone_scale := pow(_config.escape_qte_hit_zone_shrink, _hit_index)
	var escape_zone_scale := pow(_config.escape_qte_escape_zone_shrink, _escape_number)
	_zone_width = clampf(
		_config.escape_qte_base_zone_ratio * hit_zone_scale * escape_zone_scale,
		MIN_ZONE_RATIO,
		0.7
	)
	var hit_time_scale := pow(_config.escape_qte_hit_time_shrink, _hit_index)
	var escape_time_scale := pow(_config.escape_qte_escape_time_shrink, _escape_number)
	_hit_duration = maxf(
		MIN_HIT_SECONDS,
		_config.escape_qte_base_hit_seconds * hit_time_scale * escape_time_scale
	)
	_marker_t = 0.0
	_target_center = _rng.randf_range(_zone_width * 0.5, 1.0 - _zone_width * 0.5)
	_hit_label.text = "GOLPE %d/%d" % [_hit_index + 1, _total_hits]
	_update_timer_label()
	queue_redraw()


func _process(delta: float) -> void:
	if not _active:
		return
	if _showing_instructions:
		_instruction_time += delta
		_continue_label.modulate.a = 0.55 + 0.45 * sin(_instruction_time * 4.0)
		return
	_marker_t += delta / _hit_duration
	if _marker_t >= 1.0:
		_marker_t = 1.0
		_finish(false)
		return
	_update_timer_label()
	queue_redraw()


func _update_timer_label() -> void:
	var seconds_left := maxf(0.0, (1.0 - _marker_t) * _hit_duration)
	_timer_label.text = "%.1fs" % seconds_left


func _unhandled_input(event: InputEvent) -> void:
	if not _active or not (event is InputEventKey):
		return
	var key_event := event as InputEventKey
	if not key_event.pressed or key_event.echo:
		return
	if key_event.physical_keycode != KEY_E and key_event.physical_keycode != KEY_SPACE:
		return
	get_viewport().set_input_as_handled()
	if _showing_instructions:
		continue_after_instructions()
		return
	try_hit()


func _finish(success: bool) -> void:
	if not _active:
		return
	_active = false
	_showing_instructions = false
	set_process(false)
	visible = false
	escape_finished.emit(success)


func _draw() -> void:
	if not _active:
		return
	var viewport_size := get_viewport_rect().size
	draw_rect(Rect2(Vector2.ZERO, viewport_size), Color(0, 0, 0, 0.62))
	if _showing_instructions:
		return
	var bar_origin := Vector2(
		(viewport_size.x - BAR_WIDTH) * 0.5,
		viewport_size.y * 0.60
	)
	draw_rect(Rect2(bar_origin, Vector2(BAR_WIDTH, BAR_HEIGHT)), Color(0.08, 0.1, 0.13, 1.0))
	var zone_left := bar_origin.x + (_target_center - _zone_width * 0.5) * BAR_WIDTH
	draw_rect(
		Rect2(Vector2(zone_left, bar_origin.y), Vector2(_zone_width * BAR_WIDTH, BAR_HEIGHT)),
		ZONE_COLOR
	)
	var border := Rect2(bar_origin, Vector2(BAR_WIDTH, BAR_HEIGHT))
	draw_rect(border, Color(0.9, 0.9, 0.9, 0.8), false, 1.0)
	var marker_x := bar_origin.x + _marker_t * BAR_WIDTH
	draw_rect(
		Rect2(Vector2(marker_x - 1.5, bar_origin.y - 5.0), Vector2(3.0, BAR_HEIGHT + 10.0)),
		MARKER_COLOR
	)
