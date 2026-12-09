extends Node2D

const TintinController = preload("res://scenes/characters/El_Tintin/tintin.gd")
const TintinCombatControllerScript = preload("res://scenes/Game/Game_House/combat_controller.gd")
const INVENTORY_PANEL_SCENE := preload("res://scenes/Game/Inventory/inventory_panel.tscn")
const HOUSE_SCENE := "res://scenes/Game/Game_House/game_house.tscn"
const MAIN_MENU_SCENE := "res://scenes/MainMenu/MainMenu.tscn"

static var entry_point: StringName = &"window"
static var last_entry_point: StringName = &""
static var wave_number: int = 1
static var last_result: StringName = &""
static var next_wave: int = 1
static var cleared_wave: int = 0

@export var gameplay_config: TintinGameplayConfig = preload("res://resources/gameplay/gameplay_config.tres")

@onready var _tintin: TintinController = $Tintin

var _rng := RandomNumberGenerator.new()
var _combat
var _game_state: Node
var _inventory_panel: Node
var _available_defenses: Array[TintinDefenseDefinition] = []
var _combat_finished := false

var _title_label: Label
var _wave_label: Label
var _tintin_bar: ProgressBar
var _tintin_value: Label
var _player_bar: ProgressBar
var _player_value: Label
var _log_label: Label
var _defense_row: HBoxContainer
var _hint_label: Label
var _result_panel: PanelContainer
var _result_title: Label
var _result_body: Label
var _result_buttons: HBoxContainer


func _ready() -> void:
	_rng.randomize()
	_build_ui()
	_game_state = get_node_or_null("/root/GameState")
	if _game_state == null:
		push_error("GameState is required to use defense items.")

	_tintin.configure(gameplay_config, _rng)
	_tintin.reset_for_new_run(gameplay_config, _rng)

	_combat = TintinCombatControllerScript.new()
	add_child(_combat)
	_combat.configure(_tintin, gameplay_config, _rng)
	_combat.stats_changed.connect(_on_stats_changed)
	_combat.combat_log.connect(_on_combat_log)
	_combat.encounter_started.connect(_on_encounter_started)
	_combat.encounter_finished.connect(_on_encounter_finished)
	_combat.reset_for_new_run(_rng)

	_refresh_available_defenses()
	_build_defense_buttons()

	_inventory_panel = INVENTORY_PANEL_SCENE.instantiate()
	add_child(_inventory_panel)
	_inventory_panel.configure(
		gameplay_config,
		Callable(self, "can_use_inventory_item"),
		Callable(self, "_use_defense")
	)

	_title_label.text = "Defiende %s" % _entry_label()
	_wave_label.text = "Oleada %d" % wave_number
	_update_stats(
		gameplay_config.initial_charm,
		gameplay_config.maximum_charm,
		gameplay_config.initial_stalking,
		gameplay_config.maximum_stalking
	)
	_tintin.start_stalking(entry_point, true)


