extends CanvasLayer
class_name TintinBattleMinigame

signal battle_started(entry_point: StringName)
signal battle_finished(victory: bool)

const TintinController = preload("res://scenes/characters/El_Tintin/tintin.gd")
const INVENTORY_ROW_SCRIPT := preload("res://scenes/Game/Inventory/minigame_inventory_row.gd")
const HIT_CIRCLE_SCENE := preload("res://scenes/Game/Ryhtm-Minigame/HitCircle.tscn")

const MAX_HP := 100
const CRITICAL_DAMAGE := 15
const NORMAL_DAMAGE := 10
const MISS_DAMAGE := 15
const PHASE1_DURATION := 3.0
const PHASE2_DURATION := 2.2
const TRAP_CHANCE := 0.3
const SPAWN_INTERVAL_MIN := 1.05
const SPAWN_INTERVAL_MAX := 1.45
const SPAWN_INTERVAL_MIN_PHASE2 := 0.85
const SPAWN_INTERVAL_MAX_PHASE2 := 1.15
# Como máximo tres burbujas a la vez: al espaciarlas en el tiempo el jugador
# tiene margen para reaccionar sin morir tan rápido.
const MAX_ACTIVE_NOTES := 3
const MIN_NOTE_DISTANCE := 92.0

@export var auto_start := true
@export var entry_point: StringName = &"second_window"
@export var gameplay_config: TintinGameplayConfig = preload("res://resources/gameplay/gameplay_config.tres")

@onready var _spawn_area: ReferenceRect = $BattleRoot/ShakeRoot/SpawnArea
@onready var _tintin_visual: TintinController = $BattleRoot/ShakeRoot/Tintin
@onready var _shake_root: Control = $BattleRoot/ShakeRoot
@onready var _player_bar: ProgressBar = $BattleRoot/ShakeRoot/HUD/PlayerBar
@onready var _player_hp_label: Label = $BattleRoot/ShakeRoot/HUD/PlayerHP
@onready var _tintin_bar: ProgressBar = $BattleRoot/ShakeRoot/HUD/TintinBar
@onready var _tintin_hp_label: Label = $BattleRoot/ShakeRoot/HUD/TintinHP
@onready var _phase_label: Label = $BattleRoot/ShakeRoot/HUD/PhaseLabel
@onready var _feedback_label: Label = $BattleRoot/ShakeRoot/HUD/FeedbackLabel
@onready var _red_flash: ColorRect = $BattleRoot/RedFlash
@onready var _result_panel: PanelContainer = $BattleRoot/ResultPanel
@onready var _result_title: Label = $BattleRoot/ResultPanel/VBox/ResultTitle
@onready var _result_body: Label = $BattleRoot/ResultPanel/VBox/ResultBody
@onready var _continue_button: Button = $BattleRoot/ResultPanel/VBox/ResultButtons/ContinueButton
@onready var _audio: AudioStreamPlayer = $AudioStreamPlayer

var _rng := RandomNumberGenerator.new()
var _active_circles: Array[TintinHitCircle] = []
var _player_hp := MAX_HP
var _tintin_hp := MAX_HP
var _battle_active := false
var _battle_finished := false
var _phase2 := false
var _spawn_accumulator := 0.7
var _external_tintin: Node = null
var _standalone := false
var _victory := false
var _shake_tween: Tween
var _flash_tween: Tween
var _feedback_tween: Tween
var _game_state: Node
var _minigame_items: Array[TintinMinigameItemDefinition] = []
var _inventory_row: TintinMinigameInventoryRow
var _custom_stream: AudioStream
var _hit_stream: AudioStream
var _critical_stream: AudioStream
var _miss_stream: AudioStream
var _phase_stream: AudioStream


