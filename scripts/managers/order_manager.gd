
extends Node


signal order_generated(order: OrderData)
signal order_updated(order: OrderData)
signal orders_synced
signal order_packed(order: OrderData)
signal courier_arrived(order_id: int)

# Reputation rewards and penalties
const QUICK_ACCEPTANCE_MINUTES: int = 10
const QUICK_ACCEPTANCE_REWARD: float = 0.5
const NORMAL_COMPLETION_REWARD: float = 0.2
const UNACCEPTED_ORDER_PENALTY: float = -1.0
const CANCELLED_ORDER_PENALTY: float = -1.0
const INCORRECT_ITEM_PENALTY: float = -0.5

@export_group("Order Generation")
@export var min_products: int = 2
@export var max_products: int = 5
@export var min_items: int = 1
@export var max_items: int = 3

var available_products: Array[ProductData] = []

@export_group("Order Financial Rules")
@export var acceptance_time_limit: int = 150
@export var completion_bonus: float = 0.25
@export var active_closing_penalty: float = 0.25
@export var unaccepted_closing_penalty: float = 0.50

@export_group("Dynamic Order Director")
@export_range(0, 23) var order_start_hour: int = 8
@export_range(1, 24) var order_end_hour: int = 21

@export_group("Solo Order Traffic")
@export var solo_interval_min: float = 60.0
@export var solo_interval_max: float = 100.0
@export var solo_minimum_gap: float = 40.0
@export var solo_recovery: float = 90.0
@export var solo_day_growth: float = 0.05
@export var solo_max_day_multiplier: float = 1.50
@export var solo_lunch_multiplier: float = 1.20
@export var solo_evening_multiplier: float = 1.25

@export_group("Base Order Traffic")
@export var order_interval_min: float = 40.0
@export var order_interval_max: float = 70.0
@export var minimum_order_gap: float = 20.0
@export var completion_recovery: float = 60.0

@export_group("Day Scaling")
@export var day_growth_rate: float = 0.10
@export var max_day_traffic_multiplier: float = 2.0

@export_group("Player Scaling")
@export var traffic_increase_per_player: float = 0.20

# Each row covers five days. Columns are for one through four players.
const ORDER_CAPACITY: Array[Vector4i] = [
	Vector4i(1, 2, 3, 4),
	Vector4i(2, 3, 4, 5),
	Vector4i(2, 4, 5, 6),
	Vector4i(3, 4, 6, 7),
	Vector4i(3, 5, 6, 8), # Day 21 onward
]

@export_group("Time Of Day")
@export_range(0, 23) var morning_end_hour: int = 11
@export_range(0, 23) var lunch_end_hour: int = 14
@export_range(0, 23) var afternoon_end_hour: int = 17
@export_range(0, 23) var evening_end_hour: int = 19

@export var morning_multiplier: float = 0.70
@export var lunch_multiplier: float = 1.40
@export var afternoon_multiplier: float = 1.0
@export var evening_multiplier: float = 1.50
@export var closing_multiplier: float = 0.60


# Tutorial order isolation
var tutorial_mode: bool = false

var _saved_orders: Array[OrderData] = []
var _saved_order_deadlines: Dictionary = {}
var _saved_collected_order_stock: Dictionary = {}
var _saved_next_order_id: int = 1


var orders: Array[OrderData] = []
var next_order_id: int = 1
var order_spawn_timer: float = 0.0
var recovery_timer: float = 0.0
var order_director_running: bool = false
var waiting_order_deadlines: Dictionary = {}
var pending_order_penalties: Dictionary = {}
var last_settled_day: int = -1

# Products physically removed from shelves for each order.
# order_id -> { product_resource_path: quantity }
var collected_order_stock: Dictionary = {}

# Drone order ownership.
# -1 means the drone has no claimed order.
var drone_order_id: int = -1

var timer_sync_accumulator: float = 0.0
const TIMER_SYNC_INTERVAL: float = 5.0
var _in_store: bool = false


func _ready() -> void:
	DayManager.day_started.connect(_on_day_started)
	DayManager.clock_updated.connect(_on_clock_updated)


func initialize_orders() -> void:
	if tutorial_mode:
		return

	if not multiplayer.is_server():
		return

	_initialize_orders()


func _initialize_orders() -> void:
	orders.clear()
	waiting_order_deadlines.clear()
	pending_order_penalties.clear()
	drone_order_id = -1

	order_spawn_timer = 0.0
	recovery_timer = 0.0
	order_director_running = true

	# Build today's product selection from unlocked displays.
	_collect_available_products()

	set_next_order_timer()

	_sync_orders()

	print("ORDER DIRECTOR: Initialized")


func _on_day_started(_day: int) -> void:
	if tutorial_mode:
		return

	if not multiplayer.is_server():
		return

	_initialize_orders()


