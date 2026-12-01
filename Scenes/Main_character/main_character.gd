extends CharacterBody2D

@export var speed: float = 50.0

@onready var animated_sprite: AnimatedSprite2D = $AnimatedSprite2D


func _ready() -> void:
	animated_sprite.play("idle")


func _physics_process(_delta: float) -> void:
	var move_direction := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	velocity = move_direction * speed
	move_and_slide()

	var next_animation := "idle" if move_direction.is_zero_approx() else "walking"
	if animated_sprite.animation != next_animation:
		animated_sprite.play(next_animation)