func _ready() -> void:
	_rng.randomize()
	_standalone = auto_start
	_setup_audio()
	_game_state = get_node_or_null("/root/GameState")
	if _game_state == null:
		push_error("GameState is required to use minigame items.")
	if gameplay_config != null:
		_minigame_items = gameplay_config.minigame_items
	_connect_internal_tintin()
	_continue_button.pressed.connect(_on_continue_pressed)
	_result_panel.visible = false
	_feedback_label.text = ""
	_feedback_label.modulate.a = 0.0
	_red_flash.color = Color(1.0, 0.06, 0.06, 0.0)
	_refresh_hud()
	_setup_inventory_row()
	if auto_start:
		call_deferred("_auto_start")
	else:
		_set_battle_visible(false)


func _process(delta: float) -> void:
	if not _battle_active or _battle_finished:
		return
	_spawn_accumulator -= delta
	if _spawn_accumulator > 0.0:
		return
	if _active_circles.size() < MAX_ACTIVE_NOTES:
		_spawn_note()
	_spawn_accumulator = _roll_spawn_interval()


func _unhandled_input(event: InputEvent) -> void:
	if not _battle_active or _battle_finished:
		return
	if not (event is InputEventKey):
		return
	var key_event := event as InputEventKey
	if not key_event.pressed or key_event.echo:
		return
	var code := key_event.keycode
	if code == 0:
		code = key_event.physical_keycode
	# Durante el duelo solo se aceptan letras del abecedario. Otras teclas
	# (flechas, números, espacio...) no cuentan como fallo ni como acierto.
	if not TintinHitCircle.is_alphabet_key(code):
		return
	if _handle_key(code):
		get_viewport().set_input_as_handled()


func bind_external_tintin(tintin: Node) -> void:
	_external_tintin = tintin
	_standalone = false
	if tintin == null:
		return
	if not tintin.has_signal("encounter_started"):
		return
	var callback := Callable(self, "_on_tintin_encounter_started")
	if not tintin.is_connected("encounter_started", callback):
		tintin.connect("encounter_started", callback)


func start_battle(entry: StringName = &"") -> void:
	if _battle_active:
		return
	if not entry.is_empty():
		entry_point = entry
	_battle_active = true
	_battle_finished = false
	_victory = false
	_player_hp = MAX_HP
	_tintin_hp = MAX_HP
	_phase2 = false
	# Primer objeto con un pequeño retardo aleatorio para que las burbujas no
	# aparezcan todas al mismo tiempo.
	_spawn_accumulator = _rng.randf_range(0.6, SPAWN_INTERVAL_MIN)
	_clear_notes()
	_setup_inventory_row()
	_inventory_row.set_active(true)
	_result_panel.visible = false
	_feedback_label.text = ""
	_feedback_label.modulate.a = 0.0
	_red_flash.color = Color(1.0, 0.06, 0.06, 0.0)
	_shake_root.position = Vector2.ZERO
	_set_battle_visible(true)
	_refresh_hud()
	battle_started.emit(entry_point)


func configure_inventory(items: Array[TintinMinigameItemDefinition]) -> void:
	_minigame_items = items
	if is_node_ready():
		_setup_inventory_row()


func can_use_inventory_item(item_id: StringName) -> bool:
	if not _battle_active or _battle_finished or _game_state == null:
		return false
	if _game_state.get_item_count(item_id) <= 0:
		return false
	var item := _find_minigame_item(item_id)
	if item == null or not item.is_available_in(TintinMinigameItemDefinition.Target.RHYTHM):
		return false

	match item.effect:
		TintinMinigameItemDefinition.Effect.TIMING_GRACE:
			return _has_active_normal_note()
		TintinMinigameItemDefinition.Effect.HEALTH_RESTORE:
			return _player_hp < MAX_HP and item.magnitude > 0.0
		TintinMinigameItemDefinition.Effect.CLEAR_TRAPS:
			return _has_active_trap_note() and item.magnitude > 0.0
		TintinMinigameItemDefinition.Effect.ENEMY_DAMAGE:
			return _tintin_hp > 0 and item.magnitude > 0.0
		_:
			return false


