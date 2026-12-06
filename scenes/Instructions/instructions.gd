extends Control

@onready var back_button: Button = $MenuLayout/BackButton


func _ready() -> void:
	back_button.pressed.connect(_on_back_button_pressed)


func _on_back_button_pressed() -> void:
	MusicManager.play_click_sfx()
	var error := get_tree().change_scene_to_file("res://scenes/MainMenu/MainMenu.tscn")
	if error != OK:
		push_error("Could not return to the main menu. Error code: %s" % error)
