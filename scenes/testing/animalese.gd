extends Control


@onready var label: RichTextLabel = $Panel/DialogLabel
@onready var voice_player: AudioStreamPlayer2D = $VoiceStreamPlayer
@onready var timer: Timer = $LetterTimer

## Paste your tutorial lines into this array in the Inspector!
@export_multiline var dialogue_lines: Array[String] = [
	"Hold it right there! Do [b]not[/b] touch that containment valve.",
	"Welcome to Sub-Level 4. Keep your clearance badge visible at all times.",
	"Ready to calibrate the plasma scanner? Press [color=yellow]SPACE[/color] to begin."
]

@export_group("Voice Settings")
@export_range(0.5, 2.0, 0.05) var base_pitch: float = 1.1
@export_range(0.01, 0.15, 0.005) var typing_speed: float = 0.04
@export var speak_every_n_chars: int = 2

var current_line_index: int = 0
var is_typing: bool = false
var char_counter: int = 0

func _ready() -> void:
	timer.timeout.connect(_on_letter_timer_timeout)
	if dialogue_lines.size() > 0:
		start_line(0)

func _unhandled_input(event: InputEvent) -> void:
	var advance_pressed : bool = event.is_action_pressed("ui_accept") or (
		event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT
	)
	
	if not advance_pressed:
		return

	if is_typing:
		# Fast-forward: reveal the rest of the line immediately
		timer.stop()
		label.visible_characters = label.get_parsed_text().length()
		is_typing = false
	else:
		# Advance to the next line (loops back to 0 at the end for easy testing)
		current_line_index = (current_line_index + 1) % dialogue_lines.size()
		start_line(current_line_index)

func start_line(index: int) -> void:
	label.text = dialogue_lines[index]
	label.visible_characters = 0
	char_counter = 0
	is_typing = true
	timer.start(typing_speed)

func _on_letter_timer_timeout() -> void:
	var parsed_text := label.get_parsed_text()
	if label.visible_characters >= parsed_text.length():
		timer.stop()
		is_typing = false
		return

	var current_char := parsed_text[label.visible_characters]
	label.visible_characters += 1
	char_counter += 1

	# Pause naturally on punctuation
	if current_char in [".", ",", "!", "?", ";", ":"]:
		timer.start(typing_speed * 4.5)
		return
	else:
		timer.start(typing_speed)

	# Play voice blip on every Nth non-space character
	if current_char != " " and char_counter % speak_every_n_chars == 0:
		var pitch := base_pitch
		if parsed_text.ends_with("?"):
			pitch += (float(label.visible_characters) / parsed_text.length()) * 0.15
		
		voice_player.pitch_scale = pitch
		voice_player.play()
