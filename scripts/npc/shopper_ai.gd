extends CharacterBody3D
class_name ShopperAI


# Signals
signal reached_enter_point
signal checkout_completed(purchase_total: float)
signal finished_shopping
signal shopping_at_point(
	shopper: ShopperAI,
	shopping_point: Node3D,
	product: ProductData
)
signal leaving_store

# Character refs
@onready var body_mesh: MeshInstance3D = $Armature/Skeleton3D/npc_shopper_01
@onready var footstep_player: AudioStreamPlayer3D = $FootstepPlayer

var selected_shopper_mesh: Mesh = null

# Tutorial
@export_group("Tutorial")
@export var tutorial_shopper: bool = false
@export var tutorial_shopping_points: Array[Node3D] = []

# Shopping
@export_group("Shopping")
@export_range(1, 24) var shopping_min_points: int = 2
@export_range(1, 24) var shopping_start_max_points: int = 3
@export_range(1, 24) var shopping_max_points: int = 5
@export_range(1, 24) var shopping_min_quantity: int = 1
@export_range(1, 24) var shopping_start_max_quantity: int = 2
@export_range(1, 24) var shopping_max_quantity: int = 4
## Increase both upper limits by one every N days. Zero disables growth.
@export_range(0, 30) var shopping_growth_interval_days: int = 3

@export var shopping_idle_min: float = 1.0
@export var shopping_idle_max: float = 3.0
@export var shopping_start_delay_min: float = 1.0
@export var shopping_start_delay_max: float = 2.0
@export var shopping_wait_min: float = 2.0
@export var shopping_wait_max: float = 4.0

@export_group("Grab Animation Heights")
@export var grab_low_max_height: float = 0.6
@export var grab_mid_max_height: float = 1.3

@export_group("Shopping Wander")
@export var shopping_point_check_distance: float = 3.0
@export var shopping_wander_distance_min: float = 1.0
@export var shopping_wander_distance_max: float = 3.0

@export var network_is_grabbing: bool = false:
	set(value):
		if network_is_grabbing != value:
			network_is_grabbing = value
			_animation_dirty = true

@export var network_grab_animation: StringName = &"":
	set(value):
		if network_grab_animation != value:
			network_grab_animation = value
			_animation_dirty = true


@export_group("Navigation References")
@export var shopping_points_node: Node3D
@export var exit_point: Marker3D
@export var enter_point: Marker3D


var shopping_points: Array[Node3D] = [] # This is a list of avialable points to shpo at.
var shopping_list: Array[Node3D] = [] # This is a list of shopping_points that they are going to.
var purchased_items: Array[ProductData] = [] # The items the AI has taken. ProductData array
var current_shopping_index: int = 0
var shopping_idle_timer: float = 0.0
var shopping_wait_timer: float = 0.0
var checkout_sale_recorded: bool = false
var current_shopping_point: Node3D = null
var shopping_point_checked: bool = false
var is_grabbing: bool = false

# Shopper Experience / Rating
var experience: ShopperExperience = null
var missed_shopping_items: int = 0

# AI Movement and rotation
@export var rotation_speed: float = 10.0
@export var speed: float = 2.25
var target_rotation: float = 0.0

# Visual departure
var original_spawn_point: Marker3D = null
var assigned_vehicle: AIVehicle = null
var store_exit_completed: bool = false
var exit_retry_count: int = 0
var return_retry_count: int = 0

const MAX_EXIT_RETRIES: int = 3
const MAX_RETURN_RETRIES: int = 3

var return_stuck_timer: float = 0.0
var return_last_position: Vector3 = Vector3.ZERO

const RETURN_STUCK_TIMEOUT: float = 5.0
const RETURN_MIN_MOVEMENT: float = 0.1

# Animations
var _animation_dirty: bool = true
var current_animation: StringName = &""
@onready var skeleton_ik_node: SkeletonIK3D = $Armature/Skeleton3D/SkeletonIK3D
@onready var bag_mesh: MeshInstance3D = $Armature/Skeleton3D/BoneAttachment3D/BagMesh

# Blink
@export_group("Blink")
@export var blink_min_time: float = 2.5 ## Minimum time to wait before a blink.
@export var blink_max_time: float = 6.5 ## Maximum time to wait before a blink.
@export var blink_duration: float = 0.14 ## How long it takes for the eyes to close and reopen.
@export var blink_min_value: float = 0.32 ## Shape key value when the eyes are normally open.
@export var blink_max_value: float = 1.65 ## Shape key value when the eyes are fully closed.
@export_range(0.0, 1.0) var double_blink_chance: float = 0.08 ## Chance of a second blink after a normal blink.
@export var double_blink_delay: float = 0.10 ## Delay between the first and second blink.
var blink_timer := 0.0
var blink_progress := -1.0
var double_blink_pending := false
var bagging_timer: float = 0.0
var closed_idle_timer: float = 0.0

