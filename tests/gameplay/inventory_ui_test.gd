extends SceneTree

const BATTLE_SCENE := preload("res://scenes/TintinBattle/TintinBattle.tscn")
const DODGE_SCENE := preload("res://scenes/TintinChimneyDodge/ChimneyDodge.tscn")
const HIT_CIRCLE_SCENE := preload("res://scenes/TintinBattle/HitCircle.tscn")
const GAME_STATE_SCRIPT := preload("res://GameState.gd")
const DEFAULT_CONFIG: TintinGameplayConfig = preload("res://resources/gameplay/gameplay_config.tres")

const RHYTHM_ITEM: StringName = &"timing_tea"
const DODGE_ITEM: StringName = &"pocket_umbrella"
const HEAL_ITEM: StringName = &"sweet_bread"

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

	var items := _get_minigame_items()
	if items.is_empty():
		_finish()
		return

	await _test_rhythm_items(items)
	await _test_dodge_items(items)
	_finish()


func _test_rhythm_items(items: Array) -> void:
	_game_state.reset()
	_game_state.add_item(RHYTHM_ITEM)
	_game_state.add_item(DODGE_ITEM)
	_game_state.add_item(HEAL_ITEM)

	var battle := BATTLE_SCENE.instantiate() as TintinBattleMinigame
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
		battle._item_buttons.has(RHYTHM_ITEM) and battle._item_buttons.has(HEAL_ITEM),
		"Rhythm combat should offer rhythm and shared items."
	)
	_check(
		not battle._item_buttons.has(DODGE_ITEM),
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
		dodge._item_buttons.has(DODGE_ITEM) and dodge._item_buttons.has(HEAL_ITEM),
		"Chimney dodge should offer dodge and shared items."
	)
	_check(
		not dodge._item_buttons.has(RHYTHM_ITEM),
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
