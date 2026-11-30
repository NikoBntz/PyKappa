extends Control

const ESTUARY_NIGHT := Color("#173239")
const BRACKISH_WATER := Color("#355E59")
const MOON_FOG := Color("#A5BDB1")
const SHELL_IVORY := Color("#E7E1D2")
const LANTERN_AMBER := Color("#D1A15E")
const MENU_FONT := preload("res://MainMenu/AlegreyaSans-Regular.ttf")

@onready var start_button: Button = $MenuLayout/StartButton
@onready var options_button: Button = $MenuLayout/OptionsButton
@onready var quit_button: Button = $MenuLayout/QuitButton
@onready var desktop_camera: Camera2D = $DesktopCameraRig/Camera2D


func _ready() -> void:
	quit_button.pressed.connect(_on_quit_button_pressed)
	_style_buttons()
	quit_button.grab_focus()

	var is_mobile := OS.has_feature("mobile")
	desktop_camera.enabled = not is_mobile
	if not is_mobile:
		_center_desktop_camera()
		desktop_camera.make_current()
		get_viewport().size_changed.connect(_center_desktop_camera)


func _on_quit_button_pressed() -> void:
	get_tree().quit()


func _center_desktop_camera() -> void:
	desktop_camera.position = get_viewport_rect().size / 2.0


func _style_buttons() -> void:
	for button in [start_button, options_button, quit_button]:
		button.custom_minimum_size = Vector2(300.0, 54.0)
		button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		button.add_theme_font_override("font", MENU_FONT)
		button.add_theme_font_size_override("font_size", 22)
		button.add_theme_color_override("font_color", SHELL_IVORY)
		button.add_theme_color_override("font_hover_color", SHELL_IVORY)
		button.add_theme_color_override("font_pressed_color", LANTERN_AMBER)
		button.add_theme_color_override("font_disabled_color", MOON_FOG)

		var normal := StyleBoxFlat.new()
		normal.bg_color = Color("#24413A")
		normal.border_color = Color("#6B8C7F")
		normal.set_border_width_all(1)
		normal.set_corner_radius_all(2)
		normal.content_margin_left = 20.0
		normal.content_margin_right = 20.0
		normal.content_margin_top = 10.0
		normal.content_margin_bottom = 10.0
		button.add_theme_stylebox_override("normal", normal)

		var hover := normal.duplicate() as StyleBoxFlat
		hover.bg_color = BRACKISH_WATER
		hover.border_color = LANTERN_AMBER
		button.add_theme_stylebox_override("hover", hover)

		var pressed := normal.duplicate() as StyleBoxFlat
		pressed.bg_color = ESTUARY_NIGHT
		pressed.border_color = LANTERN_AMBER
		button.add_theme_stylebox_override("pressed", pressed)

		var disabled := normal.duplicate() as StyleBoxFlat
		disabled.bg_color = Color("#1C3437")
		disabled.border_color = Color("#49675E")
		button.add_theme_stylebox_override("disabled", disabled)

		var focus := StyleBoxFlat.new()
		focus.draw_center = false
		focus.border_color = LANTERN_AMBER
		focus.set_border_width_all(2)
		focus.set_corner_radius_all(2)
		button.add_theme_stylebox_override("focus", focus)
