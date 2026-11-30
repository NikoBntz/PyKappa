extends Control

@onready var quit_button: Button = $MenuCenter/MenuLayout/QuitButton
@onready var desktop_camera: Camera2D = $DesktopCameraRig/Camera2D


func _ready() -> void:
	quit_button.pressed.connect(_on_quit_button_pressed)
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
