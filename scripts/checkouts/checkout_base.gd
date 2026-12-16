extends Node3D
class_name CheckoutBase


const CHECKOUT_OUTLINE_MATERIAL: Material = preload(
	"res://assets/materials/outline_standard_material_3d.tres"
)


# ============================================================
# EXPORTED CONFIGURATION
# ============================================================

@export_group("Tutorial")
@export var checkout_exit_locked: bool = false


@export_group("Barcode Scanning")
@export_range(0.0, 90.0, 1.0) var barcode_angle_tolerance: float = 25.0
@export_range(0.01, 1.0, 0.01) var barcode_scan_distance: float = 0.10


# ============================================================
# NODE REFERENCES
# ============================================================

@onready var checkout_grid: CartGrid = _get_checkout_grid()
@onready var bag_grid: CartGrid = $BagGrid
@onready var checkout_camera: Camera3D = $CheckoutCamera

@onready var bag_mesh: MeshInstance3D = $BagGrid/BagMesh
@onready var bag_drop_collision: CollisionShape3D = (
	$BagGrid/BagDropArea/CollisionShape3D
)

@onready var checkout_instructions: CanvasLayer = (
	$CheckoutInstructions
)

@onready var checkout_area: Area3D = $CheckoutArea

@onready var cashier_area: Area3D = $Cashier/CashierArea
@onready var cashier_point: Marker3D = $Cashier/CashierPoint

@onready var scan_area: Area3D = $ScanArea

@onready var scanner_guidance: PulsingHighlight = (
	$GuidanceHighlights/ScannerHighlight
)

@onready var finish_guidance: PulsingHighlight = (
	$GuidanceHighlights/FinishCheckoutHighlight
)

@onready var bag_guidance: PulsingHighlight = (
	$GuidanceHighlights/BagHighlight
)


# ============================================================
# SHARED STATE
# ============================================================

var bag_outline: MeshInstance3D = null
var scanner_user_peer_id: int = 0
var checkout_ready_to_finish: bool = false

# ============================================================
# INITIALIZATION
# ============================================================

func _ready() -> void:
	bag_mesh.hide()

	checkout_grid.outline_material = CHECKOUT_OUTLINE_MATERIAL
	bag_grid.outline_material = CHECKOUT_OUTLINE_MATERIAL

	_create_bag_outline()


func get_interaction_prompt(player: CharacterBody3D) -> String:
	if not is_player_in_cashier_area(player):
		return ""

	if player.is_holding_equipment():
		return ""

	if scanner_user_peer_id != 0:
		return ""

	if player.network_is_pushing_cart:
		return ""

	if player.network_is_crouching:
		return ""

	return "Use Checkout"


func interact(player: CharacterBody3D) -> void:
	if player == null:
		return

	if player.held_item == null:
		if not get_interaction_prompt(player).is_empty():
			player.enter_checkout_mode(self)


func _get_checkout_grid() -> CartGrid:
	return get_node_or_null("CheckoutGrid") as CartGrid


func is_player_in_cashier_area(player: CharacterBody3D) -> bool:
	if not is_instance_valid(player):
		return false

	return cashier_area.overlaps_body(player)


func is_product_over_bag(product_visual: MeshInstance3D) -> bool:
	if not bag_mesh.visible:
		return false

	if not is_instance_valid(product_visual):
		return false

	var shape: BoxShape3D = bag_drop_collision.shape as BoxShape3D

	if shape == null:
		return false

	var product_center: Vector3 = product_visual.to_global(
		product_visual.get_aabb().get_center()
	)

	var local_center: Vector3 = bag_drop_collision.to_local(
		product_center
	)

	var bounds: AABB = AABB(
		-shape.size * 0.5,
		shape.size
	)

	return bounds.has_point(local_center)


func set_bag_drop_outline(should_show: bool) -> void:
	if is_instance_valid(bag_outline):
		bag_outline.visible = should_show and bag_mesh.visible


func get_checkout_camera() -> Camera3D:
	return checkout_camera


func show_checkout_instructions() -> void:
	checkout_instructions.show()


func hide_checkout_instructions() -> void:
	checkout_instructions.hide()


func is_mouse_over_scanner(mouse_position: Vector2) -> bool:

	var camera: Camera3D = checkout_camera

	if camera == null:
		return false

	var origin: Vector3 = camera.project_ray_origin(mouse_position)
	var direction: Vector3 = camera.project_ray_normal(mouse_position)

	var query := PhysicsRayQueryParameters3D.create(
		origin,
		origin + direction * 100.0
	)

	# ScanArea uses collision layer 256.
	query.collision_mask = scan_area.collision_layer
	query.collide_with_areas = true
	query.collide_with_bodies = false

	var result: Dictionary = (
		get_world_3d().direct_space_state.intersect_ray(query)
	)

	if result.is_empty():
		return false

	return result.get("collider") == scan_area


