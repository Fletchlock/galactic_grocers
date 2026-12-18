extends Node
class_name CourierManager


@export_group("Courier Scheduling")
@export_range(0, 60) var maximum_delay_minutes: int = 60
@export_range(0, 23) var immediate_dispatch_hour: int = 21


var scheduled_orders: Dictionary[int, int] = {}
var waiting_orders: Array[int] = []


# Initialization

func _ready() -> void:
	if not multiplayer.is_server():
		return

	OrderManager.order_packed.connect(_on_order_packed)
	DayManager.clock_updated.connect(_on_clock_updated)
	DayManager.day_started.connect(_on_day_started)


# Scheduling

func _on_order_packed(order: OrderData) -> void:
	var order_id: int = order.order_id

	if scheduled_orders.has(order_id):
		return

	if waiting_orders.has(order_id):
		return

	var current_time: int = (
		DayManager.current_hour * 60
		+ DayManager.current_minute
	)

	var delay: int = 0

	if DayManager.current_hour < immediate_dispatch_hour:
		delay = randi_range(0, maximum_delay_minutes)

	scheduled_orders[order_id] = current_time + delay

	print(
		"COURIER: Order #", order_id,
		" scheduled in ", delay,
		" game minutes."
	)

	_update_waiting_orders(current_time)


func _on_clock_updated(
	_day: int,
	hour: int,
	minute: int
) -> void:
	_update_waiting_orders(hour * 60 + minute)


func _update_waiting_orders(current_time: int) -> void:
	var due_orders: Array[int] = []

	for order_id: int in scheduled_orders:
		if current_time >= scheduled_orders[order_id]:
			due_orders.append(order_id)

	due_orders.sort_custom(
		func(a: int, b: int) -> bool:
			if scheduled_orders[a] == scheduled_orders[b]:
				return a < b

			return scheduled_orders[a] < scheduled_orders[b]
	)

	for order_id: int in due_orders:
		scheduled_orders.erase(order_id)
		waiting_orders.append(order_id)

		print(
			"COURIER: Order #", order_id,
			" ready for dispatch."
		)


# Dispatch queue

func has_waiting_courier() -> bool:
	return not waiting_orders.is_empty()


func get_next_order_id() -> int:
	if waiting_orders.is_empty():
		return -1

	return waiting_orders[0]


func mark_dispatched(order_id: int) -> void:
	waiting_orders.erase(order_id)


# Daily cleanup

func _on_day_started(_day: int) -> void:
	scheduled_orders.clear()
	waiting_orders.clear()
