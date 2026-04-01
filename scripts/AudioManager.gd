extends Node

# ── BGM ───────────────────────────────────────────────────────────────
@export_group("BGM")
@export var bgm_stream:    AudioStream = null   ## Drag your MP3 here
@export var bgm_volume_db: float = -12.0        ## Normal playback volume
@export var bgm_fade_in:   float =  2.0         ## Fade-in seconds (0 = instant)
@export var bgm_duck_db:   float = -28.0        ## Ducked volume on game end
@export var bgm_duck_time: float =  2.0         ## Seconds to reach ducked volume

# ── Altitude response ─────────────────────────────────────────────────
@export_group("Altitude Response")
@export var max_alt: float = 50.0   ## Height at which reverb/pitch reach maximum

@export_subgroup("Pitch")
@export var pitch_lo: float = 1.00  ## Pitch at ground (height = 0)
@export var pitch_hi: float = 1.50  ## Pitch at summit (height >= max_alt)

@export_subgroup("Reverb")
@export var reverb_room_lo:  float = 0.10  ## Room size at ground
@export var reverb_room_hi:  float = 0.88  ## Room size at summit
@export var reverb_damp_lo:  float = 0.90  ## Damping at ground (absorptive)
@export var reverb_damp_hi:  float = 0.15  ## Damping at summit (open)
@export var reverb_wet_lo:   float = 0.00  ## Wet mix at ground
@export var reverb_wet_hi:   float = 0.44  ## Wet mix at summit

# ── Summit loop ───────────────────────────────────────────────────────
@export_group("Summit Loop")
@export var summit_loop_volume_db: float = -20.0  ## Volume of the wind ambience loop
@export var summit_loop_fade_in:   float =  2.0   ## Fade-in seconds (0 = instant)
@export var summit_loop_freq:      float =  55.0  ## Drone frequency (Hz)

# ── Place SFX ─────────────────────────────────────────────────────────
@export_group("Place Sound")
@export var place_volume_db:   float = -14.0   ## Volume of the card-place sound
@export var place_freq:        float = 300.0   ## Base frequency of the impact tone (Hz)
@export var place_duration:    float = 0.14    ## Total duration of the tone (seconds)
@export var place_attack:      float = 0.004   ## Attack time (seconds)
@export var place_decay_rate:  float = 6.0     ## Exponential decay speed (higher = shorter tail)
@export var place_noise_dur:   float = 0.008   ## Duration of the onset noise burst (seconds)
@export var place_noise_mix:   float = 0.08    ## Noise mix level (0 = pure sine, 1 = all noise)

# ── Internal state ────────────────────────────────────────────────────
static var _saved_position: float = -1.0

var _bgm_scale: float = 1.0   ## Linear multiplier from settings slider (0–1)

var _player_place: AudioStreamPlayer
var _player_win:   AudioStreamPlayer
var _player_bg:    AudioStreamPlayer
var _player_loop:  AudioStreamPlayer
var _bg_tween:     Tween
var _loop_tween:   Tween

var _reverb_fx:   AudioEffectReverb = null
var _sfx_bus_idx: int               = 0
var _audio_unlocked: bool           = false

# ── Lifecycle ─────────────────────────────────────────────────────────

func _input(_event: InputEvent) -> void:
	if not _audio_unlocked and OS.get_name() == "Web":
		_audio_unlocked = true
		await get_tree().process_frame
		_setup_bgm()

func _ready() -> void:
	_player_place = AudioStreamPlayer.new()
	_player_win   = AudioStreamPlayer.new()
	_player_bg    = AudioStreamPlayer.new()
	_player_loop  = AudioStreamPlayer.new()
	add_child(_player_place)
	add_child(_player_win)
	add_child(_player_bg)
	add_child(_player_loop)

	_player_loop.stream    = _make_summit_wind()
	_player_loop.volume_db = -80.0

	_player_place.volume_db = place_volume_db
	_player_place.stream    = _make_impact_tone()

	_player_win.stream    = _make_fanfare()
	_player_win.volume_db = -2.0

	_setup_sfx_bus()
	if OS.get_name() != "Web":
		_setup_bgm()
	else:
		_audio_unlocked = false  # wait for first _input