func use_inventory_item(item_id: StringName) -> bool:
	if not can_use_inventory_item(item_id):
		return false
	var item := _find_minigame_item(item_id)
	if item == null:
		return false

	var effect_applied := false
	var damage_dealt := 0
	match item.effect:
		TintinMinigameItemDefinition.Effect.TIMING_GRACE:
			for circle in _active_circles:
				if (
					is_instance_valid(circle)
					and not circle.is_resolved()
					and not circle.is_trap
				):
					effect_applied = circle.extend_time(item.magnitude) or effect_applied
		TintinMinigameItemDefinition.Effect.HEALTH_RESTORE:
			var previous_hp := _player_hp
			_player_hp = mini(MAX_HP, _player_hp + roundi(item.magnitude))
			effect_applied = _player_hp > previous_hp
			_refresh_hud()
		TintinMinigameItemDefinition.Effect.CLEAR_TRAPS:
			var max_traps := roundi(item.magnitude)
			for circle in _active_circles.duplicate():
				if max_traps <= 0:
					break
				if (
					is_instance_valid(circle)
					and not circle.is_resolved()
					and circle.is_trap
				):
					circle.queue_free()
					max_traps -= 1
					effect_applied = true
		TintinMinigameItemDefinition.Effect.ENEMY_DAMAGE:
			var previous_tintin_hp := _tintin_hp
			_tintin_hp = maxi(0, _tintin_hp - roundi(item.magnitude))
			damage_dealt = previous_tintin_hp - _tintin_hp
			effect_applied = damage_dealt > 0
			if effect_applied:
				_refresh_hud()
				_check_phase()
				_check_battle_end()

	if not effect_applied:
		return false
	if not _game_state.consume_item(item_id):
		push_error("Could not consume minigame item '%s' after successful use." % item_id)
		return false
	if item.effect == TintinMinigameItemDefinition.Effect.TIMING_GRACE:
		_show_feedback("TIEMPO +", Color("#8fd8ff"))
	elif item.effect == TintinMinigameItemDefinition.Effect.CLEAR_TRAPS:
		_show_feedback("SIN TRAMPAS", Color("#8fd8ff"))
	elif item.effect == TintinMinigameItemDefinition.Effect.ENEMY_DAMAGE:
		_show_feedback("CRUZ -%d" % damage_dealt, Color("#8cffb0"))
	_inventory_row.refresh_inventory()
	return true


func _auto_start() -> void:
	if _tintin_visual != null and gameplay_config != null:
		_tintin_visual.configure(gameplay_config, _rng)
		_tintin_visual.reset_for_new_run(gameplay_config, _rng)
		if _tintin_visual.start_stalking(entry_point, true):
			return
	start_battle(entry_point)


func _connect_internal_tintin() -> void:
	if _tintin_visual == null:
		return
	if not _tintin_visual.encounter_started.is_connected(_on_tintin_encounter_started):
		_tintin_visual.encounter_started.connect(_on_tintin_encounter_started)


func _on_tintin_encounter_started(entry: StringName) -> void:
	start_battle(entry)


func _set_battle_visible(value: bool) -> void:
	visible = value
	process_mode = Node.PROCESS_MODE_INHERIT if value else Node.PROCESS_MODE_DISABLED


func _roll_spawn_interval() -> float:
	if _phase2:
		return _rng.randf_range(SPAWN_INTERVAL_MIN_PHASE2, SPAWN_INTERVAL_MAX_PHASE2)
	return _rng.randf_range(SPAWN_INTERVAL_MIN, SPAWN_INTERVAL_MAX)


func _spawn_note() -> void:
	var center := _find_spawn_center()
	if not center.is_finite():
		return
	var is_trap := _phase2 and _rng.randf() < TRAP_CHANCE
	var duration := PHASE2_DURATION if _phase2 else PHASE1_DURATION
	var circle := HIT_CIRCLE_SCENE.instantiate() as TintinHitCircle
	circle.configure(_rng, duration, is_trap)
	circle.set_managed_key_input(true)
	circle.position = center - Vector2(TintinHitCircle.NOTE_SIZE, TintinHitCircle.NOTE_SIZE) * 0.5
	circle.hit.connect(_on_circle_hit)
	circle.missed.connect(_on_circle_missed)
	circle.tree_exited.connect(_on_circle_tree_exited.bind(circle))
	_spawn_area.add_child(circle)
	_active_circles.append(circle)
	_inventory_row.refresh_inventory()


