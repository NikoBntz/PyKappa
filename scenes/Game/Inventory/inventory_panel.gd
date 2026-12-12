extends CanvasLayer
class_name TintinInventoryPanel

const INVENTORY_ACTION: StringName = &"inventory_toggle"
const PIXEL_FONT = preload("res://scenes/TintinBattle/PressStart2P-Regular.ttf")

const SPACING_XS := 2
const SPACING_SM := 8
const SPACING_MD := 12
const GRID_COLUMNS := 3
const SLOT_SIZE := 40.0
const ICON_SIZE := 32.0
const CARD_MIN_WIDTH := 112.0
const FONT_SIZE_BODY := 7
const FONT_SIZE_TITLE := 12
const FONT_SIZE_TOOLTIP_TITLE := 10
const FONT_SIZE_TOOLTIP_BODY := 8
const TOOLTIP_MAX_WIDTH := 180.0
const TOOLTIP_GAP := 6.0
const TOOLTIP_MARGIN := 4.0

const COLOR_PANEL_BG := Color("#11151c")
const COLOR_PANEL_BORDER := Color("#55637a")
const COLOR_TOOLTIP_BG := Color("#0b0f15")
const COLOR_CARD_BG := Color("#161c26")
const COLOR_CARD_BG_EMPTY := Color("#10141b")
const COLOR_SLOT_BG := Color("#0c0f14")
const COLOR_SLOT_BORDER := Color("#55637a")
const COLOR_SLOT_BORDER_EMPTY := Color("#2f3846")
const COLOR_RULE := Color("#2f3846")
const COLOR_ACCENT := Color("#fff1a8")
const COLOR_TEXT := Color("#fff6e8")
const COLOR_TEXT_DIM := Color("#7d8ea3")

@export var gameplay_config: TintinGameplayConfig = preload("res://resources/gameplay/gameplay_config.tres")

var _game_state: Node
var _can_use_item: Callable
var _use_item: Callable
var _overlay: Control
var _dim: ColorRect
var _panel: PanelContainer
var _close_button: Button
var _scroll: ScrollContainer
var _item_grid: GridContainer
var _empty_label: Label
var _item_rows: Dictionary[StringName, Control] = {}
var _item_defs: Dictionary[StringName, TintinMinigameItemDefinition] = {}
var _tooltip: PanelContainer
var _tooltip_title: Label
var _tooltip_effect: Label
var _tooltip_target: Label
var _tooltip_count: Label
var _tooltip_item_id: StringName = &""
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


func _process(_delta: float) -> void:
	if not _is_open:
		_hide_tooltip()
		return
	_update_tooltip()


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
	if _item_grid == null:
		return
	for child in _item_grid.get_children():
		_item_grid.remove_child(child)
		child.queue_free()
	_item_rows.clear()
	_item_defs.clear()
	_hide_tooltip()

	var items: Array[TintinMinigameItemDefinition] = []
	if gameplay_config != null:
		items = gameplay_config.minigame_items
	for item in items:
		_add_item_card(item)
	_add_filler_slots(items.size())

	if _scroll != null and _empty_label != null:
		var has_items := not items.is_empty()
		_scroll.visible = has_items
		_empty_label.visible = not has_items


func open_inventory() -> void:
	if _is_open:
		return
	refresh_inventory()
	_previous_focus = get_viewport().gui_get_focus_owner()
	_paused_before_open = get_tree().paused
	_is_open = true
	_dim.visible = true
	_panel.visible = true
	get_tree().paused = true
	_close_button.grab_focus()