# Look at others when in proximity
@export_group("Idle Look")
@export var look_distance: float = 5.0 ## Maximum distance to look at another player.
@export var look_speed: float = 5.0 ## Speed at which the head turns toward another player.
@export var look_back_speed: float = 1.0 ## Speed at which the head turns away from another player.
@export_range(0.0, 180.0) var look_angle: float = 70.0 ## Maximum angle from forward that the character will look.

@onready var players_node: Node3D = get_node_or_null("../../Players")
@onready var look_at_modifier: LookAtModifier3D = $Armature/Skeleton3D/LookAtModifier3D
var look_target: Node3D = null

# Network replication
@export var state: State = State.IDLE:
	set(value):
		if state == value:
			return
		state = value
		_animation_dirty = true

		if is_node_ready() and value == State.BAGGING_IDLE:
			set_bag_active(true)

@export_group("Network Smoothing")
@export var network_smoothing_speed: float = 12.0

@onready var armature: Node3D = $Armature
@onready var thought_bubble: ShopperThoughtBubble = $Armature/ThoughtBubble

var _armature_original_rotation: Quaternion = Quaternion.IDENTITY
var _visual_position: Vector3 = Vector3.ZERO
var _visual_rotation: Quaternion = Quaternion.IDENTITY



# States
enum State {
	IDLE,
	WAITING_TO_MOVE,
	MOVING,
	ENTERING,
	CLOSED_IDLE,
	SHOPPING,
	SHOPPING_IDLE,
	SHOPPING_WAITING,
	SHOPPING_WAITING_IDLE,
	CHECKOUT,
	CHECKOUT_IDLE,
	BAGGING,
	BAGGING_IDLE,
	CHECKOUT_LINEUP,
	CHECKOUT_WAITING,
	CHECKOUT_QUEUE_FULL,
	EXITING,
	RETURNING_TO_SPAWN
}


# Timers
@export var idle_wait_time_min: float = 3.0
@export var idle_wait_time_max: float = 6.0
var idle_timer_count: float = 0 # internal countdown timer
var stuck_timer: float = 2.0 # If AI gets stuck in avoidance hell
var last_position: Vector3 = Vector3.ZERO
var checkout_retry_timer: float = 0.0

# Node Refs
@onready var navigation_agent_3d: NavigationAgent3D = $NavigationAgent3D



func set_shopper_mesh(new_mesh: Mesh) -> void:
	selected_shopper_mesh = new_mesh

	if is_node_ready():
		body_mesh.mesh = selected_shopper_mesh
	else:
		$Armature/Skeleton3D/npc_shopper_01.mesh = selected_shopper_mesh



func _ready() -> void:
	add_to_group("shopper_ai")
	set_bag_active(state == State.BAGGING_IDLE)
	blink_timer = randf_range(blink_min_time, blink_max_time)

	_armature_original_rotation = armature.quaternion
	_visual_position = armature.global_position
	_visual_rotation = armature.global_basis.get_rotation_quaternion()

	if not multiplayer.is_server():
		return

	if shopping_points_node == null:
		shopping_points_node = get_node_or_null("../Items") as Node3D

	if enter_point == null:
		enter_point = get_node_or_null("../EnterPoint") as Marker3D

	if exit_point == null:
		exit_point = get_node_or_null("../ExitPoint") as Marker3D

	experience = ShopperExperience.new(
		ReputationManager.get_starting_experience()
	)
	experience.reaction_requested.connect(thought_bubble.show_reaction)
	collect_shopping_points()

	var start_delay: float = randf_range(
		shopping_start_delay_min,
		shopping_start_delay_max
	)
	await get_tree().create_timer(start_delay).timeout

	go_to_enter()


func _process(delta: float) -> void:
	blink(delta)
	update_idle_look(delta)

	if not is_multiplayer_authority():
		_update_network_visuals(delta)

	# Apply state and grab properties together after replication.
	if _animation_dirty:
		_animation_dirty = false
		update_animation()


