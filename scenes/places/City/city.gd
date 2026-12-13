extends Node2D

func _on_entrada_iglesia_body_entered(body: Node2D) -> void:
	get_tree().call_deferred("change_scene_to_file", "res://scenes/places/Church/church.tscn")
