extends CanvasLayer
class_name TintinChimneyDodgeMinigame

## Minijuego de la chimenea: Tintín lanza objetos desde la boca de la chimenea
## y el jugador debe esquivarlos moviéndose con A/D. Solo las teclas alfabéticas
## intervienen en la partida; los botones del panel de resultado siguen siendo
## clicables.

signal dodge_started(entry_point: StringName)
signal dodge_finished(victory: bool)

const PROJECTILE_SCRIPT := preload("res://scenes/Game/Dodge-Minigame/dodge_projectile.gd")
const INVENTORY_ROW_SCRIPT := preload("res://scenes/Game/Inventory/minigame_inventory_row.gd")

const MAX_HP := 100
const HIT_DAMAGE := 20
const SURVIVAL_SECONDS := 30.0
const PLAYER_SPEED := 210.0
const PLAYER_MIN_X := 26.0
const PLAYER_MAX_X := 454.0
const PLAYER_Y := 226.0
const PLAYER_HALF_SIZE := Vector2(11.0, 20.0)
const FIRST_SPAWN_DELAY := 0.8
const SPAWN_INTERVAL_START := 0.95
const SPAWN_INTERVAL_END := 0.38
const OBJECT_SPEED_START := 150.0
const OBJECT_SPEED_END := 235.0
const OBJECT_CLEANUP_Y := 290.0
const TINTIN_SPAWN_CENTER := Vector2(240.0, 88.0)

@export var auto_start := true
@export var entry_point: StringName = &"chimney"
@export var gameplay_config: TintinGameplayConfig = preload("res://resources/gameplay/gameplay_config.tres")

@onready var _shake_root: Control = $DodgeRoot/ShakeRoot
@onready var _tintin: AnimatedSprite2D = $DodgeRoot/ShakeRoot/Tintin
@onready var _player: AnimatedSprite2D = $DodgeRoot/ShakeRoot/Player
@onready var _objects_root: Control = $DodgeRoot/ShakeRoot/Objects
@onready var _player_bar: ProgressBar = $DodgeRoot/ShakeRoot/HUD/PlayerBar
@onready var _player_hp_label: Label = $DodgeRoot/ShakeRoot/HUD/PlayerHP
@onready var _time_bar: ProgressBar = $DodgeRoot/ShakeRoot/HUD/TimeBar
@onready var _time_value: Label = $DodgeRoot/ShakeRoot/HUD/TimeValue
@onready var _feedback_label: Label = $DodgeRoot/ShakeRoot/HUD/FeedbackLabel
@onready var _red_flash: ColorRect = $DodgeRoot/RedFlash
@onready var _result_panel: PanelContainer = $DodgeRoot/ResultPanel
@onready var _result_title: Label = $DodgeRoot/ResultPanel/VBox/ResultTitle
@onready var _result_body: Label = $DodgeRoot/ResultPanel/VBox/ResultBody
@onready var _continue_button: Button = $DodgeRoot/ResultPanel/VBox/ResultButtons/ContinueButton
@onready var _audio: AudioStreamPlayer = $AudioStreamPlayer

var _rng := RandomNumberGenerator.new()
var _objects: Array[TintinDodgeProjectile] = []
var _hp := MAX_HP
var _elapsed := 0.0
var _spawn_timer := FIRST_SPAWN_DELAY
var _active := false
var _finished := false
var _victory := false
var _move_left := false
var _move_right := false
var _standalone := false
var _shake_tween: Tween
var _flash_tween: Tween
var _feedback_tween: Tween
var _throw_stream: AudioStream
var _hit_stream: AudioStream
var _win_stream: AudioStream
var _lose_stream: AudioStream
var _game_state: Node
var _minigame_items: Array[TintinMinigameItemDefinition] = []
var _inventory_row: TintinMinigameInventoryRow
var _shield_active := false


func _ready() -> void:
	_rng.randomize()
	_standalone = auto_start
	_setup_audio()
	_game_state = get_node_or_null("/root/GameState")
	if _game_state == null:
		push_error("GameState is required to use minigame items.")
	if gameplay_config != null:
		_minigame_items = gameplay_config.minigame_items
	_continue_button.pressed.connect(_on_continue_pressed)
	_result_panel.visible = false
	_feedback_label.text = ""
	_feedback_label.modulate.a = 0.0
	_red_flash.color = Color(1.0, 0.06, 0.06, 0.0)
	_setup_inventory_row()
	_player.position = Vector2(240.0, PLAYER_Y)
	_tintin.play(&"idle_front")
	_player.play(&"idle_front")
	_refresh_hud()
	if auto_start:
		call_deferred("_auto_start")
	else:
		_set_visible(false)


