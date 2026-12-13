extends Control
class_name TintinHitCircle

signal hit(kind: String, points: int)
signal missed(points: int)

const NOTE_RADIUS := 20.0
const NOTE_SIZE := 96.0
const OUTER_RADIUS := 44.0
const CRITICAL_WINDOW := 0.4
const NORMAL_WINDOW := 1.2
const MISS_POINTS := 15
# Solo letras del abecedario: las flechas, números y demás teclas no cuentan
# como notas jugables durante el duelo.
const KEY_CHOICES := [
	KEY_A,
	KEY_S,
	KEY_D,
	KEY_F,
	KEY_G,
	KEY_H,
	KEY_J,
	KEY_K,
	KEY_L,
	KEY_Q,
	KEY_W,
	KEY_R,
]

enum NoteType {
	CLICK,
	KEY,
}

var note_type: NoteType = NoteType.CLICK
var keycode: int = KEY_Q
var is_trap := false

var _duration := 3.0
var _elapsed := 0.0
var _approach_radius := OUTER_RADIUS
var _resolved := false
var _rng: RandomNumberGenerator
var _tween: Tween
var _managed_key_input := false

@onready var _key_label: Label = $KeyLabel


func configure(rng: RandomNumberGenerator, duration: float, trap: bool) -> void:
	_rng = rng
	_duration = maxf(0.5, duration)
	is_trap = trap


func set_managed_key_input(managed: bool) -> void:
	_managed_key_input = managed


func get_time_left() -> float:
	return maxf(0.0, _duration - _elapsed)


func extend_time(seconds: float) -> bool:
	if _resolved or seconds <= 0.0 or get_time_left() <= 0.0:
		return false
	_duration += seconds
	_stop_tween()
	_tween = create_tween()
	_tween.set_trans(Tween.TRANS_LINEAR)
	_tween.tween_method(
		_set_approach_radius,
		_approach_radius,
		NOTE_RADIUS,
		get_time_left()
	)
	_tween.finished.connect(_on_approach_finished)
	return true


func is_resolved() -> bool:
	return _resolved


func get_center() -> Vector2:
	return position + size * 0.5


static func is_alphabet_key(code: int) -> bool:
	return code >= KEY_A and code <= KEY_Z


func press_key(code: int) -> bool:
	if _resolved:
		return false
	if is_trap:
		_resolve_miss()
		return true
	if note_type != NoteType.KEY:
		return false
	if code == keycode:
		_evaluate_press()
	else:
		_resolve_miss()
	return true


func _ready() -> void:
	if _rng == null:
		_rng = RandomNumberGenerator.new()
		_rng.randomize()

	_pick_type()
	_key_label.visible = note_type == NoteType.KEY
	_key_label.text = _key_text(keycode) if note_type == NoteType.KEY else ""
	_key_label.add_theme_color_override(
		"font_color",
		Color("#ffd0d0") if is_trap else Color("#ffffff")
	)
	_start_approach_tween()
	queue_redraw()


func _process(delta: float) -> void:
	if _resolved:
		return
	_elapsed += delta


func _has_point(point: Vector2) -> bool:
	return point.distance_to(size * 0.5) <= NOTE_RADIUS + 8.0


func _gui_input(event: InputEvent) -> void:
	if _resolved:
		return
	if not (event is InputEventMouseButton):
		return
	var mouse_event := event as InputEventMouseButton
	if mouse_event.button_index != MOUSE_BUTTON_LEFT or not mouse_event.pressed:
		return
	if is_trap:
		_resolve_miss()
		accept_event()
		return
	if note_type == NoteType.CLICK:
		_evaluate_press()
		accept_event()


func _unhandled_input(event: InputEvent) -> void:
	if _managed_key_input or _resolved:
		return
	if not (event is InputEventKey):
		return
	var key_event := event as InputEventKey
	if not key_event.pressed or key_event.echo:
		return
	var code := key_event.keycode
	if code == 0:
		code = key_event.physical_keycode
	if not is_alphabet_key(code):
		return
	if is_trap:
		_resolve_miss()
		get_viewport().set_input_as_handled()
		return
	if note_type != NoteType.KEY:
		return
	if code == keycode:
		_evaluate_press()
	else:
		_resolve_miss()
	get_viewport().set_input_as_handled()


func _pick_type() -> void:
	note_type = NoteType.KEY if _rng.randf() < 0.5 else NoteType.CLICK
	keycode = KEY_CHOICES[_rng.randi_range(0, KEY_CHOICES.size() - 1)]


func _key_text(code: int) -> String:
	return OS.get_keycode_string(code)


func _start_approach_tween() -> void:
	_approach_radius = OUTER_RADIUS
	_tween = create_tween()
	_tween.set_trans(Tween.TRANS_LINEAR)
	_tween.tween_method(_set_approach_radius, OUTER_RADIUS, NOTE_RADIUS, _duration)
	_tween.finished.connect(_on_approach_finished)


func _set_approach_radius(value: float) -> void:
	_approach_radius = value
	queue_redraw()


func _on_approach_finished() -> void:
	if _resolved:
		return
	if is_trap:
		_resolved = true
		queue_free()
		return
	_resolve_miss()


func _evaluate_press() -> void:
	if _resolved:
		return
	var time_left := get_time_left()
	if time_left <= 0.0:
		_resolve_miss()
	elif time_left <= CRITICAL_WINDOW:
		_resolve_hit("critical", 15)
	elif time_left <= NORMAL_WINDOW:
		_resolve_hit("normal", 10)
	else:
		_resolve_miss()


func _resolve_hit(kind: String, points: int) -> void:
	if _resolved:
		return
	_resolved = true
	_stop_tween()
	hit.emit(kind, points)
	queue_free()


func _resolve_miss() -> void:
	if _resolved:
		return
	_resolved = true
	_stop_tween()
	missed.emit(MISS_POINTS)
	queue_free()


func _stop_tween() -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()


func _draw() -> void:
	var center := size * 0.5
	var fill_color := Color("#2e8f5b")
	var outline_color := Color("#8cffb0")

	if is_trap:
		fill_color = Color("#b51f2e")
		outline_color = Color("#ff7a7a")
	elif note_type == NoteType.KEY:
		fill_color = Color("#2856a8")
		outline_color = Color("#8fd8ff")

	draw_circle(center, NOTE_RADIUS, fill_color, true, -1.0, false)
	draw_arc(center, NOTE_RADIUS, 0.0, TAU, 40, outline_color, 2.0, false)
	draw_arc(center, NOTE_RADIUS - 5.0, 0.0, TAU, 32, Color(1.0, 1.0, 1.0, 0.18), 1.0, false)

	var ring_color := Color(1.0, 1.0, 1.0, 0.9)
	if is_trap:
		ring_color = Color(1.0, 0.35, 0.35, 0.95)
	draw_arc(center, _approach_radius, 0.0, TAU, 56, ring_color, 2.0, false)

	if note_type == NoteType.CLICK:
		draw_line(center - Vector2(6.0, 0.0), center + Vector2(6.0, 0.0), Color(1, 1, 1, 0.9), 2.0, false)
		draw_line(center - Vector2(0.0, 6.0), center + Vector2(0.0, 6.0), Color(1, 1, 1, 0.9), 2.0, false)
	elif is_trap:
		draw_line(center + Vector2(-7.0, -7.0), center + Vector2(7.0, 7.0), Color(1, 1, 1, 0.9), 2.0, false)
		draw_line(center + Vector2(7.0, -7.0), center + Vector2(-7.0, 7.0), Color(1, 1, 1, 0.9), 2.0, false)
