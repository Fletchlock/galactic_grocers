extends CharacterBody3D

class_name ScientistAI

@onready var scientist_mesh: MeshInstance3D = $Armature/Skeleton3D/ScientistMesh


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


func _ready() -> void:
	blink_timer = randf_range(blink_min_time, blink_max_time)
	

func _process(delta: float) -> void:
	blink(delta)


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

		scientist_mesh.set_blend_shape_value(0, blink_amount)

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
