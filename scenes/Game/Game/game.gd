extends Node2D

const HOUSE_SCENE := "res://scenes/Game/Game_House/game_house.tscn"
const MAIN_MENU_SCENE := "res://scenes/MainMenu/MainMenu.tscn"
const INVENTORY_PANEL_SCENE := preload("res://scenes/Game/Inventory/inventory_panel.tscn")
const EscapeQTE = preload("res://scenes/Game/Game_House/escape_qte.gd")
const TintinDuelState = preload("res://scenes/Game/Tintin_Duel/tintin_duel.gd")
const DEFAULT_GAMEPLAY_CONFIG: TintinGameplayConfig = preload("res://resources/gameplay/gameplay_config.tres")
const MAX_ESCAPES := 3
## Al volver de la casa el jugador aparece junto a la puerta; este margen evita
## que el área de la puerta lo devuelva a la casa en el mismo instante.
const DOOR_ARM_DELAY := 0.4

@onready var entrance: Area2D = $City/MainHouse_door
@onready var main_character: CharacterBody2D = $Main_Character
@onready var city: CityNightController = $City
@onready var items_root: Node2D = $Items

var _inventory_panel: Node
var _escape_qte: Node
var _defeat_layer: CanvasLayer
var transition_started := false
var _game_state = null
var _door_enabled := false
var _city_forcejeo_active := false
var _near_city_pickups: Dictionary[StringName, TintinInventoryPickup] = {}
var _pickup_prompt: TintinPickupPrompt


func _ready() -> void:
	_game_state = get_node_or_null("/root/GameState")
	entrance.body_entered.connect(_on_entrance_body_entered)
	_inventory_panel = INVENTORY_PANEL_SCENE.instantiate()
	add_child(_inventory_panel)
	_inventory_panel.configure(DEFAULT_GAMEPLAY_CONFIG)
	city.forcejeo_started.connect(_on_city_forcejeo_started)
	_configure_item_pickups()
	_build_pickup_prompt()
	_setup_escape_qte()
	_update_hearts()
	_apply_night_state()
	_arm_door.call_deferred()


func _arm_door() -> void:
	await get_tree().create_timer(DOOR_ARM_DELAY).timeout
	_door_enabled = true


func _configure_item_pickups() -> void:
	if _game_state == null:
		return
	for child in items_root.get_children():
		var pickup := child as TintinInventoryPickup
		if pickup == null:
			continue
		if pickup.respawn_seconds <= 0.0:
			pickup.respawn_seconds = DEFAULT_GAMEPLAY_CONFIG.pickup_respawn_seconds
		pickup.body_entered.connect(_on_city_pickup_body_entered.bind(pickup))
		pickup.body_exited.connect(_on_city_pickup_body_exited.bind(pickup))
		if _game_state.has_collected_pickup(pickup.pickup_id):
			pickup.set_available(false)


func _on_city_pickup_body_entered(body: Node2D, pickup: TintinInventoryPickup) -> void:
	if body != main_character or not pickup.is_available():
		return
	_near_city_pickups[pickup.pickup_id] = pickup
	_refresh_pickup_prompt()


func _on_city_pickup_body_exited(body: Node2D, pickup: TintinInventoryPickup) -> void:
	if body != main_character:
		return
	if _near_city_pickups.erase(pickup.pickup_id):
		_refresh_pickup_prompt()


func _collect_city_pickup() -> bool:
	if (
		_game_state == null
		or transition_started
		or _city_forcejeo_active
		or _defeat_layer != null
	):
		return false
	for pickup in _near_city_pickups.values():
		if not is_instance_valid(pickup):
			_near_city_pickups.erase(pickup.pickup_id)
			continue
		if not pickup.is_available():
			_near_city_pickups.erase(pickup.pickup_id)
			continue
		if not _game_state.collect_pickup(
			pickup.pickup_id, pickup.item_definition.item_id, pickup.respawn_seconds
		):
			push_warning("Could not collect inventory pickup '%s'." % pickup.pickup_id)
			_pickup_prompt.show_confirmation("No se pudo recoger el objeto.")
			return false
		_near_city_pickups.erase(pickup.pickup_id)
		var display_name: String = pickup.item_definition.display_name
		pickup.set_available(false)
		_pickup_prompt.show_confirmation("%s recogido." % display_name)
		return true
	return false


func _on_pickup_input(event: InputEvent) -> bool:
	if not (event is InputEventKey):
		return false
	var key_event := event as InputEventKey
	if not key_event.pressed or key_event.echo:
		return false
	if key_event.physical_keycode != KEY_E:
		return false
	return _collect_city_pickup()


func _build_pickup_prompt() -> void:
	_pickup_prompt = TintinPickupPrompt.new()
	_pickup_prompt.name = "PickupPromptLayer"
	add_child(_pickup_prompt)


func _refresh_pickup_prompt() -> void:
	if _pickup_prompt == null:
		return
	for pickup in _near_city_pickups.values():
		if not is_instance_valid(pickup) or not pickup.is_available():
			continue
		_pickup_prompt.show_prompt("E: recoger %s" % pickup.item_definition.display_name)
		return
	_pickup_prompt.hide_prompt()


func _is_night() -> bool:
	return bool(_game_state.is_night) if _game_state != null else false


