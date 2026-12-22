extends RefCounted


static func play(parent: Node3D, sound: AudioStream, at_position: Vector3) -> void:
	var emitter: AudioStreamPlayer3D = AudioStreamPlayer3D.new()
	emitter.stream = sound
	emitter.bus = &"SFX"
	emitter.volume_db = -5.0
	emitter.unit_size = 2.0
	emitter.max_distance = 9.0
	emitter.top_level = true
	emitter.position = at_position
	parent.add_child(emitter)
	emitter.finished.connect(emitter.queue_free)
	emitter.play()
