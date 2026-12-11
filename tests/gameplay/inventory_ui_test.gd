extends SceneTree

const BATTLE_SCENE := preload("res://scenes/TintinBattle/TintinBattle.tscn")
const DODGE_SCENE := preload("res://scenes/TintinChimneyDodge/ChimneyDodge.tscn")
const HIT_CIRCLE_SCENE := preload("res://scenes/TintinBattle/HitCircle.tscn")
const INVENTORY_PANEL_SCENE := preload("res://scenes/Game/Inventory/inventory_panel.tscn")
const HOUSE_SCENE := preload("res://scenes/Game/Game_House/game_house.tscn")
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
	await _test_house_pickups_and_no_house_use()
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
	_check(
		panel._item_rows[RHYTHM_ITEM].get_node("Count").text == "2",
		"Inventory should display the current minigame item stock."
	)
	_check(
		(panel._item_rows[RHYTHM_ITEM].get_node("UseButton") as Button).disabled,
		"Items should remain unusable outside a combat minigame."
	)
	panel.queue_free()
	await create_timer(0.05).timeout


func _test_house_pickups_and_no_house_use() -> void:
	_game_state.reset()
	var house := HOUSE_SCENE.instantiate() as TintinGameHouse
	_check(house != null, "House scene should instantiate for pickup checks.")
	if house == null:
		return
	house.gameplay_config = DEFAULT_CONFIG.duplicate(true)
	root.add_child(house)
	await process_frame

	_check(
		house.get_node_or_null("InventoryPanel") == null,
		"House exploration should not mount a usable inventory panel."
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
		house.main_character.global_position = pickup.global_position
		for _frame in 3:
			await physics_frame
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

	for node_name in ["HolyWaterPickup", "GarlicPickup", "CrucifixPickup"]:
		_check(
			house.get_node_or_null("InventoryPickups/%s" % node_name) != null,
			"House should provide the %s pickup." % node_name
		)

	house.queue_free()
	await create_timer(0.05).timeout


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
			(duel._inventory_panel._item_rows[RHYTHM_ITEM].get_node("UseButton") as Button).disabled,
			"Minigame items should remain unusable in the duel panel."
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
