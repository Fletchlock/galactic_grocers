extends Node
class_name TutorialManager


signal stage_changed(stage: int)


enum TutorialStage {
	INTRO,
	REACH_TRAINING_AREA,
	STOCK_SHELVES,
	CHECKOUT_INTRO,
	FIRST_CUSTOMER,
	CART_INTRO,
	FIRST_ONLINE_ORDER,
	REORDER_STOCK,
	INSUFFICIENT_FUNDS,
	SUBMIT_STOCK_ORDER,
	RECEIVE_DELIVERY,
	FINAL_TEST,
	PUNCH_OUT,
	EXIT_STORE,
	COMPLETED
}


@export_group("Tutorial References")
@export var tutorial_marker: TutorialMarker
@export var tutorial_hud: TutorialHUD
@export var tutorial_popup: TutorialPopup

@export_group("Stocking Exercise")
@export var stock_room_door: Area51AutomaticDoors
@export var stock_shelf: Node3D
@export var stock_room_marker: Node3D
@export var required_product_displays: Array[Node3D] = []

@export_group("Checkout Exercise")
@export var tutorial_checkout: Checkout
@export var checkout_marker: TutorialMarker
@export var customer_product_displays: Array[Node3D] = []
@export var tutorial_shopper_spawner: TutorialShopperSpawner

@export_group("Cart Exercise")
@export var tutorial_cart: RigidBody3D
@export var cart_pickup_marker: TutorialMarker
@export var cart_parking_marker: TutorialMarker
@export var cart_parking_area: CartParkingArea

@export_group("Online Order Exercise")
@export var tutorial_order_accept_area: AcceptOrderArea
@export var order_accept_marker: TutorialMarker
@export var tutorial_order_items: Array[OrderItem] = []
@export var tutorial_order_scan_area: OnlineCheckoutScanArea
@export var tutorial_order_finish_area: FinishCheckoutArea
@export var online_scanner_highlight: PulsingHighlight
@export var accept_order_highlight: PulsingHighlight
@export var finish_checkout_highlight: PulsingHighlight

@export_group("Stock Ordering Exercise")
@export var tutorial_restock_scanner: Node3D
@export var restock_scanner_marker: TutorialMarker
@export var stock_order_terminal_marker: TutorialMarker
@export var reorder_product_displays: Array[Node3D] = []
@export var tutorial_missing_stock: int = 20

@export_group("Delivery Exercise")
@export var delivery_arrival_marker: TutorialMarker
@export var tutorial_delivery_delay: float = 3.0

@export_group("Final Test")
@export var final_test_customer_delay: float = 5.0
@export var final_test_order_delay: float = 5.0

@export var final_test_shopping_min: int = 3
@export var final_test_shopping_max: int = 5

@export var final_test_order_one_items: Array[OrderItem] = []
@export var final_test_order_two_items: Array[OrderItem] = []

@export_group("Punch Out Exercise")
@export var tutorial_punch_clock: PunchClock
@export var punch_clock_marker: TutorialMarker

@export_group("Exit Sequence")
@export var exit_door_1: Area51AutomaticDoors
@export var exit_door_5: Area51AutomaticDoors
@export var exit_door_6: Area51AutomaticDoors
@export var exit_door_7: Area51AutomaticDoors

@export var door_1_marker: TutorialMarker
@export var hallway_marker_1: TutorialMarker
@export var hallway_marker_2: TutorialMarker
@export var hallway_marker_3: TutorialMarker
@export var hallway_marker_4: TutorialMarker
@export var exit_marker: TutorialMarker

@export_group("Timing")
@export var task_complete_delay: float = 1.0
@export var next_task_delay: float = 0.5


var current_stage: TutorialStage = TutorialStage.INTRO
var local_player: Node3D

var stock_room_task_active: bool = false
var stocking_task_active: bool = false
var completed_stock_displays: Array[Node3D] = []

var checkout_intro_active: bool = false
var checkout_marker_reached: bool = false
var first_customer: ShopperAI = null
var first_customer_arrived: bool = false
var barcode_instruction_shown: bool = false
var produce_instruction_shown: bool = false

var customer_checkout_task_active: bool = false

var barcode_products_bagged: int = 0
var produce_products_bagged: int = 0

var waiting_for_customer_exit: bool = false
var checkout_exit_task_active: bool = false

var cart_intro_active: bool = false
var cart_retrieved: bool = false
var cart_inside_parking: bool = false

var tutorial_order: OrderData = null
var order_accept_task_active: bool = false
var order_picking_active: bool = false
var order_cart_retrieved: bool = false
var order_products_collected: bool = false

var tutorial_cart_grid: CartGrid = null

var required_order_quantities: Dictionary = {}
var highlighted_order_displays: Array[Node3D] = []

var order_checkout_active: bool = false
var order_scanning_complete: bool = false
var order_total_items: int = 0
var order_scanned_items: int = 0

var reorder_task_active: bool = false
var restock_scanner_retrieved: bool = false
var restock_products_ordered: bool = false
var restock_scanner_returned: bool = false
var required_reorder_products: Dictionary = {}

var insufficient_funds_task_active: bool = false
var insufficient_funds_confirmed: bool = false
var stock_order_affordable: bool = false
var revised_scanner_returned: bool = false

var stock_submission_active: bool = false
var tutorial_placed_stock_order: Dictionary = {}
var stock_cash_before_purchase: float = 0.0

var delivery_task_active: bool = false
var tutorial_delivery_arrived: bool = false
var delivered_product_quantities: Dictionary = {}

var delivery_restock_active: bool = false
var delivery_restock_displays: Array[Node3D] = []
var delivery_starting_quantities: Dictionary = {}
var delivery_objective_indices: Dictionary = {}
var completed_delivery_products: Array[String] = []

var final_test_active: bool = false

var final_customers_spawned: int = 0
var final_customers_served: int = 0
var final_orders_completed: int = 0

var final_test_shoppers: Array[ShopperAI] = []
var final_test_order: OrderData = null

var final_third_customer: ShopperAI = null
var final_second_order_requested: bool = false

var final_shopping_lists: Array = []

var punch_out_task_active: bool = false

var exit_sequence_active: bool = false
var exit_sequence_index: int = 0

var exit_sequence_markers: Array[TutorialMarker] = []


func _ready() -> void:
	tutorial_marker.player_entered.connect(_on_marker_entered)
	stock_room_marker.player_entered.connect(_on_stock_room_marker_entered)
	stock_room_marker.deactivate()
	checkout_marker.player_entered.connect(_on_checkout_marker_entered)
	checkout_marker.deactivate()
	tutorial_checkout.customer_ready_at_checkout.connect(
		_on_first_customer_arrived
	)
	_set_tutorial_cart_enabled(false)

	cart_pickup_marker.deactivate()
	cart_parking_marker.deactivate()
	
	tutorial_order_accept_area.allow_orders = false
	order_accept_marker.deactivate()
	tutorial_order_scan_area.allow_scanning = false
	tutorial_order_finish_area.allow_finish_checkout = false
	tutorial_restock_scanner.allow_pickup = false

	restock_scanner_marker.deactivate()
	stock_order_terminal_marker.deactivate()

	stock_order_terminal_marker.player_entered.connect(
		_on_stock_order_terminal_reached
	)

	StockOrderManager.stock_order_result.connect(
		_on_tutorial_stock_order_result
	)

	delivery_arrival_marker.deactivate()

	delivery_arrival_marker.player_entered.connect(
		_on_delivery_area_reached
	)	

	tutorial_checkout.customer_ready_at_checkout.connect(
		_on_final_customer_at_checkout
	)

	punch_clock_marker.deactivate()

	tutorial_punch_clock.tutorial_allow_punch_out = false

	tutorial_punch_clock.tutorial_punched_out.connect(
		_on_tutorial_punched_out
	)

	_setup_exit_sequence()


func _process(_delta: float) -> void:
	if stocking_task_active:
		_update_stocking_progress()

	if checkout_intro_active:
		_update_checkout_intro()

	if customer_checkout_task_active:
		_update_customer_checkout_progress()

	_update_checkout_guidance()

	if checkout_exit_task_active:
		_update_checkout_exit_task()

	if cart_intro_active:
		_update_cart_intro_progress()

	if order_accept_task_active:
		_update_order_accept_progress()

	if order_picking_active:
		_update_order_picking_progress()

	if order_checkout_active:
		_update_order_checkout_progress()

	_update_online_order_guidance()

	if reorder_task_active:
		_update_reorder_progress()

	if insufficient_funds_task_active:
		_update_insufficient_funds_progress()

	if delivery_restock_active:
		_update_delivery_restock_progress()

	if final_test_active:
		_update_final_test_order_progress()


# --------------------------------------------------
# STAGE MANAGEMENT
# --------------------------------------------------

func start_tutorial() -> void:
	if current_stage != TutorialStage.INTRO:
		return

	_populate_stock_shelf()

	_set_stage(TutorialStage.REACH_TRAINING_AREA)


func _set_stage(stage: TutorialStage) -> void:
	current_stage = stage

	stage_changed.emit(current_stage)

	match current_stage:

		TutorialStage.REACH_TRAINING_AREA:
			_start_training_area_task()

		TutorialStage.STOCK_SHELVES:
			_start_stock_shelves_task()
			
		TutorialStage.CHECKOUT_INTRO:
			_start_checkout_intro_task()
			
		TutorialStage.FIRST_CUSTOMER:
			_start_first_customer_task()

		TutorialStage.CART_INTRO:
			_start_cart_intro_task()

		TutorialStage.FIRST_ONLINE_ORDER:
			_start_first_online_order_task()

		TutorialStage.REORDER_STOCK:
			_start_reorder_stock_task()

		TutorialStage.INSUFFICIENT_FUNDS:
			_start_insufficient_funds_task()

		TutorialStage.SUBMIT_STOCK_ORDER:
			_start_submit_stock_order_task()

		TutorialStage.RECEIVE_DELIVERY:
			_start_receive_delivery_task()

		TutorialStage.FINAL_TEST:
			_start_final_test_task()

		TutorialStage.PUNCH_OUT:
			_start_punch_out_task()

		TutorialStage.EXIT_STORE:
			_start_exit_store_task()