func _find_spawn_center() -> Vector2:
	var area_size := _spawn_area.size
	var margin := TintinHitCircle.NOTE_SIZE * 0.5 + 4.0
	if area_size.x <= margin * 2.0 or area_size.y <= margin * 2.0:
		return Vector2.INF
	for attempt in range(40):
		var center := Vector2(
			_rng.randf_range(margin, area_size.x - margin),
			_rng.randf_range(margin, area_size.y - margin)
		)
		var clear := true
		for other in _active_circles:
			if not is_instance_valid(other):
				continue
			if center.distance_to(other.get_center()) < MIN_NOTE_DISTANCE:
				clear = false
				break
		if clear:
			return center
	return Vector2.INF


func _handle_key(code: int) -> bool:
	if not TintinHitCircle.is_alphabet_key(code):
		return false
	var normal_candidates: Array[TintinHitCircle] = []
	var trap_candidates: Array[TintinHitCircle] = []
	for circle in _active_circles:
		if not is_instance_valid(circle) or circle.is_resolved():
			continue
		if circle.note_type != TintinHitCircle.NoteType.KEY:
			continue
		if circle.is_trap:
			trap_candidates.append(circle)
		else:
			normal_candidates.append(circle)

	var matching_normal: TintinHitCircle = null
	for circle in normal_candidates:
		if circle.keycode != code:
			continue
		if matching_normal == null or circle.get_time_left() < matching_normal.get_time_left():
			matching_normal = circle
	if matching_normal != null:
		matching_normal.press_key(code)
		return true

	var matching_trap: TintinHitCircle = null
	for circle in trap_candidates:
		if circle.keycode != code:
			continue
		if matching_trap == null or circle.get_time_left() < matching_trap.get_time_left():
			matching_trap = circle
	if matching_trap != null:
		matching_trap.press_key(code)
		return true

	if normal_candidates.is_empty():
		return false

	var wrong: TintinHitCircle = null
	for circle in normal_candidates:
		if wrong == null or circle.get_time_left() < wrong.get_time_left():
			wrong = circle
	if wrong != null:
		wrong.press_key(code)
		return true
	return false


func _on_circle_hit(kind: String, points: int) -> void:
	if not _battle_active or _battle_finished:
		return
	match kind:
		"critical":
			_tintin_hp = maxi(0, _tintin_hp - points)
			_show_feedback("CRITICO  -%d" % points, Color("#ffe066"))
			_shake_screen(4.0)
			_play_sound(_critical_stream)
		_:
			_tintin_hp = maxi(0, _tintin_hp - points)
			_show_feedback("BIEN  -%d" % points, Color("#8cffb0"))
			_play_sound(_hit_stream)
	_refresh_hud()
	_check_phase()
	_check_battle_end()


func _on_circle_missed(points: int) -> void:
	if not _battle_active or _battle_finished:
		return
	_player_hp = maxi(0, _player_hp - points)
	_show_feedback("FALLO  -%d" % points, Color("#ff6b6b"))
	_flash_red()
	_play_sound(_miss_stream)
	_refresh_hud()
	_check_battle_end()


func _on_circle_tree_exited(circle: TintinHitCircle) -> void:
	_active_circles.erase(circle)
	_inventory_row.refresh_inventory()


func _clear_notes() -> void:
	for circle in _active_circles.duplicate():
		if is_instance_valid(circle):
			circle.queue_free()
	_active_circles.clear()