func _process(delta: float) -> void:
	if not _active or _finished:
		return

	_elapsed = minf(_elapsed + delta, SURVIVAL_SECONDS)
	_update_player(delta)
	_update_spawning(delta)
	_update_objects(delta)
	_refresh_hud()

	if _elapsed >= SURVIVAL_SECONDS:
		_finish_dodge(true)


func _unhandled_input(event: InputEvent) -> void:
	if not _active or _finished:
		return
	if not (event is InputEventKey):
		return

	var key_event := event as InputEventKey
	if key_event.echo:
		return
	var code := key_event.keycode
	if code == 0:
		code = key_event.physical_keycode

	# Solo A/D: cualquier otra tecla se ignora por completo.
	if code == KEY_A:
		_move_left = key_event.pressed
		get_viewport().set_input_as_handled()
	elif code == KEY_D:
		_move_right = key_event.pressed
		get_viewport().set_input_as_handled()


func start_dodge(entry: StringName = &"") -> void:
	if _active:
		return
	if not entry.is_empty():
		entry_point = entry

	_active = true
	_finished = false
	_victory = false
	_hp = MAX_HP
	_elapsed = 0.0
	_spawn_timer = FIRST_SPAWN_DELAY
	_move_left = false
	_move_right = false
	_shield_active = false
	_player.position = Vector2(240.0, PLAYER_Y)
	_clear_objects()
	_setup_inventory_row()
	_inventory_row.set_active(true)
	_result_panel.visible = false
	_feedback_label.text = ""
	_feedback_label.modulate.a = 0.0
	_red_flash.color = Color(1.0, 0.06, 0.06, 0.0)
	_shake_root.position = Vector2.ZERO
	_set_visible(true)
	_refresh_hud()
	_inventory_row.refresh_inventory()
	dodge_started.emit(entry_point)


func configure_inventory(items: Array[TintinMinigameItemDefinition]) -> void:
	_minigame_items = items
	if is_node_ready():
		_setup_inventory_row()


func can_use_inventory_item(item_id: StringName) -> bool:
	if not _active or _finished or _game_state == null:
		return false
	if _game_state.get_item_count(item_id) <= 0:
		return false
	var item := _find_minigame_item(item_id)
	if item == null or not item.is_available_in(TintinMinigameItemDefinition.Target.DODGE):
		return false

	match item.effect:
		TintinMinigameItemDefinition.Effect.SINGLE_HIT_SHIELD:
			return not _shield_active and item.magnitude >= 1.0
		TintinMinigameItemDefinition.Effect.HEALTH_RESTORE:
			return _hp < MAX_HP and item.magnitude > 0.0
		TintinMinigameItemDefinition.Effect.CLEAR_TRAPS:
			return _has_active_projectile() and item.magnitude > 0.0
		_:
			return false


func use_inventory_item(item_id: StringName) -> bool:
	if not can_use_inventory_item(item_id):
		return false
	var item := _find_minigame_item(item_id)
	if item == null:
		return false

	var effect_applied := false
	match item.effect:
		TintinMinigameItemDefinition.Effect.SINGLE_HIT_SHIELD:
			_shield_active = true
			effect_applied = true
			_show_feedback("PARAGUAS LISTO", Color("#8fd8ff"))
		TintinMinigameItemDefinition.Effect.HEALTH_RESTORE:
			var previous_hp := _hp
			_hp = mini(MAX_HP, _hp + roundi(item.magnitude))
			effect_applied = _hp > previous_hp
			_refresh_hud()
		TintinMinigameItemDefinition.Effect.CLEAR_TRAPS:
			effect_applied = _clear_nearest_objects(roundi(item.magnitude)) > 0
			if effect_applied:
				_show_feedback("DESPEJADO", Color("#8fd8ff"))

	if not effect_applied:
		return false
	if not _game_state.consume_item(item_id):
		push_error("Could not consume minigame item '%s' after successful use." % item_id)
		return false
	_inventory_row.refresh_inventory()
	return true


func is_running() -> bool:
	return _active


func set_move_input(moving_left: bool, moving_right: bool) -> void:
	_move_left = moving_left
	_move_right = moving_right


func _auto_start() -> void:
	start_dodge(entry_point)


func _set_visible(value: bool) -> void:
	visible = value
	process_mode = Node.PROCESS_MODE_INHERIT if value else Node.PROCESS_MODE_DISABLED


func _progress() -> float:
	return clampf(_elapsed / SURVIVAL_SECONDS, 0.0, 1.0)