func _set_spawn_at_house_exit(value: bool) -> void:
	if _game_state != null:
		_game_state.spawn_at_house_exit = value


func _apply_night_state() -> void:
	if not _is_night():
		_set_spawn_at_house_exit(false)
		city.activate_day()
		return

	if bool(_game_state.spawn_at_house_exit):
		main_character.global_position = city.get_house_exit_position()
		_set_spawn_at_house_exit(false)
	city.activate_night(main_character)


func _unhandled_input(event: InputEvent) -> void:
	if _on_pickup_input(event):
		get_viewport().set_input_as_handled()


func _on_entrance_body_entered(body: Node2D) -> void:
	if body != main_character or transition_started or not _door_enabled:
		return

	transition_started = true
	call_deferred("_change_to_house")


func _change_to_house() -> void:
	var error := get_tree().change_scene_to_file(HOUSE_SCENE)
	if error != OK:
		transition_started = false
		push_error("Could not change to the house scene: %s" % error)


func _setup_escape_qte() -> void:
	var qte_layer := CanvasLayer.new()
	qte_layer.name = "CityEscapeQTELayer"
	qte_layer.layer = 30
	add_child(qte_layer)

	_escape_qte = EscapeQTE.new()
	_escape_qte.name = "CityEscapeQTE"
	qte_layer.add_child(_escape_qte)
	_escape_qte.connect("escape_finished", _on_city_escape_finished)


func _on_city_forcejeo_started() -> void:
	if _city_forcejeo_active:
		return
	_city_forcejeo_active = true
	if _pickup_prompt != null:
		_pickup_prompt.hide_prompt()
	main_character.set_physics_process(false)
	if _escape_count() >= MAX_ESCAPES:
		_show_city_defeat()
		return
	_escape_qte.call("start_escape", _escape_count(), MAX_ESCAPES, DEFAULT_GAMEPLAY_CONFIG)


func _on_city_escape_finished(success: bool) -> void:
	if not _city_forcejeo_active:
		return
	if not success:
		_show_city_defeat()
		return

	if _game_state != null:
		_game_state.set("escape_count", _escape_count() + 1)
	_update_hearts()
	_city_forcejeo_active = false
	city.resolve_forcejeo(true)
	main_character.set_physics_process(true)
	_refresh_pickup_prompt()


func _escape_count() -> int:
	return int(_game_state.get("escape_count")) if _game_state != null else 0


func _update_hearts() -> void:
	var hearts := get_node_or_null("/root/BarraCorazones")
	if hearts != null:
		hearts.call("actualizar_forcejeos", MAX_ESCAPES - _escape_count(), MAX_ESCAPES)


func _show_city_defeat() -> void:
	main_character.set_physics_process(false)
	if _defeat_layer != null:
		return

	_defeat_layer = CanvasLayer.new()
	_defeat_layer.name = "CityDefeatLayer"
	_defeat_layer.layer = 40
	add_child(_defeat_layer)

	var overlay := ColorRect.new()
	overlay.color = Color(0.0, 0.0, 0.0, 0.78)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_defeat_layer.add_child(overlay)

	var panel := PanelContainer.new()
	panel.anchor_left = 0.5
	panel.anchor_top = 0.5
	panel.anchor_right = 0.5
	panel.anchor_bottom = 0.5
	panel.offset_left = -170.0
	panel.offset_top = -76.0
	panel.offset_right = 170.0
	panel.offset_bottom = 76.0
	overlay.add_child(panel)

	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 10)
	panel.add_child(content)

	var title := Label.new()
	title.text = "¡TINTÍN TE ATRAPÓ!"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(title)

	var message := Label.new()
	message.text = (
		"No te quedan más forcejeos."
		if _escape_count() >= MAX_ESCAPES
		else "Fallaste el forcejeo."
	)
	message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(message)

	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 8)
	content.add_child(buttons)

	var retry_button := Button.new()
	retry_button.text = "REINTENTAR"
	retry_button.pressed.connect(_restart_city)
	buttons.add_child(retry_button)

	var menu_button := Button.new()
	menu_button.text = "MENÚ"
	menu_button.pressed.connect(_return_to_main_menu)
	buttons.add_child(menu_button)
	retry_button.grab_focus()


func _restart_city() -> void:
	get_tree().paused = false
	if _game_state != null:
		_game_state.set("escape_count", 0)
		_game_state.set("spawn_at_house_exit", false)
	_reset_wave_progress()
	var hearts := get_node_or_null("/root/BarraCorazones")
	if hearts != null:
		hearts.call("reiniciar_forcejeos")
	get_tree().change_scene_to_file(HOUSE_SCENE)


func _reset_wave_progress() -> void:
	TintinDuelState.entry_point = &"second_window"
	TintinDuelState.last_entry_point = &""
	TintinDuelState.wave_number = 1
	TintinDuelState.last_result = &""
	TintinDuelState.next_wave = 1
	TintinDuelState.cleared_wave = 0


func _return_to_main_menu() -> void:
	get_tree().paused = false
	if _game_state != null:
		_game_state.reset()
	var hearts := get_node_or_null("/root/BarraCorazones")
	if hearts != null:
		hearts.call("reiniciar_forcejeos")
	get_tree().change_scene_to_file(MAIN_MENU_SCENE)
