
extends Node

signal finances_updated

# Financial state
var store_cash: float = 0.0
var total_sales: float = 0.0
var total_shoppers: int = 0
var last_purchase: float = 0.0

# Product display identifier -> quantity
var product_quantities: Dictionary = {}

# Physical restock boxes
var restock_boxes: Array[Dictionary] = []

# Physical restock carts
var restock_carts: Dictionary = {}


func reset_store() -> void:
	if not multiplayer.is_server():
		return

	store_cash = 0.0
	total_sales = 0.0
	total_shoppers = 0
	last_purchase = 0.0

	product_quantities.clear()
	restock_boxes.clear()
	restock_carts.clear()


func get_save_data() -> Dictionary:
	return {
		"store_cash": store_cash,
		"total_sales": total_sales,
		"total_shoppers": total_shoppers,
		"last_purchase": last_purchase,
		"product_quantities": product_quantities.duplicate(true),
		"restock_boxes": restock_boxes.duplicate(true),
		"restock_carts": restock_carts.duplicate(true)
	}


func load_save_data(data: Dictionary) -> void:
	if not multiplayer.is_server():
		return

	store_cash = float(data.get("store_cash", 0.0))
	total_sales = float(data.get("total_sales", 0.0))
	total_shoppers = int(data.get("total_shoppers", 0))
	last_purchase = float(data.get("last_purchase", 0.0))

	product_quantities = (
		data.get("product_quantities", {}) as Dictionary
	).duplicate(true)

	restock_boxes.clear()

	for box_data: Dictionary in data.get("restock_boxes", []):
		restock_boxes.append(box_data.duplicate(true))

	restock_carts = (
		data.get("restock_carts", {}) as Dictionary
	).duplicate(true)


func record_sale(amount: float) -> void:
	if not multiplayer.is_server():
		return

	if amount <= 0.0:
		return

	store_cash += amount
	total_sales += amount
	last_purchase = amount
	sync_finances()

func spend_cash(amount: float) -> bool:
	if not multiplayer.is_server():
		return false

	if amount <= 0.0:
		return false

	if amount > store_cash:
		return false

	store_cash -= amount
	sync_finances()
	return true

##################
# Signal functions
##################


func sync_finances() -> void:
	if not multiplayer.is_server():
		return

	_receive_finances.rpc(
		store_cash,
		total_sales,
		total_shoppers,
		last_purchase
	)

	finances_updated.emit()


@rpc("authority", "call_remote", "reliable")
func _receive_finances(
	cash: float,
	sales: float,
	shoppers: int,
	purchase: float
) -> void:
	store_cash = cash
	total_sales = sales
	total_shoppers = shoppers
	last_purchase = purchase

	finances_updated.emit()


func request_finances() -> void:
	if multiplayer.is_server():
		return

	_request_finances.rpc_id(1)


@rpc("any_peer", "call_remote", "reliable")
func _request_finances() -> void:
	if not multiplayer.is_server():
		return

	var peer_id: int = multiplayer.get_remote_sender_id()

	_receive_finances.rpc_id(
		peer_id,
		store_cash,
		total_sales,
		total_shoppers,
		last_purchase
	)


func capture_restock_boxes() -> void:
	if not multiplayer.is_server():
		return

	restock_boxes.clear()

	for node: Node in get_tree().get_nodes_in_group("restock_boxes"):
		if not node is RestockBox:
			continue

		var box: RestockBox = node as RestockBox
		
		if box.is_queued_for_deletion():
			continue

		if not is_instance_valid(box.product_data):
			continue

		if box.quantity <= 0:
			continue

		var product_path: String = box.product_data.resource_path

		if product_path.is_empty():
			push_warning("Restock box has product without resource path.")
			continue

		restock_boxes.append({
			"product_path": product_path,
			"quantity": box.quantity,
			"storage_slot_path": str(box.storage_slot_path),
			"position": [
				box.global_position.x,
				box.global_position.y,
				box.global_position.z
			],
			"rotation": [
				box.global_rotation.x,
				box.global_rotation.y,
				box.global_rotation.z
			]
		})

	print("RESTOCK BOXES CAPTURED: ", restock_boxes.size())


func capture_restock_carts() -> void:
	if not multiplayer.is_server():
		return

	restock_carts.clear()

	for node: Node in get_tree().get_nodes_in_group(
		"restock_carts"
	):
		var restock_cart: RestockCart = node as RestockCart

		if not is_instance_valid(restock_cart):
			continue

		if restock_cart.is_queued_for_deletion():
			continue

		restock_carts[str(restock_cart.get_path())] = {
			"position": [
				restock_cart.global_position.x,
				restock_cart.global_position.y,
				restock_cart.global_position.z
			],
			"rotation": [
				restock_cart.global_rotation.x,
				restock_cart.global_rotation.y,
				restock_cart.global_rotation.z
			]
		}

	print("RESTOCK CARTS CAPTURED: ", restock_carts.size())
	
	
func restore_restock_carts() -> void:
	if not multiplayer.is_server():
		return

	var restored_count: int = 0

	for cart_path: String in restock_carts:
		var restock_cart: RestockCart = (
			get_node_or_null(NodePath(cart_path))
			as RestockCart
		)

		if not is_instance_valid(restock_cart):
			push_warning(
				"Unable to restore restock cart: %s"
				% cart_path
			)
			continue

		var cart_data: Dictionary = restock_carts[cart_path]

		var position_data: Array = cart_data["position"]
		var rotation_data: Array = cart_data["rotation"]

		var restored_position: Vector3 = Vector3(
			float(position_data[0]),
			float(position_data[1]),
			float(position_data[2])
		)

		var restored_rotation: Vector3 = Vector3(
			float(rotation_data[0]),
			float(rotation_data[1]),
			float(rotation_data[2])
		)

		restock_cart.global_transform = Transform3D(
			Basis.from_euler(restored_rotation),
			restored_position
		)

		restock_cart.linear_velocity = Vector3.ZERO
		restock_cart.angular_velocity = Vector3.ZERO

		restock_cart.reset_physics_interpolation()

		restored_count += 1

	print("RESTOCK CARTS RESTORED: ", restored_count)