func _physics_process(delta: float) -> void:
	if not is_multiplayer_authority():
		return
		
	velocity += get_gravity() * delta

	match state:
		State.IDLE:
			_on_idle()

		State.WAITING_TO_MOVE:
			_on_waiting_to_move(delta)

		State.MOVING:
			_on_moving(delta)
			
		State.ENTERING:
			_on_moving(delta)
			
		State.CLOSED_IDLE:
			_on_closed_idle(delta)

		State.SHOPPING:
			_on_moving(delta)

		State.SHOPPING_IDLE:
			_on_shopping_idle(delta)
			
		State.SHOPPING_WAITING:
			_on_shopping_waiting(delta)
			
		State.SHOPPING_WAITING_IDLE:
			_on_shopping_waiting_idle(delta)
			
		State.CHECKOUT:
			_on_moving(delta)
		
		State.BAGGING:
			_on_moving(delta)
			
		State.BAGGING_IDLE:
			_on_bagging_idle(delta)
			
		State.CHECKOUT_LINEUP:
			_on_moving(delta)
			
		State.CHECKOUT_QUEUE_FULL:
			_on_checkout_queue_full(delta)

		State.EXITING:
			_on_moving(delta)
		
		State.RETURNING_TO_SPAWN:
			_on_moving(delta)

	# ONLY call move_and_slide here for non-moving states (like standing idle)
	if state not in [
		State.ENTERING,
		State.MOVING,
		State.SHOPPING,
		State.SHOPPING_WAITING,
		State.CHECKOUT,
		State.CHECKOUT_LINEUP,
		State.BAGGING,
		State.EXITING,
		State.RETURNING_TO_SPAWN
	]:
		move_and_slide()

	
	rotation.y = lerp_angle(rotation.y, target_rotation, rotation_speed * delta)


func _on_idle():
	velocity = Vector3.ZERO
	navigation_agent_3d.velocity = Vector3.ZERO
	idle_timer_count = randf_range(idle_wait_time_min, idle_wait_time_max)
	state = State.WAITING_TO_MOVE
	

func _on_waiting_to_move(delta: float) -> void:
	idle_timer_count -= delta

	if idle_timer_count <= 0.0:
		var target: Vector3 = get_new_target_location()
		set_navigation_target(target)
		state = State.MOVING



func _on_closed_idle(delta: float) -> void:
	velocity = Vector3.ZERO
	navigation_agent_3d.velocity = Vector3.ZERO

	closed_idle_timer -= delta

	if closed_idle_timer <= 0.0:
		go_to_exit()


func get_new_target_location(shopping_wander: bool = false) -> Vector3:
	# 1. Get a random direction vector on a flat 2D plane (X and Z)
	var random_direction = Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0)).normalized()
	# 2. Multiply by a random distance between 5.0 and 10.0
	var random_distance = randf_range(10.0, 20.0)
	# 3. Add to your current position
	
	if shopping_wander:
		random_distance = randf_range(
			shopping_wander_distance_min,
			shopping_wander_distance_max
		)
	
	return global_transform.origin + (random_direction * random_distance)


# ---------------------------------------------------------
# Shopping
# ---------------------------------------------------------

func collect_shopping_points() -> void:
	shopping_points.clear()

	for child: Node in shopping_points_node.get_children():
		if not child is Node3D:
			continue

		if not child.has_method("ai_take_product"):
			continue

		if not bool(child.get("is_unlocked")):
			continue

		shopping_points.append(child as Node3D)


func _shopping_limit(start_limit: int, final_limit: int) -> int:
	var days_elapsed: int = maxi(0, DayManager.current_day - 1)
	var growth: int = 0
	if shopping_growth_interval_days > 0:
		growth = floori(float(days_elapsed) / float(shopping_growth_interval_days))
	return mini(start_limit + growth, final_limit)


func _has_listed_product(product: ProductData) -> bool:
	for point: Node3D in shopping_list:
		var listed: ProductData = point.get("product_data") as ProductData
		if listed != null and listed.item_id == product.item_id:
			return true
	return false


func start_shopping() -> void:
	shopping_list.clear()
	missed_shopping_items = 0

	if tutorial_shopper:
		shopping_list.assign(tutorial_shopping_points)

	else:
		if shopping_points.is_empty():
			push_warning("Shopper has no ShoppingPoints.")
			return

		var available_points: Array[Node3D] = shopping_points.duplicate()
		available_points.shuffle()

		var max_points: int = mini(
			_shopping_limit(shopping_start_max_points, shopping_max_points),
			available_points.size()
		)

		var min_points: int = mini(
			shopping_min_points,
			max_points
		)

		var shopping_count: int = randi_range(
			min_points,
			max_points
		)

		for point: Node3D in available_points:
			var product: ProductData = point.get("product_data") as ProductData
			if product == null or _has_listed_product(product):
				continue
			shopping_list.append(point)
			if shopping_list.size() == shopping_count:
				break

	if shopping_list.is_empty():
		push_warning("Shopper has an empty shopping list.")
		return

	current_shopping_index = 0

	go_to_next_shopping_point()


