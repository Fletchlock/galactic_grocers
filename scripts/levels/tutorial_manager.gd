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
@export var required_product_displays: Array[Node3D] = []

@export_group("Timing")
@export var task_complete_delay: float = 1.0
@export var next_task_delay: float = 1.0


var current_stage: TutorialStage = TutorialStage.INTRO
var local_player: Node3D

var stocking_task_active: bool = false
var completed_stock_displays: Array[Node3D] = []


func _ready() -> void:
	tutorial_marker.player_entered.connect(_on_marker_entered)


func _process(_delta: float) -> void:
	if stocking_task_active:
		_update_stocking_progress()


# --------------------------------------------------
# STAGE MANAGEMENT
# --------------------------------------------------

func start_tutorial() -> void:
	if current_stage != TutorialStage.INTRO:
		return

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


# --------------------------------------------------
# REACH TRAINING AREA
# --------------------------------------------------

func _start_training_area_task() -> void:
	tutorial_hud.show_task(
		"Report to the training area",
		["Move to the illuminated area."]
	)

	tutorial_marker.activate()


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

	var objectives: Array[String] = []

	completed_stock_displays.clear()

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

	stock_room_door.set_locked(false)

	tutorial_hud.show_task(
		"Stock the shelves",
		objectives
	)

	stocking_task_active = true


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
	print("TUTORIAL: Checkout introduction started.")
