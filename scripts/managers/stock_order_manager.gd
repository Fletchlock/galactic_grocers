
extends Node

signal pending_order_updated(pending_orders: Dictionary)
signal placed_orders_updated
signal stock_order_result(success: bool, message: String)

# Product resource path -> quantity requested.
var pending_orders: Dictionary = {}

# Preserves the order in which products were added.
var pending_order_paths: Array[String] = []

# Placed stock orders awaiting delivery.
var placed_orders: Array[Dictionary] = []

var next_order_id: int = 1

# Ordering hours.
const ORDER_OPEN_HOUR: int = 7
const ORDER_CLOSE_HOUR: int = 22

# Delivery scheduling.
const ORDER_CUTOFF_HOUR: int = 12

const EVENING_DELIVERY_START: int = 18
const EVENING_DELIVERY_END: int = 19

const MORNING_DELIVERY_START: int = 8
const MORNING_DELIVERY_END: int = 9

const RESTOCK_BOX_SCENE: PackedScene = preload(
	"res://scenes/items/restock_box.tscn"
)
const DELIVERY_START_HOUR: int = 10
const DELIVERY_BOX_CAPACITY: int = 400
const DELIVERY_SPAWN_POINT_PATH: NodePath = NodePath(
	"/root/Main/ThirdPersonLevel/Deliveries/DeliverySpawnPoint"
)

@export_group("Delivery Stacking")
@export_range(1, 20, 1) var delivery_stack_height: int = 4
@export var delivery_horizontal_spacing: float = 0.12
@export var delivery_vertical_spacing: float = 0.25


func _ready() -> void:
	print(
		"STOCK MANAGER READY: instance_id=",
		get_instance_id(),
		" | path=",
		get_path()
	)
	if not DayManager.clock_updated.is_connected(_on_clock_updated):
		DayManager.clock_updated.connect(_on_clock_updated)
	
	get_tree().node_added.connect(_on_node_added)


func is_product_available_for_order(product_path: String) -> bool:
	for node: Node in get_tree().get_nodes_in_group(
		"product_displays"
	):
		if not is_instance_valid(node):
			continue

		var product: ProductData = node.get("product_data") as ProductData

		if product == null:
			continue

		if product.resource_path != product_path:
			continue

		if bool(node.get("is_unlocked")):
			return true

	return false


func set_pending_quantity(
		product_path: String,
		quantity: int
	) -> void:
	if not multiplayer.is_server():
		return
	
	if not is_ordering_window_open():
		return
	
	if product_path.is_empty():
		return
		
	if not is_product_available_for_order(product_path):
		return
		
	if quantity < 0 or quantity > 400:
		return

	if quantity > 0 and quantity < 10:
		return

	if not ResourceLoader.exists(product_path):
		return

	var product: ProductData = load(product_path) as ProductData

	if product == null:
		return

	if quantity == 0:
		pending_orders.erase(product_path)
		pending_order_paths.erase(product_path)
	else:
		if not pending_orders.has(product_path):
			pending_order_paths.append(product_path)

		pending_orders[product_path] = quantity
		
		print(
			"ORDER SUBMITTED: paths=",
			pending_order_paths,
			" | pending=",
			pending_orders
		)

	_sync_pending_orders.rpc(pending_orders, pending_order_paths)


@rpc("any_peer", "call_remote", "reliable")
func request_set_pending_quantity(
	product_path: String,
	quantity: int
) -> void:
	if not multiplayer.is_server():
		return

	set_pending_quantity(product_path, quantity)


func get_pending_quantity(product_path: String) -> int:
	return int(pending_orders.get(product_path, 0))


func get_pending_order_cost() -> float:
	var total_cost: float = 0.0

	for product_path: String in pending_orders:
		var quantity: int = int(
			pending_orders[product_path]
		)

		var product: ProductData = load(product_path) as ProductData

		if product == null:
			continue

		total_cost += product.reorder_cost * quantity

	return total_cost


func get_current_window_order_index() -> int:
	var current_day: int = DayManager.current_day
	var morning_window: bool = (
		DayManager.current_hour < ORDER_CUTOFF_HOUR
	)

	for index: int in range(placed_orders.size()):
		var order: Dictionary = placed_orders[index]

		if int(order["placed_day"]) != current_day:
			continue

		var order_morning_window: bool = (
			int(order["placed_hour"]) < ORDER_CUTOFF_HOUR
		)

		if morning_window == order_morning_window:
			return index

	return -1


