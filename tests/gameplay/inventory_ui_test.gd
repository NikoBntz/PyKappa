extends SceneTree

const BATTLE_SCENE := preload("res://scenes/Game/Ryhtm-Minigame/TintinBattle.tscn")
const DODGE_SCENE := preload("res://scenes/Game/Dodge-Minigame/ChimneyDodge.tscn")
const HIT_CIRCLE_SCENE := preload("res://scenes/Game/Ryhtm-Minigame/HitCircle.tscn")
const INVENTORY_PANEL_SCENE := preload("res://scenes/Game/Inventory/inventory_panel.tscn")
const HOUSE_SCENE := preload("res://scenes/Game/Game_House/game_house.tscn")
const CITY_SCENE := preload("res://scenes/Game/Game/game.tscn")
const DUEL_SCENE := preload("res://scenes/Game/Tintin_Duel/tintin_duel.tscn")
const GAME_STATE_SCRIPT := preload("res://GameState.gd")
const GAME_DATA_SCRIPT := preload("res://scripts/game_data.gd")
const DEFAULT_CONFIG: TintinGameplayConfig = preload("res://resources/gameplay/gameplay_config.tres")

const RHYTHM_ITEM: StringName = &"timing_tea"
const DODGE_ITEM: StringName = &"pocket_umbrella"
const HEAL_ITEM: StringName = &"sweet_bread"
const HOLY_WATER_ITEM: StringName = &"holy_water"
const GARLIC_ITEM: StringName = &"garlic"
const CRUCIFIX_ITEM: StringName = &"crucifix"

var _failures := 0
var _game_state: Node


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_game_state = root.get_node_or_null("GameState")
	if _game_state == null:
		_game_state = GAME_STATE_SCRIPT.new()
		_game_state.name = "GameState"
		root.add_child(_game_state)
	_game_state.reset()
	var game_data := root.get_node_or_null("GameData")
	if game_data == null:
		game_data = GAME_DATA_SCRIPT.new()
		game_data.name = "GameData"
		root.add_child(game_data)
	game_data.set("intro_completed", true)

	var items := _get_minigame_items()
	if items.is_empty():
		_finish()
		return

	await _test_inventory_list()
	await _test_inventory_slots()
	await _test_item_descriptions()
	await _test_inventory_tooltip()
	await _test_house_pickups_and_no_house_use()
	await _test_city_pickups_and_prompt()
	await _test_pickup_respawn()
	await _test_duel_panel_view_only()
	await _test_rhythm_items(items)
	await _test_dodge_items(items)
	await _test_row_keyboard_shortcuts(items)
	await _test_new_rhythm_items(items)
	await _test_new_dodge_items(items)
	_finish()


func _test_inventory_list() -> void:
	_game_state.reset()
	_game_state.add_item(RHYTHM_ITEM, 2)
	var panel := INVENTORY_PANEL_SCENE.instantiate()
	root.add_child(panel)
	panel.configure(DEFAULT_CONFIG)
	await process_frame

	_check(panel._item_rows.has(RHYTHM_ITEM), "Inventory should list new minigame items.")
	_check(
		panel._item_rows.has(HOLY_WATER_ITEM)
		and panel._item_rows.has(GARLIC_ITEM)
		and panel._item_rows.has(CRUCIFIX_ITEM),
		"Inventory should list holy water, garlic, and crucifix."
	)
	_check(
		not panel._item_rows.has(&"guitar")
		and not panel._item_rows.has(&"mirror")
		and not panel._item_rows.has(&"rice_seeds"),
		"Inventory should not list the replaced defense items."
	)
	var count_label := panel._item_rows[RHYTHM_ITEM].find_child("Count", true, false) as Label
	_check(
		count_label != null and count_label.text == "2",
		"Inventory should display the current minigame item stock."
	)
	_check(
		panel._item_rows[RHYTHM_ITEM].find_child("UseButton", true, false) == null,
		"Inventory cards should not expose a use button outside minigames."
	)
	panel.queue_free()
	await create_timer(0.05).timeout


