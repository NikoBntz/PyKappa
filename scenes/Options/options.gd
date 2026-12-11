extends Control

@export var return_to_pause_menu := false

@onready var name_input: LineEdit = $MenuLayout/Name
@onready var back_button: Button = $BackButton
@onready var music_slider: HSlider = $MenuLayout/Music
@onready var sfx_slider: HSlider = $MenuLayout/SFX

func _ready() -> void:
	back_button.pressed.connect(_on_back_button_pressed)
	name_input.text = GameData.player_name
	name_input.text_submitted.connect(_on_name_submitted)
	name_input.focus_exited.connect(_save_player_name)
	music_slider.value_changed.connect(_on_music_slider_value_changed)
	sfx_slider.value_changed.connect(_on_sfx_slider_value_changed)
	_sync_slider_to_bus(music_slider, "Music")
	_sync_slider_to_bus(sfx_slider, "SFX")


func _on_name_submitted(value: String) -> void:
	GameData.set_player_name(value)
	name_input.text = GameData.player_name


func _save_player_name() -> void:
	GameData.set_player_name(name_input.text)
	name_input.text = GameData.player_name


func _on_music_slider_value_changed(value: float) -> void:
	_set_bus_volume("Music", value)


func _on_sfx_slider_value_changed(value: float) -> void:
	_set_bus_volume("SFX", value)


func _on_back_button_pressed() -> void:
	MusicManager.play_click_sfx()
	if return_to_pause_menu:
		queue_free()
		get_tree().paused = true
		return

	var error := get_tree().change_scene_to_file("res://scenes/MainMenu/MainMenu.tscn")
	if error != OK:
		push_error("Could not return to the main menu. Error code: %s" % error)


func _sync_slider_to_bus(slider: HSlider, bus_name: String) -> void:
	var bus_idx := AudioServer.get_bus_index(bus_name)
	if bus_idx < 0:
		push_error("Audio bus '%s' does not exist." % bus_name)
		return

	slider.set_value_no_signal(db_to_linear(AudioServer.get_bus_volume_db(bus_idx)))


func _set_bus_volume(bus_name: String, value: float) -> void:
	var bus_idx := AudioServer.get_bus_index(bus_name)
	if bus_idx < 0:
		push_error("Audio bus '%s' does not exist." % bus_name)
		return

	AudioServer.set_bus_volume_db(bus_idx, linear_to_db(value))
