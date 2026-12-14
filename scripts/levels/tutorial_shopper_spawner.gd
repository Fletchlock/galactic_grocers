extends Node3D
class_name TutorialShopperSpawner


@export_group("Shopper")
@export var shopper_scene: PackedScene
@export var shopper_meshes: Array[Mesh] = []

@export_group("Navigation")
@export var shopper_parent: Node3D
@export var shopping_points_node: Node3D
@export var spawn_point: Marker3D
@export var enter_point: Marker3D
@export var exit_point: Marker3D

@export_group("Store Entrance")
@export var entrance_door: Area51AutomaticDoors


var allow_multiple_shoppers: bool = false

var active_shopper: ShopperAI = null
var active_shoppers: Array[ShopperAI] = []
var entering_shoppers: Array[ShopperAI] = []
var leaving_shoppers: Array[ShopperAI] = []


func spawn_tutorial_shopper(
	shopping_points: Array[Node3D]
) -> ShopperAI:
	if not multiplayer.is_server():
		return null

	if not allow_multiple_shoppers:
		if not active_shoppers.is_empty():
			return null

	if shopper_scene == null:
		return null

	if not is_instance_valid(shopper_parent):
		return null

	if not is_instance_valid(spawn_point):
		return null

	if not is_instance_valid(enter_point):
		return null

	if not is_instance_valid(exit_point):
		return null

	if not is_instance_valid(shopping_points_node):
		return null

	if not is_instance_valid(entrance_door):
		return null

	if shopping_points.is_empty():
		return null

	var selected_products: Array[ProductData] = []

	for display: Node3D in shopping_points:
		if not is_instance_valid(display):
			return null

		var product: ProductData = display.product_data

		if product == null:
			return null

		if selected_products.has(product):
			push_error("Tutorial: Duplicate shopping product.")
			return null

		selected_products.append(product)

		if display.quantity <= 0 or not display.is_unlocked:
			push_error(
				"Tutorial: Product unavailable: "
				+ product.display_name
			)

			return null

	var shopper: ShopperAI = (
		shopper_scene.instantiate() as ShopperAI
	)

	if shopper == null:
		return null

	shopper.tutorial_shopper = true
	shopper.tutorial_shopping_points.assign(shopping_points)

	shopper.shopping_points_node = shopping_points_node
	shopper.enter_point = enter_point
	shopper.exit_point = exit_point
	shopper.original_spawn_point = spawn_point

	if not shopper_meshes.is_empty():
		var selected_mesh: Mesh = shopper_meshes.pick_random()

		if selected_mesh != null:
			shopper.set_shopper_mesh(selected_mesh)

	shopper.position = shopper_parent.to_local(
		spawn_point.global_position
	)

	shopper.reached_enter_point.connect(
		_on_shopper_entered.bind(shopper)
	)

	shopper.finished_shopping.connect(
		_on_shopper_finished.bind(shopper)
	)

	shopper.leaving_store.connect(
		_on_shopper_leaving.bind(shopper)
	)

	shopper.tree_exiting.connect(
		_on_shopper_removed.bind(shopper),
		CONNECT_ONE_SHOT
	)

	active_shopper = shopper

	active_shoppers.append(shopper)
	entering_shoppers.append(shopper)

	_update_entrance_door()

	shopper_parent.add_child(shopper)

	print("TUTORIAL: Human customer spawned.")

	return shopper


# --------------------------------------------------
# SHOPPER TRACKING
# --------------------------------------------------


func _on_shopper_entered(shopper: ShopperAI) -> void:
	entering_shoppers.erase(shopper)

	_update_entrance_door()

	print("TUTORIAL: Human customer entered store.")


func _on_shopper_finished(shopper: ShopperAI) -> void:
	_remove_shopper(shopper)

	print("TUTORIAL: Human customer left store.")


func _on_shopper_leaving(shopper: ShopperAI) -> void:
	if not leaving_shoppers.has(shopper):
		leaving_shoppers.append(shopper)

	_update_entrance_door()

	print("TUTORIAL: Human customer leaving store.")


func _on_shopper_removed(shopper: ShopperAI) -> void:
	_remove_shopper(shopper)


func _remove_shopper(shopper: ShopperAI) -> void:
	active_shoppers.erase(shopper)
	entering_shoppers.erase(shopper)
	leaving_shoppers.erase(shopper)

	if active_shopper == shopper:
		active_shopper = null

		if not active_shoppers.is_empty():
			active_shopper = active_shoppers.back()

	_update_entrance_door()


# --------------------------------------------------
# ENTRANCE DOOR
# --------------------------------------------------


func _update_entrance_door() -> void:
	if not is_inside_tree():
		return

	if not is_instance_valid(entrance_door):
		return

	if not entrance_door.is_inside_tree():
		return

	if entrance_door.is_queued_for_deletion():
		return

	var passage_required: bool = (
		not entering_shoppers.is_empty()
		or not leaving_shoppers.is_empty()
	)

	entrance_door.set_locked(not passage_required)