func _on_clock_updated(
	day: int,
	hour: int,
	minute: int
) -> void:
	if tutorial_mode:
		return

	if not multiplayer.is_server():
		return

	if not order_director_running:
		return

	var current_game_minute: int = hour * 60 + minute

	if hour >= DayManager.STORE_CLOSE_HOUR:
		if last_settled_day != day:
			_settle_closing_orders(day)
		return

	_check_waiting_order_expiration(current_game_minute)


func _settle_closing_orders(day: int) -> void:
	if not multiplayer.is_server():
		return

	if last_settled_day == day:
		return

	var total_penalty: float = 0.0

	# Include orders that expired earlier in the day.
	for penalty: float in pending_order_penalties.values():
		total_penalty += penalty

	# Resolve any orders still outstanding at closing.
	for order: OrderData in orders:
		var penalty: float = 0.0

		match order.state:
			OrderData.OrderState.WAITING:
				penalty = (
					_get_order_reorder_cost(order)
					* unaccepted_closing_penalty
				)

				ReputationManager.submit_order_reputation(
					UNACCEPTED_ORDER_PENALTY,
					"Online order #%d unaccepted at closing" % order.order_id
				)

			OrderData.OrderState.ACTIVE:
				# Let accepted orders continue after closing.
				continue

			_:
				continue

		total_penalty += penalty
		order.state = OrderData.OrderState.CANCELLED

		waiting_order_deadlines.erase(order.order_id)
		order_updated.emit(order)

		print(
			"ORDER CLOSING: Cancelled #",
			order.order_id,
			" | Penalty $",
			snappedf(penalty, 0.01)
		)

	# Only mark settlement complete after processing the orders.
	last_settled_day = day
	pending_order_penalties.clear()

	var stats: Node3D = get_tree().get_first_node_in_group(
		"shopper_stats"
	)

	if stats != null and total_penalty > 0.0:
		stats.adjust_store_cash(-total_penalty)

	_sync_orders()

	print(
		"ORDER CLOSING: Day ",
		day,
		" | Total penalties $",
		snappedf(total_penalty, 0.01)
	)


func _process(delta: float) -> void:
	if tutorial_mode:
		return

	var current_level: Node = LevelManager.current_level
	var in_store: bool = current_level != null and current_level.scene_file_path == \
			"res://scenes/levels/third_person_level.tscn"

	if not multiplayer.is_server():
		# Refresh once when joining or returning from a minigame.
		if in_store and not _in_store:
			_request_order_snapshot.rpc_id(1)
		_in_store = in_store
		return

	if order_director_running and DayManager.clock_running:
		_update_order_director(delta)

	if not in_store or waiting_order_deadlines.is_empty() or multiplayer.get_peers().is_empty():
		timer_sync_accumulator = 0.0
		return

	timer_sync_accumulator += delta
	if timer_sync_accumulator >= TIMER_SYNC_INTERVAL:
		timer_sync_accumulator = fmod(timer_sync_accumulator, TIMER_SYNC_INTERVAL)
		_sync_deadlines.rpc(waiting_order_deadlines)


@rpc("any_peer", "call_remote", "reliable")
func _request_order_snapshot() -> void:
	if not multiplayer.is_server() or tutorial_mode:
		return

	_sync_orders(null, multiplayer.get_remote_sender_id())


# Only waiting orders have a running countdown. Clients already receive
# the game clock from DayManager. Never rebuild items for a correction.
@rpc("authority", "call_remote", "reliable")
func _sync_deadlines(deadlines: Dictionary) -> void:
	if tutorial_mode:
		return

	waiting_order_deadlines = deadlines


func _collect_available_products() -> void:
	available_products.clear()

	var seen_products: Dictionary = {}

	var displays: Array[Node] = get_tree().get_nodes_in_group(
		"product_displays"
	)

	for node: Node in displays:
		if not node.is_inside_tree():
			continue

		if not bool(node.get("is_unlocked")):
			continue

		var product: ProductData = node.get(
			"product_data"
		) as ProductData

		if product == null:
			continue

		var product_path: String = product.resource_path

		if product_path.is_empty():
			continue

		if seen_products.has(product_path):
			continue

		seen_products[product_path] = true
		available_products.append(product)

	print(
		"ORDER DIRECTOR: Day ",
		DayManager.current_day,
		" | Available products: ",
		available_products.size()
	)