func is_ordering_window_open() -> bool:
	return (
		DayManager.clock_running
		and DayManager.current_hour >= ORDER_OPEN_HOUR
		and DayManager.current_hour < ORDER_CLOSE_HOUR
	)


func _calculate_delivery_time() -> Dictionary:
	var delivery_day: int = DayManager.current_day
	var delivery_minutes: int = 0

	if DayManager.current_hour < ORDER_CUTOFF_HOUR:
		delivery_minutes = randi_range(
			EVENING_DELIVERY_START * 60,
			EVENING_DELIVERY_END * 60 - 1
		)
	else:
		delivery_day += 1

		delivery_minutes = randi_range(
			MORNING_DELIVERY_START * 60,
			MORNING_DELIVERY_END * 60 - 1
		)

	return {
		"day": delivery_day,
		"hour": floori(float(delivery_minutes) / 60.0),
		"minute": delivery_minutes % 60
	}


func _on_clock_updated(
	day: int,
	hour: int,
	minute: int
) -> void:
	if not multiplayer.is_server():
		return

	if not DayManager.clock_running:
		return

	if placed_orders.is_empty():
		return

	var current_time: int = (
		day * 1440
		+ hour * 60
		+ minute
	)

	var orders_changed: bool = false

	for index: int in range(
		placed_orders.size() - 1,
		-1,
		-1
	):
		var order: Dictionary = placed_orders[index]

		var delivery_time: int = (
			int(order["delivery_day"]) * 1440
			+ int(order["delivery_hour"]) * 60
			+ int(order["delivery_minute"])
		)

		if current_time < delivery_time:
			continue

		var delivered: bool = _spawn_delivery(order)

		orders_changed = true

		if delivered:
			print(
				"STOCK ORDER DELIVERED: #",
				order["id"]
			)

			placed_orders.remove_at(index)

	if orders_changed:
		_sync_placed_orders.rpc(placed_orders)


func place_pending_order() -> bool:
	if not multiplayer.is_server():
		return false

	if not is_ordering_window_open():
		return false

	if pending_orders.is_empty():
		return false

	# Validate every product before purchasing.
	for product_path: String in pending_orders:
		if not ResourceLoader.exists(product_path):
			return false

		if not is_product_available_for_order(product_path):
			return false

		var product: ProductData = load(product_path) as ProductData

		if product == null:
			return false

		if product.reorder_cost <= 0.0:
			return false

		var quantity: int = int(pending_orders[product_path])

		if quantity < 10 or quantity > 400:
			return false

	var total_cost: float = get_pending_order_cost()

	if total_cost <= 0.0:
		return false

	if not StoreManager.spend_cash(total_cost):
		return false

	# Look for an existing order in this ordering window.
	var existing_index: int = get_current_window_order_index()

	if existing_index >= 0:
		_add_to_placed_order(existing_index, total_cost)
	else:
		_create_placed_order(total_cost)

	pending_orders.clear()
	pending_order_paths.clear()

	_sync_pending_orders.rpc(
		pending_orders,
		pending_order_paths
	)

	_sync_placed_orders.rpc(placed_orders)

	return true


func _create_placed_order(total_cost: float) -> void:
	var delivery_time: Dictionary = _calculate_delivery_time()

	var order: Dictionary = {
		"id": next_order_id,
		"products": pending_orders.duplicate(true),
		"remaining_products": pending_orders.duplicate(true),
		"total_cost": total_cost,

		"placed_day": DayManager.current_day,
		"placed_hour": DayManager.current_hour,
		"placed_minute": DayManager.current_minute,

		"delivery_day": delivery_time["day"],
		"delivery_hour": delivery_time["hour"],
		"delivery_minute": delivery_time["minute"]
	}

	placed_orders.append(order)

	next_order_id += 1

	print("STOCK ORDER PLACED: ", order)