func _test_inventory_slots() -> void:
	_game_state.reset()
	_game_state.add_item(RHYTHM_ITEM, 2)

	var panel := INVENTORY_PANEL_SCENE.instantiate()
	root.add_child(panel)
	panel.configure(DEFAULT_CONFIG)
	await process_frame

	var card: Control = panel._item_rows.get(RHYTHM_ITEM)
	_check(card != null, "Each configured item should render a slot card.")
	if card != null:
		_check(
			card.find_child("Slot", true, false) != null,
			"Each item card should frame an icon slot."
		)
		var icon_rect := card.find_child("Icon", true, false) as TextureRect
		_check(
			icon_rect != null and icon_rect.texture != null,
			"Assigned item sprites should render inside the slot."
		)
		_check(
			card.find_child("IconPlaceholder", true, false) == null,
			"Items with a sprite should not render a placeholder."
		)
	var empty_card: Control = panel._item_rows.get(HEAL_ITEM)
	_check(empty_card != null, "Unowned items should keep their slot.")
	if empty_card != null:
		_check(
			empty_card.modulate.a < 1.0,
			"Unowned item slots should render dimmed."
		)
	panel.queue_free()
	await create_timer(0.05).timeout

	var placeholder_config: TintinGameplayConfig = DEFAULT_CONFIG.duplicate(true)
	var placeholder_item := (
		placeholder_config.minigame_items[0].duplicate() as TintinMinigameItemDefinition
	)
	placeholder_item.icon = null
	placeholder_config.minigame_items[0] = placeholder_item
	var placeholder_panel := INVENTORY_PANEL_SCENE.instantiate()
	root.add_child(placeholder_panel)
	placeholder_panel.configure(placeholder_config)
	await process_frame

	var placeholder_card: Control = placeholder_panel._item_rows.get(placeholder_item.item_id)
	_check(placeholder_card != null, "Configured items should render a card without a sprite.")
	if placeholder_card != null:
		_check(
			placeholder_card.find_child("IconPlaceholder", true, false) != null,
			"Items without a sprite should render a placeholder in the slot."
		)
	placeholder_panel.queue_free()
	await create_timer(0.05).timeout

	var config: TintinGameplayConfig = DEFAULT_CONFIG.duplicate(true)
	var icon := ImageTexture.create_from_image(Image.create(8, 8, false, Image.FORMAT_RGBA8))
	var icon_item := config.minigame_items[0].duplicate() as TintinMinigameItemDefinition
	icon_item.icon = icon
	config.minigame_items[0] = icon_item
	var icon_panel := INVENTORY_PANEL_SCENE.instantiate()
	root.add_child(icon_panel)
	icon_panel.configure(config)
	await process_frame

	var icon_card: Control = icon_panel._item_rows.get(icon_item.item_id)
	_check(icon_card != null, "Configured items should render a slot card.")
	if icon_card != null:
		var icon_rect := icon_card.find_child("Icon", true, false) as TextureRect
		_check(
			icon_rect != null and icon_rect.texture != null,
			"Assigned item sprites should render inside the slot."
		)
	icon_panel.queue_free()
	await create_timer(0.05).timeout


func _test_item_descriptions() -> void:
	var tea := _find_item(RHYTHM_ITEM)
	_check(tea != null, "The timing tea item should be configured.")
	if tea != null:
		_check(tea.get_target_label() == "Ritmo", "The tea should target rhythm play.")
		_check(
			tea.get_effect_description() == "Amplía la ventana de acierto de la nota activa en +0.8 s.",
			"The tea tooltip should describe its timing grace with one decimal place."
		)
	var umbrella := _find_item(DODGE_ITEM)
	if umbrella != null:
		_check(umbrella.get_target_label() == "Esquiva", "The umbrella should target dodge play.")
		_check(
			umbrella.get_effect_description() == "Bloquea el siguiente golpe recibido.",
			"The umbrella tooltip should describe its one-hit shield."
		)
	var bread := _find_item(HEAL_ITEM)
	if bread != null:
		_check(
			bread.get_effect_description() == "Recupera 20 de vida.",
			"The bread tooltip should describe its healing as a whole number."
		)
	var garlic := _find_item(GARLIC_ITEM)
	if garlic != null:
		_check(
			garlic.get_effect_description() == "Elimina el proyectil más cercano.",
			"Garlic should describe its dodge-only clear."
		)
	var water := _find_item(HOLY_WATER_ITEM)
	if water != null:
		_check(
			water.get_target_label() == "Ritmo y esquiva",
			"Holy water should target both minigames."
		)
		_check(
			water.get_effect_description() == "Elimina todas las trampas y proyectiles en pantalla.",
			"Holy water tooltip should describe a full-screen clear."
		)
	var crucifix := _find_item(CRUCIFIX_ITEM)
	if crucifix != null:
		_check(
			crucifix.get_effect_description() == "Daña a Tintín con 15 de daño.",
			"The crucifix tooltip should describe its damage."
		)


