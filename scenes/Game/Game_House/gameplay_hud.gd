extends CanvasLayer
class_name TintinGameplayHUD

signal defense_selected(defense_id: StringName)
signal whistle_back_selected
signal book_selected
signal upgrade_selected(upgrade_id: StringName)
signal restart_selected

var _status_label: Label
var _meter_label: Label
var _window_status_label: Label
var _message_label: Label
var _interaction_label: Label
var _cue_labels: Dictionary[StringName, Label] = {}
var _defense_row: HBoxContainer
var _book_panel: PanelContainer
var _upgrade_panel: PanelContainer
var _ending_panel: PanelContainer
var _book_button: Button
var _whistle_button: Button
var _window_open := false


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
	top_panel.offset_bottom = 90.0
	overlay.add_child(top_panel)

	var status_box := VBoxContainer.new()
	top_panel.add_child(status_box)
	_status_label = Label.new()
	_status_label.text = "Noche 00:00 | Oleada 0"
	status_box.add_child(_status_label)
	var cue_row := HBoxContainer.new()
	cue_row.name = "EntryCues"
	status_box.add_child(cue_row)
	for cue in [
		[&"woods", "Woods", "Bosque"],
		[&"window", "Window", "Ventana"],
		[&"front_door", "FrontDoor", "Puerta"],
		[&"chimney", "Chimney", "Chimenea"],
	]:
		var cue_label := Label.new()
		cue_label.name = cue[1]
		cue_row.add_child(cue_label)
		_cue_labels[cue[0]] = cue_label
	set_entry_cue(&"woods")

	_meter_label = Label.new()
	_meter_label.text = "Acecho 60/100 | Encanto 0/100"
	status_box.add_child(_meter_label)
	_window_status_label = Label.new()
	status_box.add_child(_window_status_label)
	_message_label = Label.new()
	_message_label.text = "Explora la casa y prepara una defensa."
	status_box.add_child(_message_label)

	var bottom_panel := PanelContainer.new()
	bottom_panel.anchor_top = 1.0
	bottom_panel.anchor_right = 1.0
	bottom_panel.anchor_bottom = 1.0
	bottom_panel.offset_left = 8.0
	bottom_panel.offset_top = -96.0
	bottom_panel.offset_right = -8.0
	bottom_panel.offset_bottom = -8.0
	overlay.add_child(bottom_panel)

	var action_box := VBoxContainer.new()
	bottom_panel.add_child(action_box)
	_interaction_label = Label.new()
	_interaction_label.text = "Acércate a una defensa y presiona E."
	action_box.add_child(_interaction_label)
	_defense_row = HBoxContainer.new()
	action_box.add_child(_defense_row)
	var action_row := HBoxContainer.new()
	action_box.add_child(action_row)

	_whistle_button = _make_button(action_row, "Responder", Callable(self, "_on_whistle_pressed"))
	_book_button = _make_button(action_row, "Libro", Callable(self, "_on_book_pressed"))

	_book_panel = _make_center_panel(overlay)
	_book_panel.visible = false
	_upgrade_panel = _make_center_panel(overlay)
	_upgrade_panel.visible = false
	_ending_panel = _make_center_panel(overlay)
	_ending_panel.visible = false


func set_status(
		remaining_seconds: float,
		wave_number: int,
		state_name: String,
		stalking: float,
		stalking_max: float,
		charm: float,
		charm_max: float
	) -> void:
	var total_seconds := maxi(0, ceili(remaining_seconds))
	var minutes := floori(total_seconds / 60.0)
	var seconds := total_seconds % 60
	_status_label.text = "Noche %02d:%02d | Oleada %d | %s" % [
		minutes,
		seconds,
		wave_number,
		state_name,
	]
	_meter_label.text = "Acecho %d/%d | Encanto %d/%d" % [
		roundi(stalking),
		roundi(stalking_max),
		roundi(charm),
		roundi(charm_max),
	]


func set_entry_cue(entry_point: StringName, is_decoy: bool = false) -> void:
	for cue_id in _cue_labels:
		var marker := "[ ]"
		if cue_id == &"woods" and entry_point == &"woods":
			marker = "[~]"
		elif cue_id == entry_point:
			marker = "[?]" if is_decoy else "[!]"
		_cue_labels[cue_id].text = "%s %s" % [marker, _cue_name(cue_id)]


func set_interaction_prompt(text: String) -> void:
	_interaction_label.text = text


func set_window_open(is_open: bool) -> void:
	_window_open = is_open
	_window_status_label.text = "Ventana: abierta" if _window_open else "Ventana: cerrada"


func set_whistle_available(is_available: bool) -> void:
	_whistle_button.disabled = not is_available


