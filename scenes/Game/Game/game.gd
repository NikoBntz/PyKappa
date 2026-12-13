extends Node2D

const HOUSE_SCENE := "res://scenes/Game/Game_House/game_house.tscn"

@onready var entrance: Area2D = $City/MainHouse_door
@onready var main_character: CharacterBody2D = $Main_Character

var transition_started := false


func _ready() -> void:
	entrance.body_entered.connect(_on_entrance_body_entered)


func _on_entrance_body_entered(body: Node2D) -> void:
	if body != main_character or transition_started:
		return

	transition_started = true
	call_deferred("_change_to_house")


func _change_to_house() -> void:
	var error := get_tree().change_scene_to_file(HOUSE_SCENE)
	if error != OK:
		transition_started = false
		push_error("Could not change to the house scene: %s" % error)

func _on_church_door_body_entered(body: Node2D) -> void:
	if body.name != "Main_Character":
		return
	get_tree().call_deferred("change_scene_to_file", "res://scenes/places/Church/church.tscn")