func _update_order_director(delta: float) -> void:
	if recovery_timer > 0.0:
		recovery_timer = maxf(recovery_timer - delta, 0.0)

	if not DayManager.store_open:
		return

	var hour: int = DayManager.current_hour

	if hour < order_start_hour or hour >= order_end_hour:
		return

	if recovery_timer > 0.0:
		return

	if _get_outstanding_order_count() >= get_current_max_orders():
		return

	order_spawn_timer -= delta

	if order_spawn_timer > 0.0:
		return

	if available_products.is_empty():
		set_next_order_timer()
		return

	var order: OrderData = _create_order()
	_sync_orders(order)

	set_next_order_timer()

	print(
		"ORDER DIRECTOR: Generated order. Outstanding: ",
		_get_outstanding_order_count(),
		"/",
		get_current_max_orders()
	)


func get_player_count() -> int:
	return clampi(multiplayer.get_peers().size() + 1, 1, 4)


# Two players get the midpoint. Larger teams keep the original pacing.
func _traffic_setting(solo_value: float, team_value: float) -> float:
	match get_player_count():
		1:
			return solo_value
		2:
			return lerpf(solo_value, team_value, 0.5)
		_:
			return team_value


func get_day_traffic_multiplier() -> float:
	var days_elapsed: int = maxi(0, DayManager.current_day - 1)

	return minf(
		1.0 + _traffic_setting(solo_day_growth, day_growth_rate) * float(days_elapsed),
		_traffic_setting(solo_max_day_multiplier, max_day_traffic_multiplier)
	)


func get_player_traffic_multiplier() -> float:
	var additional_players: int = get_player_count() - 1

	return 1.0 + float(additional_players) * traffic_increase_per_player


func get_time_of_day_multiplier() -> float:
	var hour: int = DayManager.current_hour

	if hour < morning_end_hour:
		return morning_multiplier

	if hour < lunch_end_hour:
		return _traffic_setting(solo_lunch_multiplier, lunch_multiplier)

	if hour < afternoon_end_hour:
		return afternoon_multiplier

	if hour < evening_end_hour:
		return _traffic_setting(solo_evening_multiplier, evening_multiplier)

	return closing_multiplier


func get_order_traffic_multiplier() -> float:
	return maxf(
		0.01,
		get_day_traffic_multiplier()
		* get_player_traffic_multiplier()
		* get_time_of_day_multiplier()
		* ReputationManager.get_traffic_multiplier()
	)


func get_current_max_orders() -> int:
	var days_elapsed: int = maxi(0, DayManager.current_day - 1)
	var tier: int = mini(floori(float(days_elapsed) / 5.0), ORDER_CAPACITY.size() - 1)
	return ORDER_CAPACITY[tier][get_player_count() - 1]


func set_next_order_timer() -> void:
	var multiplier: float = get_order_traffic_multiplier()

	var minimum: float = maxf(
		_traffic_setting(solo_minimum_gap, minimum_order_gap),
		_traffic_setting(solo_interval_min, order_interval_min) / multiplier
	)

	var maximum: float = maxf(
		minimum,
		_traffic_setting(solo_interval_max, order_interval_max) / multiplier
	)

	order_spawn_timer = randf_range(minimum, maximum)


func _get_outstanding_order_count() -> int:
	var count: int = 0

	for order: OrderData in orders:
		if (
			order.state == OrderData.OrderState.WAITING
			or order.state == OrderData.OrderState.ACTIVE
		):
			count += 1

	return count


func _check_waiting_order_expiration(
	current_game_minute: int
) -> void:
	for order: OrderData in orders:
		if order.state != OrderData.OrderState.WAITING:
			continue

		if not waiting_order_deadlines.has(order.order_id):
			continue

		var deadline: int = int(
			waiting_order_deadlines[order.order_id]
		)

		if current_game_minute < deadline:
			continue

		_expire_waiting_order(order)


func _expire_waiting_order(order: OrderData) -> void:
	if not multiplayer.is_server():
		return

	if order.state != OrderData.OrderState.WAITING:
		return

	var reorder_cost: float = _get_order_reorder_cost(order)

	var penalty: float = (
		reorder_cost * unaccepted_closing_penalty
	)

	pending_order_penalties[order.order_id] = penalty

	waiting_order_deadlines.erase(order.order_id)

	order.state = OrderData.OrderState.CANCELLED
	
	ReputationManager.submit_order_reputation(
		UNACCEPTED_ORDER_PENALTY,
		"Online order #%d expired without acceptance" % order.order_id
	)
	
	order_updated.emit(order)
	_sync_orders(order)

	print(
		"ORDER DIRECTOR: Customer cancelled order #",
		order.order_id,
		" | Pending penalty: $",
		snappedf(penalty, 0.01)
	)


func _get_order_reorder_cost(order: OrderData) -> float:
	var total: float = 0.0

	for item: OrderItem in order.items:
		if item.product == null:
			continue

		total += (
			item.product.reorder_cost
			* item.quantity
		)

	return total


