extends Control

const BLACK := Color("#000000")
const DARK_GRAY := Color("#202020")
const MID_GRAY := Color("#666666")
const LIGHT_GRAY := Color("#B8B8B8")
const WHITE := Color("#FFFFFF")
const MENU_FONT := preload("res://scenes/MainMenu/AlegreyaSans-Regular.ttf")

@onready var start_button: Button = $MenuLayout/StartButton
@onready var options_button: Button = $MenuLayout/OptionsButton
@onready var quit_button: Button = $MenuLayout/QuitButton
@onready var desktop_camera: Camera2D = $DesktopCameraRig/Camera2D


func _ready() -> void:
	start_button.pressed.connect(_on_start_button_pressed)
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


func _on_start_button_pressed() -> void:
	var error := get_tree().change_scene_to_file("res://scenes/game/Game/game.tscn")
	if error != OK:
		push_error("Could not open game scene. Error code: %s" % error)


func _center_desktop_camera() -> void:
	desktop_camera.position = get_viewport_rect().size / 2.0


func _style_buttons() -> void:
	for button in [start_button, options_button, quit_button]:
		button.custom_minimum_size = Vector2(300.0, 54.0)
		button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		button.add_theme_font_override("font", MENU_FONT)
		button.add_theme_font_size_override("font_size", 22)
		button.add_theme_color_override("font_color", WHITE)
		button.add_theme_color_override("font_hover_color", WHITE)
		button.add_theme_color_override("font_pressed_color", WHITE)
		button.add_theme_color_override("font_disabled_color", LIGHT_GRAY)

		var normal := StyleBoxFlat.new()
		normal.bg_color = DARK_GRAY
		normal.border_color = MID_GRAY
		normal.set_border_width_all(1)
		normal.set_corner_radius_all(2)
		normal.content_margin_left = 20.0
		normal.content_margin_right = 20.0
		normal.content_margin_top = 10.0
		normal.content_margin_bottom = 10.0
		button.add_theme_stylebox_override("normal", normal)

		var hover := normal.duplicate() as StyleBoxFlat
		hover.bg_color = MID_GRAY
		hover.border_color = WHITE
		button.add_theme_stylebox_override("hover", hover)

		var pressed := normal.duplicate() as StyleBoxFlat
		pressed.bg_color = BLACK
		pressed.border_color = WHITE
		button.add_theme_stylebox_override("pressed", pressed)

		var disabled := normal.duplicate() as StyleBoxFlat
		disabled.bg_color = Color("#303030")
		disabled.border_color = Color("#707070")
		button.add_theme_stylebox_override("disabled", disabled)

		var focus := StyleBoxFlat.new()
		focus.draw_center = false
		focus.border_color = WHITE
		focus.set_border_width_all(2)
		focus.set_corner_radius_all(2)
		button.add_theme_stylebox_override("focus", focus)