func _add_to_placed_order(
	index: int,
	additional_cost: float
) -> void:
	var order: Dictionary = placed_orders[index]

	var products: Dictionary = order["products"]
	var remaining_products: Dictionary = order["remaining_products"]

	for product_path: String in pending_orders:
		var additional_quantity: int = int(
			pending_orders[product_path]
		)

		products[product_path] = (
			int(products.get(product_path, 0))
			+ additional_quantity
		)

		remaining_products[product_path] = (
			int(remaining_products.get(product_path, 0))
			+ additional_quantity
		)

	order["total_cost"] = (
		float(order["total_cost"]) + additional_cost
	)

	placed_orders[index] = order

	print(
		"STOCK ORDER UPDATED: #",
		order["id"],
		" | Products: ",
		products
	)


func request_place_order() -> void:
	if multiplayer.is_server():
		_server_place_order(1)
	else:
		_request_place_order.rpc_id(1)


@rpc("any_peer", "call_remote", "reliable")
func _request_place_order() -> void:
	if not multiplayer.is_server():
		return

	var peer_id: int = multiplayer.get_remote_sender_id()

	_server_place_order(peer_id)


func _server_place_order(peer_id: int) -> void:
	if not multiplayer.is_server():
		return

	if DayManager.is_player_punched_out(peer_id):
		return

	var adding_to_order: bool = (
		get_current_window_order_index() >= 0
	)

	var success: bool = place_pending_order()

	var message: String = (
		"Stock order updated"
		if adding_to_order
		else "Stock order placed"
	)

	if not success:
		message = "Unable to place stock order"

		if pending_orders.is_empty():
			message = "No pending stock order"
		elif not is_ordering_window_open():
			message = "Stock ordering is closed"
		elif get_pending_order_cost() > StoreManager.store_cash:
			message = "Insufficient store cash"

	_send_order_result(peer_id, success, message)


func request_cancel_order() -> void:
	if multiplayer.is_server():
		_server_cancel_order(1)
	else:
		_request_cancel_order.rpc_id(1)


@rpc("any_peer", "call_remote", "reliable")
func _request_cancel_order() -> void:
	if not multiplayer.is_server():
		return

	var peer_id: int = multiplayer.get_remote_sender_id()

	_server_cancel_order(peer_id)


func _server_cancel_order(peer_id: int) -> void:
	if not multiplayer.is_server():
		return

	if DayManager.is_player_punched_out(peer_id):
		return

	if pending_orders.is_empty():
		return

	pending_orders.clear()
	pending_order_paths.clear()

	_sync_pending_orders.rpc(
		pending_orders,
		pending_order_paths
	)

	_send_order_result(
		peer_id,
		true,
		"Stock order cancelled"
	)


func _send_order_result(
	peer_id: int,
	success: bool,
	message: String
) -> void:
	if peer_id == 1:
		_receive_order_result(success, message)
	else:
		_receive_order_result.rpc_id(
			peer_id,
			success,
			message
		)


@rpc("authority", "call_remote", "reliable")
func _receive_order_result(
	success: bool,
	message: String
) -> void:
	stock_order_result.emit(success, message)


@rpc("authority", "call_local", "reliable")
func _sync_pending_orders(data: Dictionary, order_paths: Array) -> void:
	var paths_copy: Array = order_paths.duplicate()

	pending_orders = data.duplicate(true)

	pending_order_paths.clear()
	for product_path in paths_copy:
		pending_order_paths.append(str(product_path))

	pending_order_updated.emit(pending_orders)


@rpc("authority", "call_local", "reliable")
func _sync_placed_orders(data: Array) -> void:
	var orders_copy: Array = data.duplicate(true)

	placed_orders.clear()

	for order: Dictionary in orders_copy:
		placed_orders.append(order)

	placed_orders_updated.emit()


func request_stock_order_state() -> void:
	if multiplayer.is_server():
		return

	_request_stock_order_state.rpc_id(1)


@rpc("any_peer", "call_remote", "reliable")
func _request_stock_order_state() -> void:
	if not multiplayer.is_server():
		return

	var peer_id: int = multiplayer.get_remote_sender_id()

	_sync_pending_orders.rpc_id(
		peer_id,
		pending_orders,
		pending_order_paths
	)

	_sync_placed_orders.rpc_id(
		peer_id,
		placed_orders
	)