func _update_player(delta: float) -> void:
	var direction := 0.0
	if _move_left:
		direction -= 1.0
	if _move_right:
		direction += 1.0

	if is_zero_approx(direction):
		_play_player_animation(&"idle_front")
		return

	_player.position.x = clampf(
		_player.position.x + direction * PLAYER_SPEED * delta,
		PLAYER_MIN_X,
		PLAYER_MAX_X
	)
	_play_player_animation(&"walking_left" if direction < 0.0 else &"walking_right")


func _play_player_animation(animation_name: StringName) -> void:
	if _player.animation != animation_name:
		_player.play(animation_name)


func _update_spawning(delta: float) -> void:
	_spawn_timer -= delta
	if _spawn_timer > 0.0:
		return

	_spawn_projectile()
	# A partir de la mitad de la ronda puede caer más de un objeto a la vez.
	if _rng.randf() < lerpf(0.0, 0.35, _progress()):
		_spawn_projectile()
	_spawn_timer = lerpf(SPAWN_INTERVAL_START, SPAWN_INTERVAL_END, _progress())


func _spawn_projectile() -> void:
	var kind := _rng.randi_range(0, 2)
	var spawn_center := TINTIN_SPAWN_CENTER + Vector2(
		_rng.randf_range(-18.0, 18.0),
		_rng.randf_range(-4.0, 4.0)
	)
	var target := Vector2(
		clampf(
			_player.global_position.x + _rng.randf_range(-45.0, 45.0),
			10.0,
			470.0
		),
		_player.global_position.y
	)
	var speed := lerpf(OBJECT_SPEED_START, OBJECT_SPEED_END, _progress())
	var velocity := spawn_center.direction_to(target) * speed

	var projectile: TintinDodgeProjectile = PROJECTILE_SCRIPT.new()
	projectile.setup(kind, spawn_center, velocity, _rng.randf_range(-4.0, 4.0))
	_objects_root.add_child(projectile)
	_objects.append(projectile)
	_play_sound(_throw_stream)


func _update_objects(delta: float) -> void:
	var player_rect := Rect2(
		_player.global_position - PLAYER_HALF_SIZE,
		PLAYER_HALF_SIZE * 2.0
	)

	for projectile in _objects.duplicate():
		if not is_instance_valid(projectile):
			_objects.erase(projectile)
			continue

		projectile.advance(delta)

		if projectile.position.y > OBJECT_CLEANUP_Y:
			_objects.erase(projectile)
			projectile.queue_free()
			continue

		if projectile.get_hit_rect().intersects(player_rect):
			_objects.erase(projectile)
			projectile.queue_free()
			_take_hit()
			if _finished:
				return


func _take_hit() -> void:
	if not _active or _finished:
		return
	if _shield_active:
		_shield_active = false
		_show_feedback("BLOQUEO", Color("#8fd8ff"))
		return
	_hp = maxi(0, _hp - HIT_DAMAGE)
	_show_feedback("GOLPE  -%d" % HIT_DAMAGE, Color("#ff6b6b"))
	_flash_red()
	_shake_screen(4.0)
	_play_sound(_hit_stream)
	_refresh_hud()
	_inventory_row.refresh_inventory()
	if _hp <= 0:
		_finish_dodge(false)


func _finish_dodge(victory: bool) -> void:
	if _finished:
		return
	_finished = true
	_active = false
	_inventory_row.set_active(false)
	_victory = victory
	_move_left = false
	_move_right = false
	_clear_objects()
	_play_sound(_win_stream if victory else _lose_stream)
	_show_result(victory)


func _show_result(victory: bool) -> void:
	_result_title.text = "VICTORIA" if victory else "DERROTA"
	_result_title.add_theme_color_override(
		"font_color",
		Color("#ffe066") if victory else Color("#ff6b6b")
	)
	_result_body.text = (
		"Has esquivado todos los objetos de Tintín."
		if victory
		else "Tintín te ha alcanzado con sus objetos."
	)
	_continue_button.text = "REINTENTAR" if _standalone else "CONTINUAR"
	_result_panel.visible = true
	_continue_button.grab_focus()


func _on_continue_pressed() -> void:
	if _standalone:
		start_dodge(entry_point)
		return
	_set_visible(false)
	dodge_finished.emit(_victory)


func _clear_objects() -> void:
	for projectile in _objects:
		if is_instance_valid(projectile):
			projectile.queue_free()
	_objects.clear()


func _has_active_projectile() -> bool:
	for projectile in _objects:
		if is_instance_valid(projectile):
			return true
	return false