func is_mouse_over_checkout_area(
	mouse_position: Vector2
) -> bool:
	if not is_instance_valid(checkout_camera):
		return false

	var origin: Vector3 = (
		checkout_camera.project_ray_origin(mouse_position)
	)

	var direction: Vector3 = (
		checkout_camera.project_ray_normal(mouse_position)
	)

	var query := PhysicsRayQueryParameters3D.create(
		origin,
		origin + direction * 100.0
	)

	query.collision_mask = checkout_area.collision_layer
	query.collide_with_areas = true
	query.collide_with_bodies = false

	var result: Dictionary = (
		get_world_3d().direct_space_state.intersect_ray(query)
	)

	if result.is_empty():
		return false

	return result.get("collider") == checkout_area


func is_barcode_aligned(
	product: ProductData,
	product_visual: MeshInstance3D
) -> bool:
	if product == null:
		return false

	if not is_instance_valid(product_visual):
		return false

	if not is_instance_valid(scan_area):
		return false

	var barcode_world: Transform3D = (
		product_visual.global_transform
		* product.barcode_transform
	)

	# The barcode marker's +Z points outward from the product.
	var barcode_direction: Vector3 = (
		barcode_world.basis.z.normalized()
	)

	# The scanner's +Y points upward from its reading surface.
	var scanner_direction: Vector3 = (
		scan_area.global_basis.y.normalized()
	)

	var alignment: float = barcode_direction.dot(
		-scanner_direction
	)

	var minimum_alignment: float = cos(
		deg_to_rad(barcode_angle_tolerance)
	)

	if alignment < minimum_alignment:
		return false

	var distance: float = (
		barcode_world.origin.distance_to(
			scan_area.global_position
		)
	)

	return distance <= barcode_scan_distance


func _create_bag_outline() -> void:
	if bag_mesh == null or bag_mesh.mesh == null:
		return

	bag_outline = MeshInstance3D.new()
	bag_outline.name = "BagHoverOutline"

	# Copy the original bag mesh.
	bag_outline.mesh = bag_mesh.mesh

	# Match the bag's position, rotation, and scale.
	bag_outline.transform = bag_mesh.transform

	# Make the outline slightly larger than the original.
	bag_outline.scale *= Vector3(1.01, 1.01, 1.01)
	#bag_outline.position.y -= 0.025

	# Apply the existing outline material.
	bag_outline.material_override = CHECKOUT_OUTLINE_MATERIAL

	# Don't let the outline cast shadows.
	bag_outline.cast_shadow = (
		GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	)

	# Add it beside the original bag mesh.
	bag_mesh.get_parent().add_child(bag_outline)

	# Only show it when the mouse hovers over the bag.
	bag_outline.hide()


func is_mouse_over_bag(mouse_position: Vector2) -> bool:

	if not bag_mesh.visible or bag_mesh.mesh == null:
		return false

	var camera: Camera3D = checkout_camera

	if camera == null:
		return false

	var origin: Vector3 = camera.project_ray_origin(mouse_position)
	var direction: Vector3 = camera.project_ray_normal(mouse_position)

	# Reuse CartGrid's existing ray-to-mesh intersection function.
	var distance: float = bag_grid._get_ray_mesh_distance(
		origin,
		direction,
		bag_mesh
	)

	return distance >= 0.0


func update_checkout_hover_outline(
	mouse_position: Vector2,
	can_hover_products: bool
) -> void:

	# First, check whether the mouse is over a product.
	var product_index: int = -1

	if can_hover_products:
		product_index = checkout_grid.update_mouse_item_outline(
			mouse_position
		)
	else:
		checkout_grid.clear_mouse_item_outline()

	# If a product is highlighted, hide the bag outline.
	if product_index >= 0:
		if is_instance_valid(bag_outline):
			bag_outline.hide()

		return

	# Otherwise, check whether the mouse is over the bag.
	var over_bag: bool = is_mouse_over_bag(mouse_position)

	if is_instance_valid(bag_outline):
		bag_outline.visible = over_bag


func clear_checkout_hover_outlines() -> void:
	checkout_grid.clear_mouse_item_outline()

	if is_instance_valid(bag_outline):
		bag_outline.hide()


func set_scanner_guidance(enabled: bool) -> void:
	scanner_guidance.set_highlight(enabled)


func set_finish_guidance(enabled: bool) -> void:
	finish_guidance.set_highlight(enabled)


func set_bag_guidance(enabled: bool) -> void:
	bag_guidance.set_highlight(enabled)