# X is the number of distinct products, Y is the quantity per product.
func _get_order_size_limits() -> Vector2i:
	var day: int = DayManager.current_day
	var product_limit: int = 3
	var quantity_limit: int = 1

	if day >= 10:
		product_limit = max_products
	elif day >= 5:
		product_limit = 4

	if day >= 7:
		quantity_limit = max_items
	elif day >= 3:
		quantity_limit = 2

	return Vector2i(
		clampi(product_limit, min_products, max_products),
		clampi(quantity_limit, min_items, max_items)
	)


func _create_order() -> OrderData:
	var order: OrderData = OrderData.new()

	order.order_id = next_order_id
	next_order_id += 1

	var limits: Vector2i = _get_order_size_limits()
	var item_count: int = randi_range(min_products, limits.x)

	var products: Array[ProductData] = available_products.duplicate()
	products.shuffle()

	item_count = mini(
		item_count,
		products.size()
	)

	for i: int in item_count:
		var item: OrderItem = OrderItem.new()

		item.product = products[i]
		item.quantity = randi_range(min_items, limits.y)

		order.items.append(item)

	order.initialize()

	var current_game_minute: int = (
		DayManager.current_hour * 60
		+ DayManager.current_minute
	)

	waiting_order_deadlines[order.order_id] = (
		current_game_minute + acceptance_time_limit
	)

	orders.append(order)

	order_generated.emit(order)
	
	return order


func debug_spawn_order() -> void:
	if tutorial_mode:
		return

	if not multiplayer.is_server():
		return

	if available_products.is_empty():
		_collect_available_products()

	if available_products.is_empty():
		push_warning("TEST: No available products to generate an order.")
		return

	var order: OrderData = _create_order()

	_sync_orders(order)

	print("TEST: Manually generated online order #", order.order_id)


func get_orders() -> Array[OrderData]:
	return orders


func get_order(order_id: int) -> OrderData:
	for order: OrderData in orders:
		if order.order_id == order_id:
			return order

	return null


func get_player_order(peer_id: int) -> OrderData:
	for order: OrderData in orders:
		if order.accepted_by_peer_id != peer_id:
			continue

		if order.state == OrderData.OrderState.ACTIVE:
			return order

	return null


func get_player_order_any_state(peer_id: int) -> OrderData:
	if peer_id <= 0:
		return null
	var latest_order: OrderData = null

	# Search newest orders first.
	for i: int in range(orders.size() - 1, -1, -1):
		var order: OrderData = orders[i]

		if order.accepted_by_peer_id != peer_id:
			continue

		# Always prioritize the player's currently active order.
		if order.state == OrderData.OrderState.ACTIVE:
			return order

		# Otherwise, remember the most recently accepted order.
		if latest_order == null:
			latest_order = order

	return latest_order


func get_available_order() -> OrderData:
	for order: OrderData in orders:
		if order.state == OrderData.OrderState.WAITING:
			return order

	return null

# ===== UFO Drone Orders ====
func get_drone_order() -> OrderData:
	if drone_order_id < 0:
		return null

	var order: OrderData = get_order(drone_order_id)

	if order == null:
		return null

	if order.state != OrderData.OrderState.ACTIVE:
		return null

	return order


func accept_drone_order() -> OrderData:
	if tutorial_mode:
		return null
		
	
	if not multiplayer.is_server():
		return null

	if not DayManager.store_open:
		return null

	# Only one active drone order at a time.
	if get_drone_order() != null:
		return null

	# Do not claim another order while the previous
	# one is still assigned to the drone.
	if drone_order_id >= 0:
		return null

	# This already returns the first WAITING order.
	var order: OrderData = get_available_order()

	if order == null:
		return null

	order.state = OrderData.OrderState.ACTIVE
	order.accepted_by_peer_id = 0

	drone_order_id = order.order_id

	# The order is no longer waiting for acceptance.
	waiting_order_deadlines.erase(order.order_id)

	order_updated.emit(order)
	_sync_orders(order)

	print(
		"ORDER DRONE: Accepted online order #",
		order.order_id
	)

	return order


func release_drone_order(order_id: int) -> void:
	if not multiplayer.is_server():
		return

	if drone_order_id != order_id:
		return

	drone_order_id = -1

	print(
		"ORDER DRONE: Released online order #",
		order_id
	)
# =======================================

