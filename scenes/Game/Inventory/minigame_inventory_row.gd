extends HBoxContainer
class_name TintinMinigameInventoryRow

var _items: Array[TintinMinigameItemDefinition] = []
var _target: TintinMinigameItemDefinition.Target
var _game_state: Node
var _can_use_item: Callable
var _use_item: Callable
var _active := false
var _buttons: Dictionary[StringName, Button] = {}


func configure(
		items: Array[TintinMinigameItemDefinition],
		target: TintinMinigameItemDefinition.Target,
		game_state: Node,
		can_use_item: Callable,
		use_item: Callable
	) -> void:
	_items = items
	_target = target
	_game_state = game_state
	_can_use_item = can_use_item
	_use_item = use_item
	refresh_inventory()


func set_active(active: bool) -> void:
	_active = active
	refresh_inventory()


func refresh_inventory() -> void:
	for child in get_children():
		child.queue_free()
	_buttons.clear()
	visible = false
	if not _active or _game_state == null:
		return

	var shortcut_index := 0
	for item in _items:
		if not item.is_available_in(_target):
			continue
		var count := int(_game_state.get_item_count(item.item_id))
		if count <= 0:
			continue

		var button := Button.new()
		button.name = "Item_%s" % item.item_id
		button.text = "[%d] %s x%d" % [shortcut_index + 1, item.display_name, count]
		shortcut_index += 1
		button.tooltip_text = item.display_name
		button.custom_minimum_size = Vector2(0.0, 20.0)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.clip_text = true
		button.disabled = not _can_use_item.is_valid() or not bool(
			_can_use_item.call(item.item_id)
		)
		button.pressed.connect(_on_item_pressed.bind(item.item_id))
		add_child(button)
		_buttons[item.item_id] = button

	visible = not _buttons.is_empty()


func _unhandled_input(event: InputEvent) -> void:
	if not _active or not visible:
		return
	if not (event is InputEventKey):
		return
	var key_event := event as InputEventKey
	if not key_event.pressed or key_event.echo:
		return
	var code := key_event.physical_keycode
	if code == 0:
		code = key_event.keycode
	# Battle notes use A-Z and dodge movement uses A/D; number keys stay free.
	if code < KEY_1 or code > KEY_9:
		return
	var index := code - KEY_1
	var item_ids := _buttons.keys()
	if index >= item_ids.size():
		return
	var item_id: StringName = item_ids[index]
	var button: Button = _buttons[item_id]
	if button.disabled:
		return
	get_viewport().set_input_as_handled()
	_on_item_pressed(item_id)


func _on_item_pressed(item_id: StringName) -> void:
	if not _use_item.is_valid():
		push_error("Minigame inventory needs an item-use handler.")
		return
	if bool(_use_item.call(item_id)):
		refresh_inventory()