# --------------------------------------------------
# REACH TRAINING AREA
# --------------------------------------------------

func _start_training_area_task() -> void:
	tutorial_hud.show_task(
		"Report to the training area",
		["Move to the illuminated area."]
	)

	tutorial_marker.activate()

	if is_instance_valid(local_player):
		local_player.set_movement_locked(false)


func _on_marker_entered(player: Node3D) -> void:
	if current_stage != TutorialStage.REACH_TRAINING_AREA:
		return

	local_player = player

	tutorial_hud.complete_objective(0)

	await get_tree().create_timer(task_complete_delay).timeout

	await tutorial_hud.hide_task()

	await get_tree().create_timer(next_task_delay).timeout

	_set_stage(TutorialStage.STOCK_SHELVES)


# --------------------------------------------------
# STOCK SHELVES
# --------------------------------------------------

func _on_stock_room_marker_entered(_player: Node3D) -> void:
	if current_stage != TutorialStage.STOCK_SHELVES:
		return

	if not stock_room_task_active:
		return

	stock_room_task_active = false
	stock_room_marker.deactivate()

	var objectives: Array[String] = []

	for display: Node3D in required_product_displays:
		if not is_instance_valid(display):
			push_error("Tutorial: Invalid product display.")
			return

		var product: ProductData = display.product_data

		if product == null:
			push_error("Tutorial: ProductData missing.")
			return

		objectives.append(
			"Restock " + product.display_name
		)

	tutorial_hud.complete_objective(0)

	await get_tree().create_timer(task_complete_delay).timeout

	await tutorial_hud.hide_task()

	await get_tree().create_timer(next_task_delay).timeout

	tutorial_hud.show_task(
		"Pickup the boxes and stock the shelves",
		objectives
	)

	stocking_task_active = true

	for display: Node3D in required_product_displays:
		if is_instance_valid(display):
			display.set_tutorial_highlight(
				display.quantity < display.max_quantity
			)

func _populate_stock_shelf() -> void:
	if not multiplayer.is_server():
		return

	if not is_instance_valid(stock_shelf):
		push_error("Tutorial: Stock shelf not assigned.")
		return

	var box_slots: Node3D = (
		stock_shelf.get_node_or_null("BoxSlots") as Node3D
	)

	if box_slots == null:
		push_error("Tutorial: BoxSlots not found.")
		return

	var available_slots: Array[RestockBoxSlot] = []

	for child: Node in box_slots.get_children():
		var slot: RestockBoxSlot = child as RestockBoxSlot

		if slot == null:
			continue

		if slot.can_store_box():
			available_slots.append(slot)

	var slot_index: int = 0

	for display: Node3D in required_product_displays:
		if not is_instance_valid(display):
			continue

		var product: ProductData = display.product_data

		if product == null:
			continue

		var required_quantity: int = (
			display.max_quantity - display.quantity
		)

		if required_quantity <= 0:
			continue

		if slot_index >= available_slots.size():
			push_error("Tutorial: Not enough stock shelf slots.")
			return

		var slot: RestockBoxSlot = available_slots[slot_index]

		var success: bool = slot.server_store_box(
			product.resource_path,
			required_quantity
		)

		if not success:
			push_error(
				"Tutorial: Failed to spawn box for "
				+ product.display_name
			)
			return

		slot_index += 1

		print(
			"TUTORIAL: Stock box created | ",
			product.display_name,
			" | QTY: ",
			required_quantity,
			" | SLOT: ",
			slot.name
		)

	print("TUTORIAL: Stock shelf populated.")


func _start_stock_shelves_task() -> void:
	if not is_instance_valid(local_player):
		return

	local_player.set_tutorial_input_locked(true)

	var message: String = (
		"Welcome, subject. Before we can authorize your "
		+ "deployment to our community, you must demonstrate an understanding "
		+ "of basic human retail operations.\n\n"
		+ "Your first assignment is to replenish the empty "
		+ "product displays in the store. We have prepared "
		+ "several boxes of merchandise in the stock room.\n\n"
		+ "We will unlock the stock room once you acknowledge "
		+ "these instructions."
	)

	tutorial_popup.show_popup(
		"Training Exercise 01 — Stocking Shelves",
		message
	)

	await tutorial_popup.accepted

	if not is_instance_valid(local_player):
		return

	local_player.set_tutorial_input_locked(false)

	_begin_stocking_exercise()


func _begin_stocking_exercise() -> void:
	if required_product_displays.is_empty():
		push_error("Tutorial: No required product displays assigned.")
		return

	if not is_instance_valid(stock_room_door):
		push_error("Tutorial: Stock room door not assigned.")
		return

	stocking_task_active = false
	stock_room_task_active = true

	completed_stock_displays.clear()

	stock_room_door.set_locked(false)

	tutorial_hud.show_task(
		"Locate the stock room",
		["Enter the stock room."]
	)

	stock_room_marker.activate()


func _update_stocking_progress() -> void:
	for i: int in range(required_product_displays.size()):
		var display: Node3D = required_product_displays[i]

		if not is_instance_valid(display):
			continue

		if completed_stock_displays.has(display):
			continue

		if display.quantity < display.max_quantity:
			continue

		completed_stock_displays.append(display)
		display.set_tutorial_highlight(false)
		tutorial_hud.complete_objective(i)

		print(
			"TUTORIAL: Restocked ",
			display.product_data.display_name
		)

	if completed_stock_displays.size() == required_product_displays.size():
		stocking_task_active = false

		_complete_stocking_exercise()
		

func _complete_stocking_exercise() -> void:
	print("TUTORIAL: Stocking exercise complete.")

	await get_tree().create_timer(task_complete_delay).timeout

	await tutorial_hud.hide_task()

	await get_tree().create_timer(next_task_delay).timeout

	_set_stage(TutorialStage.CHECKOUT_INTRO)


# --------------------------------------------------
# CHECKOUT INTRODUCTION
# --------------------------------------------------

func _start_checkout_intro_task() -> void:
	if not is_instance_valid(local_player):
		return

	local_player.set_tutorial_input_locked(true)

	var message: String = (
		"Well done, subject. You have demonstrated an "
		+ "adequate understanding of merchandise replenishment.\n\n"
		+ "Your next assignment is to operate a human "
		+ "retail checkout station.\n\n"
		+ "Proceed to the illuminated checkout station "
		+ "and interact with it to prepare for your "
		+ "first human customer."
	)

	tutorial_popup.show_popup(
		"Training Exercise 02 — Checkout Operations",
		message
	)

	await tutorial_popup.accepted

	if not is_instance_valid(local_player):
		return

	local_player.set_tutorial_input_locked(false)

	checkout_intro_active = true
	checkout_marker_reached = false

	tutorial_hud.show_task(
		"Prepare the checkout",
		[
			"Move to the checkout station.",
			"Interact with the checkout."
		]
	)

	checkout_marker.activate()


func _on_checkout_marker_entered(player: Node3D) -> void:
	if not checkout_intro_active:
		return

	if checkout_marker_reached:
		return

	if player != local_player:
		return

	checkout_marker_reached = true
	checkout_marker.deactivate()

	tutorial_hud.complete_objective(0)
	
	
func _update_checkout_intro() -> void:
	if not is_instance_valid(local_player):
		return

	if not local_player.checkout_mode_active:
		return

	if local_player.active_checkout != tutorial_checkout:
		return

	checkout_intro_active = false

	if not checkout_marker_reached:
		checkout_marker_reached = true
		checkout_marker.deactivate()
		tutorial_hud.complete_objective(0)

	tutorial_hud.complete_objective(1)

	await get_tree().create_timer(task_complete_delay).timeout

	await tutorial_hud.hide_task()

	await get_tree().create_timer(next_task_delay).timeout

	_set_stage(TutorialStage.FIRST_CUSTOMER)
	

### FIRST CUSTOMER INTRO	

func _start_first_customer_task() -> void:
	if not is_instance_valid(local_player):
		return

	local_player.set_tutorial_input_locked(true)

	var message: String = (
		"Excellent, subject. You are now ready to "
		+ "serve your first human customer.\n\n"
		+ "We will send a human into the training store "
		+ "to select several products. Once they have "
		+ "finished shopping, they will approach your "
		+ "checkout station.\n\n"
		+ "Remain at your station and await their arrival. "
		+ "Further instructions will be provided when required."
	)

	tutorial_popup.show_popup(
		"Your First Human Customer",
		message
	)

	await tutorial_popup.accepted

	if not is_instance_valid(local_player):
		return

	local_player.set_tutorial_input_locked(false)

	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

	tutorial_hud.show_task(
		"Serve your first customer",
		["Wait for the customer to arrive."]
	)

	var shopper: ShopperAI = (
		tutorial_shopper_spawner.spawn_tutorial_shopper(
			customer_product_displays
		)
	)

	if shopper == null:
		push_error("Tutorial: Failed to spawn customer.")
		return

	first_customer = shopper
	first_customer_arrived = false
	barcode_instruction_shown = false
	produce_instruction_shown = false

	shopper.finished_shopping.connect(
		_on_first_customer_finished
	)


func _on_first_customer_arrived(customer: ShopperAI) -> void:
	if current_stage != TutorialStage.FIRST_CUSTOMER:
		return

	if customer != first_customer:
		return

	if first_customer_arrived:
		return

	if not is_instance_valid(local_player):
		return

	first_customer_arrived = true

	local_player.set_tutorial_input_locked(true)

	tutorial_hud.complete_objective(0)

	await get_tree().create_timer(task_complete_delay).timeout

	await tutorial_hud.hide_task()

	await get_tree().create_timer(next_task_delay).timeout

	barcode_products_bagged = 0
	produce_products_bagged = 0

	tutorial_hud.show_task(
		"Process the customer's groceries",
		[
			"Scan and bag barcode products (0/3)",
			"Scan and bag produce products (0/3)",
			"Wait for the customer to leave."
		]
	)

	customer_checkout_task_active = true

	local_player.set_tutorial_input_locked(false)