func _test_inventory_tooltip() -> void:
	_game_state.reset()
	_game_state.add_item(RHYTHM_ITEM, 2)
	var panel := INVENTORY_PANEL_SCENE.instantiate()
	root.add_child(panel)
	panel.configure(DEFAULT_CONFIG)
	await process_frame
	panel.open_inventory()
	await process_frame

	var card: Control = panel._item_rows.get(RHYTHM_ITEM)
	_check(card != null, "The tooltip test needs the rhythm item card.")
	if card == null:
		panel.close_inventory()
		panel.queue_free()
		await create_timer(0.05).timeout
		return

	_check(
		card.find_child("UseButton", true, false) == null,
		"The inventory card should not expose a use button."
	)
	card.grab_focus()
	panel._update_tooltip()
	_check(panel._tooltip.visible, "Focusing an item card should show the effect tooltip.")
	_check(panel._tooltip_title.text == "Té", "The tooltip should show the item name.")
	_check(
		"+0.8 s" in panel._tooltip_effect.text,
		"The tooltip should describe the item effect."
	)
	_check(panel._tooltip_target.text == "Ritmo", "The tooltip should show the item target.")
	_check(
		panel._tooltip_count.text == "Tienes: 2",
		"The tooltip should show the current stock."
	)

	panel._close_button.grab_focus()
	panel._update_tooltip()
	_check(
		not panel._tooltip.visible,
		"Focusing the close button should hide the tooltip."
	)
	panel.close_inventory()
	panel.queue_free()
	await create_timer(0.05).timeout


func _find_item(item_id: StringName) -> TintinMinigameItemDefinition:
	for item in _get_minigame_items():
		if item is TintinMinigameItemDefinition and item.item_id == item_id:
			return item
	return null


func _test_house_pickups_and_no_house_use() -> void:
	_game_state.reset()
	var house := HOUSE_SCENE.instantiate() as TintinGameHouse
	_check(house != null, "House scene should instantiate for pickup checks.")
	if house == null:
		return
	house.gameplay_config = DEFAULT_CONFIG.duplicate(true)
	root.add_child(house)
	await process_frame

	var house_panel := house.get_node_or_null("InventoryPanel")
	_check(
		house_panel != null,
		"House exploration should mount the shared inventory panel."
	)
	_check(
		house_panel != null and not house_panel.is_open(),
		"House inventory should start closed."
	)
	_check(
		not house.has_method("use_defense_item"),
		"House exploration should not expose an item-use action."
	)
	_check(house._hud != null, "House scene should create its gameplay HUD.")
	if house._hud == null:
		house.queue_free()
		return
	_check(
		house._hud._inventory_panel.visible == false,
		"House exploration should not show the quick-use row."
	)

	var pickup := house.get_node("InventoryPickups/TimingTeaPickup") as TintinInventoryPickup
	_check(pickup != null, "House should provide the new rhythm item pickup.")
	if pickup != null:
		var pickup_icon := pickup.get_node_or_null("Icon") as Sprite2D
		_check(
			pickup_icon != null and pickup_icon.visible and pickup_icon.texture != null,
			"House pickups should render the item sprite in the world."
		)
		if pickup_icon != null and pickup_icon.texture != null:
			var world_size := pickup_icon.texture.get_size() * pickup_icon.scale
			_check(
				is_equal_approx(
					maxf(world_size.x, world_size.y),
					TintinInventoryPickup.PICKUP_ICON_SIZE
				),
				"World pickup icons should match the configured pickup size."
			)
		house.main_character.global_position = pickup.global_position
		for _frame in 3:
			await physics_frame
		_check(
			house._pickup_prompt.is_prompt_visible(),
			"House should show the pickup prompt near an item."
		)
		_check(
			"recoger" in house._pickup_prompt.get_prompt_text().to_lower(),
			"House pickup prompt should explain how to collect the item."
		)
		var event := InputEventKey.new()
		event.physical_keycode = KEY_E
		event.pressed = true
		house._unhandled_input(event)
		_check(
			int(_game_state.get_item_count(RHYTHM_ITEM)) == 1,
			"Collecting a house pickup should add its minigame item."
		)
		_check(
			house._near_inventory_pickups.is_empty(),
			"Collecting a house pickup should remove its interaction target."
		)

	for node_name in ["TimingTeaPickup", "PocketUmbrellaPickup", "SweetBreadPickup", "GarlicPickup"]:
		_check(
			house.get_node_or_null("InventoryPickups/%s" % node_name) != null,
			"House should provide the %s pickup." % node_name
		)

	house.queue_free()
	await create_timer(0.05).timeout