func _spawn_delivery(order: Dictionary) -> bool:
	var level: Node = get_tree().root.get_node_or_null(
		"Main/Game/ThirdPersonLevel"
	)

	if level == null:
		return false

	var deliveries: Node3D = level.get_node_or_null(
		"Deliveries"
	) as Node3D

	if deliveries == null:
		return false

	var spawn_point: Marker3D = deliveries.get_node_or_null(
		"DeliverySpawnPoint"
	) as Marker3D

	var spawner: MultiplayerSpawner = deliveries.get_node_or_null(
		"MultiplayerSpawner"
	) as MultiplayerSpawner

	if spawn_point == null or spawner == null:
		return false

	var remaining_products: Dictionary = order["remaining_products"]

	for product_path: String in remaining_products.keys():
		var remaining_quantity: int = int(
			remaining_products[product_path]
		)

		while remaining_quantity > 0:
			var box_quantity: int = mini(
				remaining_quantity,
				DELIVERY_BOX_CAPACITY
			)

			var box_transform: Transform3D = (
				_get_free_delivery_transform(
					deliveries,
					spawn_point
				)
			)

			var spawned_box: Node = spawner.spawn({
				"product_path": product_path,
				"quantity": box_quantity,
				"position": box_transform.origin,
				"rotation": box_transform.basis.get_euler()
			})

			if spawned_box == null:
				return false

			remaining_quantity -= box_quantity

			remaining_products[product_path] = (
				remaining_quantity
			)

		remaining_products.erase(product_path)

	return remaining_products.is_empty()


func _get_free_delivery_transform(
	deliveries: Node3D,
	spawn_point: Marker3D
) -> Transform3D:
	var box_index: int = 0

	var box_width: float = 0.5
	var box_height: float = 0.5

	while true:
		var stack_column: int = floori(
			float(box_index) / float(delivery_stack_height)
		)

		var stack_row: int = box_index % delivery_stack_height

		var local_offset: Vector3 = Vector3(
			float(stack_column) * (
				box_width + delivery_horizontal_spacing
			),
			float(stack_row) * (
				box_height + delivery_vertical_spacing
			),
			0.0
		)

		var box_transform: Transform3D = (
			spawn_point.global_transform
			* Transform3D(Basis.IDENTITY, local_offset)
		)

		var occupied: bool = false

		for child: Node in deliveries.get_children():
			if not child is RestockBox:
				continue

			var box: RestockBox = child as RestockBox

			if box.is_queued_for_deletion():
				continue

			if box.global_position.distance_to(
				box_transform.origin
			) < 0.1:
				occupied = true
				break

		if not occupied:
			return (
				deliveries.global_transform.affine_inverse()
				* box_transform
			)

		box_index += 1

	return Transform3D.IDENTITY


func _create_delivery_box(data: Variant) -> Node:
	var product_path: String = str(data["product_path"])
	var quantity: int = int(data["quantity"])
	var position: Vector3 = data["position"]

	var product: ProductData = load(product_path) as ProductData

	if product == null:
		return null

	var box: RestockBox = RESTOCK_BOX_SCENE.instantiate() as RestockBox

	box.product_data = product
	box.quantity = quantity
	box.position = position
	box.rotation = data["rotation"]

	return box


func _on_node_added(node: Node) -> void:
	if node.name != "MultiplayerSpawner":
		return

	if str(node.get_parent().name) != "Deliveries":
		return

	var spawner: MultiplayerSpawner = node as MultiplayerSpawner

	if spawner == null:
		return

	spawner.spawn_function = _create_delivery_box


