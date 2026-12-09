extends Node3D


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	GameManager.set_game_state(GameManager.GameState.PLAYING)


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	pass