func _test_city_pickups_and_prompt() -> void:
	_game_state.reset()
	var city_game := CITY_SCENE.instantiate()
	root.add_child(city_game)
	await process_frame
	await process_frame

	var holy_water_pickup := city_game.get_node_or_null(
		"Items/HolyWaterPickup"
	) as TintinInventoryPickup
	var crucifix_pickup := city_game.get_node_or_null(
		"Items/CrucifixPickup"
	) as TintinInventoryPickup
	_check(holy_water_pickup != null, "City should provide the HolyWaterPickup pickup.")
	_check(crucifix_pickup != null, "City should provide the CrucifixPickup pickup.")

	if holy_water_pickup != null:
		var pickup_icon := holy_water_pickup.get_node_or_null("Icon") as Sprite2D
		_check(
			pickup_icon != null and pickup_icon.visible and pickup_icon.texture != null,
			"City pickups should render the item sprite in the world."
		)
		if pickup_icon != null and pickup_icon.texture != null:
			var world_size := pickup_icon.texture.get_size() * pickup_icon.scale
			_check(
				is_equal_approx(
					maxf(world_size.x, world_size.y),
					TintinInventoryPickup.PICKUP_ICON_SIZE
				),
				"City pickup icons should match the configured pickup size."
			)

		city_game.main_character.global_position = holy_water_pickup.global_position
		for _frame in 3:
			await physics_frame
		_check(
			city_game._pickup_prompt.is_prompt_visible(),
			"City should show the pickup prompt near an item."
		)
		_check(
			"recoger" in city_game._pickup_prompt.get_prompt_text().to_lower(),
			"City pickup prompt should explain how to collect the item."
		)
		var event := InputEventKey.new()
		event.physical_keycode = KEY_E
		event.pressed = true
		city_game._unhandled_input(event)
		_check(
			int(_game_state.get_item_count(HOLY_WATER_ITEM)) == 1,
			"Collecting a city pickup should add its minigame item."
		)
		_check(
			city_game._near_city_pickups.is_empty(),
			"Collecting a city pickup should remove its interaction target."
		)
		_check(
			_game_state.has_collected_pickup(holy_water_pickup.pickup_id),
			"Collecting a city pickup should persist its pickup ID."
		)

	city_game.queue_free()
	await create_timer(0.05).timeout

	var reloaded_city := CITY_SCENE.instantiate()
	root.add_child(reloaded_city)
	await process_frame
	var reloaded_holy_water := reloaded_city.get_node_or_null(
		"Items/HolyWaterPickup"
	) as TintinInventoryPickup
	_check(
		reloaded_holy_water != null,
		"Collected city pickups should stay in the scene after the city reloads."
	)
	_check(
		reloaded_holy_water != null and not reloaded_holy_water.visible,
		"Collected city pickups should stay hidden after the city reloads."
	)
	reloaded_city.queue_free()
	await create_timer(0.05).timeout
	_game_state.reset()


func _test_pickup_respawn() -> void:
	_game_state.reset()
	var city_game := CITY_SCENE.instantiate()
	root.add_child(city_game)
	await process_frame
	await process_frame

	var pickup := city_game.get_node_or_null("Items/HolyWaterPickup") as TintinInventoryPickup
	_check(pickup != null, "Respawn test needs the city Holy Water pickup.")
	if pickup == null:
		city_game.queue_free()
		await create_timer(0.05).timeout
		return

	city_game.main_character.global_position = pickup.global_position
	for _frame in 3:
		await physics_frame
	var event := InputEventKey.new()
	event.physical_keycode = KEY_E
	event.pressed = true
	city_game._unhandled_input(event)
	await process_frame

	_check(not pickup.visible, "Collected pickups should hide immediately.")
	var pickup_shape := pickup.get_node_or_null("CollisionShape2D") as CollisionShape2D
	_check(
		pickup_shape != null and pickup_shape.disabled,
		"Collected pickups should disable their collision."
	)
	_check(
		not bool(_game_state.call(
			"collect_pickup", pickup.pickup_id, HOLY_WATER_ITEM, 45.0
		)),
		"Active pickups should reject duplicate collection."
	)
	_check(
		int(_game_state.get_item_count(HOLY_WATER_ITEM)) == 1,
		"Duplicate pickup attempts should not add stock."
	)

	_game_state.call("_process", 46.0)
	await process_frame
	_check(
		pickup.visible,
		"Pickups should become visible when the respawn timer expires."
	)
	_check(
		pickup_shape != null and not pickup_shape.disabled,
		"Pickups should re-enable collision when the respawn timer expires."
	)
	for _frame in 3:
		await physics_frame
	city_game._unhandled_input(event)
	_check(
		int(_game_state.get_item_count(HOLY_WATER_ITEM)) == 2,
		"Respawned pickups should be collectable again."
	)

	city_game.queue_free()
	await create_timer(0.05).timeout
	_game_state.reset()


