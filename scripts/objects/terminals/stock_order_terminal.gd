extends Node3D

@onready var screen_mesh: MeshInstance3D = $ScreenMesh
@onready var screen_viewport: SubViewport = $ScreenMesh/SubViewport

@onready var title_label: Label = $ScreenMesh/SubViewport/PanelContainer/MarginContainer/VBoxContainer/TitleLabel
@onready var time_label: Label = $ScreenMesh/SubViewport/PanelContainer/MarginContainer/VBoxContainer/TimeLabel
@onready var pending_order_label: Label = $ScreenMesh/SubViewport/PanelContainer/MarginContainer/VBoxContainer/PendingOrderLabel
@onready var placed_orders_label: Label = $ScreenMesh/SubViewport/PanelContainer/MarginContainer/VBoxContainer/PlacedOrdersLabel
@onready var status_label: Label = $ScreenMesh/SubViewport/PanelContainer/MarginContainer/VBoxContainer/StatusLabel


# ==================== Initialization ====================


func _ready() -> void:
	_setup_screen_material()

	title_label.text = "STOCK ORDER TERMINAL"
	status_label.text = ""

	StockOrderManager.pending_order_updated.connect(
		_on_pending_order_updated
	)

	StockOrderManager.placed_orders_updated.connect(
		_refresh_display
	)

	StockOrderManager.stock_order_result.connect(
		_on_stock_order_result
	)

	StoreManager.finances_updated.connect(
		_refresh_display
	)

	DayManager.clock_updated.connect(
		_on_clock_updated
	)

	_refresh_display()

	if not multiplayer.is_server():
		StockOrderManager.request_stock_order_state()
		StoreManager.request_finances()


func _setup_screen_material() -> void:
	var material: StandardMaterial3D = StandardMaterial3D.new()

	material.albedo_texture = screen_viewport.get_texture()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	screen_mesh.material_override = material


# ==================== Signal Handling ====================


func _on_pending_order_updated(
	_pending_orders: Dictionary
) -> void:
	_refresh_display()


func _on_clock_updated(
	_day: int,
	_hour: int,
	_minute: int
) -> void:
	_update_time_display()
	_update_pending_order_display()


func _on_stock_order_result(
	success: bool,
	message: String
) -> void:
	status_label.text = message

	if success:
		status_label.modulate = Color(0.4, 1.0, 0.5)
	else:
		status_label.modulate = Color(1.0, 0.4, 0.4)

	_refresh_display()


# ==================== Display ====================


func _refresh_display() -> void:
	_update_time_display()
	_update_pending_order_display()
	_update_placed_orders_display()


func _update_time_display() -> void:
	time_label.text = "DAY %02d  |  %s" % [
		DayManager.current_day,
		_format_time(
			DayManager.current_hour,
			DayManager.current_minute
		)
	]


func _update_pending_order_display() -> void:
	var pending_orders: Dictionary = (
		StockOrderManager.pending_orders
	)

	var display_text: String = "PENDING ORDER\n"

	if pending_orders.is_empty():
		display_text += "\nNo pending stock order"
		display_text += "\nUse scanner to add products"

		pending_order_label.text = display_text
		return

	display_text += "\n"
	display_text += _format_products(pending_orders)

	var total_cost: float = (
		StockOrderManager.get_pending_order_cost()
	)

	display_text += "\nOrder Total: $%.2f" % total_cost
	display_text += "\nAvailable Cash: $%.2f" % StoreManager.store_cash

	if total_cost > StoreManager.store_cash:
		display_text += "\nINSUFFICIENT CASH"

	if StockOrderManager.is_ordering_window_open():
		display_text += "\nEstimated Delivery: %s" % (
			_get_estimated_delivery()
		)
	else:
		display_text += "\nStock ordering is closed"

	pending_order_label.text = display_text


func _update_placed_orders_display() -> void:
	var orders: Array[Dictionary] = (
		StockOrderManager.placed_orders
	)

	var display_text: String = "AWAITING DELIVERY\n"

	if orders.is_empty():
		display_text += "\nNo outstanding stock orders"

		placed_orders_label.text = display_text
		return

	for order: Dictionary in orders:
		display_text += "\nORDER #%03d\n" % int(order["id"])

		var products: Dictionary = order["products"]

		display_text += _format_products(products)

		display_text += "\nPlaced: Day %d - %s" % [
			int(order["placed_day"]),
			_format_time(
				int(order["placed_hour"]),
				int(order["placed_minute"])
			)
		]

		display_text += "\nDelivery: Day %d - %s" % [
			int(order["delivery_day"]),
			_format_time(
				int(order["delivery_hour"]),
				int(order["delivery_minute"])
			)
		]

		display_text += "\n"

	placed_orders_label.text = display_text


# ==================== Formatting ====================


func _format_products(products: Dictionary) -> String:
	var lines: PackedStringArray = []

	for product_path: String in products:
		var quantity: int = int(products[product_path])

		var product_name: String = product_path.get_file().get_basename()

		if ResourceLoader.exists(product_path):
			var product: ProductData = load(product_path) as ProductData

			if product != null:
				product_name = product.display_name

		lines.append(
			"%s  x%d" % [product_name, quantity]
		)

	return "\n".join(lines) + "\n"


func _format_time(hour: int, minute: int) -> String:
	var display_hour: int = hour % 12

	if display_hour == 0:
		display_hour = 12

	var period: String = "AM" if hour < 12 else "PM"

	return "%02d:%02d %s" % [
		display_hour,
		minute,
		period
	]


func _get_estimated_delivery() -> String:
	if DayManager.current_hour < StockOrderManager.ORDER_CUTOFF_HOUR:
		return "Today, 6-7 PM"

	return "Tomorrow, 8-9 AM"
