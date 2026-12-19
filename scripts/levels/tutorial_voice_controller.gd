extends Node
class_name TutorialVoiceController

signal voice_finished

@export_group("Animalese")
@export var animalese_syllables: Array[AudioStream] = [
	preload("res://assets/sounds/tutorial/ba.ogg"),
	preload("res://assets/sounds/tutorial/be.ogg"),
	preload("res://assets/sounds/tutorial/bi.ogg"),
	preload("res://assets/sounds/tutorial/bo.ogg"),
	preload("res://assets/sounds/tutorial/bu.ogg")
]

var _animalese_active: bool = false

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


func play_animalese_blip(base_pitch: float) -> void:
	if animalese_syllables.is_empty():
		return

	_animalese_active = true

	var syllable: AudioStream = animalese_syllables.pick_random()
	var pitch: float = base_pitch * randf_range(0.93, 1.07)

	for speaker: AudioStreamPlayer3D in speakers:
		speaker.stream = syllable
		speaker.pitch_scale = pitch
		speaker.play()


func stop_animalese() -> void:
	if not _animalese_active:
		return

	for speaker: AudioStreamPlayer3D in speakers:
		speaker.stop()
		speaker.pitch_scale = 1.0

	_animalese_active = false


func stop_voice() -> void:
	for speaker in speakers:
		speaker.stop()


func is_speaking() -> bool:
	for speaker in speakers:
		if speaker.playing:
			return true

	return false


func _on_voice_finished() -> void:
	if not _animalese_active:
		voice_finished.emit()