func _test_duel_panel_view_only() -> void:
	_game_state.reset()
	_game_state.add_item(RHYTHM_ITEM)
	_game_state.add_item(&"guitar")
	var duel := DUEL_SCENE.instantiate()
	_check(duel != null, "Duel scene should instantiate for panel checks.")
	if duel == null:
		return
	duel.gameplay_config = DEFAULT_CONFIG.duplicate(true)
	root.add_child(duel)
	await process_frame

	_check(
		duel._inventory_panel != null,
		"Duel should still mount the shared inventory panel."
	)
	if duel._inventory_panel != null:
		_check(
			duel._inventory_panel._item_rows.has(RHYTHM_ITEM),
			"Duel panel should list owned minigame items."
		)
		_check(
			duel._inventory_panel._item_rows[RHYTHM_ITEM].find_child(
				"UseButton", true, false
			) == null,
			"Duel panel cards should not expose a use button."
		)
	_check(
		duel._defense_row.get_child_count() == 1,
		"Duel defense row should still offer owned defenses."
	)
	if duel._defense_row.get_child_count() == 1:
		_check(
			not (duel._defense_row.get_child(0) as Button).disabled,
			"Duel defense row buttons should stay usable."
		)
	duel.queue_free()
	await create_timer(0.05).timeout


func _test_rhythm_items(items: Array) -> void:
	_game_state.reset()
	_game_state.add_item(RHYTHM_ITEM)
	_game_state.add_item(DODGE_ITEM)
	_game_state.add_item(HEAL_ITEM)

	var battle := BATTLE_SCENE.instantiate() as TintinBattleMinigame
	_check(battle != null, "Rhythm minigame scene should instantiate.")
	if battle == null:
		return
	battle.auto_start = false
	battle.gameplay_config = DEFAULT_CONFIG.duplicate(true)
	root.add_child(battle)
	await process_frame

	_check(
		battle.has_method("configure_inventory"),
		"Rhythm combat should configure the shared quick-use inventory."
	)
	if not battle.has_method("configure_inventory"):
		battle.queue_free()
		return
	battle.call("configure_inventory", items)
	battle.start_battle()

	_check(battle._inventory_row.visible, "Owned rhythm items should show during active play.")
	_check(
		battle._inventory_row._buttons.has(RHYTHM_ITEM)
		and battle._inventory_row._buttons.has(HEAL_ITEM),
		"Rhythm combat should offer rhythm and shared items."
	)
	_check(
		not battle._inventory_row._buttons.has(DODGE_ITEM),
		"Rhythm combat should hide dodge-only items."
	)

	var circle := HIT_CIRCLE_SCENE.instantiate() as TintinHitCircle
	circle.configure(RandomNumberGenerator.new(), 3.0, false)
	battle._spawn_area.add_child(circle)
	battle._active_circles.append(circle)
	await process_frame
	var time_before := circle.get_time_left()
	_check(
		bool(battle.call("use_inventory_item", RHYTHM_ITEM)),
		"The rhythm item should extend an active note's input window."
	)
	_check(
		circle.get_time_left() >= time_before + 0.7,
		"The rhythm item should add its configured timing grace."
	)
	_check(
		int(_game_state.get_item_count(RHYTHM_ITEM)) == 0,
		"Successful rhythm-item use should consume one item."
	)
	_check(
		not bool(battle.call("use_inventory_item", DODGE_ITEM)),
		"Rhythm combat should reject dodge-only items."
	)
	_check(
		int(_game_state.get_item_count(DODGE_ITEM)) == 1,
		"Rejected item use should preserve stock."
	)
	battle.queue_free()
	await create_timer(0.05).timeout


