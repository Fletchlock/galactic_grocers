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

@export_group("Timing")
@export var task_complete_delay: float = 1.0
@export var next_task_delay: float = 1.0


var current_stage: TutorialStage = TutorialStage.INTRO


func _ready() -> void:
	tutorial_marker.player_entered.connect(_on_marker_entered)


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


# --------------------------------------------------
# REACH TRAINING AREA
# --------------------------------------------------

func _start_training_area_task() -> void:
	tutorial_hud.show_task(
		"Report to the training area",
		["Move to the illuminated area."]
	)

	tutorial_marker.activate()


func _on_marker_entered(_player: Node3D) -> void:
	if current_stage != TutorialStage.REACH_TRAINING_AREA:
		return

	tutorial_hud.complete_objective(0)

	await get_tree().create_timer(task_complete_delay).timeout

	await tutorial_hud.hide_task()

	await get_tree().create_timer(next_task_delay).timeout

	_set_stage(TutorialStage.STOCK_SHELVES)


# --------------------------------------------------
# STOCK SHELVES
# --------------------------------------------------

func _start_stock_shelves_task() -> void:
	print("TUTORIAL: Stock shelves stage started.")
