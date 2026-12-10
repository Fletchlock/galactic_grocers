extends CanvasLayer
class_name TutorialPopup


signal accepted


@onready var control: Control = $Control

@onready var title_label: Label = $Control/CenterContainer/PopupPanel/MarginContainer/VBoxContainer/TitleLabel

@onready var message_label: Label = $Control/CenterContainer/PopupPanel/MarginContainer/VBoxContainer/MessageLabel

@onready var ok_button: Button = $Control/CenterContainer/PopupPanel/MarginContainer/VBoxContainer/HBoxContainer/OKButton


var is_open: bool = false
var previous_mouse_mode: Input.MouseMode


func _ready() -> void:
	control.hide()

	ok_button.pressed.connect(_on_ok_button_pressed)


# ============================================================
# SHOW POPUP
# ============================================================

func show_popup(title: String, message: String) -> void:
	if is_open:
		return

	is_open = true

	add_to_group("tutorial_popup_open")

	title_label.text = title
	message_label.text = message

	previous_mouse_mode = Input.mouse_mode

	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	control.show()
	ok_button.grab_focus()


# ============================================================
# ACCEPT POPUP
# ============================================================

func _on_ok_button_pressed() -> void:
	if not is_open:
		return

	is_open = false

	remove_from_group("tutorial_popup_open")

	ok_button.release_focus()
	control.hide()

	Input.mouse_mode = previous_mouse_mode

	accepted.emit()
