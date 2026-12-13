extends Control

const BLACK := Color("#000000")
const DARK_GRAY := Color("#202020")
const MID_GRAY := Color("#666666")
const LIGHT_GRAY := Color("#B8B8B8")
const WHITE := Color("#FFFFFF")
const MENU_FONT := preload("res://scenes/MainMenu/AlegreyaSans-Regular.ttf")
const GAME_SCENE := "res://scenes/Game/Game/game.tscn"
const OPTIONS_SCENE := "res://scenes/Options/Options.tscn"
const INSTRUCTIONS_SCENE := "res://scenes/Instructions/Instructions.tscn"
const CREDITS_SCENE := "res://scenes/Credits/Credits.tscn"

@onready var start_button: Button = $MenuLayout/StartButton
@onready var options_button: Button = $MenuLayout/OptionsButton
@onready var credits_button: Button = $MenuLayout/CreditsButton
@onready var quit_button: Button = $MenuLayout/QuitButton
@onready var instruction_button: Button = $InstructionsButton


func _ready() -> void:
	MusicManager.resume_music()
	credits_button.disabled = not ResourceLoader.exists(CREDITS_SCENE)
	start_button.pressed.connect(_on_start_button_pressed)
	options_button.pressed.connect(_on_options_button_pressed)
	instruction_button.pressed.connect(_on_instruction_button_pressed)
	credits_button.pressed.connect(_on_credits_button_pressed)
	quit_button.pressed.connect(_on_quit_button_pressed)
	_style_buttons()
	quit_button.grab_focus()


func _on_quit_button_pressed() -> void:
	MusicManager.play_click_sfx()
	await get_tree().create_timer(0.1).timeout
	get_tree().quit()


func _on_start_button_pressed() -> void:
	GameData.intro_completed = false
	GameData.has_cross = false
	GameState.reset()
	var hearts := get_node_or_null("/root/BarraCorazones")
	if hearts != null:
		hearts.call("reiniciar_forcejeos")
	MusicManager.play_click_sfx()
	await get_tree().create_timer(0.1).timeout
	await MusicManager.fade_out_music()
	var error := _change_scene(GAME_SCENE)
	if error != OK:
		MusicManager.resume_music()


func _on_options_button_pressed() -> void:
	MusicManager.play_click_sfx()
	await get_tree().create_timer(0.1).timeout
	_change_scene(OPTIONS_SCENE)


func _on_instruction_button_pressed() -> void:
	MusicManager.play_click_sfx()
	await get_tree().create_timer(0.1).timeout
	_change_scene(INSTRUCTIONS_SCENE)
	
	
func _on_credits_button_pressed() -> void:
	MusicManager.play_click_sfx()
	await get_tree().create_timer(0.1).timeout
	_change_scene(CREDITS_SCENE)


func _change_scene(scene_path: String) -> Error:
	var error := get_tree().change_scene_to_file(scene_path)
	if error != OK:
		push_error("Could not open scene '%s'. Error code: %s" % [scene_path, error])
	return error


func _style_buttons() -> void:
	for button in [start_button, options_button, credits_button, quit_button]:
		button.custom_minimum_size = Vector2(300.0, 38.0)
		button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		button.add_theme_font_override("font", MENU_FONT)
		button.add_theme_font_size_override("font_size", 18)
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
		normal.content_margin_top = 4.0
		normal.content_margin_bottom = 4.0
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
