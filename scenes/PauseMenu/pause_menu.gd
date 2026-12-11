extends CanvasLayer

@export var main_menu_scene: String = "res://scenes/MainMenu/MainMenu.tscn"
@export var options_scene: PackedScene

@onready var pause_button: Button = $PauseButton
@onready var overlay: ColorRect = $Overlay
@onready var options_button: Button = $Overlay/PanelContainer/MarginContainer/VBoxContainer/OptionsButton
@onready var resume_button: Button = $Overlay/PanelContainer/MarginContainer/VBoxContainer/ResumeButton
@onready var restart_button: Button = $Overlay/PanelContainer/MarginContainer/VBoxContainer/RestartButton
@onready var main_menu_button: Button = $Overlay/PanelContainer/MarginContainer/VBoxContainer/MainMenuButton

var _options_open := false

func _ready() -> void:
	overlay.visible = false
	pause_button.pressed.connect(_toggle_pause)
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
	pause_button.visible = false

func _resume_game() -> void:
	get_tree().paused = false
	overlay.visible = false
	pause_button.visible = true

func _restart_night() -> void:
	get_tree().paused = false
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