func _clear_nearest_objects(max_count: int) -> int:
	var cleared := 0
	while cleared < max_count:
		var nearest: TintinDodgeProjectile = null
		var nearest_distance := INF
		for projectile in _objects:
			if not is_instance_valid(projectile):
				continue
			var center := projectile.get_global_rect().get_center()
			var distance := center.distance_squared_to(_player.global_position)
			if distance < nearest_distance:
				nearest_distance = distance
				nearest = projectile
		if nearest == null:
			break
		_objects.erase(nearest)
		nearest.queue_free()
		cleared += 1
	return cleared


func _refresh_hud() -> void:
	_player_bar.max_value = MAX_HP
	_player_bar.value = _hp
	_player_hp_label.text = str(_hp)
	_time_bar.max_value = SURVIVAL_SECONDS
	_time_bar.value = _elapsed
	_time_value.text = "%ds" % maxi(0, ceili(SURVIVAL_SECONDS - _elapsed))


func _show_feedback(text: String, color: Color) -> void:
	_feedback_label.text = text
	_feedback_label.add_theme_color_override("font_color", color)
	_feedback_label.modulate.a = 1.0
	_feedback_label.scale = Vector2(1.15, 1.15)
	if _feedback_tween != null and _feedback_tween.is_valid():
		_feedback_tween.kill()
	_feedback_tween = create_tween()
	_feedback_tween.tween_property(_feedback_label, "scale", Vector2.ONE, 0.12)
	_feedback_tween.parallel().tween_property(_feedback_label, "modulate:a", 0.0, 0.55).set_delay(0.25)


func _flash_red() -> void:
	_red_flash.color = Color(1.0, 0.06, 0.06, 0.55)
	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()
	_flash_tween = create_tween()
	_flash_tween.tween_property(_red_flash, "color:a", 0.0, 0.35)


func _shake_screen(strength: float) -> void:
	if _shake_tween != null and _shake_tween.is_valid():
		_shake_tween.kill()
	_shake_root.position = Vector2.ZERO
	_shake_tween = create_tween()
	for i in range(6):
		var offset := Vector2(
			_rng.randf_range(-strength, strength),
			_rng.randf_range(-strength, strength)
		)
		_shake_tween.tween_property(_shake_root, "position", offset, 0.025)
	_shake_tween.tween_property(_shake_root, "position", Vector2.ZERO, 0.05)


func _setup_audio() -> void:
	if _audio == null:
		return
	_throw_stream = _make_tone(520.0, 0.06, 0.16)
	_hit_stream = _make_tone(150.0, 0.18, 0.34)
	_win_stream = _make_tone(990.0, 0.30, 0.26)
	_lose_stream = _make_tone(170.0, 0.34, 0.30)


func _play_sound(stream: AudioStream) -> void:
	if _audio == null or stream == null:
		return
	_audio.stream = stream
	_audio.pitch_scale = _rng.randf_range(0.9, 1.1)
	_audio.play()


func _setup_inventory_row() -> void:
	if _inventory_row == null:
		_inventory_row = INVENTORY_ROW_SCRIPT.new()
		_inventory_row.name = "InventoryQuickUse"
		_inventory_row.anchor_left = 0.5
		_inventory_row.anchor_right = 0.98
		_inventory_row.offset_top = 42.0
		_inventory_row.offset_bottom = 62.0
		_inventory_row.alignment = BoxContainer.ALIGNMENT_END
		_inventory_row.visible = false
		$DodgeRoot/ShakeRoot/HUD.add_child(_inventory_row)
	_inventory_row.configure(
		_minigame_items,
		TintinMinigameItemDefinition.Target.DODGE,
		_game_state,
		Callable(self, "can_use_inventory_item"),
		Callable(self, "use_inventory_item")
	)
	_inventory_row.set_active(_active and not _finished)


func _find_minigame_item(item_id: StringName) -> TintinMinigameItemDefinition:
	for item in _minigame_items:
		if item.item_id == item_id:
			return item
	return null


func _make_tone(frequency: float, duration: float, amplitude: float) -> AudioStreamWAV:
	var sample_rate := 22050
	var sample_count := maxi(1, roundi(sample_rate * duration))
	var data := PackedByteArray()
	data.resize(sample_count * 2)
	for i in range(sample_count):
		var t := float(i) / float(sample_rate)
		var envelope := 1.0 - float(i) / float(sample_count)
		envelope *= envelope
		var wave := sin(TAU * frequency * t)
		if frequency < 400.0:
			wave = signf(wave) * 0.7 + wave * 0.3
		var pcm := roundi(clampf(wave * envelope * amplitude, -1.0, 1.0) * 32767.0)
		data.encode_s16(i * 2, pcm)
	var tone := AudioStreamWAV.new()
	tone.format = AudioStreamWAV.FORMAT_16_BITS
	tone.mix_rate = sample_rate
	tone.data = data
	return tone
