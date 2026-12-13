extends CanvasLayer

const TintinDuelState = preload("res://scenes/Game/Tintin_Duel/tintin_duel.gd")
const HOUSE_SCENE := "res://scenes/Game/Game_House/game_house.tscn"

@export var main_menu_scene: String = "res://scenes/MainMenu/MainMenu.tscn"
@export var options_scene: PackedScene

@onready var overlay: ColorRect = $Overlay
@onready var options_button: Button = $Overlay/PanelContainer/MarginContainer/VBoxContainer/OptionsButton
@onready var resume_button: Button = $Overlay/PanelContainer/MarginContainer/VBoxContainer/ResumeButton
@onready var restart_button: Button = $Overlay/PanelContainer/MarginContainer/VBoxContainer/RestartButton
@onready var main_menu_button: Button = $Overlay/PanelContainer/MarginContainer/VBoxContainer/MainMenuButton

var _options_open := false

func _ready() -> void:
	overlay.visible = false
	options_button.pressed.connect(_open_options)
	resume_button.pressed.connect(_resume_game)
	restart_button.pressed.connect(_restart_night)
	main_menu_button.pressed.connect(_go_to_main_menu)

func _unhandled_input(event: InputEvent) -> void:
	if _options_open:
		return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_toggle_pause()

func _toggle_pause() -> void:
	if get_tree().paused:
		_resume_game()
	else:
		_pause_game()

func _pause_game() -> void:
	get_tree().paused = true
	overlay.visible = true

func _resume_game() -> void:
	get_tree().paused = false
	overlay.visible = false

func _restart_night() -> void:
	get_tree().paused = false
	TintinDuelState.entry_point = &"second_window"
	TintinDuelState.last_entry_point = &""
	TintinDuelState.wave_number = 1
	TintinDuelState.last_result = &""
	TintinDuelState.next_wave = 1
	TintinDuelState.cleared_wave = 0
	var game_state := get_node_or_null("/root/GameState")
	var restart_at_wave_one := game_state != null and bool(game_state.get("is_night"))
	if game_state != null:
		game_state.set("escape_count", 0)
		game_state.set("spawn_at_house_exit", false)
	var hearts := get_node_or_null("/root/BarraCorazones")
	if hearts != null:
		hearts.call("reiniciar_forcejeos")
	if restart_at_wave_one:
		get_tree().change_scene_to_file(HOUSE_SCENE)
	else:
		get_tree().reload_current_scene()

func _open_options() -> void:
	if options_scene == null:
		push_error("Pause menu options scene is not assigned.")
		return

	var options_instance := options_scene.instantiate()
	if options_instance == null:
		push_error("Could not instantiate the pause menu options scene.")
		return

	options_instance.set("return_to_pause_menu", true)
	options_instance.process_mode = Node.PROCESS_MODE_ALWAYS
	options_instance.tree_exited.connect(_on_options_tree_exited)
	_options_open = true
	add_child(options_instance)

func _on_options_tree_exited() -> void:
	_options_open = false

func _go_to_main_menu() -> void:
	get_tree().paused = false
	get_tree().change_scene_to_file(main_menu_scene)
