class_name ShopperThoughtBubble
extends Sprite3D


var _animation: Tween
@onready var _rest_position: Vector3 = position


func _ready() -> void:
	# Keep the bubble 55 cm wide regardless of the imported texture resolution.
	pixel_size = 0.55 * hframes / texture.get_width()


func show_reaction(reaction: ShopperExperience.Reaction) -> void:
	_play_reaction.rpc(reaction)


@rpc("authority", "call_local", "unreliable_ordered")
func _play_reaction(reaction: int) -> void:
	if _animation != null and _animation.is_valid():
		_animation.kill()

	frame = reaction
	position = _rest_position
	modulate.a = 1.0
	scale = Vector3.ONE * 0.01
	show()

	_animation = create_tween()
	_animation.tween_property(self, "scale", Vector3.ONE * 1.15, 0.15)
	_animation.tween_property(self, "scale", Vector3.ONE, 0.10)
	_animation.tween_interval(2.5)
	_animation.tween_property(self, "position:y", _rest_position.y + 0.12, 0.30)
	_animation.parallel().tween_property(self, "modulate:a", 0.0, 0.30)
	_animation.tween_callback(hide)
