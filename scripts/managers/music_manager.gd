
# MusicManager.gd
extends Node

@onready var player: AudioStreamPlayer = $AudioStreamPlayer


# ==================================================
# MAIN MENU MUSIC
# ==================================================

const MENU_INTRO: AudioStream = preload("res://assets/music/xfiles.wav")
const MENU_LOOP: AudioStream = preload("res://assets/music/xfiles.wav")


# ==================================================
# MINIGAME MUSIC
# ==================================================

const MINIGAME_MUSIC: Dictionary = {
	"orange_survival": {
		"intro": preload("res://assets/music/xenoINTRO.wav"),
		"loop": preload("res://assets/music/xenoLOOP.wav")
	},
	"conveyor_showdown": {
		"intro": preload("res://assets/music/xenoINTRO.wav"),
		"loop": preload("res://assets/music/xenoLOOP.wav")
	},
	"basketcart": {
		"intro": preload("res://assets/music/xenoINTRO.wav"),
		"loop": preload("res://assets/music/xenoLOOP.wav")
	}
}


var intro: AudioStream = MENU_INTRO
var loop: AudioStream = MENU_LOOP

# True while the current INTRO is playing and waiting to hand off to LOOP.
var waiting_for_loop: bool = false


func _ready() -> void:
	player.finished.connect(_on_music_finished)
	player.stream = MENU_INTRO


# ==================================================
# MAIN MENU MUSIC FUNCTIONS
# ==================================================

func play_music(track: AudioStream) -> void:
	if player.stream == track and player.playing:
		return

	intro = MENU_INTRO
	loop = MENU_LOOP
	waiting_for_loop = (track == MENU_INTRO)

	player.stream = track
	player.play()


func stop_music() -> void:
	waiting_for_loop = false
	player.stop()


# ==================================================
# MINIGAME MUSIC FUNCTIONS
# ==================================================

func play_level_music(minigame_id: String) -> void:
	if not MINIGAME_MUSIC.has(minigame_id):
		push_warning("No music configured for minigame: " + minigame_id)
		return

	var tracks: Dictionary = MINIGAME_MUSIC[minigame_id]

	intro = tracks["intro"]
	loop = tracks["loop"]

	# Configure the LOOP track to repeat indefinitely.
	if loop is AudioStreamWAV:
		(loop as AudioStreamWAV).loop_mode = AudioStreamWAV.LOOP_FORWARD

	waiting_for_loop = true

	player.stop()
	player.stream = intro
	player.play()


func stop_level_music() -> void:
	waiting_for_loop = false
	player.stop()


# ==================================================
# INTRO -> LOOP TRANSITION
# ==================================================

func _on_music_finished() -> void:
	if not waiting_for_loop:
		return

	waiting_for_loop = false

	player.stream = loop
	player.play()
