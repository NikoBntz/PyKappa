extends Node

## Estado global compartido entre la casa y la ciudad.
## Se registra como Autoload "GameState" en project.godot.

var is_night: bool = false
var spawn_at_house_exit: bool = false


func reset() -> void:
	is_night = false
	spawn_at_house_exit = false