func request_scanner_access(player: CharacterBody3D) -> void:
	if player == null:
		return

	if not player.is_multiplayer_authority():
		return

	if multiplayer.is_server():
		_server_request_scanner_access(
			player,
			player.get_multiplayer_authority()
		)
	else:
		request_scanner_access_rpc.rpc_id(
			1,
			player.get_path()
		)


@rpc("any_peer", "call_remote", "reliable")
func request_scanner_access_rpc(player_path: NodePath) -> void:
	if not multiplayer.is_server():
		return

	var peer_id: int = multiplayer.get_remote_sender_id()

	var player: CharacterBody3D = get_node_or_null(
		player_path
	) as CharacterBody3D

	if player == null:
		return

	if player.get_multiplayer_authority() != peer_id:
		return

	_server_request_scanner_access(player, peer_id)


func _server_request_scanner_access(
	player: CharacterBody3D,
	peer_id: int
) -> void:
	if not multiplayer.is_server():
		return

	if player == null or peer_id <= 0:
		return

	if not is_player_in_cashier_area(player):
		return

	if (
		player.network_holding_item
		or player.network_holding_restock_box
		or player.network_holding_restock_scanner
		or player.network_holding_mop
		or player.network_is_pushing_cart
		or player.network_is_crouching
		or player.is_holding_equipment()
	):
		return

	if scanner_user_peer_id != 0:
		return

	if not can_use_scanner(peer_id):
		return

	scanner_user_peer_id = peer_id
	sync_scanner_user.rpc(peer_id)

	if peer_id == multiplayer.get_unique_id():
		player._activate_checkout_mode(self)
	else:
		grant_scanner_access.rpc_id(
			peer_id,
			player.get_path()
		)


@rpc("authority", "call_local", "reliable")
func sync_scanner_user(peer_id: int) -> void:
	scanner_user_peer_id = peer_id


@rpc("authority", "call_remote", "reliable")
func grant_scanner_access(player_path: NodePath) -> void:
	var player: CharacterBody3D = get_node_or_null(
		player_path
	) as CharacterBody3D

	if player == null:
		return

	if not player.is_multiplayer_authority():
		return

	player._activate_checkout_mode(self)


func release_scanner_access(player: CharacterBody3D) -> void:
	if player == null:
		return

	var peer_id: int = player.get_multiplayer_authority()

	if multiplayer.is_server():
		_server_release_scanner_access(peer_id)
	else:
		release_scanner_access_rpc.rpc_id(1)


@rpc("any_peer", "call_remote", "reliable")
func release_scanner_access_rpc() -> void:
	if not multiplayer.is_server():
		return

	var peer_id: int = multiplayer.get_remote_sender_id()
	_server_release_scanner_access(peer_id)


func _server_release_scanner_access(peer_id: int) -> void:
	if not multiplayer.is_server():
		return

	if scanner_user_peer_id != peer_id:
		return

	_on_scanner_released()

	scanner_user_peer_id = 0
	sync_scanner_user.rpc(0)


func _on_scanner_released() -> void:
	pass


func can_use_scanner(_peer_id: int) -> bool:
	return true


# ============================================================
# FINISH CHECKOUT
# ============================================================

@rpc("authority", "call_local", "reliable")
func sync_checkout_ready_to_finish(enabled: bool) -> void:
	checkout_ready_to_finish = enabled
	set_finish_guidance(enabled)


func can_finish_checkout(player: CharacterBody3D) -> bool:
	if not is_instance_valid(player):
		return false

	if not checkout_ready_to_finish:
		return false

	if scanner_user_peer_id != player.get_multiplayer_authority():
		return false

	if player.network_holding_item:
		return false

	if checkout_grid.has_items():
		return false

	return true


func request_finish_checkout(player: CharacterBody3D) -> void:
	if not is_instance_valid(player):
		return

	if not player.is_multiplayer_authority():
		return

	if not can_finish_checkout(player):
		return

	if multiplayer.is_server():
		_server_finish_checkout(player)
	else:
		request_finish_checkout_rpc.rpc_id(
			1,
			player.get_path()
		)


@rpc("any_peer", "call_remote", "reliable")
func request_finish_checkout_rpc(
	player_path: NodePath
) -> void:
	if not multiplayer.is_server():
		return

	var peer_id: int = multiplayer.get_remote_sender_id()

	var player: CharacterBody3D = (
		get_node_or_null(player_path) as CharacterBody3D
	)

	if player == null:
		return

	if player.get_multiplayer_authority() != peer_id:
		return

	if not can_finish_checkout(player):
		return

	_server_finish_checkout(player)


func _server_finish_checkout(
	_player: CharacterBody3D
) -> void:
	pass
