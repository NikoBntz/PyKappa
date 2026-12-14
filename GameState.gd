extends Node

## Estado global compartido entre la casa y la ciudad.
## Se registra como Autoload "GameState" en project.godot.

signal pickup_respawned(pickup_id: StringName)
signal tintin_repel_ended

const CHURCH_SPECIAL_WAVES: Array[int] = [8, 12]
const CHURCH_REPEL_SECONDS := 30.0

var is_night: bool = false
var spawn_at_house_exit: bool = false
var escape_count: int = 0
var church_wave_pending := false
var tintin_repel_remaining := 0.0
var _inventory: Dictionary[StringName, int] = {}
var _pickup_states: Dictionary[StringName, Dictionary] = {}
var _pickup_clock: float = 0.0


func _ready() -> void:
	# El reloj de reaparición vive en el tiempo de juego: se detiene al pausar.
	process_mode = Node.PROCESS_MODE_PAUSABLE


func _process(delta: float) -> void:
	_pickup_clock += delta
	_expire_pickups()
	if tintin_repel_remaining <= 0.0:
		return
	tintin_repel_remaining = maxf(0.0, tintin_repel_remaining - delta)
	if tintin_repel_remaining == 0.0:
		tintin_repel_ended.emit()


func reset() -> void:
	is_night = false
	spawn_at_house_exit = false
	escape_count = 0
	church_wave_pending = false
	tintin_repel_remaining = 0.0
	clear_inventory()


func begin_church_wave() -> bool:
	if not is_night:
		return false
	church_wave_pending = true
	return true


func complete_church_wave() -> bool:
	if not is_night or not church_wave_pending:
		return false
	church_wave_pending = false
	return true


func repel_tintin_for(duration_seconds: float) -> void:
	if duration_seconds <= 0.0:
		push_warning("Tintin repel duration must be positive.")
		return
	tintin_repel_remaining = maxf(tintin_repel_remaining, duration_seconds)


func clear_inventory() -> void:
	_inventory.clear()
	for pickup_id in _pickup_states.keys():
		_pickup_states.erase(pickup_id)
		pickup_respawned.emit(pickup_id)
	_pickup_clock = 0.0


func get_item_count(item_id: StringName) -> int:
	return _inventory.get(item_id, 0)


func add_item(item_id: StringName, amount: int = 1) -> bool:
	if item_id.is_empty() or amount <= 0:
		push_warning("Inventory item ID and amount must be valid.")
		return false
	_inventory[item_id] = get_item_count(item_id) + amount
	return true


func consume_item(item_id: StringName, amount: int = 1) -> bool:
	if item_id.is_empty() or amount <= 0:
		push_warning("Inventory item ID and amount must be valid.")
		return false
	var current_count := get_item_count(item_id)
	if current_count < amount:
		return false
	if current_count == amount:
		_inventory.erase(item_id)
	else:
		_inventory[item_id] = current_count - amount
	return true


func is_pickup_available(pickup_id: StringName) -> bool:
	if pickup_id.is_empty():
		return false
	var state: Dictionary = _pickup_states.get(pickup_id, {})
	if state.is_empty():
		return true
	var respawn_at: float = state.get("respawn_at", INF)
	if is_inf(respawn_at):
		return false
	return _pickup_clock >= respawn_at


func has_collected_pickup(pickup_id: StringName) -> bool:
	if pickup_id.is_empty():
		return false
	return not is_pickup_available(pickup_id)


func get_pickup_respawn_remaining(pickup_id: StringName) -> float:
	var state: Dictionary = _pickup_states.get(pickup_id, {})
	if state.is_empty():
		return 0.0
	var respawn_at: float = state.get("respawn_at", INF)
	if is_inf(respawn_at):
		return INF
	return maxf(0.0, respawn_at - _pickup_clock)


func collect_pickup(
	pickup_id: StringName, item_id: StringName, respawn_seconds: float = 0.0
) -> bool:
	if pickup_id.is_empty() or item_id.is_empty():
		push_warning("Pickup ID and inventory item ID must be valid.")
		return false
	if not is_pickup_available(pickup_id):
		return false
	if not add_item(item_id):
		return false
	var respawn_at := (
		(_pickup_clock + respawn_seconds) if respawn_seconds > 0.0 else INF
	)
	_pickup_states[pickup_id] = {"respawn_at": respawn_at}
	return true


func respawn_pickup(pickup_id: StringName) -> void:
	if pickup_id.is_empty() or not _pickup_states.has(pickup_id):
		return
	_pickup_states.erase(pickup_id)
	pickup_respawned.emit(pickup_id)


func _expire_pickups() -> void:
	for pickup_id in _pickup_states.keys():
		var state: Dictionary = _pickup_states[pickup_id]
		var respawn_at: float = state.get("respawn_at", INF)
		if is_inf(respawn_at) or _pickup_clock < respawn_at:
			continue
		_pickup_states.erase(pickup_id)
		pickup_respawned.emit(pickup_id)
