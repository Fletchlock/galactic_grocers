@tool
extends StorageSlot
class_name OrderBagSlot


func _ready() -> void:
	super._ready()

	if Engine.is_editor_hint():
		return

	add_to_group("order_bag_slots")
