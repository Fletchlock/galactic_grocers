extends Node
class_name TutorialVoiceController

signal voice_finished

@export var speakers: Array[AudioStreamPlayer3D] = []
@export var voice_tracks: Dictionary[StringName, AudioStream] = {}


func _ready() -> void:
	if not speakers.is_empty():
		speakers[0].finished.connect(_on_voice_finished)


func play_voice(voice_id: StringName) -> void:
	if not voice_tracks.has(voice_id):
		push_warning("Voice track not found: " + str(voice_id))
		return

	var stream: AudioStream = voice_tracks[voice_id]

	for speaker in speakers:
		speaker.stop()
		speaker.stream = stream
		speaker.play()


func stop_voice() -> void:
	for speaker in speakers:
		speaker.stop()


func is_speaking() -> bool:
	for speaker in speakers:
		if speaker.playing:
			return true

	return false


func _on_voice_finished() -> void:
	voice_finished.emit()
