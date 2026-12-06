extends CanvasLayer
class_name TintinGameplayHUD

signal restart_selected
signal menu_selected

const PIXEL_FONT = preload("res://scenes/TintinBattle/PressStart2P-Regular.ttf")
const ALERT_COLOR := Color("#ff514d")

var _status_label: Label
var _alert_label: Label
var _ending_panel: PanelContainer
var _ending_title_label: Label
var _ending_body_label: Label
var _restart_button: Button
var _menu_button: Button


func _ready() -> void:
	var overlay := Control.new()
	overlay.name = "Overlay"
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_theme_font_override("font", PIXEL_FONT)
	overlay.add_theme_font_size_override("font_size", 8)
	add_child(overlay)

	var top_panel := _make_hud_panel(overlay)
	top_panel.anchor_right = 1.0
	top_panel.offset_left = 6.0
	top_panel.offset_top = 6.0
	top_panel.offset_right = -6.0
	top_panel.offset_bottom = 36.0

	var status_box := VBoxContainer.new()
	status_box.add_theme_constant_override("separation", 1)
	top_panel.add_child(status_box)

	_status_label = Label.new()
	_status_label.text = "OLEADA 1"
	_status_label.clip_text = true
	status_box.add_child(_status_label)

	_alert_label = Label.new()
	_alert_label.add_theme_color_override("font_color", ALERT_COLOR)
	_alert_label.clip_text = true
	_alert_label.visible = false
	status_box.add_child(_alert_label)

	_ending_panel = _make_center_panel(overlay)
	_ending_panel.visible = false


func set_status(
		wave_number: int,
		state_text: String,
		next_whistle_seconds: float
	) -> void:
	_status_label.text = "OLEADA %d" % wave_number


func show_alert(entry_label: String, seconds_left: float) -> void:
	var location := "CHIMENEA" if "chimenea" in entry_label.to_lower() else "VENTANA"
	_alert_label.text = "!! %s · E · %ds" % [location, maxi(0, ceili(seconds_left))]
	_alert_label.visible = true


func clear_alert() -> void:
	_alert_label.text = ""
	_alert_label.visible = false


func set_interaction_prompt(text: String) -> void:
	pass


func set_message(text: String) -> void:
	pass


func show_ending(title_text: String, body_text: String) -> void:
	_clear_panel(_ending_panel)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 5)
	_ending_panel.add_child(content)

	_ending_title_label = Label.new()
	_ending_title_label.text = title_text.to_upper()
	_ending_title_label.add_theme_font_size_override("font_size", 12)
	_ending_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(_ending_title_label)

	_ending_body_label = Label.new()
	_ending_body_label.text = body_text
	_ending_body_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_ending_body_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(_ending_body_label)

	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 5)
	content.add_child(buttons)

	_restart_button = Button.new()
	_restart_button.text = "REINTENTAR"
	_restart_button.custom_minimum_size = Vector2(118.0, 24.0)
	_restart_button.pressed.connect(func() -> void: restart_selected.emit())
	buttons.add_child(_restart_button)

	_menu_button = Button.new()
	_menu_button.text = "MENÚ"
	_menu_button.custom_minimum_size = Vector2(62.0, 24.0)
	_menu_button.pressed.connect(func() -> void: menu_selected.emit())
	buttons.add_child(_menu_button)

	_restart_button.grab_focus()
	_ending_panel.visible = true


func hide_overlays() -> void:
	_ending_panel.visible = false


func _make_hud_panel(parent: Control) -> PanelContainer:
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.025, 0.035, 0.05, 0.57)
	style.set_content_margin_all(4.0)
	panel.add_theme_stylebox_override("panel", style)
	parent.add_child(panel)
	return panel


func _make_center_panel(parent: Control) -> PanelContainer:
	var panel := _make_hud_panel(parent)
	panel.anchor_left = 0.16
	panel.anchor_top = 0.28
	panel.anchor_right = 0.84
	panel.anchor_bottom = 0.72
	return panel


func _clear_panel(panel: PanelContainer) -> void:
	for child in panel.get_children():
		child.queue_free()
