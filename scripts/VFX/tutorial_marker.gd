extends Node3D
class_name TutorialMarker


signal player_entered(player: Node3D)

@export var deactivate_on_player_enter: bool = true

@onready var detection_area: Area3D = $DetectionArea
@onready var animation_player: AnimationPlayer = $AnimationPlayer


var is_active: bool = false


func _ready() -> void:
	detection_area.body_entered.connect(_on_body_entered)
	hide()


# --------------------------------------------------
# ACTIVATION
# --------------------------------------------------

func activate() -> void:
	if is_active:
		return

	is_active = true

	show()
	animation_player.play("marker_activate")

	for body: Node3D in detection_area.get_overlapping_bodies():
		_on_body_entered(body)

		if not is_active:
			break


func deactivate() -> void:
	if not is_active:
		return

	is_active = false

	animation_player.play_backwards("marker_activate")

	await animation_player.animation_finished

	if not is_active:
		hide()


# --------------------------------------------------
# PLAYER DETECTION
# --------------------------------------------------

func _on_body_entered(body: Node3D) -> void:
	if not is_active:
		return

	if not body.is_in_group("player"):
		return

	if not body.is_multiplayer_authority():
		return

	if not deactivate_on_player_enter:
		return

	deactivate()

	player_entered.emit(body)