func go_to_next_shopping_point() -> void:
	if current_shopping_index >= shopping_list.size():
		if experience != null:
			if missed_shopping_items == 0:
				experience.increase(
					ShopperExperience.ALL_ITEMS_FOUND_BONUS,
					"Found all shopping items",
					#ShopperExperience.Reaction.HAPPY
				)

		go_to_checkout()
		return

	var shopping_point: Node3D = shopping_list[current_shopping_index]
	current_shopping_point = shopping_point
	shopping_point_checked = false

	var shopper_point: Marker3D = shopping_point.get_node("AIShopperPoint")

	var target_position: Vector3 = shopper_point.global_position
	target_position.y = global_position.y

	set_navigation_target(target_position)

	state = State.SHOPPING


func try_replace_failed_shopping_point() -> bool:
	release_shopping_point()

	if tutorial_shopper:
		return false

	if current_shopping_index >= shopping_list.size():
		return false

	for candidate: Node3D in shopping_points:
		if not bool(candidate.get("is_unlocked")):
			continue
			
		if shopping_list.has(candidate):
			continue

		if not candidate.has_method("ai_take_product"):
			continue

		var candidate_product: ProductData = (
			candidate.get("product_data") as ProductData
		)

		if candidate_product == null or _has_listed_product(candidate_product):
			continue

		var candidate_quantity: int = int(candidate.get("quantity"))

		if candidate_quantity <= 0:
			continue

		if not is_shopping_point_available(candidate):
			continue

		shopping_list[current_shopping_index] = candidate
		return true

	return false


func go_to_checkout() -> void:
	var checkout: Checkout = (
		get_tree().get_first_node_in_group("checkout") as Checkout
	)

	if checkout == null:
		push_warning("Shopper could not find the Checkout node.")
		return

	var target_point: Marker3D = checkout.request_checkout(self)

	if target_point == null:
		velocity = Vector3.ZERO
		navigation_agent_3d.velocity = Vector3.ZERO
		checkout_retry_timer = 1.0
		state = State.CHECKOUT_QUEUE_FULL
		return

	set_navigation_target(target_point.global_position)

	if target_point == checkout.checkout_point:
		state = State.CHECKOUT
	else:
		state = State.CHECKOUT_LINEUP


func checkout_scanning_completed() -> void:
	if not multiplayer.is_server():
		return

	if checkout_sale_recorded:
		return

	if not purchased_items.is_empty():
		for product: ProductData in purchased_items:
			if product == null:
				return

	# Calculate and record the purchase total after all items are scanned.
	var purchase_total: float = 0.0

	for product: ProductData in purchased_items:
		purchase_total += product.product_price

	checkout_sale_recorded = true
	checkout_completed.emit(purchase_total)
	
	if experience != null:
		experience.react_at_checkout()
		ReputationManager.submit_experience(experience)
	
	var checkout: Checkout = (
		get_tree().get_first_node_in_group("checkout")
		as Checkout
		)

	if checkout != null:
		checkout.customer_finished_checkout(self)


func _on_checkout_queue_full(delta: float) -> void:
	velocity = Vector3.ZERO
	navigation_agent_3d.velocity = Vector3.ZERO

	checkout_retry_timer -= delta

	if checkout_retry_timer <= 0.0:
		go_to_checkout()



func _on_shopping_idle(delta: float) -> void:
	velocity = Vector3.ZERO
	navigation_agent_3d.velocity = Vector3.ZERO

	if is_grabbing:
		return

	shopping_idle_timer -= delta

	if shopping_idle_timer > 0.0:
		return

	is_grabbing = true
	network_is_grabbing = true
	network_grab_animation = get_shopping_grab_animation()


func _take_shopping_product() -> void:
	var wanted: int = 1
	if not tutorial_shopper:
		var limit: int = _shopping_limit(shopping_start_max_quantity, shopping_max_quantity)
		wanted = randi_range(mini(shopping_min_quantity, limit), limit)

	# One grab animation per stop. Accept what's left on a partially stocked shelf.
	var purchased_product: ProductData = null
	if is_instance_valid(current_shopping_point) and current_shopping_point.has_method("ai_take_product"):
		for unit_index: int in range(wanted):
			var unit: ProductData = current_shopping_point.ai_take_product()
			if unit == null:
				break
			purchased_items.append(unit)
			purchased_product = unit

	if purchased_product != null:
		if is_multiplayer_authority() and is_instance_valid(current_shopping_point):
			shopping_at_point.emit(
				self,
				current_shopping_point,
				purchased_product
			)

		release_shopping_point()
		current_shopping_index += 1
		go_to_next_shopping_point()
		return

	# The shelf was empty or the pickup failed.
	# Try another stocked shelf without counting this stop.
	if try_replace_failed_shopping_point():
		go_to_next_shopping_point()
		return

	# No replacement is available.
	missed_shopping_items += 1

	if experience != null:
		experience.decrease(
			ShopperExperience.OUT_OF_STOCK_PENALTY,
			"Product out of stock",
			ShopperExperience.Reaction.DISAPPOINTED
		)

	current_shopping_index += 1
	go_to_next_shopping_point()