func _show_barcode_instructions() -> void:
	if barcode_instruction_shown:
		return

	if not is_instance_valid(local_player):
		return

	barcode_instruction_shown = true

	local_player.set_tutorial_input_locked(true)

	var message: String = (
		"Your first human customer has arrived.\n\n"
		+ "Most packaged human merchandise contains "
		+ "a barcode that identifies the product.\n\n"
		+ "Pick up a packaged product and locate its barcode. "
		+ "Hold the Rotate button and move the mouse or left stick "
		+ "to rotate the product.\n\n"
		+ "Hold Alternate + Rotate button to rotate the product "
		+ "on another axis.\n\n"
		+ "Position the barcode face down over the scanner "
		+ "and it will scan the product.\n\n"
		+ "Once successfully scanned, place the product "
		+ "above the shopping bag and Interact."
	)

	tutorial_popup.show_popup(
		"Barcode Scanning",
		message
	)

	await tutorial_popup.accepted

	if not is_instance_valid(local_player):
		return

	local_player.set_tutorial_input_locked(false)

	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	

func _on_first_customer_finished() -> void:
	if current_stage != TutorialStage.FIRST_CUSTOMER:
		return

	if not waiting_for_customer_exit:
		push_warning("Tutorial: Customer left before exercise completion.")
		return

	if not is_instance_valid(local_player):
		return

	waiting_for_customer_exit = false
	customer_checkout_task_active = false

	local_player.set_tutorial_input_locked(true)

	tutorial_hud.complete_objective(2)

	await get_tree().create_timer(task_complete_delay).timeout

	await tutorial_hud.hide_task()

	await get_tree().create_timer(next_task_delay).timeout

	_show_checkout_completion()


func _update_customer_checkout_progress() -> void:
	if not is_instance_valid(local_player):
		return

	if not local_player.checkout_mode_active:
		return

	if local_player.active_checkout != tutorial_checkout:
		return

	if tutorial_popup.is_open:
		return

	var product: ProductData = local_player.held_item

	if (
		product != null
		and local_player.held_item_origin
			== local_player.ItemOrigin.CHECKOUT_GRID
	):
		if product.product_category == "produce":
			if not produce_instruction_shown:
				_show_produce_instructions()
				return
		else:
			if not barcode_instruction_shown:
				_show_barcode_instructions()
				return

	_update_bagged_product_counts()
	
	
func _show_produce_instructions() -> void:
	if produce_instruction_shown:
		return

	if not is_instance_valid(local_player):
		return

	produce_instruction_shown = true

	local_player.set_tutorial_input_locked(true)

	var message: String = (
		"Fresh human produce does not contain a barcode.\n\n"
		+ "Instead, each produce item has a unique product "
		+ "code that must be entered manually.\n\n"
		+ "Position the produce over the scanner to "
		+ "display its product code.\n\n"
		+ "Enter the directional sequence shown on the "
		+ "display. An incorrect entry will require you "
		+ "to repeat the sequence.\n\n"
		+ "Once the code has been successfully entered, "
		+ "place the produce above the bag and Interact."
	)

	tutorial_popup.show_popup(
		"Produce Product Codes",
		message
	)

	await tutorial_popup.accepted

	if not is_instance_valid(local_player):
		return

	local_player.set_tutorial_input_locked(false)

	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _update_bagged_product_counts() -> void:
	var barcode_count: int = 0
	var produce_count: int = 0

	for product: ProductData in tutorial_checkout.bag_grid.cart_items:
		if product == null:
			continue

		if product.product_category == "produce":
			produce_count += 1
		else:
			barcode_count += 1

	if barcode_count > barcode_products_bagged:
		barcode_products_bagged = barcode_count

		tutorial_hud.update_objective(
			0,
			"Scan and bag barcode products (%d/3)"
			% barcode_products_bagged
		)

		if barcode_products_bagged >= 3:
			tutorial_hud.complete_objective(0)

	if produce_count > produce_products_bagged:
		produce_products_bagged = produce_count

		tutorial_hud.update_objective(
			1,
			"Scan and bag produce products (%d/3)"
			% produce_products_bagged
		)

		if produce_products_bagged >= 3:
			tutorial_hud.complete_objective(1)

	if (
		barcode_products_bagged >= 3
		and produce_products_bagged >= 3
	):
		customer_checkout_task_active = false
		waiting_for_customer_exit = true

		tutorial_hud.complete_objective(0)
		tutorial_hud.complete_objective(1)

		print("TUTORIAL: All customer products scanned and bagged.")


func _show_checkout_completion() -> void:
	if not is_instance_valid(local_player):
		return

	var message: String = (
		"Congratulations, subject. You have successfully "
		+ "completed your first human retail transaction.\n\n"
		+ "Accurate and efficient checkout operations "
		+ "are essential to maintaining customer satisfaction.\n\n"
		+ "You have demonstrated the ability to process "
		+ "both packaged merchandise and fresh produce.\n\n"
		+ "You may now Exit from the checkout station "
		+ "and prepare for your next assignment."
	)

	tutorial_popup.show_popup(
		"Training Exercise 02 — Complete",
		message
	)

	await tutorial_popup.accepted

	if not is_instance_valid(local_player):
		return

	tutorial_checkout.checkout_exit_locked = false

	local_player.set_tutorial_input_locked(false)

	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

	tutorial_hud.show_task(
		"Leave the checkout station",
		["Exit checkout mode."]
	)

	checkout_exit_task_active = true


func _update_checkout_exit_task() -> void:
	if not is_instance_valid(local_player):
		return

	if local_player.checkout_mode_active:
		return

	checkout_exit_task_active = false

	tutorial_hud.complete_objective(0)

	await get_tree().create_timer(task_complete_delay).timeout

	await tutorial_hud.hide_task()

	await get_tree().create_timer(next_task_delay).timeout

	_set_stage(TutorialStage.CART_INTRO)


func _update_checkout_guidance() -> void:
	if not is_instance_valid(local_player):
		_clear_checkout_guidance()
		return

	if tutorial_popup.is_open:
		_clear_checkout_guidance()
		return

	if not local_player.checkout_mode_active:
		_clear_checkout_guidance()
		return

	if local_player.active_checkout != tutorial_checkout:
		_clear_checkout_guidance()
		return

	var product: ProductData = local_player.held_item

	if product == null:
		_clear_checkout_guidance()
		return

	if local_player.held_item_origin != local_player.ItemOrigin.CHECKOUT_GRID:
		_clear_checkout_guidance()
		return

	var scanned: bool = (
		local_player.checkout_scanned_product_path
		== product.resource_path
	)

	var entering_code: bool = (
		not scanned
		and local_player.checkout_barcode_product_path
			== product.resource_path
	)

	tutorial_checkout.set_scanner_guidance(
		not scanned and not entering_code
	)

	tutorial_checkout.set_bag_guidance(scanned)


func _clear_checkout_guidance() -> void:
	tutorial_checkout.set_scanner_guidance(false)
	tutorial_checkout.set_bag_guidance(false)


### CART INTRO


func _start_cart_intro_task() -> void:
	if not is_instance_valid(local_player):
		return

	cart_retrieved = false
	cart_inside_parking = false

	local_player.set_tutorial_input_locked(true)

	var message: String = (
		"The cart is your mobile item holder. "
		+ "It will come in handy when picking large online orders.\n\n"
		+ "While you were learning the checkout, we brought you "
		+ "a small cart to help with the next assignment.\n\n"
		+ "Retrieve the cart from the stockroom and bring it "
		+ "to the designated cart parking area in the store."
	)

	tutorial_popup.show_popup(
		"Training Exercise 03 — Cart Operations",
		message
	)

	await tutorial_popup.accepted

	if not is_instance_valid(local_player):
		return

	_set_tutorial_cart_enabled(true)

	tutorial_hud.show_task(
		"Retrieve and park the cart",
		[
			"Retrieve the cart from the stockroom.",
			"Push the cart to the parking area.",
			"Release the cart inside the parking area."
		]
	)

	cart_pickup_marker.activate()

	cart_intro_active = true

	local_player.set_tutorial_input_locked(false)

	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _set_tutorial_cart_enabled(enabled: bool) -> void:
	if not is_instance_valid(tutorial_cart):
		return

	tutorial_cart.visible = enabled

	tutorial_cart.process_mode = (
		Node.PROCESS_MODE_INHERIT
		if enabled
		else Node.PROCESS_MODE_DISABLED
	)


func _update_cart_intro_progress() -> void:
	if not is_instance_valid(local_player):
		return

	if not is_instance_valid(tutorial_cart):
		return

	var pushing_cart: bool = (
		local_player.attached_cart == tutorial_cart
		and tutorial_cart.is_being_pushed
	)

	# Objective 1: Retrieve the cart.
	if not cart_retrieved:
		if not pushing_cart:
			return

		cart_retrieved = true

		tutorial_hud.complete_objective(0)

		cart_pickup_marker.deactivate()
		cart_parking_marker.activate()

	# Objective 2: Bring the cart into the parking area.
	var inside_parking: bool = (
		cart_parking_area.contains_cart(tutorial_cart)
	)

	if not cart_inside_parking and inside_parking:
		cart_inside_parking = true

		tutorial_hud.complete_objective(1)

	# Objective 3: Release the cart inside the parking area.
	if (
		inside_parking
		and not tutorial_cart.is_being_pushed
		and local_player.attached_cart == null
		and tutorial_cart.last_release_peer_id
			== multiplayer.get_unique_id()
	):
		_complete_cart_intro()


func _complete_cart_intro() -> void:
	cart_intro_active = false

	cart_pickup_marker.deactivate()
	cart_parking_marker.deactivate()

	tutorial_hud.complete_objective(2)

	local_player.set_tutorial_input_locked(true)

	await get_tree().create_timer(task_complete_delay).timeout

	await tutorial_hud.hide_task()

	await get_tree().create_timer(next_task_delay).timeout

	local_player.set_tutorial_input_locked(false)

	_set_stage(TutorialStage.FIRST_ONLINE_ORDER)


### ONLINE ORDER INTRO

