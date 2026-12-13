extends CanvasLayer

const HEART_COUNT := 3
const HEART_SIZE := 9
const HEART_FULL_COLOR := Color("#d92626")
const HEART_EMPTY_COLOR := Color("#2b2b2b")
const HEART_OUTLINE_COLOR := Color("#000000")
const HEART_HIGHLIGHT_COLOR := Color("#ffffff")
const HEART_SHAKE_PIXELS := 1.68
const HEART_SHAKE_DURATION := 0.045
const MAIN_MENU_PATH := "res://scenes/MainMenu/MainMenu.tscn"
const GAME_SCENE_PATH := "res://scenes/Game/Game/game.tscn"
const HOUSE_SCENE_PATH := "res://scenes/Game/Game_House/game_house.tscn"
const DUEL_SCENE_PATH := "res://scenes/Game/Tintin_Duel/tintin_duel.tscn"

var forcejeos_actuales: int = 3
var forcejeos_maximos: int = 3

@onready var hearts_container: HBoxContainer = $FullScreen/HeartsContainer

var _full_heart_texture: ImageTexture
var _empty_heart_texture: ImageTexture
var _heart_rects: Array[TextureRect] = []
var _shake_tween: Tween
var _base_container_position := Vector2.ZERO


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_full_heart_texture = _create_heart_texture(true)
	_empty_heart_texture = _create_heart_texture(false)
	for child in hearts_container.get_children():
		var heart := child as TextureRect
		if heart == null:
			continue
		heart.mouse_filter = Control.MOUSE_FILTER_IGNORE
		heart.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		heart.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		heart.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		heart.custom_minimum_size = Vector2(15.12, 15.12)
		_heart_rects.append(heart)
	_base_container_position = hearts_container.position
	actualizar_forcejeos(forcejeos_actuales, forcejeos_maximos)
	_update_visibility()


func _process(_delta: float) -> void:
	_update_visibility()


func actualizar_forcejeos(restantes: int, maximos: int = 3) -> void:
	var previous_remaining := forcejeos_actuales
	forcejeos_maximos = maxi(0, maximos)
	forcejeos_actuales = clampi(restantes, 0, forcejeos_maximos)
	for index in _heart_rects.size():
		_heart_rects[index].texture = (
			_full_heart_texture if index < forcejeos_actuales else _empty_heart_texture
		)
	if forcejeos_actuales < previous_remaining:
		_shake_hearts()


func reiniciar_forcejeos() -> void:
	actualizar_forcejeos(HEART_COUNT, HEART_COUNT)


func _create_heart_texture(filled: bool) -> ImageTexture:
	var image := Image.create_empty(HEART_SIZE, HEART_SIZE, false, Image.FORMAT_RGBA8)
	var heart_pixels: Dictionary[Vector2i, bool] = {}
	var rows: Array[Array] = [
		[2, 3, 5, 6],
		[1, 2, 3, 4, 5, 6, 7],
		[0, 1, 2, 3, 4, 5, 6, 7, 8],
		[0, 1, 2, 3, 4, 5, 6, 7, 8],
		[1, 2, 3, 4, 5, 6, 7],
		[2, 3, 4, 5, 6],
		[3, 4, 5],
		[4],
	]
	for y in rows.size():
		for x in rows[y]:
			heart_pixels[Vector2i(x, y)] = true

	var fill_color := HEART_FULL_COLOR if filled else HEART_EMPTY_COLOR
	if not filled:
		fill_color.a = 0.68
	for y in HEART_SIZE:
		for x in HEART_SIZE:
			var pixel := Vector2i(x, y)
			if not heart_pixels.has(pixel):
				continue
			var is_outline := false
			for neighbor in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				if not heart_pixels.has(pixel + neighbor):
					is_outline = true
					break
			image.set_pixel(x, y, HEART_OUTLINE_COLOR if is_outline else fill_color)

	if filled:
		# Dos píxeles de brillo en la parte superior izquierda del corazón.
		image.set_pixel(2, 1, HEART_HIGHLIGHT_COLOR)
		image.set_pixel(3, 1, HEART_HIGHLIGHT_COLOR)
	return ImageTexture.create_from_image(image)


func _shake_hearts() -> void:
	if not is_instance_valid(hearts_container):
		return
	if _shake_tween != null and _shake_tween.is_running():
		_shake_tween.kill()
	hearts_container.position = _base_container_position
	_shake_tween = create_tween()
	_shake_tween.set_trans(Tween.TRANS_SINE)
	_shake_tween.set_ease(Tween.EASE_OUT)
	_shake_tween.tween_property(
		hearts_container, "position:x", _base_container_position.x - HEART_SHAKE_PIXELS, HEART_SHAKE_DURATION
	)
	_shake_tween.tween_property(
		hearts_container, "position:x", _base_container_position.x + HEART_SHAKE_PIXELS, HEART_SHAKE_DURATION * 2.0
	)
	_shake_tween.tween_property(
		hearts_container, "position:x", _base_container_position.x, HEART_SHAKE_DURATION
	)


func _update_visibility() -> void:
	var tree := get_tree()
	var scene := tree.current_scene
	visible = not tree.paused and _is_gameplay_scene(scene)


func _is_gameplay_scene(scene: Node) -> bool:
	if scene == null or scene.scene_file_path == MAIN_MENU_PATH:
		return false
	if scene.scene_file_path in [GAME_SCENE_PATH, HOUSE_SCENE_PATH, DUEL_SCENE_PATH]:
		return true

	# The node structure fallback also covers scene paths loaded through aliases.
	var has_player := scene.find_child("Main_Character", true, false) != null
	var has_city := scene.find_child("City", true, false) != null
	var has_house := scene.find_child("House", true, false) != null
	return has_player and (has_city or has_house)