func _build_ui() -> void:
	var canvas := CanvasLayer.new()
	add_child(canvas)

	var overlay := Control.new()
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	canvas.add_child(overlay)

	var top_panel := PanelContainer.new()
	top_panel.anchor_right = 1.0
	top_panel.offset_left = 8.0
	top_panel.offset_top = 8.0
	top_panel.offset_right = -8.0
	top_panel.offset_bottom = 100.0
	overlay.add_child(top_panel)

	var top_box := VBoxContainer.new()
	top_box.add_theme_constant_override("separation", 2)
	top_panel.add_child(top_box)

	var title_row := HBoxContainer.new()
	top_box.add_child(title_row)
	_title_label = Label.new()
	_title_label.add_theme_font_size_override("font_size", 20)
	_title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_row.add_child(_title_label)
	_wave_label = Label.new()
	_wave_label.add_theme_font_size_override("font_size", 14)
	title_row.add_child(_wave_label)

	var tintin_row := HBoxContainer.new()
	top_box.add_child(tintin_row)
	var tintin_name := Label.new()
	tintin_name.text = "Tintín"
	tintin_name.custom_minimum_size = Vector2(58.0, 0.0)
	tintin_row.add_child(tintin_name)
	_tintin_bar = ProgressBar.new()
	_tintin_bar.show_percentage = false
	_tintin_bar.custom_minimum_size = Vector2(0.0, 14.0)
	_tintin_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tintin_row.add_child(_tintin_bar)
	_tintin_value = Label.new()
	_tintin_value.custom_minimum_size = Vector2(112.0, 0.0)
	_tintin_value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	tintin_row.add_child(_tintin_value)

	var player_row := HBoxContainer.new()
	top_box.add_child(player_row)
	var player_name := Label.new()
	player_name.text = "Tú"
	player_name.custom_minimum_size = Vector2(58.0, 0.0)
	player_row.add_child(player_name)
	_player_bar = ProgressBar.new()
	_player_bar.show_percentage = false
	_player_bar.custom_minimum_size = Vector2(0.0, 14.0)
	_player_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	player_row.add_child(_player_bar)
	_player_value = Label.new()
	_player_value.custom_minimum_size = Vector2(112.0, 0.0)
	_player_value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	player_row.add_child(_player_value)

	var log_panel := PanelContainer.new()
	log_panel.anchor_left = 0.04
	log_panel.anchor_top = 0.56
	log_panel.anchor_right = 0.96
	log_panel.anchor_bottom = 0.69
	overlay.add_child(log_panel)
	_log_label = Label.new()
	_log_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_log_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_log_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	log_panel.add_child(_log_label)

	var bottom_panel := PanelContainer.new()
	bottom_panel.anchor_top = 1.0
	bottom_panel.anchor_right = 1.0
	bottom_panel.anchor_bottom = 1.0
	bottom_panel.offset_left = 8.0
	bottom_panel.offset_top = -76.0
	bottom_panel.offset_right = -8.0
	bottom_panel.offset_bottom = -8.0
	overlay.add_child(bottom_panel)

	var bottom_box := VBoxContainer.new()
	bottom_box.add_theme_constant_override("separation", 3)
	bottom_panel.add_child(bottom_box)
	_defense_row = HBoxContainer.new()
	_defense_row.alignment = BoxContainer.ALIGNMENT_CENTER
	bottom_box.add_child(_defense_row)
	_hint_label = Label.new()
	_hint_label.text = "Elige una defensa. Tintín actuará después."
	_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint_label.add_theme_font_size_override("font_size", 12)
	bottom_box.add_child(_hint_label)

	_result_panel = PanelContainer.new()
	_result_panel.anchor_left = 0.12
	_result_panel.anchor_top = 0.22
	_result_panel.anchor_right = 0.88
	_result_panel.anchor_bottom = 0.78
	_result_panel.visible = false
	overlay.add_child(_result_panel)

	var result_box := VBoxContainer.new()
	result_box.add_theme_constant_override("separation", 8)
	_result_panel.add_child(result_box)
	_result_title = Label.new()
	_result_title.add_theme_font_size_override("font_size", 22)
	_result_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	result_box.add_child(_result_title)
	_result_body = Label.new()
	_result_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_result_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	result_box.add_child(_result_body)
	_result_buttons = HBoxContainer.new()
	_result_buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	result_box.add_child(_result_buttons)


func _build_defense_buttons() -> void:
	for child in _defense_row.get_children():
		child.queue_free()
	for defense in _available_defenses:
		var button := Button.new()
		button.text = "%s (%d)" % [
			defense.display_name,
			_game_state.get_item_count(defense.defense_id),
		]
		button.tooltip_text = _defense_description(defense)
		button.custom_minimum_size = Vector2(136.0, 34.0)
		button.disabled = _combat_finished
		button.pressed.connect(_use_defense.bind(defense.defense_id))
		_defense_row.add_child(button)
	if _available_defenses.is_empty():
		_hint_label.text = "No tienes objetos. Recógelos en la casa."
	else:
		_hint_label.text = "Elige una defensa. Tintín actuará después."


func _refresh_available_defenses() -> void:
	_available_defenses.clear()
	if _game_state == null:
		return
	for defense in _combat.get_available_defenses(999, true):
		if _game_state.get_item_count(defense.defense_id) > 0:
			_available_defenses.append(defense)


func can_use_inventory_item(defense_id: StringName) -> bool:
	if _combat_finished or _combat == null or _game_state == null:
		return false
	return (
		_combat.is_player_turn()
		and _game_state.get_item_count(defense_id) > 0
		and _find_available_defense(defense_id) != null
	)


func _use_defense(defense_id: StringName) -> bool:
	if _combat_finished or _combat == null:
		return false
	if _game_state == null or _game_state.get_item_count(defense_id) <= 0:
		_hint_label.text = "No tienes ese objeto."
		return false
	if not _combat.use_defense(defense_id, 999, true):
		_hint_label.text = "Esa defensa no se puede usar ahora."
		return false
	if not _game_state.consume_item(defense_id):
		push_error("Could not consume defense item '%s' after successful use." % defense_id)
		return false
	_refresh_available_defenses()
	_build_defense_buttons()
	return true