func _start_first_online_order_task() -> void:
	if not is_instance_valid(local_player):
		return

	local_player.set_tutorial_input_locked(true)

	var message: String = (
		"Human customers can also place orders remotely.\n\n"
		+ "These online orders must be collected from the "
		+ "store shelves and processed at the designated "
		+ "online order checkout.\n\n"
		+ "When a new order becomes available, interact "
		+ "with the online order mouse to accept it."
	)

	tutorial_popup.show_popup(
		"Training Exercise 04 — Online Orders",
		message
	)

	await tutorial_popup.accepted

	if not is_instance_valid(local_player):
		return
	
	var hud: Node = get_tree().get_first_node_in_group(
		"day_time_hud"
	)

	if is_instance_valid(hud):
		hud.enable_tutorial_order_hud()	
	
	tutorial_order = OrderManager.create_tutorial_order(
		tutorial_order_items
	)

	if tutorial_order == null:
		push_error("Tutorial: Failed to generate online order.")
		local_player.set_tutorial_input_locked(false)
		return

	tutorial_order_accept_area.allow_orders = true

	tutorial_hud.show_task(
		"Accept an online order",
		["Accept the order at the online order checkout."]
	)

	order_accept_marker.activate()

	order_accept_task_active = true

	local_player.set_tutorial_input_locked(false)

	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _update_order_accept_progress() -> void:
	if not is_instance_valid(local_player):
		return

	if tutorial_order == null:
		return

	if tutorial_order.state != OrderData.OrderState.ACTIVE:
		return

	if (
		tutorial_order.accepted_by_peer_id
		!= local_player.get_multiplayer_authority()
	):
		return

	order_accept_task_active = false

	order_accept_marker.deactivate()

	tutorial_hud.complete_objective(0)

	tutorial_order_accept_area.allow_orders = false

	local_player.set_tutorial_input_locked(true)

	await get_tree().create_timer(task_complete_delay).timeout

	await tutorial_hud.hide_task()

	await get_tree().create_timer(next_task_delay).timeout

	print("TUTORIAL: Online order accepted.")

	_start_order_picking_task()


func _start_order_picking_task() -> void:
	if not is_instance_valid(local_player):
		return

	tutorial_cart_grid = tutorial_cart.get_node_or_null(
		"CartGrid"
	) as CartGrid

	if tutorial_cart_grid == null:
		push_error("Tutorial: CartGrid not found.")
		local_player.set_tutorial_input_locked(false)
		return

	var message: String = (
		"Your accepted order is displayed on your screen.\n\n"
		+ "The order lists the products requested by the "
		+ "customer and the quantity required of each.\n\n"
		+ "Retrieve your cart and collect the requested "
		+ "products from the store shelves.\n\n"
		+ "Online orders normally have a time limit. "
		+ "The timer has been disabled for this exercise "
		+ "to allow you to practise at your own pace.\n\n"
		+ "For this exercise, the required shelf tags will "
		+ "also be highlighted to assist you."
	)

	tutorial_popup.show_popup(
		"Picking Online Orders",
		message
	)

	await tutorial_popup.accepted

	if not is_instance_valid(local_player):
		return

	order_cart_retrieved = false
	order_products_collected = false

	_prepare_order_picking()

	tutorial_hud.show_task(
		"Collect the customer's order",
		[
			"Retrieve the cart.",
			"Collect all required products.",
			"Return the cart to the online order checkout."
		]
	)

	order_picking_active = true

	local_player.set_tutorial_input_locked(false)

	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	

func _prepare_order_picking() -> void:
	required_order_quantities.clear()
	highlighted_order_displays.clear()

	# Build the required product quantities.
	for item: OrderItem in tutorial_order.items:
		if item.product == null:
			continue

		var product_path: String = item.product.resource_path

		required_order_quantities[product_path] = (
			int(required_order_quantities.get(product_path, 0))
			+ item.quantity
		)

	# Locate the corresponding product displays.
	var displays: Array[Node] = (
		get_tree().get_nodes_in_group("product_displays")
	)

	for node: Node in displays:
		var display: Node3D = node as Node3D

		if display == null:
			continue

		if not get_parent().is_ancestor_of(display):
			continue

		if display.product_data == null:
			continue

		var product_path: String = (
			display.product_data.resource_path
		)

		if not required_order_quantities.has(product_path):
			continue

		highlighted_order_displays.append(display)

		display.set_tutorial_highlight(true)


func _get_grid_quantities(grid: CartGrid) -> Dictionary:
	var quantities: Dictionary = {}

	if not is_instance_valid(grid):
		return quantities

	for product: ProductData in grid.cart_items:
		if product == null:
			continue

		var product_path: String = product.resource_path

		quantities[product_path] = (
			int(quantities.get(product_path, 0)) + 1
		)

	return quantities


func _is_tutorial_cart_complete(
	quantities: Dictionary
) -> bool:
	# Check for missing or excess required products.
	for product_path: String in required_order_quantities:
		var required: int = int(
			required_order_quantities[product_path]
		)

		var collected: int = int(
			quantities.get(product_path, 0)
		)

		if collected != required:
			return false

	# Check for products that were not ordered.
	for product_path: String in quantities:
		if not required_order_quantities.has(product_path):
			return false

	return true


func _update_order_picking_progress() -> void:
	if not is_instance_valid(local_player):
		return

	if not is_instance_valid(tutorial_cart_grid):
		return

	# Objective 1: Retrieve the cart.
	if not order_cart_retrieved:
		if (
			local_player.attached_cart == tutorial_cart
			and tutorial_cart.is_being_pushed
		):
			order_cart_retrieved = true

			tutorial_hud.complete_objective(0)

	# Check for successful unloading BEFORE checking
	# the remaining cart contents.
	if _is_tutorial_cart_unloaded():
		_complete_order_picking()
		return

	# Count products currently in the cart.
	var quantities: Dictionary = (
		_get_grid_quantities(tutorial_cart_grid)
	)

	# Include products already unloaded at the checkout.
	var order_grid: OrderGrid = cart_parking_area.order_grid

	if is_instance_valid(order_grid):
		if order_grid.order_owner_peer_id == local_player.get_multiplayer_authority():
			var checkout_quantities: Dictionary = (
				_get_grid_quantities(order_grid)
			)

			for product_path: String in checkout_quantities:
				quantities[product_path] = (
					int(quantities.get(product_path, 0))
					+ int(checkout_quantities[product_path])
				)

	# Update the required shelf highlights.
	for display: Node3D in highlighted_order_displays:
		if not is_instance_valid(display):
			continue

		var product_path: String = (
			display.product_data.resource_path
		)

		var required: int = int(
			required_order_quantities[product_path]
		)

		var collected: int = int(
			quantities.get(product_path, 0)
		)

		display.set_tutorial_highlight(
			collected < required
		)

	var complete: bool = (
		_is_tutorial_cart_complete(quantities)
	)

	# Objective 2: Collect all required products.
	if complete and not order_products_collected:
		order_products_collected = true

		tutorial_hud.complete_objective(1)

		cart_parking_marker.activate()

		print("TUTORIAL: All requested products collected.")

	elif not complete and order_products_collected:
		order_products_collected = false

		tutorial_hud.reset_objective(1)

		cart_parking_marker.deactivate()


func _is_tutorial_cart_unloaded() -> bool:
	if not order_cart_retrieved:
		return false

	if not tutorial_order.checkout_started:
		return false

	if tutorial_cart.is_being_pushed:
		return false

	if local_player.attached_cart != null:
		return false

	if not cart_parking_area.contains_cart(tutorial_cart):
		return false

	if tutorial_cart_grid.has_items():
		return false

	var order_grid: OrderGrid = cart_parking_area.order_grid

	if not is_instance_valid(order_grid):
		return false

	if order_grid.order_owner_peer_id != local_player.get_multiplayer_authority():
		return false

	var quantities: Dictionary = (
		_get_grid_quantities(order_grid)
	)

	return _is_tutorial_cart_complete(quantities)


func _complete_order_picking() -> void:
	order_picking_active = false
	order_products_collected = true

	cart_parking_marker.deactivate()

	for display: Node3D in highlighted_order_displays:
		if is_instance_valid(display):
			display.set_tutorial_highlight(false)

	highlighted_order_displays.clear()

	tutorial_hud.complete_objective(1)
	tutorial_hud.complete_objective(2)

	local_player.set_tutorial_input_locked(true)

	print("TUTORIAL: Cart parked and order unloaded.")

	await get_tree().create_timer(task_complete_delay).timeout

	await tutorial_hud.hide_task()

	await get_tree().create_timer(next_task_delay).timeout

	_start_online_order_checkout_task()


func _start_online_order_checkout_task() -> void:
	if not is_instance_valid(local_player):
		return

	var message: String = (
		"Your collected products have been transferred "
		+ "to the online order checkout.\n\n"
		+ "Pick up each product and interact with the "
		+ "scanner to process it.\n\n"
		+ "Fresh produce will require its product code, "
		+ "just as it did during your previous checkout "
		+ "exercise.\n\n"
		+ "Once all products have been scanned, interact "
		+ "with Finish Checkout to complete the order."
		+ "*** WIP ***"
	)

	tutorial_popup.show_popup(
		"Processing Online Orders",
		message
	)

	await tutorial_popup.accepted

	if not is_instance_valid(local_player):
		return

	order_total_items = 0
	order_scanned_items = 0
	order_scanning_complete = false

	for item: OrderItem in tutorial_order.items:
		order_total_items += item.quantity

	tutorial_hud.show_task(
		"Process the online order",
		[
			"Scan all products (0/%d)" % order_total_items,
			"Finish the online order checkout."
		]
	)

	tutorial_order_scan_area.allow_scanning = true

	order_checkout_active = true

	local_player.set_tutorial_input_locked(false)

	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _update_order_checkout_progress() -> void:
	if not is_instance_valid(local_player):
		return

	if tutorial_order == null:
		return

	# Check whether the order has been completed.
	if tutorial_order.state == OrderData.OrderState.COMPLETED:
		_complete_online_order_exercise()
		return

	# Count successfully scanned products.
	var scanned_count: int = 0

	for quantity: int in tutorial_order.scanned_items.values():
		scanned_count += quantity

	if scanned_count != order_scanned_items:
		order_scanned_items = scanned_count

		tutorial_hud.update_objective(
			0,
			"Scan all products (%d/%d)" % [
				order_scanned_items,
				order_total_items
			]
		)

	var order_grid: OrderGrid = cart_parking_area.order_grid

	var all_scanned: bool = (
		order_scanned_items >= order_total_items
		and not order_grid.has_items()
		and local_player.held_item == null
	)

	# Enable Finish Checkout once scanning is complete.
	if all_scanned and not order_scanning_complete:
		order_scanning_complete = true

		tutorial_hud.complete_objective(0)

		tutorial_order_finish_area.allow_finish_checkout = true

		print("TUTORIAL: All online order products scanned.")

	elif not all_scanned and order_scanning_complete:
		order_scanning_complete = false

		tutorial_hud.reset_objective(0)

		tutorial_order_finish_area.allow_finish_checkout = false