func _test_dodge_items(items: Array) -> void:
	_game_state.reset()
	_game_state.add_item(DODGE_ITEM)
	_game_state.add_item(HEAL_ITEM)
	_game_state.add_item(RHYTHM_ITEM)

	var dodge := DODGE_SCENE.instantiate() as TintinChimneyDodgeMinigame
	_check(dodge != null, "Chimney minigame scene should instantiate.")
	if dodge == null:
		return
	dodge.auto_start = false
	root.add_child(dodge)
	await process_frame

	_check(
		dodge.has_method("configure_inventory"),
		"Chimney dodge should configure the shared quick-use inventory."
	)
	if not dodge.has_method("configure_inventory"):
		dodge.queue_free()
		return
	dodge.call("configure_inventory", items)
	dodge.start_dodge()

	_check(dodge._inventory_row.visible, "Owned dodge items should show during active play.")
	_check(
		dodge._inventory_row._buttons.has(DODGE_ITEM)
		and dodge._inventory_row._buttons.has(HEAL_ITEM),
		"Chimney dodge should offer dodge and shared items."
	)
	_check(
		not dodge._inventory_row._buttons.has(RHYTHM_ITEM),
		"Chimney dodge should hide rhythm-only items."
	)

	dodge._hp = 60
	dodge._refresh_hud()
	_check(
		bool(dodge.call("use_inventory_item", DODGE_ITEM)),
		"The dodge item should activate a one-hit shield."
	)
	dodge.call("_take_hit")
	_check(dodge._hp == 60, "The shield should block one collision.")
	dodge.call("_take_hit")
	_check(dodge._hp == 40, "The shield should expire after blocking one collision.")
	_check(
		int(_game_state.get_item_count(DODGE_ITEM)) == 0,
		"Successful shield use should consume one item."
	)

	_check(
		bool(dodge.call("use_inventory_item", HEAL_ITEM)),
		"The shared healing item should work in chimney dodge."
	)
	_check(dodge._hp == 60, "The healing item should restore its configured health.")
	_check(
		int(_game_state.get_item_count(HEAL_ITEM)) == 0,
		"Successful healing should consume one item."
	)
	_game_state.add_item(HEAL_ITEM)
	dodge._hp = TintinChimneyDodgeMinigame.MAX_HP
	_check(
		not bool(dodge.call("use_inventory_item", HEAL_ITEM)),
		"Healing should be unavailable at full health."
	)
	_check(
		int(_game_state.get_item_count(HEAL_ITEM)) == 1,
		"Unavailable healing should preserve stock."
	)
	dodge.queue_free()
	await create_timer(0.05).timeout


func _press_row_key(row: Node, item_id: StringName) -> void:
	var item_ids: Array = row._buttons.keys()
	var index := item_ids.find(item_id)
	if index < 0 or index > 8:
		return
	var event := InputEventKey.new()
	event.physical_keycode = KEY_1 + index
	event.pressed = true
	row._unhandled_input(event)


func _test_row_keyboard_shortcuts(items: Array) -> void:
	_game_state.reset()
	_game_state.add_item(HEAL_ITEM)
	_game_state.add_item(DODGE_ITEM)

	var battle := BATTLE_SCENE.instantiate() as TintinBattleMinigame
	if battle == null:
		_check(false, "Rhythm scene should instantiate for keyboard checks.")
		return
	battle.auto_start = false
	root.add_child(battle)
	await process_frame
	battle.call("configure_inventory", items)
	battle.start_battle()
	battle._player_hp = 50
	battle._inventory_row.refresh_inventory()
	await process_frame
	_press_row_key(battle._inventory_row, HEAL_ITEM)
	await process_frame
	_check(
		battle._player_hp == 70,
		"Number key should use the matching item during rhythm play."
	)
	_check(
		int(_game_state.get_item_count(HEAL_ITEM)) == 0,
		"Number-key use should consume one item."
	)
	battle.queue_free()
	await create_timer(0.05).timeout

	var dodge := DODGE_SCENE.instantiate() as TintinChimneyDodgeMinigame
	if dodge == null:
		_check(false, "Dodge scene should instantiate for keyboard checks.")
		return
	dodge.auto_start = false
	root.add_child(dodge)
	await process_frame
	dodge.call("configure_inventory", items)
	dodge.start_dodge()
	_press_row_key(dodge._inventory_row, DODGE_ITEM)
	await process_frame
	_check(
		dodge._shield_active,
		"Number key should activate the shield during dodge play."
	)
	_check(
		int(_game_state.get_item_count(DODGE_ITEM)) == 0,
		"Number-key shield use should consume one item."
	)
	dodge.queue_free()
	await create_timer(0.05).timeout