func accept_order(player: CharacterBody3D) -> void:
	if not multiplayer.is_server():
		return

	if not tutorial_mode and not DayManager.store_open:
		return

	var peer_id: int = player.get_multiplayer_authority()

	# A player can only own one active order.
	if get_player_order(peer_id) != null:
		return

	for order: OrderData in orders:
		if order.state != OrderData.OrderState.WAITING:
			continue

		var current_game_minute: int = (
			DayManager.current_hour * 60
			+ DayManager.current_minute
		)

		var acceptance_deadline: int = int(
			waiting_order_deadlines.get(order.order_id, -1)
		)

		var minutes_since_creation: int = 999999

		if acceptance_deadline >= 0:
			minutes_since_creation = (
				current_game_minute
				- (acceptance_deadline - acceptance_time_limit)
			)

		order.state = OrderData.OrderState.ACTIVE
		order.accepted_by_peer_id = peer_id
		waiting_order_deadlines.erase(order.order_id)

		if (
			not tutorial_mode
			and minutes_since_creation <= QUICK_ACCEPTANCE_MINUTES
		):
			ReputationManager.submit_order_reputation(
				QUICK_ACCEPTANCE_REWARD,
				"Online order #%d accepted quickly" % order.order_id
			)

		order_updated.emit(order)
		_sync_orders(order)

		return


# -------------------------------------------------------------------
# New online order checkout system
# -------------------------------------------------------------------

func start_order_checkout(peer_id: int) -> bool:
	if not multiplayer.is_server():
		return false

	var order: OrderData = get_player_order(peer_id)

	if order == null:
		return false

	if order.checkout_started:
		return false

	order.checkout_started = true
	order.scanned_items.clear()
	order.checkout_result.clear()
	order.validated_profit = 0.0
	order.incorrect_item_count = 0

	order_updated.emit(order)
	_sync_orders(order)

	return true


func record_checkout_scan(
	peer_id: int,
	product: ProductData
) -> bool:
	if not multiplayer.is_server():
		return false

	var order: OrderData = get_player_order(peer_id)

	if order == null or not order.checkout_started:
		return false

	if not order.record_scanned_product(product):
		return false

	order_updated.emit(order)
	_sync_orders(order)

	return true


func finish_order_checkout(peer_id: int) -> bool:
	if peer_id <= 0:
		return false
	if not multiplayer.is_server():
		return false

	var order: OrderData = get_player_order(peer_id)

	if order == null or not order.checkout_started:
		return false

	# The checkout scene must verify that OrderGrid is empty
	# before calling this function.
	order.validate_checkout()

	var mistake_penalty: float = (
		float(order.incorrect_item_count)
		* INCORRECT_ITEM_PENALTY
	)

	if order.incorrect_item_count > 0:
		ReputationManager.submit_order_reputation(
			mistake_penalty,
			"Online order #%d had %d incorrect units" % [
				order.order_id,
				order.incorrect_item_count
			]
		)

	order.current_profit = order.validated_profit

	return pack_order(order)


func submit_product(
	player: CharacterBody3D,
	product: ProductData
) -> bool:
	if not multiplayer.is_server():
		return false

	var peer_id: int = player.get_multiplayer_authority()
	var order: OrderData = get_player_order(peer_id)

	if order == null:
		return false

	for item: OrderItem in order.items:
		if item.product != product:
			continue

		if item.is_complete():
			return false

		item.quantity_fulfilled += 1

		order_updated.emit(order)

		if not _is_order_complete(order) or not complete_order(order):
			_sync_orders(order)

		return true

	return false


func complete_order(order: OrderData) -> bool:
	if not multiplayer.is_server():
		return false

	if order == null:
		return false

	if order.state != OrderData.OrderState.PACKED:
		if not tutorial_mode:
			return false

		if order.state != OrderData.OrderState.ACTIVE:
			return false

	order.state = OrderData.OrderState.COMPLETED

	collected_order_stock.erase(order.order_id)

	_apply_completion_reputation(order)

	var shopper_stats: Node3D = get_tree().get_first_node_in_group(
		"shopper_stats"
	)

	if shopper_stats != null:
		var payout: float = (
			order.current_profit * (1.0 + completion_bonus)
		)

		shopper_stats.record_order(payout)

	order_updated.emit(order)
	_sync_orders(order)

	print(
		"ORDER DIRECTOR: Transaction completed for order #",
		order.order_id
	)

	return true


func cancel_order(order: OrderData) -> void:
	if not multiplayer.is_server():
		return

	if order.state != OrderData.OrderState.ACTIVE:
		return

	order.state = OrderData.OrderState.CANCELLED

	# Remove products held by players for this order.
	_clear_cancelled_order_held_items(order.order_id)

	# Restore products collected for this order.
	restore_cancelled_order_stock(order.order_id)

	# Clear any checkout belonging to the cancelled order.
	var order_grids: Array[Node] = get_tree().get_nodes_in_group(
		"order_grids"
	)

	for node: Node in order_grids:
		if node is OrderGrid:
			var grid: OrderGrid = node as OrderGrid
			grid.clear_cancelled_checkout(order.order_id)

	if drone_order_id == order.order_id:
		drone_order_id = -1

	ReputationManager.submit_order_reputation(
		CANCELLED_ORDER_PENALTY,
		"Online order #%d cancelled at $0 profit" % order.order_id
	)

	order_updated.emit(order)
	_sync_orders(order)


