extends RefCounted


# Per-sound gain in dB, before the SFX bus volume.
const VOLUME_DB: Dictionary[String, float] = {
	"item_grab.wav": -16.0,
	"shelf_place.wav": -5.0,
	"cart_place.wav": -4.0,
	"bag_place.wav": -5.0,
	"mop_return.wav": -5.0,
	"scanner_return.wav": -5.0,
	"cart_grab.wav": -4.0,
	"cart_release.wav": -4.0,
}


static func play(parent: Node3D, sound: AudioStream, at_position: Vector3) -> void:
	var emitter: AudioStreamPlayer3D = AudioStreamPlayer3D.new()
	emitter.stream = sound
	emitter.bus = &"SFX"
	emitter.volume_db = VOLUME_DB.get(sound.resource_path.get_file(), -5.0)
	emitter.unit_size = 2.0
	emitter.max_distance = 9.0
	emitter.top_level = true
	emitter.position = at_position
	parent.add_child(emitter)
	emitter.finished.connect(emitter.queue_free)
	emitter.play()
