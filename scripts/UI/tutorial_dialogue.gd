extends Control
class_name TutorialDialogue

signal dialogue_finished

@export_group("Voice Settings")
@export_range(0.5, 3.0, 0.05) var base_pitch: float = 1.0
@export_range(0.01, 0.15, 0.005) var typing_speed: float = 0.025
@export_range(1, 10) var speak_every_n_chars: int = 3

@onready var label: RichTextLabel = $Panel/MarginContainer/DialogLabel
@onready var timer: Timer = $LetterTimer
@onready var continue_label: Label = $Panel/MarginContainer/ContinueLabel
@onready var title_label: Label = $Panel/TitleLabel

var _voice_controller: TutorialVoiceController
var _dialogue_lines: Array[String] = []
var _current_line: int = 0
var _is_typing: bool = false
var _active: bool = false


func _ready() -> void:
	timer.timeout.connect(_on_letter_timer_timeout)
	hide()


func start_dialogue(
	lines: Array[String],
	voice_controller: TutorialVoiceController,
	title: String = ""
) -> void:
	if lines.is_empty():
		return

	title_label.text = title
	title_label.visible = not title.is_empty()

	_dialogue_lines = lines
	_voice_controller = voice_controller
	_current_line = 0
	_active = true

	show()
	_start_line()


func _start_line() -> void:
	label.text = _dialogue_lines[_current_line]
	label.visible_characters = 0
	continue_label.text = "Click to skip"
	_is_typing = true
	timer.start(typing_speed)


func _unhandled_input(event: InputEvent) -> void:
	if not _active:
		return

	var advance_pressed: bool = (
		event.is_action_pressed("ui_accept")
		or (
			event is InputEventMouseButton
			and event.pressed
			and event.button_index == MOUSE_BUTTON_LEFT
		)
	)

	if not advance_pressed:
		return

	get_viewport().set_input_as_handled()

	if _is_typing:
		timer.stop()
		label.visible_characters = -1
		_is_typing = false
		_voice_controller.stop_animalese()
		continue_label.text = "Click to continue"
		return

	_voice_controller.stop_animalese()
	_current_line += 1

	if _current_line >= _dialogue_lines.size():
		_active = false
		hide()
		dialogue_finished.emit()
		return

	_start_line()


func _on_letter_timer_timeout() -> void:
	var parsed_text: String = label.get_parsed_text()

	if label.visible_characters >= parsed_text.length():
		timer.stop()
		_is_typing = false
		continue_label.text = "Click to continue"
		return

	var current_char: String = parsed_text[label.visible_characters]

	label.visible_characters += 1

	# Pause naturally on punctuation.
	if current_char in [".", ",", "!", "?", ";", ":"]:
		timer.start(typing_speed * 4.5)
		return
	else:
		timer.start(typing_speed)

	# Play voice blip every Nth character.
	if current_char != " " and label.visible_characters % speak_every_n_chars == 0:
		var pitch: float = base_pitch

		if parsed_text.ends_with("?"):
			pitch += (
				float(label.visible_characters)
				/ parsed_text.length()
			) * 0.15

		_voice_controller.play_animalese_blip(pitch)