func _complete_online_order_exercise() -> void:
	order_checkout_active = false

	tutorial_order_scan_area.allow_scanning = false
	tutorial_order_finish_area.allow_finish_checkout = false

	tutorial_hud.complete_objective(1)

	local_player.set_tutorial_input_locked(true)

	print(
		"TUTORIAL: Online order completed. Incorrect items: ",
		tutorial_order.incorrect_item_count
	)

	await get_tree().create_timer(task_complete_delay).timeout

	await tutorial_hud.hide_task()

	await get_tree().create_timer(next_task_delay).timeout

	var message: String = (
		"Congratulations, subject.\n\n"
		+ "You have successfully processed your first "
		+ "human online order.\n\n"
		+ "You have now demonstrated the ability to "
		+ "collect, process and complete customer orders.\n\n"
		+ "Your next assignment will teach you how to "
		+ "maintain the store's inventory."
	)

	if tutorial_order.incorrect_item_count > 0:
		message = (
			"You have completed your first human online order.\n\n"
			+ "However, discrepancies were found in the "
			+ "products supplied.\n\n"
			+ "Always ensure that the products and quantities "
			+ "match the customer's order.\n\n"
			+ "Your next assignment will teach you how to "
			+ "maintain the store's inventory."
		)

	tutorial_popup.show_popup(
		"Training Exercise 04 — Complete",
		message
	)

	await tutorial_popup.accepted

	if not is_instance_valid(local_player):
		return

	local_player.set_tutorial_input_locked(false)

	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

	_set_stage(TutorialStage.REORDER_STOCK)


func _update_online_order_guidance() -> void:
	if not is_instance_valid(local_player):
		_clear_online_order_guidance()
		return

	if tutorial_popup.is_open:
		_clear_online_order_guidance()
		return

	var can_accept_order: bool = (
		not tutorial_order_accept_area.get_interaction_prompt(
			local_player
		).is_empty()
	)

	var can_scan_product: bool = (
		not tutorial_order_scan_area.get_interaction_prompt(
			local_player
		).is_empty()
	)

	var can_finish_checkout: bool = (
		not tutorial_order_finish_area.get_interaction_prompt(
			local_player
		).is_empty()
	)

	# Disable scanner guidance while entering a produce code.
	var hud: Node = get_tree().get_first_node_in_group(
		"day_time_hud"
	)

	if is_instance_valid(hud):
		if is_instance_valid(hud.barcode_hud):
			can_scan_product = false

	if is_instance_valid(accept_order_highlight):
		accept_order_highlight.set_highlight(can_accept_order)

	if is_instance_valid(online_scanner_highlight):
		online_scanner_highlight.set_highlight(can_scan_product)

	if is_instance_valid(finish_checkout_highlight):
		finish_checkout_highlight.set_highlight(
			can_finish_checkout
		)

func _clear_online_order_guidance() -> void:
	if is_instance_valid(accept_order_highlight):
		accept_order_highlight.set_highlight(false)

	if is_instance_valid(online_scanner_highlight):
		online_scanner_highlight.set_highlight(false)

	if is_instance_valid(finish_checkout_highlight):
		finish_checkout_highlight.set_highlight(false)

### REORDER STOCK

func _start_reorder_stock_task() -> void:
	if not is_instance_valid(local_player):
		return

	if not _prepare_reorder_displays():
		return

	local_player.set_tutorial_input_locked(true)

	var message: String = (
		"As human customers purchase products, "
		+ "your store's inventory will gradually decrease.\n\n"
		+ "It is your responsibility to ensure that "
		+ "the shelves remain adequately stocked.\n\n"
		+ "The restock scanner allows you to identify "
		+ "missing stock and prepare orders for additional "
		+ "products.\n\n"
		+ "Stock orders can normally be prepared between "
		+ "7 AM and 10 PM. This restriction has been "
		+ "disabled for this exercise.\n\n"
		+ "Retrieve the restock scanner to begin."
	)

	tutorial_popup.show_popup(
		"Training Exercise 05 — Ordering Stock",
		message
	)

	await tutorial_popup.accepted

	if not is_instance_valid(local_player):
		return

	restock_scanner_retrieved = false
	restock_products_ordered = false
	restock_scanner_returned = false

	tutorial_hud.show_task(
		"Prepare a stock order",
		[
			"Retrieve the restock scanner from under the checkout counter.",
			"Order the maximum quantity for each highlighted product (0/3).",
			"Return the restock scanner.",
			"Visit the Stock Order Terminal inside the stock room."
		]
	)

	StockOrderManager.tutorial_allow_ordering = true
	StockOrderManager.tutorial_allow_submission = false

	tutorial_restock_scanner.allow_pickup = true

	restock_scanner_marker.activate()

	reorder_task_active = true

	local_player.set_tutorial_input_locked(false)

	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _prepare_reorder_displays() -> bool:
	required_reorder_products.clear()

	# Validate the configured displays.
	for display: Node3D in reorder_product_displays:
		if not is_instance_valid(display):
			continue

		var product: ProductData = display.product_data

		if product == null:
			continue

		if not display.is_unlocked:
			continue

		if display.max_quantity < 10:
			continue

		if product.reorder_cost <= 0.0:
			continue

		required_reorder_products[product.resource_path] = product

	if required_reorder_products.size() != 3:
		push_error(
			"Tutorial: Three unique reorder products are required."
		)
		return false

	# Create missing stock on the selected shelves.
	for display: Node3D in reorder_product_displays:
		var missing_quantity: int = clampi(
			tutorial_missing_stock,
			10,
			display.max_quantity
		)

		display.quantity = mini(
			display.quantity,
			display.max_quantity - missing_quantity
		)

	return true


func _show_restock_scanner_instructions() -> void:
	local_player.set_tutorial_input_locked(true)

	var message: String = (
		"Aim the restock scanner at a product display "
		+ "to see how much stock is missing.\n\n"
		+ "Use the mouse wheel to adjust the requested "
		+ "quantity. The minimum order is 10 units.\n\n"
		+ "Interact to confirm the quantity and "
		+ "add the product to the pending stock order.\n\n"
		+ "For this exercise, order the maximum available "
		+ "quantity for each of the three highlighted products."
	)

	tutorial_popup.show_popup(
		"Using the Restock Scanner",
		message
	)

	await tutorial_popup.accepted

	if not is_instance_valid(local_player):
		return

	for display: Node3D in reorder_product_displays:
		if is_instance_valid(display):
			display.set_tutorial_highlight(true)

	local_player.set_tutorial_input_locked(false)

	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _update_reorder_progress() -> void:
	if not is_instance_valid(local_player):
		return

	if tutorial_popup.is_open:
		return

	var holding_scanner: bool = (
		local_player.network_holding_restock_scanner
	)

	# Objective 1: Retrieve the scanner.
	if not restock_scanner_retrieved:
		if holding_scanner:
			restock_scanner_retrieved = true

			tutorial_hud.complete_objective(0)

			restock_scanner_marker.deactivate()

			_show_restock_scanner_instructions()

		return

	# Count correctly ordered products and update highlights.
	var ordered_products: int = 0

	for display: Node3D in reorder_product_displays:
		if not is_instance_valid(display):
			continue

		var product_path: String = (
			display.product_data.resource_path
		)

		var missing_quantity: int = (
			display.max_quantity - display.quantity
		)

		var pending_quantity: int = (
			StockOrderManager.get_pending_quantity(product_path)
		)

		var ordered: bool = (
			pending_quantity == missing_quantity
			and pending_quantity >= 10
		)

		if ordered:
			ordered_products += 1

		display.set_tutorial_highlight(not ordered)

	# Objective 2: Prepare the pending order.
	var all_ordered: bool = (
		ordered_products == required_reorder_products.size()
	)

	if not all_ordered and restock_products_ordered:
		restock_products_ordered = false

		tutorial_hud.reset_objective(1)

	if not restock_products_ordered:
		tutorial_hud.update_objective(
			1,
			"Order the maximum quantity for each highlighted product (%d/3)." % (
				ordered_products
			)
		)

	if all_ordered and not restock_products_ordered:
		restock_products_ordered = true

		tutorial_hud.complete_objective(1)

		print("TUTORIAL: Pending stock order prepared.")

	# Objective 3: Return the scanner.
	var scanner_returned: bool = (
		all_ordered
		and not holding_scanner
		and tutorial_restock_scanner.is_available
	)

	if scanner_returned and not restock_scanner_returned:
		restock_scanner_returned = true

		tutorial_hud.complete_objective(2)

		stock_order_terminal_marker.activate()

		print("TUTORIAL: Restock scanner returned.")

	elif not scanner_returned and restock_scanner_returned:
		restock_scanner_returned = false

		tutorial_hud.reset_objective(2)

		stock_order_terminal_marker.deactivate()


func _on_stock_order_terminal_reached(
	player: Node3D
) -> void:
	if not reorder_task_active:
		return

	if player != local_player:
		return

	if not restock_products_ordered:
		return

	if not restock_scanner_returned:
		return

	_complete_reorder_task()


func _complete_reorder_task() -> void:
	reorder_task_active = false

	restock_scanner_marker.deactivate()
	stock_order_terminal_marker.deactivate()

	for display: Node3D in reorder_product_displays:
		if is_instance_valid(display):
			display.set_tutorial_highlight(false)

	tutorial_restock_scanner.allow_pickup = false
	StockOrderManager.tutorial_allow_ordering = false

	tutorial_hud.complete_objective(3)

	local_player.set_tutorial_input_locked(true)

	print("TUTORIAL: Stock order preparation complete.")

	await get_tree().create_timer(task_complete_delay).timeout

	await tutorial_hud.hide_task()

	await get_tree().create_timer(next_task_delay).timeout

	local_player.set_tutorial_input_locked(false)

	_set_stage(TutorialStage.INSUFFICIENT_FUNDS)