func _on_shopping_waiting(delta: float) -> void:
	_on_moving(delta)


func _on_shopping_waiting_idle(delta: float) -> void:
	velocity = Vector3.ZERO
	navigation_agent_3d.velocity = Vector3.ZERO

	shopping_wait_timer -= delta

	if shopping_wait_timer <= 0.0:
		go_to_next_shopping_point()


func _on_bagging_idle(delta: float) -> void:
	velocity = Vector3.ZERO
	navigation_agent_3d.velocity = Vector3.ZERO

	bagging_timer -= delta

	if bagging_timer <= 0.0:
		go_to_exit()


func go_to_enter() -> void:
	set_navigation_target(enter_point.global_position)
	state = State.ENTERING


func go_to_exit() -> void:
	exit_retry_count = 0

	leaving_store.emit()

	set_navigation_target(exit_point.global_position)
	state = State.EXITING


func complete_store_exit() -> void:
	if store_exit_completed:
		return

	store_exit_completed = true

	remove_from_group("shopper_in_store")
	finished_shopping.emit()


func go_to_spawn_point(spawn_point: Marker3D) -> void:
	if not is_instance_valid(spawn_point):
		_finish_visual_departure()
		return

	return_stuck_timer = 0.0
	return_last_position = global_position

	set_navigation_target(spawn_point.global_position)
	state = State.RETURNING_TO_SPAWN


func start_visual_departure() -> void:
	complete_store_exit()

	return_retry_count = 0

	velocity = Vector3.ZERO
	navigation_agent_3d.velocity = Vector3.ZERO

	state = State.RETURNING_TO_SPAWN

	await get_tree().physics_frame

	if not is_inside_tree():
		return

	go_to_spawn_point(original_spawn_point)


func _finish_visual_departure() -> void:
	if not multiplayer.is_server():
		return

	if is_instance_valid(assigned_vehicle):
		assigned_vehicle.depart()
		assigned_vehicle = null

	queue_free()


func try_another_spawn_point() -> void:
	return_retry_count += 1

	if return_retry_count > MAX_RETURN_RETRIES:
		_finish_visual_departure()
		return

	# Vehicle shoppers must return to their own vehicle.
	if is_instance_valid(assigned_vehicle):
		if is_instance_valid(original_spawn_point):
			go_to_spawn_point(original_spawn_point)
		else:
			_finish_visual_departure()

		return

	# Existing pedestrian recovery logic.
	var spawner: Node = get_node_or_null("../ShopperSpawner")

	if spawner == null:
		_finish_visual_departure()
		return

	var spawn_points: Array[Marker3D] = spawner.spawn_points
	var available_points: Array[Marker3D] = []

	for point: Marker3D in spawn_points:
		if is_instance_valid(point):
			available_points.append(point)

	if available_points.is_empty():
		_finish_visual_departure()
		return

	var new_point: Marker3D = available_points.pick_random()
	go_to_spawn_point(new_point)


func is_shopping_point_available(shopping_point: Node3D) -> bool:
	if not shopping_point.has_meta("occupied_by"):
		return true

	var occupant: Variant = shopping_point.get_meta("occupied_by")

	if not is_instance_valid(occupant):
		shopping_point.remove_meta("occupied_by")
		return true

	return false


func reserve_shopping_point(shopping_point: Node3D) -> void:
	shopping_point.set_meta("occupied_by", self)


func release_shopping_point() -> void:
	if current_shopping_point == null:
		return

	if current_shopping_point.has_meta("occupied_by"):
		var occupant: Variant = current_shopping_point.get_meta("occupied_by")

		if occupant == self:
			current_shopping_point.remove_meta("occupied_by")

	current_shopping_point = null


# ---------------------------------------------------------
# Navigation
# ---------------------------------------------------------

