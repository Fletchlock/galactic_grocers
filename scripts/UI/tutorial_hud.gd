extends CanvasLayer
class_name TutorialHUD


@onready var task_panel: PanelContainer = $Control/TaskPanel
@onready var animation_player: AnimationPlayer = $AnimationPlayer

@onready var task_title: Label = $Control/TaskPanel/MarginContainer/VBoxContainer/TaskTitle
@onready var objective_list: VBoxContainer = $Control/TaskPanel/MarginContainer/VBoxContainer/ObjectiveList


var objective_labels: Array[Label] = []
var task_visible: bool = false


func _ready() -> void:
	task_panel.hide()


# --------------------------------------------------
# SHOW / HIDE TASK
# --------------------------------------------------

func show_task(title: String, objectives: Array[String]) -> void:
	_clear_objectives()

	task_title.text = title

	for objective: String in objectives:
		var objective_label: Label = Label.new()

		objective_label.text = "○  " + objective
		objective_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		objective_label.mouse_filter = Control.MOUSE_FILTER_IGNORE

		objective_list.add_child(objective_label)
		objective_labels.append(objective_label)

	task_visible = true

	task_panel.show()
	animation_player.play("task_notification_in")


func hide_task() -> void:
	if not task_visible:
		return

	task_visible = false

	animation_player.play_backwards("task_notification_in")

	await animation_player.animation_finished

	if not task_visible:
		task_panel.hide()


# --------------------------------------------------
# OBJECTIVES
# --------------------------------------------------

func complete_objective(index: int) -> void:
	if index < 0 or index >= objective_labels.size():
		return

	var objective_label: Label = objective_labels[index]

	if objective_label.text.begins_with("✓"):
		return

	objective_label.text = objective_label.text.replace("○", "✓")
	objective_label.modulate = Color(0.4, 1.0, 0.5)


func reset_objective(index: int) -> void:
	if index < 0 or index >= objective_labels.size():
		return

	var objective_label: Label = objective_labels[index]

	if not objective_label.text.begins_with("✓"):
		return

	objective_label.text = objective_label.text.replace("✓", "○")
	objective_label.modulate = Color.WHITE


func _clear_objectives() -> void:
	for child: Node in objective_list.get_children():
		objective_list.remove_child(child)
		child.queue_free()

	objective_labels.clear()


func update_objective(index: int, objective: String) -> void:
	if index < 0 or index >= objective_labels.size():
		return

	var objective_label: Label = objective_labels[index]

	if objective_label.text.begins_with("✓"):
		return

	objective_label.text = "○  " + objective
