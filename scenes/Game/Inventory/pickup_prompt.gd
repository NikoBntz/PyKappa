extends CanvasLayer
class_name TintinPickupPrompt

const PIXEL_FONT = preload("res://scenes/Game/Ryhtm-Minigame/PressStart2P-Regular.ttf")
const CONFIRMATION_SECONDS := 1.2
const PANEL_BG := Color("#11151c")
const PANEL_BORDER := Color("#55637a")
const TEXT_COLOR := Color("#fff6e8")

var _panel: PanelContainer
var _label: Label
var _token := 0


func _ready() -> void:
	layer = 20
	_build_ui()


func _build_ui() -> void:
	_panel = PanelContainer.new()
	_panel.name = "PickupPrompt"
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_panel.offset_left = -150.0
	_panel.offset_top = -46.0
	_panel.offset_right = 150.0
	_panel.offset_bottom = -14.0
	_panel.add_theme_stylebox_override("panel", _panel_style())
	add_child(_panel)

	_label = Label.new()
	_label.name = "Label"
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.add_theme_font_override("font", PIXEL_FONT)
	_label.add_theme_font_size_override("font_size", 8)
	_label.add_theme_color_override("font_color", TEXT_COLOR)
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(_label)

	_panel.visible = false


func show_prompt(text: String) -> void:
	_token += 1
	_set_text(text)


func show_confirmation(text: String) -> void:
	_token += 1
	var token := _token
	_set_text(text)
	await get_tree().create_timer(CONFIRMATION_SECONDS).timeout
	if token != _token:
		return
	hide_prompt()


func hide_prompt() -> void:
	_token += 1
	if _panel != null:
		_panel.visible = false


func is_prompt_visible() -> bool:
	return _panel != null and _panel.visible


func get_prompt_text() -> String:
	return _label.text if _label != null else ""


func _set_text(text: String) -> void:
	if _panel == null:
		return
	_label.text = text
	_panel.visible = not text.is_empty()


func _panel_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = PANEL_BG
	style.border_color = PANEL_BORDER
	style.set_border_width_all(2)
	style.set_content_margin_all(6)
	return style