func _spawn_test_projectile(dodge: TintinChimneyDodgeMinigame, center: Vector2) -> TintinDodgeProjectile:
	var projectile := TintinDodgeProjectile.new()
	projectile.setup(TintinDodgeProjectile.Kind.BOOK, center, Vector2.ZERO, 0.0)
	dodge._objects_root.add_child(projectile)
	dodge._objects.append(projectile)
	return projectile


func _test_new_rhythm_items(items: Array) -> void:
	_game_state.reset()
	_game_state.add_item(HOLY_WATER_ITEM)
	_game_state.add_item(CRUCIFIX_ITEM, 2)
	_game_state.add_item(GARLIC_ITEM)

	var battle := BATTLE_SCENE.instantiate() as TintinBattleMinigame
	_check(battle != null, "Rhythm scene should instantiate for new item checks.")
	if battle == null:
		return
	battle.auto_start = false
	root.add_child(battle)
	await process_frame
	battle.call("configure_inventory", items)
	battle.start_battle()
	battle._spawn_accumulator = 99.0

	_check(
		battle._inventory_row._buttons.has(HOLY_WATER_ITEM)
		and battle._inventory_row._buttons.has(CRUCIFIX_ITEM),
		"Rhythm combat should offer holy water and crucifix."
	)
	_check(
		not battle._inventory_row._buttons.has(GARLIC_ITEM),
		"Rhythm combat should hide dodge-only garlic."
	)
	_check(
		not bool(battle.call("use_inventory_item", HOLY_WATER_ITEM)),
		"Holy water should be unavailable with no active trap note."
	)
	_check(
		int(_game_state.get_item_count(HOLY_WATER_ITEM)) == 1,
		"Unavailable holy water should preserve stock."
	)
	_check(
		not bool(battle.call("use_inventory_item", GARLIC_ITEM)),
		"Rhythm combat should reject garlic."
	)

	var trap_circle := HIT_CIRCLE_SCENE.instantiate() as TintinHitCircle
	trap_circle.configure(RandomNumberGenerator.new(), 5.0, true)
	battle._spawn_area.add_child(trap_circle)
	battle._active_circles.append(trap_circle)
	var normal_circle := HIT_CIRCLE_SCENE.instantiate() as TintinHitCircle
	normal_circle.configure(RandomNumberGenerator.new(), 5.0, false)
	battle._spawn_area.add_child(normal_circle)
	battle._active_circles.append(normal_circle)
	battle._inventory_row.refresh_inventory()
	await process_frame

	_press_row_key(battle._inventory_row, HOLY_WATER_ITEM)
	await process_frame
	await process_frame
	_check(
		not is_instance_valid(trap_circle),
		"Holy water should remove the active trap note."
	)
	_check(
		is_instance_valid(normal_circle),
		"Holy water should leave normal notes untouched."
	)
	_check(
		battle._player_hp == TintinBattleMinigame.MAX_HP,
		"Clearing a trap should not damage the player."
	)
	_check(
		int(_game_state.get_item_count(HOLY_WATER_ITEM)) == 0,
		"Holy water use should consume one item."
	)

	_check(
		bool(battle.call("use_inventory_item", CRUCIFIX_ITEM)),
		"Crucifix should damage Tintin during rhythm play."
	)
	_check(
		battle._tintin_hp == TintinBattleMinigame.MAX_HP - 15,
		"Crucifix should deal its configured damage."
	)
	_check(
		int(_game_state.get_item_count(CRUCIFIX_ITEM)) == 1,
		"Crucifix use should consume one item."
	)
	battle._tintin_hp = 10
	_check(
		bool(battle.call("use_inventory_item", CRUCIFIX_ITEM)),
		"Crucifix should be usable to finish the battle."
	)
	_check(
		battle._battle_finished,
		"Lethal crucifix damage should end the battle."
	)
	_check(
		not bool(battle.call("use_inventory_item", CRUCIFIX_ITEM)),
		"Crucifix should be unavailable after the battle ends."
	)
	battle.queue_free()
	await create_timer(0.05).timeout


