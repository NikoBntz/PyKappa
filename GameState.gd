extends Node

## Estado global compartido entre la casa y la ciudad.
## Se registra como Autoload "GameState" en project.godot.

var is_night: bool = false
var spawn_at_house_exit: bool = false
var escape_count: int = 0
var _inventory: Dictionary[StringName, int] = {}
var _collected_pickups: Dictionary[StringName, bool] = {}


func reset() -> void:
	is_night = false
	spawn_at_house_exit = false
	escape_count = 0
	clear_inventory()


func clear_inventory() -> void:
	_inventory.clear()
	_collected_pickups.clear()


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


func has_collected_pickup(pickup_id: StringName) -> bool:
	return _collected_pickups.get(pickup_id, false)


func collect_pickup(pickup_id: StringName, item_id: StringName) -> bool:
	if pickup_id.is_empty() or item_id.is_empty():
		push_warning("Pickup ID and inventory item ID must be valid.")
		return false
	if has_collected_pickup(pickup_id):
		return false
	if not add_item(item_id):
		return false
	_collected_pickups[pickup_id] = true
	return true