### INSUFFICIENT FUNDS

func _start_insufficient_funds_task() -> void:
	if not is_instance_valid(local_player):
		return

	local_player.set_tutorial_input_locked(true)

	insufficient_funds_confirmed = false
	stock_order_affordable = false
	revised_scanner_returned = false

	StockOrderManager.set_tutorial_cash(
		_calculate_training_budget()
	)

	StockOrderManager.tutorial_allow_ordering = true
	StockOrderManager.tutorial_allow_submission = false

	var message: String = (
		"The Stock Order Terminal displays your pending "
		+ "stock order, its total cost and the cash "
		+ "currently available to the store.\n\n"
		+ "Purchasing additional inventory requires "
		+ "money earned from customer sales.\n\n"
		+ "For this exercise, you have been provided "
		+ "with a limited training budget.\n\n"
		+ "Review your pending order and attempt to "
		+ "place it using the terminal."
	)

	tutorial_popup.show_popup(
		"Training Exercise 06 — Insufficient Funds",
		message
	)

	await tutorial_popup.accepted

	if not is_instance_valid(local_player):
		return

	tutorial_hud.show_task(
		"Manage the store's budget",
		[
			"Attempt to place the pending stock order."
		]
	)

	insufficient_funds_task_active = true

	local_player.set_tutorial_input_locked(false)

	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _calculate_training_budget() -> float:
	var initial_cost: float = (
		StockOrderManager.get_pending_order_cost()
	)

	var cheapest_order: float = INF

	for product: ProductData in required_reorder_products.values():
		var minimum_cost: float = product.reorder_cost * 10

		cheapest_order = minf(
			cheapest_order,
			minimum_cost
		)

	if cheapest_order == INF:
		return 0.0

	# Provide enough cash for a smaller order,
	# but not enough for the original order.
	var budget: float = (
		cheapest_order
		+ (initial_cost - cheapest_order) * 0.5
	)

	return floorf(budget * 100.0) / 100.0


func _on_tutorial_stock_order_result(
	success: bool,
	_message: String
) -> void:
	if stock_submission_active:
		if success and not StockOrderManager.placed_orders.is_empty():
			_complete_stock_submission_task()

		return

	if not insufficient_funds_task_active:
		return

	if insufficient_funds_confirmed:
		return

	if success:
		return

	if StockOrderManager.pending_orders.is_empty():
		return

	if (
		StockOrderManager.get_pending_order_cost()
		<= StockOrderManager.get_available_cash()
	):
		return

	insufficient_funds_confirmed = true

	tutorial_hud.complete_objective(0)

	local_player.set_tutorial_input_locked(true)

	print("TUTORIAL: Insufficient funds demonstrated.")

	await get_tree().create_timer(task_complete_delay).timeout

	await tutorial_hud.hide_task()

	await get_tree().create_timer(next_task_delay).timeout

	_show_stock_budget_instructions()


func _show_stock_budget_instructions() -> void:
	var message: String = (
		"The store does not currently have enough cash "
		+ "to purchase all the requested stock.\n\n"
		+ "You must balance the need for additional "
		+ "inventory with the money available to the store.\n\n"
		+ "Retrieve the restock scanner and interact "
		+ "with a product already on the pending order "
		+ "to remove it.\n\n"
		+ "You can then add that product again using "
		+ "a smaller quantity, or leave it off the order "
		+ "until more cash becomes available.\n\n"
		+ "Adjust your pending order until its total "
		+ "cost is within the available budget."
	)

	tutorial_popup.show_popup(
		"Managing Stock Purchases",
		message
	)

	await tutorial_popup.accepted

	if not is_instance_valid(local_player):
		return

	tutorial_hud.show_task(
		"Prepare an affordable stock order",
		[
			"Retrieve the restock scanner.",
			"Reduce the order cost to within the available budget.",
			"Return the restock scanner."
		]
	)

	restock_scanner_retrieved = false
	stock_order_affordable = false
	revised_scanner_returned = false

	tutorial_restock_scanner.allow_pickup = true

	restock_scanner_marker.activate()

	local_player.set_tutorial_input_locked(false)

	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _update_insufficient_funds_progress() -> void:
	if not is_instance_valid(local_player):
		return

	if not insufficient_funds_confirmed:
		return

	if tutorial_popup.is_open:
		return

	if local_player.tutorial_input_locked:
		return

	var holding_scanner: bool = (
		local_player.network_holding_restock_scanner
	)

	# Objective 1: Retrieve the scanner.
	if not restock_scanner_retrieved:
		if not holding_scanner:
			return

		restock_scanner_retrieved = true

		tutorial_hud.complete_objective(0)

		restock_scanner_marker.deactivate()

	# Objective 2: Prepare an affordable order.
	var order_cost: float = (
		StockOrderManager.get_pending_order_cost()
	)

	var available_cash: float = (
		StockOrderManager.get_available_cash()
	)

	var affordable: bool = (
		not StockOrderManager.pending_orders.is_empty()
		and order_cost > 0.0
		and order_cost <= available_cash
	)

	if affordable and not stock_order_affordable:
		stock_order_affordable = true

		tutorial_hud.complete_objective(1)

		print(
			"TUTORIAL: Affordable stock order prepared. Cost: ",
			order_cost,
			" | Cash: ",
			available_cash
		)

	elif not affordable and stock_order_affordable:
		stock_order_affordable = false

		tutorial_hud.reset_objective(1)

	# Objective 3: Return the scanner.
	if (
		stock_order_affordable
		and not holding_scanner
		and tutorial_restock_scanner.is_available
		and not revised_scanner_returned
	):
		revised_scanner_returned = true

		_complete_insufficient_funds_task()


func _complete_insufficient_funds_task() -> void:
	insufficient_funds_task_active = false

	tutorial_restock_scanner.allow_pickup = false

	restock_scanner_marker.deactivate()

	tutorial_hud.complete_objective(2)

	local_player.set_tutorial_input_locked(true)

	print("TUTORIAL: Insufficient funds exercise complete.")

	await get_tree().create_timer(task_complete_delay).timeout

	await tutorial_hud.hide_task()

	await get_tree().create_timer(next_task_delay).timeout

	local_player.set_tutorial_input_locked(false)

	_set_stage(TutorialStage.SUBMIT_STOCK_ORDER)


### SUBMIT STOCK ORDER

func _start_submit_stock_order_task() -> void:
	if not is_instance_valid(local_player):
		return

	local_player.set_tutorial_input_locked(true)

	stock_submission_active = false
	tutorial_placed_stock_order.clear()

	stock_cash_before_purchase = (
		StockOrderManager.get_available_cash()
	)

	var message: String = (
		"Your pending stock order is now within "
		+ "the available budget.\n\n"
		+ "Stock orders must be submitted using the "
		+ "Stock Order Terminal before they are purchased.\n\n"
		+ "Orders placed before noon will arrive "
		+ "between 6 PM and 7 PM that evening.\n\n"
		+ "Orders placed from noon onward will arrive "
		+ "between 8 AM and 9 AM the following morning.\n\n"
		+ "Return to the Stock Order Terminal and "
		+ "place your revised stock order."
	)

	tutorial_popup.show_popup(
		"Training Exercise 07 — Submitting Stock Orders",
		message
	)

	await tutorial_popup.accepted

	if not is_instance_valid(local_player):
		return

	tutorial_hud.show_task(
		"Submit the stock order",
		[
			"Place the pending stock order at the terminal."
		]
	)

	StockOrderManager.tutorial_allow_ordering = true
	StockOrderManager.tutorial_allow_submission = true

	stock_submission_active = true

	stock_order_terminal_marker.activate()

	local_player.set_tutorial_input_locked(false)

	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _complete_stock_submission_task() -> void:
	if not stock_submission_active:
		return

	stock_submission_active = false

	StockOrderManager.tutorial_allow_submission = false
	StockOrderManager.tutorial_allow_ordering = false

	stock_order_terminal_marker.deactivate()

	tutorial_placed_stock_order = (
		StockOrderManager.placed_orders.back().duplicate(true)
	)

	tutorial_hud.complete_objective(0)

	local_player.set_tutorial_input_locked(true)

	var purchase_cost: float = float(
		tutorial_placed_stock_order["total_cost"]
	)

	var remaining_cash: float = (
		StockOrderManager.get_available_cash()
	)

	print(
		"TUTORIAL: Stock order successfully placed."
	)

	print(
		"TUTORIAL: Cash before purchase: ",
		stock_cash_before_purchase,
		" | Cost: ",
		purchase_cost,
		" | Remaining cash: ",
		remaining_cash
	)

	await get_tree().create_timer(task_complete_delay).timeout

	await tutorial_hud.hide_task()

	await get_tree().create_timer(next_task_delay).timeout

	var message: String = (
		"Your stock order has been successfully placed.\n\n"
		+ "Purchase cost: $%.2f\n" % purchase_cost
		+ "Remaining store cash: $%.2f\n\n" % remaining_cash
		+ "The Stock Order Terminal now displays your "
		+ "order under Awaiting Delivery, along with "
		+ "its scheduled arrival time.\n\n"
		+ "For training purposes, we will arrange for "
		+ "your delivery to arrive shortly."
	)

	tutorial_popup.show_popup(
		"Training Exercise 07 — Complete",
		message
	)

	await tutorial_popup.accepted

	if not is_instance_valid(local_player):
		return

	local_player.set_tutorial_input_locked(false)

	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

	_set_stage(TutorialStage.RECEIVE_DELIVERY)


### RECEIVE DELIVERY