func set_navigation_target(target: Vector3) -> void:
	var nav_map: RID = navigation_agent_3d.get_navigation_map()

	var safe_target: Vector3 = NavigationServer3D.map_get_closest_point(
		nav_map,
		target
	)

	navigation_agent_3d.target_position = safe_target

	last_position = global_position
	stuck_timer = 0.0


func _on_moving(delta: float) -> void:
	var current_position: Vector3 = global_position
	var next_position: Vector3 = navigation_agent_3d.get_next_path_position()
	
	if state == State.RETURNING_TO_SPAWN \
	and navigation_agent_3d.is_navigation_finished():
		velocity.x = 0.0
		velocity.z = 0.0
		navigation_agent_3d.velocity = Vector3.ZERO
		return

	if state == State.SHOPPING and not shopping_point_checked and current_shopping_point != null:
		var shopper_point: Marker3D = current_shopping_point.get_node("AIShopperPoint")

		if current_position.distance_to(shopper_point.global_position) <= shopping_point_check_distance:
			shopping_point_checked = true

			if is_shopping_point_available(current_shopping_point):
				reserve_shopping_point(current_shopping_point)
			else:
				shopping_wait_timer = randf_range(
					shopping_wait_min,
					shopping_wait_max
				)

				var wander_target: Vector3 = get_new_target_location(true)
				set_navigation_target(wander_target)

				state = State.SHOPPING_WAITING
				return
	
	var direction: Vector3 = next_position - current_position
	direction.y = 0.0
	direction = direction.normalized()

	var new_velocity: Vector3 = direction * speed

	navigation_agent_3d.velocity = new_velocity

	# Only set target_rotation towards velocity direction when MOVING, SHOPPING or EXITING
	#if new_velocity.length_squared() > 0.01 and state in [
		#State.ENTERING,
		#State.MOVING,
		#State.SHOPPING,
		#State.SHOPPING_WAITING,
		#State.CHECKOUT,
		#State.BAGGING,
		#State.CHECKOUT_LINEUP,
		#State.EXITING
	#]:
		#target_rotation = atan2(direction.x, direction.z)

	if state == State.RETURNING_TO_SPAWN:
		var horizontal_movement: Vector3 = (
			current_position - return_last_position
		)
		horizontal_movement.y = 0.0

		if horizontal_movement.length() >= RETURN_MIN_MOVEMENT:
			return_stuck_timer = 0.0
			return_last_position = current_position
		else:
			return_stuck_timer += delta

		if return_stuck_timer >= RETURN_STUCK_TIMEOUT:
			return_stuck_timer = 0.0
			try_another_spawn_point()

		return

	# Existing stuck detection for all other states.
	if current_position.distance_to(last_position) < 0.05:
		stuck_timer += delta
	else:
		stuck_timer = 0.0
		last_position = current_position

	if stuck_timer >= 1.5:
		handle_stuck()


func handle_stuck() -> void:
	stuck_timer = 0.0

	if state == State.SHOPPING:
		if try_replace_failed_shopping_point():
			go_to_next_shopping_point()
		else:
			missed_shopping_items += 1
			current_shopping_index += 1
			go_to_next_shopping_point()
	
	elif state == State.SHOPPING_WAITING:
		var wander_target: Vector3 = get_new_target_location()
		set_navigation_target(wander_target)
	
	elif state == State.EXITING:
		exit_retry_count += 1

		if exit_retry_count > MAX_EXIT_RETRIES:
			start_visual_departure()
		else:
			set_navigation_target(exit_point.global_position)

		return

	elif state == State.RETURNING_TO_SPAWN:
		try_another_spawn_point()
		return

	elif state == State.CHECKOUT:
		pass
		
	elif state == State.BAGGING:
		go_to_exit()
		return

	elif state == State.CHECKOUT_LINEUP:
		pass
	
	else:
		state = State.IDLE


func face_marker(marker: Marker3D) -> void:
	var forward: Vector3 = marker.global_transform.basis.z
	forward.y = 0.0
	forward = forward.normalized()

	target_rotation = atan2(forward.x, forward.z)
	rotation.y = target_rotation


