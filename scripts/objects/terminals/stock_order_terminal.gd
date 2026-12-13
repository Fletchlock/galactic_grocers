extends Node3D


@export_group("Display")
@export var section_font_size: int = 26
@export var product_font_size: int = 22
@export var detail_font_size: int = 20
@export var product_column_spacing: int = 24
@export var product_row_spacing: int = 2

@export_group("Overflow")
@export var auto_scroll_enabled: bool = true
@export var auto_scroll_interval: float = 5.0


@onready var screen_mesh: MeshInstance3D = $ScreenMesh
@onready var screen_viewport: SubViewport = $ScreenMesh/SubViewport

@onready var display_root: VBoxContainer = $ScreenMesh/SubViewport/PanelContainer/MarginContainer/VBoxContainer

@onready var title_label: Label = display_root.get_node("Header/TitleLabel")
@onready var time_label: Label = display_root.get_node("Header/TimeLabel")
@onready var order_scroll: ScrollContainer = display_root.get_node("OrderScroll")
@onready var order_content: VBoxContainer = display_root.get_node("OrderScroll/OrderContent")
@onready var status_label: Label = display_root.get_node("StatusLabel")


var _pending_summary_label: Label
var _last_ordering_window: String = ""


# ==================== Initialization ====================


func _ready() -> void:
	_setup_screen_material()

	title_label.text = "STOCK ORDERS"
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
		_update_pending_summary
	)

	DayManager.clock_updated.connect(
		_on_clock_updated
	)

	StockOrderManager.available_cash_updated.connect(
		_update_pending_summary
	)

	_refresh_display()

	if auto_scroll_enabled:
		_setup_auto_scroll()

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

	var current_window: String = _get_ordering_window_key()

	if current_window != _last_ordering_window:
		_last_ordering_window = current_window
		_update_pending_summary()
	
	for order: Dictionary in StockOrderManager.placed_orders:
		if (
			int(order["delivery_day"]) == _day
			and int(order["delivery_hour"]) == _hour
			and int(order["delivery_minute"]) == _minute
		):
			_refresh_display()
			break


func _on_stock_order_result(
	success: bool,
	message: String
) -> void:
	status_label.text = message

	if success:
		status_label.modulate = Color(0.4, 1.0, 0.5)
	else:
		status_label.modulate = Color(1.0, 0.4, 0.4)


# ==================== Display ====================


func _refresh_display() -> void:
	_update_time_display()

	_last_ordering_window = _get_ordering_window_key()

	_pending_summary_label = null

	for child: Node in order_content.get_children():
		order_content.remove_child(child)
		child.queue_free()

	_build_pending_order_display()

	order_content.add_child(HSeparator.new())

	_build_placed_orders_display()

	order_scroll.scroll_vertical = 0


func _update_time_display() -> void:
	time_label.text = "DAY %02d | %s" % [
		DayManager.current_day,
		_format_time(
			DayManager.current_hour,
			DayManager.current_minute
		)
	]


# ==================== Pending Order ====================


func _build_pending_order_display() -> void:
	_add_section_title(
		"PENDING ORDER",
		Color(1.0, 0.8, 0.4)
	)

	var pending_orders: Dictionary = (
		StockOrderManager.pending_orders
	)

	if pending_orders.is_empty():
		_add_detail_label("No pending stock order")
		return

	_add_product_grid(pending_orders)

	_pending_summary_label = _add_detail_label("")

	_update_pending_summary()


func _update_pending_summary() -> void:
	if not is_instance_valid(_pending_summary_label):
		return

	var total_cost: float = (
		StockOrderManager.get_pending_order_cost()
	)

	var available_cash: float = (
		StockOrderManager.get_available_cash()
	)

	var summary: String = (
		"Cost: $%.2f   |   Cash: $%.2f"
		% [total_cost, available_cash]
	)

	if total_cost > available_cash:
		summary += "   |   INSUFFICIENT CASH"

	if not StockOrderManager.is_ordering_window_open():
		summary += "\nStock ordering is closed"
	else:
		summary += "\n" + _get_estimated_delivery()

	_pending_summary_label.text = summary


# ==================== Placed Orders ====================