func cancel_packed_order(order_id: int) -> bool:
	if not multiplayer.is_server():
		return false

	var order: OrderData = get_order(order_id)

	if order == null:
		return false

	if order.state != OrderData.OrderState.PACKED:
		return false

	order.state = OrderData.OrderState.CANCELLED

	_remove_cancelled_order_bags(order_id)

	ReputationManager.submit_order_reputation(
		CANCELLED_ORDER_PENALTY,
		"Courier left without order #%d" % order_id
	)

	order_updated.emit(order)
	_sync_orders(order)

	print(
		"ORDER DIRECTOR: Courier timed out for order #",
		order_id
	)

	return true


func _remove_cancelled_order_bags(order_id: int) -> void:
	if not multiplayer.is_server():
		return

	# Remove bags stored in the world.
	for node: Node in get_tree().get_nodes_in_group("world_order_bags"):
		var bag: OrderBagClosed = node as OrderBagClosed

		if not is_instance_valid(bag):
			continue

		if bag.is_queued_for_deletion():
			continue

		if bag.order_id != order_id:
			continue

		bag.remove_from_world.rpc()
		bag.queue_free()

	# Remove bags currently being carried.
	for player: Node in get_tree().get_nodes_in_group("player"):
		if player.has_method("server_clear_cancelled_order_bag"):
			player.server_clear_cancelled_order_bag(order_id)


func _is_order_complete(order: OrderData) -> bool:
	for item: OrderItem in order.items:
		if not item.is_complete():
			return false

	return true


func _apply_completion_reputation(order: OrderData) -> void:
	ReputationManager.submit_order_reputation(
		NORMAL_COMPLETION_REWARD,
		"Online order #%d completed" % order.order_id
	)


# Reset and bulk settlement use snapshots. Gameplay events send one order.
func _sync_orders(changed: OrderData = null, target_peer: int = 0) -> void:
	if not multiplayer.is_server():
		return

	if multiplayer.get_peers().is_empty():
		if target_peer == 0:
			orders_synced.emit()
		return

	var data: Array[Dictionary] = []
	var batch: Array[OrderData] = orders
	if changed != null:
		batch = [changed]

	for order: OrderData in batch:
		var order_data: Dictionary = {
			"order_id": order.order_id,
			"state": order.state,
			"accepted_by_peer_id": order.accepted_by_peer_id,
			"elapsed_time": order.elapsed_time,
			"time_limit": order.time_limit,
			"base_profit": order.base_profit,
			"current_profit": order.current_profit,
			"acceptance_deadline": int(
				waiting_order_deadlines.get(order.order_id, -1)
			),
			"items": []
		}
		
		order_data["checkout_started"] = order.checkout_started
		order_data["scanned_items"] = order.scanned_items.duplicate(true)
		order_data["checkout_result"] = order.checkout_result.duplicate(true)
		order_data["validated_profit"] = order.validated_profit
		order_data["incorrect_item_count"] = order.incorrect_item_count
		
		for item: OrderItem in order.items:
			order_data["items"].append({
				"product_path": item.product.resource_path,
				"quantity": item.quantity,
				"quantity_fulfilled": item.quantity_fulfilled,
				"picked_quantity": item.picked_quantity,
				"fully_picked": item.fully_picked
			})

		data.append(order_data)

	if target_peer != 0:
		sync_orders.rpc_id(target_peer, data, true)
		return

	sync_orders.rpc(data, changed == null)
	orders_synced.emit()


@rpc("authority", "reliable")
func sync_orders(
	data: Array[Dictionary],
	replace_all: bool = true
) -> void:
	if multiplayer.is_server():
		return

	if replace_all:
		orders.clear()
		waiting_order_deadlines.clear()

	for order_data: Dictionary in data:
		var id: int = order_data["order_id"]
		var order: OrderData = null if replace_all else get_order(id)
		if order == null:
			order = OrderData.new()
			order.order_id = id
			orders.append(order)
		else:
			order.items.clear()
			waiting_order_deadlines.erase(id)

		var deadline: int = int(order_data["acceptance_deadline"])

		if deadline >= 0:
			waiting_order_deadlines[order.order_id] = deadline

		order.state = order_data["state"]
		order.accepted_by_peer_id = (
			order_data["accepted_by_peer_id"]
		)
		order.elapsed_time = order_data["elapsed_time"]
		order.time_limit = order_data["time_limit"]
		order.base_profit = order_data["base_profit"]
		order.current_profit = order_data["current_profit"]
		
		order.checkout_started = bool(
			order_data.get("checkout_started", false)
		)

		order.scanned_items = (
			order_data.get("scanned_items", {}) as Dictionary
		).duplicate(true)

		order.checkout_result = (
			order_data.get("checkout_result", {}) as Dictionary
		).duplicate(true)

		order.validated_profit = float(
			order_data.get("validated_profit", 0.0)
		)

		order.incorrect_item_count = int(
			order_data.get("incorrect_item_count", 0)
		)
		
		for item_data: Dictionary in order_data["items"]:
			var item: OrderItem = OrderItem.new()

			var product: ProductData = load(
				item_data["product_path"]
			) as ProductData

			item.product = product
			item.quantity = item_data["quantity"]
			item.quantity_fulfilled = (
				item_data["quantity_fulfilled"]
			)
			item.picked_quantity = int(item_data.get("picked_quantity", 0))
			item.fully_picked = bool(
				item_data.get("fully_picked", false)
			)
			order.items.append(item)

		order_updated.emit(order)

	orders_synced.emit()