func _exit_tree() -> void:
	if _player_bg != null and _player_bg.playing:
		_saved_position = _player_bg.get_playback_position()

# ── Public API ────────────────────────────────────────────────────────

func play_place_sound() -> void:
	var h: int = _current_height()
	_apply_altitude(h)
	_player_place.play()

func play_win_sound() -> void:
	_player_win.play()

## duration < 0 → uses the exported bgm_duck_time.
func duck_bgm(duration: float = -1.0) -> void:
	if not _player_bg.playing:
		return
	if _bg_tween and _bg_tween.is_valid():
		_bg_tween.kill()
	var t: float = bgm_duck_time if duration < 0.0 else duration
	_bg_tween = create_tween()
	_bg_tween.tween_property(_player_bg, "volume_db", bgm_duck_db, t) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)

func update_altitude(height: int) -> void:
	_apply_altitude(height)

# ── Volume API (used by SettingsWindow) ───────────────────────────────────

func set_bgm_linear(v: float) -> void:
	_bgm_scale = clampf(v, 0.0, 1.0)
	# Skip if a duck/fade tween is currently running — it will finish first
	if _bg_tween == null or not _bg_tween.is_valid():
		_player_bg.volume_db = linear_to_db(maxf(_bgm_scale, 0.001)) + bgm_volume_db

func get_bgm_linear() -> float:
	return _bgm_scale

func set_sfx_linear(v: float) -> void:
	AudioServer.set_bus_volume_db(_sfx_bus_idx, linear_to_db(maxf(v, 0.001)))

func get_sfx_linear() -> float:
	return db_to_linear(AudioServer.get_bus_volume_db(_sfx_bus_idx))

func play_summit_loop() -> void:
	if _player_loop.playing:
		return
	_player_loop.volume_db = -80.0
	_player_loop.play()
	if _loop_tween and _loop_tween.is_valid():
		_loop_tween.kill()
	if summit_loop_fade_in > 0.0:
		_loop_tween = create_tween()
		_loop_tween.tween_property(_player_loop, "volume_db", summit_loop_volume_db, summit_loop_fade_in) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	else:
		_player_loop.volume_db = summit_loop_volume_db

# ── Altitude ──────────────────────────────────────────────────────────

func _current_height() -> int:
	var stack := get_node_or_null("/root/Main/World/StackArea")
	return stack.total_height if stack else 0

func _apply_altitude(height: int) -> void:
	var t: float = clampf(float(height) / max_alt, 0.0, 1.0)
	_player_place.pitch_scale = lerpf(pitch_lo, pitch_hi, t)
	if _reverb_fx:
		_reverb_fx.room_size = lerpf(reverb_room_lo, reverb_room_hi, t)
		_reverb_fx.damping   = lerpf(reverb_damp_lo, reverb_damp_hi, t)
		_reverb_fx.wet       = lerpf(reverb_wet_lo,  reverb_wet_hi,  t)

# ── Bus setup ─────────────────────────────────────────────────────────

func _setup_sfx_bus() -> void:
	var idx: int = AudioServer.get_bus_index("SFX")
	if idx == -1:
		AudioServer.add_bus()
		idx = AudioServer.bus_count - 1
		AudioServer.set_bus_name(idx, "SFX")
		AudioServer.set_bus_send(idx, "Master")
	_sfx_bus_idx = idx

	_reverb_fx = null
	for i in AudioServer.get_bus_effect_count(idx):
		var fx := AudioServer.get_bus_effect(idx, i)
		if fx is AudioEffectReverb:
			_reverb_fx = fx as AudioEffectReverb
			break

	if _reverb_fx == null:
		_reverb_fx = AudioEffectReverb.new()
		_reverb_fx.spread = 1.0
		AudioServer.add_bus_effect(idx, _reverb_fx)

	_apply_altitude(0)
	_player_place.bus = "SFX"

# ── BGM ───────────────────────────────────────────────────────────────