func close_inventory() -> void:
	if not _is_open:
		return
	_is_open = false
	_dim.visible = false
	_panel.visible = false
	_hide_tooltip()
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
	_overlay.add_theme_font_size_override("font_size", FONT_SIZE_BODY)
	add_child(_overlay)

	_dim = ColorRect.new()
	_dim.name = "Dim"
	_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dim.color = Color(0.0, 0.0, 0.0, 0.6)
	_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_dim.visible = false
	_overlay.add_child(_dim)

	_panel = PanelContainer.new()
	_panel.name = "InventoryPanel"
	_panel.anchor_left = 0.08
	_panel.anchor_top = 0.02
	_panel.anchor_right = 0.92
	_panel.anchor_bottom = 0.98
	_panel.visible = false
	_panel.add_theme_stylebox_override("panel", _panel_style())
	_overlay.add_child(_panel)

	var content := VBoxContainer.new()
	content.name = "Content"
	content.add_theme_constant_override("separation", SPACING_SM)
	_panel.add_child(content)

	var header := HBoxContainer.new()
	header.name = "Header"
	header.add_theme_constant_override("separation", SPACING_SM)
	content.add_child(header)

	var title := Label.new()
	title.name = "Title"
	title.text = "INVENTARIO"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", FONT_SIZE_TITLE)
	header.add_child(title)

	_close_button = Button.new()
	_close_button.name = "CloseButton"
	_close_button.text = "CERRAR"
	_close_button.custom_minimum_size = Vector2(64.0, 20.0)
	_close_button.add_theme_font_size_override("font_size", FONT_SIZE_BODY)
	_style_button(_close_button)
	_close_button.pressed.connect(close_inventory)
	header.add_child(_close_button)

	var rule := ColorRect.new()
	rule.name = "Rule"
	rule.color = COLOR_RULE
	rule.custom_minimum_size = Vector2(0.0, 1.0)
	rule.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(rule)

	_scroll = ScrollContainer.new()
	_scroll.name = "ItemScroll"
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	content.add_child(_scroll)

	_item_grid = GridContainer.new()
	_item_grid.name = "ItemGrid"
	_item_grid.columns = GRID_COLUMNS
	_item_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_item_grid.add_theme_constant_override("h_separation", SPACING_SM)
	_item_grid.add_theme_constant_override("v_separation", SPACING_SM)
	_scroll.add_child(_item_grid)

	_empty_label = Label.new()
	_empty_label.name = "EmptyLabel"
	_empty_label.text = "SIN OBJETOS"
	_empty_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_empty_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_empty_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_empty_label.add_theme_font_size_override("font_size", FONT_SIZE_BODY)
	_empty_label.add_theme_color_override("font_color", COLOR_TEXT_DIM)
	_empty_label.visible = false
	content.add_child(_empty_label)

	var hint := Label.new()
	hint.name = "Hint"
	hint.text = "B / ESC: CERRAR"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", FONT_SIZE_BODY)
	hint.add_theme_color_override("font_color", COLOR_TEXT_DIM)
	content.add_child(hint)

	_build_tooltip()


func _add_item_card(item: TintinMinigameItemDefinition) -> void:
	var count := 0
	if _game_state != null:
		count = int(_game_state.get_item_count(item.item_id))
	var has_stock := count > 0

	var card := PanelContainer.new()
	card.name = "ItemCard_%s" % item.item_id
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.custom_minimum_size = Vector2(CARD_MIN_WIDTH, 0.0)
	card.add_theme_stylebox_override("panel", _card_style(has_stock))
	if not has_stock:
		card.modulate = Color(1.0, 1.0, 1.0, 0.55)
	_item_grid.add_child(card)
	_item_rows[item.item_id] = card
	_item_defs[item.item_id] = item

	var body := VBoxContainer.new()
	body.name = "Body"
	body.add_theme_constant_override("separation", SPACING_XS)
	card.add_child(body)

	body.add_child(_build_icon_slot(item, count, has_stock))

	var name_label := Label.new()
	name_label.name = "Name"
	name_label.text = item.display_name.to_upper()
	name_label.clip_text = true
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.add_theme_font_size_override("font_size", FONT_SIZE_BODY)
	name_label.add_theme_color_override("font_color", COLOR_TEXT if has_stock else COLOR_TEXT_DIM)
	body.add_child(name_label)

	var use_button := Button.new()
	use_button.name = "UseButton"
	use_button.text = "USAR"
	use_button.custom_minimum_size = Vector2(0.0, 18.0)
	use_button.add_theme_font_size_override("font_size", FONT_SIZE_BODY)
	use_button.disabled = not _can_use_item_definition(item.item_id)
	_style_button(use_button)
	use_button.pressed.connect(_on_use_item_pressed.bind(item.item_id))
	body.add_child(use_button)


