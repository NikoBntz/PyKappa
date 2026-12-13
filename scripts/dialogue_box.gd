extends CanvasLayer
class_name GameDialogueBox

signal dialogue_finished

@onready var left_portrait: TextureRect = $PanelContainer/MarginContainer/HBoxContainer/LeftPortrait
@onready var right_portrait: TextureRect = $PanelContainer/MarginContainer/HBoxContainer/RightPortrait
@onready var speaker_label: Label = $PanelContainer/MarginContainer/HBoxContainer/VBoxContainer/SpeakerLabel
@onready var dialogue_text: Label = $PanelContainer/MarginContainer/HBoxContainer/VBoxContainer/DialogueText

var _lines: Array[Dictionary] = []
var _current_index: int = 0
var _is_active: bool = false

func _ready() -> void:
	visible = false

func start_dialogue(dialogue_lines: Array[Dictionary]) -> void:
	if dialogue_lines.is_empty():
		push_warning("Cannot start a dialogue without any lines.")
		return
	_lines = dialogue_lines
	_current_index = 0
	_is_active = true
	visible = true
	_show_current_line()

func _show_current_line() -> void:
	var entry := _lines[_current_index]
	
	var speaker: String = entry.get("speaker", "")
	if speaker == "{player}":
		var game_data := get_node_or_null("/root/GameData")
		speaker = "Elena"
		if game_data != null:
			var player_name := str(game_data.player_name).strip_edges()
			if not player_name.is_empty():
				speaker = player_name
	
	speaker_label.text = speaker
	dialogue_text.text = entry.get("text", "")
	
	var left_tex: Texture2D = entry.get("left_portrait", null)
	var right_tex: Texture2D = entry.get("right_portrait", null)
	var active_side: String = entry.get("active_side", "left")
	
	left_portrait.texture = left_tex
	left_portrait.visible = left_tex != null
	left_portrait.modulate = (
		Color.WHITE if active_side == "left" else Color(0.7, 0.7, 0.7, 1)
	)
	
	right_portrait.texture = right_tex
	right_portrait.visible = right_tex != null
	right_portrait.modulate = (
		Color.WHITE if active_side == "right" else Color(0.7, 0.7, 0.7, 1)
	)

func _input(event: InputEvent) -> void:
	if not _is_active:
		return
	
	var advance := false
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		advance = true
	elif event.is_action_pressed("ui_accept"):
		advance = true
		
	if advance:
		get_viewport().set_input_as_handled()
		_next_line()

func _next_line() -> void:
	_current_index += 1
	if _current_index >= _lines.size():
		_is_active = false
		visible = false
		dialogue_finished.emit()
	else:
		_show_current_line()