func _on_navigation_agent_3d_target_reached() -> void:
	if not is_multiplayer_authority():
		return

	if state == State.ENTERING:
		velocity = Vector3.ZERO
		navigation_agent_3d.velocity = Vector3.ZERO

		# Store closed while shopper was walking to the entrance.
		if not DayManager.store_open and not tutorial_shopper:
			shopping_list.clear()
			current_shopping_index = 0
			current_shopping_point = null
			shopping_point_checked = false

			closed_idle_timer = 2.0
			state = State.CLOSED_IDLE
			return

		# Store is still open. Continue normally.
		add_to_group("shopper_in_store")
		reached_enter_point.emit()

		await get_tree().process_frame
		start_shopping()
		return

	
	if state == State.SHOPPING:
		velocity = Vector3.ZERO
		navigation_agent_3d.velocity = Vector3.ZERO
		
		# Rotate AI towards the AIShopperPoint
		var shopper_point: Marker3D = current_shopping_point.get_node("AIShopperPoint")

		var forward: Vector3 = shopper_point.global_transform.basis.z
		forward.y = 0.0
		forward = forward.normalized()

		target_rotation = atan2(forward.x, forward.z)

		rotation.y = target_rotation
				
		shopping_idle_timer = randf_range(
			shopping_idle_min,
			shopping_idle_max
		)

		# Reset grab state before waiting at the shelf
		is_grabbing = false
		network_is_grabbing = false
		network_grab_animation = &""

		state = State.SHOPPING_IDLE
		return

	if state == State.EXITING:
		start_visual_departure()
		return

	if state == State.RETURNING_TO_SPAWN:
		_finish_visual_departure()
		return

	if state == State.CHECKOUT:
		velocity = Vector3.ZERO
		navigation_agent_3d.velocity = Vector3.ZERO

		var checkout: Checkout = (
			get_tree().get_first_node_in_group("checkout")
			as Checkout
		)

		if checkout != null:
			face_marker(checkout.checkout_point)
			state = State.CHECKOUT_IDLE
			checkout.customer_arrived_at_checkout(self)

		return

	if state == State.CHECKOUT_LINEUP:
		velocity = Vector3.ZERO
		navigation_agent_3d.velocity = Vector3.ZERO
		state = State.CHECKOUT_WAITING
		return
	
	if state == State.SHOPPING_WAITING:
		velocity = Vector3.ZERO
		navigation_agent_3d.velocity = Vector3.ZERO

		shopping_wait_timer = randf_range(
			shopping_wait_min,
			shopping_wait_max
		)
	
		state = State.SHOPPING_WAITING_IDLE
		return
	
	if state == State.BAGGING:
		velocity = Vector3.ZERO
		navigation_agent_3d.velocity = Vector3.ZERO

		var checkout: Checkout = (
			get_tree().get_first_node_in_group("checkout")
			as Checkout
		)

		if checkout != null:
			face_marker(checkout.bag_point)
			checkout.customer_arrived_at_bag_point(self)
			
		bagging_timer = 1.0
		state = State.BAGGING_IDLE
		return
				
	state = State.IDLE


func _on_navigation_agent_3d_velocity_computed(safe_velocity: Vector3) -> void:
	if not is_multiplayer_authority():
		return

	if state in [
		State.ENTERING,
		State.MOVING,
		State.SHOPPING,
		State.SHOPPING_WAITING,
		State.CHECKOUT,
		State.CHECKOUT_LINEUP,
		State.BAGGING,
		State.EXITING,
		State.RETURNING_TO_SPAWN
	]:
		#velocity.x = move_toward(velocity.x, safe_velocity.x, 0.55)
		#velocity.z = move_toward(velocity.z, safe_velocity.z, 0.55)
		var acceleration: float = 20.0
		var delta: float = get_physics_process_delta_time()

		velocity.x = move_toward(
			velocity.x,
			safe_velocity.x,
			acceleration * delta
		)

		velocity.z = move_toward(
			velocity.z,
			safe_velocity.z,
			acceleration * delta
		)
		
		move_and_slide()

		# Face the actual horizontal movement direction.
		var horizontal_velocity: Vector3 = get_real_velocity()
		horizontal_velocity.y = 0.0

		if horizontal_velocity.length_squared() > 0.16:
			target_rotation = atan2(
				horizontal_velocity.x,
				horizontal_velocity.z
			)
		
		
# ---------------------------------------------------------
# Animation
# ---------------------------------------------------------

func get_shopping_grab_animation() -> StringName:
	if not is_instance_valid(current_shopping_point):
		return &"low_poly_character_anims/idle"

	var shopper_point: Marker3D = current_shopping_point.get_node_or_null("AIShopperPoint")

	if shopper_point == null:
		return &"low_poly_character_anims/idle"

	# Height relative to the shopper's origin
	var height: float = shopper_point.global_position.y - global_position.y

	if height <= grab_low_max_height:
		return &"low_poly_character_anims/grab_low"
	elif height <= grab_mid_max_height:
		return &"low_poly_character_anims/grab_mid"
	else:
		return &"low_poly_character_anims/grab_high"


func animation_grab_product() -> void:
	if not is_multiplayer_authority():
		return

	if state != State.SHOPPING_IDLE or not is_grabbing:
		return

	is_grabbing = false
	network_is_grabbing = false
	_take_shopping_product()