# -------------------------------------------------------------------
# UFO order checkout
# -------------------------------------------------------------------
func start_drone_checkout(order_id: int) -> bool:
	if not multiplayer.is_server():
		return false

	if drone_order_id != order_id:
		return false

	var order: OrderData = get_drone_order()

	if order == null:
		return false

	if order.checkout_started:
		return true

	order.checkout_started = true
	order.scanned_items.clear()
	order.checkout_result.clear()
	order.validated_profit = 0.0
	order.incorrect_item_count = 0

	order_updated.emit(order)
	_sync_orders(order)

	return true


func record_drone_checkout_scan(
	order_id: int,
	product: ProductData
) -> bool:
	if not multiplayer.is_server():
		return false

	if drone_order_id != order_id:
		return false

	var order: OrderData = get_drone_order()

	if order == null or not order.checkout_started:
		return false

	if not order.record_scanned_product(product):
		return false

	order_updated.emit(order)
	_sync_orders(order)

	return true


func finish_drone_checkout(order_id: int) -> bool:
	if not multiplayer.is_server():
		return false

	if drone_order_id != order_id:
		return false

	var order: OrderData = get_drone_order()

	if order == null or not order.checkout_started:
		return false

	order.validate_checkout()

	var mistake_penalty: float = (
		float(order.incorrect_item_count)
		* INCORRECT_ITEM_PENALTY
	)

	if order.incorrect_item_count > 0:
		ReputationManager.submit_order_reputation(
			mistake_penalty,
			"UFO order #%d had %d incorrect units" % [
				order.order_id,
				order.incorrect_item_count
			]
		)

	order.current_profit = order.validated_profit

	if not pack_order(order):
		return false

	release_drone_order(order_id)

	return true


func record_order_stock_taken(
	order_id: int,
	product: ProductData
) -> void:
	if not multiplayer.is_server():
		return

	if product == null:
		return

	var order: OrderData = get_order(order_id)

	if order == null or order.state != OrderData.OrderState.ACTIVE:
		return

	if not collected_order_stock.has(order_id):
		collected_order_stock[order_id] = {}

	var stock: Dictionary = collected_order_stock[order_id]
	var path: String = product.resource_path

	stock[path] = int(stock.get(path, 0)) + 1


func record_cart_deposit(order: OrderData, contents: Array[ProductData]) -> void:
	if not multiplayer.is_server() or order.state != OrderData.OrderState.ACTIVE:
		return

	# Check the whole basket in case products predate the order assignment.
	var completed: PackedStringArray = []
	for item: OrderItem in order.items:
		if item.product == null or item.fully_picked:
			continue
		item.picked_quantity = mini(contents.count(item.product), item.quantity)
		if item.picked_quantity == item.quantity:
			item.fully_picked = true
			completed.append(item.product.resource_path)

	if completed.is_empty():
		return

	var owner_id: int = order.accepted_by_peer_id
	if owner_id == multiplayer.get_unique_id():
		order_updated.emit(order)
		orders_synced.emit()
	elif multiplayer.get_peers().has(owner_id):
		_mark_cart_lines.rpc_id(owner_id, order.order_id, completed)


@rpc("authority", "call_remote", "reliable")
func _mark_cart_lines(order_id: int, completed: PackedStringArray) -> void:
	var order: OrderData = get_player_order(multiplayer.get_unique_id())
	if order == null or order.order_id != order_id:
		return

	for item: OrderItem in order.items:
		if item.product != null and completed.has(item.product.resource_path):
			item.picked_quantity = item.quantity
			item.fully_picked = true

	order_updated.emit(order)
	orders_synced.emit()


func record_order_stock_returned(
	order_id: int,
	product: ProductData
) -> void:
	if not multiplayer.is_server():
		return

	if product == null:
		return

	if not collected_order_stock.has(order_id):
		return

	var stock: Dictionary = collected_order_stock[order_id]
	var path: String = product.resource_path
	var count: int = int(stock.get(path, 0))

	if count <= 0:
		return

	if count == 1:
		stock.erase(path)
	else:
		stock[path] = count - 1



