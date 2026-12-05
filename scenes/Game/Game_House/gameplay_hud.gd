extends CanvasLayer
class_name TintinGameplayHUD

signal restart_selected
signal menu_selected

var _status_label: Label
var _alert_label: Label
var _message_label: Label
var _interaction_label: Label
var _ending_panel: PanelContainer
var _ending_title_label: Label
var _ending_body_label: Label
var _restart_button: Button
var _menu_button: Button


func _ready() -> void:
	var overlay := Control.new()
	overlay.name = "Overlay"
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(overlay)

	var top_panel := PanelContainer.new()
	top_panel.anchor_right = 1.0
	top_panel.offset_left = 8.0
	top_panel.offset_top = 8.0
	top_panel.offset_right = -8.0
	top_panel.offset_bottom = 104.0
	overlay.add_child(top_panel)

	var status_box := VBoxContainer.new()
	status_box.add_theme_constant_override("separation", 2)
	top_panel.add_child(status_box)

	_status_label = Label.new()
	_status_label.text = "Oleada 1 | Tintín ronda la casa"
	status_box.add_child(_status_label)

	_alert_label = Label.new()
	_alert_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_alert_label.add_theme_color_override("font_color", Color("#ff6b57"))
	status_box.add_child(_alert_label)

	_message_label = Label.new()
	_message_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_message_label.text = "Escucha el silbido. Tintín ronda la casa."
	status_box.add_child(_message_label)

	var bottom_panel := PanelContainer.new()
	bottom_panel.anchor_top = 1.0
	bottom_panel.anchor_right = 1.0
	bottom_panel.anchor_bottom = 1.0
	bottom_panel.offset_left = 8.0
	bottom_panel.offset_top = -58.0
	bottom_panel.offset_right = -8.0
	bottom_panel.offset_bottom = -8.0
	overlay.add_child(bottom_panel)

	_interaction_label = Label.new()
	_interaction_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_interaction_label.text = "Acércate a la ventana o a la chimenea cuando Tintín intente entrar."
	bottom_panel.add_child(_interaction_label)

	_ending_panel = _make_center_panel(overlay)
	_ending_panel.visible = false


func set_status(
		wave_number: int,
		state_text: String,
		next_whistle_seconds: float
	) -> void:
	_status_label.text = "Oleada %d | %s | Silbido en %ds" % [
		wave_number,
		state_text,
		maxi(0, ceili(next_whistle_seconds)),
	]


func show_alert(entry_label: String, seconds_left: float) -> void:
	_alert_label.text = "¡Tintín intenta entrar por %s! Ve allí y presiona E. (%.0fs)" % [
		entry_label,
		maxf(0.0, seconds_left),
	]


func clear_alert() -> void:
	_alert_label.text = ""


func set_interaction_prompt(text: String) -> void:
	_interaction_label.text = text


func set_message(text: String) -> void:
	_message_label.text = text


func show_ending(title_text: String, body_text: String) -> void:
	_clear_panel(_ending_panel)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 8)
	_ending_panel.add_child(content)

	_ending_title_label = Label.new()
	_ending_title_label.text = title_text
	_ending_title_label.add_theme_font_size_override("font_size", 20)
	content.add_child(_ending_title_label)

	_ending_body_label = Label.new()
	_ending_body_label.text = body_text
	_ending_body_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(_ending_body_label)

	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 8)
	content.add_child(buttons)

	_restart_button = Button.new()
	_restart_button.text = "Reintentar"
	_restart_button.custom_minimum_size = Vector2(140.0, 32.0)
	_restart_button.pressed.connect(func() -> void: restart_selected.emit())
	buttons.add_child(_restart_button)

	_menu_button = Button.new()
	_menu_button.text = "Menú"
	_menu_button.custom_minimum_size = Vector2(100.0, 32.0)
	_menu_button.pressed.connect(func() -> void: menu_selected.emit())
	buttons.add_child(_menu_button)

	_restart_button.grab_focus()
	_ending_panel.visible = true


func hide_overlays() -> void:
	_ending_panel.visible = false


func _make_center_panel(parent: Control) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.anchor_left = 0.12
	panel.anchor_top = 0.22
	panel.anchor_right = 0.88
	panel.anchor_bottom = 0.78
	parent.add_child(panel)
	return panel


func _clear_panel(panel: PanelContainer) -> void:
	for child in panel.get_children():
		child.queue_free()