func _build_placed_orders_display() -> void:
	_add_section_title(
		"AWAITING DELIVERY",
		Color(0.5, 0.8, 1.0)
	)

	var orders: Array[Dictionary] = (
		StockOrderManager.placed_orders
	)

	if orders.is_empty():
		_add_detail_label("No outstanding stock orders")
		return

	for index: int in range(orders.size()):
		var order: Dictionary = orders[index]

		var heading: String = "ORDER #%03d" % int(
			order["id"]
		)

		_add_section_title(
			heading,
			Color(0.9, 0.9, 0.9)
		)

		var products: Dictionary = order["remaining_products"]

		_add_product_grid(products)

		if products != order["products"]:
			var delivery_status: Label = _add_detail_label(
				"PARTIALLY DELIVERED - STOCK REMAINING"
			)

			delivery_status.modulate = Color(1.0, 0.8, 0.4)

		var placed_time: String = _format_time(
			int(order["placed_hour"]),
			int(order["placed_minute"])
		)

		var delivery_time: String = _format_time(
			int(order["delivery_hour"]),
			int(order["delivery_minute"])
		)

		var details: String = (
			"Placed: Day %d %s   |   Delivery: Day %d %s"
			% [
				int(order["placed_day"]),
				placed_time,
				int(order["delivery_day"]),
				delivery_time
			]
		)

		var detail_label: Label = _add_detail_label(details)

		detail_label.modulate = Color(0.65, 1.0, 0.75)
		
		var current_time: int = (
			DayManager.current_day * 1440
			+ DayManager.current_hour * 60
			+ DayManager.current_minute
		)

		var scheduled_time: int = (
			int(order["delivery_day"]) * 1440
			+ int(order["delivery_hour"]) * 60
			+ int(order["delivery_minute"])
		)

		if current_time >= scheduled_time:
			var waiting_label: Label = _add_detail_label(
				"DELIVERY PENDING - CHECK CARGO AREA"
			)

			waiting_label.modulate = Color(1.0, 0.8, 0.4)

		if index < orders.size() - 1:
			order_content.add_child(HSeparator.new())


# ==================== UI Helpers ====================


func _add_section_title(
	text: String,
	color: Color
) -> void:
	var label: Label = Label.new()

	label.text = text
	label.modulate = color

	label.add_theme_font_size_override(
		"font_size",
		section_font_size
	)

	order_content.add_child(label)


func _add_detail_label(text: String) -> Label:
	var label: Label = Label.new()

	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	label.add_theme_font_size_override(
		"font_size",
		detail_font_size
	)

	order_content.add_child(label)

	return label


func _add_product_grid(products: Dictionary) -> void:
	var grid: GridContainer = GridContainer.new()

	grid.columns = 2

	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	grid.add_theme_constant_override(
		"h_separation",
		product_column_spacing
	)

	grid.add_theme_constant_override(
		"v_separation",
		product_row_spacing
	)

	order_content.add_child(grid)

	for product_path: String in products:
		var quantity: int = int(products[product_path])

		var product_name: String = _get_product_name(
			product_path
		)

		var label: Label = Label.new()

		label.text = "%s  x%d" % [
			product_name,
			quantity
		]

		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL

		label.clip_text = true

		label.text_overrun_behavior = (
			TextServer.OVERRUN_TRIM_ELLIPSIS
		)

		label.add_theme_font_size_override(
			"font_size",
			product_font_size
		)

		grid.add_child(label)

	# Maintain both columns when the product count is odd.
	if products.size() % 2 != 0:
		var spacer: Control = Control.new()

		spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL

		grid.add_child(spacer)


# ==================== Formatting ====================


func _get_product_name(product_path: String) -> String:
	var product_name: String = (
		product_path.get_file().get_basename()
	)

	if ResourceLoader.exists(product_path):
		var product: ProductData = load(product_path) as ProductData

		if product != null:
			product_name = product.display_name

	return product_name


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


func _get_ordering_window_key() -> String:
	if not StockOrderManager.is_ordering_window_open():
		return "closed"

	var window: String = (
		"morning"
		if DayManager.current_hour < StockOrderManager.ORDER_CUTOFF_HOUR
		else "afternoon"
	)

	return "%d_%s" % [
		DayManager.current_day,
		window
	]


func _get_estimated_delivery() -> String:
	var existing_index: int = (
		StockOrderManager.get_current_window_order_index()
	)

	if existing_index >= 0:
		var order: Dictionary = (
			StockOrderManager.placed_orders[existing_index]
		)

		return "Add to Order #%03d | Delivery: Day %d %s" % [
			int(order["id"]),
			int(order["delivery_day"]),
			_format_time(
				int(order["delivery_hour"]),
				int(order["delivery_minute"])
			)
		]

	if DayManager.current_hour < StockOrderManager.ORDER_CUTOFF_HOUR:
		return "Estimated Delivery: Today, 6-7 PM"

	return "Estimated Delivery: Tomorrow, 8-9 AM"


# ==================== Overflow Scrolling ====================


func _setup_auto_scroll() -> void:
	var timer: Timer = Timer.new()

	timer.wait_time = maxf(1.0, auto_scroll_interval)
	timer.timeout.connect(_advance_scroll)

	add_child(timer)

	timer.start()


func _advance_scroll() -> void:
	var scrollbar: VScrollBar = order_scroll.get_v_scroll_bar()

	var max_scroll: float = maxf(
		0.0,
		scrollbar.max_value - scrollbar.page
	)

	if max_scroll <= 0.0:
		return

	if float(order_scroll.scroll_vertical) >= max_scroll - 1.0:
		order_scroll.scroll_vertical = 0
	else:
		var scroll_step: float = maxf(
			1.0,
			scrollbar.page - 40.0
		)

		order_scroll.scroll_vertical = roundi(
			minf(
				float(order_scroll.scroll_vertical) + scroll_step,
				max_scroll
			)
		)
