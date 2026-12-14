extends CanvasLayer
class_name TintinGameplayHUD

signal restart_selected
signal menu_selected
signal credits_selected
signal defense_item_selected(defense_id: StringName)

const PIXEL_FONT = preload("res://scenes/Game/Ryhtm-Minigame/PressStart2P-Regular.ttf")
const ALERT_COLOR := Color("#ff514d")
const MESSAGE_COLOR := Color("#ffd166")
const MESSAGE_DURATION := 3.0
const HUD_FONT_SIZE := 7

const COLOR_PANEL_BG := Color("#11151c")
const COLOR_PANEL_BORDER := Color("#55637a")
const COLOR_TEXT := Color("#fff6e8")

var _status_label: Label
var _prompt_label: Label
var _ending_panel: PanelContainer
var _ending_title_label: Label
var _ending_body_label: Label
var _restart_button: Button
var _menu_button: Button
var _inventory_panel: PanelContainer
var _inventory_items_row: HBoxContainer

var _wave_number := 1
var _base_status_text := "OLEADA 1"
var _prompt_text := ""
var _message_text := ""
var _message_time := 0.0
var _escapes_used := 0
var _max_escapes := 3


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
	top_panel.offset_bottom = 34.0

	var status_box := VBoxContainer.new()
	status_box.add_theme_constant_override("separation", 2)
	top_panel.add_child(status_box)

	_status_label = Label.new()
	_status_label.text = "OLEADA 1"
	_status_label.clip_text = true
	_status_label.add_theme_font_size_override("font_size", HUD_FONT_SIZE)
	_status_label.add_theme_color_override("font_color", COLOR_TEXT)
	status_box.add_child(_status_label)

	_prompt_label = Label.new()
	_prompt_label.clip_text = true
	_prompt_label.add_theme_font_size_override("font_size", HUD_FONT_SIZE)
	_prompt_label.add_theme_color_override("font_color", COLOR_TEXT)
	status_box.add_child(_prompt_label)

	_ending_panel = _make_center_panel(overlay)
	_ending_panel.visible = false

	_inventory_panel = _make_hud_panel(overlay)
	_inventory_panel.anchor_left = 0.04
	_inventory_panel.anchor_top = 1.0
	_inventory_panel.anchor_right = 0.96
	_inventory_panel.anchor_bottom = 1.0
	_inventory_panel.offset_top = -42.0
	_inventory_panel.offset_bottom = -6.0
	_inventory_panel.visible = false
	_inventory_items_row = HBoxContainer.new()
	_inventory_items_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_inventory_items_row.add_theme_constant_override("separation", 4)
	_inventory_panel.add_child(_inventory_items_row)


func _process(delta: float) -> void:
	if _message_time <= 0.0:
		return
	_message_time -= delta
	if _message_time <= 0.0:
		_message_text = ""
		_update_prompt_label()


func set_status(
		wave_number: int,
		state_text: String,
		_next_whistle_seconds: float,
		_escapes_used: int = 0,
		_max_escapes: int = 3
	) -> void:
	_wave_number = wave_number
	var state := state_text.to_upper()
	if state.is_empty():
		_base_status_text = "OLEADA %d" % wave_number
	else:
		_base_status_text = "OLEADA %d · %s" % [wave_number, state]
	_status_label.text = _base_status_text


func show_alert(entry_label: String, seconds_left: float) -> void:
	_status_label.text = "OLEADA %d · ¡TINTÍN EN %s! · %ds" % [
		_wave_number,
		entry_label.to_upper(),
		maxi(0, ceili(seconds_left)),
	]
	_status_label.add_theme_color_override("font_color", ALERT_COLOR)


func _escapes_remaining() -> int:
	return maxi(0, _max_escapes - _escapes_used)


func clear_alert() -> void:
	_status_label.text = _base_status_text
	_status_label.remove_theme_color_override("font_color")


func set_interaction_prompt(text: String) -> void:
	_prompt_text = text
	_update_prompt_label()


func set_message(text: String) -> void:
	_message_text = text
	_message_time = MESSAGE_DURATION if not text.is_empty() else 0.0
	_update_prompt_label()


func set_defense_inventory(
		defenses: Array[TintinDefenseDefinition],
		item_counts: Dictionary,
		visible_now: bool
	) -> void:
	for child in _inventory_items_row.get_children():
		child.queue_free()
	var has_items := false
	for defense in defenses:
		var count := int(item_counts.get(defense.defense_id, 0))
		if count <= 0:
			continue
		has_items = true
		var button := Button.new()
		button.text = "%s x%d" % [defense.display_name, count]
		button.tooltip_text = defense.display_name
		button.custom_minimum_size = Vector2(0.0, 24.0)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		# Display-only outside minigames: never wire item use here.
		button.disabled = true
		_inventory_items_row.add_child(button)
	_inventory_panel.visible = visible_now and has_items


func hide_defense_inventory() -> void:
	_inventory_panel.visible = false


func _emit_defense_item_selected(defense_id: StringName) -> void:
	defense_item_selected.emit(defense_id)


func _update_prompt_label() -> void:
	if _prompt_label == null:
		return

	var showing_message := _message_time > 0.0 and not _message_text.is_empty()
	var text := _message_text if showing_message else _prompt_text
	_prompt_label.text = text.to_upper()

	if showing_message:
		_prompt_label.add_theme_color_override("font_color", MESSAGE_COLOR)
	else:
		_prompt_label.remove_theme_color_override("font_color")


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

	var credits_button := Button.new()
	credits_button.text = "CRÉDITOS"
	credits_button.custom_minimum_size = Vector2(80.0, 24.0)
	credits_button.pressed.connect(func() -> void: credits_selected.emit())
	buttons.add_child(credits_button)

	_restart_button.grab_focus()
	_ending_panel.visible = true


func hide_overlays() -> void:
	_ending_panel.visible = false


func _make_hud_panel(parent: Control) -> PanelContainer:
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = COLOR_PANEL_BG
	style.border_color = COLOR_PANEL_BORDER
	style.set_border_width_all(2)
	style.set_content_margin_all(6.0)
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