func _test_new_dodge_items(items: Array) -> void:
	_game_state.reset()
	_game_state.add_item(HOLY_WATER_ITEM)
	_game_state.add_item(GARLIC_ITEM)
	_game_state.add_item(CRUCIFIX_ITEM)

	var dodge := DODGE_SCENE.instantiate() as TintinChimneyDodgeMinigame
	_check(dodge != null, "Chimney dodge should instantiate for new item checks.")
	if dodge == null:
		return
	dodge.auto_start = false
	root.add_child(dodge)
	await process_frame
	dodge.call("configure_inventory", items)
	dodge.start_dodge()
	dodge._spawn_timer = 99.0

	_check(
		dodge._inventory_row._buttons.has(HOLY_WATER_ITEM)
		and dodge._inventory_row._buttons.has(GARLIC_ITEM),
		"Chimney dodge should offer holy water and garlic."
	)
	_check(
		not dodge._inventory_row._buttons.has(CRUCIFIX_ITEM),
		"Chimney dodge should hide rhythm-only crucifix."
	)
	_check(
		not bool(dodge.call("use_inventory_item", HOLY_WATER_ITEM)),
		"Holy water should be unavailable with no projectile on screen."
	)
	_check(
		int(_game_state.get_item_count(HOLY_WATER_ITEM)) == 1,
		"Unavailable holy water should preserve stock in dodge."
	)

	var player_pos: Vector2 = dodge._player.global_position
	var near_projectile := _spawn_test_projectile(dodge, player_pos + Vector2(30.0, 0.0))
	var far_projectile := _spawn_test_projectile(dodge, player_pos + Vector2(150.0, 0.0))
	await process_frame

	_check(
		bool(dodge.call("use_inventory_item", GARLIC_ITEM)),
		"Garlic should clear a projectile during dodge play."
	)
	_check(
		dodge._objects.size() == 1 and dodge._objects[0] == far_projectile,
		"Garlic should remove only the nearest projectile."
	)
	_check(
		int(_game_state.get_item_count(GARLIC_ITEM)) == 0,
		"Garlic use should consume one item."
	)
	await process_frame
	await process_frame
	_check(
		not is_instance_valid(near_projectile),
		"The garlic-cleared projectile should be freed."
	)
	_check(
		dodge._hp == TintinChimneyDodgeMinigame.MAX_HP,
		"Clearing projectiles should not damage the player."
	)

	_check(
		bool(dodge.call("use_inventory_item", HOLY_WATER_ITEM)),
		"Holy water should clear projectiles during dodge play."
	)
	_check(
		dodge._objects.is_empty(),
		"Holy water should remove every projectile in dodge."
	)
	_check(
		int(_game_state.get_item_count(HOLY_WATER_ITEM)) == 0,
		"Holy water dodge use should consume one item."
	)
	await process_frame
	await process_frame
	_check(
		not is_instance_valid(far_projectile),
		"Holy-water-cleared projectiles should be freed."
	)

	_game_state.add_item(HOLY_WATER_ITEM)
	_check(
		not bool(dodge.call("use_inventory_item", HOLY_WATER_ITEM)),
		"Holy water should stay unavailable with a clear screen."
	)
	_check(
		int(_game_state.get_item_count(HOLY_WATER_ITEM)) == 1,
		"Clear-screen holy water should preserve stock."
	)
	_check(
		not bool(dodge.call("use_inventory_item", CRUCIFIX_ITEM)),
		"Chimney dodge should reject crucifix."
	)
	dodge.queue_free()
	await create_timer(0.05).timeout


func _get_minigame_items() -> Array:
	for property in DEFAULT_CONFIG.get_property_list():
		if property.name != "minigame_items":
			continue
		var configured_items = DEFAULT_CONFIG.get("minigame_items")
		if configured_items is Array:
			return configured_items

	_check(false, "Gameplay config should define replacement minigame items.")
	return []


func _finish() -> void:
	if _failures == 0:
		print("Inventory minigame tests passed.")
	else:
		push_error("%d inventory minigame test(s) failed." % _failures)
	quit(1 if _failures > 0 else 0)


func _check(condition: bool, message: String) -> void:
	if condition:
		return
	_failures += 1
	push_error(message)