func _find_available_defense(defense_id: StringName) -> TintinDefenseDefinition:
	for defense in _available_defenses:
		if defense.defense_id == defense_id:
			return defense
	return null


func _on_stats_changed(
		charm: float,
		charm_max: float,
		stalking: float,
		stalking_max: float
	) -> void:
	_update_stats(charm, charm_max, stalking, stalking_max)


func _update_stats(
		charm: float,
		charm_max: float,
		stalking: float,
		stalking_max: float
	) -> void:
	_tintin_bar.max_value = stalking_max
	_tintin_bar.value = stalking
	_tintin_value.text = "Acecho %d/%d" % [roundi(stalking), roundi(stalking_max)]
	_player_bar.max_value = charm_max
	_player_bar.value = charm
	_player_value.text = "Encanto %d/%d" % [roundi(charm), roundi(charm_max)]


func _on_combat_log(message: String) -> void:
	_log_label.text = message


func _on_encounter_started(_entry: StringName) -> void:
	_title_label.text = "Defiende %s" % _entry_label()
	_hint_label.text = "Elige una defensa. Tintín actuará después."


func _on_encounter_finished(victory: bool) -> void:
	if _combat_finished:
		return
	_combat_finished = true
	for child in _defense_row.get_children():
		if child is Button:
			(child as Button).disabled = true

	if victory:
		last_result = &"victory"
		cleared_wave = wave_number
		next_wave = wave_number + 1
		var title := (
			"¡Has ganado la primera oleada!"
			if wave_number <= 1
			else "¡Has ganado la oleada %d!" % wave_number
		)
		_show_result(title, "Tintín huye de la casa. Prepárate para la siguiente oleada.", true)
	else:
		last_result = &"defeat"
		_show_result("Has perdido", "El Tintín te ha vencido. Fin del juego.", false)


func _show_result(title_text: String, body_text: String, victory: bool) -> void:
	_result_title.text = title_text
	_result_body.text = body_text
	for child in _result_buttons.get_children():
		child.queue_free()

	if victory:
		var continue_button := Button.new()
		continue_button.text = "Continuar"
		continue_button.custom_minimum_size = Vector2(130.0, 34.0)
		continue_button.pressed.connect(_on_continue_pressed)
		_result_buttons.add_child(continue_button)
		continue_button.grab_focus()
	else:
		var retry_button := Button.new()
		retry_button.text = "Reintentar"
		retry_button.custom_minimum_size = Vector2(130.0, 34.0)
		retry_button.pressed.connect(_on_retry_pressed)
		_result_buttons.add_child(retry_button)
		var menu_button := Button.new()
		menu_button.text = "Menú"
		menu_button.custom_minimum_size = Vector2(100.0, 34.0)
		menu_button.pressed.connect(_on_menu_pressed)
		_result_buttons.add_child(menu_button)
		retry_button.grab_focus()

	_result_panel.visible = true


func _on_continue_pressed() -> void:
	get_tree().change_scene_to_file(HOUSE_SCENE)


func _on_retry_pressed() -> void:
	_reset_session()
	get_tree().change_scene_to_file(HOUSE_SCENE)


func _on_menu_pressed() -> void:
	_reset_session()
	get_tree().change_scene_to_file(MAIN_MENU_SCENE)


func _reset_session() -> void:
	last_result = &""
	entry_point = &"window"
	last_entry_point = &""
	wave_number = 1
	next_wave = 1
	cleared_wave = 0
	var state := get_node_or_null("/root/GameState")
	if state != null:
		state.clear_inventory()


func _entry_label() -> String:
	match entry_point:
		&"window":
			return "la ventana"
		&"chimney":
			return "la chimenea"
		_:
			return str(entry_point)


func _defense_description(defense: TintinDefenseDefinition) -> String:
	var parts: Array[String] = []
	if defense.stalking_reduction > 0.0:
		parts.append("Acecho -%d" % roundi(defense.stalking_reduction))
	if defense.prevents_next_enemy_attack:
		parts.append("evita el próximo ataque")
	if defense.is_light_defense:
		parts.append("reduce el daño recibido")
	if defense.suppressed_enemy_turns > 0:
		parts.append("aturde %d turnos" % defense.suppressed_enemy_turns)
	return ", ".join(parts)