func update_animation() -> void:
	if not is_node_ready():
		await ready

	var new_animation: StringName = &"low_poly_character_anims/idle"

	match state:
		State.IDLE, State.WAITING_TO_MOVE, State.CLOSED_IDLE, \
		State.CHECKOUT_IDLE, State.CHECKOUT_WAITING, State.CHECKOUT_QUEUE_FULL:
			new_animation = &"low_poly_character_anims/idle"
		
		State.SHOPPING_IDLE:
			if network_is_grabbing and not network_grab_animation.is_empty():
				new_animation = network_grab_animation
			else:
				new_animation = &"low_poly_character_anims/idle"

		State.BAGGING_IDLE:
			new_animation = &"low_poly_character_anims/grab_high"

		State.SHOPPING_WAITING_IDLE:
			new_animation = &"low_poly_character_anims/idle"

		State.MOVING, State.ENTERING, State.SHOPPING, \
		State.SHOPPING_WAITING, State.CHECKOUT, \
		State.CHECKOUT_LINEUP, State.BAGGING, \
		State.EXITING, State.RETURNING_TO_SPAWN:
			new_animation = &"low_poly_character_anims/Walk"


	if new_animation != current_animation:
		$AnimationPlayer.play(new_animation)
		current_animation = new_animation

# ---------------------------------------------------------
# Network Visuals
# ---------------------------------------------------------
func _update_network_visuals(delta: float) -> void:
	var smoothing_weight: float = 1.0 - exp(-network_smoothing_speed * delta)

	var target_visual_position: Vector3 = global_position
	var target_visual_rotation: Quaternion = (
		global_basis.get_rotation_quaternion()
		* _armature_original_rotation
	)

	_visual_position = _visual_position.lerp(
		target_visual_position,
		smoothing_weight
	)

	_visual_rotation = _visual_rotation.slerp(
		target_visual_rotation,
		smoothing_weight
	)

	armature.global_position = _visual_position
	armature.global_basis = Basis(_visual_rotation)


# ---------------------------------------------------------
# Blink
# ---------------------------------------------------------
func blink(delta: float) -> void:
	if blink_progress < 0.0:
		blink_timer -= delta

		if blink_timer <= 0.0:
			blink_progress = 0.0
	else:
		blink_progress += delta / blink_duration

		var blink_amount: float = lerp(
			blink_min_value,
			blink_max_value,
			1.0 - abs(blink_progress * 2.0 - 1.0)
		)

		body_mesh.set_blend_shape_value(0, blink_amount)

		if blink_progress >= 1.0:
			blink_progress = -1.0

			if double_blink_pending:
				double_blink_pending = false
				blink_timer = randf_range(blink_min_time, blink_max_time)
			elif randf() < double_blink_chance:
				double_blink_pending = true
				blink_timer = double_blink_delay
			else:
				blink_timer = randf_range(blink_min_time, blink_max_time)


# ---------------------------------------------------------
# Looking at nearby players
# ---------------------------------------------------------
func update_idle_look(delta: float) -> void:

	look_target = find_nearest_player()

	if look_target != null:
		look_at_modifier.target_node = look_target.get_node("LookTarget").get_path()
		look_at_modifier.influence = move_toward(
			look_at_modifier.influence,
			1.0,
			look_speed * delta
		)
	else:
		look_at_modifier.influence = move_toward(
			look_at_modifier.influence,
			0.0,
			look_back_speed * delta
		)
		
		
func find_nearest_player() -> Node3D:
	var nearest_player: Node3D = null
	var nearest_distance: float = look_distance
	var max_angle: float = deg_to_rad(look_angle)
	var min_dot: float = cos(max_angle)

	for player in players_node.get_children():
		if player == self or not player is CharacterBody3D:
			continue

		var to_player: Vector3 = player.global_position - global_position
		var distance: float = to_player.length()

		if distance >= nearest_distance:
			continue

		var direction: Vector3 = to_player.normalized()
		var forward: Vector3 = -$Armature.global_transform.basis.z

		if forward.dot(direction) < min_dot:
			continue

		nearest_distance = distance
		nearest_player = player

	return nearest_player



func set_bag_active(active: bool) -> void:
	if active:
		bag_mesh.show()
		skeleton_ik_node.start()
	else:
		bag_mesh.hide()
		skeleton_ik_node.stop()



func play_footstep() -> void:
	footstep_player.volume_db = -15.0
	footstep_player.pitch_scale = randf_range(0.9, 1.3)
	footstep_player.play()
