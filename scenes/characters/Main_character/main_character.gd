extends CharacterBody2D

@export var speed: float = 75.0

@onready var animated_sprite: AnimatedSprite2D = $AnimatedSprite2D

var facing := "front"


func _ready() -> void:
	_configure_movement_inputs()
	_play_animation("idle")


func _physics_process(_delta: float) -> void:
	var move_direction := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	velocity = move_direction * speed
	move_and_slide()

	if not move_direction.is_zero_approx():
		_update_facing(move_direction)
		_play_animation("walking")
	else:
		_play_animation("idle")


func _update_facing(direction: Vector2) -> void:
	if absf(direction.x) > absf(direction.y):
		facing = "right" if direction.x > 0.0 else "left"
	else:
		facing = "front" if direction.y > 0.0 else "back"


func _play_animation(action: String) -> void:
	var animation_name := "%s_%s" % [action, facing]
	if animated_sprite.animation != animation_name:
		animated_sprite.play(animation_name)


func _configure_movement_inputs() -> void:
	var bindings := {
		"move_left": [KEY_LEFT, KEY_A],
		"move_right": [KEY_RIGHT, KEY_D],
		"move_up": [KEY_UP, KEY_W],
		"move_down": [KEY_DOWN, KEY_S],
	}
	for action_name in bindings:
		if not InputMap.has_action(action_name):
			InputMap.add_action(action_name)
		for key_code in bindings[action_name]:
			var key_event := InputEventKey.new()
			key_event.physical_keycode = key_code
			if not InputMap.action_has_event(action_name, key_event):
				InputMap.action_add_event(action_name, key_event)
