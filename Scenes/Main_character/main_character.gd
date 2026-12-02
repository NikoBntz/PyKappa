extends CharacterBody2D

@export var speed: float = 75.0

@onready var animated_sprite: AnimatedSprite2D = $AnimatedSprite2D

var facing := "front"


func _ready() -> void:
	_play_animation("idle")


func _physics_process(_delta: float) -> void:
	var move_direction := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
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