func restore_cancelled_order_stock(order_id: int) -> void:
	if not multiplayer.is_server():
		return

	if not collected_order_stock.has(order_id):
		return

	var stock: Dictionary = collected_order_stock[order_id]
	var displays: Array[Node] = get_tree().get_nodes_in_group(
		"product_displays"
	)

	for product_path: String in stock:
		var remaining: int = int(stock[product_path])

		for node: Node in displays:
			var display: Node3D = node as Node3D

			if display == null or display.product_data == null:
				continue

			if display.product_data.resource_path != product_path:
				continue

			var available_space: int = maxi(
				display.max_quantity - display.quantity,
				0
			)

			var restore_amount: int = mini(
				remaining,
				available_space
			)

			display.quantity += restore_amount
			remaining -= restore_amount

			if remaining <= 0:
				break

		if remaining > 0:
			push_warning(
				"ORDER RESTORE: Could not return %d units of %s"
				% [remaining, product_path]
			)

	collected_order_stock.erase(order_id)


func _clear_cancelled_order_held_items(order_id: int) -> void:
	if not multiplayer.is_server():
		return

	var players: Array[Node] = get_tree().get_nodes_in_group(
		"player"
	)

	for node: Node in players:
		if not node is CharacterBody3D:
			continue

		var player: CharacterBody3D = node as CharacterBody3D

		if not player.has_method("clear_cancelled_order_item"):
			continue

		var peer_id: int = player.get_multiplayer_authority()

		if peer_id == multiplayer.get_unique_id():
			player._clear_cancelled_order_item_local(order_id)
		else:
			player.clear_cancelled_order_item.rpc_id(
				peer_id,
				order_id
			)


func enter_tutorial_mode() -> void:
	if tutorial_mode:
		return

	tutorial_mode = true

	_saved_orders = orders.duplicate()
	_saved_order_deadlines = waiting_order_deadlines.duplicate(true)
	_saved_collected_order_stock = collected_order_stock.duplicate(true)
	_saved_next_order_id = next_order_id

	orders.clear()
	waiting_order_deadlines.clear()
	collected_order_stock.clear()

	next_order_id = 1

	orders_synced.emit()

	print("ORDER MANAGER: Tutorial mode enabled.")


func exit_tutorial_mode() -> void:
	if not tutorial_mode:
		return

	orders = _saved_orders.duplicate()
	waiting_order_deadlines = _saved_order_deadlines.duplicate(true)
	collected_order_stock = _saved_collected_order_stock.duplicate(true)

	next_order_id = _saved_next_order_id

	_saved_orders.clear()
	_saved_order_deadlines.clear()
	_saved_collected_order_stock.clear()

	tutorial_mode = false

	orders_synced.emit()

	print("ORDER MANAGER: Tutorial mode disabled.")


func create_tutorial_order(
	order_items: Array[OrderItem]
) -> OrderData:
	if not multiplayer.is_server():
		return null

	if not tutorial_mode:
		return null

	for existing_order: OrderData in orders:
		if (
			existing_order.state == OrderData.OrderState.WAITING
			or existing_order.state == OrderData.OrderState.ACTIVE
		):
			return null

	var order: OrderData = OrderData.new()

	order.order_id = next_order_id
	next_order_id += 1

	for source_item: OrderItem in order_items:
		if source_item == null:
			continue

		if source_item.product == null:
			continue

		if source_item.quantity <= 0:
			continue

		var item: OrderItem = OrderItem.new()

		item.product = source_item.product
		item.quantity = source_item.quantity

		order.items.append(item)

	if order.items.is_empty():
		return null

	order.initialize()

	orders.append(order)

	order_generated.emit(order)
	orders_synced.emit()

	print("TUTORIAL: Generated online order #", order.order_id)

	return order


func pack_order(order: OrderData) -> bool:
	if not multiplayer.is_server():
		return false

	if order == null:
		return false

	if order.state != OrderData.OrderState.ACTIVE:
		return false

	# Preserve the existing tutorial progression.
	if tutorial_mode:
		return complete_order(order)

	order.state = OrderData.OrderState.PACKED

	collected_order_stock.erase(order.order_id)

	recovery_timer = _traffic_setting(solo_recovery, completion_recovery)

	order_updated.emit(order)
	_sync_orders(order)

	order_packed.emit(order)

	print(
		"ORDER DIRECTOR: Order #",
		order.order_id,
		" packed and awaiting courier."
	)

	return true


func notify_courier_arrived(order_id: int) -> void:
	courier_arrived.emit(order_id)