func _refresh_hud() -> void:
	_player_bar.max_value = MAX_HP
	_player_bar.value = _player_hp
	_player_hp_label.text = str(_player_hp)
	_tintin_bar.max_value = MAX_HP
	_tintin_bar.value = _tintin_hp
	_tintin_hp_label.text = str(_tintin_hp)
	_phase_label.text = "FASE 2" if _phase2 else "FASE 1"
	_phase_label.add_theme_color_override(
		"font_color",
		Color("#ff8a5c") if _phase2 else Color("#9fd8ff")
	)


func _check_phase() -> void:
	if _phase2 or _tintin_hp <= 0:
		return
	if _tintin_hp >= MAX_HP * 0.5:
		return
	_phase2 = true
	_show_feedback("FASE 2", Color("#ff8a5c"))
	_play_sound(_phase_stream)
	_refresh_hud()


func _check_battle_end() -> void:
	if _tintin_hp <= 0:
		_finish_battle(true)
	elif _player_hp <= 0:
		_finish_battle(false)


func _finish_battle(victory: bool) -> void:
	if _battle_finished:
		return
	_battle_finished = true
	_battle_active = false
	_inventory_row.set_active(false)
	_victory = victory
	_clear_notes()
	_play_sound(_critical_stream if victory else _miss_stream)
	if _tintin_visual != null and _tintin_visual.get_state() == TintinController.State.ATTACKING:
		_tintin_visual.resolve_encounter()
	_show_result(victory)


func _show_result(victory: bool) -> void:
	_result_title.text = "VICTORIA" if victory else "DERROTA"
	_result_title.add_theme_color_override(
		"font_color",
		Color("#ffe066") if victory else Color("#ff6b6b")
	)
	_result_body.text = (
		"El Tintin retrocede. Has ganado el duelo musical."
		if victory
		else "El Tintin te ha vencido. La musica se apaga..."
	)
	_continue_button.text = "REINTENTAR" if _is_standalone() else "CONTINUAR"
	_result_panel.visible = true
	_continue_button.grab_focus()


func _is_standalone() -> bool:
	return _standalone and _external_tintin == null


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
		$BattleRoot/ShakeRoot/HUD.add_child(_inventory_row)
	_inventory_row.configure(
		_minigame_items,
		TintinMinigameItemDefinition.Target.RHYTHM,
		_game_state,
		Callable(self, "can_use_inventory_item"),
		Callable(self, "use_inventory_item")
	)
	_inventory_row.set_active(_battle_active and not _battle_finished)


func _find_minigame_item(item_id: StringName) -> TintinMinigameItemDefinition:
	for item in _minigame_items:
		if item.item_id == item_id:
			return item
	return null


func _has_active_normal_note() -> bool:
	for circle in _active_circles:
		if (
			is_instance_valid(circle)
			and not circle.is_resolved()
			and not circle.is_trap
			and circle.get_time_left() > 0.0
		):
			return true
	return false


func _has_active_trap_note() -> bool:
	for circle in _active_circles:
		if (
			is_instance_valid(circle)
			and not circle.is_resolved()
			and circle.is_trap
			and circle.get_time_left() > 0.0
		):
			return true
	return false


func _on_continue_pressed() -> void:
	if _is_standalone():
		if _tintin_visual != null and gameplay_config != null:
			_tintin_visual.reset_for_new_run(gameplay_config, _rng)
			if _tintin_visual.start_stalking(entry_point, true):
				return
		start_battle(entry_point)
		return
	_set_battle_visible(false)
	battle_finished.emit(_victory)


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
	_custom_stream = _audio.stream
	_hit_stream = _make_tone(880.0, 0.10, 0.28)
	_critical_stream = _make_tone(1320.0, 0.16, 0.30)
	_miss_stream = _make_tone(180.0, 0.20, 0.32)
	_phase_stream = _make_tone(660.0, 0.28, 0.24)


func _play_sound(stream: AudioStream) -> void:
	if _audio == null:
		return
	var chosen := _custom_stream if _custom_stream != null else stream
	if chosen == null:
		return
	_audio.stream = chosen
	_audio.pitch_scale = _rng.randf_range(0.9, 1.1)
	_audio.play()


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
