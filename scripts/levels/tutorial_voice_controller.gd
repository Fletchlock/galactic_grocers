extends Node
class_name TutorialVoiceController

signal voice_finished

@export var speakers: Array[AudioStreamPlayer3D] = []
@export var voice_tracks: Dictionary[StringName, AudioStream] = {}

@export_group("Animalese")
@export var animalese_stream: AudioStreamRandomizer = preload(
	"res://assets/sounds/tutorial/animalese.tres"
)
@export var animalese_polyphony: int = 3

var _animalese_active: bool = false


func _ready() -> void:
	if not speakers.is_empty():
		speakers[0].finished.connect(_on_voice_finished)


func play_voice(voice_id: StringName) -> void:
	if not voice_tracks.has(voice_id):
		push_warning("Voice track not found: " + str(voice_id))
		return

	stop_animalese()

	var stream: AudioStream = voice_tracks[voice_id]

	for speaker: AudioStreamPlayer3D in speakers:
		speaker.stop()
		speaker.stream = stream
		speaker.play()


func stop_voice() -> void:
	stop_animalese()

	for speaker: AudioStreamPlayer3D in speakers:
		speaker.stop()


func is_speaking() -> bool:
	for speaker: AudioStreamPlayer3D in speakers:
		if speaker.playing:
			return true

	return false


func _on_voice_finished() -> void:
	if not _animalese_active:
		voice_finished.emit()


# ============================================================
# ANIMALESE
# ============================================================

func play_animalese_blip(base_pitch: float) -> void:
	if animalese_stream == null:
		return

	if not _animalese_active:
		_animalese_active = true

		for speaker: AudioStreamPlayer3D in speakers:
			speaker.stop()
			speaker.stream = animalese_stream
			speaker.max_polyphony = animalese_polyphony

	for speaker: AudioStreamPlayer3D in speakers:
		speaker.pitch_scale = base_pitch
		speaker.play()


func stop_animalese() -> void:
	if not _animalese_active:
		return

	for speaker: AudioStreamPlayer3D in speakers:
		speaker.stop()
		speaker.pitch_scale = 1.0
		speaker.max_polyphony = 1

	_animalese_active = false