func set_noncombat_actions_available(is_available: bool) -> void:
	_book_button.disabled = not is_available


func set_defenses(
		defenses: Array[TintinDefenseDefinition],
		usable_defense_id: StringName
	) -> void:
	for child in _defense_row.get_children():
		child.queue_free()
	for defense in defenses:
		var button := Button.new()
		button.text = _defense_label(defense.defense_id)
		button.disabled = defense.defense_id != usable_defense_id
		button.custom_minimum_size = Vector2(112.0, 30.0)
		button.pressed.connect(func() -> void: defense_selected.emit(defense.defense_id))
		_defense_row.add_child(button)


func set_message(text: String) -> void:
	_message_label.text = text


func show_book(woods_ear_level: int, steady_resolve_level: int, unlocked_defenses: Array[String]) -> void:
	_clear_panel(_book_panel)
	var content := VBoxContainer.new()
	_book_panel.add_child(content)
	var title := Label.new()
	title.text = "El libro del abuelo"
	content.add_child(title)
	var details := Label.new()
	details.text = "Oído del monte: nivel %d\nTemple: nivel %d\nDefensas: %s" % [
		woods_ear_level,
		steady_resolve_level,
		", ".join(unlocked_defenses),
	]
	content.add_child(details)
	var close_button := _make_button(content, "Cerrar", Callable(self, "_close_book"))
	close_button.focus_mode = Control.FOCUS_ALL
	_book_panel.visible = true
	_upgrade_panel.visible = false
	_ending_panel.visible = false


func show_upgrade_choices(woods_ear_level: int, steady_resolve_level: int) -> void:
	_clear_panel(_upgrade_panel)
	var content := VBoxContainer.new()
	_upgrade_panel.add_child(content)
	var title := Label.new()
	title.text = "Elige un detalle del libro"
	content.add_child(title)
	var woods_button := _make_button(
		content,
		"Oído del monte, nivel %d" % (woods_ear_level + 1),
		Callable(self, "_select_woods_ear")
	)
	var resolve_button := _make_button(
		content,
		"Temple, nivel %d" % (steady_resolve_level + 1),
		Callable(self, "_select_steady_resolve")
	)
	woods_button.focus_mode = Control.FOCUS_ALL
	resolve_button.focus_mode = Control.FOCUS_ALL
	_upgrade_panel.visible = true
	_book_panel.visible = false
	_ending_panel.visible = false


func show_ending(title_text: String, body_text: String) -> void:
	_clear_panel(_ending_panel)
	var content := VBoxContainer.new()
	_ending_panel.add_child(content)
	var title := Label.new()
	title.text = title_text
	content.add_child(title)
	var body := Label.new()
	body.text = body_text
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(body)
	var restart_button := _make_button(content, "Nueva noche", Callable(self, "_on_restart_pressed"))
	restart_button.focus_mode = Control.FOCUS_ALL
	_ending_panel.visible = true
	_book_panel.visible = false
	_upgrade_panel.visible = false


func hide_overlays() -> void:
	_book_panel.visible = false
	_upgrade_panel.visible = false
	_ending_panel.visible = false


func _make_center_panel(parent: Control) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.anchor_left = 0.12
	panel.anchor_top = 0.25
	panel.anchor_right = 0.88
	panel.anchor_bottom = 0.75
	panel.offset_left = 0.0
	panel.offset_top = 0.0
	panel.offset_right = 0.0
	panel.offset_bottom = 0.0
	parent.add_child(panel)
	return panel


func _make_button(parent: Node, title: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = title
	button.custom_minimum_size = Vector2(112.0, 30.0)
	button.pressed.connect(callback)
	parent.add_child(button)
	return button


func _clear_panel(panel: PanelContainer) -> void:
	for child in panel.get_children():
		child.queue_free()


func _defense_label(defense_id: StringName) -> String:
	match defense_id:
		&"guitar":
			return "Guitarra"
		&"mirror":
			return "Espejo"
		&"rice_seeds":
			return "Arroz"
		_:
			return str(defense_id)


func _cue_name(cue_id: StringName) -> String:
	match cue_id:
		&"woods":
			return "Bosque"
		&"window":
			return "Ventana"
		&"front_door":
			return "Puerta"
		&"chimney":
			return "Chimenea"
		_:
			return str(cue_id)


func _on_whistle_pressed() -> void:
	whistle_back_selected.emit()


func _on_book_pressed() -> void:
	book_selected.emit()


func _select_woods_ear() -> void:
	upgrade_selected.emit(&"woods_ear")


func _select_steady_resolve() -> void:
	upgrade_selected.emit(&"steady_resolve")


func _close_book() -> void:
	_book_panel.visible = false


func _on_restart_pressed() -> void:
	restart_selected.emit()
