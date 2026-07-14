class_name GameFeedback
extends Node

## Tiny intentional procedural feedback layer. Synthesising these short cues in
## code keeps interaction timing deterministic and avoids bundled audio files.

const MIX_RATE := 22050

var sound_enabled := true
var haptics_enabled := true

var _player: AudioStreamPlayer


func _ready() -> void:
	_player = AudioStreamPlayer.new()
	_player.name = "FeedbackAudio"
	_player.bus = "Master"
	add_child(_player)


func slide(tile_count: int) -> void:
	_play_chirp(360.0, 510.0 + minf(180.0, float(tile_count) * 18.0), 0.085, 0.11)


func blocked() -> void:
	_play_chirp(155.0, 105.0, 0.105, 0.16)
	_vibrate(22, 0.35)


func undo() -> void:
	_play_chirp(390.0, 265.0, 0.09, 0.11)


func completed() -> void:
	_play_chirp(560.0, 980.0, 0.28, 0.15)
	_vibrate(45, 0.55)


func selection() -> void:
	_play_chirp(430.0, 520.0, 0.055, 0.08)


func _play_chirp(start_hz: float, end_hz: float, duration: float, volume: float) -> void:
	if not sound_enabled or not is_instance_valid(_player):
		return
	_player.stop()
	_player.stream = _make_chirp(start_hz, end_hz, duration, volume)
	_player.play()


func _make_chirp(start_hz: float, end_hz: float, duration: float, volume: float) -> AudioStreamWAV:
	var sample_count := maxi(1, roundi(duration * float(MIX_RATE)))
	var bytes := PackedByteArray()
	bytes.resize(sample_count * 2)
	var phase := 0.0
	for index in range(sample_count):
		var progress := float(index) / float(maxi(1, sample_count - 1))
		var frequency := lerpf(start_hz, end_hz, progress)
		phase += TAU * frequency / float(MIX_RATE)
		var envelope := sin(PI * progress)
		var signed_sample := roundi(sin(phase) * envelope * volume * 32767.0)
		var unsigned_sample := signed_sample if signed_sample >= 0 else signed_sample + 65536
		bytes[index * 2] = unsigned_sample & 0xff
		bytes[index * 2 + 1] = (unsigned_sample >> 8) & 0xff

	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = MIX_RATE
	stream.stereo = false
	stream.data = bytes
	return stream


func _vibrate(duration_ms: int, amplitude: float) -> void:
	if haptics_enabled:
		Input.vibrate_handheld(duration_ms, amplitude)
