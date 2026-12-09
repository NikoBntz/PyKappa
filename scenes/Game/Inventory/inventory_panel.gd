extends CanvasLayer
class_name TintinInventoryPanel

const INVENTORY_ACTION: StringName = &"inventory_toggle"
const PIXEL_FONT = preload("res://scenes/TintinBattle/PressStart2P-Regular.ttf")
const INVENTORY_GUI_TEXTURE = preload("res://sprites/Map_Sprites/gui/inventory_gui.png")
const PANEL_TEXTURE_REGION := Rect2(252.0, 0.0, 75.0, 75.0)
const ITEM_ROW_TEXTURE_REGION := Rect2(252.0, 79.0, 75.0, 24.0)
const BUTTON_TEXTURE_REGION := Rect2(224.0, 79.0, 24.0, 24.0)

@export var gameplay_config: TintinGameplayConfig = preload("res://resources/gameplay/gameplay_config.tres")

var _game_state: Node
var _can_use_item: Callable
var _use_item: Callable
var _overlay: Control
var _panel: PanelContainer
var _close_button: Button
var _hint_label: Label
var _item_list: VBoxContainer
var _item_rows: Dictionary[StringName, HBoxContainer] = {}
var _is_open := false
var _toggle_enabled := true
var _paused_before_open := false
var _previous_focus: Control


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 50
	_register_toggle_action()
	_game_state = get_node_or_null("/root/GameState")
	if _game_state == null:
		push_error("GameState is required to show inventory.")
	_build_ui()
	refresh_inventory()


func _exit_tree() -> void:
	if _is_open and get_tree() != null:
		get_tree().paused = _paused_before_open


func configure(
		config: TintinGameplayConfig,
		can_use_item: Callable = Callable(),
		use_item: Callable = Callable()
	) -> void:
	gameplay_config = config
	_can_use_item = can_use_item
	_use_item = use_item
	if is_node_ready():
		refresh_inventory()


func set_toggle_enabled(enabled: bool) -> void:
	_toggle_enabled = enabled
	if not enabled and _is_open:
		close_inventory()


func is_open() -> bool:
	return _is_open


func refresh_inventory() -> void:
	if _item_list == null:
		return
	for child in _item_list.get_children():
		_item_list.remove_child(child)
		child.queue_free()
	_item_rows.clear()

	if gameplay_config == null or _game_state == null:
		return
	for defense in gameplay_config.defense_definitions:
		var row_panel := PanelContainer.new()
		row_panel.name = "ItemCard_%s" % defense.defense_id
		row_panel.add_theme_stylebox_override("panel", _item_row_style())
		_item_list.add_child(row_panel)

		var row := HBoxContainer.new()
		row.name = "Item_%s" % defense.defense_id
		row.add_theme_constant_override("separation", 6)
		row_panel.add_child(row)
		_item_rows[defense.defense_id] = row

		var name_label := Label.new()
		name_label.name = "Name"
		name_label.text = defense.display_name
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(name_label)

		var count_label := Label.new()
		count_label.name = "Count"
		count_label.text = str(_game_state.get_item_count(defense.defense_id))
		count_label.custom_minimum_size = Vector2(28.0, 0.0)
		count_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		row.add_child(count_label)

		var use_button := Button.new()
		use_button.name = "UseButton"
		use_button.text = "USAR"
		use_button.custom_minimum_size = Vector2(72.0, 32.0)
		use_button.tooltip_text = "Usa %s cuando esté disponible." % defense.display_name
		use_button.disabled = not _can_use_defense(defense.defense_id)
		_style_button(use_button)
		use_button.pressed.connect(_on_use_item_pressed.bind(defense.defense_id))
		row.add_child(use_button)


func open_inventory() -> void:
	if _is_open:
		return
	refresh_inventory()
	_previous_focus = get_viewport().gui_get_focus_owner()
	_paused_before_open = get_tree().paused
	_is_open = true
	_panel.visible = true
	_hint_label.visible = false
	get_tree().paused = true
	_close_button.grab_focus()


func close_inventory() -> void:
	if not _is_open:
		return
	_is_open = false
	_panel.visible = false
	_hint_label.visible = true
	get_tree().paused = _paused_before_open
	if is_instance_valid(_previous_focus) and _previous_focus.is_inside_tree():
		_previous_focus.grab_focus()
	_previous_focus = null


func _input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var key_event := event as InputEventKey
	if not key_event.pressed or key_event.echo:
		return

	if _toggle_enabled and key_event.is_action_pressed(INVENTORY_ACTION):
		if _is_open:
			close_inventory()
		else:
			open_inventory()
		get_viewport().set_input_as_handled()
		return

	if _is_open and _is_cancel_event(key_event):
		close_inventory()
		get_viewport().set_input_as_handled()


