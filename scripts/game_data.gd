extends Node

const DEFAULT_PLAYER_NAME := "Elena"
var player_name: String = DEFAULT_PLAYER_NAME
var intro_completed := false
var has_cross := false

func set_player_name(raw_name: String) -> void:
	var cleaned := raw_name.strip_edges()
	if cleaned.length() > 16:
		cleaned = cleaned.substr(0, 16).strip_edges()
	player_name = cleaned if not cleaned.is_empty() else DEFAULT_PLAYER_NAME
