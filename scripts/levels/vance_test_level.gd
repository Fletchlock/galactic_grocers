extends Node3D


func _ready() -> void:
	GameManager.set_game_state(GameManager.GameState.PLAYING)
