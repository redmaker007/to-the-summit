extends Node

var _player_place: AudioStreamPlayer
var _player_win: AudioStreamPlayer
var _player_bg: AudioStreamPlayer

func _ready() -> void:
	_player_place = AudioStreamPlayer.new()
	_player_win   = AudioStreamPlayer.new()
	_player_bg    = AudioStreamPlayer.new()
	add_child(_player_place)
	add_child(_player_win)
	add_child(_player_bg)

	_player_place.stream = _make_tone(440.0, 0.08, 0.12)
	_player_place.volume_db = -6.0

	_player_win.stream = _make_fanfare()
	_player_win.volume_db = -2.0

func play_place_sound() -> void:
	# Pitch each place slightly higher as stack grows
	var stack := get_node_or_null("/root/Main/World/StackArea")
	var pitch := 1.0
	if stack:
		pitch = 1.0 + clampf(stack.total_height / 100.0, 0.0, 1.0)
	_player_place.pitch_scale = pitch
	_player_place.play()

func play_win_sound() -> void:
	_player_win.play()

# ---- Procedural audio generation ----

func _make_tone(freq: float, attack: float, duration: float) -> AudioStreamWAV:
	var sample_rate := 22050
	var total_samples := int(sample_rate * duration)
	var attack_samples := int(sample_rate * attack)
	var data := PackedByteArray()
	data.resize(total_samples * 2)

	for i in total_samples:
		var t := float(i) / sample_rate
		var envelope := 1.0
		if i < attack_samples:
			envelope = float(i) / attack_samples
		else:
			envelope = 1.0 - float(i - attack_samples) / (total_samples - attack_samples)
		envelope = clampf(envelope, 0.0, 1.0)

		# Slightly detuned dual sine for richness
		var sample := (sin(TAU * freq * t) * 0.7 + sin(TAU * freq * 1.005 * t) * 0.3)
		sample *= envelope
		var int_sample := int(clampf(sample * 28000.0, -32768.0, 32767.0))

		data[i * 2]     = int_sample & 0xFF
		data[i * 2 + 1] = (int_sample >> 8) & 0xFF

	var wav := AudioStreamWAV.new()
	wav.data = data
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = sample_rate
	wav.stereo = false
	return wav

func _make_fanfare() -> AudioStreamWAV:
	# Simple 3-note ascending arpeggio
	var sample_rate := 22050
	var notes := [523.25, 659.25, 783.99, 1046.5]  # C5 E5 G5 C6
	var note_dur := 0.18
	var total_samples := int(sample_rate * note_dur * notes.size())
	var data := PackedByteArray()
	data.resize(total_samples * 2)

	for ni in notes.size():
		var freq: float = notes[ni]
		var start := int(ni * sample_rate * note_dur)
		var count := int(sample_rate * note_dur)
		for i in count:
			var t := float(i) / sample_rate
			var env := 1.0 - float(i) / count
			var sample := sin(TAU * freq * t) * env
			var int_sample := int(clampf(sample * 26000.0, -32768.0, 32767.0))
			var idx := (start + i) * 2
			if idx + 1 < data.size():
				data[idx]     = int_sample & 0xFF
				data[idx + 1] = (int_sample >> 8) & 0xFF

	var wav := AudioStreamWAV.new()
	wav.data = data
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = sample_rate
	wav.stereo = false
	return wav