func _start_receive_delivery_task() -> void:
	if not is_instance_valid(local_player):
		return

	if tutorial_placed_stock_order.is_empty():
		push_error("Tutorial: No placed stock order found.")
		return

	local_player.set_tutorial_input_locked(true)

	delivery_task_active = false
	tutorial_delivery_arrived = false

	delivered_product_quantities = (
		tutorial_placed_stock_order["products"].duplicate(true)
	)

	var message: String = (
		"Purchased stock is delivered to the store's "
		+ "designated delivery area.\n\n"
		+ "Each delivery consists of boxes containing "
		+ "the products and quantities you ordered.\n\n"
		+ "The contents of each box are displayed "
		+ "on its label.\n\n"
		+ "Your training delivery will arrive shortly. "
		+ "Once it arrives, proceed to the delivery area."
	)

	tutorial_popup.show_popup(
		"Training Exercise 08 — Receiving Deliveries",
		message
	)

	await tutorial_popup.accepted

	if not is_instance_valid(local_player):
		return

	tutorial_hud.show_task(
		"Receive the stock delivery",
		[
			"Wait for the stock delivery.",
			"Proceed to the delivery area."
		]
	)

	delivery_task_active = true

	local_player.set_tutorial_input_locked(false)

	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

	await get_tree().create_timer(
		tutorial_delivery_delay
	).timeout

	if not is_instance_valid(local_player):
		return

	_deliver_tutorial_stock()


func _deliver_tutorial_stock() -> void:
	if not delivery_task_active:
		return

	if tutorial_delivery_arrived:
		return

	var order_id: int = int(
		tutorial_placed_stock_order["id"]
	)

	var delivered: bool = (
		StockOrderManager.deliver_tutorial_order(order_id)
	)

	if not delivered:
		push_error("Tutorial: Stock delivery failed.")
		return

	tutorial_delivery_arrived = true

	tutorial_hud.complete_objective(0)

	delivery_arrival_marker.activate()

	print("TUTORIAL: Training delivery arrived.")

	print(
		"TUTORIAL: Delivered products: ",
		delivered_product_quantities
	)


func _on_delivery_area_reached(player: Node3D) -> void:
	if not delivery_task_active:
		return

	if not tutorial_delivery_arrived:
		return

	if player != local_player:
		return

	_complete_delivery_arrival_task()


func _complete_delivery_arrival_task() -> void:
	delivery_task_active = false

	delivery_arrival_marker.deactivate()

	tutorial_hud.complete_objective(1)

	local_player.set_tutorial_input_locked(false)

	print("TUTORIAL: Player reached delivery area.")

	await get_tree().create_timer(task_complete_delay).timeout

	await tutorial_hud.hide_task()

	await get_tree().create_timer(next_task_delay).timeout

	_start_delivery_restock_task()


func _start_delivery_restock_task() -> void:
	if not is_instance_valid(local_player):
		return

	if not _prepare_delivery_restock():
		local_player.set_tutorial_input_locked(false)
		return

	var objectives: Array[String] = []

	for display: Node3D in delivery_restock_displays:
		var product: ProductData = display.product_data
		var product_path: String = product.resource_path

		var required_quantity: int = int(
			delivered_product_quantities[product_path]
		)

		delivery_objective_indices[product_path] = (
			objectives.size()
		)

		objectives.append(
			"Restock %s (0/%d)." % [
				product.display_name,
				required_quantity
			]
		)

		display.set_tutorial_highlight(true)

	tutorial_hud.show_task(
		"Replenish the delivered stock",
		objectives
	)

	delivery_restock_active = true

	local_player.set_tutorial_input_locked(false)

	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

	print("TUTORIAL: Delivery restocking started.")


func _prepare_delivery_restock() -> bool:
	delivery_restock_displays.clear()
	delivery_starting_quantities.clear()
	delivery_objective_indices.clear()
	completed_delivery_products.clear()

	for product_path: String in delivered_product_quantities:
		var matching_display: Node3D = null

		for display: Node3D in reorder_product_displays:
			if not is_instance_valid(display):
				continue

			if display.product_data == null:
				continue

			if display.product_data.resource_path != product_path:
				continue

			matching_display = display
			break

		if matching_display == null:
			push_error(
				"Tutorial: No matching delivery display for "
				+ product_path
			)

			return false

		delivery_restock_displays.append(matching_display)

		delivery_starting_quantities[product_path] = (
			matching_display.quantity
		)

	return not delivery_restock_displays.is_empty()


func _update_delivery_restock_progress() -> void:
	if not is_instance_valid(local_player):
		return

	for display: Node3D in delivery_restock_displays:
		if not is_instance_valid(display):
			continue

		var product: ProductData = display.product_data
		var product_path: String = product.resource_path

		if completed_delivery_products.has(product_path):
			continue

		var starting_quantity: int = int(
			delivery_starting_quantities[product_path]
		)

		var required_quantity: int = int(
			delivered_product_quantities[product_path]
		)

		var replenished_quantity: int = clampi(
			display.quantity - starting_quantity,
			0,
			required_quantity
		)

		var objective_index: int = int(
			delivery_objective_indices[product_path]
		)

		tutorial_hud.update_objective(
			objective_index,
			"Restock %s (%d/%d)." % [
				product.display_name,
				replenished_quantity,
				required_quantity
			]
		)

		if replenished_quantity < required_quantity:
			continue

		completed_delivery_products.append(product_path)

		display.set_tutorial_highlight(false)

		tutorial_hud.complete_objective(objective_index)

		print(
			"TUTORIAL: Delivered stock replenished: ",
			product.display_name,
			" | Quantity: ",
			replenished_quantity
		)

	if (
		completed_delivery_products.size()
		== delivered_product_quantities.size()
	):
		_complete_delivery_restock_task()


func _complete_delivery_restock_task() -> void:
	delivery_restock_active = false

	for display: Node3D in delivery_restock_displays:
		if is_instance_valid(display):
			display.set_tutorial_highlight(false)

	print("TUTORIAL: Delivery restocking complete.")

	print("TUTORIAL: Training Exercise 08 complete.")

	await get_tree().create_timer(
		task_complete_delay
	).timeout

	await tutorial_hud.hide_task()

	await get_tree().create_timer(
		next_task_delay
	).timeout

	_set_stage(TutorialStage.FINAL_TEST)


### FINAL TEST

func _start_final_test_task() -> void:
	if not is_instance_valid(local_player):
		return

	if not _prepare_final_test_inventory():
		return

	final_customers_spawned = 0
	final_customers_served = 0
	final_orders_completed = 0

	final_test_shoppers.clear()

	final_test_order = null
	final_third_customer = null
	final_second_order_requested = false

	tutorial_shopper_spawner.allow_multiple_shoppers = true

	tutorial_checkout.checkout_exit_locked = false

	StockOrderManager.tutorial_allow_ordering = false
	StockOrderManager.tutorial_allow_submission = false

	tutorial_restock_scanner.allow_pickup = false

	tutorial_order_accept_area.allow_orders = false
	tutorial_order_scan_area.allow_scanning = false
	tutorial_order_finish_area.allow_finish_checkout = false

	_clear_checkout_guidance()

	tutorial_hud.show_task(
		"Final Store Operations Test",
		[
			"Serve customers (0/5).",
			"Complete online orders (0/2)."
		]
	)

	final_test_active = true

	local_player.set_tutorial_input_locked(false)

	print("TUTORIAL: Final store operations test started.")

	await get_tree().create_timer(
		final_test_customer_delay
	).timeout

	if not final_test_active:
		return

	_spawn_final_test_customer()


func _prepare_final_test_inventory() -> bool:
	final_shopping_lists.clear()

	var required_quantities: Dictionary = {}
	var available_displays: Dictionary = {}

	# Find all unlocked product displays in Area 51.
	for node: Node in get_tree().get_nodes_in_group(
		"product_displays"
	):
		if not get_parent().is_ancestor_of(node):
			continue

		if not node.is_unlocked:
			continue

		var product: ProductData = node.product_data

		if product == null:
			continue

		var product_path: String = product.resource_path

		if not available_displays.has(product_path):
			available_displays[product_path] = []

		available_displays[product_path].append(node)

	# Prepare five customer shopping lists.
	for customer_index: int in range(5):
		var shopping_list: Array[Node3D] = []
		var candidates: Array[Node3D] = []

		for display: Node3D in customer_product_displays:
			if not is_instance_valid(display):
				continue

			if display.product_data == null:
				continue

			if not display.is_unlocked:
				continue

			candidates.append(display)

		if candidates.is_empty():
			push_error(
				"Tutorial: No final test shopping displays."
			)
			return false

		candidates.shuffle()

		var maximum: int = clampi(
			final_test_shopping_max,
			1,
			candidates.size()
		)

		var minimum: int = clampi(
			final_test_shopping_min,
			1,
			maximum
		)

		var product_count: int = randi_range(
			minimum,
			maximum
		)

		for index: int in range(product_count):
			var display: Node3D = candidates[index]

			shopping_list.append(display)

			var product_path: String = (
				display.product_data.resource_path
			)

			required_quantities[product_path] = (
				int(required_quantities.get(product_path, 0))
				+ 1
			)

		final_shopping_lists.append(shopping_list)

	# Include both online orders in the stock requirements.
	for order_items: Array in [
		final_test_order_one_items,
		final_test_order_two_items
	]:
		if order_items.is_empty():
			push_error(
				"Tutorial: Final test order is empty."
			)
			return false

		for item: OrderItem in order_items:
			if item == null:
				return false

			if item.product == null or item.quantity <= 0:
				return false

			var product_path: String = (
				item.product.resource_path
			)

			required_quantities[product_path] = (
				int(required_quantities.get(product_path, 0))
				+ item.quantity
			)

	# Verify that the shelves have sufficient capacity.
	for product_path: String in required_quantities:
		if not available_displays.has(product_path):
			push_error(
				"Tutorial: Missing final test product: "
				+ product_path
			)
			return false

		var available_capacity: int = 0

		for display: Node3D in available_displays[product_path]:
			available_capacity += display.max_quantity

		if available_capacity < int(required_quantities[product_path]):
			push_error(
				"Tutorial: Insufficient shelf capacity for "
				+ product_path
			)
			return false

	# Fully replenish the store before the final test.
	for displays: Array in available_displays.values():
		for display: Node3D in displays:
			display.quantity = display.max_quantity

			display.set_tutorial_highlight(false)

	print(
		"TUTORIAL: Final test inventory prepared."
	)

	print(
		"TUTORIAL: Required stock: ",
		required_quantities
	)

	return true


func _on_final_customer_at_checkout(
	customer: ShopperAI
) -> void:
	if not final_test_active:
		return

	if customer != final_third_customer:
		return

	if final_second_order_requested:
		return

	print(
		"TUTORIAL: Third customer reached checkout."
	)

	if _generate_final_test_order(2):
		final_second_order_requested = true