func _build_icon_slot(
		item: TintinMinigameItemDefinition,
		count: int,
		has_stock: bool
	) -> Control:
	var slot := PanelContainer.new()
	slot.name = "Slot"
	slot.custom_minimum_size = Vector2(SLOT_SIZE, SLOT_SIZE)
	slot.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	slot.add_theme_stylebox_override("panel", _slot_style(has_stock))

	var content := Control.new()
	content.name = "SlotContent"
	content.custom_minimum_size = Vector2(ICON_SIZE, ICON_SIZE)
	slot.add_child(content)

	var icon_texture := item.get_icon_texture()
	if icon_texture != null:
		var icon_rect := TextureRect.new()
		icon_rect.name = "Icon"
		icon_rect.texture = icon_texture
		icon_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		content.add_child(icon_rect)
	else:
		var placeholder := Label.new()
		placeholder.name = "IconPlaceholder"
		placeholder.text = "?" if item.display_name.is_empty() else item.display_name.left(1).to_upper()
		placeholder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		placeholder.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		placeholder.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		placeholder.add_theme_font_size_override("font_size", FONT_SIZE_TITLE)
		placeholder.add_theme_color_override("font_color", COLOR_TEXT_DIM)
		placeholder.mouse_filter = Control.MOUSE_FILTER_IGNORE
		content.add_child(placeholder)

	var badge := PanelContainer.new()
	badge.name = "CountBadge"
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.add_theme_stylebox_override("panel", _badge_style())
	badge.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	badge.offset_left = -17.0
	badge.offset_top = -14.0
	badge.offset_right = -1.0
	badge.offset_bottom = -1.0
	content.add_child(badge)

	var count_label := Label.new()
	count_label.name = "Count"
	count_label.text = str(count)
	count_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	count_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	count_label.add_theme_font_size_override("font_size", FONT_SIZE_BODY)
	count_label.add_theme_color_override("font_color", COLOR_ACCENT if has_stock else COLOR_TEXT_DIM)
	badge.add_child(count_label)

	return slot


func _add_filler_slots(item_count: int) -> void:
	var remainder := item_count % GRID_COLUMNS
	if item_count == 0 or remainder == 0:
		return
	for _index in GRID_COLUMNS - remainder:
		var card := PanelContainer.new()
		card.name = "EmptySlot"
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.add_theme_stylebox_override("panel", _card_style(false))

		var center := CenterContainer.new()
		card.add_child(center)

		var slot := PanelContainer.new()
		slot.custom_minimum_size = Vector2(SLOT_SIZE, SLOT_SIZE)
		slot.add_theme_stylebox_override("panel", _slot_style(false))
		center.add_child(slot)

		_item_grid.add_child(card)


func _build_tooltip() -> void:
	_tooltip = PanelContainer.new()
	_tooltip.name = "ItemTooltip"
	_tooltip.custom_minimum_size = Vector2(TOOLTIP_MAX_WIDTH, 0.0)
	_tooltip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tooltip.add_theme_stylebox_override("panel", _tooltip_style())
	_tooltip.visible = false
	_overlay.add_child(_tooltip)

	var body := VBoxContainer.new()
	body.name = "Body"
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_theme_constant_override("separation", 4)
	_tooltip.add_child(body)

	_tooltip_title = _make_tooltip_label("Title", FONT_SIZE_TOOLTIP_TITLE, COLOR_TEXT)
	body.add_child(_tooltip_title)

	_tooltip_effect = _make_tooltip_label("Effect", FONT_SIZE_TOOLTIP_BODY, COLOR_TEXT)
	_tooltip_effect.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(_tooltip_effect)

	var footer := HBoxContainer.new()
	footer.name = "Footer"
	footer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	footer.add_theme_constant_override("separation", 6)
	body.add_child(footer)

	_tooltip_target = _make_tooltip_label("Target", FONT_SIZE_BODY, COLOR_TEXT_DIM)
	_tooltip_target.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(_tooltip_target)

	_tooltip_count = _make_tooltip_label("Stock", FONT_SIZE_BODY, COLOR_ACCENT)
	_tooltip_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	footer.add_child(_tooltip_count)


