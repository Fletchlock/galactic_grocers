extends Node3D

## Local ambience only. Wind travels along +X across the pond.
@export_range(0.0, 1.0) var ridge_opacity: float = 0.16
@export_range(0.0, 1.0) var drift_opacity: float = 0.10
@export_range(0.0, 1.0) var flake_opacity: float = 0.52

# Crest positions sampled from the frozen pond's outer hill mesh.
const RIDGES: Array[Vector3] = [
	Vector3(-80, 17.5, -7), Vector3(-77, 6.6, -65),
	Vector3(-46, 8.5, -75), Vector3(7.5, 9.1, -74),
	Vector3(74, 14.4, -59), Vector3(84.5, 19.7, -36),
	Vector3(79, 14.5, 24), Vector3(55, 14.8, 81),
	Vector3(5, 15.3, 83), Vector3(-67, 14.1, 68),
]

var _ridge: ParticleProcessMaterial
var _drift: ParticleProcessMaterial
var _flakes: ParticleProcessMaterial
var _powder_rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _puffs: GPUParticles3D
var _air: GPUParticles3D
var _time: float = 0.0


func _ready() -> void:
	var powder: ImageTexture = _make_texture(true)
	_setup_puffs(powder)
	var plume: QuadMesh = _billboard(powder, Vector2(12.0, 3.0))
	_ridge = _motion(Vector3(3.0, 0.95, 0.0), Vector3(3, 0.3, 4), 5.0)
	for crest: Vector3 in RIDGES:
		_emit("Ridge", crest, _ridge, plume, 8, 6.0)

	var sheet: QuadMesh = _billboard(powder, Vector2(7.0, 0.48))
	_drift = _motion(Vector3(4.6, 0.0, 0.0), Vector3(5, 0.06, 2.5), 0.0)
	for edge: float in [-26.0, 26.0]:
		_emit("Shore", Vector3(-25, 0.19, edge), _drift, sheet, 20, 5.0)
	_emit("Crossing", Vector3(-29, 0.18, -6), _drift, sheet, 10, 5.0)

	_flakes = _motion(Vector3(0.65, -1.15, 0), Vector3(12, 1, 11), 12.0)
	_air = _emit("Flakes", Vector3.ZERO, _flakes,
			_billboard(_make_texture(false), Vector2(0.036, 0.036)), 300, 7.0)
	_air.local_coords = false
	_process(0.0)


func _setup_puffs(powder: ImageTexture) -> void:
	var motion: ParticleProcessMaterial = _motion(Vector3.UP, Vector3.ZERO, 0.0)
	motion.initial_velocity_min = 0.0
	motion.initial_velocity_max = 0.0
	motion.gravity = Vector3.DOWN * 2.8
	motion.color = Color(0.78, 0.91, 1.0, 0.65)
	_puffs = GPUParticles3D.new()
	_puffs.name = "FootPowder"
	_puffs.emitting = false
	_puffs.amount = 96
	_puffs.lifetime = 0.48
	_puffs.local_coords = false
	_puffs.process_material = motion
	_puffs.draw_pass_1 = _billboard(powder, Vector2(0.42, 0.32))
	_puffs.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_puffs.visibility_aabb = AABB(Vector3(-54, -2, -55), Vector3(108, 9, 110))
	add_child(_puffs)


func kick_up_powder(feet: Vector3, direction: Vector3) -> void:
	# The snowbank collision is sunk 25 cm below the visible surface.
	var origin: Vector3 = feet + Vector3.UP * 0.27
	var side: Vector3 = direction.cross(Vector3.UP)
	for i: int in 4:
		var lateral: float = _powder_rng.randf_range(0.15, 0.65) * (-1.0 if i % 2 else 1.0)
		var velocity: Vector3 = side * lateral - direction * _powder_rng.randf_range(0.25, 0.8)
		velocity.y = _powder_rng.randf_range(0.55, 1.25)
		_puffs.emit_particle(
			Transform3D(Basis.IDENTITY, origin + side * lateral * 0.25),
			velocity, Color.WHITE, Color(), GPUParticles3D.EMIT_FLAG_POSITION
			| GPUParticles3D.EMIT_FLAG_VELOCITY
		)


func _process(delta: float) -> void:
	_time += delta
	var gust: float = 0.5 + 0.32 * sin(_time * 0.81) + 0.18 * sin(_time * 1.73)
	_ridge.gravity = Vector3(0.5 * gust, -0.22, 0)
	_drift.gravity = Vector3(0.95 * gust, 0, 0)
	_flakes.gravity = Vector3(0.32 * gust, -0.06, 0)
	_ridge.color = Color(0.71, 0.86, 1.0, ridge_opacity * (0.3 + 0.7 * gust))
	_drift.color = Color(0.78, 0.91, 1.0, drift_opacity * gust * gust)
	_flakes.color = Color(0.86, 0.94, 1.0, flake_opacity)

	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera:
		_air.global_position = camera.global_position + Vector3(-3, 5, 0)


func _motion(velocity: Vector3, half_size: Vector3, spread: float) -> ParticleProcessMaterial:
	var motion: ParticleProcessMaterial = ParticleProcessMaterial.new()
	motion.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	motion.emission_box_extents = half_size
	motion.direction = velocity.normalized()
	motion.initial_velocity_min = velocity.length() * 0.8
	motion.initial_velocity_max = velocity.length() * 1.2
	motion.spread = spread
	motion.scale_min = 0.65
	motion.scale_max = 1.35
	var fade: Gradient = Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.18, 0.5, 1.0])
	var clear: Color = Color(1, 1, 1, 0)
	fade.colors = PackedColorArray([clear, Color.WHITE, Color.WHITE, clear])
	var ramp: GradientTexture1D = GradientTexture1D.new()
	ramp.gradient = fade
	motion.color_ramp = ramp
	return motion


func _emit(label: String, origin: Vector3, motion: ParticleProcessMaterial,
		quad: QuadMesh, count: int, seconds: float) -> GPUParticles3D:
	var emitter: GPUParticles3D = GPUParticles3D.new()
	emitter.name = label
	emitter.position = origin
	emitter.amount = count
	emitter.lifetime = seconds
	emitter.preprocess = seconds
	emitter.fixed_fps = 30
	emitter.process_material = motion
	emitter.draw_pass_1 = quad
	emitter.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	emitter.visibility_aabb = AABB(Vector3(-18, -16, -18), Vector3(74, 30, 36))
	add_child(emitter, true)
	return emitter


func _billboard(texture: ImageTexture, size: Vector2) -> QuadMesh:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	material.vertex_color_use_as_albedo = true
	material.albedo_texture = texture
	var quad: QuadMesh = QuadMesh.new()
	quad.size = size
	quad.material = material
	return quad


# Soft edges hide the quad outline. Shared by all emitters of each kind.
func _make_texture(powder: bool) -> ImageTexture:
	var size: int = 96 if powder else 16
	var image: Image = Image.create(size, size, true, Image.FORMAT_RGBA8)
	var noise: FastNoiseLite = FastNoiseLite.new()
	noise.frequency = 0.09
	for y: int in size:
		for x: int in size:
			var uv: Vector2 = Vector2(x, y) * (2.0 / (size - 1)) - Vector2.ONE
			var alpha: float = 1.0 - smoothstep(0.05, 1.0, uv.length())
			if powder:
				alpha *= clampf(0.58 + noise.get_noise_2d(x, y * 2), 0.0, 1.0)
			image.set_pixel(x, y, Color(1, 1, 1, alpha))
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)
