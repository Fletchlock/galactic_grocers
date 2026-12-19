
extends PanelContainer
class_name OrderNotification

signal removal_finished

@export_group("Animation")
@export var slide_duration: float = 0.35
@export var collapse_duration: float = 0.25
@export var slide_distance: float = 400.0
@export var result_display_duration: float = 4.0

@export_group("Notification Styles")
@export var available_style: StyleBoxTexture
@export var active_style: StyleBoxTexture
@export var completed_style: StyleBoxTexture
@export var late_style: StyleBoxTexture
@export var cancelled_style: StyleBoxTexture
@export var courier_style: StyleBoxTexture

@onready var notification_label: Label = $Label

var order_id: int = -1
var is_removing: bool = false
var animation_tween: Tween = null
var acceptance_deadline: int = -1
var result_displayed: bool = false
var current_background: StyleBoxTexture = null


func _ready() -> void:
	# Containers control layout, so animate the visual offset.
	offset_transform_enabled = true
	offset_transform_position.x = slide_distance

	# New available orders start green.
	_set_background(available_style)


func _set_background(style: StyleBoxTexture) -> void:
	if style == null:
		return

	if current_background == style:
		return

	current_background = style

	add_theme_stylebox_override("panel", style)


func slide_in() -> void:
	if is_removing:
		return

	if animation_tween != null:
		animation_tween.kill()

	animation_tween = create_tween()
	animation_tween.set_trans(Tween.TRANS_CUBIC)
	animation_tween.set_ease(Tween.EASE_OUT)

	animation_tween.tween_property(
		self,
		"offset_transform_position:x",
		0.0,
		slide_duration
	)


func slide_out() -> void:
	if is_removing:
		return

	is_removing = true

	if animation_tween != null:
		animation_tween.kill()

	animation_tween = create_tween()
	animation_tween.set_trans(Tween.TRANS_CUBIC)
	animation_tween.set_ease(Tween.EASE_IN)

	animation_tween.tween_property(
		self,
		"offset_transform_position:x",
		slide_distance,
		slide_duration
	)

	await animation_tween.finished

	removal_finished.emit()


func _get_order_owner_name(order: OrderData) -> String:
	if order.accepted_by_peer_id == 0:
		return "UFO"

	var player_name: String = LobbyManager.get_player_name(
		order.accepted_by_peer_id
	)

	if player_name.is_empty():
		player_name = "Player %d" % order.accepted_by_peer_id

	return player_name


func update_acceptance_countdown() -> void:
	if acceptance_deadline < 0:
		return

	var current_minute: int = (
		DayManager.current_hour * 60
		+ DayManager.current_minute
	)

	var remaining: int = maxi(
		mini(
			acceptance_deadline,
			DayManager.STORE_CLOSE_HOUR * 60
		) - current_minute,
		0
	)

	var total_minutes: int = int(remaining)
	var hours: int = floori(remaining / 60.0)
	var minutes: int = total_minutes % 60

	notification_label.text = (
		"New Order - %dh%02dm"
		% [hours, minutes]
	)


func update_active_order(order: OrderData) -> void:
	if result_displayed:
		return

	_set_background(active_style)

	var player_name: String = _get_order_owner_name(order)
	var status: String = "Active"

	if order.state == OrderData.OrderState.PACKED:
		status = "Packed"

	notification_label.text = "Order %02d - %s - %s" % [
		order.order_id,
		player_name,
		status
	]


func show_order_result(order: OrderData) -> void:
	if result_displayed:
		return

	result_displayed = true

	var player_name: String = _get_order_owner_name(order)
	var result_text: String = ""
	var result_style: StyleBoxTexture = completed_style

	if order.state == OrderData.OrderState.PACKED:
			result_text = "Packed"
			result_style = active_style

	if order.state == OrderData.OrderState.COMPLETED:
		result_text = "Completed"
		result_style = completed_style

	elif order.state == OrderData.OrderState.CANCELLED:
		result_text = "$%.2f Loss" % order.base_profit
		result_style = cancelled_style

	else:
		result_displayed = false
		return

	notification_label.text = "Order %02d - %s - %s" % [
		order.order_id,
		player_name,
		result_text
	]

	_set_background(result_style)


func show_courier_arrival() -> void:
	_set_background(
		courier_style if courier_style != null else active_style
	)

	notification_label.text = (
		"Courier Arrived - #%03d" % order_id
	)


func show_courier_timeout() -> void:
	result_displayed = true

	_set_background(cancelled_style)

	notification_label.text = (
		"Courier Left - #%03d" % order_id
	)