func _make_tooltip_label(label_name: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.name = label_name
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label


func _update_tooltip() -> void:
	if _tooltip == null:
		return
	var item_id := _find_tooltip_item()
	if item_id == &"":
		_hide_tooltip()
		return
	var card: Control = _item_rows.get(item_id)
	if card == null:
		_hide_tooltip()
		return
	if item_id != _tooltip_item_id:
		if not _fill_tooltip(item_id):
			_hide_tooltip()
			return
		_tooltip_item_id = item_id
	_tooltip.visible = true
	_position_tooltip(card)


func _find_tooltip_item() -> StringName:
	var mouse := get_viewport().get_mouse_position()
	var focused := get_viewport().gui_get_focus_owner()
	var focused_item: StringName = &""
	for item_id in _item_rows:
		var card: Control = _item_rows[item_id]
		if not card.is_visible_in_tree():
			continue
		if card.get_global_rect().has_point(mouse):
			return item_id
		if focused != null and focused_item == &"" and card.is_ancestor_of(focused):
			focused_item = item_id
	return focused_item


func _fill_tooltip(item_id: StringName) -> bool:
	var item: TintinMinigameItemDefinition = _item_defs.get(item_id)
	if item == null:
		return false
	var count := 0
	if _game_state != null:
		count = int(_game_state.get_item_count(item_id))
	_tooltip_title.text = item.display_name
	_tooltip_effect.text = item.get_effect_description()
	_tooltip_target.text = item.get_target_label()
	_tooltip_count.text = "Tienes: %d" % count
	_tooltip_count.add_theme_color_override(
		"font_color", COLOR_ACCENT if count > 0 else COLOR_TEXT_DIM
	)
	_tooltip.reset_size()
	return true


func _position_tooltip(card: Control) -> void:
	var rect := card.get_global_rect()
	var size := _tooltip.size
	var viewport_size := get_viewport().get_visible_rect().size
	var limit_x := maxf(TOOLTIP_MARGIN, viewport_size.x - size.x - TOOLTIP_MARGIN)
	var limit_y := maxf(TOOLTIP_MARGIN, viewport_size.y - size.y - TOOLTIP_MARGIN)
	var target := Vector2(rect.position.x + rect.size.x + TOOLTIP_GAP, rect.position.y)
	if target.x > limit_x:
		target.x = rect.position.x - size.x - TOOLTIP_GAP
	target.x = clampf(target.x, TOOLTIP_MARGIN, limit_x)
	target.y = clampf(target.y, TOOLTIP_MARGIN, limit_y)
	_tooltip.position = target


func _hide_tooltip() -> void:
	_tooltip_item_id = &""
	if _tooltip != null:
		_tooltip.visible = false


func _tooltip_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = COLOR_TOOLTIP_BG
	style.border_color = COLOR_PANEL_BORDER
	style.set_border_width_all(2)
	style.set_content_margin_all(SPACING_SM)
	style.shadow_color = Color(0.0, 0.0, 0.0, 0.5)
	style.shadow_size = 2
	style.shadow_offset = Vector2(0.0, 1.0)
	return style


func _panel_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = COLOR_PANEL_BG
	style.border_color = COLOR_PANEL_BORDER
	style.set_border_width_all(2)
	style.set_content_margin_all(SPACING_MD)
	style.shadow_color = Color(0.0, 0.0, 0.0, 0.45)
	style.shadow_size = 3
	style.shadow_offset = Vector2(0.0, 2.0)
	return style


func _card_style(has_stock: bool) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = COLOR_CARD_BG if has_stock else COLOR_CARD_BG_EMPTY
	style.border_color = COLOR_SLOT_BORDER if has_stock else COLOR_SLOT_BORDER_EMPTY
	style.set_border_width_all(1)
	style.set_content_margin_all(5)
	return style


func _slot_style(has_stock: bool) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = COLOR_SLOT_BG
	style.border_color = COLOR_SLOT_BORDER if has_stock else COLOR_SLOT_BORDER_EMPTY
	style.set_border_width_all(2)
	style.set_content_margin_all(1)
	return style


func _badge_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#0a0d12")
	style.border_color = COLOR_SLOT_BORDER
	style.set_border_width_all(1)
	style.set_content_margin_all(0)
	return style


func _button_box(background: Color, border: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = background
	style.border_color = border
	style.set_border_width_all(1)
	style.set_content_margin_all(2)
	return style


func _style_button(button: Button) -> void:
	button.add_theme_stylebox_override("normal", _button_box(Color("#1f2836"), COLOR_SLOT_BORDER))
	button.add_theme_stylebox_override("hover", _button_box(Color("#26313f"), COLOR_ACCENT))
	button.add_theme_stylebox_override("pressed", _button_box(Color("#121821"), COLOR_ACCENT))
	button.add_theme_stylebox_override("disabled", _button_box(Color("#151a21"), COLOR_SLOT_BORDER_EMPTY))

	var focus_style := StyleBoxFlat.new()
	focus_style.bg_color = Color.TRANSPARENT
	focus_style.border_color = COLOR_ACCENT
	focus_style.set_border_width_all(2)
	button.add_theme_stylebox_override("focus", focus_style)
	button.add_theme_color_override("font_color", COLOR_TEXT)
	button.add_theme_color_override("font_hover_color", COLOR_ACCENT)
	button.add_theme_color_override("font_pressed_color", COLOR_ACCENT)
	button.add_theme_color_override("font_disabled_color", COLOR_TEXT_DIM)


func _can_use_item_definition(item_id: StringName) -> bool:
	if _game_state == null or _game_state.get_item_count(item_id) <= 0:
		return false
	return _can_use_item.is_valid() and bool(_can_use_item.call(item_id))


func _on_use_item_pressed(item_id: StringName) -> void:
	if not _can_use_item_definition(item_id) or not _use_item.is_valid():
		return
	_use_item.call(item_id)
	refresh_inventory()


func _is_cancel_event(event: InputEventKey) -> bool:
	return (
		event.is_action_pressed(&"ui_cancel")
		or event.keycode == KEY_ESCAPE
		or event.physical_keycode == KEY_ESCAPE
	)