func _setup_bgm() -> void:
	if bgm_stream == null:
		return
		
	# 設定循環播放
	if bgm_stream is AudioStreamMP3:
		(bgm_stream as AudioStreamMP3).loop = true
	elif bgm_stream is AudioStreamOggVorbis:
		(bgm_stream as AudioStreamOggVorbis).loop = true
		
	_player_bg.stream = bgm_stream
	_player_bg.volume_db = bgm_volume_db

	# 如果有儲存的進度（例如重載場景），從該位置播放；否則從頭播放
	if _saved_position >= 0.0:
		_player_bg.play(_saved_position)
		_saved_position = -1.0
	else:
		_player_bg.play()

# ── Procedural audio ──────────────────────────────────────────────────

func _make_impact_tone() -> AudioStreamWAV:
	var sample_rate  := 22050
	var total        := int(sample_rate * place_duration)
	var attack_s     := int(sample_rate * place_attack)
	var noise_end    := int(sample_rate * place_noise_dur)
	var data         := PackedByteArray()
	data.resize(total * 2)

	for i in total:
		var t: float = float(i) / float(sample_rate)

		var env: float
		if i < attack_s:
			env = float(i) / float(attack_s)
		else:
			env = exp(-place_decay_rate * (t - place_attack))
		env = clampf(env, 0.0, 1.0)

		var sine: float  = sin(TAU * place_freq * t) * 0.70 \
						 + sin(TAU * place_freq * 1.006 * t) * 0.30
		var noise: float = 0.0
		if i < noise_end:
			noise = randf_range(-1.0, 1.0) \
					* (1.0 - float(i) / float(noise_end)) * place_noise_mix

		var sample: float = (sine + noise) * env
		var iv: int       = int(clampf(sample * 27000.0, -32768.0, 32767.0))
		data[i * 2]       = iv & 0xFF
		data[i * 2 + 1]   = (iv >> 8) & 0xFF

	var wav := AudioStreamWAV.new()
	wav.data     = data
	wav.format   = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = sample_rate
	wav.stereo   = false
	return wav

func _make_summit_wind() -> AudioStreamWAV:
	# ~4-second looping wind ambience: layered detuned sines + sparse noise bursts.
	var sample_rate := 22050
	var duration    := 4.0
	var total       := int(sample_rate * duration)
	var data        := PackedByteArray()
	data.resize(total * 2)

	var phase: float = randf() * TAU

	for i in total:
		var t: float = float(i) / float(sample_rate)

		# Two slow LFOs for swell
		var lfo1: float = 0.5 + 0.5 * sin(TAU * 0.11 * t)
		var lfo2: float = 0.5 + 0.5 * sin(TAU * 0.17 * t + 1.3)
		var swell: float = lfo1 * 0.6 + lfo2 * 0.4

		var tone: float = sin(TAU * summit_loop_freq * t + phase) * 0.80
		var noise: float = randf_range(-1.0, 1.0) * 0.04 * swell

		var mix: float = (tone * 0.88 + noise * 0.12) * swell * 0.70
		var iv: int = int(clampf(mix * 32000.0, -32768.0, 32767.0))
		data[i * 2]     = iv & 0xFF
		data[i * 2 + 1] = (iv >> 8) & 0xFF

	var wav := AudioStreamWAV.new()
	wav.data       = data
	wav.format     = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate   = sample_rate
	wav.stereo     = false
	wav.loop_mode  = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end   = total - 1
	return wav

func _make_fanfare() -> AudioStreamWAV:
	var sample_rate := 22050
	var notes       := [523.25, 659.25, 783.99, 1046.5]
	var note_dur    := 0.18
	var total       := int(sample_rate * note_dur * notes.size())
	var data        := PackedByteArray()
	data.resize(total * 2)

	for ni in notes.size():
		var freq: float = notes[ni]
		var start := int(ni * sample_rate * note_dur)
		var count := int(sample_rate * note_dur)
		for i in count:
			var t: float   = float(i) / float(sample_rate)
			var env: float = 1.0 - float(i) / float(count)
			var sample: float = sin(TAU * freq * t) * env
			var iv: int = int(clampf(sample * 26000.0, -32768.0, 32767.0))
			var idx := (start + i) * 2
			if idx + 1 < data.size():
				data[idx]     = iv & 0xFF
				data[idx + 1] = (iv >> 8) & 0xFF

	var wav := AudioStreamWAV.new()
	wav.data     = data
	wav.format   = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = sample_rate
	wav.stereo   = false
	return wav