func _spawn_final_test_customer() -> bool:
	if not final_test_active:
		return false

	if final_customers_spawned >= 5:
		return false

	var customer_number: int = final_customers_spawned + 1

	var shopping_list: Array[Node3D] = []
	shopping_list.assign(
		final_shopping_lists[final_customers_spawned]
	)

	var shopper: ShopperAI = (
		tutorial_shopper_spawner.spawn_tutorial_shopper(
			shopping_list
		)
	)

	if shopper == null:
		push_error(
			"Tutorial: Failed to spawn customer %d."
			% customer_number
		)

		return false

	final_customers_spawned += 1

	final_test_shoppers.append(shopper)

	shopper.finished_shopping.connect(
		_on_final_customer_finished.bind(
			shopper,
			customer_number
		),
		CONNECT_ONE_SHOT
	)

	if customer_number == 3:
		final_third_customer = shopper

	print(
		"TUTORIAL: Final test customer ",
		customer_number,
		"/5 spawned."
	)

	return true


func _on_final_customer_finished(
	shopper: ShopperAI,
	customer_number: int
) -> void:
	if not final_test_active:
		return

	if not final_test_shoppers.has(shopper):
		return

	final_test_shoppers.erase(shopper)

	final_customers_served += 1

	tutorial_hud.update_objective(
		0,
		"Serve customers (%d/5)." % (
			final_customers_served
		)
	)

	print(
		"TUTORIAL: Customer ",
		customer_number,
		" finished. Total served: ",
		final_customers_served,
		"/5"
	)

	if final_customers_served >= 5:
		tutorial_hud.complete_objective(0)

	# Customer 1 has left. Spawn customer 2.
	if customer_number == 1:
		await get_tree().create_timer(
			final_test_customer_delay
		).timeout

		if not final_test_active:
			return

		_spawn_final_test_customer()

	# Customer 2 has left. Generate online order 1.
	elif customer_number == 2:
		await get_tree().create_timer(
			final_test_order_delay
		).timeout

		if not final_test_active:
			return

		_generate_final_test_order(1)

	_check_final_test_completion()


func _generate_final_test_order(
	order_number: int
) -> bool:
	if not final_test_active:
		return false

	if final_test_order != null:
		return false

	var order_items: Array[OrderItem] = []

	match order_number:
		1:
			order_items.assign(
				final_test_order_one_items
			)

		2:
			order_items.assign(
				final_test_order_two_items
			)

		_:
			return false

	final_test_order = (
		OrderManager.create_tutorial_order(order_items)
	)

	if final_test_order == null:
		push_error(
			"Tutorial: Failed to generate final order %d."
			% order_number
		)

		return false

	tutorial_order_accept_area.allow_orders = true
	tutorial_order_scan_area.allow_scanning = true
	tutorial_order_finish_area.allow_finish_checkout = true

	print(
		"TUTORIAL: Final test online order ",
		order_number,
		"/2 generated."
	)

	return true


func _update_final_test_order_progress() -> void:
	if not final_test_active:
		return

	if final_test_order == null:
		return

	if (
		final_test_order.state
		!= OrderData.OrderState.COMPLETED
	):
		return

	print(
		"TUTORIAL: Final test order completed. ID: ",
		final_test_order.order_id,
		" | Incorrect items: ",
		final_test_order.incorrect_item_count
	)

	final_test_order = null

	final_orders_completed += 1

	tutorial_order_accept_area.allow_orders = false
	tutorial_order_scan_area.allow_scanning = false
	tutorial_order_finish_area.allow_finish_checkout = false

	tutorial_hud.update_objective(
		1,
		"Complete online orders (%d/2)." % (
			final_orders_completed
		)
	)

	# First online order completed.
	if final_orders_completed == 1:
		await get_tree().create_timer(
			final_test_customer_delay
		).timeout

		if not final_test_active:
			return

		_spawn_final_test_customer()

	# Second online order completed.
	elif final_orders_completed == 2:
		tutorial_hud.complete_objective(1)

		_start_final_customer_rush()

	_check_final_test_completion()


func _start_final_customer_rush() -> void:
	if not final_test_active:
		return

	print("TUTORIAL: Final customer rush started.")

	# Spawn customer 4 immediately.
	if not _spawn_final_test_customer():
		return

	await get_tree().create_timer(
		final_test_customer_delay
	).timeout

	if not final_test_active:
		return

	# Spawn customer 5.
	_spawn_final_test_customer()


func _check_final_test_completion() -> void:
	if not final_test_active:
		return

	if final_customers_served < 5:
		return

	if final_orders_completed < 2:
		return

	_complete_final_test()


func _complete_final_test() -> void:
	final_test_active = false

	tutorial_shopper_spawner.allow_multiple_shoppers = false

	tutorial_order_accept_area.allow_orders = false
	tutorial_order_scan_area.allow_scanning = false
	tutorial_order_finish_area.allow_finish_checkout = false

	tutorial_hud.complete_objective(0)
	tutorial_hud.complete_objective(1)

	print("TUTORIAL: Final store operations test complete.")

	print(
		"TUTORIAL: Customers served: ",
		final_customers_served,
		"/5 | Online orders completed: ",
		final_orders_completed,
		"/2"
	)

	await get_tree().create_timer(
		task_complete_delay
	).timeout

	await tutorial_hud.hide_task()

	await get_tree().create_timer(
		next_task_delay
	).timeout

	_set_stage(TutorialStage.PUNCH_OUT)


### PUNCH OUT

func _start_punch_out_task() -> void:
	if not is_instance_valid(local_player):
		return

	local_player.set_tutorial_input_locked(true)

	var message: String = (
		"At the end of each shift, you must punch out "
		+ "using the store's punch clock.\n\n"
		+ "Before you can punch out, the store must "
		+ "be closed (after 10 PM), all customers must "
		+ "have left the store, and all active online "
		+ "orders must be completed.\n\n"
		+ "In multiplayer, all employees must punch "
		+ "out before the shift can end.\n\n"
		+ "The next day begins at 7:30am before the 8:00am opening " 
		+ "and your game is automatically saved.\n\n"
		+ "Your training shift is now complete. "
		+ "Proceed to the punch clock and punch out."
	)

	tutorial_popup.show_popup(
		"Training Exercise 10 — Punching Out",
		message
	)

	await tutorial_popup.accepted

	if not is_instance_valid(local_player):
		return

	punch_out_task_active = true

	tutorial_punch_clock.tutorial_allow_punch_out = true

	tutorial_hud.show_task(
		"End your training shift",
		[
			"Punch out at the punch clock."
		]
	)

	punch_clock_marker.activate()

	local_player.set_tutorial_input_locked(false)

	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

	print("TUTORIAL: Punch-out exercise started.")


func _on_tutorial_punched_out() -> void:
	if not punch_out_task_active:
		return

	punch_out_task_active = false

	punch_clock_marker.deactivate()

	tutorial_hud.complete_objective(0)

	print("TUTORIAL: Punch-out exercise complete.")

	await get_tree().create_timer(
		task_complete_delay
	).timeout

	await tutorial_hud.hide_task()

	await get_tree().create_timer(
		next_task_delay
	).timeout

	_set_stage(TutorialStage.EXIT_STORE)


### EXIT STORE

func _start_exit_store_task() -> void:
	if not is_instance_valid(local_player):
		return

	local_player.set_tutorial_input_locked(true)

	var message: String = (
		"Congratulations, subject!\n\n"
		+ "You have successfully completed your "
		+ "training here at Area 51 and demonstrated "
		+ "your ability to operate within a human "
		+ "retail environment.\n\n"
		+ "You are now cleared to leave the training "
		+ "facility through the main door.\n\n"
		+ "Follow the signs through the facility "
		+ "to the exit.\n\n"
		+ "Transport to your first Earth assignment "
		+ "is awaiting you on the surface.\n\n"
		+ "Good luck, subject. We will be in touch..."
	)

	tutorial_popup.show_popup(
		"Training Complete",
		message
	)

	await tutorial_popup.accepted

	if not is_instance_valid(local_player):
		return

	tutorial_hud.show_task(
		"Depart Area 51",
		[
			"Follow the signs to the exit."
		]
	)

	exit_sequence_active = true
	exit_sequence_index = 0

	exit_door_1.set_locked(false)

	# Lower the forcefield barrier here when implemented.

	local_player.set_tutorial_input_locked(false)

	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

	door_1_marker.activate()

	print("TUTORIAL: Training complete. Exit authorized.")


func _setup_exit_sequence() -> void:
	exit_sequence_markers = [
		door_1_marker,
		hallway_marker_1,
		hallway_marker_2,
		hallway_marker_3,
		hallway_marker_4,
		exit_marker
	]

	for index: int in range(exit_sequence_markers.size()):
		var marker: TutorialMarker = (
			exit_sequence_markers[index]
		)

		marker.deactivate()

		marker.player_entered.connect(
			_on_exit_marker_reached.bind(index)
		)


func _on_exit_marker_reached(
	player: Node3D,
	marker_index: int
) -> void:
	if not exit_sequence_active:
		return

	if player != local_player:
		return

	if marker_index != exit_sequence_index:
		return

	match marker_index:
		0:
			# Door1Marker reached.
			exit_door_5.set_locked(false)

		1:
			# HallwayMarker1 reached.
			pass

		2:
			# HallwayMarker2 reached.
			pass

		3:
			# HallwayMarker3 reached.
			exit_door_6.set_locked(false)

		4:
			# HallwayMarker4 reached.
			exit_door_7.set_locked(false)

		5:
			# ExitMarker reached.
			_complete_exit_sequence()
			return

	exit_sequence_index += 1

	print(
		"TUTORIAL: Exit marker reached: ",
		marker_index + 1,
		"/",
		exit_sequence_markers.size()
	)

	exit_sequence_markers[exit_sequence_index].activate()


func _complete_exit_sequence() -> void:
	if not exit_sequence_active:
		return

	exit_sequence_active = false

	tutorial_hud.complete_objective(0)

	print("TUTORIAL: Exit reached.")

	print("TUTORIAL: Area 51 training completed.")

	_set_stage(TutorialStage.COMPLETED)

	await get_tree().create_timer(
		task_complete_delay
	).timeout

	await tutorial_hud.hide_task()