func _register_toggle_action() -> void:
	if not InputMap.has_action(INVENTORY_ACTION):
		InputMap.add_action(INVENTORY_ACTION)
	var key_event := InputEventKey.new()
	key_event.physical_keycode = KEY_B
	if not InputMap.action_has_event(INVENTORY_ACTION, key_event):
		InputMap.action_add_event(INVENTORY_ACTION, key_event)


func _build_ui() -> void:
	_overlay = Control.new()
	_overlay.name = "Overlay"
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.add_theme_font_override("font", PIXEL_FONT)
	_overlay.add_theme_font_size_override("font_size", 8)
	add_child(_overlay)

	_hint_label = Label.new()
	_hint_label.name = "ToggleHint"
	_hint_label.anchor_left = 1.0
	_hint_label.anchor_top = 1.0
	_hint_label.anchor_right = 1.0
	_hint_label.anchor_bottom = 1.0
	_hint_label.offset_left = -114.0
	_hint_label.offset_top = -20.0
	_hint_label.offset_right = -8.0
	_hint_label.offset_bottom = -6.0
	_hint_label.text = "B: INVENTARIO"
	_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_overlay.add_child(_hint_label)

	_panel = PanelContainer.new()
	_panel.name = "InventoryPanel"
	_panel.anchor_left = 0.08
	_panel.anchor_top = 0.12
	_panel.anchor_right = 0.92
	_panel.anchor_bottom = 0.88
	_panel.visible = false
	_panel.add_theme_stylebox_override("panel", _panel_style())
	_overlay.add_child(_panel)

	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 8)
	_panel.add_child(content)

	var header := HBoxContainer.new()
	content.add_child(header)
	var title := Label.new()
	title.text = "INVENTARIO"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 12)
	header.add_child(title)
	_close_button = Button.new()
	_close_button.text = "CERRAR"
	_close_button.custom_minimum_size = Vector2(82.0, 32.0)
	_style_button(_close_button)
	_close_button.pressed.connect(close_inventory)
	header.add_child(_close_button)

	_item_list = VBoxContainer.new()
	_item_list.add_theme_constant_override("separation", 4)
	content.add_child(_item_list)

	var hint := Label.new()
	hint.text = "B / ESC: CERRAR"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(hint)


func _panel_style() -> StyleBoxTexture:
	var style := StyleBoxTexture.new()
	style.texture = _atlas_texture(PANEL_TEXTURE_REGION)
	style.texture_margin_left = 8.0
	style.texture_margin_top = 8.0
	style.texture_margin_right = 8.0
	style.texture_margin_bottom = 8.0
	style.set_content_margin_all(10.0)
	return style


func _item_row_style() -> StyleBoxTexture:
	var style := StyleBoxTexture.new()
	style.texture = _atlas_texture(ITEM_ROW_TEXTURE_REGION)
	style.texture_margin_left = 5.0
	style.texture_margin_top = 5.0
	style.texture_margin_right = 5.0
	style.texture_margin_bottom = 5.0
	style.set_content_margin_all(4.0)
	return style


func _button_style() -> StyleBoxTexture:
	var style := StyleBoxTexture.new()
	style.texture = _atlas_texture(BUTTON_TEXTURE_REGION)
	style.texture_margin_left = 5.0
	style.texture_margin_top = 5.0
	style.texture_margin_right = 5.0
	style.texture_margin_bottom = 5.0
	style.set_content_margin_all(4.0)
	return style


func _atlas_texture(region: Rect2) -> AtlasTexture:
	var texture := AtlasTexture.new()
	texture.atlas = INVENTORY_GUI_TEXTURE
	texture.region = region
	return texture


func _style_button(button: Button) -> void:
	var button_style := _button_style()
	button.add_theme_stylebox_override("normal", button_style)
	button.add_theme_stylebox_override("hover", button_style)
	button.add_theme_stylebox_override("pressed", button_style)
	button.add_theme_stylebox_override("disabled", button_style)

	var focus_style := StyleBoxFlat.new()
	focus_style.bg_color = Color.TRANSPARENT
	focus_style.border_color = Color("#fff1a8")
	focus_style.set_border_width_all(2)
	button.add_theme_stylebox_override("focus", focus_style)
	button.add_theme_color_override("font_color", Color("#fff6e8"))
	button.add_theme_color_override("font_hover_color", Color("#fff1a8"))


func _can_use_defense(defense_id: StringName) -> bool:
	if _game_state == null or _game_state.get_item_count(defense_id) <= 0:
		return false
	return _can_use_item.is_valid() and bool(_can_use_item.call(defense_id))


func _on_use_item_pressed(defense_id: StringName) -> void:
	if not _can_use_defense(defense_id) or not _use_item.is_valid():
		return
	_use_item.call(defense_id)
	refresh_inventory()


func _is_cancel_event(event: InputEventKey) -> bool:
	return (
		event.is_action_pressed(&"ui_cancel")
		or event.keycode == KEY_ESCAPE
		or event.physical_keycode == KEY_ESCAPE
	)
