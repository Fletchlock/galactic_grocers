extends Node3D

const BRONZE: Color = Color("#ff9148")
const SILVER: Color = Color("#d4f4ff")
const GOLD: Color = Color("#ffda36")

@export_range(0.5, 2.0) var points_size: float = 1.0
@export_range(0.25, 1.0) var other_player_scale: float = 0.65
@export_range(0.0, 2.0) var spark_density: float = 1.0

var _rows: Dictionary[int, Label] = {}
var _pulses: Dictionary[int, Tween] = {}


func score_row(header: Label, id: int) -> Label:
	if not _rows.has(id):
		var row: Label = header.duplicate() as Label
		row.name = "Score_%d" % id
		header.get_parent().add_child(row)
		_rows[id] = row
	return _rows[id]


func play_score(id: int, points: int, frame: Transform3D, font: Font) -> void:
	var tint: Color = GOLD if points == 100 else (SILVER if points == 50 else BRONZE)
	_pulse(id, tint)

	# The frame's X and Y axes span the ring at crossing time. Keep this
	# effect independent of the ring's exit animation and deletion.
	var burst: Node3D = Node3D.new()
	add_child(burst)
	burst.global_position = frame.origin
	var radius: float = frame.basis.x.length()
	var plane: Basis = frame.basis.orthonormalized()
	_wave(burst, plane, radius, tint, points)
	_sparks(burst, plane, radius, tint, points)
	_popup(burst, font, tint, points, id == multiplayer.get_unique_id())
	var cleanup: Tween = burst.create_tween()
	cleanup.tween_interval(1.35)
	cleanup.tween_callback(burst.queue_free)


func _pulse(id: int, tint: Color) -> void:
	var row: Label = _rows[id]
	if _pulses.has(id) and _pulses[id].is_valid():
		_pulses[id].kill()
	var tween: Tween = row.create_tween()
	_pulses[id] = tween
	row.self_modulate = tint
	row.pivot_offset = Vector2(0.0, row.size.y * 0.5)
	row.scale = Vector2.ONE
	tween.tween_property(row, "scale", Vector2.ONE * 1.13, 0.09)
	tween.tween_property(row, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_SINE)
	tween.parallel().tween_property(row, "self_modulate", Color.WHITE, 0.45).set_delay(0.14)


func _glow(tint: Color) -> StandardMaterial3D:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_color = Color.BLACK
	material.emission_enabled = true
	material.emission = tint
	material.emission_energy_multiplier = 2.5
	return material


func _wave(burst: Node3D, plane: Basis, radius: float, tint: Color, points: int) -> void:
	# The initial bright rim covers the hoop, then a thinner echo expands.
	var rim: TorusMesh = TorusMesh.new()
	rim.inner_radius = 0.92
	rim.outer_radius = 1.04
	rim.rings = 64
	rim.ring_segments = 8
	rim.material = _glow(tint)
	var ripple: TorusMesh = rim.duplicate() as TorusMesh
	ripple.inner_radius = 0.993
	ripple.outer_radius = 1.007
	var expansion: float = 3.1 if points == 100 else (2.0 if points == 50 else 1.2)
	for echo: bool in [false, true]:
		var hoop: MeshInstance3D = MeshInstance3D.new()
		hoop.mesh = ripple if echo else rim
		hoop.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		burst.add_child(hoop)
		hoop.basis = plane * Basis(Vector3.RIGHT, PI * 0.5)
		hoop.scale = Vector3.ONE * radius
		var fade: Tween = hoop.create_tween()
		if echo:
			var target: Vector3 = Vector3.ONE * (radius + expansion)
			fade.tween_property(hoop, "scale", target, 0.48).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			fade.parallel().tween_property(hoop, "transparency", 1.0, 0.48)
		else:
			fade.tween_property(hoop, "transparency", 1.0, 0.23)


func _sparks(burst: Node3D, plane: Basis, radius: float, tint: Color, points: int) -> void:
	if spark_density <= 0.0:
		return
	var gold: bool = points == 100
	var count: int = 64 if gold else (32 if points == 50 else 16)
	var motion: ParticleProcessMaterial = ParticleProcessMaterial.new()
	motion.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	motion.emission_ring_axis = plane.z
	motion.emission_ring_height = 0.06
	motion.emission_ring_radius = radius
	motion.emission_ring_inner_radius = radius * 0.94
	motion.radial_velocity_min = 1.5
	motion.radial_velocity_max = 4.0 if gold else 2.8
	motion.gravity = Vector3.DOWN * (13.0 if gold else 3.0)
	motion.scale_min = 0.55
	motion.scale_max = 1.4
	var shrink: Curve = Curve.new()
	shrink.add_point(Vector2(0, 1))
	shrink.add_point(Vector2(0.5, 0.85))
	shrink.add_point(Vector2(1, 0))
	var curve: CurveTexture = CurveTexture.new()
	curve.curve = shrink
	motion.scale_curve = curve
	var spark: SphereMesh = SphereMesh.new()
	spark.radius = 0.06
	spark.height = 0.12
	spark.radial_segments = 6
	spark.rings = 3
	spark.material = _glow(tint)
	var particles: GPUParticles3D = GPUParticles3D.new()
	particles.emitting = false
	particles.local_coords = true
	particles.one_shot = true
	particles.amount = maxi(1, roundi(count * spark_density))
	particles.lifetime = 1.0 if gold else (0.75 if points == 50 else 0.5)
	particles.explosiveness = 0.96
	particles.visibility_aabb = AABB(Vector3(-9, -15, -9), Vector3(18, 24, 18))
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	particles.process_material = motion
	particles.draw_pass_1 = spark
	burst.add_child(particles)
	particles.restart()


func _popup(burst: Node3D, font: Font, tint: Color, points: int, local: bool) -> void:
	var label: Label3D = Label3D.new()
	label.text = "+%d" % points
	label.font = font
	label.font_size = 96
	label.outline_size = 20
	label.outline_modulate = Color("#130e26")
	label.modulate = tint
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	label.pixel_size = 0.012 * points_size * (1.0 if local else other_player_scale)
	burst.add_child(label)
	label.scale = Vector3.ONE * 0.2
	var bounce: Tween = label.create_tween()
	bounce.tween_property(label, "scale", Vector3.ONE, 0.24).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var rise: Tween = label.create_tween().set_parallel()
	rise.tween_property(label, "position:y", 1.85, 1.2).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	rise.tween_property(label, "modulate:a", 0.0, 0.48).set_delay(0.72)
	rise.tween_property(label, "outline_modulate:a", 0.0, 0.48).set_delay(0.72)