func restore_saved_boxes() -> void:
	if not multiplayer.is_server():
		return

	if StoreManager.restock_boxes.is_empty():
		return

	var level: Node = get_tree().root.get_node_or_null(
		"Main/Game/ThirdPersonLevel"
	)

	if level == null:
		push_warning("Cannot restore restock boxes: store level not found.")
		return

	var deliveries: Node3D = level.get_node_or_null(
		"Deliveries"
	) as Node3D

	if deliveries == null:
		return

	var spawner: MultiplayerSpawner = deliveries.get_node_or_null(
		"MultiplayerSpawner"
	) as MultiplayerSpawner

	if spawner == null:
		return

	var restored_count: int = 0

	for box_data: Dictionary in StoreManager.restock_boxes:
		var position_data: Array = box_data["position"]
		var rotation_data: Array = box_data["rotation"]

		var global_position: Vector3 = Vector3(
			float(position_data[0]),
			float(position_data[1]),
			float(position_data[2])
		)

		var global_rotation: Vector3 = Vector3(
			float(rotation_data[0]),
			float(rotation_data[1]),
			float(rotation_data[2])
		)

		var global_basis: Basis = Basis.from_euler(global_rotation)

		var global_box_transform: Transform3D = Transform3D(
			global_basis,
			global_position
		)

		var local_box_transform: Transform3D = (
			deliveries.global_transform.affine_inverse()
			* global_box_transform
		)

		spawner.spawn({
			"product_path": str(box_data["product_path"]),
			"quantity": int(box_data["quantity"]),
			"position": local_box_transform.origin,
			"rotation": local_box_transform.basis.get_euler()
		})

		restored_count += 1

	print("RESTOCK BOXES RESTORED: ", restored_count)

# SAVE STATES

func get_save_data() -> Dictionary:
	return {
		"pending_orders": pending_orders.duplicate(true),
		"pending_order_paths": pending_order_paths.duplicate(),
		"placed_orders": placed_orders.duplicate(true),
		"next_order_id": next_order_id
	}


func load_save_data(data: Dictionary) -> void:
	if not multiplayer.is_server():
		return

	pending_orders = (
		data.get("pending_orders", {}) as Dictionary
	).duplicate(true)

	pending_order_paths.clear()

	for product_path: Variant in data.get(
		"pending_order_paths",
		[]
	):
		pending_order_paths.append(str(product_path))

	placed_orders.clear()

	for order: Dictionary in data.get("placed_orders", []):
		placed_orders.append(order.duplicate(true))

	next_order_id = maxi(
		1,
		int(data.get("next_order_id", 1))
	)

	# Backward compatibility with older stock orders.
	var legacy_orders: Dictionary = data.get(
		"confirmed_orders",
		{}
	)

	if not legacy_orders.is_empty():
		var previous_day: int = maxi(
			1,
			int(data.get("last_processed_day", 1))
		)

		placed_orders.append({
			"id": next_order_id,
			"products": legacy_orders.duplicate(true),
			"remaining_products": legacy_orders.duplicate(true),
			"total_cost": 0.0,

			"placed_day": previous_day,
			"placed_hour": 20,
			"placed_minute": 0,

			"delivery_day": previous_day + 1,
			"delivery_hour": 10,
			"delivery_minute": 0
		})

		next_order_id += 1

	_sync_pending_orders.rpc(
		pending_orders,
		pending_order_paths
	)

	_sync_placed_orders.rpc(placed_orders)


func reset_stock_orders() -> void:
	if not multiplayer.is_server():
		return

	pending_orders.clear()
	pending_order_paths.clear()
	placed_orders.clear()

	next_order_id = 1

	_sync_pending_orders.rpc(
		pending_orders,
		pending_order_paths
	)

	_sync_placed_orders.rpc(placed_orders)


func spawn_unlock_starter_stock(product_path: String) -> void:
	if not multiplayer.is_server():
		return

	if not ResourceLoader.exists(product_path):
		return

	var product: ProductData = load(product_path) as ProductData

	if product == null:
		return

	var level: Node = get_tree().root.get_node_or_null(
		"Main/Game/ThirdPersonLevel"
	)

	if level == null:
		push_warning("Starter stock: Level not found.")
		return

	var deliveries: Node3D = level.get_node_or_null(
		"Deliveries"
	) as Node3D

	if deliveries == null:
		return

	var spawn_point: Marker3D = deliveries.get_node_or_null(
		"DeliverySpawnPoint"
	) as Marker3D

	var spawner: MultiplayerSpawner = deliveries.get_node_or_null(
		"MultiplayerSpawner"
	) as MultiplayerSpawner

	if spawn_point == null or spawner == null:
		return

	var local_transform: Transform3D = (
		_get_free_delivery_transform(
			deliveries,
			spawn_point
		)
	)

	spawner.spawn({
		"product_path": product_path,
		"quantity": 10,
		"position": local_transform.origin,
		"rotation": local_transform.basis.get_euler()
	})

	print("STARTER STOCK SPAWNED: ", product.display_name, " x10")
