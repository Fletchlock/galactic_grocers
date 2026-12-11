@tool
extends Node3D
class_name ShelfTag


@onready var tag_mesh: MeshInstance3D = $TagMesh
@onready var sub_viewport: SubViewport = $SubViewport

@onready var product_name_label: Label = $SubViewport/PanelContainer/MarginContainer/VBoxContainer/ProductName
@onready var product_price_label: Label = $SubViewport/PanelContainer/MarginContainer/VBoxContainer/HBoxContainer/ProductPrice
@onready var stock_status_label: Label = $SubViewport/PanelContainer/MarginContainer/VBoxContainer/HBoxContainer/StockStatus

@export_group("Tutorial Highlight")
@export var tutorial_highlight_color: Color = Color(0.0, 0.8, 1.0)
@export var tutorial_highlight_energy: float = 2.0
@export var tutorial_pulse_duration: float = 0.75

var _tutorial_highlight_tween: Tween
var _tutorial_original_style: StyleBox
var _tutorial_highlight_style: StyleBoxFlat

@onready var tag_panel: PanelContainer = $SubViewport/PanelContainer

const SCREEN_SURFACE: int = 1


func _ready() -> void:
	sub_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS

	var material: StandardMaterial3D = tag_mesh.get_active_material(SCREEN_SURFACE) as StandardMaterial3D

	if material == null:
		push_error("ShelfTag: No StandardMaterial3D found on screen surface.")
		return

	material = material.duplicate() as StandardMaterial3D
	tag_mesh.set_surface_override_material(SCREEN_SURFACE, material)

	material.albedo_texture = sub_viewport.get_texture()


func update_display(
		product: ProductData,
		stock_quantity: int,
		unlocked: bool = true
	) -> void:
	if not unlocked:
		product_name_label.text = "Coming soon..."
		product_price_label.text = ""
		stock_status_label.text = ""
		return

	if product == null:
		product_name_label.text = ""
		product_price_label.text = ""
		stock_status_label.text = ""
		return

	product_name_label.text = product.display_name
	product_price_label.text = "$%.2f" % product.product_price

	if stock_quantity <= 0:
		stock_status_label.text = "OUT OF STOCK"
	else:
		stock_status_label.text = ""


func set_tutorial_highlight(enabled: bool) -> void:
	if Engine.is_editor_hint():
		return

	if _tutorial_highlight_tween != null:
		_tutorial_highlight_tween.kill()
		_tutorial_highlight_tween = null

	var material: StandardMaterial3D = (
		tag_mesh.get_active_material(SCREEN_SURFACE) as StandardMaterial3D
	)

	if material == null:
		return

	if enabled:
		if _tutorial_original_style == null:
			_tutorial_original_style = tag_panel.get_theme_stylebox("panel")

		_tutorial_highlight_style = StyleBoxFlat.new()
		_tutorial_highlight_style.bg_color = tutorial_highlight_color

		tag_panel.add_theme_stylebox_override(
			"panel",
			_tutorial_highlight_style
		)

		material.emission_enabled = true
		material.emission = tutorial_highlight_color
		material.emission_energy_multiplier = 0.0

		_tutorial_highlight_tween = create_tween()
		_tutorial_highlight_tween.set_loops()
		_tutorial_highlight_tween.set_trans(Tween.TRANS_SINE)
		_tutorial_highlight_tween.set_ease(Tween.EASE_IN_OUT)

		_tutorial_highlight_tween.tween_property(
			material,
			"emission_energy_multiplier",
			tutorial_highlight_energy,
			tutorial_pulse_duration
		)

		_tutorial_highlight_tween.tween_property(
			material,
			"emission_energy_multiplier",
			0.0,
			tutorial_pulse_duration
		)

	else:
		material.emission_enabled = false

		if _tutorial_original_style != null:
			tag_panel.add_theme_stylebox_override(
				"panel",
				_tutorial_original_style
			)
